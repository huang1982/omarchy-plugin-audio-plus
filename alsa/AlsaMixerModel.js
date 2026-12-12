.pragma library

// Quickshell has no ALSA bindings, so the mixer reads `amixer -M scontents`
// and writes with `amixer sset`. -M is alsamixer's perceptual scale: 50%
// sounds like half instead of sitting near the bottom of the dB range.

// /proc/asound/cards, two lines per card:
//  1 [USB44          ]: USB-Audio - USB Audio 4x4
//                       Generic USB Audio 4x4 at usb-0000:00:00.0-1, high speed
function parseCards(text) {
  var cards = []
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^\s*(\d+)\s+\[([^\]]*)\]:\s*(.*)$/.exec(lines[i])
    if (!m) continue
    var desc = m[3]
    var dash = desc.indexOf(" - ")
    var next = i + 1 < lines.length ? lines[i + 1].trim() : ""
    cards.push({
      index: parseInt(m[1], 10),
      id: m[2].trim(),
      name: dash >= 0 ? desc.slice(dash + 3).trim() : desc.trim(),
      longName: next
    })
  }
  return cards
}

// Card to show first: the remembered one if still present, else the first
// real device (the Loopback module rarely has anything worth mixing).
function pickCard(cards, preferredId) {
  if (cards.length === 0) return ""
  for (var i = 0; i < cards.length; i++)
    if (cards[i].id === preferredId) return preferredId
  for (var j = 0; j < cards.length; j++)
    if (cards[j].id !== "Loopback") return cards[j].id
  return cards[0].id
}

function cardById(cards, id) {
  for (var i = 0; i < cards.length; i++)
    if (cards[i].id === id) return cards[i]
  return null
}

function newDirection() {
  return { percent: -1, db: "", on: null, channels: 0 }
}

// Folds one channel's reading into a direction. The fader shows the loudest
// channel, and the switch reads on while any channel is on.
function addReading(dir, percent, db, sw) {
  dir.channels++
  if (percent !== undefined && percent !== "") {
    var p = parseInt(percent, 10)
    if (p > dir.percent) { dir.percent = p; dir.db = db || "" }
  }
  if (sw !== undefined && sw !== "") dir.on = dir.on === true || sw === "on"
}

// Channel lines look like
//   Front Left: Playback 127 [100%] [0.00dB] [on]
//   Mono: Capture 109 [50%] [-18.00dB] [on]
//   Mono: Playback [off]                      (switch-only)
//   Front Left: Playback 0 [0%] [off] Capture 0 [0%] [on]
//   Mono: 63 [100%] [0.00dB] [on]             (generic "volume" control)
var readingPattern = /(Playback|Capture)(?:\s+(-?\d+))?(?:\s+\[(\d+)%\])?(?:\s+\[([^\]]*dB|-inf)\])?(?:\s+\[(on|off)\])?/g
var genericPattern = /^[^:]+:\s+(-?\d+)\s+\[(\d+)%\](?:\s+\[([^\]]*dB|-inf)\])?(?:\s+\[(on|off)\])?/
var metaPrefixes = ["Capabilities:", "Playback channels:", "Capture channels:", "Limits:", "Items:"]

function isMetaLine(line) {
  for (var i = 0; i < metaPrefixes.length; i++)
    if (line.indexOf(metaPrefixes[i]) === 0) return true
  return false
}

function parseControls(text) {
  var controls = []
  var current = null
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var raw = lines[i]
    var header = /^Simple mixer control '(.*)',(\d+)\s*$/.exec(raw)
    if (header) {
      current = {
        name: header[1],
        index: parseInt(header[2], 10),
        caps: [],
        playback: newDirection(),
        capture: newDirection(),
        enumItems: [],
        enumCurrent: ""
      }
      controls.push(current)
      continue
    }
    if (!current) continue
    var line = raw.trim()
    if (line.indexOf("Capabilities:") === 0) {
      current.caps = line.slice("Capabilities:".length).trim().split(/\s+/)
      continue
    }
    if (line.indexOf("Items:") === 0) {
      current.enumItems = parseQuoted(line.slice("Items:".length))
      continue
    }
    var item = /^Item\d+:\s*'(.*)'$/.exec(line)
    if (item) {
      // Multi-channel enums repeat Item0/Item1; the first one is enough.
      if (current.enumCurrent === "") current.enumCurrent = item[1]
      continue
    }
    if (isMetaLine(line)) continue
    readChannelLine(current, line)
  }
  for (var c = 0; c < controls.length; c++) finalize(controls[c])
  return controls.filter(function(ctl) {
    return ctl.hasPlaybackVolume || ctl.hasCaptureVolume || ctl.hasPlaybackSwitch
      || ctl.hasCaptureSwitch || ctl.isEnum
  })
}

