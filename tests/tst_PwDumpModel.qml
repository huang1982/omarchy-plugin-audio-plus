import QtQuick
import QtTest
import "../graph/PwDumpModel.js" as PwDumpModel

TestCase {
  name: "PwDumpModel"

  ListModel { id: nodesModel }
  ListModel { id: linksModel }

  function init() {
    nodesModel.clear()
    linksModel.clear()
  }

  readonly property string dump: JSON.stringify([
    { id: 30, type: "PipeWire:Interface:Node", info: { props: {
      "object.serial": 100, "node.name": "alsa_output.usb", "node.description": "USB Audio", "media.class": "Audio/Sink" } } },
    { id: 31, type: "PipeWire:Interface:Port", info: { direction: "input", props: {
      "object.serial": 101, "port.name": "playback_FL", "node.id": 30, "audio.channel": "FL",
      "format.dsp": "32 bit float mono audio" } } },
    { id: 32, type: "PipeWire:Interface:Port", info: { direction: "input", props: {
      "object.serial": 102, "port.name": "playback_FR", "node.id": 30, "audio.channel": "FR" } } },
    { id: 40, type: "PipeWire:Interface:Node", info: { props: {
      "object.serial": 200, "node.name": "firefox", "media.class": "Stream/Output/Audio" } } },
    { id: 41, type: "PipeWire:Interface:Port", info: { direction: "output", props: {
      "object.serial": 201, "port.name": "output_FL", "node.id": 40, "audio.channel": "FL" } } },
    { id: 50, type: "PipeWire:Interface:Link", info: { state: "active",
      "output-node-id": 40, "output-port-id": 41, "input-node-id": 30, "input-port-id": 31,
      props: { "object.serial": 300 } } },
    { id: 51, type: "PipeWire:Interface:Link", info: { state: "active",
      "output-port-id": 99, "input-port-id": 31, props: { "object.serial": 301 } } },
    { id: 1, type: "PipeWire:Interface:Core", info: { props: { "object.serial": 0 } } },
    { id: 2, type: "PipeWire:Interface:Node" }
  ])

  function test_parseDump() {
    var snap = PwDumpModel.parseDump(dump)
    compare(snap.maxSerial, 301)
    compare(snap.nodes.length, 2)
    compare(snap.nodes[0], {
      serial: 100, name: "alsa_output.usb", description: "USB Audio", mediaClass: "Audio/Sink",
      ports: [
        { serial: 101, id: 31, name: "playback_FL", direction: "input", nodeId: 30, channel: "FL", group: "", audio: true },
        { serial: 102, id: 32, name: "playback_FR", direction: "input", nodeId: 30, channel: "FR", group: "", audio: true }
      ]
    })
    compare(snap.nodes[1].name, "firefox")
    // Link 51's output port is unknown, so it's dropped.
    compare(snap.links, [{ serial: 300, id: 50, state: "active", outputPortSerial: 201, inputPortSerial: 101 }])
    compare(snap.portIndex[101], { id: 31, name: "playback_FL", direction: "input", nodeSerial: 100 })
  }

  function test_parseDumpRejectsBadInput() {
    compare(PwDumpModel.parseDump("nope"), null)
    compare(PwDumpModel.parseDump("{}"), null)
  }

  function test_parseDumpMergesSameDescription() {
    var text = JSON.stringify([
      { id: 1, type: "PipeWire:Interface:Node", info: { props: { "object.serial": 12, "node.name": "a", "node.description": "Mic FX", "media.class": "Audio/Source" } } },
      { id: 2, type: "PipeWire:Interface:Node", info: { props: { "object.serial": 10, "node.name": "b", "node.description": "Mic FX", "media.class": "Audio/Sink" } } },
      { id: 3, type: "PipeWire:Interface:Port", info: { direction: "output", props: { "object.serial": 13, "port.name": "output_FL", "node.id": 1 } } },
      { id: 4, type: "PipeWire:Interface:Port", info: { direction: "output", props: { "object.serial": 14, "port.name": "output_FL", "node.id": 2 } } }
    ])
    var snap = PwDumpModel.parseDump(text)
    compare(snap.nodes.length, 1)
    compare(snap.nodes[0].serial, 10)
    compare(snap.nodes[0].name, "Mic FX")
    compare(snap.nodes[0].description, "")
    compare(snap.nodes[0].ports.map(function(p) { return p.name }), ["output_FL", "output_FL #2"])
  }

  function test_mergeNodeGroup() {
    var only = { serial: 5, name: "n", description: "d", mediaClass: "m", groupKey: "d", ports: [] }
    compare(PwDumpModel.mergeNodeGroup([only]), { serial: 5, name: "n", description: "d", mediaClass: "m", ports: [] })
  }

  function test_didServerRestart() {
    verify(!PwDumpModel.didServerRestart(0, 5))
    verify(PwDumpModel.didServerRestart(10, 5))
    verify(!PwDumpModel.didServerRestart(10, 12))
  }

  function test_categoryOf() {
    compare(PwDumpModel.categoryOf("Audio/Source"), "left")
    compare(PwDumpModel.categoryOf("Stream/Input/Audio"), "left")
    compare(PwDumpModel.categoryOf("Audio/Sink"), "right")
    compare(PwDumpModel.categoryOf("Stream/Output/Audio"), "right")
    compare(PwDumpModel.categoryOf("Audio/Duplex"), "middle")
    compare(PwDumpModel.categoryOf(""), "middle")
  }

  function test_autoPosition() {
    compare(PwDumpModel.autoPosition(2, "right"), { x: 640, y: 340 })
    compare(PwDumpModel.autoPosition(0, "left"), { x: 40, y: 40 })
    compare(PwDumpModel.autoPosition(0, "bogus"), { x: 340, y: 40 })
  }

  function node(serial, name, mediaClass, ports) {
    return { serial: serial, name: name, description: "", mediaClass: mediaClass, ports: ports || [] }
  }

  function test_applyNodeDiff() {
    var a = node(1, "a", "Audio/Sink", [{ serial: 11, name: "in" }])
    var b = node(2, "b", "Audio/Source")
    PwDumpModel.applyNodeDiff(nodesModel, [a, b], { b: { x: 5, y: 6 } }, -1)
    compare(nodesModel.count, 2)
    compare(PwDumpModel.findRowIndex(nodesModel, 2), 1)
    compare(PwDumpModel.findRowIndex(nodesModel, 99), -1)
    var rowA = nodesModel.get(0)
    compare(rowA.x, 640)
    compare(rowA.y, 40)
    compare(rowA.ports, JSON.stringify(a.ports))
    compare(rowA.folded, false)
    compare(rowA.split, false)
    compare(rowA.splitOriginSerial, 0)
    compare(nodesModel.get(1).x, 5)
    compare(nodesModel.get(1).y, 6)

    // Rename a, drop b, add c: c takes the next slot in the right column.
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a2", "Audio/Sink"), node(3, "c", "Audio/Sink")], {}, -1)
    compare(nodesModel.count, 2)
    compare(nodesModel.get(0).name, "a2")
    compare(nodesModel.get(1).serial, 3)
    compare(nodesModel.get(1).y, 190)

    // A row being dragged isn't updated.
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "zzz", "Audio/Sink"), node(3, "c", "Audio/Sink")], {}, 1)
    compare(nodesModel.get(0).name, "a2")
  }

  function test_applyNodeDiffFoldOnlyEntry() {
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a", "Audio/Sink")], { a: { folded: true } }, -1)
    compare(nodesModel.get(0).x, 640)
    compare(nodesModel.get(0).folded, true)
  }

  function test_applyNodeDiffKeepsSplitParts() {
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a", "Audio/Sink")], {}, -1)
    nodesModel.append({ serial: -2, name: "a (Inputs)", description: "", mediaClass: "Audio/Sink", ports: "[]",
      x: 0, y: 0, split: false, splitOriginSerial: 1, splitRole: "input", folded: false })
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a", "Audio/Sink")], {}, -1)
    compare(nodesModel.count, 2)
  }

  function test_applyLinkDiff() {
    PwDumpModel.applyLinkDiff(linksModel, [{ serial: 9, id: 1, state: "paused", outputPortSerial: 1, inputPortSerial: 2 }])
    compare(linksModel.count, 1)
    PwDumpModel.applyLinkDiff(linksModel, [{ serial: 9, id: 1, state: "active", outputPortSerial: 1, inputPortSerial: 2 }])
    compare(linksModel.get(0).state, "active")
    PwDumpModel.applyLinkDiff(linksModel, [])
    compare(linksModel.count, 0)
  }
}
