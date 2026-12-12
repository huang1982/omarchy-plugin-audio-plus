# Testable Refactor of ziryt.audio Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cover the ziryt.audio Quickshell plugin with a headless Qt Quick Test suite, move its logic out of QML into tested `.js` modules, split `Panel.qml` into per-tab components, and fix four known bugs, all without changing user-visible behavior.

**Architecture:** Pure `.js` modules take plain data (arrays/objects, lookup callbacks) and return plain data or argv arrays; QML keeps only wiring (Pipewire objects, `Process`, `FileView`, `mapToItem`). Tests are `tests/tst_<Module>.qml` files run by Qt's `qmltestrunner` in the same QV4 engine Quickshell uses. QML that can't be unit-tested (it imports the Omarchy shell's `qs.*` modules) is verified by a scripted live check against the running shell.

**Tech Stack:** QML/JS (Qt 6.11, QV4), Quickshell 0.3.1, Qt Quick Test (`/usr/lib/qt6/bin/qmltestrunner`), bash, `wtype`, PipeWire tools (`pw-dump`, `pw-top`, `pw-link`, `pactl`, `amixer`).

**Spec:** `docs/superpowers/specs/2026-10-02-testable-refactor-design.md`

## Global Constraints

- Work only in `~/Projects/omarchy-plugin-audio/.claude/worktrees/testable-logic` on branch `refactor/testable-logic`. There is no remote: commit, never push.
- Run tests with `/usr/lib/qt6/bin/qmltestrunner` (via `make test`). `/usr/bin/qmltestrunner` is a different wrapper and silently exits 1.
- Test files are `tests/tst_<Module>.qml`. Each imports the module under test with its file basename as the qualifier, e.g. `import "../graph/PortGroups.js" as PortGroups`. `tests/coverage.sh` relies on this.
- New `.js` modules start with `.pragma library`. Existing modules keep their current pragma state.
- Behavior is preserved: same UI, same commands, same state files in `~/.local/state/omarchy/ziryt.audio` (`graph.json`, `stream_filters.json`, `xrun_baseline.json`) in the same formats. Don't touch `manifest.json`. `moduleName`/`ipcTarget` stay `"omarchy.audio"`.
- Quickshell does not hot-reload `.js`. Any live verification restarts the shell (`omarchy-restart-shell`, done by `tests/live-check.sh`), never `reloadConfig`. The user approved these restarts.
- Nerd Font glyphs are private-use code points: write them as `"\uXXXX"` (BMP) or `String.fromCodePoint(0xFXXXX)` (astral), never as pasted literals.
- Comments match the codebase: short, explain *why*, US English.

## Deviations from the spec (decided while planning)

1. The queue module is `CommandQueue.js` + `CommandQueue.qml` at the repo root, not `alsa/SetQueue.js`, because pw-link uses it too. `PactlStreams` keeps its one reread flag: it snapshots the candidate serials when a read *starts*, and moving it into a queue would move that snapshot.
2. `GraphLogic` doesn't get `nodeWidth`. The formula is layout glue around `Style.space()`.
3. `runningCount` goes in `pwtop/PwTopModel.js`, next to the row parser.
4. `PersistedJson.qml` and `CommandQueue.qml` are `QtObject`-based, so declaring one inside a `Column` doesn't add a layout gap.
5. Coverage is enforced by `tests/coverage.sh`: every top-level function in a plugin `.js` file must be called as `Module.fn` somewhere in `tests/`.
6. The live check runs after **every** task that changes QML, not only at the end of each spec step. A broken bar is found on the task that broke it.
7. The function the spec calls `resetTransientState()` keeps that name in `GraphLogic.js`.

## Review Focus

- **Null entries in `Pipewire.nodes`** while the service updates: every node filter and lookup skips them (Task 6 `clockLabel`, Task 8 filters).
- **pactl not read yet** (empty `isClient`/`covered`): streams stay hidden in Apps/Virtual and show in All (Task 9).
- **A port or handle disappearing** between a click or menu open and the action: no throw, no phantom disconnect (Task 5).
- **PipeWire restart mid-session** (serials reset): no stale selection or drag state survives (Task 11).
- **No profiler data yet** (no graphs): stats tooltips read `""` and `"Click to reset (r)"`, and meters stay off (Task 6).

## File Structure

| Path | Status | Responsibility |
|---|---|---|
| `Makefile` | create | `make test`, `make coverage`, `make live-check` |
| `tests/coverage.sh` | create | fails when a module function is never called from a test |
| `tests/live-check.sh` | create | loads the worktree into the running shell, walks every tab, saves xruns, checks the log |
| `tests/live-baseline.txt` | create | plugin log lines already present on unchanged code |
| `tests/README.md` | create | how to run tests, conventions |
| `tests/fixtures/Captures.js` | create | real `amixer`, `/proc/asound/cards`, `pw-top -b` captures |
| `tests/tst_*.qml` | create | one TestCase per module |
| `panel/Cursor.js` | create | tab/cursor state machine, volume step, scroll-into-view, text keys |
| `panel/Devices.js` | create | node filters, default-first lists, volume sink, bar icon, card profile options |
| `panel/Streams.js` | create | show-mode visibility, routing value/options/target, row glyph, peak smoothing |
| `panel/Commands.js` | create | argv for default setters, pactl move/kill/profile, wl-copy |
| `panel/Stats.js` | create | clock sorting/labels, tooltips, meter gate |
| `graph/GraphLogic.js` | create | link hit test, port/node menus, drag, rubber band, split plan, link plan, layout reconcile |
| `CommandQueue.js` / `CommandQueue.qml` | create | one-Process-at-a-time queue (FIFO + keyed coalescing) |
| `pwtop/CycleFramer.js` | create | `pw-top -b` cycle framing |
| `WheelMath.js` | create | slider nudge, scroll delta/clamp, gesture latch |
| `PersistedJson.qml` | create | FileView + debounced save + pending-save guard |
| `panel/MixerRow.qml`, `ConfigCard.qml`, `PactlStreams.qml`, `ShowModeToggle.qml`, `EmptyStateLabel.qml` | create | Panel's former inline components |
| `panel/DevicesTab.qml`, `StreamsTab.qml`, `ConfigTab.qml`, `StatsStrip.qml` | create | Panel's tabs and stats grid |
| `Panel.qml`, `graph/GraphView.qml`, `alsa/AlsaMixerView.qml`, `pwtop/PwTopView.qml`, `WheelRouter.qml`, `profiler/PwProfiler.qml` | modify | call the modules |
| `pwtop/PwTopModel.js` | modify | add `runningCount` |

---

### Task 1: Test harness, coverage gate, live check

**Files:**
- Create: `Makefile`, `tests/coverage.sh`, `tests/live-check.sh`, `tests/README.md`, `tests/tst_PortColors.qml`, `tests/live-baseline.txt`

**Interfaces:**
- Produces: `make test` (exit 0 iff all tests pass), `make coverage` (exit 1 while any module function is untested; expected to fail until Task 18), `make live-check` (exit 0 iff no new plugin log lines).

- [ ] **Step 1: Write the first test**

`tests/tst_PortColors.qml`:

```qml
import QtQuick
import QtTest
import "../graph/PortColors.js" as PortColors

TestCase {
  name: "PortColors"

  function test_forDirection() {
    compare(PortColors.forDirection("output"), "#4caf50")
    compare(PortColors.forDirection("input"), "#4a90e2")
    compare(PortColors.forDirection(""), "#4a90e2")
  }
}
```

- [ ] **Step 2: Add the Makefile**

`Makefile` (recipe lines start with a tab):

```make
QMLTESTRUNNER ?= /usr/lib/qt6/bin/qmltestrunner

.PHONY: test coverage live-check

# Headless; the same QV4 engine Quickshell runs the plugin in.
test:
	QT_QPA_PLATFORM=offscreen $(QMLTESTRUNNER) -input tests

coverage:
	tests/coverage.sh

# Restarts the running Omarchy shell (twice). See tests/README.md.
live-check:
	tests/live-check.sh
```

- [ ] **Step 3: Run it**

Run: `make test`
Expected: `Totals: 3 passed, 0 failed` (initTestCase, test_forDirection, cleanupTestCase), exit 0.

- [ ] **Step 4: Add the coverage gate**

`tests/coverage.sh`:

```bash
#!/usr/bin/env bash
# Fails when a top-level function of a plugin .js module is never called as
# Module.fn from a test. QV4 has no coverage tool; this keeps every function
# at least exercised.
set -euo pipefail
cd "$(dirname "$0")/.."

missing=0
while IFS= read -r file; do
  module=$(basename "$file" .js)
  for fn in $(grep -oE '^function [A-Za-z0-9_]+' "$file" | cut -d' ' -f2); do
    if ! grep -rqE "\\b$module\\.$fn\\b" tests/; then
      echo "untested: $file $fn"
      missing=1
    fi
  done
done < <({ git ls-files '*.js'; git ls-files --others --exclude-standard '*.js'; } | grep -v '^tests/' | sort -u)
exit $missing
```

Run: `chmod +x tests/coverage.sh && make coverage`
Expected: lists `untested:` lines for every module except PortColors and exits non-zero. That's correct for now; Task 18 makes it pass.

- [ ] **Step 5: Add the live check**

`tests/live-check.sh`:

```bash
#!/usr/bin/env bash
# Live smoke test against the running Omarchy shell. Points the plugin link
# at this checkout, restarts the shell, opens the audio panel, walks every
# tab with the keyboard, presses r (reset xruns, which saves
# xrun_baseline.json), and fails on plugin log lines that
# tests/live-baseline.txt doesn't list. On exit it always restores the link
# and the state files and restarts the shell again.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
link="$HOME/.config/omarchy/plugins/ziryt.audio"
original=$(readlink "$link")
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/ziryt.audio"
baseline="$repo/tests/live-baseline.txt"
backup=$(mktemp -d)
qs=(qs -p /usr/share/omarchy/shell)

cp -a "$state/." "$backup/" 2>/dev/null || true

restore() {
  ln -sfn "$original" "$link"
  omarchy-restart-shell >/dev/null 2>&1 || true
  sleep 2
  cp -a "$backup/." "$state/" 2>/dev/null || true
  rm -rf "$backup"
}
trap restore EXIT

ln -sfn "$repo" "$link"
omarchy-restart-shell >/dev/null 2>&1
sleep 4

saved_before=$(stat -c %Y "$state/xrun_baseline.json" 2>/dev/null || echo 0)

"${qs[@]}" ipc call omarchy.audio open
sleep 1
# The first key only wakes the cursor; Up from the first row reaches the tabs.
wtype -k Down; sleep 0.3
wtype -k Up; sleep 0.3
for _ in 1 2 3 4 5 6 7; do wtype -k Left; sleep 0.2; done
for _ in 1 2 3 4 5 6 7; do wtype -k Right; sleep 1.5; done
sleep 1.1
wtype r; sleep 1
"${qs[@]}" ipc call omarchy.audio close
sleep 0.5

saved_after=$(stat -c %Y "$state/xrun_baseline.json" 2>/dev/null || echo 0)

log=$("${qs[@]}" log 2>&1 | sed 's/\x1b\[[0-9;]*m//g' \
  | grep -E 'plugins/ziryt\.audio|omarchy-plugin-audio' || true)
touch "$baseline"
new=$(printf '%s\n' "$log" | grep -vxFf "$baseline" | grep -v '^$' || true)

status=0
if [ -n "$new" ]; then
  echo "New plugin log lines:"
  echo "$new"
  status=1
fi
if [ "$saved_after" = "$saved_before" ]; then
  echo "xrun reset (r) did not save xrun_baseline.json"
  status=1
fi
[ $status -eq 0 ] && echo "live check: OK"
exit $status
```

Run: `chmod +x tests/live-check.sh`

- [ ] **Step 6: Record the baseline on unchanged code**

Run: `make live-check` and watch the screen while it runs.
Expected: the bar restarts, the audio panel opens and steps through all 8 tabs from PLAYBACK to GRAPH, the panel closes, the bar restarts again.
- If the panel opens but the tabs don't change, the key catcher doesn't take arrow keys. In `tests/live-check.sh`, replace `wtype -k Down` / `Up` / `Left` / `Right` with `wtype j` / `wtype k` / `wtype h` / `wtype l` and run again.
- If the script prints `New plugin log lines:` on this unchanged code, the lines are pre-existing warnings. Copy exactly those lines into `tests/live-baseline.txt`, one per line, and run again until it prints `live check: OK`.

- [ ] **Step 7: Write tests/README.md**

```markdown
# Tests

`make test` runs every `tst_*.qml` here with Qt Quick Test, headless, in the
same QV4 engine Quickshell uses. Tests cover the plugin's `.js` modules. The
QML imports the Omarchy shell's `qs.*` modules, which the test runner can't
load, so QML stays thin and is checked live instead.

## Conventions

- One `tst_<Module>.qml` per module, importing it with the file's basename as
  the qualifier: `import "../graph/PortGroups.js" as PortGroups`.
- `make coverage` fails if a module's top-level function is never called as
  `Module.fn` from a test.
- Fixtures captured from real hardware live in `fixtures/Captures.js`.
- Glyphs are compared by code point (`String.fromCodePoint(0xF02CB)`).

## Live check

`make live-check` restarts the running Omarchy shell with this checkout as
the plugin. It opens the panel, walks every tab, presses `r`, and fails on
new plugin log lines (`live-baseline.txt` lists the ones that were already
there). It then puts the original plugin and state files back and restarts
again. Run it after any QML or `.js` change: Quickshell caches compiled `.js`
until a restart.
```

- [ ] **Step 8: Commit**

```bash
git add Makefile tests/
git commit -m "Add Qt Quick Test harness, coverage gate and live check"
```

---

### Task 2: Characterize Model.js

**Files:**
- Test: `tests/tst_Model.qml`

**Interfaces:**
- Consumes: `make test` from Task 1.
- Produces: nothing new. This pins `Model.js` behavior before Tasks 8 and 9 build on it.

These are characterization tests: they record what the code does now, so they should pass on first run. If one fails, the expectation is wrong. Re-read the function, fix the *test*, and note the surprise in the commit message.

- [ ] **Step 1: Write the tests**

`tests/tst_Model.qml`:

```qml
import QtQuick
import QtTest
import "../Model.js" as Model

TestCase {
  name: "Model"

  function g(cp) { return String.fromCodePoint(cp) }
  // A Pipewire node whose properties are bound, as Model.nodeProps expects.
  function bound(props, extra) {
    return Object.assign({ ready: true, properties: props }, extra || {})
  }

  function test_streamKinds() {
    verify(Model.isPlaybackStream({ isStream: true, isSink: true }))
    verify(!Model.isPlaybackStream({ isStream: true, isSink: false }))
    verify(!Model.isPlaybackStream({ isStream: false, isSink: true }))
    verify(!Model.isPlaybackStream(null))
    verify(Model.isRecordingStream({ isStream: true, isSink: false }))
    verify(Model.isRecordingStream({ isStream: true }))
    verify(!Model.isRecordingStream({ isStream: true, isSink: true }))
    verify(!Model.isRecordingStream(null))
  }

  function test_isInternalStreamName() {
    verify(Model.isInternalStreamName("quickshell"))
    verify(Model.isInternalStreamName("omarchy_speaker_tuning.output"))
    verify(!Model.isInternalStreamName("firefox"))
    verify(!Model.isInternalStreamName(undefined))
  }

  function test_nodeProps() {
    compare(Model.nodeProps(bound({ a: 1 })), { a: 1 })
    compare(Model.nodeProps({ ready: false, properties: { a: 1 } }), {})
    compare(Model.nodeProps(null), {})
  }

  function test_isEventRoleStream() {
    verify(Model.isEventRoleStream(bound({ "module-stream-restore.id": "sink-input-by-media-role:event" })))
    verify(Model.isEventRoleStream(bound({ "module-stream-restore.id": "source-output-by-media-role:x" })))
    verify(!Model.isEventRoleStream(bound({ "module-stream-restore.id": "sink-input-by-application-name:x" })))
    verify(!Model.isEventRoleStream({ ready: false }))
  }

  function test_nodeSerial() {
    compare(Model.nodeSerial(bound({ "object.serial": 42 })), "42")
    compare(Model.nodeSerial(bound({})), "")
    compare(Model.nodeSerial(null), "")
  }

  function test_parseJsonArray() {
    compare(Model.parseJsonArray("[1,2]"), [1, 2])
    compare(Model.parseJsonArray("{}"), [])
    compare(Model.parseJsonArray("not json"), [])
  }

  function test_parseStreamRouting() {
    compare(Model.parseStreamRouting('[{"index":5,"sink":3},{"index":6},{"sink":1},null]', "sink"), { "5": "3" })
  }

  function test_parseStreamClientMap() {
    compare(Model.parseStreamClientMap('[{"index":5,"client":7},{"index":6,"client":null},{"index":8}]'),
      { "5": true, "6": false, "8": false })
  }

  function test_showModes() {
    compare(Model.normalizeStreamShowMode("all"), "all")
    compare(Model.normalizeStreamShowMode("bogus"), "apps")
    compare(Model.cycleStreamShowMode("apps", 1), "all")
    compare(Model.cycleStreamShowMode("all", 1), "virtual")
    compare(Model.cycleStreamShowMode("virtual", 1), "apps")
    compare(Model.cycleStreamShowMode("apps", -1), "virtual")
    compare(Model.cycleStreamShowMode("bogus", 1), "all")
    compare(Model.streamShowModeLabel("all"), "All")
    compare(Model.streamShowModeLabel("virtual"), "Virtual")
    compare(Model.streamShowModeLabel("x"), "Apps")
  }

  function test_streamFilterConfig() {
    compare(Model.parseStreamFilterConfig('{"playback":"all","recording":"bad"}'), { playback: "all", recording: "apps" })
    compare(Model.parseStreamFilterConfig("garbage"), { playback: "apps", recording: "apps" })
    compare(Model.parseStreamFilterConfig(Model.serializeStreamFilterConfig("virtual", "all")),
      { playback: "virtual", recording: "all" })
  }

  function test_isAudioSource() {
    verify(Model.isAudioSource({ audio: {} }))
    verify(Model.isAudioSource({ type: "AudioSource" }))
    verify(!Model.isAudioSource({ type: "AudioSink" }))
    verify(!Model.isAudioSource(null))
  }

  function test_listSnapshot() {
    var list = [1, 2]
    var copy = Model.listSnapshot(list)
    compare(copy, [1, 2])
    verify(copy !== list)
    compare(Model.listSnapshot(null), [])
  }

  function test_parseSinkAvailability() {
    compare(Model.parseSinkAvailability("a\t1\nb\t0\n\nc\n"), { a: true, b: false })
    compare(Model.parseSinkAvailability(""), {})
  }

  function test_friendlyDeviceLabel() {
    compare(Model.friendlyDeviceLabel("sof-soundwire Speaker Output"), "Speaker")
    compare(Model.friendlyDeviceLabel("Built-in Audio Analog Stereo"), "Analog Stereo")
    compare(Model.friendlyDeviceLabel("Digital Microphones Input"), "Digital Microphone")
    compare(Model.friendlyDeviceLabel(undefined), "")
  }

  function test_nodeLabel() {
    compare(Model.nodeLabel(null), "Unknown")
    compare(Model.nodeLabel({ nickname: "USB Output" }), "USB")
    compare(Model.nodeLabel({ description: "Built-in Audio Analog Stereo", name: "x" }), "Analog Stereo")
    compare(Model.nodeLabel({ name: "alsa_output.x" }), "alsa_output.x")
    compare(Model.nodeLabel(bound({ "node.nick": "Nick" }, { name: "n" })), "Nick")
  }

  function test_nodeTextBlob() {
    compare(Model.nodeTextBlob(bound({ x: "D" }, { name: "A", description: "B", nickname: "C" }), ["x"]), "a b c d")
  }

  function test_isHeadphones() {
    verify(Model.isHeadphones({ name: "bluez_output.AirPods_Pro" }))
    verify(Model.isHeadphones({ description: "USB Headset" }))
    verify(!Model.isHeadphones({ name: "speakers" }))
    verify(!Model.isHeadphones(null))
  }

  function test_sinkGlyph() {
    compare(Model.sinkGlyph(null), g(0xF04C3))
    compare(Model.sinkGlyph({ description: "Headphones" }), g(0xF02CB))
    compare(Model.sinkGlyph({ description: "Bluetooth Speaker" }), g(0xF00AF))
    compare(Model.sinkGlyph({ name: "alsa_output.pci.hdmi-stereo" }), g(0xF0379))
    compare(Model.sinkGlyph({ name: "speaker" }), g(0xF04C3))
  }

  function test_sourceGlyph() {
    compare(Model.sourceGlyph(null), g(0xF036C))
    compare(Model.sourceGlyph({ description: "Headset Microphone" }), g(0xF02CB))
    compare(Model.sourceGlyph({ description: "Bluetooth mic" }), g(0xF00AF))
    compare(Model.sourceGlyph({ name: "webcam" }), g(0xF0100))
    compare(Model.sourceGlyph({ name: "mic" }), g(0xF036C))
  }

  function test_streamLabelHelpers() {
    compare(Model.friendlyStreamLabel("spotify"), "Spotify")
    compare(Model.friendlyStreamLabel(" Firefox "), "Firefox")
    compare(Model.friendlyStreamLabel(""), "")
    compare(Model.streamLabelKey(" AbC "), "abc")
    verify(Model.streamLabelIsGeneric("Audio-Src "))
    verify(!Model.streamLabelIsGeneric("firefox"))
    compare(Model.rawStreamLabel(bound({ "application.name": "Firefox" }, { description: "d" })), "Firefox")
    compare(Model.rawStreamLabel({ description: "d", name: "n" }), "d")
    compare(Model.rawStreamLabel(null), "")
  }

  function test_mprisPlayerHelpers() {
    compare(Model.mprisPlayerLabel({ identity: "spotify" }), "Spotify")
    compare(Model.mprisPlayerLabel({ desktopEntry: "vlc" }), "vlc")
    compare(Model.mprisPlayerLabel(null), "")
    verify(Model.mprisPlayerIsProxy({ dbusName: "org.mpris.MediaPlayer2.playerctld" }))
    verify(Model.mprisPlayerIsProxy({ desktopEntry: "playerctld" }))
    verify(!Model.mprisPlayerIsProxy({ dbusName: "org.mpris.MediaPlayer2.spotify" }))
  }

  function test_streamRepresentsMprisPlayer() {
    verify(Model.streamRepresentsMprisPlayer("spotify", "Spotify"))
    verify(Model.streamRepresentsMprisPlayer("Brave", "Brave Browser"))
    verify(!Model.streamRepresentsMprisPlayer("Firefox", "Spotify"))
    verify(!Model.streamRepresentsMprisPlayer("", "Spotify"))
  }

  function test_mprisLabelsFor() {
    var always = function() { return true }
    compare(Model.mprisLabelsFor([{ identity: "Spotify", isPlaying: true }, { identity: "Firefox", canPlay: true }], always), "Spotify")
    compare(Model.mprisLabelsFor([{ identity: "A", isPlaying: true }, { identity: "B", isPlaying: true }], always), "")
    compare(Model.mprisLabelsFor([{ identity: "playerctld", desktopEntry: "playerctld", isPlaying: true }], always), "playerctld")
    compare(Model.mprisLabelsFor([{ identity: "Idle" }], always), "")
    compare(Model.mprisLabelsFor(null, always), "")
  }

  function test_matchingAndUnmatchedMprisLabels() {
    var spotify = [{ identity: "Spotify", isPlaying: true }]
    compare(Model.matchingMprisStreamLabel("spotify", spotify), "Spotify")
    compare(Model.matchingMprisStreamLabel("audio-src", spotify), "")
    compare(Model.unmatchedMprisStreamLabel("audio-src", spotify, []), "Spotify")
    compare(Model.unmatchedMprisStreamLabel("audio-src", spotify, [{ description: "Spotify" }]), "")
    compare(Model.unmatchedMprisStreamLabel("firefox", spotify, []), "")
  }

  function test_streamLabel() {
    var spotify = [{ identity: "Spotify", isPlaying: true }]
    compare(Model.streamLabel(null, [], []), "Stream")
    compare(Model.streamLabel(bound({ "module-stream-restore.id": "sink-input-by-media-role:event" }), [], []), "System Sounds")
    compare(Model.streamLabel({ description: "spotify" }, [], []), "Spotify")
    compare(Model.streamLabel({ description: "audio-src" }, spotify, []), "Spotify")
    compare(Model.streamLabel({}, [], []), "Stream")
  }

  function test_streamRepresentsPlayer() {
    var player = { identity: "Spotify", isPlaying: true }
    verify(Model.streamRepresentsPlayer({ description: "Spotify" }, player, [player], []))
    verify(Model.streamRepresentsPlayer({ description: "audio-src" }, player, [player], []))
    verify(!Model.streamRepresentsPlayer({ description: "Firefox" }, player, [player], []))
    verify(!Model.streamRepresentsPlayer({ description: "Spotify" }, null, [], []))
  }

  function test_cardGlyph() {
    compare(Model.cardGlyph({ "device.bus": "bluetooth" }), g(0xF00AF))
    compare(Model.cardGlyph({ "device.form_factor": "headset" }), g(0xF02CB))
    compare(Model.cardGlyph({ "device.description": "HDMI" }), g(0xF0379))
    compare(Model.cardGlyph({}), g(0xF08AE))
  }

  function test_parseCards() {
    var raw = JSON.stringify([
      {
        name: "alsa_card.usb",
        properties: { "device.description": "USB Audio 4x4" },
        active_profile: "pro-audio",
        profiles: {
          off: { description: "Off", available: true },
          x: { description: "X", available: false },
          "pro-audio": { description: "Pro Audio" }
        }
      },
      { properties: {} }
    ])
    compare(Model.parseCards(raw), [{
      name: "alsa_card.usb", label: "USB Audio 4x4", glyph: g(0xF08AE), activeProfile: "pro-audio",
      profiles: [{ name: "off", label: "Off" }, { name: "pro-audio", label: "Pro Audio" }]
    }])
    compare(Model.parseCards("nope"), [])
  }
}
```

- [ ] **Step 2: Run the tests**

Run: `make test`
Expected: all pass. If one fails, see the note above the steps: fix the expectation, not `Model.js`.

- [ ] **Step 3: Commit**

```bash
git add tests/tst_Model.qml
git commit -m "Characterize Model.js"
```

---

### Task 3: Characterize the graph modules

**Files:**
- Test: `tests/tst_PwDumpModel.qml`, `tests/tst_PortGroups.qml`, `tests/tst_PositionStore.qml`, `tests/tst_GeometryUtils.qml`

**Interfaces:**
- Produces: nothing new. This pins the behavior that `GraphLogic.js` (Tasks 5 and 11) builds on.

As in Task 2, a failure here means the expectation is wrong. Fix the test.

- [ ] **Step 1: PwDumpModel tests**

`tests/tst_PwDumpModel.qml`:

```qml
import QtQuick
import QtTest
import "../graph/PwDumpModel.js" as PwDumpModel

TestCase {
  name: "PwDumpModel"

  ListModel { id: nodesModel }
  ListModel { id: linksModel }

  function init() {
    nodesModel.clear()
    linksModel.clear()
  }

  readonly property string dump: JSON.stringify([
    { id: 30, type: "PipeWire:Interface:Node", info: { props: {
      "object.serial": 100, "node.name": "alsa_output.usb", "node.description": "USB Audio", "media.class": "Audio/Sink" } } },
    { id: 31, type: "PipeWire:Interface:Port", info: { direction: "input", props: {
      "object.serial": 101, "port.name": "playback_FL", "node.id": 30, "audio.channel": "FL",
      "format.dsp": "32 bit float mono audio" } } },
    { id: 32, type: "PipeWire:Interface:Port", info: { direction: "input", props: {
      "object.serial": 102, "port.name": "playback_FR", "node.id": 30, "audio.channel": "FR" } } },
    { id: 40, type: "PipeWire:Interface:Node", info: { props: {
      "object.serial": 200, "node.name": "firefox", "media.class": "Stream/Output/Audio" } } },
    { id: 41, type: "PipeWire:Interface:Port", info: { direction: "output", props: {
      "object.serial": 201, "port.name": "output_FL", "node.id": 40, "audio.channel": "FL" } } },
    { id: 50, type: "PipeWire:Interface:Link", info: { state: "active",
      "output-node-id": 40, "output-port-id": 41, "input-node-id": 30, "input-port-id": 31,
      props: { "object.serial": 300 } } },
    { id: 51, type: "PipeWire:Interface:Link", info: { state: "active",
      "output-port-id": 99, "input-port-id": 31, props: { "object.serial": 301 } } },
    { id: 1, type: "PipeWire:Interface:Core", info: { props: { "object.serial": 0 } } },
    { id: 2, type: "PipeWire:Interface:Node" }
  ])

  function test_parseDump() {
    var snap = PwDumpModel.parseDump(dump)
    compare(snap.maxSerial, 301)
    compare(snap.nodes.length, 2)
    compare(snap.nodes[0], {
      serial: 100, name: "alsa_output.usb", description: "USB Audio", mediaClass: "Audio/Sink",
      ports: [
        { serial: 101, id: 31, name: "playback_FL", direction: "input", nodeId: 30, channel: "FL", group: "", audio: true },
        { serial: 102, id: 32, name: "playback_FR", direction: "input", nodeId: 30, channel: "FR", group: "", audio: true }
      ]
    })
    compare(snap.nodes[1].name, "firefox")
    // Link 51's output port is unknown, so it's dropped.
    compare(snap.links, [{ serial: 300, id: 50, state: "active", outputPortSerial: 201, inputPortSerial: 101 }])
    compare(snap.portIndex[101], { id: 31, name: "playback_FL", direction: "input", nodeSerial: 100 })
  }

  function test_parseDumpRejectsBadInput() {
    compare(PwDumpModel.parseDump("nope"), null)
    compare(PwDumpModel.parseDump("{}"), null)
  }

  function test_parseDumpMergesSameDescription() {
    var text = JSON.stringify([
      { id: 1, type: "PipeWire:Interface:Node", info: { props: { "object.serial": 12, "node.name": "a", "node.description": "Mic FX", "media.class": "Audio/Source" } } },
      { id: 2, type: "PipeWire:Interface:Node", info: { props: { "object.serial": 10, "node.name": "b", "node.description": "Mic FX", "media.class": "Audio/Sink" } } },
      { id: 3, type: "PipeWire:Interface:Port", info: { direction: "output", props: { "object.serial": 13, "port.name": "output_FL", "node.id": 1 } } },
      { id: 4, type: "PipeWire:Interface:Port", info: { direction: "output", props: { "object.serial": 14, "port.name": "output_FL", "node.id": 2 } } }
    ])
    var snap = PwDumpModel.parseDump(text)
    compare(snap.nodes.length, 1)
    compare(snap.nodes[0].serial, 10)
    compare(snap.nodes[0].name, "Mic FX")
    compare(snap.nodes[0].description, "")
    compare(snap.nodes[0].ports.map(function(p) { return p.name }), ["output_FL", "output_FL #2"])
  }

  function test_mergeNodeGroup() {
    var only = { serial: 5, name: "n", description: "d", mediaClass: "m", groupKey: "d", ports: [] }
    compare(PwDumpModel.mergeNodeGroup([only]), { serial: 5, name: "n", description: "d", mediaClass: "m", ports: [] })
  }

  function test_didServerRestart() {
    verify(!PwDumpModel.didServerRestart(0, 5))
    verify(PwDumpModel.didServerRestart(10, 5))
    verify(!PwDumpModel.didServerRestart(10, 12))
  }

  function test_categoryOf() {
    compare(PwDumpModel.categoryOf("Audio/Source"), "left")
    compare(PwDumpModel.categoryOf("Stream/Input/Audio"), "left")
    compare(PwDumpModel.categoryOf("Audio/Sink"), "right")
    compare(PwDumpModel.categoryOf("Stream/Output/Audio"), "right")
    compare(PwDumpModel.categoryOf("Audio/Duplex"), "middle")
    compare(PwDumpModel.categoryOf(""), "middle")
  }

  function test_autoPosition() {
    compare(PwDumpModel.autoPosition(2, "right"), { x: 640, y: 340 })
    compare(PwDumpModel.autoPosition(0, "left"), { x: 40, y: 40 })
    compare(PwDumpModel.autoPosition(0, "bogus"), { x: 340, y: 40 })
  }

  function node(serial, name, mediaClass, ports) {
    return { serial: serial, name: name, description: "", mediaClass: mediaClass, ports: ports || [] }
  }

  function test_applyNodeDiff() {
    var a = node(1, "a", "Audio/Sink", [{ serial: 11, name: "in" }])
    var b = node(2, "b", "Audio/Source")
    PwDumpModel.applyNodeDiff(nodesModel, [a, b], { b: { x: 5, y: 6 } }, -1)
    compare(nodesModel.count, 2)
    compare(PwDumpModel.findRowIndex(nodesModel, 2), 1)
    compare(PwDumpModel.findRowIndex(nodesModel, 99), -1)
    var rowA = nodesModel.get(0)
    compare(rowA.x, 640)
    compare(rowA.y, 40)
    compare(rowA.ports, JSON.stringify(a.ports))
    compare(rowA.folded, false)
    compare(rowA.split, false)
    compare(rowA.splitOriginSerial, 0)
    compare(nodesModel.get(1).x, 5)
    compare(nodesModel.get(1).y, 6)

    // Rename a, drop b, add c: c takes the next slot in the right column.
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a2", "Audio/Sink"), node(3, "c", "Audio/Sink")], {}, -1)
    compare(nodesModel.count, 2)
    compare(nodesModel.get(0).name, "a2")
    compare(nodesModel.get(1).serial, 3)
    compare(nodesModel.get(1).y, 190)

    // A row being dragged isn't updated.
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "zzz", "Audio/Sink"), node(3, "c", "Audio/Sink")], {}, 1)
    compare(nodesModel.get(0).name, "a2")
  }

  function test_applyNodeDiffFoldOnlyEntry() {
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a", "Audio/Sink")], { a: { folded: true } }, -1)
    compare(nodesModel.get(0).x, 640)
    compare(nodesModel.get(0).folded, true)
  }

  function test_applyNodeDiffKeepsSplitParts() {
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a", "Audio/Sink")], {}, -1)
    nodesModel.append({ serial: -2, name: "a (Inputs)", description: "", mediaClass: "Audio/Sink", ports: "[]",
      x: 0, y: 0, split: false, splitOriginSerial: 1, splitRole: "input", folded: false })
    PwDumpModel.applyNodeDiff(nodesModel, [node(1, "a", "Audio/Sink")], {}, -1)
    compare(nodesModel.count, 2)
  }

  function test_applyLinkDiff() {
    PwDumpModel.applyLinkDiff(linksModel, [{ serial: 9, id: 1, state: "paused", outputPortSerial: 1, inputPortSerial: 2 }])
    compare(linksModel.count, 1)
    PwDumpModel.applyLinkDiff(linksModel, [{ serial: 9, id: 1, state: "active", outputPortSerial: 1, inputPortSerial: 2 }])
    compare(linksModel.get(0).state, "active")
    PwDumpModel.applyLinkDiff(linksModel, [])
    compare(linksModel.count, 0)
  }
}
```

- [ ] **Step 2: PortGroups tests**

`tests/tst_PortGroups.qml`:

```qml
import QtQuick
import QtTest
import "../graph/PortGroups.js" as PortGroups

TestCase {
  name: "PortGroups"

  function port(name, channel, extra) {
    return Object.assign({ name: name, channel: channel || "", direction: "output", nodeId: 1, group: "" }, extra || {})
  }

  function test_channelOf() {
    compare(PortGroups.channelOf({ channel: "fl", name: "x" }), "FL")
    compare(PortGroups.channelOf({ name: "out_L" }), "L")
    compare(PortGroups.channelOf({ name: "system:capture_1" }), "1")
    compare(PortGroups.channelOf({ name: "mono" }), "")
  }

  function test_sameNameStem() {
    verify(PortGroups.sameNameStem(port("a", "FL"), port("b", "FR")))
    verify(PortGroups.sameNameStem(port("system:capture_1"), port("system:capture_2")))
    verify(!PortGroups.sameNameStem(port("out_L"), port("in_R")))
  }

  function test_rightPartnerOf() {
    compare(PortGroups.rightPartnerOf("FL"), "FR")
    compare(PortGroups.rightPartnerOf("LEFT"), "RIGHT")
    compare(PortGroups.rightPartnerOf("AUX0"), "AUX1")
    compare(PortGroups.rightPartnerOf("AUX1"), "")
    compare(PortGroups.rightPartnerOf("1"), "2")
    compare(PortGroups.rightPartnerOf("2"), "")
    compare(PortGroups.rightPartnerOf("X"), "")
  }

  function test_canPair() {
    verify(PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR")))
    verify(!PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR", { nodeId: 2 })))
    verify(!PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR", { direction: "input" })))
    verify(!PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR", { audio: false })))
    verify(!PortGroups.canPair(port("o_FR", "FR"), port("o_FL", "FL")))
  }

  function test_groupPorts() {
    var fl = port("o_FL", "FL"), fr = port("o_FR", "FR"), mono = port("o_MONO", "MONO")
    compare(PortGroups.groupPorts([fl, mono, fr]), [[fl, fr], [mono]])
    compare(PortGroups.groupPorts([]), [])
  }

  function test_linkPairs() {
    compare(PortGroups.linkPairs(["a", "b"], ["c", "d"]), [["a", "c"], ["b", "d"]])
    compare(PortGroups.linkPairs(["a"], ["c", "d"]), [["a", "c"], ["a", "d"]])
  }
}
```

- [ ] **Step 3: PositionStore tests**

`tests/tst_PositionStore.qml`:

```qml
import QtQuick
import QtTest
import "../graph/PositionStore.js" as PositionStore

TestCase {
  name: "PositionStore"

  function test_parseLayout() {
    compare(PositionStore.parseLayout('{"a":1}'), { a: 1 })
    compare(PositionStore.parseLayout("5"), null)
    compare(PositionStore.parseLayout("null"), null)
    compare(PositionStore.parseLayout("bad"), null)
  }

  function test_load() {
    compare(PositionStore.load('{"nodes":{"a":{"x":1,"y":2,"folded":true},"b":{"split":true},"c":{"x":"1"},"d":null}}'),
      { a: { x: 1, y: 2, folded: true }, b: { split: true } })
    // Files from before the view was saved hold just the nodes map.
    compare(PositionStore.load('{"a":{"x":1,"y":2}}'), { a: { x: 1, y: 2 } })
    compare(PositionStore.load("bad"), {})
  }

  function test_hasPosition() {
    verify(PositionStore.hasPosition({ x: 1, y: 2 }))
    verify(!PositionStore.hasPosition({ x: 1 }))
    verify(!PositionStore.hasPosition(null))
  }

  function test_serialize() {
    var positions = { a: { x: 1, y: 2 } }
    var view = { zoom: 1, x: 0, y: 0 }
    compare(JSON.parse(PositionStore.serialize(positions, view)), { view: view, nodes: positions })
    compare(JSON.parse(PositionStore.serialize(positions, null)), { nodes: positions })
  }

  function test_patchesDontMutate() {
    var p = { a: { x: 1, y: 2 } }
    var folded = PositionStore.withFolded(p, "a", true)
    compare(folded.a, { x: 1, y: 2, folded: true })
    compare(p.a.folded, undefined)
    compare(PositionStore.withPosition(folded, "a", 5, 6).a, { x: 5, y: 6, folded: true })
    compare(PositionStore.withSplit({}, "b", true), { b: { split: true } })
    compare(PositionStore.withPatch({}, "c", { x: 0 }), { c: { x: 0 } })
  }

  function test_clampZoom() {
    compare(PositionStore.clampZoom(5), 2.5)
    compare(PositionStore.clampZoom(0.1), 0.3)
    compare(PositionStore.clampZoom(1), 1)
  }

  function test_loadView() {
    compare(PositionStore.loadView('{"view":{"zoom":9,"x":1,"y":2}}'), { zoom: 2.5, x: 1, y: 2 })
    compare(PositionStore.loadView('{"nodes":{}}'), null)
    compare(PositionStore.loadView('{"view":{"zoom":"1","x":1,"y":2}}'), null)
  }
}
```

- [ ] **Step 4: GeometryUtils tests**

`tests/tst_GeometryUtils.qml`:

```qml
import QtQuick
import QtTest
import "../graph/GeometryUtils.js" as GeometryUtils

TestCase {
  name: "GeometryUtils"

  function test_linkControlPoints() {
    compare(GeometryUtils.linkControlPoints(0, 0, 100, 0), { c1x: 50, c1y: 0, c2x: 50, c2y: 0 })
    compare(GeometryUtils.linkControlPoints(0, 0, 10, 0), { c1x: 40, c1y: 0, c2x: -30, c2y: 0 })
    compare(GeometryUtils.linkControlPoints(0, 0, 1000, 5), { c1x: 160, c1y: 0, c2x: 840, c2y: 5 })
  }

  function test_cubicPointAt() {
    compare(GeometryUtils.cubicPointAt(0, 0, 0, 1, 1, 2, 2, 3, 3), { x: 0, y: 0 })
    compare(GeometryUtils.cubicPointAt(1, 0, 0, 1, 1, 2, 2, 3, 3), { x: 3, y: 3 })
  }

  function test_distanceToSegment() {
    compare(GeometryUtils.distanceToSegment(0, 1, 0, 0, 2, 0), 1)
    compare(GeometryUtils.distanceToSegment(3, 0, 0, 0, 2, 0), 1)
    fuzzyCompare(GeometryUtils.distanceToSegment(1, 1, 0, 0, 0, 0), Math.SQRT2, 1e-9)
  }

  function test_distanceToCubic() {
    fuzzyCompare(GeometryUtils.distanceToCubic(50, 10, 0, 0, 50, 0, 50, 0, 100, 0), 10, 1e-6)
    fuzzyCompare(GeometryUtils.distanceToCubic(50, 10, 0, 0, 50, 0, 50, 0, 100, 0, 4), 10, 1e-6)
  }

  function test_zoomAtPoint() {
    compare(GeometryUtils.zoomAtPoint(100, 100, 0, 0, 1, 2), { x: -100, y: -100 })
    compare(GeometryUtils.zoomAtPoint(50, 50, 10, 10, 2, 2), { x: 10, y: 10 })
  }

  function test_resolveOverlaps() {
    var pinnedA = { key: "a", x: 0, y: 0, w: 10, h: 10, pinned: true }
    compare(GeometryUtils.resolveOverlaps([pinnedA, { key: "b", x: 5, y: 0, w: 10, h: 10 }], 0), { b: { x: 10, y: 0 } })
    compare(GeometryUtils.resolveOverlaps([{ key: "a", x: 0, y: 0, w: 10, h: 10 }, { key: "b", x: 5, y: 0, w: 10, h: 10 }], 0),
      { a: { x: -2, y: 0 }, b: { x: 8, y: 0 } })
    compare(GeometryUtils.resolveOverlaps([pinnedA, { key: "b", x: 50, y: 0, w: 10, h: 10 }], 0), {})
    compare(GeometryUtils.resolveOverlaps([pinnedA, { key: "b", x: 5, y: 0, w: 10, h: 10, pinned: true }], 0), {})
  }

  function test_distanceToRect() {
    compare(GeometryUtils.distanceToRect(5, 5, 0, 0, 10, 10), 0)
    compare(GeometryUtils.distanceToRect(13, 14, 0, 0, 10, 10), 5)
  }
}
```

- [ ] **Step 5: Run and commit**

Run: `make test`
Expected: all pass.

```bash
git add tests/tst_PwDumpModel.qml tests/tst_PortGroups.qml tests/tst_PositionStore.qml tests/tst_GeometryUtils.qml
git commit -m "Characterize the graph modules"
```

---

### Task 4: Characterize ALSA, pw-top and profiler modules (with real captures)

**Files:**
- Create: `tests/fixtures/Captures.js`
- Test: `tests/tst_AlsaMixerModel.qml`, `tests/tst_PwTopModel.qml`, `tests/tst_PwProfilerModel.qml`

**Interfaces:**
- Produces: `tests/fixtures/Captures.js` with `.pragma library` and string vars `procAsoundCards`, `amixerScontents`, `pwTopBatch`. Task 13 uses `pwTopBatch`.

- [ ] **Step 1: Capture real tool output**

Run from the worktree root:

```bash
mkdir -p tests/fixtures
card=$(awk '/^ *[0-9]+ \[/ && $2 != "[Loopback" {print $1; exit}' /proc/asound/cards)
python3 - "$card" <<'EOF'
import json, subprocess, sys
card = sys.argv[1]
cards = open("/proc/asound/cards").read()
amixer = subprocess.run(["amixer", "-M", "-c", card, "scontents"], capture_output=True, text=True).stdout
top = subprocess.run(["timeout", "3", "pw-top", "-b"], capture_output=True, text=True).stdout
top = "\n".join(top.splitlines()[:200])
with open("tests/fixtures/Captures.js", "w") as f:
    f.write(".pragma library\n\n// Real output captured on the developer's machine; see tests/README.md.\n")
    f.write("var procAsoundCards = %s\n" % json.dumps(cards))
    f.write("var amixerScontents = %s\n" % json.dumps(amixer))
    f.write("var pwTopBatch = %s\n" % json.dumps(top))
EOF
grep -c . tests/fixtures/Captures.js
```

Expected: the file has 6 lines, and each of the three vars holds a non-empty string. If `pwTopBatch` is `""` (nothing playing and pw-top printed nothing), start any audio (`pw-play /usr/share/sounds/freedesktop/stereo/bell.oga &` or similar) and run again.

- [ ] **Step 2: AlsaMixerModel tests**

`tests/tst_AlsaMixerModel.qml`:

```qml
import QtQuick
import QtTest
import "../alsa/AlsaMixerModel.js" as AlsaMixerModel
import "fixtures/Captures.js" as Captures

TestCase {
  name: "AlsaMixerModel"

  readonly property string cardsText:
    " 0 [PCH            ]: HDA-Intel - HDA Intel PCH\n" +
    "                      HDA Intel PCH at 0xf7f10000 irq 32\n" +
    " 1 [USB44          ]: USB-Audio - USB Audio 4x4\n" +
    "                      Generic USB Audio 4x4 at usb-0000:00:00.0-1, high speed\n"

  readonly property string controlsText: [
    "Simple mixer control 'Master',0",
    "  Capabilities: pvolume pswitch",
    "  Playback channels: Front Left - Front Right",
    "  Limits: Playback 0 - 87",
    "  Mono:",
    "  Front Left: Playback 44 [50%] [-32.25dB] [on]",
    "  Front Right: Playback 87 [100%] [0.00dB] [off]",
    "Simple mixer control 'Capture',0",
    "  Capabilities: cvolume cswitch",
    "  Capture channels: Front Left - Front Right",
    "  Limits: Capture 0 - 63",
    "  Front Left: Capture 0 [0%] [-17.25dB] [off]",
    "  Front Right: Capture 0 [0%] [-17.25dB] [off]",
    "Simple mixer control 'Input Source',0",
    "  Capabilities: cenum",
    "  Items: 'Front Mic' 'Rear Mic' 'Line'",
    "  Item0: 'Rear Mic'",
    "Simple mixer control 'Beep',1",
    "  Capabilities: pswitch",
    "  Mono: Playback [on]",
    "Simple mixer control 'PCM',0",
    "  Capabilities: volume",
    "  Mono: 63 [100%] [0.00dB] [on]",
    "Simple mixer control 'Nothing',0",
    "  Capabilities: pvolume"
  ].join("\n")

  function test_parseCards() {
    compare(AlsaMixerModel.parseCards(cardsText), [
      { index: 0, id: "PCH", name: "HDA Intel PCH", longName: "HDA Intel PCH at 0xf7f10000 irq 32" },
      { index: 1, id: "USB44", name: "USB Audio 4x4", longName: "Generic USB Audio 4x4 at usb-0000:00:00.0-1, high speed" }
    ])
    verify(AlsaMixerModel.parseCards(Captures.procAsoundCards).length > 0)
  }

  function test_pickCardAndCardById() {
    var cards = AlsaMixerModel.parseCards(cardsText)
    compare(AlsaMixerModel.pickCard(cards, "USB44"), "USB44")
    compare(AlsaMixerModel.pickCard(cards, "gone"), "PCH")
    compare(AlsaMixerModel.pickCard([{ id: "Loopback" }, { id: "X" }], ""), "X")
    compare(AlsaMixerModel.pickCard([{ id: "Loopback" }], ""), "Loopback")
    compare(AlsaMixerModel.pickCard([], "x"), "")
    compare(AlsaMixerModel.cardById(cards, "USB44").index, 1)
    compare(AlsaMixerModel.cardById(cards, "nope"), null)
  }

  function test_readingHelpers() {
    var d = AlsaMixerModel.newDirection()
    compare(d, { percent: -1, db: "", on: null, channels: 0 })
    AlsaMixerModel.addReading(d, "50", "-3dB", "on")
    AlsaMixerModel.addReading(d, "20", "x", "off")
    compare(d, { percent: 50, db: "-3dB", on: true, channels: 2 })
    var off = AlsaMixerModel.newDirection()
    AlsaMixerModel.addReading(off, undefined, undefined, "off")
    compare(off.on, false)
    verify(AlsaMixerModel.isMetaLine("Limits: Playback 0 - 87"))
    verify(!AlsaMixerModel.isMetaLine("Front Left: Playback 1 [1%]"))
    compare(AlsaMixerModel.parseQuoted(" 'a' 'b c'"), ["a", "b c"])
  }

  function test_readChannelLine() {
    var ctl = { playback: AlsaMixerModel.newDirection(), capture: AlsaMixerModel.newDirection() }
    AlsaMixerModel.readChannelLine(ctl, "Front Left: Playback 0 [0%] [off] Capture 0 [0%] [on]")
    compare(ctl.playback.percent, 0)
    compare(ctl.playback.on, false)
    compare(ctl.capture.on, true)
  }

  function test_capsAndFinalize() {
    verify(AlsaMixerModel.hasCap({ caps: ["pvolume"] }, ["volume", "pvolume"]))
    verify(!AlsaMixerModel.hasCap({ caps: [] }, ["volume"]))
    var ctl = { name: "PCM", index: 2, caps: ["pvolume"], playback: { percent: 10, db: "", on: null, channels: 1 },
      capture: AlsaMixerModel.newDirection(), enumItems: [], enumCurrent: "" }
    AlsaMixerModel.finalize(ctl)
    verify(ctl.hasPlaybackVolume)
    verify(!ctl.hasPlaybackSwitch)
    compare(ctl.key, "PCM,2")
    compare(ctl.label, "PCM 3")
    compare(AlsaMixerModel.controlSpec({ name: "Master", index: 0 }), "Master,0")
  }

  function test_parseControls() {
    var controls = AlsaMixerModel.parseControls(controlsText)
    compare(controls.map(function(c) { return c.label }), ["Master", "Capture", "Input Source", "Beep 2", "PCM"])
    compare(controls[0].playback, { percent: 100, db: "0.00dB", on: true, channels: 2 })
    verify(controls[0].hasPlaybackVolume && controls[0].hasPlaybackSwitch)
    compare(controls[1].capture.on, false)
    verify(controls[1].hasCaptureVolume && controls[1].hasCaptureSwitch)
    compare(controls[2].enumItems, ["Front Mic", "Rear Mic", "Line"])
    compare(controls[2].enumCurrent, "Rear Mic")
    verify(controls[2].isEnum)
    verify(controls[3].hasPlaybackSwitch && !controls[3].hasPlaybackVolume)
    compare(controls[4].playback.percent, 100)

    var real = AlsaMixerModel.parseControls(Captures.amixerScontents)
    verify(real.length > 0)
    for (var i = 0; i < real.length; i++) verify(real[i].key.indexOf(",") > 0)
  }

  function test_args() {
    var master = { key: "Master,0" }
    compare(AlsaMixerModel.volumeArgs(1, master, "playback", 104.6),
      ["amixer", "-q", "-M", "-c", "1", "sset", "Master,0", "100%", "playback"])
    compare(AlsaMixerModel.volumeArgs(1, master, "capture", -3)[7], "0%")
    compare(AlsaMixerModel.switchArgs(1, { key: "Capture,0" }, "capture", true),
      ["amixer", "-q", "-c", "1", "sset", "Capture,0", "cap"])
    compare(AlsaMixerModel.switchArgs(1, master, "playback", false)[6], "mute")
    compare(AlsaMixerModel.switchArgs(1, master, "playback", true)[6], "unmute")
    compare(AlsaMixerModel.switchArgs(1, master, "capture", false)[6], "nocap")
    compare(AlsaMixerModel.enumArgs(0, { key: "Input Source,0" }, "Line"),
      ["amixer", "-q", "-c", "0", "sset", "Input Source,0", "Line"])
  }

  function test_cycleEnum() {
    compare(AlsaMixerModel.cycleEnum({ enumItems: ["a", "b", "c"], enumCurrent: "c" }, 1), "a")
    compare(AlsaMixerModel.cycleEnum({ enumItems: ["a", "b", "c"], enumCurrent: "a" }, -1), "c")
    compare(AlsaMixerModel.cycleEnum({ enumItems: ["a", "b"], enumCurrent: "?" }, 1), "b")
    compare(AlsaMixerModel.cycleEnum({ enumItems: [], enumCurrent: "" }, 1), "")
  }

  function test_eventTouchesCard() {
    verify(AlsaMixerModel.eventTouchesCard("node hw:2, #4 (2,0,0,PCM Playback Volume,0) VALUE", 2))
    verify(!AlsaMixerModel.eventTouchesCard("node hw:2, #4 (2,0,0,PCM Playback Volume,0) VALUE", 1))
  }

  function test_rows() {
    var rows = AlsaMixerModel.flattenRows(AlsaMixerModel.parseControls(controlsText))
    compare(rows.map(function(r) { return r.type + ":" + r.direction }),
      ["volume:playback", "volume:capture", "enum:", "switch:playback", "volume:playback"])
    compare(AlsaMixerModel.rowReading(rows[1]), rows[1].ctl.capture)
    compare(AlsaMixerModel.rowReading(rows[0]), rows[0].ctl.playback)
    verify(AlsaMixerModel.rowHasSwitch(rows[0]))
    verify(!AlsaMixerModel.rowHasSwitch(rows[2]))
  }
}
```

- [ ] **Step 3: PwTopModel tests**

`tests/tst_PwTopModel.qml`:

```qml
import QtQuick
import QtTest
import "../pwtop/PwTopModel.js" as PwTopModel
import "fixtures/Captures.js" as Captures

TestCase {
  name: "PwTopModel"

  // pw-top -b's row: nine fields, a 16-char FORMAT column, then the name.
  function row(state, id, err, format, name) {
    return state + "     " + id + "   1024  48000   12.3us   45.6us   0.01   0.04      " + err + " "
      + (format + "                ").substring(0, 16) + name
  }

  function test_parseLine() {
    compare(PwTopModel.parseLine(row("R", 42, 3, "S32LE 2 48000", "+ firefox")), {
      state: "R", id: 42, quant: 1024, rate: 48000, wait: "12.3us", busy: "45.6us",
      waitQuant: "0.01", busyQuant: "0.04", err: 3, format: "S32LE 2 48000", name: "firefox", follower: true
    })
    compare(PwTopModel.parseLine(row("I", 7, 0, "", "Dummy-Driver")).follower, false)
    compare(PwTopModel.parseLine("S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME"), null)
  }

  function test_parseCycle() {
    var rows = PwTopModel.parseCycle(["S   ID  QUANT", row("R", 1, 0, "", "a"), row("I", 2, 0, "", "b")])
    compare(rows.map(function(r) { return r.id }), [1, 2])

    var real = PwTopModel.parseCycle(Captures.pwTopBatch.split("\n"))
    verify(real.length > 0)
    for (var i = 0; i < real.length; i++) {
      verify(!isNaN(real[i].id))
      verify(real[i].name.length > 0)
    }
  }

  function test_applyErrBaseline() {
    var rows = [{ id: 1, err: 5 }, { id: 2, err: 1 }]
    var baseline = { 1: 2, 2: 4 }
    var result = PwTopModel.applyErrBaseline(rows, baseline)
    compare(rows.map(function(r) { return r.err }), [3, 1])
    compare(result, { raw: { 1: 5, 2: 1 }, total: 4 })
    // Node 2's count dropped below its saved one: a recreated node.
    compare(baseline, { 1: 2 })
  }
}
```

- [ ] **Step 4: PwProfilerModel tests**

`tests/tst_PwProfilerModel.qml`:

```qml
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
```

- [ ] **Step 5: Run and commit**

Run: `make test`
Expected: all pass.

```bash
git add tests/
git commit -m "Characterize ALSA, pw-top and profiler modules against real captures"
```

---

### Task 5: GraphLogic: link hit test and port menu (bugs 1 and 2)

**Files:**
- Create: `graph/GraphLogic.js`
- Modify: `graph/GraphView.qml` (`portPos`, `connectionsForPort`, `openPortMenu`, `panArea.onClicked`)
- Test: `tests/tst_GraphLogic.qml`

**Interfaces:**
- Produces (in `graph/GraphLogic.js`):
  - `linkAtPoint(links, x, y, endpointOf, maxDist) -> serial | -1`. `links` are `{serial, outputPortSerial, inputPortSerial}`. `endpointOf(portSerial)` returns `{x, y}` or `null`.
  - `connectionsForPort(links, serial, direction, portOf, nodeOf) -> [{linkSerial, outId, inId, label}]`.
  - `portConnections(serials, direction, links, portOf, nodeOf) -> [{linkSerial, outId, inId, label}]`. Skips serials whose port is gone.
  - `portMenuModel(conns) -> [{label, enabled?} | {label, disconnect: conn} | {separator: true} | {label, disconnectAll: true}]`.
- Produces (in `GraphView.qml`): `linkRows() -> [linkRow]`, `portPosOrNull(serial) -> point | null`.

- [ ] **Step 1: Write the failing tests**

`tests/tst_GraphLogic.qml`:

```qml
import QtQuick
import QtTest
import "../graph/GraphLogic.js" as GraphLogic

TestCase {
  name: "GraphLogic"

  function lookup(table) {
    return function(serial) { return table[serial] || null }
  }

  // ---- linkAtPoint ----

  readonly property var twoLinks: [
    { serial: 1, outputPortSerial: 10, inputPortSerial: 11 },
    { serial: 2, outputPortSerial: 30, inputPortSerial: 31 }
  ]
  readonly property var endpoints: ({
    10: { x: 0, y: 0 }, 11: { x: 100, y: 0 }, 30: { x: 0, y: 8 }, 31: { x: 100, y: 8 }
  })

  function test_linkAtPoint() {
    compare(GraphLogic.linkAtPoint(twoLinks, 50, -3, lookup(endpoints), 10), 1)
    // Nearest wins: y=5 is 5 from link 1 and 3 from link 2.
    compare(GraphLogic.linkAtPoint(twoLinks, 50, 5, lookup(endpoints), 10), 2)
    compare(GraphLogic.linkAtPoint(twoLinks, 50, 40, lookup(endpoints), 10), -1)
  }

  // Bug 2: a link whose handles are missing isn't drawn, so a click near the
  // canvas origin, where missing endpoints used to sit, must not hit it.
  function test_linkAtPointSkipsLinksWithoutEndpoints() {
    var links = [{ serial: 7, outputPortSerial: 70, inputPortSerial: 71 }]
    compare(GraphLogic.linkAtPoint(links, 1, 1, lookup({}), 10), -1)
    compare(GraphLogic.linkAtPoint(links, 1, 1, lookup({ 70: { x: 0, y: 0 } }), 10), -1)
  }

  // ---- port menu ----

  readonly property var ports: ({
    10: { serial: 10, id: 31, name: "output_FL" },
    11: { serial: 11, id: 32, name: "output_FR" },
    20: { serial: 20, id: 41, name: "playback_FL" }
  })
  readonly property var nodesByPort: ({ 10: { name: "firefox", description: "" }, 20: { name: "alsa", description: "USB Audio" } })
  readonly property var menuLinks: [{ serial: 1, outputPortSerial: 10, inputPortSerial: 20 }]

  function test_connectionsForPort() {
    compare(GraphLogic.connectionsForPort(menuLinks, 10, "output", lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "playback_FL (USB Audio)" }])
    compare(GraphLogic.connectionsForPort(menuLinks, 20, "input", lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "output_FL (firefox)" }])
    compare(GraphLogic.connectionsForPort(menuLinks, 11, "output", lookup(ports), lookup(nodesByPort)), [])
    compare(GraphLogic.connectionsForPort(menuLinks, 10, "output", lookup({ 10: ports[10] }), lookup({})),
      [{ linkSerial: 1, outId: 31, inId: null, label: "port" }])
  }

  function test_portConnectionsPrefixesPairs() {
    compare(GraphLogic.portConnections([10, 11], "output", menuLinks, lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "output_FL ↔ playback_FL (USB Audio)" }])
    compare(GraphLogic.portConnections([10], "output", menuLinks, lookup(ports), lookup(nodesByPort))[0].label,
      "playback_FL (USB Audio)")
  }

  // Bug 1: a pair whose port vanished used to throw on `.name` of null.
  function test_portConnectionsSkipsVanishedPorts() {
    compare(GraphLogic.portConnections([10, 99], "output", menuLinks, lookup(ports), lookup(nodesByPort)),
      [{ linkSerial: 1, outId: 31, inId: 41, label: "output_FL ↔ playback_FL (USB Audio)" }])
  }

  function test_portMenuModel() {
    compare(GraphLogic.portMenuModel([]), [{ label: "No connections", enabled: false }])
    var conn = { linkSerial: 1, outId: 31, inId: 41, label: "x" }
    compare(GraphLogic.portMenuModel([conn]), [
      { label: "Disconnect from x", disconnect: conn },
      { separator: true },
      { label: "Disconnect all", disconnectAll: true }
    ])
  }
}
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL. `tst_GraphLogic.qml` can't load `../graph/GraphLogic.js` (file not found / module error).

- [ ] **Step 3: Implement GraphLogic.js (first slice)**

`graph/GraphLogic.js`:

```js
.pragma library
.import "GeometryUtils.js" as GeometryUtils

// The patchbay's decisions that don't need the scene: what a click hits,
// what a menu lists, and so on. Callers pass plain rows (ListModel.get()
// results) and lookup callbacks; nothing here touches items.

// The link under a click, or -1. `endpointOf(portSerial)` is a port's
// canvas position, or null while its handle isn't on screen: LinkLayer
// doesn't draw such a link, so it can't be clicked either.
function linkAtPoint(links, x, y, endpointOf, maxDist) {
  var hit = -1
  var best = maxDist
  for (var i = 0; i < links.length; i++) {
    var link = links[i]
    var from = endpointOf(link.outputPortSerial)
    var to = endpointOf(link.inputPortSerial)
    if (!from || !to) continue
    var ctrl = GeometryUtils.linkControlPoints(from.x, from.y, to.x, to.y)
    var dist = GeometryUtils.distanceToCubic(x, y, from.x, from.y, ctrl.c1x, ctrl.c1y, ctrl.c2x, ctrl.c2y, to.x, to.y)
    if (dist < best) { best = dist; hit = link.serial }
  }
  return hit
}

// One port's links, labeled by the port at the other end.
function connectionsForPort(links, serial, direction, portOf, nodeOf) {
  var result = []
  for (var i = 0; i < links.length; i++) {
    var link = links[i]
    var mySerial = direction === "output" ? link.outputPortSerial : link.inputPortSerial
    if (mySerial !== serial) continue
    var otherSerial = direction === "output" ? link.inputPortSerial : link.outputPortSerial
    var otherPort = portOf(otherSerial)
    var otherNode = nodeOf(otherSerial)
    var outPort = portOf(link.outputPortSerial)
    var inPort = portOf(link.inputPortSerial)
    result.push({
      linkSerial: link.serial,
      outId: outPort ? outPort.id : null,
      inId: inPort ? inPort.id : null,
      label: (otherPort ? otherPort.name : "port")
        + (otherNode ? " (" + (otherNode.description || otherNode.name) + ")" : "")
    })
  }
  return result
}

// Every connection of `serials` (one port or a stereo pair). A pair's
// labels name their own port, since the two can be linked to different
// places. A port that vanished since the menu was asked for is skipped.
function portConnections(serials, direction, links, portOf, nodeOf) {
  var conns = []
  for (var n = 0; n < serials.length; n++) {
    var port = portOf(serials[n])
    if (!port) continue
    var prefix = serials.length > 1 ? port.name + " ↔ " : ""
    var portConns = connectionsForPort(links, serials[n], direction, portOf, nodeOf)
    for (var c = 0; c < portConns.length; c++)
      conns.push(Object.assign({}, portConns[c], { label: prefix + portConns[c].label }))
  }
  return conns
}

// A port menu's rows: "Disconnect from" per connection, then "Disconnect
// all"; or a disabled "No connections".
function portMenuModel(conns) {
  if (conns.length === 0) return [{ label: "No connections", enabled: false }]
  var rows = conns.map(function(conn) {
    return { label: "Disconnect from " + conn.label, disconnect: conn }
  })
  rows.push({ separator: true })
  rows.push({ label: "Disconnect all", disconnectAll: true })
  return rows
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire GraphView.qml**

In `graph/GraphView.qml`:

1. Add the import after the other JS imports:
   ```qml
   import "GraphLogic.js" as GraphLogic
   ```
2. Replace the whole `function portPos(serial) { ... }` with:
   ```qml
     // A port's canvas position, or null while its handle isn't on screen.
     function portPosOrNull(serial) {
       var foldedAnchor = root.foldedPortAnchor(serial)
       if (foldedAnchor) return foldedAnchor
       var handle = portHandles[serial]
       if (!handle) return null
       return handle.mapToItem(canvasItem, handle.width / 2, handle.height / 2)
     }

     function portPos(serial) {
       return root.portPosOrNull(serial) || { x: 0, y: 0 }
     }

     // The link rows as a plain array, for GraphLogic.
     function linkRows() {
       var rows = []
       for (var i = 0; i < linksModel.count; i++) rows.push(linksModel.get(i))
       return rows
     }
   ```
3. Delete `function connectionsForPort(serial, direction) { ... }`. `openPortMenu` was its only caller.
4. Replace the whole `function openPortMenu(serials, direction, menuX, menuY) { ... }` (keep the two comment lines above it) with:
   ```qml
     function openPortMenu(serials, direction, menuX, menuY) {
       var conns = GraphLogic.portConnections(serials, direction, root.linkRows(),
         root.findPortBySerial, root.findNodeRowByPortSerial)
       var entries = GraphLogic.portMenuModel(conns).map(function(row) {
         if (row.disconnect) {
           return { label: row.label, action: function() { root.disconnectLink(row.disconnect.linkSerial) } }
         }
         if (row.disconnectAll) {
           return { label: row.label, action: function() {
             for (var j = 0; j < conns.length; j++) {
               if (conns[j].outId !== null && conns[j].inId !== null) root.queueDisconnect(conns[j].outId, conns[j].inId)
             }
           } }
         }
         return row
       })
       contextMenu.openAt(menuX, menuY, entries)
     }
   ```
5. In `panArea`'s `onClicked`, replace everything from `var point = root.viewToCanvas(mouse.x, mouse.y)` through `if (hitSerial >= 0) root.disconnectLink(hitSerial)` with:
   ```qml
         var point = root.viewToCanvas(mouse.x, mouse.y)
         var hitSerial = GraphLogic.linkAtPoint(root.linkRows(), point.x, point.y, root.portPosOrNull, 10 / root.zoomLevel)
         if (hitSerial >= 0) root.disconnectLink(hitSerial)
   ```
   Keep the following `root.clearSelection()` line.

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, and `live check: OK`.

- [ ] **Step 7: Commit**

```bash
git add graph/GraphLogic.js graph/GraphView.qml tests/tst_GraphLogic.qml
git commit -m "Fix phantom link clicks and port-menu crash via GraphLogic

A click near the canvas origin could disconnect a link whose handles were
missing (portPos fell back to 0,0), and a stereo pair's menu threw when one
of its ports had vanished. Both decisions move to GraphLogic.js with tests."
```

---

### Task 6: Stats.js (and the clockLabel null guard)

**Files:**
- Create: `panel/Stats.js`
- Modify: `Panel.qml` (clock/xrun block between `mainGraph` and `pwDumpProc`)
- Test: `tests/tst_Stats.qml`

**Interfaces:**
- Produces (in `panel/Stats.js`): `MIN_METER_CYCLE_SECONDS`, `sortedGraphs(graphsById) -> [graph]`, `clockLabel(graph, nodes) -> string`, `perClockLines(graphs, nodes, format) -> string`, `sharedOrPerClock(graphs, nodes, format) -> string`, `meterAllowed(available, graph) -> bool`, `xrunTip(graphs, nodes, xrunsOf, total) -> string`.
- Keeps on Panel (Task 17 uses these): `clockGraphs`, `perClockLines(format)`, `sharedOrPerClock(format)`, `meterAllowed(node)`, `formatGraphLatency(g)`, `xrunTip`, `mainGraph`, `profiler`.

- [ ] **Step 1: Write the failing tests**

`tests/tst_Stats.qml`:

```qml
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
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `tst_Stats.qml` can't load `../panel/Stats.js`.

- [ ] **Step 3: Implement**

`panel/Stats.js`:

```js
.pragma library

// The panel's profiler readouts: which clock is which, and the tooltips
// listing them. `graphs` come from PwProfilerModel (byId values); `nodes`
// is the Pipewire node list, whose entries can be null mid-update.

// A level meter is a stream in the node's graph, processed on the shell's
// non-realtime thread. Graphs with shorter cycles than this (a 192 kHz
// interface at 256 samples is 1.3 ms) make it miss deadlines, which shows
// up as xruns.
var MIN_METER_CYCLE_SECONDS = 0.004

// Biggest clock first.
function sortedGraphs(graphsById) {
  var list = []
  for (var id in graphsById) list.push(graphsById[id])
  return list.sort(function(a, b) { return b.nodes.length - a.nodes.length })
}

function clockLabel(graph, nodes) {
  for (var i = 0; i < nodes.length; i++) {
    var n = nodes[i]
    if (n && n.id === graph.id) return n.description || n.nickname || n.name
  }
  return graph.name
}

function perClockLines(graphs, nodes, format) {
  return graphs.map(function(g) { return clockLabel(g, nodes) + ": " + format(g) }).join("\n")
}

// One line when every clock agrees, else a line per clock.
function sharedOrPerClock(graphs, nodes, format) {
  if (graphs.length === 0) return ""
  var first = format(graphs[0])
  var same = graphs.every(function(g) { return format(g) === first })
  return same ? "All clocks: " + first : perClockLines(graphs, nodes, format)
}

// `graph` is the node's graph, or null when the node is idle: metering
// would wake it, so idle nodes get no meter either.
function meterAllowed(available, graph) {
  return !!available && !!graph && graph.rate > 0 && graph.quantum / graph.rate >= MIN_METER_CYCLE_SECONDS
}

function xrunTip(graphs, nodes, xrunsOf, total) {
  if (graphs.length === 0) return "Click to reset (r)"
  var perClock = 0
  var lines = graphs.map(function(g) {
    var n = xrunsOf(g)
    perClock += n
    return clockLabel(g, nodes) + ": " + n
  })
  var idle = total - perClock
  if (idle > 0) lines.push("Idle or removed nodes: " + idle)
  return lines.join("\n") + "\nClick to reset (r)"
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire Panel.qml**

1. Add after `import "profiler/PwProfilerModel.js" as PwProfilerModel`:
   ```qml
   import "panel/Stats.js" as Stats
   ```
2. Replace everything from `readonly property var clockGraphs: {` down to the end of the `readonly property string xrunTip: { ... }` block with the code below. That covers `clockGraphs`, `clockLabel`, `perClockLines`, `sharedOrPerClock`, the meter comment, `minMeterCycleSeconds`, `meterAllowed`, `formatGraphLatency` and `xrunTip`. Keep the two `mainGraph` comment lines and the `mainGraph` property above it unchanged.
   ```qml
     readonly property var clockGraphs: Stats.sortedGraphs(profiler.graphs)

     function perClockLines(format) {
       return Stats.perClockLines(root.clockGraphs, root.nodes, format)
     }

     // One line when every clock agrees, else a line per clock.
     function sharedOrPerClock(format) {
       return Stats.sharedOrPerClock(root.clockGraphs, root.nodes, format)
     }

     // Meters only run on graphs whose cycles the shell can keep up with.
     function meterAllowed(node) {
       if (!node) return false
       return Stats.meterAllowed(profiler.available, PwProfilerModel.graphFor(profiler.graphs, node.id))
     }

     function formatGraphLatency(g) {
       return PwProfilerModel.formatLatency(g.quantum, g.rate)
     }

     readonly property string xrunTip: {
       var _dep = profiler.xrunRevision
       return Stats.xrunTip(root.clockGraphs, root.nodes, profiler.graphXruns, profiler.xrunTotal)
     }
   ```

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`.

- [ ] **Step 7: Commit**

```bash
git add panel/Stats.js Panel.qml tests/tst_Stats.qml
git commit -m "Move profiler readouts to Stats.js, guard null nodes in clockLabel"
```

---

### Task 7: Cursor.js (bug 4: stepTab follows the tab cursor)

**Files:**
- Create: `panel/Cursor.js`
- Modify: `Panel.qml` (cursor functions, `adjustVolume`, `ensureCursorVisible`, `onTextKey`, bar `onWheelMoved`)
- Test: `tests/tst_Cursor.qml`

**Interfaces:**
- Produces (in `panel/Cursor.js`). `state` = `{cursorActive, focusSection, selectedIndex, tabCursorIndex, activeView}`; `ctx` = `{tabIds, contentCount, wideView}`.
  - `VOLUME_STEP` (0.05)
  - `focusTabs(state, ctx)`, `stepTab(state, direction, ctx)`, `move(state, dy, ctx)`, `clamp(state, count)`: each returns a new state.
  - `contentCursorAt(state, index) -> bool`, `rowIndex(state, count) -> int` (-1 for none).
  - `volumeCeiling(kind) -> number`, `steppedVolume(volume, direction, kind) -> number`.
  - `scrollTarget({itemTop, itemHeight, contentY, viewHeight, contentHeight, margin}) -> number | null`.
  - `textKeyAction(key, activeView) -> "resetXruns" | "clearErrors" | "copy" | "mute" | null`.
- Keeps on Panel (used by MixerRow/ConfigCard/AlsaMixerView): `focusTabs()`, `stepTab(d)`, `moveCursor(dy)`, `clampCursor()`, `contentCursorAt(i)`, `setContentCursor(i)`, `setHeaderCursor()`, `currentContentRow()`, `volumeCeiling(kind)`, `ensureCursorVisible(item)`.

- [ ] **Step 1: Write the failing tests**

`tests/tst_Cursor.qml`:

```qml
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
    compare(Cursor.clamp(state({ selectedIndex: 5 }), 3).selectedIndex, 2)
    compare(Cursor.clamp(state({ selectedIndex: -1 }), 3).selectedIndex, 0)
    compare(Cursor.clamp(state(), 0).focusSection, "tabs")
    compare(Cursor.clamp(state({ focusSection: "tabs", selectedIndex: 9 }), 1), state({ focusSection: "tabs", selectedIndex: 9 }))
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
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `../panel/Cursor.js` not found.

- [ ] **Step 3: Implement**

`panel/Cursor.js`:

```js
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

// After the rows change: keep the cursor on a row, or on the tabs if none.
function clamp(state, count) {
  if (state.focusSection !== "content") return state
  if (count === 0) return withChanges(state, { focusSection: "tabs" })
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
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire Panel.qml**

1. Add `import "panel/Cursor.js" as Cursor` next to the Stats import.
2. Replace the two functions `focusTabs()` and `stepTab(direction)` (right after `property int tabCursorIndex: 0`) with:
   ```qml
     readonly property var tabIds: tabDefs.map(function(t) { return t.id })

     function cursorState() {
       return { cursorActive: cursorActive, focusSection: focusSection, selectedIndex: selectedIndex,
         tabCursorIndex: tabCursorIndex, activeView: activeView }
     }

     function cursorContext() {
       return { tabIds: tabIds, contentCount: contentCount(), wideView: wideView }
     }

     // activeView goes last: its change handler resets selectedIndex.
     function applyCursor(state) {
       cursorActive = state.cursorActive
       focusSection = state.focusSection
       selectedIndex = state.selectedIndex
       tabCursorIndex = state.tabCursorIndex
       activeView = state.activeView
     }

     function focusTabs() {
       applyCursor(Cursor.focusTabs(cursorState(), cursorContext()))
     }

     function stepTab(direction) {
       applyCursor(Cursor.stepTab(cursorState(), direction, cursorContext()))
     }
   ```
3. Replace the body of `moveCursor(dy)` with
   `applyCursor(Cursor.move(cursorState(), dy, cursorContext()))`.
4. Replace the body of `contentCursorAt(index)` with
   `return Cursor.contentCursorAt(cursorState(), index)`.
5. Replace the body of `currentContentRow()` with:
   ```qml
       var rows = contentRows()
       var index = Cursor.rowIndex(cursorState(), rows.length)
       return index >= 0 ? rows[index] : null
   ```
6. Replace the body of `volumeCeiling(kind)` with `return Cursor.volumeCeiling(kind)`. Leave its comment line out; the comment now lives in Cursor.js.
7. In `adjustVolume`, replace the last line (`row.audio.volume = Math.max(...)`) with:
   ```qml
       row.audio.volume = Cursor.steppedVolume(row.audio.volume, direction, activeView)
   ```
8. Replace the body of `ensureCursorVisible(item)` (keep its comment) with:
   ```qml
       if (!item || !scrollArea) return
       var flick = scrollArea.contentItem
       if (!flick || flick.contentY === undefined) return
       var pt = item.mapToItem(flick.contentItem || flick, 0, 0)
       var next = Cursor.scrollTarget({
         itemTop: pt.y, itemHeight: item.height || 0, contentY: flick.contentY,
         viewHeight: flick.height, contentHeight: flick.contentHeight || 0, margin: 6
       })
       if (next !== null) flick.contentY = next
   ```
9. Replace the body of `clampCursor()` with
   `applyCursor(Cursor.clamp(cursorState(), contentCount()))`.
10. In `BarIconButton.onWheelMoved`, change `wheel.steps * 0.05` to `wheel.steps * Cursor.VOLUME_STEP`.
11. Replace `PanelKeyCatcher.onTextKey` with:
    ```qml
          onTextKey: function(t) {
            var action = Cursor.textKeyAction(t, root.activeView)
            if (action === "resetXruns") profiler.resetXruns()
            else if (action === "clearErrors") pwTopView.clearErrors()
            else if (action === "copy") pwTopView.copyToClipboard()
            else if (action === "mute" && root.cursorActive) {
              var row = root.currentContentRow()
              if (row && root.activeView === "alsa") alsaMixerView.toggleSwitch(root.selectedIndex)
              else if (row && row.audio) row.audio.muted = !row.audio.muted
            }
          }
    ```
12. In MixerRow's `PanelSlider`, change `step: 0.05` to `step: Cursor.VOLUME_STEP`.

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. The script's Left×7/Right×7 tab walk goes through `stepTab`. Watch it visit every tab.

- [ ] **Step 7: Commit**

```bash
git add panel/Cursor.js Panel.qml tests/tst_Cursor.qml
git commit -m "Move the panel cursor to Cursor.js; step tabs from the tab cursor

h/l stepped from the active tab, so after the mouse moved the tab cursor
the step started from the wrong tab."
```

---

### Task 8: Devices.js

**Files:**
- Create: `panel/Devices.js`
- Modify: `Panel.qml` (`candidateSinks`, `candidateSources`, `appStreams`, `rawAudioSinks`, `rawAudioSources`, `audioSinks`, `audioSources`, `volumeSink`, `outputIcon`, `sinkAvailable`, ConfigCard `profileOptions`)
- Test: `tests/tst_Devices.qml`

**Interfaces:**
- Produces (in `panel/Devices.js`): `GLYPH_MUTED`, `GLYPH_HEADPHONES`, `filterNodes(nodes, keep)`, `candidateSinks(nodes)`, `candidateSources(nodes)`, `appStreams(nodes, isKind)`, `sinkAvailable(node, availability, loaded)`, `withDefaultFirst(list, defaultNode)`, `availableSinks(candidates, defaultSink, availability, loaded)`, `orCached(list, cached)`, `volumeSink(nodes, sink, volumeSinkName)`, `outputIcon(sink, muted, volume)`, `profileOptions(card)`. All list functions return new JS arrays.

- [ ] **Step 1: Write the failing tests**

`tests/tst_Devices.qml`:

```qml
import QtQuick
import QtTest
import "../Model.js" as Model
import "../panel/Devices.js" as Devices

TestCase {
  name: "Devices"

  function g(cp) { return String.fromCodePoint(cp) }

  // Built fresh per test: the list helpers compare nodes by identity.
  function fx() {
    var f = {
      sinkA: { id: 1, name: "alsa_output.a", isSink: true, isStream: false, audio: { volume: 0.5 } },
      sinkB: { id: 2, name: "alsa_output.b", isSink: true, isStream: false, audio: {} },
      src: { id: 3, name: "alsa_input.mic", isSink: false, isStream: false, audio: {} },
      qsMeter: { id: 4, name: "quickshell", isSink: false, isStream: false, audio: {} },
      play: { id: 5, name: "firefox", isSink: true, isStream: true },
      playInternal: { id: 6, name: "quickshell", isSink: true, isStream: true },
      rec: { id: 7, name: "obs", isSink: false, isStream: true }
    }
    // null entries happen while Pipewire.nodes updates.
    f.nodes = [null, f.sinkA, f.sinkB, f.src, f.qsMeter, f.play, f.playInternal, f.rec]
    return f
  }

  function test_filterNodes() {
    var f = fx()
    compare(Devices.filterNodes(f.nodes, function(n) { return n.id > 6 }), [f.rec])
  }

  function test_candidates() {
    var f = fx()
    compare(Devices.candidateSinks(f.nodes), [f.sinkA, f.sinkB])
    compare(Devices.candidateSources(f.nodes), [f.src])
    compare(Devices.appStreams(f.nodes, Model.isPlaybackStream), [f.play])
    compare(Devices.appStreams(f.nodes, Model.isRecordingStream), [f.rec])
  }

  function test_sinkAvailable() {
    var f = fx()
    verify(Devices.sinkAvailable(f.sinkB, { "alsa_output.b": false }, false))
    verify(!Devices.sinkAvailable(f.sinkB, { "alsa_output.b": false }, true))
    verify(Devices.sinkAvailable(f.sinkA, { "alsa_output.b": false }, true))
    verify(Devices.sinkAvailable(null, {}, true))
  }

  function test_withDefaultFirst() {
    var f = fx()
    var withB = Devices.withDefaultFirst([f.sinkA], f.sinkB)
    verify(withB[0] === f.sinkB && withB[1] === f.sinkA)
    compare(Devices.withDefaultFirst([f.sinkA, f.sinkB], f.sinkB).length, 2)
    compare(Devices.withDefaultFirst([f.sinkA], null).length, 1)
  }

  function test_availableSinks() {
    var f = fx()
    var unavailableB = { "alsa_output.b": false }
    var onlyA = Devices.availableSinks([f.sinkA, f.sinkB], f.sinkA, unavailableB, true)
    verify(onlyA.length === 1 && onlyA[0] === f.sinkA)
    // The default always shows, even when reported unavailable.
    var defaultB = Devices.availableSinks([f.sinkA, f.sinkB], f.sinkB, unavailableB, true)
    verify(defaultB.length === 2 && defaultB[0] === f.sinkB && defaultB[1] === f.sinkA)
    compare(Devices.availableSinks([f.sinkA, f.sinkB], f.sinkA, unavailableB, false).length, 2)
  }

  function test_orCached() {
    var f = fx()
    verify(Devices.orCached([], [f.sinkA])[0] === f.sinkA)
    verify(Devices.orCached([f.sinkB], [f.sinkA])[0] === f.sinkB)
  }

  function test_volumeSink() {
    var f = fx()
    verify(Devices.volumeSink(f.nodes, f.sinkA, "") === f.sinkA)
    verify(Devices.volumeSink(f.nodes, f.sinkA, "alsa_output.a") === f.sinkA)
    verify(Devices.volumeSink(f.nodes, f.sinkA, "alsa_output.b") === f.sinkB)
    verify(Devices.volumeSink(f.nodes, f.sinkA, "missing") === f.sinkA)
    compare(Devices.volumeSink(f.nodes, null, "alsa_output.b"), null)
  }

  function test_outputIcon() {
    var f = fx()
    compare(Devices.GLYPH_MUTED, "\ueee8")
    compare(Devices.GLYPH_HEADPHONES, g(0xF02CB))
    compare(Devices.outputIcon(null, false, 0.5), "\ueee8")
    compare(Devices.outputIcon({ name: "headphones", audio: {} }, false, 0.5), g(0xF02CB))
    compare(Devices.outputIcon(f.sinkA, true, 0.5), "\ueee8")
    compare(Devices.outputIcon(f.sinkA, false, 0.7), "\uf028")
    compare(Devices.outputIcon(f.sinkA, false, 0.5), "\uf027")
    compare(Devices.outputIcon(f.sinkA, false, 0.1), "\uf026")
    compare(Devices.outputIcon(f.sinkA, false, 0), "\ueee8")
  }

  function test_profileOptions() {
    compare(Devices.profileOptions({ profiles: [{ name: "a", label: "A" }] }), [{ value: "a", label: "A" }])
    compare(Devices.profileOptions({}), [])
  }
}
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `../panel/Devices.js` not found.

- [ ] **Step 3: Implement**

`panel/Devices.js`:

```js
.pragma library
.import "../Model.js" as Model

// Which PipeWire nodes the Output/Input tabs and the bar icon use. `nodes`
// is Pipewire.nodes.values: a list type that may lack Array methods, with
// null entries mid-update, hence the index loops.

function filterNodes(nodes, keep) {
  var list = []
  for (var i = 0; i < nodes.length; i++) {
    if (nodes[i] && keep(nodes[i])) list.push(nodes[i])
  }
  return list
}

function candidateSinks(nodes) {
  return filterNodes(nodes, function(n) { return n.isSink && !n.isStream })
}

// The shell's own peak monitor shows up as a source; it isn't one to pick.
function candidateSources(nodes) {
  return filterNodes(nodes, function(n) {
    return !n.isSink && !n.isStream && Model.isAudioSource(n) && n.name !== "quickshell"
  })
}

// `isKind` is Model.isPlaybackStream or Model.isRecordingStream.
function appStreams(nodes, isKind) {
  return filterNodes(nodes, function(n) { return n.isStream && isKind(n) && !Model.isInternalStreamName(n.name) })
}

// Until availability is known, every sink counts as available.
function sinkAvailable(node, availability, loaded) {
  if (!node || !node.name || !loaded) return true
  return availability[String(node.name)] !== false
}

// The default device always shows, first when it wasn't listed already.
function withDefaultFirst(list, defaultNode) {
  var result = list.slice()
  if (defaultNode && result.indexOf(defaultNode) < 0) result.unshift(defaultNode)
  return result
}

function availableSinks(candidates, defaultSink, availability, loaded) {
  var available = []
  for (var i = 0; i < candidates.length; i++) {
    if (sinkAvailable(candidates[i], availability, loaded)) available.push(candidates[i])
  }
  return withDefaultFirst(available, defaultSink)
}

// The last non-empty list, so a momentary empty read doesn't flash "none found".
function orCached(list, cached) {
  return list.length > 0 ? list : cached
}

// A DSP sink (speaker tuning, EasyEffects) can be the selected output
// without being where loudness lives; omarchy-audio-output-sink names the
// physical sink, which the bar's wheel and OSD act on instead.
function volumeSink(nodes, sink, volumeSinkName) {
  if (volumeSinkName === "" || !sink) return sink
  if (volumeSinkName === String(sink.name)) return sink
  for (var i = 0; i < nodes.length; i++) {
    var n = nodes[i]
    if (n && n.isSink && !n.isStream && String(n.name) === volumeSinkName && n.audio) return n
  }
  return sink
}

var GLYPH_MUTED = ""
var GLYPH_HEADPHONES = String.fromCodePoint(0xF02CB)

// The bar icon, matching the old Waybar pulseaudio glyph set.
function outputIcon(sink, muted, volume) {
  if (!sink || !sink.audio) return GLYPH_MUTED
  if (Model.isHeadphones(sink)) return GLYPH_HEADPHONES
  if (muted) return GLYPH_MUTED
  if (volume >= 0.67) return ""
  if (volume >= 0.34) return ""
  if (volume > 0) return ""
  return GLYPH_MUTED
}

// A card's profiles as dropdown options.
function profileOptions(card) {
  return (card.profiles || []).map(function(p) { return { value: p.name, label: p.label } })
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire Panel.qml**

1. Add `import "panel/Devices.js" as Devices`.
2. Replace the `candidateSinks` and `candidateSources` property blocks and the `appStreams(isKind)` function with the code below. Keep `candidatePlaybackStreams`/`candidateRecordingStreams` between them, unchanged.
   ```qml
     readonly property var candidateSinks: Devices.candidateSinks(nodes)
     readonly property var candidateSources: Devices.candidateSources(nodes)
   ```
   ```qml
     function appStreams(isKind) {
       return Devices.appStreams(nodes, isKind)
     }
   ```
3. Replace the `rawAudioSinks`, `rawAudioSources`, `audioSinks` and `audioSources` properties with:
   ```qml
     readonly property var rawAudioSinks: Devices.availableSinks(candidateSinks, sink, sinkAvailability, sinkAvailabilityLoaded)
     readonly property var rawAudioSources: Devices.withDefaultFirst(candidateSources, source)

     readonly property var audioSinks: Devices.orCached(rawAudioSinks, cachedAudioSinks)
     readonly property var audioSources: Devices.orCached(rawAudioSources, cachedAudioSources)
   ```
4. Replace the `volumeSink` property block (keep its 3-line comment above) with:
   ```qml
     readonly property var volumeSink: Devices.volumeSink(nodes, sink, volumeSinkName)
   ```
5. Replace the body of `outputIcon(volume)` with:
   ```qml
       return Devices.outputIcon(sink, outputMuted, volume === undefined ? outputVolume : volume)
   ```
6. Delete `function sinkAvailable(node) { ... }`. `rawAudioSinks` was its only caller.
7. In `component ConfigCard`, replace the `profileOptions` property with:
   ```qml
       readonly property var profileOptions: Devices.profileOptions(card)
   ```

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. During the walk, the OUTPUT and INPUT tabs list devices as before.

- [ ] **Step 7: Commit**

```bash
git add panel/Devices.js Panel.qml tests/tst_Devices.qml
git commit -m "Move device selection and the bar icon to Devices.js"
```

---

### Task 9: Streams.js

**Files:**
- Create: `panel/Streams.js`
- Modify: `Panel.qml` (`audioPlaybackStreams`, `audioRecordingStreams`, `shownStreams`, `streamVisibleForShowMode`, MixerRow's routing/glyph/peak)
- Test: `tests/tst_Streams.qml`

**Interfaces:**
- Produces (in `panel/Streams.js`): `GLYPH_STREAM`, `GLYPH_STREAM_MUTED`, `visibleForShowMode(serial, mode, pactl)`, `shownStreams(candidates, mode, pactl)`, `routingOptions(targets)`, `routingValue(node, routing, targets)`, `targetByName(targets, name)`, `rowGlyph(kind, node, muted)`, `smoothPeak(displayed, peak)`. `pactl` is `{isClient, covered}`, keyed by `object.serial` strings.

- [ ] **Step 1: Write the failing tests**

`tests/tst_Streams.qml`:

```qml
import QtQuick
import QtTest
import "../panel/Streams.js" as Streams

TestCase {
  name: "Streams"

  function g(cp) { return String.fromCodePoint(cp) }
  function stream(serial, withAudio) {
    var n = { ready: true, properties: { "object.serial": serial } }
    if (withAudio) n.audio = {}
    return n
  }

  // 1 is an app, 2 is virtual, 3 is listed but not classified, 4 is unknown.
  readonly property var pactl: ({ isClient: { "1": true, "2": false }, covered: { "1": true, "2": true, "3": true } })

  function test_visibleForShowMode() {
    verify(Streams.visibleForShowMode("1", "apps", pactl))
    verify(!Streams.visibleForShowMode("2", "apps", pactl))
    verify(Streams.visibleForShowMode("2", "virtual", pactl))
    verify(!Streams.visibleForShowMode("1", "virtual", pactl))
    verify(Streams.visibleForShowMode("3", "apps", pactl))
    verify(!Streams.visibleForShowMode("3", "virtual", pactl))
    verify(Streams.visibleForShowMode("4", "all", pactl))
  }

  // Before pactl's first read, streams stay hidden (except in All) rather
  // than appearing and then being filtered away.
  function test_hiddenUntilClassified() {
    var empty = { isClient: {}, covered: {} }
    verify(!Streams.visibleForShowMode("4", "apps", empty))
    verify(!Streams.visibleForShowMode("4", "virtual", empty))
    verify(Streams.visibleForShowMode("4", "all", empty))
  }

  function test_shownStreams() {
    var app = stream(1, true), noAudio = stream(1, false), virtual = stream(2, true)
    compare(Streams.shownStreams([app, noAudio, virtual], "apps", pactl), [app])
    compare(Streams.shownStreams([app, noAudio, virtual], "all", pactl), [app, virtual])
  }

  function test_routing() {
    var a = { name: "a", ready: true, properties: { "object.serial": 76 } }
    var b = { name: "b", description: "Built-in Audio Analog Stereo", ready: true, properties: { "object.serial": 77 } }
    compare(Streams.routingOptions([b]), [{ value: "b", label: "Analog Stereo" }])
    compare(Streams.routingValue(stream(5), { "5": "77" }, [a, b]), "b")
    compare(Streams.routingValue(stream(5), { "5": "99" }, [a, b]), "")
    compare(Streams.routingValue(stream(6), { "5": "77" }, [a, b]), "")
    compare(Streams.routingValue({}, { "5": "77" }, [a, b]), "")
    compare(Streams.routingValue(null, {}, [a]), "")
    compare(Streams.targetByName([a, b], "b"), b)
    compare(Streams.targetByName([a, b], "z"), null)
  }

  function test_rowGlyph() {
    compare(Streams.GLYPH_STREAM, g(0xF057E))
    compare(Streams.GLYPH_STREAM_MUTED, g(0xF075F))
    compare(Streams.rowGlyph("playback", null, true), g(0xF075F))
    compare(Streams.rowGlyph("recording", null, false), g(0xF057E))
    compare(Streams.rowGlyph("output", null, false), g(0xF04C3))
    compare(Streams.rowGlyph("input", null, false), g(0xF036C))
  }

  function test_smoothPeak() {
    compare(Streams.smoothPeak(0.2, 0.5), 0.5)
    fuzzyCompare(Streams.smoothPeak(0.5, 0.1), 0.38, 1e-9)
    compare(Streams.smoothPeak(0, 2), 1)
  }
}
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `../panel/Streams.js` not found.

- [ ] **Step 3: Implement**

`panel/Streams.js`:

```js
.pragma library
.import "../Model.js" as Model

// The Playback/Recording rows: which streams show for the tab's show mode,
// and where each is routed. `pactl` is a PactlStreams' {isClient, covered}
// for the stream's direction, keyed by object.serial.

function visibleForShowMode(serial, mode, pactl) {
  if (mode === "all") return true
  var isClient = pactl.isClient[serial]
  if (isClient === undefined) {
    // Not classified yet: hidden, so rows appear once instead of showing
    // up and being filtered away. A stream pactl doesn't list at all
    // counts as an app, as before.
    if (!pactl.covered[serial]) return false
    isClient = true
  }
  return mode === "apps" ? isClient : !isClient
}

function shownStreams(candidates, mode, pactl) {
  var list = []
  for (var i = 0; i < candidates.length; i++) {
    var n = candidates[i]
    if (n.audio && visibleForShowMode(Model.nodeSerial(n), mode, pactl)) list.push(n)
  }
  return list
}

function routingOptions(targets) {
  return targets.map(function(t) { return { value: String(t.name), label: Model.nodeLabel(t) } })
}

// The name of the sink/source pactl says the stream goes to, if it's
// among `targets`.
function routingValue(node, routing, targets) {
  if (!node) return ""
  var serial = Model.nodeSerial(node)
  if (!serial) return ""
  var targetSerial = routing[serial]
  if (!targetSerial) return ""
  for (var i = 0; i < targets.length; i++) {
    if (Model.nodeSerial(targets[i]) === targetSerial) return String(targets[i].name)
  }
  return ""
}

function targetByName(targets, name) {
  for (var i = 0; i < targets.length; i++) {
    if (String(targets[i].name) === name) return targets[i]
  }
  return null
}

var GLYPH_STREAM = String.fromCodePoint(0xF057E)
var GLYPH_STREAM_MUTED = String.fromCodePoint(0xF075F)

function rowGlyph(kind, node, muted) {
  if (kind === "output") return Model.sinkGlyph(node)
  if (kind === "input") return Model.sourceGlyph(node)
  return muted ? GLYPH_STREAM_MUTED : GLYPH_STREAM
}

// The level meter jumps up to a new peak and eases back down from it.
function smoothPeak(displayed, peak) {
  var target = Math.min(1, peak)
  return target >= displayed ? target : displayed * 0.7 + target * 0.3
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire Panel.qml**

1. Add `import "panel/Streams.js" as Streams`.
2. Replace `audioPlaybackStreams`, `audioRecordingStreams` and the `shownStreams(candidates, kind)` function with:
   ```qml
     readonly property var audioPlaybackStreams: Streams.shownStreams(candidatePlaybackStreams, playbackShowMode, playbackPactl)
     readonly property var audioRecordingStreams: Streams.shownStreams(candidateRecordingStreams, recordingShowMode, recordingPactl)
   ```
3. Delete `function streamVisibleForShowMode(node, kind) { ... }`. Keep `pactlStreamsFor(kind)`.
4. In `component MixerRow`:
   - Replace the `routingOptions` property, the `routingValue` property block and `function targetByName(name) { ... }` with:
     ```qml
         readonly property var routingOptions: isRoutable ? Streams.routingOptions(routingTargets) : []
         readonly property string routingValue: isRoutable
           ? Streams.routingValue(node, root.pactlStreamsFor(kind).routing, routingTargets) : ""

         function targetByName(name) {
           return Streams.targetByName(routingTargets, name)
         }
     ```
   - Replace the 3-line `glyph` property with:
     ```qml
         readonly property string glyph: Streams.rowGlyph(kind, node, rowMuted)
     ```
   - Replace the peak Timer's `onTriggered` block with:
     ```qml
           onTriggered: mixerRow.displayedPeak = Streams.smoothPeak(mixerRow.displayedPeak, peakMonitor.peak)
     ```

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`.

- [ ] **Step 7: Commit**

```bash
git add panel/Streams.js Panel.qml tests/tst_Streams.qml
git commit -m "Move stream visibility, routing and meter smoothing to Streams.js"
```

---

### Task 10: Commands.js

**Files:**
- Create: `panel/Commands.js`
- Modify: `Panel.qml` (`setDefaultSink`, `setDefaultSource`, `moveStreamToSink`, `moveStreamToSource`, `killStream`, `setCardProfile`, MixerRow routing `onChanged`), `pwtop/PwTopView.qml` (`copyToClipboard`)
- Test: `tests/tst_Commands.qml`

**Interfaces:**
- Produces (in `panel/Commands.js`): `DEFAULT_SETTERS`, `setDefaultDeviceArgs(kind, node, scriptOverride)`, `moveStreamArgs(kind, serial, targetName)`, `killStreamArgs(kind, serial)`, `setCardProfileArgs(cardName, profileName)`, `copyArgs(text)`. Each returns an argv array, or `null` when nothing should run.
- Produces (on Panel, replacing `moveStreamToSink`/`moveStreamToSource`): `moveStream(kind, stream, target)`.

- [ ] **Step 1: Write the failing tests**

`tests/tst_Commands.qml`:

```qml
import QtQuick
import QtTest
import "../panel/Commands.js" as Commands

TestCase {
  name: "Commands"

  function test_setDefaultDeviceArgs() {
    var node = { id: 42, name: "alsa_output.usb" }
    compare(Commands.setDefaultDeviceArgs("output", node, ""), ["omarchy-audio-output-set-default", "42", "alsa_output.usb"])
    compare(Commands.setDefaultDeviceArgs("input", node, ""), ["omarchy-audio-input-set-default", "42", "alsa_output.usb"])
    compare(Commands.setDefaultDeviceArgs("output", node, "my-setter"), ["my-setter", "42", "alsa_output.usb"])
    compare(Commands.setDefaultDeviceArgs("output", { id: 0, name: "x" }, "")[1], "0")
    compare(Commands.setDefaultDeviceArgs("output", { name: "x" }, ""), null)
    compare(Commands.setDefaultDeviceArgs("output", { id: 1 }, ""), null)
    compare(Commands.setDefaultDeviceArgs("output", null, ""), null)
  }

  function test_moveStreamArgs() {
    compare(Commands.moveStreamArgs("playback", "12", "alsa_output.usb"), ["pactl", "move-sink-input", "12", "alsa_output.usb"])
    compare(Commands.moveStreamArgs("recording", "12", "alsa_input.mic"), ["pactl", "move-source-output", "12", "alsa_input.mic"])
    compare(Commands.moveStreamArgs("playback", "", "x"), null)
    compare(Commands.moveStreamArgs("playback", "12", ""), null)
  }

  function test_killStreamArgs() {
    compare(Commands.killStreamArgs("playback", "12"), ["pactl", "kill-sink-input", "12"])
    compare(Commands.killStreamArgs("recording", "12"), ["pactl", "kill-source-output", "12"])
    compare(Commands.killStreamArgs("playback", ""), null)
  }

  function test_setCardProfileArgs() {
    compare(Commands.setCardProfileArgs("alsa_card.usb", "pro-audio"), ["pactl", "set-card-profile", "alsa_card.usb", "pro-audio"])
    compare(Commands.setCardProfileArgs("", "x"), null)
    compare(Commands.setCardProfileArgs("x", ""), null)
  }

  function test_copyArgs() {
    compare(Commands.copyArgs("text"), ["wl-copy", "text"])
    compare(Commands.copyArgs(""), null)
  }

  function test_defaults() {
    compare(Commands.DEFAULT_SETTERS, { output: "omarchy-audio-output-set-default", input: "omarchy-audio-input-set-default" })
  }
}
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `../panel/Commands.js` not found.

- [ ] **Step 3: Implement**

`panel/Commands.js`:

```js
.pragma library

// argv for the commands the panel runs, or null when the input can't make
// a valid one (the caller then runs nothing).

var DEFAULT_SETTERS = {
  output: "omarchy-audio-output-set-default",
  input: "omarchy-audio-input-set-default"
}

// shell.json's outputSetDefaultScript/inputSetDefaultScript replace the
// stock scripts; either way the script gets the node's id and name.
function setDefaultDeviceArgs(kind, node, scriptOverride) {
  if (!node || node.id === undefined || !node.name) return null
  return [scriptOverride || DEFAULT_SETTERS[kind], String(node.id), String(node.name)]
}

function moveStreamArgs(kind, serial, targetName) {
  if (!serial || !targetName) return null
  return ["pactl", kind === "playback" ? "move-sink-input" : "move-source-output", serial, String(targetName)]
}

function killStreamArgs(kind, serial) {
  if (!serial) return null
  return ["pactl", kind === "playback" ? "kill-sink-input" : "kill-source-output", serial]
}

function setCardProfileArgs(cardName, profileName) {
  if (!cardName || !profileName) return null
  return ["pactl", "set-card-profile", cardName, profileName]
}

function copyArgs(text) {
  return text ? ["wl-copy", text] : null
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire Panel.qml and PwTopView.qml**

1. In `Panel.qml` add `import "panel/Commands.js" as Commands`.
2. Replace `setDefaultSink(node)` and `setDefaultSource(node)` (keep the 2-line comment above them) with:
   ```qml
     function setDefaultSink(node) {
       if (!node) return
       Pipewire.preferredDefaultAudioSink = node
       var argv = Commands.setDefaultDeviceArgs("output", node, root.setting("outputSetDefaultScript", ""))
       if (argv) Quickshell.execDetached(argv)
     }

     function setDefaultSource(node) {
       if (!node) return
       Pipewire.preferredDefaultAudioSource = node
       var argv = Commands.setDefaultDeviceArgs("input", node, root.setting("inputSetDefaultScript", ""))
       if (argv) Quickshell.execDetached(argv)
     }
   ```
3. Replace `moveStreamToSink`, `moveStreamToSource` and `killStream` with:
   ```qml
     // `kind` is "playback" or "recording"; `target` a sink or source node.
     function moveStream(kind, stream, target) {
       if (!stream || !target) return
       var argv = Commands.moveStreamArgs(kind, Model.nodeSerial(stream), target.name)
       if (!argv) return
       moveStreamProc.command = argv
       moveStreamProc.running = true
     }

     function killStream(node, kind) {
       if (!node) return
       var argv = Commands.killStreamArgs(kind, Model.nodeSerial(node))
       if (!argv) return
       killStreamProc.command = argv
       killStreamProc.running = true
     }
   ```
4. Replace the body of `setCardProfile(cardName, profileName)` with:
   ```qml
       var argv = Commands.setCardProfileArgs(cardName, profileName)
       if (!argv) return
       setCardProfileProc.command = argv
       setCardProfileProc.running = true
   ```
5. In MixerRow's `PatchedDropdown`, replace the `onChanged` handler with:
   ```qml
           onChanged: function(v) {
             var target = mixerRow.targetByName(v)
             if (target) root.moveStream(mixerRow.kind, mixerRow.node, target)
           }
   ```
6. In `pwtop/PwTopView.qml` add `import "../panel/Commands.js" as Commands` and replace the first two lines of `copyToClipboard()` with:
   ```qml
       var argv = Commands.copyArgs(root.latestText)
       if (!argv) return
       Quickshell.execDetached(argv)
   ```

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`.

- [ ] **Step 7: Commit**

```bash
git add panel/Commands.js Panel.qml pwtop/PwTopView.qml tests/tst_Commands.qml
git commit -m "Build pactl, setter and wl-copy argv in Commands.js"
```

---

### Task 11: GraphLogic part 2 (bug 3: no stale state after a PipeWire restart)

**Files:**
- Modify: `graph/GraphLogic.js` (append), `graph/GraphView.qml`
- Test: `tests/tst_GraphLogic.qml` (append)

**Interfaces:**
- Consumes: `GraphLogic.linkAtPoint`/`portConnections`/`portMenuModel` from Task 5; `GraphView.linkRows()`.
- Produces (in `graph/GraphLogic.js`):
  - `beginDrag(selected, serial, rowOf) -> {selection, origins}`, `draggedPositions(origins, dx, dy) -> {serial: {x, y}}`.
  - `viewToCanvas(x, y, offsetX, offsetY, zoom) -> {x, y}`, `normalizedRect(x1, y1, x2, y2) -> {x1, y1, x2, y2}`, `nodesInRect(boxes, rect) -> [serial]`.
  - `mergePinned(pending, next) -> [serial]`, `resetTransientState() -> {selectedSerials, dragOrigins, draggingNodeSerial, pendingPinnedSerials}`.
  - `splitPartSerials(serial) -> {input, output}`, `splitPlan(row, ports, positions, outputOffset) -> plan | null`, `nodeMenuModel(row, ports) -> [{label, combine} | {label, enabled, split}]`.
  - `nearestDrop(candidates, fromDirection, reach) -> serials | null`.
  - `linkPlan(portsA, portsB, isLinked) -> {pairs, unlink} | null`, `describeLinkPlan(plan) -> string`, `pwLinkArgs(outId, inId, disconnect) -> argv`, `linkCommands(plan, isLinked) -> [argv]`, `isLinked(links, outSerial, inSerial) -> bool`.
  - `savedLayoutChanges(rows, positions, dragOrigins) -> {moves: [{index, x, y}], folds: [{index, folded}], toCombine: [serial]}`.
- Changes (in `GraphView.qml`): `queuePwLink(argv)` now takes a full argv including `"pw-link"`. Adds `nodeRows()`.

- [ ] **Step 1: Write the failing tests**

Append these functions to the `TestCase` in `tests/tst_GraphLogic.qml`, before its closing `}`:

```qml
  // ---- drag and selection ----

  function test_beginDrag() {
    var rows = { 1: { x: 10, y: 20 }, 2: { x: 30, y: 40 } }
    var selected = [1, 2]
    var drag = GraphLogic.beginDrag(selected, 2, lookup(rows))
    verify(drag.selection === selected)
    compare(drag.origins, { 1: { x: 10, y: 20 }, 2: { x: 30, y: 40 } })
    compare(GraphLogic.beginDrag(selected, 3, lookup(rows)), { selection: [3], origins: {} })
  }

  function test_draggedPositions() {
    compare(GraphLogic.draggedPositions({ "1": { x: 10, y: 20 }, "-4": { x: 0, y: 0 } }, 5, -5),
      { "1": { x: 15, y: 15 }, "-4": { x: 5, y: -5 } })
  }

  function test_viewToCanvasAndRects() {
    compare(GraphLogic.viewToCanvas(110, 60, 10, 20, 2), { x: 50, y: 20 })
    compare(GraphLogic.normalizedRect(10, 5, 2, 8), { x1: 2, y1: 5, x2: 10, y2: 8 })
    var boxes = [
      { serial: 1, x: 0, y: 0, width: 10, height: 10, visible: true },
      { serial: 2, x: 50, y: 50, width: 10, height: 10, visible: true },
      { serial: 3, x: 0, y: 0, width: 10, height: 10, visible: false }
    ]
    compare(GraphLogic.nodesInRect(boxes, { x1: 5, y1: 5, x2: 20, y2: 20 }), [1])
    compare(GraphLogic.nodesInRect(boxes, { x1: 100, y1: 100, x2: 120, y2: 120 }), [])
  }

  function test_mergePinned() {
    compare(GraphLogic.mergePinned(null, [1, 2]), [1, 2])
    compare(GraphLogic.mergePinned([1, 2, 3], [2, 3, 4]), [2, 3])
  }

  // Bug 3: serials restart with PipeWire, so nothing that names nodes by
  // serial may survive a restart.
  function test_resetTransientState() {
    compare(GraphLogic.resetTransientState(),
      { selectedSerials: [], dragOrigins: {}, draggingNodeSerial: -1, pendingPinnedSerials: null })
    verify(GraphLogic.resetTransientState().selectedSerials !== GraphLogic.resetTransientState().selectedSerials)
  }

  // ---- split / combine ----

  readonly property var fx: ({ serial: 5, name: "n", description: "Mic FX", x: 100, y: 50, split: false, splitOriginSerial: 0 })
  readonly property var fxPorts: [{ direction: "input", serial: 1 }, { direction: "output", serial: 2 }]

  function test_splitPartSerials() {
    compare(GraphLogic.splitPartSerials(5), { input: -10, output: -11 })
  }

  function test_splitPlan() {
    compare(GraphLogic.splitPlan(fx, fxPorts, {}, 260), {
      inputName: "Mic FX (Inputs)", outputName: "Mic FX (Outputs)",
      inputs: [fxPorts[0]], outputs: [fxPorts[1]],
      inputPos: { x: 100, y: 50 }, outputPos: { x: 360, y: 50 }
    })
    compare(GraphLogic.splitPlan(fx, fxPorts, { "Mic FX (Outputs)": { x: 1, y: 2, folded: true } }, 260).outputPos, { x: 1, y: 2 })
    compare(GraphLogic.splitPlan(Object.assign({}, fx, { description: "" }), fxPorts, {}, 260).inputName, "n (Inputs)")
    compare(GraphLogic.splitPlan(fx, [fxPorts[0]], {}, 260), null)
    compare(GraphLogic.splitPlan(Object.assign({}, fx, { split: true }), fxPorts, {}, 260), null)
    compare(GraphLogic.splitPlan(Object.assign({}, fx, { splitOriginSerial: 3 }), fxPorts, {}, 260), null)
  }

  function test_nodeMenuModel() {
    compare(GraphLogic.nodeMenuModel({ splitOriginSerial: 5 }, []), [{ label: "Combine", combine: true }])
    compare(GraphLogic.nodeMenuModel(fx, fxPorts), [{ label: "Split", enabled: true, split: true }])
    compare(GraphLogic.nodeMenuModel(fx, [fxPorts[0]]), [{ label: "Split", enabled: false, split: true }])
  }

  // ---- connecting ----

  function test_nearestDrop() {
    var candidates = [
      { serials: [1, 2], direction: "input", dist: 5 },
      { serials: [1], direction: "input", dist: 5 },
      { serials: [9], direction: "output", dist: 0 }
    ]
    // Same-side ports don't count; a tie goes to the later (the single dot).
    compare(GraphLogic.nearestDrop(candidates, "output", 24), [1])
    compare(GraphLogic.nearestDrop([{ serials: [1], direction: "input", dist: 30 }], "output", 24), null)
    compare(GraphLogic.nearestDrop([], "output", 24), null)
  }

  function stereo(direction, base) {
    return [
      { serial: base, id: base + 10, direction: direction, channel: "FL", name: "p_FL", nodeId: base, group: "" },
      { serial: base + 1, id: base + 11, direction: direction, channel: "FR", name: "p_FR", nodeId: base, group: "" }
    ]
  }

  function test_linkPlan() {
    var outs = stereo("output", 1), ins = stereo("input", 3)
    var none = function() { return false }
    var all = function() { return true }
    compare(GraphLogic.linkPlan(outs, ins, none), { pairs: [[outs[0], ins[0]], [outs[1], ins[1]]], unlink: false })
    compare(GraphLogic.linkPlan(ins, outs, none).pairs[0], [outs[0], ins[0]])
    compare(GraphLogic.linkPlan(outs, ins, all).unlink, true)
    compare(GraphLogic.linkPlan(outs, outs, none), null)
    compare(GraphLogic.linkPlan([outs[0], null], ins, none), null)
    compare(GraphLogic.linkPlan([], ins, none), null)
  }

  function test_describeLinkPlan() {
    var outs = stereo("output", 1), ins = stereo("input", 3)
    compare(GraphLogic.describeLinkPlan({ pairs: [[outs[0], ins[0]], [outs[1], ins[1]]], unlink: false }), "Connect FL → FL, FR → FR")
    compare(GraphLogic.describeLinkPlan({ pairs: [[{ name: "mono", channel: "" }, ins[0]]], unlink: true }), "Disconnect mono → FL")
  }

  function test_linkCommands() {
    var outs = stereo("output", 1), ins = stereo("input", 3)
    var plan = { pairs: [[outs[0], ins[0]], [outs[1], ins[1]]], unlink: false }
    compare(GraphLogic.pwLinkArgs(11, 13, false), ["pw-link", "11", "13"])
    compare(GraphLogic.pwLinkArgs(11, 13, true), ["pw-link", "-d", "11", "13"])
    compare(GraphLogic.linkCommands(plan, function() { return false }), [["pw-link", "11", "13"], ["pw-link", "12", "14"]])
    compare(GraphLogic.linkCommands(plan, function(o) { return o === 1 }), [["pw-link", "12", "14"]])
    compare(GraphLogic.linkCommands({ pairs: plan.pairs, unlink: true }, function() { return true }),
      [["pw-link", "-d", "11", "13"], ["pw-link", "-d", "12", "14"]])
  }

  function test_isLinked() {
    var links = [{ outputPortSerial: 1, inputPortSerial: 3 }]
    verify(GraphLogic.isLinked(links, 1, 3))
    verify(!GraphLogic.isLinked(links, 3, 1))
  }

  // ---- saved layout ----

  function test_savedLayoutChanges() {
    var rows = [
      { serial: 1, name: "a", x: 0, y: 0, folded: false, split: false },
      { serial: 2, name: "b", x: 5, y: 5, folded: true, split: false },
      { serial: 3, name: "c", x: 0, y: 0, folded: false, split: true },
      { serial: 4, name: "d", x: 0, y: 0, folded: false, split: false }
    ]
    var positions = { a: { x: 10, y: 20 }, b: { x: 5, y: 5 }, c: {}, d: { x: 9, y: 9 } }
    compare(GraphLogic.savedLayoutChanges(rows, positions, { 4: { x: 0, y: 0 } }), {
      moves: [{ index: 0, x: 10, y: 20 }],
      folds: [{ index: 1, folded: false }],
      toCombine: [3]
    })
  }
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL. The new `tst_GraphLogic` tests fail with errors like `TypeError: Property 'beginDrag' of object [object Object] is not a function`.

- [ ] **Step 3: Implement**

1. Change the imports at the top of `graph/GraphLogic.js` to:
   ```js
   .pragma library
   .import "GeometryUtils.js" as GeometryUtils
   .import "PortGroups.js" as PortGroups
   .import "PositionStore.js" as PositionStore
   ```
2. Append to `graph/GraphLogic.js`:

```js
// ---- Selection and dragging ----

// Dragging an unselected node selects just it; a selected one drags the
// whole selection. `rowOf(serial)` gives a node row ({x, y}) or null.
// Returns the selection (the same array when unchanged) and each dragged
// node's start position.
function beginDrag(selected, serial, rowOf) {
  var selection = selected.indexOf(serial) === -1 ? [serial] : selected
  var origins = {}
  for (var i = 0; i < selection.length; i++) {
    var row = rowOf(selection[i])
    if (row) origins[selection[i]] = { x: row.x, y: row.y }
  }
  return { selection: selection, origins: origins }
}

// Each dragged node's position after the pointer moved (dx, dy) in total.
function draggedPositions(origins, dx, dy) {
  var result = {}
  for (var key in origins) result[key] = { x: origins[key].x + dx, y: origins[key].y + dy }
  return result
}

// panArea's (unscaled) frame to the canvas's.
function viewToCanvas(x, y, offsetX, offsetY, zoom) {
  return { x: (x - offsetX) / zoom, y: (y - offsetY) / zoom }
}

function normalizedRect(x1, y1, x2, y2) {
  return { x1: Math.min(x1, x2), y1: Math.min(y1, y2), x2: Math.max(x1, x2), y2: Math.max(y1, y2) }
}

// Serials of the visible node boxes ({serial, x, y, width, height,
// visible}) a canvas-space rect touches.
function nodesInRect(boxes, rect) {
  var result = []
  for (var i = 0; i < boxes.length; i++) {
    var b = boxes[i]
    if (!b.visible) continue
    if (b.x < rect.x2 && b.x + b.width > rect.x1 && b.y < rect.y2 && b.y + b.height > rect.y1) result.push(b.serial)
  }
  return result
}

// Queued overlap passes keep only the serials every one of them pinned.
function mergePinned(pending, next) {
  if (pending === null) return next
  return pending.filter(function(s) { return next.indexOf(s) !== -1 })
}

// Selection and drag state name nodes by serial. Serials restart with
// PipeWire, so after a restart none of the old ones may linger.
function resetTransientState() {
  return { selectedSerials: [], dragOrigins: {}, draggingNodeSerial: -1, pendingPinnedSerials: null }
}

// ---- Split / combine ----

// Negative, so they can't collide with a real (positive) object.serial.
function splitPartSerials(serial) {
  return { input: -(serial * 2), output: -(serial * 2 + 1) }
}

// How splitting `row` lays out its inputs box and outputs box, or null
// when it can't split (already split, a part itself, or not both inputs
// and outputs). Saved positions win; otherwise inputs stay put and outputs
// go `outputOffset` to the right.
function splitPlan(row, ports, positions, outputOffset) {
  if (row.split || row.splitOriginSerial) return null
  var inputs = ports.filter(function(p) { return p.direction === "input" })
  var outputs = ports.filter(function(p) { return p.direction === "output" })
  if (inputs.length === 0 || outputs.length === 0) return null
  var baseName = row.description && row.description.length > 0 ? row.description : row.name
  var inputName = baseName + " (Inputs)"
  var outputName = baseName + " (Outputs)"
  var savedInput = positions[inputName]
  var savedOutput = positions[outputName]
  return {
    inputName: inputName,
    outputName: outputName,
    inputs: inputs,
    outputs: outputs,
    inputPos: PositionStore.hasPosition(savedInput) ? { x: savedInput.x, y: savedInput.y } : { x: row.x, y: row.y },
    outputPos: PositionStore.hasPosition(savedOutput) ? { x: savedOutput.x, y: savedOutput.y } : { x: row.x + outputOffset, y: row.y }
  }
}

// A node header's menu: a split part offers Combine; a whole node offers
// Split, enabled when it has both inputs and outputs.
function nodeMenuModel(row, ports) {
  if (row.splitOriginSerial) return [{ label: "Combine", combine: true }]
  var hasInput = ports.some(function(p) { return p.direction === "input" })
  var hasOutput = ports.some(function(p) { return p.direction === "output" })
  return [{ label: "Split", enabled: hasInput && hasOutput, split: true }]
}

// ---- Connecting ----

// The drop target nearest the cursor. `candidates` are {serials, direction,
// dist} in priority order: a later one wins a tie, so list stereo pairs
// before single ports and the more specific dot wins. Same-side targets
// and ones beyond `reach` don't count.
function nearestDrop(candidates, fromDirection, reach) {
  var best = null
  var bestDist = reach
  for (var i = 0; i < candidates.length; i++) {
    var c = candidates[i]
    if (c.direction === fromDirection || c.dist > bestDist) continue
    bestDist = c.dist
    best = c.serials
  }
  return best
}

// What dropping ports A onto ports B (a port or a stereo pair each) does:
// links them channel by channel, or a mono port to both channels. As in
// Patchance, a drop onto a group that is already fully linked unlinks it.
// {pairs: [[output, input]...], unlink}, or null if they can't link.
function linkPlan(portsA, portsB, isLinkedFn) {
  if (portsA.length === 0 || portsB.length === 0) return null
  if (portsA.indexOf(null) !== -1 || portsB.indexOf(null) !== -1) return null
  if (portsA[0].direction === portsB[0].direction) return null
  var aIsOutput = portsA[0].direction === "output"
  var pairs = PortGroups.linkPairs(aIsOutput ? portsA : portsB, aIsOutput ? portsB : portsA)
  var unlink = pairs.every(function(pair) { return isLinkedFn(pair[0].serial, pair[1].serial) })
  return { pairs: pairs, unlink: unlink }
}

// e.g. "Connect FL → FL, FR → FR".
function describeLinkPlan(plan) {
  var label = function(port) { return PortGroups.channelOf(port) || port.name }
  var links = plan.pairs.map(function(pair) { return label(pair[0]) + " → " + label(pair[1]) })
  return (plan.unlink ? "Disconnect " : "Connect ") + links.join(", ")
}

function pwLinkArgs(outId, inId, disconnect) {
  return ["pw-link"].concat(disconnect ? ["-d"] : [], [String(outId), String(inId)])
}

// The pw-link calls a drop makes: unlink every pair, or link those that
// aren't linked yet.
function linkCommands(plan, isLinkedFn) {
  var commands = []
  for (var i = 0; i < plan.pairs.length; i++) {
    var output = plan.pairs[i][0]
    var input = plan.pairs[i][1]
    if (plan.unlink) commands.push(pwLinkArgs(output.id, input.id, true))
    else if (!isLinkedFn(output.serial, input.serial)) commands.push(pwLinkArgs(output.id, input.id, false))
  }
  return commands
}

function isLinked(links, outputSerial, inputSerial) {
  for (var i = 0; i < links.length; i++) {
    if (links[i].outputPortSerial === outputSerial && links[i].inputPortSerial === inputSerial) return true
  }
  return false
}

// ---- Saved layout ----

// What re-applying the saved layout changes on existing rows
// (applyNodeDiff only places new ones): x/y and fold of whole nodes not
// being dragged, and split nodes no longer saved as split, to combine.
// `rows` are in model order, so `index` is the model row.
function savedLayoutChanges(rows, positions, dragOrigins) {
  var changes = { moves: [], folds: [], toCombine: [] }
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    var saved = positions[row.name]
    if (row.split && !(saved && saved.split)) changes.toCombine.push(row.serial)
    if (row.split || dragOrigins[row.serial] !== undefined) continue
    if (PositionStore.hasPosition(saved) && (saved.x !== row.x || saved.y !== row.y))
      changes.moves.push({ index: i, x: saved.x, y: saved.y })
    var folded = !!(saved && saved.folded)
    if (row.folded !== folded) changes.folds.push({ index: i, folded: folded })
  }
  return changes
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire GraphView.qml**

Replace these functions in `graph/GraphView.qml`. Keep each one's comment, except where the new code brings its own.

1. `beginNodeDrag(serial)` body:
   ```qml
       var drag = GraphLogic.beginDrag(root.selectedSerials, serial, root.findNodeRowBySerial)
       if (drag.selection !== root.selectedSerials) root.selectedSerials = drag.selection
       root.dragOrigins = drag.origins
       root.draggingNodeSerial = serial
   ```
2. `applyNodeDrag(dx, dy)` body:
   ```qml
       var next = GraphLogic.draggedPositions(root.dragOrigins, dx, dy)
       for (var key in next) {
         var idx = PwDumpModel.findRowIndex(root.nodesModel, parseInt(key))
         if (idx < 0) continue
         root.nodesModel.setProperty(idx, "x", next[key].x)
         root.nodesModel.setProperty(idx, "y", next[key].y)
       }
       root.positionRevision++
   ```
3. `scheduleOverlapResolve(pinnedSerials)` body:
   ```qml
       root.pendingPinnedSerials = GraphLogic.mergePinned(root.pendingPinnedSerials, pinnedSerials)
       overlapTimer.restart()
   ```
4. `applySavedLayout()` body, and add `nodeRows()` right after the function:
   ```qml
       if (root.suppressLayoutSync) return
       root.suppressLayoutSync = true
       var changes = GraphLogic.savedLayoutChanges(root.nodeRows(), root.positions, root.dragOrigins)
       for (var m = 0; m < changes.moves.length; m++) {
         nodesModel.setProperty(changes.moves[m].index, "x", changes.moves[m].x)
         nodesModel.setProperty(changes.moves[m].index, "y", changes.moves[m].y)
       }
       for (var f = 0; f < changes.folds.length; f++) {
         nodesModel.setProperty(changes.folds[f].index, "folded", changes.folds[f].folded)
       }
       for (var c = 0; c < changes.toCombine.length; c++) root.combineNode(changes.toCombine[c])
       root.restoreSplitState()
       if (changes.moves.length > 0 || changes.folds.length > 0) {
         root.rebuildPortIndex()
         root.positionRevision++
       }
       root.suppressLayoutSync = false
   ```
   ```qml
     // The node rows as a plain array, for GraphLogic.
     function nodeRows() {
       var rows = []
       for (var i = 0; i < nodesModel.count; i++) rows.push(nodesModel.get(i))
       return rows
     }
   ```
5. `updateSelectionRect(x1, y1, x2, y2)` body:
   ```qml
       var r = GraphLogic.normalizedRect(x1, y1, x2, y2)
       root.selectionActive = true
       root.selectionX1 = r.x1
       root.selectionY1 = r.y1
       root.selectionX2 = r.x2
       root.selectionY2 = r.y2

       var a = root.viewToCanvas(r.x1, r.y1)
       var b = root.viewToCanvas(r.x2, r.y2)
       var boxes = []
       for (var key in root.nodeItems) {
         var item = root.nodeItems[key]
         if (item) boxes.push({ serial: parseInt(key), x: item.x, y: item.y, width: item.width, height: item.height, visible: item.visible })
       }
       root.selectedSerials = GraphLogic.nodesInRect(boxes, { x1: a.x, y1: a.y, x2: b.x, y2: b.y })
   ```
6. In `applySnapshot(jsonText)`, replace the `didServerRestart` block with:
   ```qml
       if (PwDumpModel.didServerRestart(root.maxSerial, snapshot.maxSerial)) {
         root.nodesModel.clear()
         root.linksModel.clear()
         root.portHandles = {}
         var cleared = GraphLogic.resetTransientState()
         root.selectedSerials = cleared.selectedSerials
         root.dragOrigins = cleared.dragOrigins
         root.draggingNodeSerial = cleared.draggingNodeSerial
         root.pendingPinnedSerials = cleared.pendingPinnedSerials
       }
   ```
7. `splitPartSerials(serial)` body: `return GraphLogic.splitPartSerials(serial)`.
8. `splitNode(serial)` body (keep its comment):
   ```qml
       var idx = PwDumpModel.findRowIndex(nodesModel, serial)
       if (idx < 0) return
       var row = nodesModel.get(idx)
       var plan = GraphLogic.splitPlan(row, root.rowPorts(row), root.positions, Style.space(260))
       if (!plan) return

       nodesModel.setProperty(idx, "split", true)
       root.appendSplitPart(row, "input", plan.inputName, plan.inputs, plan.inputPos)
       root.appendSplitPart(row, "output", plan.outputName, plan.outputs, plan.outputPos)
       // PortHandles moved to the parts: reindex and tell LinkLayer.
       root.rebuildPortIndex()
       root.positionRevision++
       root.nodeSplitChanged(row.name, true)
   ```
9. `openNodeMenu(serial, menuX, menuY)` body:
   ```qml
       var row = root.findNodeRowBySerial(serial)
       if (!row) return
       var entries = GraphLogic.nodeMenuModel(row, root.rowPorts(row)).map(function(item) {
         if (item.combine) return { label: item.label, action: function() { root.combineNode(serial) } }
         return { label: item.label, enabled: item.enabled, action: function() {
           root.splitNode(serial)
           var parts = GraphLogic.splitPartSerials(serial)
           root.scheduleOverlapResolve(root.allNodeSerialsExcept([parts.input, parts.output]))
         } }
       })
       contextMenu.openAt(menuX, menuY, entries)
   ```
10. `viewToCanvas(x, y)` body:
    `return GraphLogic.viewToCanvas(x, y, root.offsetX, root.offsetY, root.zoomLevel)`.
11. `nearestDropTarget(cx, cy)` body (keep its comment):
    ```qml
        var candidates = []
        for (var gkey in root.groupHandles) {
          var group = root.groupHandles[gkey]
          if (!group || !group.visible) continue
          candidates.push({ serials: group.portSerials, direction: group.direction, dist: group.canvasDistance(cx, cy) })
        }
        for (var key in root.portHandles) {
          var serial = parseInt(key)
          var port = root.findPortBySerial(serial)
          if (!port) continue
          var handle = root.portHandles[key]
          var radius = handle.visible ? handle.width / 2 : 0
          var pos = root.portPos(serial)
          var centerDist = GeometryUtils.distanceToSegment(cx, cy, pos.x, pos.y, pos.x, pos.y)
          candidates.push({ serials: [serial], direction: port.direction, dist: Math.max(0, centerDist - radius) })
        }
        return GraphLogic.nearestDrop(candidates, root.connectFromDirection, root.dropReach)
    ```
12. `linkPlan(serialsA, serialsB)` body (keep its 4-line comment):
    ```qml
        return GraphLogic.linkPlan(serialsA.map(root.findPortBySerial), serialsB.map(root.findPortBySerial), root.isLinked)
    ```
13. `describeLinkPlan(plan)` body: `return GraphLogic.describeLinkPlan(plan)`. Delete its `// e.g.` comment; GraphLogic has it.
14. `toggleLinks(serialsA, serialsB)` body:
    ```qml
        var plan = root.linkPlan(serialsA, serialsB)
        if (!plan) return
        var commands = GraphLogic.linkCommands(plan, root.isLinked)
        for (var i = 0; i < commands.length; i++) root.queuePwLink(commands[i])
    ```
15. `isLinked(outputSerial, inputSerial)` body:
    `return GraphLogic.isLinked(root.linkRows(), outputSerial, inputSerial)`.
16. `queueDisconnect(outId, inId)` body:
    `root.queuePwLink(GraphLogic.pwLinkArgs(outId, inId, true))`.
17. `runNextPwLink()`: change `pwLinkProc.command = ["pw-link"].concat(root.pendingPwLinks.shift())` to `pwLinkProc.command = root.pendingPwLinks.shift()`. Rename `queuePwLink`'s parameter from `args` to `argv`; its body stays `root.pendingPwLinks.push(argv); root.runNextPwLink()`.

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`.

Then do a quick manual graph check, since the walk only opens the GRAPH tab:

1. Run `ln -sfn "$PWD" ~/.config/omarchy/plugins/ziryt.audio && omarchy-restart-shell`.
2. Open the panel on GRAPH.
3. Drag a node, rubber-band select two nodes and drag them, split and combine a node from its header menu, then drag a port onto another and drop it a second time (it should connect, then disconnect).
4. Restore: `ln -sfn ~/Projects/omarchy-plugin-audio ~/.config/omarchy/plugins/ziryt.audio && omarchy-restart-shell`.

If no human is present, do only steps 1, 2 and 4 and note in the commit message that the interactive graph check is pending.

- [ ] **Step 7: Commit**

```bash
git add graph/GraphLogic.js graph/GraphView.qml tests/tst_GraphLogic.qml
git commit -m "Move graph drag, selection, split and link planning to GraphLogic

Also clears selection and drag state when PipeWire restarts: serials
reset, so the old ones could name unrelated nodes."
```

---

### Task 12: CommandQueue

**Files:**
- Create: `CommandQueue.js`, `CommandQueue.qml`
- Modify: `graph/GraphView.qml` (pw-link queue), `alsa/AlsaMixerView.qml` (set queue)
- Test: `tests/tst_CommandQueue.qml`

**Interfaces:**
- Consumes: `GraphView.queuePwLink(argv)` with full argv (Task 11).
- Produces (in `CommandQueue.js`): `newQueue() -> queue`, `enqueue(queue, argv, key?)` (mutates), `take(queue) -> argv | null` (mutates), `size(queue) -> int`.
- Produces (QML `CommandQueue`): `enqueue(argv, key?)` and `signal finished()`, emitted after each command ends.

- [ ] **Step 1: Write the failing tests**

`tests/tst_CommandQueue.qml`:

```qml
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
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `../CommandQueue.js` not found.

- [ ] **Step 3: Implement**

`CommandQueue.js`:

```js
.pragma library

// Commands waiting for one Process. A command queued with a key replaces
// that key's waiting one but keeps its place in line (a slider drag only
// needs its newest value); keyless commands all run, in order.

function newQueue() {
  return { order: [], byKey: {}, nextId: 0 }
}

function enqueue(queue, argv, key) {
  var k = key === undefined ? "#" + (queue.nextId++) : "=" + key
  if (queue.byKey[k] === undefined) queue.order.push(k)
  queue.byKey[k] = argv
}

// The next command to run, or null when none is waiting.
function take(queue) {
  if (queue.order.length === 0) return null
  var k = queue.order.shift()
  var argv = queue.byKey[k]
  delete queue.byKey[k]
  return argv
}

function size(queue) {
  return queue.order.length
}
```

`CommandQueue.qml`:

```qml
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
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Use it in GraphView and AlsaMixerView**

1. In `graph/GraphView.qml`, replace the block from the comment `// A stereo connect or "Disconnect all" is several pw-link calls; they` through the end of `Process { id: pwLinkProc ... }` with the code below. That block covers `pendingPwLinks`, `queuePwLink`, `runNextPwLink` and `pwLinkProc`. Then delete `import Quickshell.Io`, which is no longer used in this file.
   ```qml
     // A stereo connect or "Disconnect all" is several pw-link calls; they
     // run one at a time, in order.
     CommandQueue { id: pwLinkQueue }

     function queuePwLink(argv) {
       pwLinkQueue.enqueue(argv)
     }
   ```
2. In `alsa/AlsaMixerView.qml`:
   - Delete the `pendingSets` and `pendingOrder` properties and their comment line, and the `queueSet` and `flushSets` functions.
   - Delete the `Process { id: setProc ... }` block.
   - Add this where `queueSet` was:
     ```qml
       // amixer runs one call at a time; a drag keeps only its newest value queued.
       CommandQueue {
         id: setQueue
         // Also catches rejected values, which alsactl monitor never reports.
         onFinished: controlsRefreshDebounce.restart()
       }

       function queueSet(tag, args) {
         setQueue.enqueue(args, tag)
       }
     ```

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. For a manual spot check, use the same link/restart/restore commands as Task 11 Step 6: drag an ALSA MIXER slider fast (the value lands at the end of the drag) and connect a stereo pair in GRAPH (both channels link).

- [ ] **Step 7: Commit**

```bash
git add CommandQueue.js CommandQueue.qml graph/GraphView.qml alsa/AlsaMixerView.qml tests/tst_CommandQueue.qml
git commit -m "Share one command queue between pw-link and amixer"
```

---

### Task 13: pw-top cycle framing

**Files:**
- Create: `pwtop/CycleFramer.js`
- Modify: `pwtop/PwTopModel.js` (add `runningCount`), `pwtop/PwTopView.qml`
- Test: `tests/tst_CycleFramer.qml`, `tests/tst_PwTopModel.qml` (add a test)

**Interfaces:**
- Consumes: `Captures.pwTopBatch` (Task 4).
- Produces: `CycleFramer.HEADER_PATTERN`, `newFramer()`, `push(framer, line)`, `takeLatest(framer) -> [line] | null`, `reset(framer)`; `PwTopModel.runningCount(rows) -> int`.

- [ ] **Step 1: Write the failing tests**

`tests/tst_CycleFramer.qml`:

```qml
import QtQuick
import QtTest
import "../pwtop/CycleFramer.js" as CycleFramer
import "fixtures/Captures.js" as Captures

TestCase {
  name: "CycleFramer"

  readonly property string header: "S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME"

  function test_keepsLatestCompleteCycle() {
    var f = CycleFramer.newFramer()
    CycleFramer.push(f, header)
    CycleFramer.push(f, "row1")
    compare(CycleFramer.takeLatest(f), null)
    CycleFramer.push(f, "row2")
    CycleFramer.push(f, header)
    CycleFramer.push(f, "row3")
    compare(CycleFramer.takeLatest(f), [header, "row1", "row2"])
    compare(CycleFramer.takeLatest(f), null)
    CycleFramer.push(f, header)
    compare(CycleFramer.takeLatest(f), [header, "row3"])
  }

  function test_reset() {
    var f = CycleFramer.newFramer()
    CycleFramer.push(f, header)
    CycleFramer.push(f, "row1")
    CycleFramer.push(f, header)
    CycleFramer.reset(f)
    compare(CycleFramer.takeLatest(f), null)
    compare(f, { current: [], latest: [], hasNew: false })
  }

  function test_headerPattern() {
    verify(CycleFramer.HEADER_PATTERN.test(header))
    verify(!CycleFramer.HEADER_PATTERN.test("R   30   1024"))
  }

  function test_realCapture() {
    var f = CycleFramer.newFramer()
    var lines = Captures.pwTopBatch.split("\n")
    for (var i = 0; i < lines.length; i++) CycleFramer.push(f, lines[i])
    var cycle = CycleFramer.takeLatest(f)
    verify(cycle !== null)
    verify(CycleFramer.HEADER_PATTERN.test(cycle[0]))
  }
}
```

Add to `tests/tst_PwTopModel.qml`:

```qml
  function test_runningCount() {
    compare(PwTopModel.runningCount([{ state: "R" }, { state: "I" }, { state: "R" }]), 2)
    compare(PwTopModel.runningCount([]), 0)
  }
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL. `CycleFramer.js` is not found, and `runningCount` is not a function.

- [ ] **Step 3: Implement**

`pwtop/CycleFramer.js`:

```js
.pragma library

// Splits `pw-top -b` output into cycles, each starting with the header
// line. pw-top writes cycles faster than the view renders them (its first
// ones come in a burst), so only the newest complete one is kept.

var HEADER_PATTERN = /^S\s+ID/

function newFramer() {
  return { current: [], latest: [], hasNew: false }
}

function push(framer, line) {
  if (HEADER_PATTERN.test(line)) {
    if (framer.current.length > 0) {
      framer.latest = framer.current
      framer.hasNew = true
    }
    framer.current = [line]
  } else {
    framer.current.push(line)
  }
}

// The newest complete cycle not taken yet, or null.
function takeLatest(framer) {
  if (!framer.hasNew) return null
  framer.hasNew = false
  return framer.latest
}

function reset(framer) {
  framer.current = []
  framer.latest = []
  framer.hasNew = false
}
```

Append to `pwtop/PwTopModel.js`:

```js
function runningCount(rows) {
  var n = 0
  for (var i = 0; i < rows.length; i++) if (rows[i].state === "R") n++
  return n
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire PwTopView.qml**

1. Add `import "CycleFramer.js" as CycleFramer`.
2. Replace the properties `currentCycleLines`, `latestCycleLines`, `hasNewCycle` and `headerPattern` (with the header comment) with:
   ```qml
     property var framer: CycleFramer.newFramer()
   ```
3. In `applyCycle(lines)`, delete `var running = 0` and `if (row.state === "R") running++`. Replace `root.runningCount = running` with `root.runningCount = PwTopModel.runningCount(rows)`.
4. Replace the `SplitParser`'s `onRead` handler with:
   ```qml
         onRead: function(line) { CycleFramer.push(root.framer, line) }
   ```
5. Replace the `Process`'s `onRunningChanged` with:
   ```qml
       onRunningChanged: if (!running) {
         CycleFramer.reset(root.framer)
         rowsModel.clear()
       }
   ```
6. Replace the 250 ms `Timer`'s `onTriggered` with:
   ```qml
       onTriggered: {
         var lines = CycleFramer.takeLatest(root.framer)
         if (lines) root.applyCycle(lines)
       }
   ```

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. The PW-TOP tab fills with rows during the walk.

- [ ] **Step 7: Commit**

```bash
git add pwtop/ tests/tst_CycleFramer.qml tests/tst_PwTopModel.qml
git commit -m "Move pw-top cycle framing to CycleFramer.js"
```

---

### Task 14: WheelMath

**Files:**
- Create: `WheelMath.js`
- Modify: `WheelRouter.qml`
- Test: `tests/tst_WheelMath.qml`

**Interfaces:**
- Produces: `sliderValue(slider, angleY) -> number | null` (`slider` = `{enabled, step, minimum, maximum, liveValue, integer}`), `scrollDelta(pixelY, angleY, notchPixels) -> number`, `scrolledContentY(contentY, dy, contentHeight, viewHeight) -> number`, `latch(current, overSlider) -> "volume" | "scroll" | current`.

- [ ] **Step 1: Write the failing tests**

`tests/tst_WheelMath.qml`:

```qml
import QtQuick
import QtTest
import "../WheelMath.js" as WheelMath

TestCase {
  name: "WheelMath"

  function slider(changes) {
    return Object.assign({ enabled: true, step: 0.05, minimum: 0, maximum: 1, liveValue: 0.98, integer: false }, changes || {})
  }

  function test_sliderValue() {
    compare(WheelMath.sliderValue(slider(), 120), 1)
    fuzzyCompare(WheelMath.sliderValue(slider(), -120), 0.93, 1e-9)
    compare(WheelMath.sliderValue(slider({ enabled: false }), 120), null)
    compare(WheelMath.sliderValue(slider(), 0), null)
    compare(WheelMath.sliderValue(slider({ step: 1, maximum: 100, liveValue: 50.4, integer: true }), 120), 51)
  }

  function test_scrollDelta() {
    compare(WheelMath.scrollDelta(12, 120, 60), 12)
    compare(WheelMath.scrollDelta(0, 240, 60), 120)
    compare(WheelMath.scrollDelta(0, -120, 60), -60)
  }

  function test_scrolledContentY() {
    compare(WheelMath.scrolledContentY(100, 30, 500, 200), 70)
    compare(WheelMath.scrolledContentY(10, 30, 500, 200), 0)
    compare(WheelMath.scrolledContentY(290, -30, 500, 200), 300)
    compare(WheelMath.scrolledContentY(0, -30, 100, 200), 0)
  }

  function test_latch() {
    compare(WheelMath.latch("", true), "volume")
    compare(WheelMath.latch("", false), "scroll")
    compare(WheelMath.latch("scroll", true), "scroll")
  }
}
```

- [ ] **Step 2: Run to see it fail**

Run: `make test`
Expected: FAIL, `../WheelMath.js` not found.

- [ ] **Step 3: Implement**

`WheelMath.js`:

```js
.pragma library

// WheelRouter's arithmetic: nudging a volume slider, scrolling the list,
// and which of the two a wheel gesture sticks to.

// The slider's value after one wheel event, or null for no change. Same
// step as PanelSlider's own wheel handler.
function sliderValue(slider, angleY) {
  if (!slider.enabled || angleY === 0) return null
  var delta = angleY > 0 ? slider.step : -slider.step
  var next = Math.max(slider.minimum, Math.min(slider.maximum, slider.liveValue + delta))
  return slider.integer ? Math.round(next) : next
}

// Touchpads report pixels; mouse wheels report 120 per notch.
function scrollDelta(pixelY, angleY, notchPixels) {
  return pixelY !== 0 ? pixelY : angleY / 120 * notchPixels
}

function scrolledContentY(contentY, dy, contentHeight, viewHeight) {
  var maxY = Math.max(0, contentHeight - viewHeight)
  return Math.max(0, Math.min(maxY, contentY - dy))
}

// A gesture keeps the target it started on until the wheel goes quiet.
function latch(current, overSlider) {
  return current !== "" ? current : (overSlider ? "volume" : "scroll")
}
```

- [ ] **Step 4: Run tests**

Run: `make test`
Expected: all pass.

- [ ] **Step 5: Wire WheelRouter.qml**

1. Add `import "WheelMath.js" as WheelMath`.
2. Replace the body of `nudgeVolumeSlider(slider, wheel)` with:
   ```qml
       var next = WheelMath.sliderValue(slider, wheel.angleDelta.y)
       if (next === null) return
       slider.liveValue = next
       slider.moved(next)
       slider.released(next)
   ```
3. Replace the body of `scrollBy(wheel)` with:
   ```qml
       var flick = root.scrollView.contentItem
       var dy = WheelMath.scrollDelta(wheel.pixelDelta.y, wheel.angleDelta.y, Style.space(60))
       flick.contentY = WheelMath.scrolledContentY(flick.contentY, dy, flick.contentHeight, flick.height)
   ```
4. In `onWheel`, replace `if (latch === "") latch = slider ? "volume" : "scroll"` with `latch = WheelMath.latch(latch, !!slider)`.

- [ ] **Step 6: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`.

- [ ] **Step 7: Commit**

```bash
git add WheelMath.js WheelRouter.qml tests/tst_WheelMath.qml
git commit -m "Move wheel routing arithmetic to WheelMath.js"
```

---

### Task 15: PersistedJson

**Files:**
- Create: `PersistedJson.qml`
- Modify: `Panel.qml` (graph and stream-filter files), `profiler/PwProfiler.qml` (xrun baseline)

**Interfaces:**
- Produces (QML `PersistedJson`): properties `path` (string, required) and `serialize` (`function() -> string`, required); `save()` (debounced, 400 ms), `saveNow()`, `signal loaded(string text)`. Loads are ignored while a save is pending. A save while `path` is `""` waits for the path.

There is no unit test: the logic is two guards around `FileView`, which `qmltestrunner` can't load without Quickshell. The live check's `r` press covers `saveNow()`, and the manual step below covers the debounced path.

- [ ] **Step 1: Create the component**

`PersistedJson.qml`:

```qml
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
    if (root.path === "") {
      root.pendingWrite = true
      return
    }
    root.pendingWrite = false
    root.file.setText(root.serialize())
  }

  onPathChanged: if (root.path !== "" && root.pendingWrite) root.write()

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
```

- [ ] **Step 2: Use it in Panel.qml**

1. Replace `FileView { id: graphPositionsFile ... }` and `Timer { id: graphSaveDebounce ... }` with:
   ```qml
     PersistedJson {
       id: graphLayoutFile
       path: root.graphConfigPath
       serialize: function() { return PositionStore.serialize(root.graphPositions, graphView.currentView()) }
       // Shared by every monitor's panel; reloading keeps their layouts in sync.
       onLoaded: function(text) {
         root.graphPositions = PositionStore.load(text)
         graphView.applyView(PositionStore.loadView(text))
       }
     }
   ```
2. Replace `FileView { id: streamFilterFile ... }` and `Timer { id: streamFilterSaveDebounce ... }` with:
   ```qml
     PersistedJson {
       id: streamFilterFile
       path: root.streamFilterConfigPath
       serialize: function() { return Model.serializeStreamFilterConfig(root.playbackShowMode, root.recordingShowMode) }
       onLoaded: function(text) {
         var parsed = Model.parseStreamFilterConfig(text)
         root.playbackShowMode = parsed.playback
         root.recordingShowMode = parsed.recording
       }
     }
   ```
3. Replace every `graphSaveDebounce.restart()` (4 places in `GraphView`'s handlers) with `graphLayoutFile.save()`. Replace every `streamFilterSaveDebounce.restart()` (in `setPlaybackShowMode` and `setRecordingShowMode`) with `streamFilterFile.save()`.

   Check: `grep -n 'SaveDebounce\|graphPositionsFile' Panel.qml` prints nothing.

- [ ] **Step 3: Use it in PwProfiler.qml**

1. Add `import ".."` after the other imports.
2. Replace `FileView { id: baselineFile ... }` with:
   ```qml
     PersistedJson {
       id: baselineFile
       path: root.baselinePath
       serialize: function() { return PwProfilerModel.serializeBaseline(root.xrunLedger) }
       onLoaded: function(text) {
         PwProfilerModel.restoreBaseline(root.xrunLedger, text)
         root.updateXrunTotal()
       }
     }
   ```
3. In `resetXruns()`, replace `baselineFile.setText(PwProfilerModel.serializeBaseline(root.xrunLedger))` with `baselineFile.saveNow()`.

- [ ] **Step 4: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. The check fails if `r` no longer saves `xrun_baseline.json`.

- [ ] **Step 5: Manual check of debounced saves**

1. Run `ln -sfn "$PWD" ~/.config/omarchy/plugins/ziryt.audio && omarchy-restart-shell`.
2. Open the panel, go to PLAYBACK, and click the show-mode `›` once.
3. After a second, `cat ~/.local/state/omarchy/ziryt.audio/stream_filters.json` shows the new playback mode.
4. Click `‹` to put the mode back.
5. Zoom the GRAPH once with the wheel. `graph.json` then has an updated `"view"`.
6. Restore: `ln -sfn ~/Projects/omarchy-plugin-audio ~/.config/omarchy/plugins/ziryt.audio && omarchy-restart-shell`.

If no human is present, skip this check and say so in the commit message.

- [ ] **Step 6: Commit**

```bash
git add PersistedJson.qml Panel.qml profiler/PwProfiler.qml
git commit -m "Share one persisted-JSON component for the three state files

The xrun baseline now also waits for the state dir instead of dropping a
reset made before it exists."
```

---

### Task 16: Move Panel's inline components into panel/

**Files:**
- Create: `panel/EmptyStateLabel.qml`, `panel/ShowModeToggle.qml`, `panel/PactlStreams.qml`, `panel/MixerRow.qml`, `panel/ConfigCard.qml`
- Modify: `Panel.qml` (delete the inline components; pass `panel: root` at each use)

**Interfaces:**
- Consumes (from Panel, through `panel`): `bar`, `opened`, `activeView`, `sink`, `source`, `activeMediaPlayer`, `displayAudioSinks`, `displayAudioSources`, `mutedColor`, `hoverFill`, `selectedFill`, `streamRoutingDropdownOpen` and `configDropdownOpen` (both written), `volumeCeiling()`, `streamLabel()`, `streamRepresentsPlayer()`, `meterAllowed()`, `pactlStreamsFor()`, `contentCursorAt()`, `ensureCursorVisible()`, `setContentCursor()`, `setDefaultSink()`, `setDefaultSource()`, `openStreamContextMenu()`, `moveStream()`, `setCardProfile()`.
- Produces: each component has `required property var panel`. `ConfigCard.toggleDropdown()` and `PactlStreams.refresh()`, `.routing`, `.isClient`, `.covered` and `.loaded` are unchanged.

This task changes no behavior. Each file is the inline component's current body with `root.` replaced by `panel.` (or `<id>.panel.` inside child objects). Before writing each file, compare it against the inline version in `Panel.qml`. If Tasks 6–10 left anything different from the code below, keep the version in `Panel.qml`.

- [ ] **Step 1: Create the files**

`panel/EmptyStateLabel.qml`:

```qml
import QtQuick
import qs.Commons

Text {
  required property var panel
  color: panel.mutedColor
  font.family: panel.bar.fontFamily
  font.pixelSize: Style.font.body
}
```

`panel/ShowModeToggle.qml`:

```qml
import QtQuick
import qs.Commons
import "../Model.js" as Model

// ‹ APPS ›: cycles which streams a tab shows (apps, all, virtual).
Row {
  id: showModeToggle
  required property var panel
  required property string mode
  signal cycled(int direction)
  spacing: Style.space(6)

  Text {
    text: "‹"
    color: showModeToggle.panel.bar.foreground
    font.family: showModeToggle.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    anchors.verticalCenter: parent.verticalCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: showModeToggle.cycled(-1)
    }
  }

  Text {
    text: Model.streamShowModeLabel(showModeToggle.mode).toUpperCase()
    color: showModeToggle.panel.mutedColor
    font.family: showModeToggle.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    horizontalAlignment: Text.AlignHCenter
    width: Style.space(44)
    anchors.verticalCenter: parent.verticalCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: showModeToggle.cycled(1)
    }
  }

  Text {
    text: "›"
    color: showModeToggle.panel.bar.foreground
    font.family: showModeToggle.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    anchors.verticalCenter: parent.verticalCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: showModeToggle.cycled(1)
    }
  }
}
```

`panel/PactlStreams.qml`:

```qml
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
```

`panel/ConfigCard.qml`:

```qml
import QtQuick
import qs.Commons
import qs.Ui
import ".."
import "Devices.js" as Devices

