// Pure geometry helpers shared by LinkLayer (bezier links + hit-testing) and
// GraphView (wheel-zoom-to-cursor, pushing overlapping nodes apart).

// Control points for a link's cubic bezier: pulled horizontally out from each
// endpoint, same "cabling" look as cable's own QPainterPath.cubicTo curves.
function linkControlPoints(x1, y1, x2, y2) {
  var pull = Math.max(40, Math.min(160, Math.abs(x2 - x1) * 0.5))
  return {
    c1x: x1 + pull, c1y: y1,
    c2x: x2 - pull, c2y: y2
  }
}

function cubicPointAt(t, x1, y1, c1x, c1y, c2x, c2y, x2, y2) {
  var mt = 1 - t
  var a = mt * mt * mt
  var b = 3 * mt * mt * t
  var c = 3 * mt * t * t
  var d = t * t * t
  return {
    x: a * x1 + b * c1x + c * c2x + d * x2,
    y: a * y1 + b * c1y + c * c2y + d * y2
  }
}

// Distance from (px,py) to the cubic bezier, sampled at `segments` steps —
// good enough for click hit-testing at this graph's scale.
function distanceToCubic(px, py, x1, y1, c1x, c1y, c2x, c2y, x2, y2, segments) {
  segments = segments || 24
  var minDist = Infinity
  var prev = { x: x1, y: y1 }
  for (var i = 1; i <= segments; i++) {
    var t = i / segments
    var pt = cubicPointAt(t, x1, y1, c1x, c1y, c2x, c2y, x2, y2)
    minDist = Math.min(minDist, distanceToSegment(px, py, prev.x, prev.y, pt.x, pt.y))
    prev = pt
  }
  return minDist
}

function distanceToSegment(px, py, ax, ay, bx, by) {
  var dx = bx - ax
  var dy = by - ay
  var lenSq = dx * dx + dy * dy
  var t = lenSq > 0 ? ((px - ax) * dx + (py - ay) * dy) / lenSq : 0
  t = Math.max(0, Math.min(1, t))
  var cx = ax + t * dx
  var cy = ay + t * dy
  var ddx = px - cx
  var ddy = py - cy
  return Math.sqrt(ddx * ddx + ddy * ddy)
}

// New top-left offset for a canvas of current `scale`/`offset` so that the
// point under the cursor (in viewport coordinates) stays fixed when the
// scale changes to `nextScale`.
function zoomAtPoint(cursorX, cursorY, offsetX, offsetY, scale, nextScale) {
  var canvasX = (cursorX - offsetX) / scale
  var canvasY = (cursorY - offsetY) / scale
  return {
    x: cursorX - canvasX * nextScale,
    y: cursorY - canvasY * nextScale
  }
}

// Pushes overlapping rects ({key, x, y, w, h, pinned}) at least `gap` apart,
// each along its shallower axis (vertical on ties, keeping columns intact).
// Pinned rects never move; two unpinned ones split the push. Returns
// {key: {x, y}} for the rects that moved.
function resolveOverlaps(rects, gap, maxIterations) {
  gap = gap || 0
  maxIterations = maxIterations || 60
  var work = rects.map(function(r) {
    return { key: r.key, x: r.x, y: r.y, w: r.w, h: r.h, pinned: !!r.pinned }
  })
  var moved = {}
  for (var iter = 0; iter < maxIterations; iter++) {
    var anyOverlap = false
    for (var i = 0; i < work.length; i++) {
      for (var j = i + 1; j < work.length; j++) {
        var a = work[i]
        var b = work[j]
        if (a.pinned && b.pinned) continue
        var pushRight = a.x + a.w + gap - b.x
        var pushLeft = b.x + b.w + gap - a.x
        var pushDown = a.y + a.h + gap - b.y
        var pushUp = b.y + b.h + gap - a.y
        var overlapX = Math.min(pushRight, pushLeft)
        var overlapY = Math.min(pushDown, pushUp)
        if (overlapX <= 0 || overlapY <= 0) continue
        anyOverlap = true

        var dx = 0
        var dy = 0
        if (overlapX < overlapY) dx = pushRight <= pushLeft ? overlapX : -overlapX
        else dy = pushDown <= pushUp ? overlapY : -overlapY

        var shareA = a.pinned ? 0 : (b.pinned ? 1 : 0.5)
        var shareB = 1 - shareA
        a.x -= dx * shareA; a.y -= dy * shareA
        b.x += dx * shareB; b.y += dy * shareB
        if (shareA > 0) moved[a.key] = true
        if (shareB > 0) moved[b.key] = true
      }
    }
    if (!anyOverlap) break
  }
  var result = {}
  for (var w = 0; w < work.length; w++) {
    if (moved[work[w].key]) result[work[w].key] = { x: Math.round(work[w].x), y: Math.round(work[w].y) }
  }
  return result
}

// Distance from (px,py) to the rect (x1,y1)-(x2,y2); 0 inside it.
function distanceToRect(px, py, x1, y1, x2, y2) {
  var dx = Math.max(x1 - px, 0, px - x2)
  var dy = Math.max(y1 - py, 0, py - y2)
  return Math.sqrt(dx * dx + dy * dy)
}
