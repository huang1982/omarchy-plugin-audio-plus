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

// A cache outlives the nodes it holds: PipeWire destroys a node's object when
// the node goes away, and the panel's Repeater model would then enumerate a
// dead pointer and crash the shell (see Model.listSnapshot).
function retainLive(list, nodes) {
  var result = []
  if (!list) return result
  for (var i = 0; i < list.length; i++) {
    if (Model.isLiveNode(list[i], nodes)) result.push(list[i])
  }
  return result
}

// The last non-empty list, so a momentary empty read doesn't flash "none
// found" — but only the nodes that still exist, never the dead ones a
// teardown left behind.
function orCached(list, cached, nodes) {
  return list.length > 0 ? list : retainLive(cached, nodes)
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
