pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "PwProfilerModel.js" as PwProfilerModel

// Samples pw-profiler once a second; it reports every graph cycle, so a
// short sample is enough. One instance for the whole shell, so every
// monitor's panel shows the same xrun ledger, and it survives the panels
// closing. Its reset point is saved to `baselinePath` so it survives a
// shell restart too.
Singleton {
  id: root

  // Panels currently showing profiler data; sampling runs while any is.
  property var users: []
  readonly property bool running: users.length > 0
  property string baselinePath: ""
  property var graphs: ({})
  property real maxLoad: 0
  property bool available: false
  property var xrunLedger: PwProfilerModel.newXrunLedger()
  property int xrunTotal: 0
  // Bumped when the ledger changes, for bindings that read it.
  property int xrunRevision: 0

  function setInUse(user, inUse) {
    var others = root.users.filter(function(u) { return u !== user })
    root.users = inUse ? others.concat([user]) : others
  }

  function graphXruns(graph) {
    var _dep = root.xrunRevision
    return PwProfilerModel.graphXruns(root.xrunLedger, graph)
  }

  function resetXruns() {
    PwProfilerModel.resetXruns(root.xrunLedger)
    baselineFile.saveNow()
    root.updateXrunTotal()
  }

  PersistedJson {
    id: baselineFile
    path: root.baselinePath
    serialize: function() { return PwProfilerModel.serializeBaseline(root.xrunLedger) }
    onLoaded: function(text) {
      PwProfilerModel.restoreBaseline(root.xrunLedger, text)
      root.updateXrunTotal()
    }
  }

  function updateXrunTotal() {
    root.xrunTotal = PwProfilerModel.totalXruns(root.xrunLedger)
    root.xrunRevision++
  }

  Process {
    id: proc
    command: ["pw-profiler", "-J", "-n", "10"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parsed = PwProfilerModel.parseProfiler(text)
        if (!parsed) return
        PwProfilerModel.recordXruns(root.xrunLedger, parsed.byId)
        root.graphs = parsed.byId
        root.maxLoad = parsed.max
        root.available = true
        root.updateXrunTotal()
      }
    }
  }

  Timer {
    interval: 1000
    running: root.running
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!proc.running) proc.running = true
  }
}
