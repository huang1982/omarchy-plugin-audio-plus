import QtQuick
import QtTest
import "../panel/Cursor.js" as Cursor

TestCase {
  name: "Cursor"

  readonly property var tabIds: ["playback", "recording", "output", "input", "configuration", "alsa", "pwtop", "graph"]

  function ctx(count, wide) {
    return { tabIds: tabIds, contentCount: count === undefined ? 3 : count, wideView: !!wide }
  }
  function state(changes) {
    return Object.assign({ cursorActive: true, focusSection: "content", selectedIndex: 0,
      tabCursorIndex: 0, activeView: "output" }, changes || {})
  }

  function test_moveDownThroughContent() {
    compare(Cursor.move(state(), 1, ctx()).selectedIndex, 1)
    compare(Cursor.move(state({ selectedIndex: 2 }), 1, ctx()).selectedIndex, 2)
  }

  function test_moveUpFromFirstRowFocusesActiveTab() {
    var next = Cursor.move(state(), -1, ctx())
    compare(next.focusSection, "tabs")
    compare(next.tabCursorIndex, 2)
    compare(Cursor.move(state({ selectedIndex: 2 }), -1, ctx()).selectedIndex, 1)
  }

  function test_moveBetweenSections() {
    compare(Cursor.move(state({ focusSection: "tabs" }), 1, ctx()), state({ focusSection: "content", selectedIndex: 0 }))
    compare(Cursor.move(state({ focusSection: "tabs" }), 1, ctx(3, true)).focusSection, "tabs")
    compare(Cursor.move(state({ focusSection: "tabs" }), 1, ctx(0)).focusSection, "tabs")
    compare(Cursor.move(state({ focusSection: "tabs" }), -1, ctx()).focusSection, "header")
    compare(Cursor.move(state({ focusSection: "header" }), -1, ctx()).focusSection, "header")
    var down = Cursor.move(state({ focusSection: "header", tabCursorIndex: 6 }), 1, ctx())
    compare(down.focusSection, "tabs")
    compare(down.tabCursorIndex, 2)
  }

  function test_focusTabs() {
    compare(Cursor.focusTabs(state({ cursorActive: false, activeView: "graph" }), ctx()),
      state({ cursorActive: true, focusSection: "tabs", tabCursorIndex: 7, activeView: "graph" }))
  }

  // Bug 4: the mouse put the tab cursor on ALSA (5) while OUTPUT (2) is
  // active; l must step from the cursor, to PW-TOP, not to INPUT.
  function test_stepTabFromTabCursor() {
    var next = Cursor.stepTab(state({ focusSection: "tabs", tabCursorIndex: 5 }), 1, ctx())
    compare(next.activeView, "pwtop")
    compare(next.tabCursorIndex, 6)
  }

  function test_stepTabClampsAtEnds() {
    compare(Cursor.stepTab(state({ focusSection: "tabs", tabCursorIndex: 7, activeView: "graph" }), 1, ctx()).tabCursorIndex, 7)
    compare(Cursor.stepTab(state({ focusSection: "tabs", tabCursorIndex: 0, activeView: "playback" }), -1, ctx()).activeView, "playback")
  }

  function test_clamp() {
    compare(Cursor.clamp(state({ selectedIndex: 5 }), 3, ctx()).selectedIndex, 2)
    compare(Cursor.clamp(state({ selectedIndex: -1 }), 3, ctx()).selectedIndex, 0)
    compare(Cursor.clamp(state({ focusSection: "tabs", selectedIndex: 9 }), 1, ctx()), state({ focusSection: "tabs", selectedIndex: 9 }))
  }

  // Bug: 0 rows must send focus to the active tab, not just flip the
  // section flag — a stale tabCursorIndex would otherwise make h/l step
  // from the wrong tab afterward.
  function test_clampToNoRowsFocusesActiveTab() {
    var next = Cursor.clamp(state({ tabCursorIndex: 5, activeView: "output" }), 0, ctx())
    compare(next.focusSection, "tabs")
    compare(next.tabCursorIndex, 2)
  }

  function test_contentCursorAtAndRowIndex() {
    verify(Cursor.contentCursorAt(state({ selectedIndex: 1 }), 1))
    verify(!Cursor.contentCursorAt(state({ selectedIndex: 1, cursorActive: false }), 1))
    verify(!Cursor.contentCursorAt(state({ selectedIndex: 1, focusSection: "tabs" }), 1))
    compare(Cursor.rowIndex(state({ selectedIndex: 1 }), 3), 1)
    compare(Cursor.rowIndex(state({ selectedIndex: 3 }), 3), -1)
    compare(Cursor.rowIndex(state({ focusSection: "header" }), 3), -1)
  }

  function test_volume() {
    compare(Cursor.VOLUME_STEP, 0.05)
    compare(Cursor.volumeCeiling("output"), 1)
    compare(Cursor.volumeCeiling("input"), 1)
    compare(Cursor.volumeCeiling("playback"), 1.5)
    compare(Cursor.steppedVolume(0.98, 1, "output"), 1)
    compare(Cursor.steppedVolume(1.48, 1, "playback"), 1.5)
    compare(Cursor.steppedVolume(0.02, -1, "recording"), 0)
    fuzzyCompare(Cursor.steppedVolume(0.5, 1, "input"), 0.55, 1e-9)
  }

  function test_scrollTarget() {
    var base = { itemHeight: 20, contentY: 50, viewHeight: 100, contentHeight: 500, margin: 6 }
    compare(Cursor.scrollTarget(Object.assign({ itemTop: 10 }, base)), 4)
    compare(Cursor.scrollTarget(Object.assign({ itemTop: 140 }, base)), 66)
    compare(Cursor.scrollTarget(Object.assign({ itemTop: 60 }, base)), null)
    compare(Cursor.scrollTarget(Object.assign({}, base, { itemTop: 140, contentHeight: 120 })), 20)
  }

  function test_helpers() {
    compare(Cursor.withChanges({ a: 1 }, { b: 2 }), { a: 1, b: 2 })
    compare(Cursor.activeTabIndex(state({ activeView: "alsa" }), ctx()), 5)
  }

  function test_textKeyAction() {
    compare(Cursor.textKeyAction("r", "output"), "resetXruns")
    compare(Cursor.textKeyAction("R", "pwtop"), "resetXruns")
    compare(Cursor.textKeyAction("c", "pwtop"), "clearErrors")
    compare(Cursor.textKeyAction("Y", "pwtop"), "copy")
    compare(Cursor.textKeyAction("m", "pwtop"), null)
    compare(Cursor.textKeyAction("M", "alsa"), "mute")
    compare(Cursor.textKeyAction("c", "output"), null)
  }
}