// A sound card and its profile dropdown; picking a profile applies it.
CursorSurface {
  id: configCard
  required property var panel
  required property var card
  required property int rowIndex

  readonly property var profileOptions: Devices.profileOptions(card)

  function toggleDropdown() { profileDropdown.toggle() }

  hasCursor: panel.contentCursorAt(rowIndex)
  onHasCursorChanged: if (hasCursor) panel.ensureCursorVisible(configCard)
  foreground: panel.bar.foreground
  fill: panel.hoverFill
  currentFill: panel.selectedFill
  implicitHeight: cardColumn.implicitHeight + Style.spacing.xl

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    onContainsMouseChanged: if (containsMouse) configCard.panel.setContentCursor(configCard.rowIndex)
  }

  Column {
    id: cardColumn
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.space(6)
    anchors.rightMargin: Style.space(6)
    spacing: Style.space(2)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        id: cardIcon
        text: configCard.card.glyph || String.fromCodePoint(0xF08AE)
        color: configCard.panel.bar.foreground
        font.family: configCard.panel.bar.fontFamily
        font.pixelSize: Style.font.title
        width: Style.space(22)
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        text: configCard.card.label
        color: configCard.panel.bar.foreground
        font.family: configCard.panel.bar.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
        width: parent.width - cardIcon.width - Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    PatchedDropdown {
      id: profileDropdown
      width: parent.width
      showLabel: false
      foreground: configCard.panel.bar.foreground
      fontFamily: configCard.panel.bar.fontFamily
      options: configCard.profileOptions
      value: configCard.card.activeProfile
      onChanged: function(v) { configCard.panel.setCardProfile(configCard.card.name, v) }
      onPopupOpenChanged: configCard.panel.configDropdownOpen = popupOpen
    }
  }
}
```

`panel/MixerRow.qml`:

```qml
import QtQuick
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Ui
import ".."
import "../Model.js" as Model
import "Cursor.js" as Cursor
import "Streams.js" as Streams

