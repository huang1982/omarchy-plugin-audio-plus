import QtQuick
import qs.Commons
import qs.Commons as Commons
import ".."
import "PwDumpModel.js" as PwDumpModel
import "GeometryUtils.js" as GeometryUtils
import "PositionStore.js" as PositionStore
import "GraphLogic.js" as GraphLogic

// Pan/zoom patchbay canvas: owns the node/link ListModels, the port-handle
// registry, and the pw-link connect/disconnect processes.
Item {
  id: root

  property string fontFamily: Style.font.family
  property var positions: ({})   // {name: {x,y}}, owned/persisted by Panel.qml
  property ListModel nodesModel: ListModel {}
  property ListModel linksModel: ListModel {}
  property var portHandles: ({})
  // First port serial -> PortGroupHandle, for drop hit-testing.
  property var groupHandles: ({})
  // serial -> {row, port}. Rebuilt on structural changes only, never per
  // drag frame, so portPos() stays O(1) on the hot path.
  property var portIndex: ({})
  property int draggingNodeSerial: -1
  property int maxSerial: 0
  // Bumped whenever node geometry changes. LinkLayer's endpoint bindings
  // read it, because a binding that only calls mapToItem() doesn't
  // re-evaluate when an ancestor moves.
  property int positionRevision: 0

  property real zoomLevel: 1
  property real offsetX: 40
  property real offsetY: 40

  property bool connecting: false
  // One port, or both ports of a stereo pair.
  property var connectFromSerials: []
  property string connectFromDirection: ""
  // Live feedback while a connect drag is on, recomputed on every move:
  // the ports a drop would link (or unlink), a {x1,y1,x2,y2} preview curve
  // per link, and a short description for the hint by the cursor.
  property var dropTargetSerials: []
  property var connectPreview: []
  property bool connectUnlinks: false
  property string connectHint: ""
  property real connectCursorX: 0
  property real connectCursorY: 0
  // How far (canvas px) from a port or pair a drop still lands on it.
  readonly property real dropReach: 24

  // Reassigned, never mutated, so NodeItem's binding to it re-evaluates.
  property var selectedSerials: []
  // serial -> {x,y} at drag start; each move applies the total delta to these.
  property var dragOrigins: ({})
  // serial -> NodeItem, for rubber-band hit-testing.
  property var nodeItems: ({})

  property bool selectionActive: false
  // Rubber-band rect in root's unscaled frame, the one panArea's mouse uses.
  property real selectionX1: 0
  property real selectionY1: 0
  property real selectionX2: 0
  property real selectionY2: 0

  readonly property real nodeGap: Style.space(12)
  // Pointer travel that turns a press into a drag instead of a click.
  readonly property real dragThreshold: Style.space(4)
  // Pinned serials for the pending overlapTimer run; null when none is queued.
  property var pendingPinnedSerials: null
  // Set while emitting a batch of layout signals, each of which reassigns
  // `positions`, so applySavedLayout() can't snap unsaved nodes back mid-batch.
  property bool suppressLayoutSync: false

  signal nodeMoved(string name, real x, real y)
  signal nodeFoldChanged(string name, bool folded)
  signal nodeSplitChanged(string name, bool split)
  // After a wheel zoom or a pan, for the panel to save the view.
  signal viewMoved()

  function currentView() {
    return { zoom: root.zoomLevel, x: root.offsetX, y: root.offsetY }
  }

  function applyView(view) {
    if (!view) return
    root.zoomLevel = view.zoom
    root.offsetX = view.x
    root.offsetY = view.y
  }

  clip: true

  // Also fires when another monitor's panel saves the shared file.
  onPositionsChanged: root.applySavedLayout()

  // Dragging an unselected node selects just it; a selected one drags the group.
  function beginNodeDrag(serial) {
    var drag = GraphLogic.beginDrag(root.selectedSerials, serial, root.findNodeRowBySerial)
    if (drag.selection !== root.selectedSerials) root.selectedSerials = drag.selection
    root.dragOrigins = drag.origins
    root.draggingNodeSerial = serial
  }

  function applyNodeDrag(dx, dy) {
    var next = GraphLogic.draggedPositions(root.dragOrigins, dx, dy)
    for (var key in next) {
      var idx = PwDumpModel.findRowIndex(root.nodesModel, parseInt(key))
      if (idx < 0) continue
      root.nodesModel.setProperty(idx, "x", next[key].x)
      root.nodesModel.setProperty(idx, "y", next[key].y)
    }
    root.positionRevision++
  }

  function endNodeDrag() {
    for (var key in root.dragOrigins) {
      var idx = PwDumpModel.findRowIndex(root.nodesModel, parseInt(key))
      if (idx < 0) continue
      var row = root.nodesModel.get(idx)
      root.nodeMoved(row.name, row.x, row.y)
    }
    var pinned = Object.keys(root.dragOrigins).map(function(k) { return parseInt(k) })
    root.draggingNodeSerial = -1
    root.dragOrigins = {}
    // Dropped nodes stay put; whatever they landed on floats away.
    root.resolveOverlaps(pinned)
  }

  // Pushes overlapping visible nodes apart, keeping `pinnedSerials` fixed,
  // and saves every node that moved. x/y come from the model, since a
  // NodeItem may be mid-animation.
  function resolveOverlaps(pinnedSerials) {
    var rects = []
    for (var i = 0; i < root.nodesModel.count; i++) {
      var row = root.nodesModel.get(i)
      var item = root.nodeItems[row.serial]
      if (!item || !item.visible) continue
      rects.push({ key: i, x: row.x, y: row.y, w: item.width, h: item.height,
        pinned: pinnedSerials.indexOf(row.serial) !== -1 })
    }

    var moved = GeometryUtils.resolveOverlaps(rects, root.nodeGap)
    root.suppressLayoutSync = true
    for (var key in moved) {
      var index = parseInt(key)
      root.nodesModel.setProperty(index, "x", moved[key].x)
      root.nodesModel.setProperty(index, "y", moved[key].y)
      root.nodeMoved(root.nodesModel.get(index).name, moved[key].x, moved[key].y)
    }
    root.suppressLayoutSync = false
  }

  // Deferred until node sizes settle (see NodeItem.onHeightChanged). Queued
  // requests keep only the serials all of them pinned.
  function scheduleOverlapResolve(pinnedSerials) {
    root.pendingPinnedSerials = GraphLogic.mergePinned(root.pendingPinnedSerials, pinnedSerials)
    overlapTimer.restart()
  }

  // Newly appended rows placed by autoPosition() rather than a saved position.
  function autoPlacedSerials(knownSerials) {
    var result = []
    for (var i = 0; i < root.nodesModel.count; i++) {
      var row = root.nodesModel.get(i)
      if (!knownSerials[row.serial] && !PositionStore.hasPosition(root.positions[row.name])) result.push(row.serial)
    }
    return result
  }

  function allNodeSerialsExcept(excluded) {
    var result = []
    for (var i = 0; i < root.nodesModel.count; i++) {
      var s = root.nodesModel.get(i).serial
      if (excluded.indexOf(s) === -1) result.push(s)
    }
    return result
  }

  Timer {
    id: overlapTimer
    interval: 60
    onTriggered: {
      var pinned = root.pendingPinnedSerials || []
      root.pendingPinnedSerials = null
      if (root.draggingNodeSerial !== -1) return
      root.resolveOverlaps(pinned)
    }
  }

  // Re-applies saved x/y, fold and split to existing rows (applyNodeDiff only
  // uses them for new ones). Nodes being dragged are left alone.
  function applySavedLayout() {
    if (root.suppressLayoutSync) return
    root.suppressLayoutSync = true
    var changes = GraphLogic.savedLayoutChanges(root.nodeRows(), root.positions, root.dragOrigins)
    for (var m = 0; m < changes.moves.length; m++) {
      nodesModel.setProperty(changes.moves[m].index, "x", changes.moves[m].x)
      nodesModel.setProperty(changes.moves[m].index, "y", changes.moves[m].y)
    }
    for (var f = 0; f < changes.folds.length; f++) {
      nodesModel.setProperty(changes.folds[f].index, "folded", changes.folds[f].folded)
    }
    for (var c = 0; c < changes.toCombine.length; c++) root.combineNode(changes.toCombine[c])
    root.restoreSplitState()
    if (changes.moves.length > 0 || changes.folds.length > 0) {
      root.rebuildPortIndex()
      root.positionRevision++
    }
    root.suppressLayoutSync = false
  }

  // The node rows as a plain array, for GraphLogic.
  function nodeRows() {
    var rows = []
    for (var i = 0; i < nodesModel.count; i++) rows.push(nodesModel.get(i))
    return rows
  }

  function selectNode(serial) {
    root.selectedSerials = [serial]
  }

  function clearSelection() {
    if (root.selectedSerials.length > 0) root.selectedSerials = []
  }

  // Takes panArea's mouse frame; hit-tests in canvas space.
  function updateSelectionRect(x1, y1, x2, y2) {
    var r = GraphLogic.normalizedRect(x1, y1, x2, y2)
    root.selectionActive = true
    root.selectionX1 = r.x1
    root.selectionY1 = r.y1
    root.selectionX2 = r.x2
    root.selectionY2 = r.y2

    var a = root.viewToCanvas(r.x1, r.y1)
    var b = root.viewToCanvas(r.x2, r.y2)
    var boxes = []
    for (var key in root.nodeItems) {
      var item = root.nodeItems[key]
      if (item) boxes.push({ serial: parseInt(key), x: item.x, y: item.y, width: item.width, height: item.height, visible: item.visible })
    }
    root.selectedSerials = GraphLogic.nodesInRect(boxes, { x1: a.x, y1: a.y, x2: b.x, y2: b.y })
  }

  function finishSelectionRect() {
    root.selectionActive = false
  }

  // Folding shrinks a node to its name. PortHandles stay alive (NodeItem
  // only hides them), and portPos() points their links at the node's edge.
  function toggleFold(serial) {
    var idx = PwDumpModel.findRowIndex(root.nodesModel, serial)
    if (idx < 0) return
    var row = root.nodesModel.get(idx)
    var folded = !row.folded
    root.nodesModel.setProperty(idx, "folded", folded)
    root.rebuildPortIndex()
    // The height settles a polish pass later; NodeItem.onHeightChanged
    // bumps again then, which is what lands the links.
    root.positionRevision++
    root.nodeFoldChanged(row.name, folded)
    if (!folded) root.scheduleOverlapResolve([serial])
  }

  // Where a folded node's port links end: inputs at its left edge, outputs
  // at its right. null for a port on an unfolded node.
  function foldedPortAnchor(serial) {
    var row = root.findNodeRowByPortSerial(serial)
    if (!row || !row.folded) return null
    var port = root.findPortBySerial(serial)
    var item = root.nodeItems[row.serial]
    if (!port || !item) return null
    var edgeX = port.direction === "output" ? item.width : 0
    return item.mapToItem(canvasItem, edgeX, item.height / 2)
  }

  // A port's canvas position, or null while its handle isn't on screen.
  function portPosOrNull(serial) {
    var handle = portHandles[serial]
    if (!handle) return null
    var foldedAnchor = root.foldedPortAnchor(serial)
    if (foldedAnchor) return foldedAnchor
    return handle.mapToItem(canvasItem, handle.width / 2, handle.height / 2)
  }

  function portPos(serial) {
    return root.portPosOrNull(serial) || { x: 0, y: 0 }
  }

  // The link rows as a plain array, for GraphLogic.
  function linkRows() {
    var rows = []
    for (var i = 0; i < linksModel.count; i++) rows.push(linksModel.get(i))
    return rows
  }

  function applySnapshot(jsonText) {
    var snapshot = PwDumpModel.parseDump(jsonText)
    if (!snapshot) return
    if (PwDumpModel.didServerRestart(root.maxSerial, snapshot.maxSerial)) {
      root.nodesModel.clear()
      root.linksModel.clear()
      root.portHandles = {}
      var cleared = GraphLogic.resetTransientState()
      root.selectedSerials = cleared.selectedSerials
      root.dragOrigins = cleared.dragOrigins
      root.draggingNodeSerial = cleared.draggingNodeSerial
      root.pendingPinnedSerials = cleared.pendingPinnedSerials
    }
    root.maxSerial = snapshot.maxSerial
    var knownSerials = {}
    for (var k = 0; k < root.nodesModel.count; k++) knownSerials[root.nodesModel.get(k).serial] = true
    PwDumpModel.applyNodeDiff(root.nodesModel, snapshot.nodes, root.positions, root.draggingNodeSerial)
    // Only auto-placed newcomers float clear; everything else stays put.
    var autoPlaced = root.autoPlacedSerials(knownSerials)
    if (autoPlaced.length > 0) root.scheduleOverlapResolve(root.allNodeSerialsExcept(autoPlaced))
    root.restoreSplitState()
    root.syncSplitParts()
    root.rebuildPortIndex()
    PwDumpModel.applyLinkDiff(root.linksModel, snapshot.links)
  }

  // `ports` is a JSON string role: ListModel can't hold an array of objects.
  function rowPorts(row) {
    return JSON.parse(row.ports || "[]")
  }

  // Split-origin rows are skipped: their split parts render those ports.
  function rebuildPortIndex() {
    var index = {}
    for (var n = 0; n < nodesModel.count; n++) {
      var row = nodesModel.get(n)
      if (row.split) continue
      var ports = root.rowPorts(row)
      for (var p = 0; p < ports.length; p++) {
        index[ports[p].serial] = { row: row, port: ports[p] }
      }
    }
    root.portIndex = index
  }

  function locatePort(serial) {
    return root.portIndex[serial] || null
  }

  function findPortBySerial(serial) {
    var found = root.locatePort(serial)
    return found ? found.port : null
  }

  function findNodeRowBySerial(serial) {
    var idx = PwDumpModel.findRowIndex(nodesModel, serial)
    return idx >= 0 ? nodesModel.get(idx) : null
  }

  function findNodeRowByPortSerial(serial) {
    var found = root.locatePort(serial)
    return found ? found.row : null
  }

  // Negative, so they can't collide with a real (positive) object.serial.
  function splitPartSerials(serial) {
    return GraphLogic.splitPartSerials(serial)
  }

  function appendSplitPart(originRow, role, name, ports, pos) {
    var parts = root.splitPartSerials(originRow.serial)
    nodesModel.append({
      serial: parts[role], name: name, description: "", mediaClass: originRow.mediaClass,
      ports: JSON.stringify(ports), x: pos.x, y: pos.y,
      split: false, splitOriginSerial: originRow.serial, splitRole: role,
      folded: (root.positions[name] && root.positions[name].folded) || false
    })
  }

  // Splits a node into an inputs box and an outputs box. Links follow by
  // themselves: LinkLayer resolves endpoints by port serial.
  function splitNode(serial) {
    var idx = PwDumpModel.findRowIndex(nodesModel, serial)
    if (idx < 0) return
    var row = nodesModel.get(idx)
    var plan = GraphLogic.splitPlan(row, root.rowPorts(row), root.positions, Style.space(260))
    if (!plan) return

    nodesModel.setProperty(idx, "split", true)
    root.appendSplitPart(row, "input", plan.inputName, plan.inputs, plan.inputPos)
    root.appendSplitPart(row, "output", plan.outputName, plan.outputs, plan.outputPos)
    // PortHandles moved to the parts: reindex and tell LinkLayer.
    root.rebuildPortIndex()
    root.positionRevision++
    root.nodeSplitChanged(row.name, true)
  }

  function combineNode(serial) {
    var idx = PwDumpModel.findRowIndex(nodesModel, serial)
    if (idx < 0) return
    var row = nodesModel.get(idx)
    var originSerial = row.splitOriginSerial || serial
    var originIdx = PwDumpModel.findRowIndex(nodesModel, originSerial)
    if (originIdx < 0) return
    var originRow = nodesModel.get(originIdx)

    nodesModel.setProperty(originIdx, "split", false)
    for (var r = nodesModel.count - 1; r >= 0; r--) {
      if (nodesModel.get(r).splitOriginSerial === originSerial) nodesModel.remove(r)
    }
    root.rebuildPortIndex()
    root.positionRevision++
    root.nodeSplitChanged(originRow.name, false)
  }

  // Re-splits nodes saved as split. Only splitNode() can build the part
  // rows, and it no-ops on a node that is already split.
  function restoreSplitState() {
    for (var i = 0; i < nodesModel.count; i++) {
      var row = nodesModel.get(i)
      if (row.split || row.splitOriginSerial) continue
      if (root.positions[row.name] && root.positions[row.name].split) root.splitNode(row.serial)
    }
  }

  // Keeps each split part's `ports` in sync with its live origin row, and
  // auto-combines a part whose origin vanished or lost all its ports.
  function syncSplitParts() {
    var changed = false
    for (var i = nodesModel.count - 1; i >= 0; i--) {
      var row = nodesModel.get(i)
      if (!row.splitOriginSerial) continue
      var originIdx = PwDumpModel.findRowIndex(nodesModel, row.splitOriginSerial)
      if (originIdx < 0) { nodesModel.remove(i); changed = true; continue }

      var originPorts = root.rowPorts(nodesModel.get(originIdx))
      var filtered = originPorts.filter(function(p) { return p.direction === row.splitRole })
      if (filtered.length === 0) {
        nodesModel.setProperty(originIdx, "split", false)
        nodesModel.remove(i)
        changed = true
        continue
      }
      nodesModel.setProperty(i, "ports", JSON.stringify(filtered))
      changed = true
    }
    if (changed) { root.rebuildPortIndex(); root.positionRevision++ }
  }

  function openNodeMenu(serial, menuX, menuY) {
    var row = root.findNodeRowBySerial(serial)
    if (!row) return
    var entries = GraphLogic.nodeMenuModel(row, root.rowPorts(row)).map(function(item) {
      if (item.combine) return { label: item.label, action: function() { root.combineNode(serial) } }
      return { label: item.label, enabled: item.enabled, action: function() {
        root.splitNode(serial)
        var parts = GraphLogic.splitPartSerials(serial)
        root.scheduleOverlapResolve(root.allNodeSerialsExcept([parts.input, parts.output]))
      } }
    })
    contextMenu.openAt(menuX, menuY, entries)
  }

  // Lists every connection of `serials`; a pair's entries name their own
  // port, since the two can be linked to different places.
  function openPortMenu(serials, direction, menuX, menuY) {
    var conns = GraphLogic.portConnections(serials, direction, root.linkRows(),
      root.findPortBySerial, root.findNodeRowByPortSerial)
    var entries = GraphLogic.portMenuModel(conns).map(function(row) {
      if (row.disconnect) {
        return { label: row.label, action: function() { root.disconnectLink(row.disconnect.linkSerial) } }
      }
      if (row.disconnectAll) {
        return { label: row.label, action: function() {
          for (var j = 0; j < conns.length; j++) {
            if (conns[j].outId !== null && conns[j].inId !== null) root.queueDisconnect(conns[j].outId, conns[j].inId)
          }
        } }
      }
      return row
    })
    contextMenu.openAt(menuX, menuY, entries)
  }

  function beginConnect(serials, direction, cx, cy) {
    root.connecting = true
    root.connectFromSerials = serials
    root.connectFromDirection = direction
    root.updateConnect(cx, cy)
  }

  function updateConnect(cx, cy) {
    if (!root.connecting) return
    root.connectCursorX = cx
    root.connectCursorY = cy
    var target = root.nearestDropTarget(cx, cy)
    var plan = target ? root.linkPlan(root.connectFromSerials, target) : null
    root.dropTargetSerials = plan ? target : []
    root.connectUnlinks = !!plan && plan.unlink
    root.connectHint = plan ? root.describeLinkPlan(plan) : ""
    root.connectPreview = plan ? root.planPreview(plan) : root.cursorPreview(cx, cy)
  }

  // panArea's (unscaled) frame to the canvas's.
  function viewToCanvas(x, y) {
    return GraphLogic.viewToCanvas(x, y, root.offsetX, root.offsetY, root.zoomLevel)
  }

  function finishConnect(cx, cy) {
    if (!root.connecting) return
    var target = root.nearestDropTarget(cx, cy)
    root.connecting = false
    root.dropTargetSerials = []
    root.connectPreview = []
    root.connectHint = ""
    if (target) root.toggleLinks(root.connectFromSerials, target)
  }

  function previewSegment(from, to) {
    return { x1: from.x, y1: from.y, x2: to.x, y2: to.y }
  }

  // Snapped: one curve per link the drop would make.
  function planPreview(plan) {
    return plan.pairs.map(function(pair) {
      return root.previewSegment(root.portPos(pair[0].serial), root.portPos(pair[1].serial))
    })
  }

  // Not snapped: a curve from each dragged port to the cursor, drawn
  // output-to-input so it bends the way a real link would.
  function cursorPreview(cx, cy) {
    var cursor = { x: cx, y: cy }
    var fromOutput = root.connectFromDirection === "output"
    return root.connectFromSerials.map(function(serial) {
      var pos = root.portPos(serial)
      return fromOutput ? root.previewSegment(pos, cursor) : root.previewSegment(cursor, pos)
    })
  }

  // Port serials of the visible port or pair nearest (cx, cy) on the other
  // side of the connection, or null if none is within dropReach. Pairs go
  // first so a dot, the more specific target, wins a tie with its pill.
  function nearestDropTarget(cx, cy) {
    var candidates = []
    for (var gkey in root.groupHandles) {
      var group = root.groupHandles[gkey]
      if (!group || !group.visible) continue
      candidates.push({ serials: group.portSerials, direction: group.direction, dist: group.canvasDistance(cx, cy) })
    }
    for (var key in root.portHandles) {
      var serial = parseInt(key)
      var port = root.findPortBySerial(serial)
      if (!port) continue
      var handle = root.portHandles[key]
      var radius = handle.visible ? handle.width / 2 : 0
      var pos = root.portPos(serial)
      var centerDist = GeometryUtils.distanceToSegment(cx, cy, pos.x, pos.y, pos.x, pos.y)
      candidates.push({ serials: [serial], direction: port.direction, dist: Math.max(0, centerDist - radius) })
    }
    return GraphLogic.nearestDrop(candidates, root.connectFromDirection, root.dropReach)
  }

  // What dropping group A onto group B (a port or a stereo pair each) does:
  // links them channel by channel, or a mono port to both channels. As in
  // Patchance, a drop onto a group that is already fully linked unlinks it.
  // {pairs: [[output, input]...], unlink}, or null if they can't link.
  function linkPlan(serialsA, serialsB) {
    return GraphLogic.linkPlan(serialsA.map(root.findPortBySerial), serialsB.map(root.findPortBySerial), root.isLinked)
  }

  function describeLinkPlan(plan) {
    return GraphLogic.describeLinkPlan(plan)
  }

  function toggleLinks(serialsA, serialsB) {
    var plan = root.linkPlan(serialsA, serialsB)
    if (!plan) return
    var commands = GraphLogic.linkCommands(plan, root.isLinked)
    for (var i = 0; i < commands.length; i++) root.queuePwLink(commands[i])
  }

  function isLinked(outputSerial, inputSerial) {
    return GraphLogic.isLinked(root.linkRows(), outputSerial, inputSerial)
  }

  function disconnectLink(linkSerial) {
    for (var i = 0; i < linksModel.count; i++) {
      var link = linksModel.get(i)
      if (link.serial !== linkSerial) continue
      var outPort = findPortBySerial(link.outputPortSerial)
      var inPort = findPortBySerial(link.inputPortSerial)
      if (outPort && inPort) root.queueDisconnect(outPort.id, inPort.id)
      return
    }
  }

  function queueDisconnect(outId, inId) {
    root.queuePwLink(GraphLogic.pwLinkArgs(outId, inId, true))
  }

  // A stereo connect or "Disconnect all" is several pw-link calls; they
  // run one at a time, in order.
  CommandQueue { id: pwLinkQueue }

  function queuePwLink(argv) {
    pwLinkQueue.enqueue(argv)
  }

  MouseArea {
    id: panArea
    anchors.fill: parent
    // Middle drags the canvas; left clicks a link off or drags a selection.
    // A connect drag is one too: a port handle starts it and lets the press
    // through to here. Owning the left press keeps the mouse grab until the
    // left release, so a middle-button pan mid-drag can't end it.
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    property real pressedX: 0
    property real pressedY: 0
    property real originOffsetX: 0
    property real originOffsetY: 0
    property bool panning: false
    property bool selecting: false
    // This left press is a connect drag, not a click or a selection.
    property bool connectDrag: false

    function followConnect(mouse) {
      var cursor = root.viewToCanvas(mouse.x, mouse.y)
      root.updateConnect(cursor.x, cursor.y)
    }

    onPressed: function(mouse) {
      pressedX = mouse.x; pressedY = mouse.y
      originOffsetX = root.offsetX; originOffsetY = root.offsetY
      panning = mouse.button === Qt.MiddleButton
      selecting = false
      if (mouse.button === Qt.LeftButton) connectDrag = root.connecting
    }
    onPositionChanged: function(mouse) {
      if (!pressed) return
      if (panning) {
        root.offsetX = originOffsetX + (mouse.x - pressedX)
        root.offsetY = originOffsetY + (mouse.y - pressedY)
      }
      if (connectDrag) {
        followConnect(mouse)
        return
      }
      if (panning) return
      if (!selecting) {
        var ddx = mouse.x - pressedX
        var ddy = mouse.y - pressedY
        if (Math.sqrt(ddx * ddx + ddy * ddy) < root.dragThreshold) return
        selecting = true
      }
      root.updateSelectionRect(pressedX, pressedY, mouse.x, mouse.y)
    }
    onReleased: function(mouse) {
      if (connectDrag && mouse.button === Qt.LeftButton) {
        var cursor = root.viewToCanvas(mouse.x, mouse.y)
        root.finishConnect(cursor.x, cursor.y)
      }
      if (mouse.button === Qt.MiddleButton) {
        if (panning) root.viewMoved()
        panning = false
      }
      if (selecting) {
        root.finishSelectionRect()
        selecting = false
      }
    }
    onClicked: function(mouse) {
      if (mouse.button !== Qt.LeftButton || connectDrag) return
      // The end of a drag isn't a click.
      var dx = mouse.x - pressedX
      var dy = mouse.y - pressedY
      if (Math.sqrt(dx * dx + dy * dy) > root.dragThreshold) return

      var point = root.viewToCanvas(mouse.x, mouse.y)
      var hitSerial = GraphLogic.linkAtPoint(root.linkRows(), point.x, point.y, root.portPosOrNull, 10 / root.zoomLevel)
      if (hitSerial >= 0) root.disconnectLink(hitSerial)
      root.clearSelection()
    }
    onWheel: function(wheel) {
      var factor = wheel.angleDelta.y > 0 ? 1.1 : (1 / 1.1)
      var nextZoom = PositionStore.clampZoom(root.zoomLevel * factor)
      var next = GeometryUtils.zoomAtPoint(wheel.x, wheel.y, root.offsetX, root.offsetY, root.zoomLevel, nextZoom)
      root.offsetX = next.x
      root.offsetY = next.y
      root.zoomLevel = nextZoom
      root.viewMoved()
      // The cursor sits over a different canvas point now.
      if (panArea.connectDrag) panArea.followConnect(wheel)
    }
  }

  Item {
    id: canvasItem
    x: root.offsetX
    y: root.offsetY
    scale: root.zoomLevel
    // zoomAtPoint assumes scaling about (0,0).
    transformOrigin: Item.TopLeft
    width: 6000
    height: 4500

    LinkLayer {
      anchors.fill: parent
      linksModel: root.linksModel
      graphView: root
    }

    Repeater {
      id: nodesRepeater
      model: root.nodesModel
      delegate: NodeItem {
        portHandles: root.portHandles
        nodeItems: root.nodeItems
        canvasRoot: canvasItem
        graphView: root
        draggingSerial: root.draggingNodeSerial
        selectedSerials: root.selectedSerials
        fontFamily: root.fontFamily
        onDragStarted: function(serial) { root.beginNodeDrag(serial) }
        onDragMoved: function(dx, dy) { root.applyNodeDrag(dx, dy) }
        onDragEnded: root.endNodeDrag()
        onNodeClicked: function(serial) { root.selectNode(serial) }
        onNodeDoubleClicked: function(serial) { root.toggleFold(serial) }
        onPortPressed: function(serials, direction, cx, cy) { root.beginConnect(serials, direction, cx, cy) }
        onPortContextMenu: function(serials, direction, menuX, menuY) { root.openPortMenu(serials, direction, menuX, menuY) }
        onHeaderContextMenu: function(menuX, menuY) { root.openNodeMenu(model.serial, menuX, menuY) }
      }
    }
  }

  // Outside canvasItem: the selection rect is in screen space.
  Rectangle {
    visible: root.selectionActive
    x: root.selectionX1
    y: root.selectionY1
    width: root.selectionX2 - root.selectionX1
    height: root.selectionY2 - root.selectionY1
    color: "transparent"
    border.width: 1
    border.color: Commons.Color.accent

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.accent
      opacity: 0.15
    }
  }

  // What the pending drop will do, by the cursor (screen space). It sits
  // on the outer side of the target's edge, off the target's port labels:
  // left of an input, right of an output.
  Rectangle {
    readonly property real cursorX: root.connectCursorX * root.zoomLevel + root.offsetX
    readonly property real gap: Style.space(14)
    visible: root.connecting && root.connectHint !== ""
    x: root.connectFromDirection === "output" ? cursorX - width - gap : cursorX + gap
    y: root.connectCursorY * root.zoomLevel + root.offsetY - height / 2
    width: hintText.implicitWidth + Style.space(16)
    height: hintText.implicitHeight + Style.space(8)
    radius: Style.cornerRadius
    color: Commons.Color.menu.background
    border.width: 1
    border.color: root.connectUnlinks ? Commons.Color.urgent : Commons.Color.menu.border

    Text {
      id: hintText
      anchors.centerIn: parent
      text: root.connectHint
      color: root.connectUnlinks ? Commons.Color.urgent : Commons.Color.popups.text
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }
  }

  PanelContextMenu {
    id: contextMenu
  }
}
