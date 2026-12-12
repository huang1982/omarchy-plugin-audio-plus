import QtQuick
import QtTest
import "../graph/PortGroups.js" as PortGroups

TestCase {
  name: "PortGroups"

  function port(name, channel, extra) {
    return Object.assign({ name: name, channel: channel || "", direction: "output", nodeId: 1, group: "" }, extra || {})
  }

  function test_channelOf() {
    compare(PortGroups.channelOf({ channel: "fl", name: "x" }), "FL")
    compare(PortGroups.channelOf({ name: "out_L" }), "L")
    compare(PortGroups.channelOf({ name: "system:capture_1" }), "1")
    compare(PortGroups.channelOf({ name: "mono" }), "")
  }

  function test_sameNameStem() {
    verify(PortGroups.sameNameStem(port("a", "FL"), port("b", "FR")))
    verify(PortGroups.sameNameStem(port("system:capture_1"), port("system:capture_2")))
    verify(!PortGroups.sameNameStem(port("out_L"), port("in_R")))
  }

  function test_rightPartnerOf() {
    compare(PortGroups.rightPartnerOf("FL"), "FR")
    compare(PortGroups.rightPartnerOf("LEFT"), "RIGHT")
    compare(PortGroups.rightPartnerOf("AUX0"), "AUX1")
    compare(PortGroups.rightPartnerOf("AUX1"), "")
    compare(PortGroups.rightPartnerOf("1"), "2")
    compare(PortGroups.rightPartnerOf("2"), "")
    compare(PortGroups.rightPartnerOf("X"), "")
  }

  function test_canPair() {
    verify(PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR")))
    verify(!PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR", { nodeId: 2 })))
    verify(!PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR", { direction: "input" })))
    verify(!PortGroups.canPair(port("o_FL", "FL"), port("o_FR", "FR", { audio: false })))
    verify(!PortGroups.canPair(port("o_FR", "FR"), port("o_FL", "FL")))
  }

  function test_groupPorts() {
    var fl = port("o_FL", "FL"), fr = port("o_FR", "FR"), mono = port("o_MONO", "MONO")
    compare(PortGroups.groupPorts([fl, mono, fr]), [[fl, fr], [mono]])
    compare(PortGroups.groupPorts([]), [])
  }

  function test_linkPairs() {
    compare(PortGroups.linkPairs(["a", "b"], ["c", "d"]), [["a", "c"], ["b", "d"]])
    compare(PortGroups.linkPairs(["a"], ["c", "d"]), [["a", "c"], ["a", "d"]])
  }
}
