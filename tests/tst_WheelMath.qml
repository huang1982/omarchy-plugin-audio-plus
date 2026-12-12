import QtQuick
import QtTest
import "../WheelMath.js" as WheelMath

TestCase {
  name: "WheelMath"

  function slider(changes) {
    return Object.assign({ enabled: true, step: 0.05, minimum: 0, maximum: 1, liveValue: 0.98, integer: false }, changes || {})
  }

  function test_sliderValue() {
    compare(WheelMath.sliderValue(slider(), 120), 1)
    fuzzyCompare(WheelMath.sliderValue(slider(), -120), 0.93, 1e-9)
    compare(WheelMath.sliderValue(slider(), 0), null)
    compare(WheelMath.sliderValue(slider({ enabled: false }), 120), null)
    compare(WheelMath.sliderValue(slider({ step: 1, maximum: 100, liveValue: 50.4, integer: true }), 120), 51)
  }

  function test_scrollDelta() {
    compare(WheelMath.scrollDelta(12, 120, 60), 12)
    compare(WheelMath.scrollDelta(0, 240, 60), 120)
    compare(WheelMath.scrollDelta(0, -120, 60), -60)
  }

  function test_scrolledContentY() {
    compare(WheelMath.scrolledContentY(100, 30, 500, 200), 70)
    compare(WheelMath.scrolledContentY(10, 30, 500, 200), 0)
    compare(WheelMath.scrolledContentY(290, -30, 500, 200), 300)
    compare(WheelMath.scrolledContentY(0, -30, 100, 200), 0)
  }

  function test_latch() {
    compare(WheelMath.latch("", true), "control")
    compare(WheelMath.latch("", false), "scroll")
    compare(WheelMath.latch("scroll", true), "scroll")
    compare(WheelMath.latch("control", false), "control")
  }

  function test_target() {
    // A scroll-latched gesture keeps scrolling, whatever it passes over.
    compare(WheelMath.target("scroll", true, false), "scroll")
    compare(WheelMath.target("scroll", false, true), "scroll")
    // A control-latched gesture drives the control under the pointer.
    compare(WheelMath.target("control", true, false), "volume")
    compare(WheelMath.target("control", false, true), "dropdown")
    compare(WheelMath.target("control", false, false), "")
  }
}
