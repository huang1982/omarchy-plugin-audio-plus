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
