.pragma library

// Commands waiting for one Process. A command queued with a key replaces
// that key's waiting one but keeps its place in line (a slider drag only
// needs its newest value); keyless commands all run, in order.

function newQueue() {
  return { order: [], byKey: {}, nextId: 0 }
}

function enqueue(queue, argv, key) {
  var k = key === undefined ? "#" + (queue.nextId++) : "=" + key
  if (queue.byKey[k] === undefined) queue.order.push(k)
  queue.byKey[k] = argv
}

// The next command to run, or null when none is waiting.
function take(queue) {
  if (queue.order.length === 0) return null
  var k = queue.order.shift()
  var argv = queue.byKey[k]
  delete queue.byKey[k]
  return argv
}

function size(queue) {
  return queue.order.length
}
