# Testable refactor of ziryt.audio: design

Date: 2026-10-02
Branch: `refactor/testable-logic`

## Goal

The ziryt.audio Omarchy bar plugin works well but has no tests. The goal is to
refactor it so its logic can be tested, cover that logic with automated tests,
and fix the known bugs, without changing user-visible behavior.

Success means:

- `make test` runs a Qt Quick Test suite headless (offscreen) and passes.
- Every exported function of every `.js` module is covered by at least one
  test. `tests/README.md` maps functions to tests.
- `Panel.qml` is split into per-tab components, and the non-trivial logic in
  QML has moved into tested `.js` modules.
- The four confirmed bugs (below) each have a regression test.
- The live shell loads the plugin with no new QML/JS errors in the log, and
  every tab opens.

## Constraints

- Behavior is preserved: same UI, same commands run, and the same state files
  in `~/.local/state/omarchy/ziryt.audio` (`graph.json`,
  `stream_filters.json`, `xrun_baseline.json`) in the same formats.
- `manifest.json`, the plugin id, and `moduleName`/`ipcTarget` stay as they
  are. The `omarchy.audio` vs `ziryt.audio` mismatch is documented, not
  changed, because keybinds may depend on the IPC target.
- QML components import `qs.Commons`/`qs.Ui` from the Omarchy shell, which
  `qmltestrunner` cannot resolve. Tests therefore target `.js` modules only.
  QML is kept as thin glue and verified live.
- Quickshell does not hot-reload `.js` modules. Live checks use
  `omarchy-restart-shell`, not `reloadConfig`.

## Test harness (approach A: Qt Quick Test)

- Runner: `/usr/lib/qt6/bin/qmltestrunner -platform offscreen -input tests`
  (Qt 6.11, the same QV4 engine Quickshell uses). `/usr/bin/qmltestrunner` is
  a different wrapper and is not used.
- `Makefile` target `test` wraps the runner, and its exit code fails on any
  failed test.
- Tests are `tests/tst_<Module>.qml`. Each holds one `TestCase` that imports
  the module under test by relative path, e.g. `import "../Model.js" as Model`.
- Fixtures are in `tests/fixtures/`: real captures from this machine (pw-dump,
  pactl JSON, amixer scontents, /proc/asound/cards, pw-top -b, pw-profiler -J),
  trimmed to the fields the code reads. They are loaded as JS string constants
  in `tests/fixtures/*.js` so no file I/O is needed in tests.
- `ListModel`-based code (`PwDumpModel.applyNodeDiff`/`applyLinkDiff`) is
  tested against a real `ListModel` declared in the test.
- Coverage is tracked manually in `tests/README.md`, because QV4 has no
  coverage tool.

## Architecture

### Pure logic modules

Each module takes plain data (arrays and objects, not Quickshell objects) and
returns plain data or argv arrays. None of them use `Pipewire`, `Process`,
`FileView`, or `Quickshell.execDetached`.

Existing modules, covered with characterization tests as they are:

| Module | Contents |
|---|---|
| `Model.js` | node classification, labels/glyphs, pactl parsing, MPRIS matching, stream filter config |
| `graph/PwDumpModel.js` | pw-dump parse, node merge, ListModel diffs |
| `graph/PortGroups.js` | stereo pairing, link pairs |
| `graph/PositionStore.js` | layout load/serialize/patch, zoom clamp |
| `graph/GeometryUtils.js` | bezier, distances, zoom-at-point, overlap resolve |
| `graph/PortColors.js` | direction colors |
| `alsa/AlsaMixerModel.js` | /proc/asound/cards, amixer parse, set args |
| `pwtop/PwTopModel.js` | pw-top row parse, err baseline |
| `profiler/PwProfilerModel.js` | pw-profiler parse, xrun ledger, formatting |

New modules, extracted from QML:

| Module | Extracted from | Contents |
|---|---|---|
| `panel/Cursor.js` | Panel.qml 151-348 | tab/cursor state machine as `reduce(state, event, ctx) -> state`: tab focus/step, move, clamp, activate target, volume step/ceiling, scroll-into-view offset |
| `panel/Devices.js` | Panel.qml 30-128, 350-360 | sink/source/app-stream filters, availability filter with default first, cached fallback, volume-sink lookup, output icon |
| `panel/Streams.js` | Panel.qml 453-467, MixerRow 1537-1571 | visibility by show mode, routing value, target lookup, row glyph choice, peak smoothing |
| `panel/Commands.js` | Panel.qml 385-519, PwTopView copy | argv for pactl move/kill/set-card-profile, default-device setter (with script override), wl-copy |
| `panel/Stats.js` | Panel.qml 727-781 | clock graph sort/label, per-clock lines, xrun tooltip, `meterAllowed` |
| `graph/GraphLogic.js` | GraphView.qml, NodeItem.qml, LinkLayer.qml | drag origins/apply, saved-layout reconcile, rubber-band hit test, split/combine naming and positions, connections per port, port menu entries, link plan/description, link hit test, node width, view-to-canvas |
| `alsa/SetQueue.js` | AlsaMixerView.qml 114-127 | coalescing `ctl|dir|vol` queue as pure enqueue/next operations |
| `pwtop/CycleFramer.js` | PwTopView.qml 71-108 | header detection and cycle buffering, row-sync plan |
| `WheelMath.js` | WheelRouter.qml 121-152 | slider step clamp, scroll clamp, latch decision |

