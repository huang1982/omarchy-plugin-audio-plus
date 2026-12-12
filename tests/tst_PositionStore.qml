import QtQuick
import QtTest
import "../graph/PositionStore.js" as PositionStore

TestCase {
  name: "PositionStore"

  function test_parseLayout() {
    compare(PositionStore.parseLayout('{"a":1}'), { a: 1 })
    compare(PositionStore.parseLayout("5"), null)
    compare(PositionStore.parseLayout("null"), null)
    compare(PositionStore.parseLayout("bad"), null)
  }

  function test_load() {
    compare(PositionStore.load('{"nodes":{"a":{"x":1,"y":2,"folded":true},"b":{"split":true},"c":{"x":"1"},"d":null}}'),
      { a: { x: 1, y: 2, folded: true }, b: { split: true } })
    // Files from before the view was saved hold just the nodes map.
    compare(PositionStore.load('{"a":{"x":1,"y":2}}'), { a: { x: 1, y: 2 } })
    compare(PositionStore.load("bad"), {})
  }

  function test_hasPosition() {
    verify(PositionStore.hasPosition({ x: 1, y: 2 }))
    verify(!PositionStore.hasPosition({ x: 1 }))
    verify(!PositionStore.hasPosition(null))
  }

  function test_serialize() {
    var positions = { a: { x: 1, y: 2 } }
    var view = { zoom: 1, x: 0, y: 0 }
    compare(JSON.parse(PositionStore.serialize(positions, view)), { view: view, nodes: positions })
    compare(JSON.parse(PositionStore.serialize(positions, null)), { nodes: positions })
  }

  function test_patchesDontMutate() {
    var p = { a: { x: 1, y: 2 } }
    var folded = PositionStore.withFolded(p, "a", true)
    compare(folded.a, { x: 1, y: 2, folded: true })
    compare(p.a.folded, undefined)
    compare(PositionStore.withPosition(folded, "a", 5, 6).a, { x: 5, y: 6, folded: true })
    compare(PositionStore.withSplit({}, "b", true), { b: { split: true } })
    compare(PositionStore.withPatch({}, "c", { x: 0 }), { c: { x: 0 } })
  }

  function test_clampZoom() {
    compare(PositionStore.clampZoom(5), 2.5)
    compare(PositionStore.clampZoom(0.1), 0.3)
    compare(PositionStore.clampZoom(1), 1)
  }

  function test_loadView() {
    compare(PositionStore.loadView('{"view":{"zoom":9,"x":1,"y":2}}'), { zoom: 2.5, x: 1, y: 2 })
    compare(PositionStore.loadView('{"nodes":{}}'), null)
    compare(PositionStore.loadView('{"view":{"zoom":"1","x":1,"y":2}}'), null)
  }
}
