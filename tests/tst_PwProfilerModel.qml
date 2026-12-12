import QtQuick
import QtTest
import "../profiler/PwProfilerModel.js" as PwProfilerModel

TestCase {
  name: "PwProfilerModel"

  readonly property string sample: JSON.stringify([
    { type: "follower", id: 9, name: "orphan" },
    { type: "info", cpu_load0: 0.1, cpu_load1: 0.2, cpu_load2: 0.3 },
    { type: "clock", rate: "1/48000", duration: 1024 },
    { type: "driver", id: 30, name: "alsa_output", xrun_count: 2 },
    { type: "follower", id: 40, name: "firefox", xrun_count: 1 },
    { type: "follower", id: 41, name: "quickshell", xrun_count: 9 },
    { type: "info", cpu_load0: 0.5, cpu_load1: 0.6, cpu_load2: 0.7 },
    { type: "driver", id: 50, name: "Dummy-Driver" }
  ])

  function test_parseProfiler() {
    var parsed = PwProfilerModel.parseProfiler(sample)
    compare(parsed.max, 0.6)
    compare(parsed.byId[30], {
      id: 30, name: "alsa_output", fast: 0.1, medium: 0.2, slow: 0.3, rate: 48000, quantum: 1024,
      members: [40], nodes: [{ key: "30|alsa_output", xruns: 2 }, { key: "40|firefox", xruns: 1 }]
    })
    compare(parsed.byId[50].nodes, [{ key: "50|Dummy-Driver", xruns: 0 }])
    compare(PwProfilerModel.parseProfiler("bad"), null)
    compare(PwProfilerModel.parseProfiler("{}"), null)
  }

  function test_recordHelpers() {
    verify(PwProfilerModel.isOwnProbe({ name: "quickshell" }))
    verify(!PwProfilerModel.isOwnProbe({ name: "firefox" }))
    compare(PwProfilerModel.nodeEntry({ id: 5, name: "x", xrun_count: 3 }), { key: "5|x", xruns: 3 })
    compare(PwProfilerModel.nodeEntry({ id: 5, name: "x" }).xruns, 0)
    compare(PwProfilerModel.parseRate("1/44100"), 44100)
    compare(PwProfilerModel.parseRate("x"), 0)
  }

  function test_graphLookups() {
    var byId = PwProfilerModel.parseProfiler(sample).byId
    compare(PwProfilerModel.graphFor(byId, 40).id, 30)
    compare(PwProfilerModel.graphFor(byId, 50).id, 50)
    compare(PwProfilerModel.graphFor(byId, 99), null)
    compare(PwProfilerModel.mainGraph(byId, 50).id, 50)
    compare(PwProfilerModel.mainGraph(byId, 99).id, 30)
    compare(PwProfilerModel.nodeCount(byId), 3)
  }

  function test_xrunLedger() {
    var byId = PwProfilerModel.parseProfiler(sample).byId
    var ledger = PwProfilerModel.newXrunLedger()
    PwProfilerModel.recordXruns(ledger, byId)
    compare(PwProfilerModel.totalXruns(ledger), 3)
    compare(PwProfilerModel.graphXruns(ledger, byId[30]), 3)

    PwProfilerModel.resetXruns(ledger)
    compare(PwProfilerModel.totalXruns(ledger), 0)

    byId[30].nodes[1].xruns = 4
    PwProfilerModel.recordXruns(ledger, byId)
    compare(PwProfilerModel.nodeXruns(ledger, "40|firefox"), 3)

    // firefox recreated: its count restarts and the old ones are retired.
    byId[30].nodes[1].xruns = 1
    PwProfilerModel.recordXruns(ledger, byId)
    compare(PwProfilerModel.nodeXruns(ledger, "40|firefox"), 1)
    compare(PwProfilerModel.totalXruns(ledger), 4)
  }

  function test_baselinePersistence() {
    compare(PwProfilerModel.loadBaseline('{"a":1,"b":"x"}'), { a: 1 })
    compare(PwProfilerModel.loadBaseline("[1]"), {})
    compare(PwProfilerModel.loadBaseline("bad"), {})
    var ledger = PwProfilerModel.newXrunLedger()
    ledger.retired = 7
    PwProfilerModel.restoreBaseline(ledger, '{"k":2}')
    compare(ledger.baseline, { k: 2 })
    compare(ledger.retired, 0)
    compare(PwProfilerModel.serializeBaseline(ledger), '{"k":2}')
  }

  function test_formatting() {
    compare(PwProfilerModel.formatLoad(0.1234), "12.3%")
    compare(PwProfilerModel.formatSampleRate(48000), "48 kHz")
    compare(PwProfilerModel.formatSampleRate(44100), "44.1 kHz")
    compare(PwProfilerModel.formatSampleRate(0), "--")
    compare(PwProfilerModel.formatLatency(1024, 48000), "21.3 ms")
    compare(PwProfilerModel.formatLatency(1024, 0), "--")
  }
}
