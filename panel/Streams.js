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
