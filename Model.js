// Reads isSink rather than node.properties: properties are invalid until
// bound, and reading them while capture streams appear has crashed
// Quickshell's Pipewire service. Playback streams are sink-flagged.
function isPlaybackStream(node) {
  if (!node || !node.isStream) return false
  return node.isSink === true
}

function isRecordingStream(node) {
  if (!node || !node.isStream) return false
  return node.isSink !== true
}

// Quickshell's own peak-monitor stream and the speaker-tuning DSP's stream
// both surface as ordinary nodes but aren't apps a user would recognize.
function isInternalStreamName(name) {
  var n = String(name || "")
  return n === "quickshell" || n.indexOf("omarchy_speaker_tuning") === 0
}

function isEventRoleStream(node) {
  var p = nodeProps(node)
  var restoreId = String(p["module-stream-restore.id"] || "")
  return restoreId.indexOf("sink-input-by-media-role:") === 0
    || restoreId.indexOf("source-output-by-media-role:") === 0
}

function nodeSerial(node) {
  var p = nodeProps(node)
  var serial = p["object.serial"]
  return serial === undefined || serial === null ? "" : String(serial)
}

// pactl's JSON output, or [] when it isn't a JSON array.
function parseJsonArray(raw) {
  try {
    var parsed = JSON.parse(raw)
    return Array.isArray(parsed) ? parsed : []
  } catch (e) {
    return []
  }
}

function parseStreamRouting(raw, targetKey) {
  var entries = parseJsonArray(raw)
  var map = {}
  for (var i = 0; i < entries.length; i++) {
    var entry = entries[i]
    if (!entry || entry.index === undefined) continue
    var target = entry[targetKey]
    if (target === undefined || target === null) continue
    map[String(entry.index)] = String(target)
  }
  return map
}

function parseStreamClientMap(raw) {
  var entries = parseJsonArray(raw)
  var map = {}
  for (var i = 0; i < entries.length; i++) {
    var entry = entries[i]
    if (!entry || entry.index === undefined) continue
    map[String(entry.index)] = entry.client !== undefined && entry.client !== null
  }
  return map
}

var STREAM_SHOW_MODES = ["apps", "all", "virtual"]

function normalizeStreamShowMode(mode) {
  return STREAM_SHOW_MODES.indexOf(mode) !== -1 ? mode : "apps"
}

function cycleStreamShowMode(mode, direction) {
  var idx = STREAM_SHOW_MODES.indexOf(mode)
  if (idx === -1) idx = 0
  idx = (idx + direction + STREAM_SHOW_MODES.length) % STREAM_SHOW_MODES.length
  return STREAM_SHOW_MODES[idx]
}

function streamShowModeLabel(mode) {
  if (mode === "all") return "全部"
  if (mode === "virtual") return "虚拟"
  return "应用"
}

function parseStreamFilterConfig(raw) {
  try {
    var obj = JSON.parse(raw)
    return {
      playback: normalizeStreamShowMode(obj && obj.playback),
      recording: normalizeStreamShowMode(obj && obj.recording)
    }
  } catch (e) {
    return { playback: "apps", recording: "apps" }
  }
}

function serializeStreamFilterConfig(playback, recording) {
  return JSON.stringify({ playback: playback, recording: recording })
}

function isAudioSource(node) {
  if (!node) return false
  if (node.audio) return true

  return String(node.type || "").indexOf("Source") !== -1
}

// PipeWire destroys a node's object when the node goes away, so a list kept
// from an earlier frame still holds the dead pointer. Handing one to a
// Repeater crashes Quickshell inside Qt's model code (a null deref while
// QQmlDelegateModel::variantValue fills in the delegate), which is how the
// shell died on 2026-12-12 after WirePlumber dropped the surround loopbacks.
function isLiveNode(node, nodes) {
  if (!node || !nodes) return false
  for (var i = 0; i < nodes.length; i++) {
    if (nodes[i] === node) return true
  }
  return false
}

// A copy that no Repeater model can outlive: with the live `nodes` list,
// everything that has since been destroyed is dropped.
function listSnapshot(list, nodes) {
  if (!list || !list.slice) return []
  if (!nodes) return list.slice()

  var copy = []
  var dropped = 0
  for (var i = 0; i < list.length; i++) {
    if (isLiveNode(list[i], nodes)) copy.push(list[i])
    else dropped++
  }

  return copy
}

function parseSinkAvailability(raw) {
  var next = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (!line) continue
    var parts = line.split("\t")
    if (parts.length >= 2) next[parts[0]] = parts[1] !== "0"
  }
  return next
}

function friendlyDeviceLabel(text) {
  var label = String(text || "").trim()
  label = label.replace(/^sof-soundwire\s+/i, "")
  label = label.replace(/^built-?in audio\s+/i, "")
  label = label.replace(/\s+Output$/i, "")
  label = label.replace(/\s+Input$/i, "")
  label = label.replace(/\bMicrophones\b/g, "麦克风")
  return label
}

function nodeProps(node) {
  return node && node.ready && node.properties ? node.properties : {}
}

