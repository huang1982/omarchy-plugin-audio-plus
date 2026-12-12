import QtQuick
import QtTest
import "../graph/PortColors.js" as PortColors

TestCase {
  name: "PortColors"

  function test_forDirection() {
    compare(PortColors.forDirection("output"), "#4caf50")
    compare(PortColors.forDirection("input"), "#4a90e2")
    compare(PortColors.forDirection(""), "#4a90e2")
  }
}