// A device or stream with its volume. The icon toggles mute; clicking a
// device row elsewhere makes it the default.
CursorSurface {
  id: mixerRow
  required property var panel
  required property var node
  required property int rowIndex
  required property string kind // "output" | "input" | "playback" | "recording"

  readonly property bool isDevice: kind === "output" || kind === "input"
  readonly property var activeNode: kind === "output" ? panel.sink : (kind === "input" ? panel.source : null)
  readonly property bool isCurrent: isDevice
    ? !!(activeNode && node && activeNode.id === node.id)
    : (kind === "playback" && panel.streamRepresentsPlayer(node, panel.activeMediaPlayer))

  readonly property real rowVolume: node && node.audio ? node.audio.volume : 0
  readonly property bool rowMuted: node && node.audio ? node.audio.muted : false
  readonly property real volumeMax: panel.volumeCeiling(kind)

  // Per-app routing, as in pavucontrol. Options come from the display
  // snapshots, never the live Pipewire model (see displayAudioSinks).
  readonly property bool isRoutable: kind === "playback" || kind === "recording"
  readonly property var routingTargets: kind === "playback" ? panel.displayAudioSinks : panel.displayAudioSources
  readonly property var routingOptions: isRoutable ? Streams.routingOptions(routingTargets) : []
  readonly property string routingValue: isRoutable
    ? Streams.routingValue(node, panel.pactlStreamsFor(kind).routing, routingTargets) : ""

  function targetByName(name) {
    return Streams.targetByName(routingTargets, name)
  }

  readonly property string glyph: Streams.rowGlyph(kind, node, rowMuted)
  readonly property string label: isDevice ? Model.nodeLabel(node) : panel.streamLabel(node)

  readonly property bool showsMeter: panel.opened && panel.activeView === kind && !!(node && node.audio)
  readonly property bool peakMonitorEnabled: showsMeter && panel.meterAllowed(node)
  property real displayedPeak: 0

  PwNodePeakMonitor {
    id: peakMonitor
    node: mixerRow.node
    enabled: mixerRow.peakMonitorEnabled
  }

  Timer {
    interval: 50
    repeat: true
    running: mixerRow.peakMonitorEnabled
    onTriggered: mixerRow.displayedPeak = Streams.smoothPeak(mixerRow.displayedPeak, peakMonitor.peak)
  }
  onPeakMonitorEnabledChanged: if (!peakMonitorEnabled) displayedPeak = 0

  hasCursor: panel.contentCursorAt(rowIndex)
  onHasCursorChanged: if (hasCursor) panel.ensureCursorVisible(mixerRow)
  current: isCurrent
  foreground: panel.bar.foreground
  fill: panel.hoverFill
  currentFill: panel.selectedFill
  implicitHeight: rowColumn.implicitHeight + Style.spacing.xl

  // Below rowColumn in the z-order so the icon and slider (declared
  // after, and thus on top) keep first claim on their own clicks.
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: mixerRow.isDevice ? Qt.LeftButton : (mixerRow.isRoutable ? Qt.RightButton : Qt.NoButton)
    cursorShape: mixerRow.isDevice ? Qt.PointingHandCursor : Qt.ArrowCursor
    onContainsMouseChanged: if (containsMouse) mixerRow.panel.setContentCursor(mixerRow.rowIndex)
    onClicked: function(mouse) {
      if (mixerRow.kind === "output") mixerRow.panel.setDefaultSink(mixerRow.node)
      else if (mixerRow.kind === "input") mixerRow.panel.setDefaultSource(mixerRow.node)
      else if (mouse.button === Qt.RightButton) mixerRow.panel.openStreamContextMenu(mixerRow, mouse.x, mouse.y)
    }
  }

  Column {
    id: rowColumn
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.space(6)
    anchors.rightMargin: Style.space(6)
    spacing: Style.space(2)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        id: rowIcon
        text: mixerRow.glyph
        color: mixerRow.panel.bar.foreground
        font.family: mixerRow.panel.bar.fontFamily
        font.pixelSize: Style.font.title
        width: Style.space(22)
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
        opacity: mixerRow.rowMuted ? 0.5 : 1.0

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (mixerRow.node && mixerRow.node.audio) mixerRow.node.audio.muted = !mixerRow.node.audio.muted
        }
      }

      Text {
        text: mixerRow.label
        color: mixerRow.panel.bar.foreground
        font.family: mixerRow.panel.bar.fontFamily
        font.pixelSize: Style.font.body
        font.bold: mixerRow.isCurrent
        elide: Text.ElideRight
        width: parent.width - rowIcon.width - rowPct.width - Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        id: rowPct
        text: Math.round(mixerRow.rowVolume * 100) + "%"
        color: Qt.darker(mixerRow.panel.bar.foreground, 1.5)
        font.family: mixerRow.panel.bar.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        width: Style.space(36)
        horizontalAlignment: Text.AlignRight
        anchors.verticalCenter: parent.verticalCenter
        opacity: mixerRow.rowMuted ? 0.5 : 1.0
      }
    }

    PanelSlider {
      objectName: "volumeSlider" // found by WheelRouter
      bar: mixerRow.panel.bar
      width: parent.width
      minimum: 0
      maximum: mixerRow.volumeMax
      step: Cursor.VOLUME_STEP
      value: mixerRow.rowVolume
      opacity: mixerRow.rowMuted ? 0.5 : 1.0
      enabled: !!(mixerRow.node && mixerRow.node.audio)

      onMoved: function(v) { if (mixerRow.node && mixerRow.node.audio) mixerRow.node.audio.volume = v }
      onRightClicked: if (mixerRow.node && mixerRow.node.audio) mixerRow.node.audio.muted = !mixerRow.node.audio.muted
    }

    // Kept while the meter is blocked (see meterAllowed), so rows don't
    // shift when profiler data arrives.
    Item {
      width: parent.width
      height: Style.space(3)
      visible: mixerRow.showsMeter

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: mixerRow.panel.bar.foreground
        opacity: mixerRow.peakMonitorEnabled ? 0.12 : 0.05
      }

      Rectangle {
        height: parent.height
        radius: height / 2
        color: Color.accent
        opacity: mixerRow.rowMuted ? 0.25 : 0.75
        width: parent.width * mixerRow.displayedPeak

        Behavior on width { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
      }
    }

    PatchedDropdown {
      id: routingDropdown
      visible: mixerRow.isRoutable && mixerRow.routingOptions.length > 0
      width: parent.width
      showLabel: false
      foreground: mixerRow.panel.bar.foreground
      fontFamily: mixerRow.panel.bar.fontFamily
      options: mixerRow.routingOptions
      value: mixerRow.routingValue
      onChanged: function(v) {
        var target = mixerRow.targetByName(v)
        if (target) mixerRow.panel.moveStream(mixerRow.kind, mixerRow.node, target)
      }
      onPopupOpenChanged: mixerRow.panel.streamRoutingDropdownOpen = popupOpen
    }
  }
}
```

- [ ] **Step 2: Update Panel.qml**

1. Add `import "panel"` after `import "pwtop"`.
2. Delete the inline component declarations `PactlStreams`, `EmptyStateLabel`, `ShowModeToggle`, `MixerRow` and `ConfigCard`, together with the comment lines directly above each. Keep `InfoLabel` and `InfoValue`; Task 17 moves them.
3. Add `panel: root` as the first line inside every use:
   - both `PactlStreams { ... }` (`playbackPactl`, `recordingPactl`)
   - all four `MixerRow { ... }`
   - `ConfigCard { ... }`
   - all five `EmptyStateLabel { ... }`
   - both `ShowModeToggle { ... }`

   Check: `grep -c 'panel: root' Panel.qml` prints `14`.
4. Check `grep -n 'Cursor\.\|Streams\.\|Devices\.' Panel.qml`. Every remaining import alias must still be used somewhere in `Panel.qml`. If `Streams` or `Devices` no longer is, delete that import line.

- [ ] **Step 3: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. If the log shows `<Type> is not a type` or `Cannot assign to non-existent property "panel"`, the `import "panel"` line or a `panel: root` is missing.

- [ ] **Step 4: Commit**

```bash
git add panel/*.qml Panel.qml
git commit -m "Move Panel's inline row components into panel/"
```

---

### Task 17: Split Panel's tabs and stats grid into components

**Files:**
- Create: `panel/DevicesTab.qml`, `panel/StreamsTab.qml`, `panel/ConfigTab.qml`, `panel/StatsStrip.qml`
- Modify: `Panel.qml` (`statsGrid`, the four tab `Column`s in `bodyColumn`, `activateCursor`, delete `InfoLabel`/`InfoValue`)

**Interfaces:**
- Consumes: the Task 16 components; Panel's `profiler`, `mainGraph`, `sharedOrPerClock()`, `perClockLines()`, `formatGraphLatency()` and `xrunTip`.
- Produces:
  - `DevicesTab {panel, kind, devices, rowWidth}`
  - `StreamsTab {panel, kind, streams, showMode, loaded, rowWidth; signal showModeCycled(int)}`
  - `ConfigTab {panel, cards, rowWidth; function toggleDropdownAt(index)}`
  - `StatsStrip {panel}`

- [ ] **Step 1: Create the files**

`panel/DevicesTab.qml`:

```qml
import QtQuick
import qs.Commons
import qs.Ui

// The Output or Input tab: one direction's devices as MixerRows.
Column {
  id: devicesTab
  required property var panel
  required property string kind // "output" | "input"
  required property var devices
  required property real rowWidth

  spacing: Style.space(6)

  PanelSectionHeader {
    text: devicesTab.kind === "output" ? "OUTPUT DEVICES" : "INPUT DEVICES"
    foreground: devicesTab.panel.bar.foreground
    fontFamily: devicesTab.panel.bar.fontFamily
  }

  Repeater {
    model: devicesTab.devices

    MixerRow {
      required property var modelData
      required property int index
      panel: devicesTab.panel
      width: devicesTab.rowWidth
      node: modelData
      rowIndex: index
      kind: devicesTab.kind
    }
  }

  EmptyStateLabel {
    panel: devicesTab.panel
    visible: devicesTab.devices.length === 0
    text: devicesTab.kind === "output" ? "No output devices found." : "No input devices found."
  }
}
```

`panel/StreamsTab.qml`:

```qml
import QtQuick
import qs.Commons
import qs.Ui

// The Playback or Recording tab: apps' streams, filtered by show mode.
Column {
  id: streamsTab
  required property var panel
  required property string kind // "playback" | "recording"
  required property var streams
  required property string showMode
  // pactl has classified the streams once, so an empty list means none.
  required property bool loaded
  required property real rowWidth

  signal showModeCycled(int direction)

  spacing: Style.space(6)

  Item {
    width: parent.width
    height: Math.max(sectionHeader.implicitHeight, showModeToggle.implicitHeight)

    PanelSectionHeader {
      id: sectionHeader
      text: streamsTab.kind === "playback" ? "PLAYBACK" : "RECORDING"
      foreground: streamsTab.panel.bar.foreground
      fontFamily: streamsTab.panel.bar.fontFamily
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    ShowModeToggle {
      id: showModeToggle
      panel: streamsTab.panel
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      mode: streamsTab.showMode
      onCycled: function(direction) { streamsTab.showModeCycled(direction) }
    }
  }

  Repeater {
    model: streamsTab.streams

    MixerRow {
      required property var modelData
      required property int index
      panel: streamsTab.panel
      width: streamsTab.rowWidth
      node: modelData
      rowIndex: index
      kind: streamsTab.kind
    }
  }

  EmptyStateLabel {
    panel: streamsTab.panel
    visible: streamsTab.streams.length === 0 && streamsTab.loaded
    text: streamsTab.kind === "playback" ? "Nothing is playing." : "Nothing is recording."
  }
}
```

`panel/ConfigTab.qml`:

```qml
import QtQuick
import qs.Commons
import qs.Ui

// The Configuration tab: each sound card with its profile picker.
Column {
  id: configTab
  required property var panel
  required property var cards
  required property real rowWidth

  spacing: Style.space(6)

  // Enter on a card opens its profile dropdown.
  function toggleDropdownAt(index) {
    var item = cardsRepeater.itemAt(index)
    if (item) item.toggleDropdown()
  }

  PanelSectionHeader {
    text: "CONFIGURATION"
    foreground: configTab.panel.bar.foreground
    fontFamily: configTab.panel.bar.fontFamily
  }

  Repeater {
    id: cardsRepeater
    model: configTab.cards

    ConfigCard {
      required property var modelData
      required property int index
      panel: configTab.panel
      width: configTab.rowWidth
      card: modelData
      rowIndex: index
    }
  }

  EmptyStateLabel {
    panel: configTab.panel
    visible: configTab.cards.length === 0
    text: "No audio cards found."
  }
}
```

`panel/StatsStrip.qml`:

```qml
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../profiler/PwProfilerModel.js" as PwProfilerModel

// Like the network panel's details. Reads "--" until the first sample.
GridLayout {
  id: statsGrid
  required property var panel
  readonly property var profiler: panel.profiler
  readonly property var mainGraph: panel.mainGraph

  columns: 4
  columnSpacing: Style.space(20)
  rowSpacing: Style.spacing.labelGap
  // Equal fixed columns, so a value gaining a digit can't shift them.
  readonly property real cellWidth: (width - columnSpacing * (columns - 1)) / columns
  readonly property bool hasData: !!mainGraph

  InfoLabel { text: "Sample Rate"; tip: rateValue.tip }
  InfoValue {
    id: rateValue
    text: statsGrid.hasData ? PwProfilerModel.formatSampleRate(statsGrid.mainGraph.rate) : "--"
    tip: statsGrid.panel.sharedOrPerClock(function(g) { return PwProfilerModel.formatSampleRate(g.rate) })
  }
  InfoLabel { text: "Quantum"; tip: quantumValue.tip }
  InfoValue {
    id: quantumValue
    text: statsGrid.hasData ? statsGrid.mainGraph.quantum : "--"
    tip: statsGrid.panel.sharedOrPerClock(function(g) { return g.quantum + " samples" })
  }

  InfoLabel { text: "Latency"; tip: latencyValue.tip }
  InfoValue {
    id: latencyValue
    text: statsGrid.hasData ? statsGrid.panel.formatGraphLatency(statsGrid.mainGraph) : "--"
    tip: statsGrid.panel.sharedOrPerClock(statsGrid.panel.formatGraphLatency)
  }
  InfoLabel { text: "DSP Load"; tip: loadValue.tip }
  InfoValue {
    id: loadValue
    text: statsGrid.profiler.available ? PwProfilerModel.formatLoad(statsGrid.profiler.maxLoad) : "--"
    color: statsGrid.profiler.maxLoad >= 0.8 ? Color.urgent : statsGrid.panel.bar.foreground
    tip: statsGrid.panel.perClockLines(function(g) { return PwProfilerModel.formatLoad(g.medium) })
  }

  InfoLabel { text: "Xruns"; tip: statsGrid.panel.xrunTip }
  InfoValue {
    text: statsGrid.profiler.available ? statsGrid.profiler.xrunTotal : "--"
    color: statsGrid.profiler.xrunTotal > 0 ? Color.urgent : statsGrid.panel.bar.foreground
    tip: statsGrid.panel.xrunTip

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.PointingHandCursor
      onClicked: statsGrid.profiler.resetXruns()
    }
  }
  InfoLabel { text: "Nodes"; tip: nodesValue.tip }
  InfoValue {
    id: nodesValue
    text: statsGrid.profiler.available ? PwProfilerModel.nodeCount(statsGrid.profiler.graphs) : "--"
    tip: statsGrid.panel.perClockLines(function(g) { return g.nodes.length })
  }

  // Same look as the network panel's detail grid, plus a hover tooltip.
  component InfoLabel: Text {
    id: infoLabel
    property string tip
    textFormat: Text.PlainText
    Layout.preferredWidth: statsGrid.cellWidth
    elide: Text.ElideRight
    color: statsGrid.panel.bar.foreground
    opacity: 0.6
    font.family: statsGrid.panel.bar.fontFamily
    font.pixelSize: Style.font.bodySmall

    HoverHandler { id: labelHover }
    PanelToolTip {
      visible: labelHover.hovered && infoLabel.tip !== ""
      text: infoLabel.tip
      fontFamily: statsGrid.panel.bar.fontFamily
    }
  }

  component InfoValue: Text {
    id: infoValue
    property string tip
    textFormat: Text.PlainText
    Layout.preferredWidth: statsGrid.cellWidth
    horizontalAlignment: Text.AlignRight
    color: statsGrid.panel.bar.foreground
    font.family: statsGrid.panel.bar.fontFamily
    font.pixelSize: Style.font.bodySmall

    HoverHandler { id: valueHover }
    PanelToolTip {
      visible: valueHover.hovered && infoValue.tip !== ""
      text: infoValue.tip
      fontFamily: statsGrid.panel.bar.fontFamily
    }
  }
}
```

- [ ] **Step 2: Update Panel.qml**

1. Replace the whole `GridLayout { id: statsGrid ... }` block (keep its `// Like the network panel's details` comment out; StatsStrip has it) with:
   ```qml
           StatsStrip {
             id: statsGrid
             anchors.right: parent.right
             width: tabRow.width
             panel: root
           }
   ```
2. Delete the inline `component InfoLabel` and `component InfoValue` (and the `// ---- Inline components ----` and `// Same look as...` comment lines). After this, Panel.qml declares no inline components.
3. In `bodyColumn`, replace the four tab `Column`s (from `// ---- Output devices ----` through the end of the Configuration `Column`) with:
   ```qml
             DevicesTab {
               width: parent.width
               visible: root.activeView === "output"
               panel: root
               kind: "output"
               devices: root.displayAudioSinks
               rowWidth: bodyColumn.width
             }

             DevicesTab {
               width: parent.width
               visible: root.activeView === "input"
               panel: root
               kind: "input"
               devices: root.displayAudioSources
               rowWidth: bodyColumn.width
             }

             StreamsTab {
               width: parent.width
               visible: root.activeView === "playback"
               panel: root
               kind: "playback"
               streams: root.displayAudioPlaybackStreams
               showMode: root.playbackShowMode
               loaded: playbackPactl.loaded
               rowWidth: bodyColumn.width
               onShowModeCycled: function(direction) {
                 root.setPlaybackShowMode(Model.cycleStreamShowMode(root.playbackShowMode, direction))
               }
             }

             StreamsTab {
               width: parent.width
               visible: root.activeView === "recording"
               panel: root
               kind: "recording"
               streams: root.displayAudioRecordingStreams
               showMode: root.recordingShowMode
               loaded: recordingPactl.loaded
               rowWidth: bodyColumn.width
               onShowModeCycled: function(direction) {
                 root.setRecordingShowMode(Model.cycleStreamShowMode(root.recordingShowMode, direction))
               }
             }

             ConfigTab {
               id: configTab
               width: parent.width
               visible: root.activeView === "configuration"
               panel: root
               cards: root.cardsData
               rowWidth: bodyColumn.width
             }
   ```
   Keep `AlsaMixerView { id: alsaMixerView ... }` after them, unchanged.
4. In `activateCursor()`, replace the configuration branch with:
   ```qml
       if (activeView === "configuration") { configTab.toggleDropdownAt(selectedIndex); return }
   ```
5. Check that `grep -n 'cardsRepeater\|component ' Panel.qml` prints nothing, and that `wc -l Panel.qml` is under 950.

- [ ] **Step 3: Run tests and the live check**

Run: `make test && make live-check`
Expected: tests pass, `live check: OK`. The stats grid shows the same six values, and every tab renders its rows.

- [ ] **Step 4: Commit**

```bash
git add panel/*.qml Panel.qml
git commit -m "Split Panel.qml's tabs and stats grid into components"
```

---

### Task 18: Coverage gate, docs, final verification

**Files:**
- Modify: `tests/README.md`, any `tests/tst_*.qml` that `make coverage` reports a gap in
- Create: `tests/COVERAGE.md`

**Interfaces:**
- Consumes: everything above.

- [ ] **Step 1: Run the coverage gate**

Run: `make coverage`
Expected: exit 0 and no output. For each `untested: <file> <fn>` line it prints, add a test that calls `<Module>.<fn>` with a concrete input and expected output to that module's `tst_` file, written in the same style as its other tests. Run `make test && make coverage` until both exit 0.

- [ ] **Step 2: Write the coverage map**

Generate `tests/COVERAGE.md` and inspect it:

```bash
{
  echo "# Coverage map"
  echo
  echo "Each plugin function and the test files that call it. Regenerate with the"
  echo "command in tests/README.md."
  echo
  for f in $({ git ls-files '*.js'; git ls-files --others --exclude-standard '*.js'; } | grep -v '^tests/' | sort -u); do
    m=$(basename "$f" .js)
    echo "## $f"
    echo
    for fn in $(grep -oE '^function [A-Za-z0-9_]+' "$f" | cut -d' ' -f2); do
      echo "- \`$fn\`: $(grep -lE "\\b$m\\.$fn\\b" tests/*.qml | xargs -n1 basename | paste -sd, -)"
    done
    echo
  done
} > tests/COVERAGE.md
grep -c '^- ' tests/COVERAGE.md
```

Expected: no line ends in `: ` with nothing after it. Then add this section to the end of `tests/README.md`:

```markdown
## Coverage map

`COVERAGE.md` lists every module function with the tests that call it.
Regenerate it with the loop in the plan's Task 18
(`docs/superpowers/plans/2026-10-02-testable-refactor.md`).
```

- [ ] **Step 3: Full verification**

Run each command and read its output:
- `make test`: `0 failed` on every TestCase.
- `make coverage`: exit 0, no output.
- `make live-check`: `live check: OK`.
- `git status`: clean apart from the files of this task.
- `git log --oneline master..`: one commit per task plus the spec commit.

- [ ] **Step 4: Commit**

```bash
git add tests/
git commit -m "Close coverage gaps and add a function-to-test coverage map"
```

- [ ] **Step 5: Hand back**

Report the branch name, the commit list (`git log --oneline master..`), and test counts (total tests, TestCases). Also report:
- any manual checks skipped because no human was present (Tasks 11 and 15);
- the documented-but-unchanged issues from the spec: the merged-node layout key, the unused `portIndex`, the `moduleName`/`ipcTarget` mismatch, and the undeclared `middleClickCommand` setting.

Don't merge. The user merges `refactor/testable-logic` into `master`.
