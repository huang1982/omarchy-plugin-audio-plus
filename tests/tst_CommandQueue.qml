import QtQuick
import QtTest
import "../CommandQueue.js" as CommandQueue

TestCase {
  name: "CommandQueue"

  function test_fifo() {
    var q = CommandQueue.newQueue()
    CommandQueue.enqueue(q, ["a"])
    CommandQueue.enqueue(q, ["b"])
    CommandQueue.enqueue(q, ["a"])
    compare(CommandQueue.size(q), 3)
    compare(CommandQueue.take(q), ["a"])
    compare(CommandQueue.take(q), ["b"])
    compare(CommandQueue.take(q), ["a"])
    compare(CommandQueue.take(q), null)
    compare(CommandQueue.size(q), 0)
  }

  // A slider drag keeps only its newest value, in its first place in line.
  function test_coalescesByKey() {
    var q = CommandQueue.newQueue()
    CommandQueue.enqueue(q, ["v1"], "Master,0|playback|vol")
    CommandQueue.enqueue(q, ["sw"], "Master,0|playback|sw")
    CommandQueue.enqueue(q, ["v2"], "Master,0|playback|vol")
    compare(CommandQueue.size(q), 2)
    compare(CommandQueue.take(q), ["v2"])
    compare(CommandQueue.take(q), ["sw"])
    CommandQueue.enqueue(q, ["v3"], "Master,0|playback|vol")
    compare(CommandQueue.take(q), ["v3"])
  }

  function test_keylessEntriesNeverCoalesce() {
    var q = CommandQueue.newQueue()
    CommandQueue.enqueue(q, ["x"], "k")
    CommandQueue.enqueue(q, ["y"])
    CommandQueue.enqueue(q, ["z"])
    compare([CommandQueue.take(q), CommandQueue.take(q), CommandQueue.take(q)], [["x"], ["y"], ["z"]])
  }
}
