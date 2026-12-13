.pragma library

// argv for the commands the panel runs, or null when the input can't make
// a valid one (the caller then runs nothing).

// First line of the surround drop-in. apply/remove grep for it so a config
// the user (or another tool) put at the same path is never touched.
var SURROUND_MARKER = "# managed-by: huang.audioplus"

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

// --- 4.0 wireless surround ---
// The config is written by the panel into pipewire.conf.d. Node names are
// checked before being handed to sh as positional parameters, so a device
// name can never become shell syntax. The heredoc is deliberately unquoted:
// $1 main sink, $2 Bluetooth sink, $3 front delay, $4 subwoofer, $5 center.

function validSurroundSinkName(name) {
  return typeof name === "string" && name.length > 0 && name.length < 256
    && /^[A-Za-z0-9_.@-]+$/.test(name)
}

function surroundMode(mode) {
  return mode === "separate" ? "separate" : "main"
}

// --- applied vs selected ---
// The 4.0 tab edits a selection; the drop-in and the loopback modules only
// change when it is applied. target.delay.sec is an instantiation argument of
// libpipewire-module-loopback, so there is no way to change it in a running
// module — the panel has to say so rather than let a moved slider look live.

function surroundSelection(main, bluetooth, delayMs, centerMode, center, bassMode, bass) {
  return {
    main: main || "",
    bluetooth: bluetooth || "",
    delayMs: Math.round(Number(delayMs) || 0),
    centerMode: surroundMode(centerMode),
    center: center || "",
    bassMode: surroundMode(bassMode),
    bass: bass || ""
  }
}

// What the config actually routes to. A "main" mode folds that channel into
// the main sink, so its selected name is irrelevant and must not look like a
// pending change.
function surroundEffective(selection) {
  var s = selection || {}
  function separate(mode, name, fallback) {
    return surroundMode(mode) === "separate" ? (name || "") : (fallback || "")
  }
  return {
    main: s.main || "",
    bluetooth: s.bluetooth || "",
    delayMs: Math.round(Number(s.delayMs) || 0),
    center: separate(s.centerMode, s.center, s.main),
    bass: separate(s.bassMode, s.bass, s.main)
  }
}

// Reconstruct the selection a drop-in was written from. The state file can be
// edited at any time, so the drop-in is the only honest record of what the
// running loopback modules were built from. Returns null when the text is not
// one of ours or does not parse.
function surroundAppliedFromText(text) {
  if (typeof text !== "string" || text.indexOf(SURROUND_MARKER) === -1) return null
  function pick(re) {
    var m = text.match(re)
    return m ? m[1] : ""
  }
  var delay = pick(/target\.delay\.sec *= *([0-9.]+)/)
  if (delay === "") return null
  var ms = Math.round(Number(delay) * 1000)
  if (!isFinite(ms)) return null
  var centerSplit = text.indexOf("route_center_capture") !== -1
  var bassSplit = text.indexOf("route_lfe_capture") !== -1
  return surroundSelection(
    pick(/route_front_output[\s\S]*?target\.object *= *"([^"]+)"/),
    pick(/route_rear_output[\s\S]*?target\.object *= *"([^"]+)"/),
    ms,
    centerSplit ? "separate" : "main",
    centerSplit ? pick(/route_center_output[\s\S]*?target\.object *= *"([^"]+)"/) : "",
    bassSplit ? "separate" : "main",
    bassSplit ? pick(/route_lfe_output[\s\S]*?target\.object *= *"([^"]+)"/) : "")
}

function surroundPending(selection, applied) {
  if (!applied) return false
  var s = selection || {}
  // Nothing picked yet: there is no change to report and nothing to apply.
  if (!s.main && !s.bluetooth) return false
  var a = surroundEffective(selection)
  var b = surroundEffective(applied)
  // The modes decide the channel count and positions of the virtual sink, so a
  // mode change is a config change even when both names resolve to the same
  // device.
  return a.main !== b.main || a.bluetooth !== b.bluetooth
    || a.delayMs !== b.delayMs || a.center !== b.center || a.bass !== b.bass
    || surroundMode(s.centerMode) !== surroundMode(applied.centerMode)
    || surroundMode(s.bassMode) !== surroundMode(applied.bassMode)
}

