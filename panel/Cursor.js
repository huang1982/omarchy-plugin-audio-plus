.pragma library

// The panel cursor, shared by keyboard and mouse: "header" is the power
// switch, "tabs" the view buttons, "content" the active tab's rows. Each
// function takes the state {cursorActive, focusSection, selectedIndex,
// tabCursorIndex, activeView}, plus {tabIds, contentCount, wideView} where
// needed, and returns a new state.

// Volume change per key press or wheel notch.
var VOLUME_STEP = 0.05

function withChanges(state, changes) {
  return Object.assign({}, state, changes)
}

function activeTabIndex(state, ctx) {
  return ctx.tabIds.indexOf(state.activeView)
}

function focusTabs(state, ctx) {
  return withChanges(state, { cursorActive: true, focusSection: "tabs", tabCursorIndex: activeTabIndex(state, ctx) })
}

// Steps from the tab under the cursor, which the mouse may have moved off
// the active one.
function stepTab(state, direction, ctx) {
  var from = state.focusSection === "tabs" ? state.tabCursorIndex : activeTabIndex(state, ctx)
  var next = Math.max(0, Math.min(ctx.tabIds.length - 1, from + direction))
  return withChanges(state, { activeView: ctx.tabIds[next], tabCursorIndex: next })
}

// j/k. Wide views (graph, pw-top) have no rows to walk.
function move(state, dy, ctx) {
  if (dy > 0) {
    if (state.focusSection === "header") return focusTabs(state, ctx)
    if (state.focusSection === "tabs") {
      if (!ctx.wideView && ctx.contentCount > 0) return withChanges(state, { focusSection: "content", selectedIndex: 0 })
      return state
    }
    if (state.selectedIndex < ctx.contentCount - 1) return withChanges(state, { selectedIndex: state.selectedIndex + 1 })
    return state
  }
  if (state.focusSection === "content") {
    if (state.selectedIndex > 0) return withChanges(state, { selectedIndex: state.selectedIndex - 1 })
    return focusTabs(state, ctx)
  }
  if (state.focusSection === "tabs") return withChanges(state, { focusSection: "header" })
  return state
}

// After the rows change: keep the cursor on a row, or on the active tab if
// none (so a stale tabCursorIndex doesn't make a later h/l step from the
// wrong tab).
function clamp(state, count, ctx) {
  if (state.focusSection !== "content") return state
  if (count === 0) return focusTabs(state, ctx)
  return withChanges(state, { selectedIndex: Math.max(0, Math.min(count - 1, state.selectedIndex)) })
}

function contentCursorAt(state, index) {
  return state.cursorActive && state.focusSection === "content" && state.selectedIndex === index
}

// The content row under the cursor, or -1.
function rowIndex(state, count) {
  if (state.focusSection !== "content") return -1
  return state.selectedIndex >= 0 && state.selectedIndex < count ? state.selectedIndex : -1
}

// Devices stop at 100%; streams may boost to 150%, like pavucontrol.
function volumeCeiling(kind) {
  return kind === "output" || kind === "input" ? 1 : 1.5
}

function steppedVolume(volume, direction, kind) {
  return Math.max(0, Math.min(volumeCeiling(kind), volume + direction * VOLUME_STEP))
}

// The scroll offset that brings an item into view with `margin` to spare,
// or null when it's already visible.
function scrollTarget(g) {
  var maxY = Math.max(0, (g.contentHeight || 0) - g.viewHeight)
  var bottom = g.itemTop + (g.itemHeight || 0)
  if (g.itemTop < g.contentY + g.margin) return Math.max(0, Math.min(maxY, g.itemTop - g.margin))
  if (bottom > g.contentY + g.viewHeight - g.margin) return Math.max(0, Math.min(maxY, bottom + g.margin - g.viewHeight))
  return null
}

// r resets xruns anywhere; on PW-TOP, c clears ERR (as in pw-top) and y
// copies; elsewhere m mutes the row under the cursor.
function textKeyAction(key, activeView) {
  var k = String(key).toLowerCase()
  if (k === "r") return "resetXruns"
  if (activeView === "pwtop") return k === "c" ? "clearErrors" : (k === "y" ? "copy" : null)
  return k === "m" ? "mute" : null
}
