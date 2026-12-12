// Stereo port pairs, as Patchance draws them: a node's left/right ports
// share one bigger handle, and dragging it links both channels at once.

// Left channel -> its right partner, for pairs PipeWire names explicitly.
var CHANNEL_PARTNERS = { FL: "FR", RL: "RR", SL: "SR", FLC: "FRC", L: "R", LEFT: "RIGHT" }

// audio.channel, else the port name's last word (JACK-style "out_L", "out_1").
function channelOf(port) {
  if (port.channel) return String(port.channel).toUpperCase()
  var match = /[_\s.:-]([A-Za-z0-9]+)$/.exec(port.name || "")
  return match ? match[1].toUpperCase() : ""
}

// A channel read off the names only pairs ports whose names match up to
// it; PipeWire's audio.channel needs no such check.
function sameNameStem(left, right) {
  if (left.channel && right.channel) return true
  var stem = function(port) { return (port.name || "").replace(/[_\s.:-][A-Za-z0-9]+$/, "") }
  return stem(left) === stem(right)
}

// Channel a left port pairs with, or "" if it isn't a left channel. AUX
// channels are 0-based (AUX0+AUX1); numbered JACK ports 1-based (1+2).
function rightPartnerOf(channel) {
  if (CHANNEL_PARTNERS[channel]) return CHANNEL_PARTNERS[channel]
  var aux = /^AUX(\d+)$/.exec(channel)
  if (aux) return parseInt(aux[1]) % 2 === 0 ? "AUX" + (parseInt(aux[1]) + 1) : ""
  if (/^\d+$/.test(channel)) return parseInt(channel) % 2 === 1 ? String(parseInt(channel) + 1) : ""
  return ""
}

function canPair(left, right) {
  return left.direction === right.direction
    && left.nodeId === right.nodeId
    && left.group === right.group
    && left.audio !== false && right.audio !== false
    && sameNameStem(left, right)
    && rightPartnerOf(channelOf(left)) === channelOf(right)
}

// Splits ports into display groups, [left, right] for a pair or [port]
// otherwise, in the ports' order. A right port moves up beside its left one.
function groupPorts(ports) {
  var groups = []
  var paired = {}
  for (var i = 0; i < ports.length; i++) {
    if (paired[i]) continue
    var group = [ports[i]]
    for (var j = i + 1; j < ports.length; j++) {
      if (paired[j] || !canPair(ports[i], ports[j])) continue
      group.push(ports[j])
      paired[j] = true
      break
    }
    groups.push(group)
  }
  return groups
}

// [output, input] port pairs that link two groups: channel by channel when
// both are the same size, else the smaller (mono) side fans out to all.
function linkPairs(outputs, inputs) {
  var pairs = []
  if (outputs.length === inputs.length) {
    for (var i = 0; i < outputs.length; i++) pairs.push([outputs[i], inputs[i]])
    return pairs
  }
  for (var o = 0; o < outputs.length; o++) {
    for (var n = 0; n < inputs.length; n++) pairs.push([outputs[o], inputs[n]])
  }
  return pairs
}
