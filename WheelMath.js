.pragma library

// WheelRouter's arithmetic: nudging a volume slider, scrolling the list,
// and which of them (or a dropdown) a wheel gesture sticks to.

// The slider's value after one wheel event, or null for no change. Same
// step as PanelSlider's own wheel handler.
function sliderValue(slider, angleY) {
  if (!slider.enabled || angleY === 0) return null
  var delta = angleY > 0 ? slider.step : -slider.step
  var next = Math.max(slider.minimum, Math.min(slider.maximum, slider.liveValue + delta))
  return slider.integer ? Math.round(next) : next
}

// Touchpads report pixels; mouse wheels report 120 per notch.
function scrollDelta(pixelY, angleY, notchPixels) {
  return pixelY !== 0 ? pixelY : angleY / 120 * notchPixels
}

function scrolledContentY(contentY, dy, contentHeight, viewHeight) {
  var maxY = Math.max(0, contentHeight - viewHeight)
  return Math.max(0, Math.min(maxY, contentY - dy))
}

// A gesture keeps the target it started on until the wheel goes quiet:
// the list's scroll, or the control (slider or dropdown) under the pointer.
function latch(current, overControl) {
  return current !== "" ? current : (overControl ? "control" : "scroll")
}

// What one wheel event drives: "scroll", "volume", "dropdown" or "".
function target(latched, overSlider, overDropdown) {
  if (latched === "scroll") return "scroll"
  return overSlider ? "volume" : overDropdown ? "dropdown" : ""
}
