.pragma library
.import "GeometryUtils.js" as GeometryUtils
.import "PortGroups.js" as PortGroups
.import "PositionStore.js" as PositionStore

// The patchbay's decisions that don't need the scene: what a click hits,
// what a menu lists, and so on. Callers pass plain rows (ListModel.get()
// results) and lookup callbacks; nothing here touches items.

// The link under a click, or -1. `endpointOf(portSerial)` is a port's
// canvas position, or null while its handle isn't on screen: LinkLayer
// doesn't draw such a link, so it can't be clicked either.
function linkAtPoint(links, x, y, endpointOf, maxDist) {
  var hit = -1
  var best = maxDist
  for (var i = 0; i < links.length; i++) {
    var link = links[i]
    var from = endpointOf(link.outputPortSerial)
    var to = endpointOf(link.inputPortSerial)
    if (!from || !to) continue
    var ctrl = GeometryUtils.linkControlPoints(from.x, from.y, to.x, to.y)
    var dist = GeometryUtils.distanceToCubic(x, y, from.x, from.y, ctrl.c1x, ctrl.c1y, ctrl.c2x, ctrl.c2y, to.x, to.y)
    if (dist < best) { best = dist; hit = link.serial }
  }
  return hit
}

// One port's links, labeled by the port at the other end.
function connectionsForPort(links, serial, direction, portOf, nodeOf) {
  var result = []
  for (var i = 0; i < links.length; i++) {
    var link = links[i]
    var mySerial = direction === "output" ? link.outputPortSerial : link.inputPortSerial
    if (mySerial !== serial) continue
    var otherSerial = direction === "output" ? link.inputPortSerial : link.outputPortSerial
    var otherPort = portOf(otherSerial)
    var otherNode = nodeOf(otherSerial)
    var outPort = portOf(link.outputPortSerial)
    var inPort = portOf(link.inputPortSerial)
    result.push({
      linkSerial: link.serial,
      outId: outPort ? outPort.id : null,
      inId: inPort ? inPort.id : null,
      label: (otherPort ? otherPort.name : "port")
        + (otherNode ? " (" + (otherNode.description || otherNode.name) + ")" : "")
    })
  }
  return result
}

// Every connection of `serials` (one port or a stereo pair). A pair's
// labels name their own port, since the two can be linked to different
// places. A port that vanished since the menu was asked for is skipped.
function portConnections(serials, direction, links, portOf, nodeOf) {
  var conns = []
  for (var n = 0; n < serials.length; n++) {
    var port = portOf(serials[n])
    if (!port) continue
    var prefix = serials.length > 1 ? port.name + " ↔ " : ""
    var portConns = connectionsForPort(links, serials[n], direction, portOf, nodeOf)
    for (var c = 0; c < portConns.length; c++)
      conns.push(Object.assign({}, portConns[c], { label: prefix + portConns[c].label }))
  }
  return conns
}

// A port menu's rows: "断开与" per connection, then "Disconnect
// all"; or a disabled "无连接".
function portMenuModel(conns) {
  if (conns.length === 0) return [{ label: "无连接", enabled: false }]
  var rows = conns.map(function(conn) {
    return { label: "断开与 " + conn.label, disconnect: conn }
  })
  rows.push({ separator: true })
  rows.push({ label: "断开全部", disconnectAll: true })
  return rows
}

// ---- Selection and dragging ----

// Dragging an unselected node selects just it; a selected one drags the
// whole selection. `rowOf(serial)` gives a node row ({x, y}) or null.
// Returns the selection (the same array when unchanged) and each dragged
// node's start position.
function beginDrag(selected, serial, rowOf) {
  var selection = selected.indexOf(serial) === -1 ? [serial] : selected
  var origins = {}
  for (var i = 0; i < selection.length; i++) {
    var row = rowOf(selection[i])
    if (row) origins[selection[i]] = { x: row.x, y: row.y }
  }
  return { selection: selection, origins: origins }
}

// Each dragged node's position after the pointer moved (dx, dy) in total.
function draggedPositions(origins, dx, dy) {
  var result = {}
  for (var key in origins) result[key] = { x: origins[key].x + dx, y: origins[key].y + dy }
  return result
}

// panArea's (unscaled) frame to the canvas's.
function viewToCanvas(x, y, offsetX, offsetY, zoom) {
  return { x: (x - offsetX) / zoom, y: (y - offsetY) / zoom }
}

function normalizedRect(x1, y1, x2, y2) {
  return { x1: Math.min(x1, x2), y1: Math.min(y1, y2), x2: Math.max(x1, x2), y2: Math.max(y1, y2) }
}

// Serials of the visible node boxes ({serial, x, y, width, height,
// visible}) a canvas-space rect touches.
function nodesInRect(boxes, rect) {
  var result = []
  for (var i = 0; i < boxes.length; i++) {
    var b = boxes[i]
    if (!b.visible) continue
    if (b.x < rect.x2 && b.x + b.width > rect.x1 && b.y < rect.y2 && b.y + b.height > rect.y1) result.push(b.serial)
  }
  return result
}

// Queued overlap passes keep only the serials every one of them pinned.
function mergePinned(pending, next) {
  if (pending === null) return next
  return pending.filter(function(s) { return next.indexOf(s) !== -1 })
}

// Selection and drag state name nodes by serial. Serials restart with
// PipeWire, so after a restart none of the old ones may linger.
function resetTransientState() {
  return { selectedSerials: [], dragOrigins: {}, draggingNodeSerial: -1, pendingPinnedSerials: null }
}

// ---- Split / combine ----