// FC and LFE only get their own channels when at least one of them is
// routed to a separate device. Otherwise the sink stays plain 4.0 and
// PipeWire's channelmix folds both into the front pair on the way in.
function surroundFrontPosition(centerSep, bassSep) {
  var full = centerSep || bassSep
  var names = ["FL", "FR"]
  if (full && !centerSep) names.push("FC")
  if (full && !bassSep) names.push("LFE")
  return "[ " + names.join(" ") + " ]"
}

function surroundConfigText(centerMode, bassMode) {
  var centerSep = surroundMode(centerMode) === "separate"
  var bassSep = surroundMode(bassMode) === "separate"
  var full = centerSep || bassSep
  var sinkPosition = full ? "[ FL FR FC LFE RL RR ]" : "[ FL FR RL RR ]"
  var frontPosition = surroundFrontPosition(centerSep, bassSep)

  var lines = [
    "context.modules = [",
    "  { name = libpipewire-module-loopback",
    "    args = {",
    "      node.description = \"Surround 4.0 (Virtual)\"",
    "      capture.props = {",
    "        node.name = \"virtual_4.0_sink\"",
    "        media.class = \"Audio/Sink\"",
    "        audio.position = " + sinkPosition,
    full ? "        audio.channels = 6" : "        audio.channels = 4",
    "        channelmix.mix-lfe = true",
    "      }",
    "      playback.props = {",
    "        node.name = \"virtual_4.0_sink.output\"",
    "        node.passive = true",
    "        node.autoconnect = false",
    "        audio.position = " + sinkPosition,
    "        stream.dont-remix = true",
    "      }",
    "    }",
    "  }",
    "",
    "  { name = libpipewire-module-loopback",
    "    args = {",
    "      target.delay.sec = ${3}",
    "      node.description = \"Front to main\"",
    "      capture.props = {",
    "        node.name = \"route_front_capture\"",
    "        target.object = \"virtual_4.0_sink\"",
    "        stream.capture.sink = true",
    "        stream.dont-remix = true",
    "        node.dont-fallback = true",
    "        audio.position = " + frontPosition,
    "      }",
    "      playback.props = {",
    "        node.name = \"route_front_output\"",
    "        target.object = \"${1}\"",
    "        audio.position = " + frontPosition
  ]
  // With FC/LFE folded in, let WirePlumber's channelmix downmix the
  // extra channels into the stereo main sink. Plain 4.0 keeps dont-remix.
  if (!full) lines.push("        stream.dont-remix = true")
  lines = lines.concat([
    "        node.passive = true",
    "      }",
    "    }",
    "  }",
    "",
    "  { name = libpipewire-module-loopback",
    "    args = {",
    "      node.description = \"Rear to Bluetooth\"",
    "      capture.props = {",
    "        node.name = \"route_rear_capture\"",
    "        target.object = \"virtual_4.0_sink\"",
    "        stream.capture.sink = true",
    "        stream.dont-remix = true",
    "        node.dont-fallback = true",
    "        audio.position = [ RL RR ]",
    "      }",
    "      playback.props = {",
    "        node.name = \"route_rear_output\"",
    "        target.object = \"${2}\"",
    "        audio.position = [ FL FR ]",
    "        stream.dont-remix = true",
    "        node.passive = true",
    "      }",
    "    }",
    "  }"
  ])

  if (centerSep) {
    lines = lines.concat([
      "",
      "  { name = libpipewire-module-loopback",
      "    args = {",
      "      node.description = \"Center to own device\"",
      "      capture.props = {",
      "        node.name = \"route_center_capture\"",
      "        target.object = \"virtual_4.0_sink\"",
      "        stream.capture.sink = true",
      "        stream.dont-remix = true",
      "        node.dont-fallback = true",
      "        audio.position = [ FC ]",
      "      }",
      "      playback.props = {",
      "        node.name = \"route_center_output\"",
      "        target.object = \"${5}\"",
      "        audio.position = [ MONO ]",
      "        stream.dont-remix = true",
      "        node.passive = true",
      "      }",
      "    }",
      "  }"
    ])
  }

  if (bassSep) {
    lines = lines.concat([
      "",
      "  { name = libpipewire-module-loopback",
      "    args = {",
      "      node.description = \"LFE to subwoofer\"",
      "      capture.props = {",
      "        node.name = \"route_lfe_capture\"",
      "        target.object = \"virtual_4.0_sink\"",
      "        stream.capture.sink = true",
      "        stream.dont-remix = true",
      "        node.dont-fallback = true",
      "        audio.position = [ LFE ]",
      "      }",
      "      playback.props = {",
      "        node.name = \"route_lfe_output\"",
      "        target.object = \"${4}\"",
      "        audio.position = [ MONO ]",
      "        stream.dont-remix = true",
      "        node.passive = true",
      "      }",
      "    }",
      "  }"
    ])
  }

  lines.push("]")
  return SURROUND_MARKER + "\n" + lines.join("\n")
}

