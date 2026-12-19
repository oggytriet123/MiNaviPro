/**
 * High-contrast Canvas 2D renderer tailored for Xiaomi Smart Band 9 Pro (336x480)
 * styled after G-Navigation (daylight street grid, bold blue route line, white-circle vehicle chevron).
 */

export function formatDistance(meters) {
  const m = Math.max(0, Math.round(meters || 0))
  if (m < 1000) {
    const rounded = m < 15 ? m : Math.round(m / 5) * 5
    return `${rounded} m`
  }
  return `${(m / 1000).toFixed(1)} km`
}

export function formatEta(seconds) {
  const mins = Math.max(1, Math.round((seconds || 0) / 60))
  if (mins < 60) return `${mins}p`
  const h = Math.floor(mins / 60)
  const m = mins % 60
  return m === 0 ? `${h}g` : `${h}g${m}p`
}

export function drawMiniMap(ctx, width, height, payload) {
  // Daylight map canvas matching G-Navigation readability
  ctx.fillStyle = '#edf0f3'
  ctx.fillRect(0, 0, width, height)

  const cx = width / 2
  const cy = Math.round(height * 0.70)
  const metersToPx = 0.92

  // Subtle rotated street grid lines for spatial movement cues
  const headingRad = ((payload.headingDeg || 0) * Math.PI) / 180
  ctx.save()
  ctx.translate(cx, cy)
  ctx.rotate(-headingRad)
  ctx.strokeStyle = '#ffffff'
  ctx.lineWidth = 4
  for (let g = -240; g <= 240; g += 60) {
    ctx.beginPath()
    ctx.moveTo(g, -260)
    ctx.lineTo(g, 260)
    ctx.stroke()

    ctx.beginPath()
    ctx.moveTo(-260, g)
    ctx.lineTo(260, g)
    ctx.stroke()
  }
  ctx.restore()

  const cosH = Math.cos(headingRad)
  const sinH = Math.sin(headingRad)
  const projectPoint = (pt) => {
    const rx = pt.x * cosH - pt.y * sinH
    const ry = pt.x * sinH + pt.y * cosH
    return {
      px: cx + rx * metersToPx,
      py: cy - ry * metersToPx
    }
  }

  // Bold blue route line with crisp white border
  const pts = Array.isArray(payload.miniMapPoints) ? payload.miniMapPoints : []
  if (pts.length >= 2) {
    ctx.beginPath()
    const first = projectPoint(pts[0])
    ctx.moveTo(first.px, first.py)
    for (let i = 1; i < pts.length; i++) {
      const p = projectPoint(pts[i])
      ctx.lineTo(p.px, p.py)
    }
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    ctx.strokeStyle = '#ffffff'
    ctx.lineWidth = 14
    ctx.stroke()

    ctx.strokeStyle = '#1565c0'
    ctx.lineWidth = 8
    ctx.stroke()
  }

  // Upcoming turn highlight dot
  if (payload.nextTurnPoint) {
    const tp = projectPoint(payload.nextTurnPoint)
    ctx.beginPath()
    ctx.arc(tp.px, tp.py, 9, 0, Math.PI * 2)
    ctx.fillStyle = '#ffffff'
    ctx.fill()

    ctx.beginPath()
    ctx.arc(tp.px, tp.py, 5.5, 0, Math.PI * 2)
    ctx.fillStyle = '#ffd54f'
    ctx.fill()
  }

  // White circle + Blue vehicle arrow
  ctx.save()
  ctx.translate(cx, cy)
  ctx.beginPath()
  ctx.arc(0, 0, 18, 0, Math.PI * 2)
  ctx.fillStyle = '#ffffff'
  ctx.fill()

  ctx.beginPath()
  ctx.moveTo(0, -11)
  ctx.lineTo(8, 8)
  ctx.lineTo(0, 3)
  ctx.lineTo(-8, 8)
  ctx.closePath()
  ctx.fillStyle = '#1e73e8'
  ctx.fill()
  ctx.restore()
}
