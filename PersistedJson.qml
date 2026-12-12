import QtQuick
import Quickshell.Io

// A JSON state file shared by every panel instance: reloads when another
// instance writes it, and debounces local saves. While a save is pending,
// memory is newer than the file, so loads are ignored until it lands. A
// save before `path` is known (the state dir isn't made yet) waits for it.
QtObject {
  id: root

  required property string path
  // Returns the text to write.
  required property var serialize
  property int debounceMs: 400
  property bool pendingWrite: false

  signal loaded(string text)

  function save() {
    root.saveDebounce.restart()
  }

  function saveNow() {
    root.saveDebounce.stop()
    root.write()
  }

  function write() {
    if (root.file.path === "") {
      root.pendingWrite = true
      return
    }
    root.pendingWrite = false
    root.file.setText(root.serialize())
  }

  // Deferred: onPathChanged and the FileView's own `path: root.path` binding
  // both react to root.path changing, in unspecified handler order. callLater
  // runs write() after bindings have settled, so file.path is never stale
  // when write() checks it (and a load that lands in between still finds
  // pendingWrite set, so it's ignored).
  onPathChanged: if (root.path !== "" && root.pendingWrite) Qt.callLater(root.write)

  property FileView file: FileView {
    path: root.path
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: if (!root.saveDebounce.running && !root.pendingWrite) root.loaded(text())
  }

  property Timer saveDebounce: Timer {
    interval: root.debounceMs
    onTriggered: root.write()
  }
}