function surroundApplyArgs(mainSink, btSink, delayMs, centerMode, centerSink, bassMode, bassSink) {
  if (!validSurroundSinkName(mainSink) || !validSurroundSinkName(btSink)) return null
  var center = surroundMode(centerMode)
  var bass = surroundMode(bassMode)
  var subSink = validSurroundSinkName(bassSink) ? bassSink : mainSink
  var centerSinkName = validSurroundSinkName(centerSink) ? centerSink : mainSink
  if (center === "separate" && !validSurroundSinkName(centerSink)) return null
  if (bass === "separate" && !validSurroundSinkName(bassSink)) return null

  // The slider, surround.json and the panel all carry milliseconds; the
  // loopback module's target.delay.sec is seconds. Without this conversion
  // the 150 ms the user picked was written as a 150 second delay.
  var delay = Number(delayMs) / 1000
  if (!isFinite(delay) || delay < 0) delay = 0
  if (delay > 5) delay = 5

  var script = [
    "set -eu",
    "conf=\"$HOME/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf\"",
    "marker=\"# managed-by: huang.audioplus\"",
    "mkdir -p \"$(dirname \"$conf\")\"",
    // Refuse to replace a drop-in this plugin did not write: it belongs to the
    // user or another tool, and overwriting it would silently lose it.
    "if [ -f \"$conf\" ] && ! grep -qF \"$marker\" \"$conf\"; then",
    "  echo \"refuse: $conf 已存在且不是本插件生成的，未做任何改动\" >&2",
    "  exit 3",
    "fi",
    "tmpd=\"$(mktemp -d)\"",
    "trap 'rm -rf \"$tmpd\"' EXIT",
    // Snapshot exactly what is on disk now. A rollback restores this snapshot,
    // never $conf.bak: the backup is the user's original from the first apply,
    // so restoring it would throw away the most recent working configuration.
    "if [ -f \"$conf\" ]; then cp -f \"$conf\" \"$tmpd/live\"; fi",
    // The first backup is kept for good; re-applying must not overwrite it.
    "if [ -f \"$conf\" ] && [ ! -e \"$conf.bak\" ]; then cp -f \"$conf\" \"$conf.bak\"; fi",
    "tmp=\"$tmpd/new\"",
    "cat > \"$tmp\" <<EOF",
    surroundConfigText(center, bass),
    "EOF",
    "mv -f \"$tmp\" \"$conf\"",
    // A failed restart puts the previous drop-in back, byte for byte.
    "if ! systemctl --user restart pipewire pipewire-pulse wireplumber; then",
    "  if [ -f \"$tmpd/live\" ]; then mv -f \"$tmpd/live\" \"$conf\"; else rm -f \"$conf\"; fi",
    "  systemctl --user restart pipewire pipewire-pulse wireplumber >/dev/null 2>&1 || true",
    "  echo \"restart failed, the previous drop-in is back in place\" >&2",
    "  exit 4",
    "fi",
    // Wait for both targets to actually exist instead of guessing a fixed
    // delay. Measured here: the Bluetooth sink came back ~6 s after the
    // restart, so a flat `sleep 2` left the panel rebuilding its lists while
    // the rear target was still missing.
    // Wait for both targets to actually exist instead of guessing a fixed
    // delay. Measured here: the Bluetooth sink came back ~6 s after the
    // restart, so a flat two-second sleep left the panel rebuilding its
    // lists while the rear target was still missing.
    "have=\"\"",
    "i=0",
    "while [ \"$i\" -lt 30 ]; do",
    "  i=$((i+1))",
    "  command -v pactl >/dev/null 2>&1 || break",
    "  have=\"$(pactl list short sinks 2>/dev/null | awk '{print $2}')\"",
    "  printf '%s\\n' \"$have\" | grep -qxF \"$1\" || { sleep 0.5; continue; }",
    "  printf '%s\\n' \"$have\" | grep -qxF \"$2\" || { sleep 0.5; continue; }",
    "  break",
    "done",
    "printf '%s\\n' \"$have\" | grep -qxF \"$2\" || \\",
    "  echo \"warning: 目标设备 $2 未出现，蓝牙可能未连接\" >&2"
  ].join("\n")
  return ["sh", "-c", script, "surround-apply", mainSink, btSink, delay.toFixed(3), subSink, centerSinkName]
}

