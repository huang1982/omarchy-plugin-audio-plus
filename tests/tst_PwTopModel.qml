import QtQuick
import QtTest
import "../pwtop/PwTopModel.js" as PwTopModel
import "fixtures/Captures.js" as Captures

TestCase {
  name: "PwTopModel"

  // pw-top -b's row: nine fields, a 16-char FORMAT column, then the name.
  function row(state, id, err, format, name) {
    return state + "     " + id + "   1024  48000   12.3us   45.6us   0.01   0.04      " + err + " "
      + (format + "                ").substring(0, 16) + name
  }

  function test_parseLine() {
    compare(PwTopModel.parseLine(row("R", 42, 3, "S32LE 2 48000", "+ firefox")), {
      state: "R", id: 42, quant: 1024, rate: 48000, wait: "12.3us", busy: "45.6us",
      waitQuant: "0.01", busyQuant: "0.04", err: 3, format: "S32LE 2 48000", name: "firefox", follower: true
    })
    compare(PwTopModel.parseLine(row("I", 7, 0, "", "Dummy-Driver")).follower, false)
    compare(PwTopModel.parseLine("S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME"), null)
  }

  function test_parseCycle() {
    var rows = PwTopModel.parseCycle(["S   ID  QUANT", row("R", 1, 0, "", "a"), row("I", 2, 0, "", "b")])
    compare(rows.map(function(r) { return r.id }), [1, 2])

    var real = PwTopModel.parseCycle(Captures.pwTopBatch.split("\n"))
    verify(real.length > 0)
    for (var i = 0; i < real.length; i++) {
      verify(!isNaN(real[i].id))
      verify(real[i].name.length > 0)
    }
  }

  function test_applyErrBaseline() {
    var rows = [{ id: 1, err: 5 }, { id: 2, err: 1 }]
    var baseline = { 1: 2, 2: 4 }
    var result = PwTopModel.applyErrBaseline(rows, baseline)
    compare(rows.map(function(r) { return r.err }), [3, 1])
    compare(result, { raw: { 1: 5, 2: 1 }, total: 4 })
    // Node 2's count dropped below its saved one: a recreated node.
    compare(baseline, { 1: 2 })
  }

  function test_runningCount() {
    compare(PwTopModel.runningCount([{ state: "R" }, { state: "I" }, { state: "R" }]), 2)
    compare(PwTopModel.runningCount([]), 0)
  }
}
