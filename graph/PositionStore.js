// Persists the graph layout as {view: {zoom, x, y}, nodes: {name: {x, y,
// folded, split}}}. Nodes are keyed by name, not PipeWire's id/serial, which
// reset on a pipewire/wireplumber restart. Files from before the view was
// saved hold just the nodes map, and still load.

function parseLayout(text) {
  try {
    var parsed = JSON.parse(text)
    return parsed && typeof parsed === "object" ? parsed : null
  } catch (e) {
    return null
  }
}

function load(text) {
  var parsed = parseLayout(text)
  if (!parsed) return {}
  var nodes = parsed.nodes && typeof parsed.nodes === "object" ? parsed.nodes : parsed
  var positions = {}
  for (var name in nodes) {
    var entry = nodes[name]
    if (!entry || typeof entry !== "object") continue
    var hasPosition = typeof entry.x === "number" && typeof entry.y === "number"
    var hasFolded = entry.folded === true
    var hasSplit = entry.split === true
    // A node can be folded or split without ever being dragged, so an
    // entry may have no x/y; check it with hasPosition().
    if (!hasPosition && !hasFolded && !hasSplit) continue
    positions[name] = {}
    if (hasPosition) { positions[name].x = entry.x; positions[name].y = entry.y }
    if (hasFolded) positions[name].folded = true
    if (hasSplit) positions[name].split = true
  }
  return positions
}

function hasPosition(entry) {
  return !!entry && typeof entry.x === "number" && typeof entry.y === "number"
}

function serialize(positions, view) {
  return JSON.stringify(view ? { view: view, nodes: positions } : { nodes: positions }, null, 2)
}

// Merges `patch` onto any existing entry so position/fold/split — saved on
// separate triggers — never clobber each other.
function withPatch(positions, name, patch) {
  var next = Object.assign({}, positions)
  next[name] = Object.assign({}, next[name], patch)
  return next
}

// The canvas view is zoom plus the pan offset, which zooming also moves.
var MIN_ZOOM = 0.3
var MAX_ZOOM = 2.5

function clampZoom(zoom) {
  return Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, zoom))
}

// null when the layout holds no usable view.
function loadView(text) {
  var parsed = parseLayout(text)
  var v = parsed && parsed.view
  if (!v || typeof v.zoom !== "number" || typeof v.x !== "number" || typeof v.y !== "number") return null
  return { zoom: clampZoom(v.zoom), x: v.x, y: v.y }
}

function withPosition(positions, name, x, y) {
  return withPatch(positions, name, { x: x, y: y })
}

function withFolded(positions, name, folded) {
  return withPatch(positions, name, { folded: folded })
}

function withSplit(positions, name, split) {
  return withPatch(positions, name, { split: split })
}
