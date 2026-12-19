/**
 * MiNavi Pro Watch Bridge (Zero-dependency Node.js LAN Server)
 * - Receives live 1Hz WatchNavPayload JSON frames over WebSocket from MiNavi Pro (iPhone)
 * - Broadcasts frames to the 336x480 Mi Band 9 Pro interactive preview via Server-Sent Events (SSE)
 * - Serves the shared Mini-Map Canvas renderer from ../watch-vela-app/src/common/minimap.js
 */

const http = require('http');
const https = require('https');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const os = require('os');

const PORT = Number(process.env.PORT || 8765);
const PUBLIC_DIR = path.join(__dirname, 'public');
const SHARED_MINIMAP_PATH = path.join(__dirname, '..', 'watch-vela-app', 'src', 'common', 'minimap.js');

const sseClients = new Set();
const wsClients = new Set();
const tileCache = new Map();
const MAX_TILE_CACHE = 250;
let latestPayload = null;
let lastPacketAt = 0;

function fetchOsmTile(z, x, y, res) {
  const key = `${z}/${x}/${y}`;
  if (tileCache.has(key)) {
    res.writeHead(200, { 'Content-Type': 'image/png', 'Cache-Control': 'public, max-age=86400' });
    res.end(tileCache.get(key));
    return;
  }

  const options = {
    hostname: 'tile.openstreetmap.org',
    path: `/${z}/${x}/${y}.png`,
    headers: { 'User-Agent': 'MiNaviPro-WatchBridge/1.0 (+https://github.com/oggytriet123/MiNaviPro)' }
  };

  https.get(options, (upstream) => {
    if (upstream.statusCode !== 200) {
      res.writeHead(upstream.statusCode || 502);
      res.end();
      return;
    }
    const chunks = [];
    upstream.on('data', (c) => chunks.push(c));
    upstream.on('end', () => {
      const buf = Buffer.concat(chunks);
      if (tileCache.size >= MAX_TILE_CACHE) {
        const firstKey = tileCache.keys().next().value;
        tileCache.delete(firstKey);
      }
      tileCache.set(key, buf);
      res.writeHead(200, { 'Content-Type': 'image/png', 'Cache-Control': 'public, max-age=86400' });
      res.end(buf);
    });
  }).on('error', () => {
    res.writeHead(502);
    res.end();
  });
}

function broadcastToViewers(payload) {
  latestPayload = payload;
  lastPacketAt = Date.now();
  const dataLine = `data: ${JSON.stringify(payload)}\n\n`;
  for (const res of sseClients) {
    try {
      res.write(dataLine);
    } catch {
      sseClients.delete(res);
    }
  }
}

const server = http.createServer((req, res) => {
  const urlPath = (req.url || '/').split('?')[0];

  if (req.method === 'GET' && urlPath === '/') {
    const html = fs.readFileSync(path.join(PUBLIC_DIR, 'index.html'), 'utf8');
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(html);
    return;
  }

  if (req.method === 'GET' && urlPath === '/minimap.js') {
    const js = fs.readFileSync(SHARED_MINIMAP_PATH, 'utf8');
    res.writeHead(200, { 'Content-Type': 'application/javascript; charset=utf-8' });
    res.end(js);
    return;
  }

  const tileMatch = req.method === 'GET' && urlPath.match(/^\/tile\/(\d{1,2})\/(\d+)\/(\d+)\.png$/);
  if (tileMatch) {
    fetchOsmTile(tileMatch[1], tileMatch[2], tileMatch[3], res);
    return;
  }

  if (req.method === 'GET' && urlPath === '/events') {
    res.writeHead(200, {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache',
      'Connection': 'keep-alive',
      'Access-Control-Allow-Origin': '*'
    });
    res.write(': connected\n\n');
    sseClients.add(res);

    if (latestPayload && Date.now() - lastPacketAt < 12000) {
      res.write(`data: ${JSON.stringify(latestPayload)}\n\n`);
    }

    req.on('close', () => {
      sseClients.delete(res);
    });
    return;
  }

  if (req.method === 'GET' && urlPath === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({
      ok: true,
      wsClients: wsClients.size,
      sseClients: sseClients.size,
      hasActiveNavigation: Boolean(latestPayload && latestPayload.state !== 'idle' && Date.now() - lastPacketAt < 12000)
    }));
    return;
  }

  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('Not Found');
});

