import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui
import "WheelMath.js" as WheelMath

// Sends each wheel gesture over a list to one target, picked when it starts:
// the volume slider or dropdown under the pointer, or the list's scroll.
// Unaccepted wheel events never reach the controls underneath, so this drives
// them itself.
MouseArea {
  id: root

  required property ScrollView scrollView
  // Without overflow the wheel just adjusts the slider it's over.
  required property bool scrollable
  readonly property string sliderName: "volumeSlider"

  // "", "scroll" or "volume"; cleared once the wheel goes quiet.
  property string latch: ""

  visible: scrollView.visible
  z: 1
  acceptedButtons: Qt.NoButton

  function deepestItemAt(item, x, y) {
    var child = item.childAt(x, y)
    while (child) {
      var pt = item.mapToItem(child, x, y)
      item = child
      x = pt.x
      y = pt.y
      child = item.childAt(x, y)
    }
    return item
  }

  function volumeSliderAt(x, y) {
    var pt = root.mapToItem(root.scrollView, x, y)
    for (var item = deepestItemAt(root.scrollView, pt.x, pt.y); item; item = item.parent) {
      if (item.objectName === root.sliderName) return item
      if (item === root.scrollView) break
    }
    return null
  }

  // The trigger MouseArea of a Dropdown under the pointer, or null. Its wheel
  // handler is the shell's own (patched) one, so emitting it steps the value.
  function dropdownTriggerAt(x, y) {
    var pt = root.mapToItem(root.scrollView, x, y)
    var area = null
    for (var item = deepestItemAt(root.scrollView, pt.x, pt.y); item; item = item.parent) {
      if (!area && item instanceof MouseArea) area = item
      if (item instanceof Dropdown) return area
      if (item === root.scrollView) break
    }
    return null
  }

  function nudgeVolumeSlider(slider, wheel) {
    var next = WheelMath.sliderValue(slider, wheel.angleDelta.y)
    if (next === null) return
    slider.liveValue = next
    slider.moved(next)
    slider.released(next)
  }

  function scrollBy(wheel) {
    var flick = root.scrollView.contentItem
    var dy = WheelMath.scrollDelta(wheel.pixelDelta.y, wheel.angleDelta.y, Style.space(60))
    flick.contentY = WheelMath.scrolledContentY(flick.contentY, dy, flick.contentHeight, flick.height)
  }

  onWheel: function(wheel) {
    wheel.accepted = true
    var slider = volumeSliderAt(wheel.x, wheel.y)
    var trigger = slider ? null : dropdownTriggerAt(wheel.x, wheel.y)
    if (root.scrollable) {
      latch = WheelMath.latch(latch, !!slider || !!trigger)
      gestureEnd.restart()
    }

    // Without overflow the wheel just adjusts the control it's over.
    var target = WheelMath.target(root.scrollable ? latch : "control", !!slider, !!trigger)
    if (target === "scroll") scrollBy(wheel)
    else if (target === "volume") nudgeVolumeSlider(slider, wheel)
    else if (target === "dropdown") trigger.wheel(wheel)
  }

  Timer {
    id: gestureEnd
    interval: 350
    onTriggered: root.latch = ""
  }
}
