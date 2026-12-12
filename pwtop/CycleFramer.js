.pragma library

// Splits `pw-top -b` output into cycles, each starting with the header
// line. pw-top writes cycles faster than the view renders them (its first
// ones come in a burst), so only the newest complete one is kept.

var HEADER_PATTERN = /^S\s+ID/

function newFramer() {
  return { current: [], latest: [], hasNew: false }
}

function push(framer, line) {
  if (HEADER_PATTERN.test(line)) {
    if (framer.current.length > 0) {
      framer.latest = framer.current
      framer.hasNew = true
    }
    framer.current = [line]
  } else {
    framer.current.push(line)
  }
}

// The newest complete cycle not taken yet, or null.
function takeLatest(framer) {
  if (!framer.hasNew) return null
  framer.hasNew = false
  return framer.latest
}

function reset(framer) {
  framer.current = []
  framer.latest = []
  framer.hasNew = false
}