New modules use `.pragma library` (one shared instance, stateless), matching
`AlsaMixerModel.js`. Existing modules keep their current pragma state, so
per-instance behavior does not change.

### Shared QML plumbing

- `PersistedJson.qml`: `FileView` plus a debounced save (400 ms) plus the
  guard that ignores reloads while a save is pending. It replaces the copies
  for `graph.json` and `stream_filters.json`. `xrun_baseline.json` adopts it
  too, which fixes the unsaved-reset-before-stateReady case by deferring the
  write until the path is set.
- `CommandQueue.qml`: one `Process` at a time, in `fifo` mode (pw-link) or
  `coalesce` mode (amixer sets, pactl rereads), with the policy delegated to
  the pure queue functions.

### Panel split

`Panel.qml` keeps the bar button, popup, tab strip, keyboard routing, state
dir setup, and timers that span tabs. Tabs move to:

- `panel/StreamsTab.qml`: playback and recording, parameterized by direction.
- `panel/DevicesTab.qml`: output and input, parameterized by direction.
- `panel/ConfigTab.qml`: card profiles (ConfigCard inline).
- `panel/MixerRow.qml`, `panel/PactlStreams.qml`, `panel/StatsStrip.qml`:
  the current inline components, moved to files.
- The ALSA, pw-top, and graph views stay where they are and become thinner
  through their extracted modules.

The tab components call into `Cursor.js` through the panel instead of
reaching into each other's ids.

## Bug fixes (test-first)

1. **Port menu null deref** (GraphView.qml:512): `findPortBySerial(...).name`
   throws when the port has vanished. Fix: entries for missing ports are
   skipped in `GraphLogic.portMenuEntries`.
2. **Phantom link click** (GraphView.qml:780-788): the click hit test includes
   links whose handles are missing, because `portPos` returns `{0,0}`. A click
   near the canvas origin can disconnect a link that isn't drawn. Fix:
   `GraphLogic.linkAtPoint` skips links without both endpoints, the same check
   as LinkLayer's `hasEndpoints`.
3. **Stale selection after a PipeWire restart** (GraphView.qml:312-316):
   `selectedSerials`, `dragOrigins`, `draggingNodeSerial`, and
   `pendingPinnedSerials` keep serials from before the restart. Fix:
   `GraphLogic.resetTransientState()` returns the cleared state, and
   `applySnapshot` applies it on restart.
4. **stepTab ignores the tab cursor** (Panel.qml:157): h/l steps from
   `activeTabIndex`, so after the mouse or keyboard moves `tabCursorIndex`,
   stepping starts from the wrong tab. Fix: `Cursor.reduce` steps from
   `tabCursorIndex` while the tab strip is focused.

Also fixed along the way: the missing `n &&` guard in `clockLabel`
(Panel.qml:736).

Documented and not changed: the merged-node layout key changing when a
same-description sibling appears (PwDumpModel:116/142), because changing it
would orphan existing saved layouts; the unused `portIndex` return value; the
`moduleName`/`ipcTarget` mismatch; and the undeclared `middleClickCommand`
setting.

## Sequencing

Each step is its own commit, and `make test` passes before every commit.

1. Harness and characterization tests for the 9 existing JS modules. No
   production changes.
2. JS-reachable bug fixes (1, 2, clockLabel), test-first, via the first slice
   of `GraphLogic.js`/`Stats.js`.
3. Panel extractions: `Cursor.js` (with bug 4), `Devices.js`, `Streams.js`,
   `Commands.js`, `Stats.js`. One module per commit, written test-first
   against the current inline behavior, and QML rewired to call it.
4. Graph extraction: the rest of `GraphLogic.js`, plus bug 3.
5. `SetQueue.js`, `CycleFramer.js`, `WheelMath.js`.
6. `PersistedJson.qml` and `CommandQueue.qml` replace the duplicated code.
7. Panel split into tab components.

## Live verification (steps 3-7)

At the end of each step:

1. Repoint `~/.config/omarchy/plugins/ziryt.audio` at the worktree.
2. Run `omarchy-restart-shell`.
3. Check the quickshell log for QML/JS errors that mention the plugin.
4. Open the panel and each tab via `qs ipc`.
5. Repoint the symlink at the main checkout and restart again.

The user approved these restarts.

## Out of scope

Visual or pixel tests, QML component tests (blocked by the `qs.*` imports),
new features, manifest changes, and performance work beyond what falls out of
the refactor (for example, caching the result of `rowPorts`' `JSON.parse` is
not planned).