// RFC 6455 WebSocket upgrade handler (compatible with iOS URLSessionWebSocketTask)
server.on('upgrade', (req, socket) => {
  const key = req.headers['sec-websocket-key'];
  if (!key) {
    socket.destroy();
    return;
  }

  const acceptKey = crypto
    .createHash('sha1')
    .update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11')
    .digest('base64');

  socket.write(
    'HTTP/1.1 101 Switching Protocols\r\n' +
    'Upgrade: websocket\r\n' +
    'Connection: Upgrade\r\n' +
    `Sec-WebSocket-Accept: ${acceptKey}\r\n\r\n`
  );

  wsClients.add(socket);
  console.log(`[Bridge] iPhone connected (${wsClients.size} active)`);

  let buffer = Buffer.alloc(0);

  socket.on('data', (chunk) => {
    buffer = Buffer.concat([buffer, chunk]);

    while (buffer.length >= 2) {
      const firstByte = buffer[0];
      const secondByte = buffer[1];
      const opcode = firstByte & 0x0f;
      const isMasked = (secondByte & 0x80) !== 0;
      let payloadLen = secondByte & 0x7f;
      let offset = 2;

      if (payloadLen === 126) {
        if (buffer.length < 4) return;
        payloadLen = buffer.readUInt16BE(2);
        offset = 4;
      } else if (payloadLen === 127) {
        if (buffer.length < 10) return;
        const hi = buffer.readUInt32BE(2);
        const lo = buffer.readUInt32BE(6);
        payloadLen = hi * 4294967296 + lo;
        offset = 10;
      }

      const maskLen = isMasked ? 4 : 0;
      const totalFrameLen = offset + maskLen + payloadLen;
      if (buffer.length < totalFrameLen) return;

      let payload = buffer.subarray(offset + maskLen, totalFrameLen);
      if (isMasked) {
        const maskKey = buffer.subarray(offset, offset + 4);
        const unmasked = Buffer.alloc(payloadLen);
        for (let i = 0; i < payloadLen; i++) {
          unmasked[i] = payload[i] ^ maskKey[i % 4];
        }
        payload = unmasked;
      }

      buffer = buffer.subarray(totalFrameLen);

      if (opcode === 0x8) {
        // Close frame
        socket.end();
        return;
      } else if (opcode === 0x9) {
        // Ping -> reply Pong
        const pong = Buffer.concat([Buffer.from([0x8a, payload.length]), payload]);
        socket.write(pong);
      } else if (opcode === 0x1) {
        // Text JSON frame
        const text = payload.toString('utf8');
        try {
          const parsed = JSON.parse(text);
          broadcastToViewers(parsed);
        } catch (err) {
          console.warn('[Bridge] Ignored malformed JSON frame:', err.message);
        }
      }
    }
  });

  socket.on('close', () => {
    wsClients.delete(socket);
    console.log(`[Bridge] iPhone disconnected (${wsClients.size} active)`);
    if (wsClients.size === 0) {
      broadcastToViewers({ type: 'nav_end', state: 'idle', connected: false });
    }
  });

  socket.on('error', () => {
    wsClients.delete(socket);
  });
});

function getLocalIPv4Addresses() {
  const ifaces = os.networkInterfaces();
  const ips = [];
  for (const list of Object.values(ifaces)) {
    if (!list) continue;
    for (const info of list) {
      if (info.family === 'IPv4' && !info.internal) {
        ips.push(info.address);
      }
    }
  }
  return ips;
}

server.listen(PORT, '0.0.0.0', () => {
  const ips = getLocalIPv4Addresses();
  console.log('======================================================');
  console.log('  MiNavi Pro Watch Bridge (Mi Band 9 Pro 336x480)');
  console.log('======================================================');
  console.log(`  Preview UI : http://localhost:${PORT}`);
  if (ips.length > 0) {
    for (const ip of ips) {
      console.log(`  iPhone URL : ws://${ip}:${PORT}`);
    }
  } else {
    console.log(`  iPhone URL : ws://localhost:${PORT}`);
  }
  console.log('  Waiting for iPhone MiNavi Pro connection...');
  console.log('======================================================');
});
