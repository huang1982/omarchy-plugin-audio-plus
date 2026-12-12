import QtQuick
import Quickshell.Io
import "CommandQueue.js" as Queue

// Runs commands through one Process, one at a time (see CommandQueue.js
// for keyed commands). A QtObject, so it takes no space in a layout.
QtObject {
  id: root

  // After each command ends, whether it worked or not.
  signal finished()

  property var queue: Queue.newQueue()

  function enqueue(argv, key) {
    Queue.enqueue(root.queue, argv, key)
    root.runNext()
  }

  function runNext() {
    if (root.proc.running) return
    var argv = Queue.take(root.queue)
    if (!argv) return
    root.proc.command = argv
    root.proc.running = true
  }

  property Process proc: Process {
    onRunningChanged: if (!running) {
      root.finished()
      root.runNext()
    }
  }
}
