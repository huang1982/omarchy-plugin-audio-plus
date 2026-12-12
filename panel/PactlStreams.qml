import QtQuick
import Quickshell.Io
import "../Model.js" as Model

// pactl's view of one stream direction: which sink/source each stream is
// routed to and whether it belongs to an app (has a client).
Item {
  id: pactlStreams
  required property var panel
  required property string listName
  required property string targetKey
  required property var candidates

  property var routing: ({})
  property var isClient: ({})
  // Serials that existed when the last read started; a stream outside
  // this set hasn't been classified yet.
  property var covered: ({})
  property bool loaded: false
  property var reading: ({})
  property bool rereadQueued: false

  function refresh() {
    if (proc.running) { rereadQueued = true; return }
    var serials = {}
    for (var i = 0; i < candidates.length; i++) serials[Model.nodeSerial(candidates[i])] = true
    reading = serials
    proc.running = true
  }

  // New streams get classified now, not on the next periodic read.
  onCandidatesChanged: if (pactlStreams.panel.opened) refresh()

  Process {
    id: proc
    command: ["pactl", "-f", "json", "list", pactlStreams.listName]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        pactlStreams.routing = Model.parseStreamRouting(text, pactlStreams.targetKey)
        pactlStreams.isClient = Model.parseStreamClientMap(text)
        pactlStreams.covered = pactlStreams.reading
        pactlStreams.loaded = true
      }
    }
    onExited: if (pactlStreams.rereadQueued) { pactlStreams.rereadQueued = false; pactlStreams.refresh() }
  }
}
