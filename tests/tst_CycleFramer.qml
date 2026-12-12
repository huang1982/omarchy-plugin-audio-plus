import QtQuick
import QtTest
import "../pwtop/CycleFramer.js" as CycleFramer
import "fixtures/Captures.js" as Captures

TestCase {
  name: "CycleFramer"

  readonly property string header: "S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME"

  function test_keepsLatestCompleteCycle() {
    var f = CycleFramer.newFramer()
    CycleFramer.push(f, header)
    CycleFramer.push(f, "row1")
    compare(CycleFramer.takeLatest(f), null)
    CycleFramer.push(f, "row2")
    CycleFramer.push(f, header)
    CycleFramer.push(f, "row3")
    compare(CycleFramer.takeLatest(f), [header, "row1", "row2"])
    compare(CycleFramer.takeLatest(f), null)
    CycleFramer.push(f, header)
    compare(CycleFramer.takeLatest(f), [header, "row3"])
  }

  function test_reset() {
    var f = CycleFramer.newFramer()
    CycleFramer.push(f, header)
    CycleFramer.push(f, "row1")
    CycleFramer.push(f, header)
    CycleFramer.reset(f)
    compare(CycleFramer.takeLatest(f), null)
    compare(f, { current: [], latest: [], hasNew: false })
  }

  function test_headerPattern() {
    verify(CycleFramer.HEADER_PATTERN.test(header))
    verify(!CycleFramer.HEADER_PATTERN.test("R   30   1024"))
  }

  function test_realCapture() {
    var f = CycleFramer.newFramer()
    var lines = Captures.pwTopBatch.split("\n")
    for (var i = 0; i < lines.length; i++) CycleFramer.push(f, lines[i])
    var cycle = CycleFramer.takeLatest(f)
    verify(cycle !== null)
    verify(CycleFramer.HEADER_PATTERN.test(cycle[0]))
  }
}