function surroundRemoveArgs() {
  var script = [
    "set -eu",
    "conf=\"$HOME/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf\"",
    "marker=\"# managed-by: huang.audioplus\"",
    "tmpd=\"$(mktemp -d)\"",
    "trap 'rm -rf \"$tmpd\"' EXIT",
    // Only remove what this plugin created; a foreign drop-in stays untouched.
    "if [ -f \"$conf\" ]; then",
    "  if ! grep -qF \"$marker\" \"$conf\"; then",
    "    echo \"refuse: $conf 不是本插件生成的，未删除\" >&2",
    "    exit 3",
    "  fi",
    "  mv -f \"$conf\" \"$tmpd/live\"",
    "fi",
    "if [ -e \"$conf.bak\" ]; then mv -f \"$conf.bak\" \"$tmpd/bak\"; fi",
    // A backup that isn't ours is the user's original config: put it back.
    "restored_bak=0",
    "if [ -f \"$tmpd/bak\" ] && ! grep -qF \"$marker\" \"$tmpd/bak\"; then",
    "  mv -f \"$tmpd/bak\" \"$conf\"",
    "  restored_bak=1",
    "fi",
    "if ! systemctl --user restart pipewire pipewire-pulse wireplumber; then",
    // Undo both moves: the user's original comes back out of $conf and into
    // $conf.bak, an untouched backup returns where it was, then our drop-in
    // goes back to the live path. Nothing is deleted.
    "  if [ \"$restored_bak\" = 1 ]; then",
    "    mv -f \"$conf\" \"$conf.bak\"",
    "  elif [ -f \"$tmpd/bak\" ]; then",
    "    mv -f \"$tmpd/bak\" \"$conf.bak\"",
    "  fi",
    "  rm -f \"$conf\"",
    "  if [ -f \"$tmpd/live\" ]; then mv -f \"$tmpd/live\" \"$conf\"; fi",
    "  systemctl --user restart pipewire pipewire-pulse wireplumber >/dev/null 2>&1 || true",
    "  echo \"restart failed, the drop-in and its backup are back in place\" >&2",
    "  exit 4",
    "fi",
    // Same waiting problem as the apply path, but the target is whatever the
    // removed drop-in streamed to: only wait for a Bluetooth sink when that
    // config actually used one, otherwise this would idle on every disable.
    "have=\"\"",
    "if command -v pactl >/dev/null 2>&1 && [ -f \"$tmpd/live\" ] \\",
    "   && grep -qF 'bluez_output' \"$tmpd/live\"; then",
    "  i=0",
    "  while [ \"$i\" -lt 30 ]; do",
    "    i=$((i+1))",
    "    have=\"$(pactl list short sinks 2>/dev/null | awk '{print $2}')\"",
    "    printf '%s\\n' \"$have\" | grep -q '^bluez_output' && break",
    "    sleep 0.5",
    "  done",
    "  printf '%s\\n' \"$have\" | grep -q '^bluez_output' \\",
    "    || echo \"warning: 蓝牙输出设备未出现\" >&2",
    "fi"
  ].join("\n")
  return ["sh", "-c", script, "surround-remove"]
}