function parseQuoted(text) {
  var out = []
  var re = /'([^']*)'/g
  var m
  while ((m = re.exec(text)) !== null) out.push(m[1])
  return out
}

function readChannelLine(ctl, line) {
  var matched = false
  readingPattern.lastIndex = 0
  var m
  while ((m = readingPattern.exec(line)) !== null) {
    if (m[0] === m[1] && !m[2] && !m[5]) continue
    matched = true
    addReading(m[1] === "Capture" ? ctl.capture : ctl.playback, m[3], m[4], m[5])
  }
  if (matched) return
  var g = genericPattern.exec(line)
  if (g) addReading(ctl.playback, g[2], g[3], g[4])
}

function hasCap(ctl, names) {
  for (var i = 0; i < names.length; i++)
    if (ctl.caps.indexOf(names[i]) >= 0) return true
  return false
}

// Generic "volume"/"switch" controls have no direction; they act like
// playback ones, which is what alsamixer shows them as too.
function finalize(ctl) {
  ctl.hasPlaybackVolume = hasCap(ctl, ["pvolume", "volume"]) && ctl.playback.percent >= 0
  ctl.hasCaptureVolume = hasCap(ctl, ["cvolume"]) && ctl.capture.percent >= 0
  ctl.hasPlaybackSwitch = hasCap(ctl, ["pswitch", "switch"]) && ctl.playback.on !== null
  ctl.hasCaptureSwitch = hasCap(ctl, ["cswitch"]) && ctl.capture.on !== null
  ctl.isEnum = hasCap(ctl, ["enum", "penum", "cenum"]) && ctl.enumItems.length > 0
  ctl.key = controlSpec(ctl)
  ctl.label = ctl.index > 0 ? ctl.name + " " + (ctl.index + 1) : ctl.name
}

// amixer's control identifier: "Name,index".
function controlSpec(ctl) {
  return ctl.name + "," + ctl.index
}

function volumeArgs(cardIndex, ctl, direction, percent) {
  var p = Math.max(0, Math.min(100, Math.round(percent)))
  return ["amixer", "-q", "-M", "-c", String(cardIndex), "sset", ctl.key, p + "%", direction]
}

// "mute"/"unmute" act on playback switches, "cap"/"nocap" on capture ones.
function switchArgs(cardIndex, ctl, direction, on) {
  var word = direction === "capture" ? (on ? "cap" : "nocap") : (on ? "unmute" : "mute")
  return ["amixer", "-q", "-c", String(cardIndex), "sset", ctl.key, word]
}

function enumArgs(cardIndex, ctl, item) {
  return ["amixer", "-q", "-c", String(cardIndex), "sset", ctl.key, item]
}

function cycleEnum(ctl, step) {
  var n = ctl.enumItems.length
  if (n === 0) return ""
  var i = ctl.enumItems.indexOf(ctl.enumCurrent)
  return ctl.enumItems[((i < 0 ? 0 : i) + step + n) % n]
}

// alsactl monitor lines name the card: "node hw:2, #4 (2,0,0,PCM Playback Volume,0) VALUE".
function eventTouchesCard(line, cardIndex) {
  return String(line).indexOf("hw:" + cardIndex + ",") >= 0
}

// A row per volume direction (its switch on the row's icon), plus rows for
// a switch with no volume and for an enum.
function flattenRows(controls) {
  var rows = []
  for (var i = 0; i < controls.length; i++) {
    var ctl = controls[i]
    if (ctl.hasPlaybackVolume) rows.push({ ctl: ctl, type: "volume", direction: "playback" })
    if (ctl.hasCaptureVolume) rows.push({ ctl: ctl, type: "volume", direction: "capture" })
    if (ctl.hasPlaybackSwitch && !ctl.hasPlaybackVolume) rows.push({ ctl: ctl, type: "switch", direction: "playback" })
    if (ctl.hasCaptureSwitch && !ctl.hasCaptureVolume) rows.push({ ctl: ctl, type: "switch", direction: "capture" })
    if (ctl.isEnum) rows.push({ ctl: ctl, type: "enum", direction: "" })
  }
  return rows
}

function rowReading(row) {
  return row.direction === "capture" ? row.ctl.capture : row.ctl.playback
}

function rowHasSwitch(row) {
  return row.direction === "capture" ? row.ctl.hasCaptureSwitch : row.direction === "playback" && row.ctl.hasPlaybackSwitch
}