// Negative, so they can't collide with a real (positive) object.serial.
function splitPartSerials(serial) {
  return { input: -(serial * 2), output: -(serial * 2 + 1) }
}

// How splitting `row` lays out its inputs box and outputs box, or null
// when it can't split (already split, a part itself, or not both inputs
// and outputs). Saved positions win; otherwise inputs stay put and outputs
// go `outputOffset` to the right.
function splitPlan(row, ports, positions, outputOffset) {
  if (row.split || row.splitOriginSerial) return null
  var inputs = ports.filter(function(p) { return p.direction === "input" })
  var outputs = ports.filter(function(p) { return p.direction === "output" })
  if (inputs.length === 0 || outputs.length === 0) return null
  var baseName = row.description && row.description.length > 0 ? row.description : row.name
  var inputName = baseName + " (Inputs)"
  var outputName = baseName + " (Outputs)"
  var savedInput = positions[inputName]
  var savedOutput = positions[outputName]
  return {
    inputName: inputName,
    outputName: outputName,
    inputs: inputs,
    outputs: outputs,
    inputPos: PositionStore.hasPosition(savedInput) ? { x: savedInput.x, y: savedInput.y } : { x: row.x, y: row.y },
    outputPos: PositionStore.hasPosition(savedOutput) ? { x: savedOutput.x, y: savedOutput.y } : { x: row.x + outputOffset, y: row.y }
  }
}

// A node header's menu: a split part offers Combine; a whole node offers
// Split, enabled when it has both inputs and outputs.
function nodeMenuModel(row, ports) {
  if (row.splitOriginSerial) return [{ label: "合并", combine: true }]
  var hasInput = ports.some(function(p) { return p.direction === "input" })
  var hasOutput = ports.some(function(p) { return p.direction === "output" })
  return [{ label: "拆分", enabled: hasInput && hasOutput, split: true }]
}

// ---- Connecting ----

// The drop target nearest the cursor. `candidates` are {serials, direction,
// dist} in priority order: a later one wins a tie, so list stereo pairs
// before single ports and the more specific dot wins. Same-side targets
// and ones beyond `reach` don't count.
function nearestDrop(candidates, fromDirection, reach) {
  var best = null
  var bestDist = reach
  for (var i = 0; i < candidates.length; i++) {
    var c = candidates[i]
    if (c.direction === fromDirection || c.dist > bestDist) continue
    bestDist = c.dist
    best = c.serials
  }
  return best
}

// What dropping ports A onto ports B (a port or a stereo pair each) does:
// links them channel by channel, or a mono port to both channels. As in
// Patchance, a drop onto a group that is already fully linked unlinks it.
// {pairs: [[output, input]...], unlink}, or null if they can't link.
function linkPlan(portsA, portsB, isLinkedFn) {
  if (portsA.length === 0 || portsB.length === 0) return null
  if (portsA.indexOf(null) !== -1 || portsB.indexOf(null) !== -1) return null
  if (portsA[0].direction === portsB[0].direction) return null
  var aIsOutput = portsA[0].direction === "output"
  var pairs = PortGroups.linkPairs(aIsOutput ? portsA : portsB, aIsOutput ? portsB : portsA)
  var unlink = pairs.every(function(pair) { return isLinkedFn(pair[0].serial, pair[1].serial) })
  return { pairs: pairs, unlink: unlink }
}

// e.g. "Connect FL → FL, FR → FR".
function describeLinkPlan(plan) {
  var label = function(port) { return PortGroups.channelOf(port) || port.name }
  var links = plan.pairs.map(function(pair) { return label(pair[0]) + " → " + label(pair[1]) })
  return (plan.unlink ? "断开 " : "连接 ") + links.join(", ")
}

function pwLinkArgs(outId, inId, disconnect) {
  return ["pw-link"].concat(disconnect ? ["-d"] : [], [String(outId), String(inId)])
}

// The pw-link calls a drop makes: unlink every pair, or link those that
// aren't linked yet.
function linkCommands(plan, isLinkedFn) {
  var commands = []
  for (var i = 0; i < plan.pairs.length; i++) {
    var output = plan.pairs[i][0]
    var input = plan.pairs[i][1]
    if (plan.unlink) commands.push(pwLinkArgs(output.id, input.id, true))
    else if (!isLinkedFn(output.serial, input.serial)) commands.push(pwLinkArgs(output.id, input.id, false))
  }
  return commands
}

function isLinked(links, outputSerial, inputSerial) {
  for (var i = 0; i < links.length; i++) {
    if (links[i].outputPortSerial === outputSerial && links[i].inputPortSerial === inputSerial) return true
  }
  return false
}

// ---- Saved layout ----

// What re-applying the saved layout changes on existing rows
// (applyNodeDiff only places new ones): x/y and fold of whole nodes not
// being dragged, and split nodes no longer saved as split, to combine.
// `rows` are in model order, so `index` is the model row.
function savedLayoutChanges(rows, positions, dragOrigins) {
  var changes = { moves: [], folds: [], toCombine: [] }
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    var saved = positions[row.name]
    if (row.split && !(saved && saved.split)) changes.toCombine.push(row.serial)
    if (row.split || dragOrigins[row.serial] !== undefined) continue
    if (PositionStore.hasPosition(saved) && (saved.x !== row.x || saved.y !== row.y))
      changes.moves.push({ index: i, x: saved.x, y: saved.y })
    var folded = !!(saved && saved.folded)
    if (row.folded !== folded) changes.folds.push({ index: i, folded: folded })
  }
  return changes
}
