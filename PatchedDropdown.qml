import QtQuick
import QtQuick.Controls
import qs.Ui
import qs.Commons

// The shell's Dropdown with two upstream bugs patched; drop once fixed there.
// - omacom/omarchy#7476: popup height ignores its own padding, so it scrolls.
// - omacom/omarchy#6725: pressing the trigger closes the popup before the
//   click handler toggles it, so it reopens. Close only on presses outside
//   the trigger (the popup's parent) instead.
Dropdown {
  id: root

  // Same 8-row cap as the shell's Dropdown.
  readonly property real maxListHeight: root.popupRowHeight * 8 + 7 * Style.spacing.labelGap

  function findPopup(obj) {
    if (!obj) return null
    if (obj instanceof Popup) return obj
    var kids = obj.data || []
    for (var i = 0; i < kids.length; i++) {
      var found = root.findPopup(kids[i])
      if (found) return found
    }
    return null
  }

  Component.onCompleted: {
    var popup = root.findPopup(root)
    if (!popup || !popup.contentItem) return
    popup.implicitHeight = Qt.binding(function() {
      return Math.min(popup.contentItem.contentHeight, root.maxListHeight)
        + popup.topPadding + popup.bottomPadding
    })
    popup.closePolicy = Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
  }
}
