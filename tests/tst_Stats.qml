import QtQuick
import QtTest
import "../panel/Stats.js" as Stats

TestCase {
  name: "Stats"

  readonly property var graphs: ({
    50: { id: 50, name: "Dummy", nodes: [1], rate: 48000, quantum: 256 },
    30: { id: 30, name: "alsa_output", nodes: [1, 2], rate: 48000, quantum: 1024 }
  })
  // Pipewire.nodes can hold null entries while the service updates.
  readonly property var nodes: [null, { id: 30, description: "USB Audio 4x4" }]

  function test_sortedGraphs() {
    compare(Stats.sortedGraphs(graphs).map(function(g) { return g.id }), [30, 50])
    compare(Stats.sortedGraphs({}), [])
  }

  function test_clockLabel() {
    compare(Stats.clockLabel(graphs[30], nodes), "USB Audio 4x4")
    compare(Stats.clockLabel(graphs[50], nodes), "Dummy")
    compare(Stats.clockLabel(graphs[30], [{ id: 30, nickname: "Nick" }]), "Nick")
  }

  function test_perClockAndShared() {
    var sorted = Stats.sortedGraphs(graphs)
    var quantum = function(g) { return g.quantum }
    var rate = function(g) { return g.rate }
    compare(Stats.perClockLines(sorted, nodes, quantum), "USB Audio 4x4: 1024\nDummy: 256")
    compare(Stats.sharedOrPerClock(sorted, nodes, quantum), "USB Audio 4x4: 1024\nDummy: 256")
    compare(Stats.sharedOrPerClock(sorted, nodes, rate), "All clocks: 48000")
    compare(Stats.sharedOrPerClock([], nodes, rate), "")
  }

  function test_meterAllowed() {
    compare(Stats.MIN_METER_CYCLE_SECONDS, 0.004)
    verify(Stats.meterAllowed(true, { rate: 48000, quantum: 256 }))
    verify(!Stats.meterAllowed(true, { rate: 48000, quantum: 128 }))
    verify(!Stats.meterAllowed(true, { rate: 192000, quantum: 256 }))
    verify(!Stats.meterAllowed(true, { rate: 0, quantum: 256 }))
    verify(!Stats.meterAllowed(true, null))
    verify(!Stats.meterAllowed(false, { rate: 48000, quantum: 1024 }))
  }

  function test_xrunTip() {
    var sorted = Stats.sortedGraphs(graphs)
    var xruns = function(g) { return { 30: 2, 50: 0 }[g.id] }
    compare(Stats.xrunTip(sorted, nodes, xruns, 5),
      "USB Audio 4x4: 2\nDummy: 0\nIdle or removed nodes: 3\nClick to reset (r)")
    compare(Stats.xrunTip(sorted, nodes, xruns, 2), "USB Audio 4x4: 2\nDummy: 0\nClick to reset (r)")
    compare(Stats.xrunTip([], nodes, xruns, 0), "Click to reset (r)")
  }
}
