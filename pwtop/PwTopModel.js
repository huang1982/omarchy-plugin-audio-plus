// Parses `pw-top -b` output.

// Nine fields, a fixed 16-char FORMAT column, then the name ("+ " prefix
// for followers).
var ROW_PATTERN = /^(\S)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\d+) (.*)$/
var FORMAT_WIDTH = 16

function parseLine(line) {
  var m = ROW_PATTERN.exec(line)
  if (!m) return null
  var rest = m[10]
  var format = rest.substring(0, FORMAT_WIDTH).trim()
  var name = rest.substring(FORMAT_WIDTH).trim()
  var follower = name.indexOf("+ ") === 0
  if (follower) name = name.substring(2)
  return {
    state: m[1],
    id: parseInt(m[2]),
    quant: parseInt(m[3]),
    rate: parseInt(m[4]),
    wait: m[5],
    busy: m[6],
    waitQuant: m[7],
    busyQuant: m[8],
    err: parseInt(m[9]),
    format: format,
    name: name,
    follower: follower
  }
}

// pw-top's `c`: shows each row's ERR since the last clear, given the raw
// counts saved then (by node id). A count below its saved one means the id
// now belongs to a recreated node, so that entry is dropped from `baseline`.
// Returns the raw counts, to save on the next clear, and the shown total.
function applyErrBaseline(rows, baseline) {
  var raw = {}
  var total = 0
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    raw[row.id] = row.err
    var base = baseline[row.id] || 0
    if (row.err < base) { base = 0; delete baseline[row.id] }
    row.err -= base
    total += row.err
  }
  return { raw: raw, total: total }
}

function parseCycle(lines) {
  var rows = []
  for (var i = 0; i < lines.length; i++) {
    var row = parseLine(lines[i])
    if (row) rows.push(row)
  }
  return rows
}

function runningCount(rows) {
  var n = 0
  for (var i = 0; i < rows.length; i++) if (rows[i].state === "R") n++
  return n
}