function nodeLabel(node) {
  if (!node) return "未知"
  var p = nodeProps(node)
  var nickname = friendlyDeviceLabel(node.nickname || node.nick || p["node.nick"] || p["device.profile.description"] || "")
  if (nickname) return nickname
  return friendlyDeviceLabel(node.description || p["node.description"] || node.name || "Unknown")
}

// Lowercased name/description/nickname + extra props, for keyword sniffing.
function nodeTextBlob(node, extraPropKeys) {
  var p = nodeProps(node)
  var parts = [node.name, node.description, node.nickname]
  for (var i = 0; i < extraPropKeys.length; i++) parts.push(p[extraPropKeys[i]] || "")
  return String(parts.join(" ")).toLowerCase()
}

function isHeadphones(node) {
  if (!node) return false
  var blob = nodeTextBlob(node, [
    "device.icon-name", "device.product.name", "node.description", "node.nick"
  ])
  return blob.indexOf("headphone") !== -1
    || blob.indexOf("headset") !== -1
    || blob.indexOf("earbud") !== -1
    || blob.indexOf("earphone") !== -1
    || blob.indexOf("airpod") !== -1
}

function sinkGlyph(node) {
  if (!node) return "󰓃"
  if (isHeadphones(node)) return "󰋋"
  var blob = nodeTextBlob(node, ["device.icon-name", "device.product.name"])
  if (blob.indexOf("bluetooth") !== -1) return "󰂯"
  if (blob.indexOf("hdmi") !== -1 || blob.indexOf("display") !== -1) return "󰍹"
  return "󰓃"
}

function sourceGlyph(node) {
  if (!node) return "󰍬"
  var blob = nodeTextBlob(node, ["device.icon-name"])
  if (blob.indexOf("headset") !== -1) return "󰋋"
  if (blob.indexOf("bluetooth") !== -1) return "󰂯"
  if (blob.indexOf("webcam") !== -1 || blob.indexOf("camera") !== -1) return "󰄀"
  return "󰍬"
}

function friendlyStreamLabel(label) {
  label = String(label || "").trim()
  if (!label) return ""

  var known = {
    "spotify": "Spotify"
  }
  var normalized = label.toLowerCase()
  return known[normalized] || label
}

function streamLabelKey(label) {
  return String(label || "").trim().toLowerCase()
}

function streamLabelIsGeneric(label) {
  return streamLabelKey(label) === "audio-src"
}

function rawStreamLabel(node) {
  if (!node) return ""
  var p = nodeProps(node)
  return p["application.name"]
    || node.description
    || p["media.name"]
    || p["node.name"]
    || node.name
}

function mprisPlayerLabel(player) {
  if (!player) return ""
  return friendlyStreamLabel(player.identity || player.desktopEntry || "")
}

function mprisPlayerIsProxy(player) {
  var dbusName = String(player && player.dbusName || "").toLowerCase()
  var desktopEntry = String(player && player.desktopEntry || "").toLowerCase()
  return dbusName.indexOf("playerctld") !== -1 || desktopEntry === "playerctld"
}

function streamRepresentsMprisPlayer(streamLabel, playerLabel) {
  var streamKey = streamLabelKey(friendlyStreamLabel(streamLabel))
  var playerKey = streamLabelKey(playerLabel)
  if (!streamKey || !playerKey) return false
  return streamKey === playerKey
    || streamKey.indexOf(playerKey) !== -1
    || playerKey.indexOf(streamKey) !== -1
}

function mprisLabelsFor(players, predicate) {
  var values = Array.isArray(players) ? players : []
  var playingCandidates = []
  var candidates = []
  var playingProxyCandidates = []
  var proxyCandidates = []

  for (var i = 0; i < values.length; i++) {
    var player = values[i]
    if (!player) continue
    if (!player.isPlaying && !player.canPlay) continue

    var playerLabel = mprisPlayerLabel(player)
    if (!playerLabel || !predicate(playerLabel)) continue

    if (mprisPlayerIsProxy(player)) {
      if (player.isPlaying) playingProxyCandidates.push(playerLabel)
      proxyCandidates.push(playerLabel)
    } else {
      if (player.isPlaying) playingCandidates.push(playerLabel)
      candidates.push(playerLabel)
    }
  }

  if (playingCandidates.length === 1) return playingCandidates[0]
  if (playingCandidates.length === 0 && playingProxyCandidates.length === 1) return playingProxyCandidates[0]
  if (candidates.length === 1) return candidates[0]
  if (candidates.length === 0 && proxyCandidates.length === 1) return proxyCandidates[0]
  return ""
}

function matchingMprisStreamLabel(label, players) {
  if (streamLabelIsGeneric(label)) return ""
  return mprisLabelsFor(players, function(playerLabel) {
    return streamRepresentsMprisPlayer(label, playerLabel)
  })
}

