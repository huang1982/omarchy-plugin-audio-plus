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
  return lines.join("\n")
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
    "mkdir -p \"$(dirname \"$conf\")\"",
    "if [ -f \"$conf\" ]; then cp -f \"$conf\" \"$conf.bak\"; fi",
    "tmp=\"$(mktemp)\"",
    "cat > \"$tmp\" <<EOF",
    surroundConfigText(center, bass),
    "EOF",
    "mv -f \"$tmp\" \"$conf\"",
    "systemctl --user restart pipewire pipewire-pulse wireplumber",
    "sleep 2"
  ].join("\n")
  return ["sh", "-c", script, "surround-apply", mainSink, btSink, delay.toFixed(3), subSink, centerSinkName]
}

function surroundRemoveArgs() {
  var script = [
    "set -eu",
    "conf=\"$HOME/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf\"",
    "rm -f \"$conf\" \"$conf.bak\"",
    "systemctl --user restart pipewire pipewire-pulse wireplumber",
    "sleep 2"
  ].join("\n")
  return ["sh", "-c", script, "surround-remove"]
}
