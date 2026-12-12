// Parses `pw-profiler -J` output into per-driver graphs and keeps an xrun
// ledger across samples.

// One entry per driver graph. Each cycle is an "info" record (cpu_load0/1/2
// = fast/medium/slow averages of processing time / cycle period), then its
// "clock", "driver" and "follower" records. Returns {byId: {driverId: {id,
// name, fast, medium, slow, rate, quantum, members: [nodeId], nodes:
// [{key, xruns}]}}, max} with max = highest medium load, or null.
function parseProfiler(jsonText) {
  var records
  try {
    records = JSON.parse(jsonText)
  } catch (e) {
    return null
  }
  if (!Array.isArray(records)) return null

  var byId = {}
  var info = null
  var clock = null
  var graph = null
  for (var i = 0; i < records.length; i++) {
    var rec = records[i]
    if (!rec || !rec.type) continue
    if (rec.type === "info") {
      info = rec
      graph = null
    } else if (rec.type === "clock") {
      clock = rec
    } else if (rec.type === "driver" && info) {
      graph = {
        id: rec.id, name: rec.name,
        fast: info.cpu_load0, medium: info.cpu_load1, slow: info.cpu_load2,
        rate: clock ? parseRate(clock.rate) : 0,
        quantum: clock ? clock.duration : 0,
        members: [],
        nodes: [nodeEntry(rec)]
      }
      byId[rec.id] = graph
      info = null
    } else if (rec.type === "follower" && graph && !isOwnProbe(rec)) {
      graph.members.push(rec.id)
      graph.nodes.push(nodeEntry(rec))
    }
  }
  var max = 0
  for (var id in byId) max = Math.max(max, byId[id].medium)
  return { byId: byId, max: max }
}

// The panel's own level meters: their start-up xruns and their count are
// the panel measuring itself, not the audio setup.
function isOwnProbe(rec) {
  return rec.name === "quickshell"
}

// Node ids get reused by pipewire, so the name is part of the identity.
function nodeEntry(rec) {
  return { key: rec.id + "|" + rec.name, xruns: rec.xrun_count || 0 }
}

// Clock rates come as "1/48000".
function parseRate(text) {
  var parts = String(text || "").split("/")
  return parts.length === 2 ? parseInt(parts[1]) || 0 : 0
}

// The graph a node runs in, as its driver or a follower; null if idle.
function graphFor(byId, nodeId) {
  for (var id in byId) {
    var graph = byId[id]
    if (graph.id === nodeId || graph.members.indexOf(nodeId) !== -1) return graph
  }
  return null
}

// The default output's graph, else the one with the most nodes.
function mainGraph(byId, sinkId) {
  var found = graphFor(byId, sinkId)
  if (found) return found
  var best = null
  for (var id in byId) {
    if (!best || byId[id].nodes.length > best.nodes.length) best = byId[id]
  }
  return best
}

function nodeCount(byId) {
  var total = 0
  for (var id in byId) total += byId[id].nodes.length
  return total
}

// Xrun counts are cumulative per node. The ledger keeps each node's last
// count, even while it's idle and missing from samples, so the total never
// drops; a count going down means the node was recreated, and its old count
// is retired. `baseline` holds counts at the last reset.
function newXrunLedger() {
  return { counts: {}, baseline: {}, retired: 0 }
}

function recordXruns(ledger, byId) {
  for (var id in byId) {
    var nodes = byId[id].nodes
    for (var i = 0; i < nodes.length; i++) {
      var key = nodes[i].key
      var prev = ledger.counts[key]
      if (prev !== undefined && nodes[i].xruns < prev) {
        ledger.retired += prev - (ledger.baseline[key] || 0)
        delete ledger.baseline[key]
      } else if (prev === undefined && nodes[i].xruns < (ledger.baseline[key] || 0)) {
        // A baseline loaded from disk that PipeWire has since reset past.
        delete ledger.baseline[key]
      }
      ledger.counts[key] = nodes[i].xruns
    }
  }
}

// The baseline saved at the last reset, so a shell restart keeps it.
function loadBaseline(text) {
  try {
    var parsed = JSON.parse(text)
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return {}
    var baseline = {}
    for (var key in parsed)
      if (typeof parsed[key] === "number") baseline[key] = parsed[key]
    return baseline
  } catch (e) {
    return {}
  }
}

function restoreBaseline(ledger, text) {
  ledger.baseline = loadBaseline(text)
  ledger.retired = 0
}

function serializeBaseline(ledger) {
  return JSON.stringify(ledger.baseline)
}

function resetXruns(ledger) {
  ledger.baseline = Object.assign({}, ledger.counts)
  ledger.retired = 0
}

function nodeXruns(ledger, key) {
  return (ledger.counts[key] || 0) - (ledger.baseline[key] || 0)
}

function totalXruns(ledger) {
  var total = ledger.retired
  for (var key in ledger.counts) total += nodeXruns(ledger, key)
  return total
}

function graphXruns(ledger, graph) {
  var total = 0
  for (var i = 0; i < graph.nodes.length; i++) total += nodeXruns(ledger, graph.nodes[i].key)
  return total
}

function formatLoad(load) {
  return (load * 100).toFixed(1) + "%"
}

function formatSampleRate(rate) {
  return rate > 0 ? (rate / 1000) + " kHz" : "--"
}

function formatLatency(quantum, rate) {
  return rate > 0 ? (quantum / rate * 1000).toFixed(1) + " ms" : "--"
}