function unmatchedMprisStreamLabel(label, players, streams) {
  if (!streamLabelIsGeneric(label)) return ""

  return mprisLabelsFor(players, function(playerLabel) {
    var values = Array.isArray(streams) ? streams : []
    for (var i = 0; i < values.length; i++) {
      var stream = values[i]
      var streamLabel = rawStreamLabel(stream)
      if (!streamLabelIsGeneric(streamLabel) && streamRepresentsMprisPlayer(streamLabel, playerLabel))
        return false
    }
    return true
  })
}

function streamLabel(node, players, streams) {
  if (!node) return "音频流"
  if (isEventRoleStream(node)) return "系统声音"
  var label = rawStreamLabel(node)
  return friendlyStreamLabel(matchingMprisStreamLabel(label, players)
    || unmatchedMprisStreamLabel(label, players, streams)
    || label) || "Stream"
}

// 第一方媒体服务的 facade 在 Omarchy 4.5+ 被限制，第三方插件改为自己挑：
// 优先正在播放的播放器，没有在播就退回第一个播放器（暂停时高亮仍然对得上）。
function activeMprisPlayer(players) {
  if (!players) return null
  var fallback = null
  for (var i = 0; i < players.length; i++) {
    var player = players[i]
    if (!player) continue
    if (player.isPlaying) return player
    if (!fallback && player.canPlay) fallback = player
  }
  return fallback
}

function streamRepresentsPlayer(node, player, players, streams) {
  if (!node || !player) return false
  var playerLabel = mprisPlayerLabel(player)
  if (!playerLabel) return false

  var label = rawStreamLabel(node)
  if (!streamLabelIsGeneric(label)) return streamRepresentsMprisPlayer(label, playerLabel)
  return streamRepresentsMprisPlayer(streamLabel(node, players, streams), playerLabel)
}

// Same cues as sinkGlyph/sourceGlyph, read from the card's own properties;
// anything unrecognized gets a generic sound-card glyph.
function cardGlyph(props) {
  var blob = [
    props["device.icon_name"], props["device.form_factor"], props["device.bus"],
    props["device.description"], props["device.product.name"]
  ].join(" ").toLowerCase()
  if (blob.indexOf("headset") !== -1 || blob.indexOf("headphone") !== -1) return "󰋋"
  if (blob.indexOf("bluetooth") !== -1) return "󰂯"
  if (blob.indexOf("hdmi") !== -1 || blob.indexOf("display") !== -1) return "󰍹"
  return "󰢮"
}

// Parses `pactl -f json list cards` for the Configuration tab: one entry
// per sound card with its selectable profiles. Profiles reported as
// unavailable (e.g. a port with nothing plugged in) are dropped.
function parseCards(raw) {
  var cards = parseJsonArray(raw)
  var result = []
  for (var i = 0; i < cards.length; i++) {
    var card = cards[i]
    if (!card || !card.name) continue

    var props = card.properties || {}
    var label = friendlyDeviceLabel(props["device.description"] || props["device.nick"] || card.name)

    var profiles = []
    var profileMap = card.profiles || {}
    for (var key in profileMap) {
      var profile = profileMap[key]
      if (!profile || profile.available === false) continue
      profiles.push({ name: key, label: profile.description || key })
    }

    result.push({
      name: card.name,
      label: label,
      glyph: cardGlyph(props),
      activeProfile: card.active_profile || "",
      profiles: profiles
    })
  }
  return result
}

// --- 4.0 wireless surround device filtering ---

function isBluetoothSink(node) {
  if (!node) return false
  var name = String(node.name || "")
  if (name.indexOf("bluez_output.") === 0) return true

  var blob = nodeTextBlob(node, [
    "device.icon-name", "device.bus", "device.product.name",
    "node.description", "node.nick"
  ])
  return blob.indexOf("bluetooth") !== -1 || blob.indexOf("bluez") !== -1
}

function isUsbSink(node) {
  if (!node) return false
  var name = String(node.name || "")
  if (name.indexOf("alsa_output.usb-") === 0) return true

  var blob = nodeTextBlob(node, [
    "device.bus", "device.product.name", "node.description"
  ])
  return blob.indexOf("usb") !== -1
}

function isVirtualSurroundSink(node) {
  return !!node && String(node.name || "") === "virtual_4.0_sink"
}

// The front output: physical USB/ALSA sinks, never Bluetooth or our virtual sink.
function surroundMainSinkChoices(nodes) {
  var list = Array.isArray(nodes) ? nodes : []
  return list.filter(function(node) {
    if (!node || !node.audio) return false
    if (isVirtualSurroundSink(node)) return false
    if (isBluetoothSink(node)) return false
    return isUsbSink(node) || String(node.name || "").indexOf("alsa_output.") === 0
  })
}

// The rear output: Bluetooth sinks only.
function surroundBluetoothSinkChoices(nodes) {
  var list = Array.isArray(nodes) ? nodes : []
  return list.filter(function(node) {
    return !!node && !!node.audio && isBluetoothSink(node)
  })
}

// Optional center/subwoofer device: a physical non-Bluetooth sink, not the
// one already used for the front channels.
function surroundExtraSinkChoices(nodes, excludeName) {
  return surroundMainSinkChoices(nodes).filter(function(node) {
    return String(node.name || "") !== String(excludeName || "")
  })
}

