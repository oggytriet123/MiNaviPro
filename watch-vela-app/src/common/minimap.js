/**
 * High-contrast Canvas 2D renderer tailored for Xiaomi Smart Band 9 Pro (336x480 AMOLED).
 * Draws heading-up Mini-Map polylines and crisp vector turn arrows.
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
  // Pure AMOLED black background
  ctx.fillStyle = '#000000'
  ctx.fillRect(0, 0, width, height)

  const cx = width / 2
  const cy = Math.round(height * 0.72)

  // Subtle range rings (100m, 200m) for distance intuition
  const metersToPx = 0.88 // ~220m visible ahead
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.10)'
  ctx.lineWidth = 1
  for (const ringMeters of [100, 200]) {
    ctx.beginPath()
    ctx.arc(cx, cy, ringMeters * metersToPx, 0, Math.PI * 2)
    ctx.stroke()
  }

  // Heading-up rotation: rotate world (East=+x, North=+y) by vehicle heading so forward is UP (-y on canvas)
  const headingRad = ((payload.headingDeg || 0) * Math.PI) / 180
  const cosH = Math.cos(headingRad)
  const sinH = Math.sin(headingRad)

  const projectPoint = (pt) => {
    // Rotate clockwise by heading to align heading with +Y (up)
    const rx = pt.x * cosH - pt.y * sinH
    const ry = pt.x * sinH + pt.y * cosH
    return {
      px: cx + rx * metersToPx,
      py: cy - ry * metersToPx
    }
  }

  const pts = Array.isArray(payload.miniMapPoints) ? payload.miniMapPoints : []
  if (pts.length >= 2) {
    // Outer soft glow road casing
    ctx.beginPath()
    const first = projectPoint(pts[0])
    ctx.moveTo(first.px, first.py)
    for (let i = 1; i < pts.length; i++) {
      const p = projectPoint(pts[i])
      ctx.lineTo(p.px, p.py)
    }
    ctx.strokeStyle = 'rgba(0, 229, 255, 0.28)'
    ctx.lineWidth = 14
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    ctx.stroke()

    // Core high-contrast route polyline
    ctx.strokeStyle = '#00E5FF'
    ctx.lineWidth = 6
    ctx.stroke()
  }

  // Highlight upcoming maneuver junction point
  if (payload.nextTurnPoint) {
    const tp = projectPoint(payload.nextTurnPoint)
    ctx.beginPath()
    ctx.arc(tp.px, tp.py, 10, 0, Math.PI * 2)
    ctx.fillStyle = 'rgba(255, 214, 0, 0.30)'
    ctx.fill()

    ctx.beginPath()
    ctx.arc(tp.px, tp.py, 5.5, 0, Math.PI * 2)
    ctx.fillStyle = '#FFD600'
    ctx.fill()
  }

  // Vehicle position chevron (centered at bottom-third, pointing straight UP)
  ctx.save()
  ctx.translate(cx, cy)
  ctx.beginPath()
  ctx.moveTo(0, -14)
  ctx.lineTo(11, 11)
  ctx.lineTo(0, 5)
  ctx.lineTo(-11, 11)
  ctx.closePath()
  ctx.fillStyle = '#FFFFFF'
  ctx.fill()
  ctx.strokeStyle = '#1E88E5'
  ctx.lineWidth = 2.5
  ctx.stroke()
  ctx.restore()
}
