import QtQuick
import QtTest
import "../graph/GraphLogic.js" as GraphLogic

TestCase {
  name: "GraphLogic"

  function lookup(table) {
    return function(serial) { return table[serial] || null }
  }

  // ---- linkAtPoint ----

  readonly property var twoLinks: [
    { serial: 1, outputPortSerial: 10, inputPortSerial: 11 },
    { serial: 2, outputPortSerial: 30, inputPortSerial: 31 }
  ]
  readonly property var endpoints: ({
    10: { x: 0, y: 0 }, 11: { x: 100, y: 0 }, 30: { x: 0, y: 8 }, 31: { x: 100, y: 8 }
  })

  function test_linkAtPoint() {
    compare(GraphLogic.linkAtPoint(twoLinks, 50, -3, lookup(endpoints), 10), 1)
    // Nearest wins: y=5 is 5 from link 1 and 3 from link 2.
    compare(GraphLogic.linkAtPoint(twoLinks, 50, 5, lookup(endpoints), 10), 2)
    compare(GraphLogic.linkAtPoint(twoLinks, 50, 40, lookup(endpoints), 10), -1)
  }

  // Bug 2: a link whose handles are missing isn't drawn, so a click near the
  // canvas origin, where missing endpoints used to sit, must not hit it.
  function test_linkAtPointSkipsLinksWithoutEndpoints() {
    var links = [{ serial: 7, outputPortSerial: 70, inputPortSerial: 71 }]
    compare(GraphLogic.linkAtPoint(links, 1, 1, lookup({}), 10), -1)
    compare(GraphLogic.linkAtPoint(links, 1, 1, lookup({ 70: { x: 0, y: 0 } }), 10), -1)
  }

  // ---- port menu ----

  readonly property var ports: ({
    10: { serial: 10, id: 31, name: "output_FL" },
    11: { serial: 11, id: 32, name: "output_FR" },
    20: { serial: 20, id: 41, name: "playback_FL" }
  })
  readonly property var nodesByPort: ({ 10: { name: "firefox", description: "" }, 20: { name: "alsa", description: "USB Audio" } })
  readonly property var menuLinks: [{ serial: 1, outputPortSerial: 10, inputPortSerial: 20 }]

  function test_connectionsForPort() {
    compare(GraphLogic.connectionsForPort(menuLinks, 10, "output", lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "playback_FL (USB Audio)" }])
    compare(GraphLogic.connectionsForPort(menuLinks, 20, "input", lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "output_FL (firefox)" }])
    compare(GraphLogic.connectionsForPort(menuLinks, 11, "output", lookup(ports), lookup(nodesByPort)), [])
    compare(GraphLogic.connectionsForPort(menuLinks, 10, "output", lookup({ 10: ports[10] }), lookup({})),
      [{ linkSerial: 1, outId: 31, inId: null, label: "port" }])
  }

  function test_portConnectionsPrefixesPairs() {
    compare(GraphLogic.portConnections([10, 11], "output", menuLinks, lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "output_FL ↔ playback_FL (USB Audio)" }])
    compare(GraphLogic.portConnections([10], "output", menuLinks, lookup(ports), lookup(nodesByPort))[0].label,
      "playback_FL (USB Audio)")
  }

  // Bug 1: a pair whose port vanished used to throw on `.name` of null.
  function test_portConnectionsSkipsVanishedPorts() {
    compare(GraphLogic.portConnections([10, 99], "output", menuLinks, lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "output_FL ↔ playback_FL (USB Audio)" }])
  }

  function test_portMenuModel() {
    compare(GraphLogic.portMenuModel([]), [{ label: "No connections", enabled: false }])
    var conn = { linkSerial: 1, outId: 31, inId: 41, label: "x" }
    compare(GraphLogic.portMenuModel([conn]), [
      { label: "Disconnect from x", disconnect: conn },
      { separator: true },
      { label: "Disconnect all", disconnectAll: true }
    ])
  }

  // ---- drag and selection ----

  function test_beginDrag() {
    var rows = { 1: { x: 10, y: 20 }, 2: { x: 30, y: 40 } }
    var selected = [1, 2]
    var drag = GraphLogic.beginDrag(selected, 2, lookup(rows))
    verify(drag.selection === selected)
    compare(drag.origins, { 1: { x: 10, y: 20 }, 2: { x: 30, y: 40 } })
    compare(GraphLogic.beginDrag(selected, 3, lookup(rows)), { selection: [3], origins: {} })
  }

  function test_draggedPositions() {
    compare(GraphLogic.draggedPositions({ "1": { x: 10, y: 20 }, "-4": { x: 0, y: 0 } }, 5, -5),
      { "1": { x: 15, y: 15 }, "-4": { x: 5, y: -5 } })
  }

  function test_viewToCanvasAndRects() {
    compare(GraphLogic.viewToCanvas(110, 60, 10, 20, 2), { x: 50, y: 20 })
    compare(GraphLogic.normalizedRect(10, 5, 2, 8), { x1: 2, y1: 5, x2: 10, y2: 8 })
    var boxes = [
      { serial: 1, x: 0, y: 0, width: 10, height: 10, visible: true },
      { serial: 2, x: 50, y: 50, width: 10, height: 10, visible: true },
      { serial: 3, x: 0, y: 0, width: 10, height: 10, visible: false }
    ]
    compare(GraphLogic.nodesInRect(boxes, { x1: 5, y1: 5, x2: 20, y2: 20 }), [1])
    compare(GraphLogic.nodesInRect(boxes, { x1: 100, y1: 100, x2: 120, y2: 120 }), [])
  }

  function test_mergePinned() {
    compare(GraphLogic.mergePinned(null, [1, 2]), [1, 2])
    compare(GraphLogic.mergePinned([1, 2, 3], [2, 3, 4]), [2, 3])
  }

  // Bug 3: serials restart with PipeWire, so nothing that names nodes by
  // serial may survive a restart.
  function test_resetTransientState() {
    compare(GraphLogic.resetTransientState(),
      { selectedSerials: [], dragOrigins: {}, draggingNodeSerial: -1, pendingPinnedSerials: null })
    verify(GraphLogic.resetTransientState().selectedSerials !== GraphLogic.resetTransientState().selectedSerials)
  }

  // ---- split / combine ----

  readonly property var fx: ({ serial: 5, name: "n", description: "Mic FX", x: 100, y: 50, split: false, splitOriginSerial: 0 })
  readonly property var fxPorts: [{ direction: "input", serial: 1 }, { direction: "output", serial: 2 }]

  function test_splitPartSerials() {
    compare(GraphLogic.splitPartSerials(5), { input: -10, output: -11 })
  }

  function test_splitPlan() {
    compare(GraphLogic.splitPlan(fx, fxPorts, {}, 260), {
      inputName: "Mic FX (Inputs)", outputName: "Mic FX (Outputs)",
      inputs: [fxPorts[0]], outputs: [fxPorts[1]],
      inputPos: { x: 100, y: 50 }, outputPos: { x: 360, y: 50 }
    })
    compare(GraphLogic.splitPlan(fx, fxPorts, { "Mic FX (Outputs)": { x: 1, y: 2, folded: true } }, 260).outputPos, { x: 1, y: 2 })
    compare(GraphLogic.splitPlan(Object.assign({}, fx, { description: "" }), fxPorts, {}, 260).inputName, "n (Inputs)")
    compare(GraphLogic.splitPlan(fx, [fxPorts[0]], {}, 260), null)
    compare(GraphLogic.splitPlan(Object.assign({}, fx, { split: true }), fxPorts, {}, 260), null)
    compare(GraphLogic.splitPlan(Object.assign({}, fx, { splitOriginSerial: 3 }), fxPorts, {}, 260), null)
  }

  function test_nodeMenuModel() {
    compare(GraphLogic.nodeMenuModel({ splitOriginSerial: 5 }, []), [{ label: "Combine", combine: true }])
    compare(GraphLogic.nodeMenuModel(fx, fxPorts), [{ label: "Split", enabled: true, split: true }])
    compare(GraphLogic.nodeMenuModel(fx, [fxPorts[0]]), [{ label: "Split", enabled: false, split: true }])
  }

  // ---- connecting ----

  function test_nearestDrop() {
    var candidates = [
      { serials: [1, 2], direction: "input", dist: 5 },
      { serials: [1], direction: "input", dist: 5 },
      { serials: [9], direction: "output", dist: 0 }
    ]
    // Same-side ports don't count; a tie goes to the later (the single dot).
    compare(GraphLogic.nearestDrop(candidates, "output", 24), [1])
    compare(GraphLogic.nearestDrop([{ serials: [1], direction: "input", dist: 30 }], "output", 24), null)
    compare(GraphLogic.nearestDrop([], "output", 24), null)
  }

  function stereo(direction, base) {
    return [
      { serial: base, id: base + 10, direction: direction, channel: "FL", name: "p_FL", nodeId: base, group: "" },
      { serial: base + 1, id: base + 11, direction: direction, channel: "FR", name: "p_FR", nodeId: base, group: "" }
    ]
  }

  function test_linkPlan() {
    var outs = stereo("output", 1), ins = stereo("input", 3)
    var none = function() { return false }
    var all = function() { return true }
    compare(GraphLogic.linkPlan(outs, ins, none), { pairs: [[outs[0], ins[0]], [outs[1], ins[1]]], unlink: false })
    compare(GraphLogic.linkPlan(ins, outs, none).pairs[0], [outs[0], ins[0]])
    compare(GraphLogic.linkPlan(outs, ins, all).unlink, true)
    compare(GraphLogic.linkPlan(outs, outs, none), null)
    compare(GraphLogic.linkPlan([outs[0], null], ins, none), null)
    compare(GraphLogic.linkPlan([], ins, none), null)
  }

  function test_describeLinkPlan() {
    var outs = stereo("output", 1), ins = stereo("input", 3)
    compare(GraphLogic.describeLinkPlan({ pairs: [[outs[0], ins[0]], [outs[1], ins[1]]], unlink: false }), "Connect FL → FL, FR → FR")
    compare(GraphLogic.describeLinkPlan({ pairs: [[{ name: "mono", channel: "" }, ins[0]]], unlink: true }), "Disconnect mono → FL")
  }

  function test_linkCommands() {
    var outs = stereo("output", 1), ins = stereo("input", 3)
    var plan = { pairs: [[outs[0], ins[0]], [outs[1], ins[1]]], unlink: false }
    compare(GraphLogic.pwLinkArgs(11, 13, false), ["pw-link", "11", "13"])
    compare(GraphLogic.pwLinkArgs(11, 13, true), ["pw-link", "-d", "11", "13"])
    compare(GraphLogic.linkCommands(plan, function() { return false }), [["pw-link", "11", "13"], ["pw-link", "12", "14"]])
    compare(GraphLogic.linkCommands(plan, function(o) { return o === 1 }), [["pw-link", "12", "14"]])
    compare(GraphLogic.linkCommands({ pairs: plan.pairs, unlink: true }, function() { return true }),
      [["pw-link", "-d", "11", "13"], ["pw-link", "-d", "12", "14"]])
  }

  function test_isLinked() {
    var links = [{ outputPortSerial: 1, inputPortSerial: 3 }]
    verify(GraphLogic.isLinked(links, 1, 3))
    verify(!GraphLogic.isLinked(links, 3, 1))
  }

  // ---- saved layout ----

  function test_savedLayoutChanges() {
    var rows = [
      { serial: 1, name: "a", x: 0, y: 0, folded: false, split: false },
      { serial: 2, name: "b", x: 5, y: 5, folded: true, split: false },
      { serial: 3, name: "c", x: 0, y: 0, folded: false, split: true },
      { serial: 4, name: "d", x: 0, y: 0, folded: false, split: false }
    ]
    var positions = { a: { x: 10, y: 20 }, b: { x: 5, y: 5 }, c: {}, d: { x: 9, y: 9 } }
    compare(GraphLogic.savedLayoutChanges(rows, positions, { 4: { x: 0, y: 0 } }), {
      moves: [{ index: 0, x: 10, y: 20 }],
      folds: [{ index: 1, folded: false }],
      toCombine: [3]
    })
  }
}
