import QtQuick
import qs.Commons
import qs.Ui

// Mouse handling shared by PortHandle and PortGroupHandle: a left press
// starts a connect drag, right-click opens the port menu, hover shows a
// tooltip. The press is mapped through `canvasRoot` (canvas coordinates)
// and then let through, so GraphView's pan area owns the rest of the drag.
MouseArea {
  id: root

  required property Item canvasRoot
  property string tooltipText: ""
  property string fontFamily: Style.font.family

  signal pressedAt(real canvasX, real canvasY)
  signal contextMenuAt(real menuX, real menuY)

  hoverEnabled: true
  acceptedButtons: Qt.LeftButton | Qt.RightButton

  onPressed: function(mouse) {
    if (mouse.button !== Qt.LeftButton) return
    var pt = mapToItem(root.canvasRoot, mouse.x, mouse.y)
    root.pressedAt(pt.x, pt.y)
    mouse.accepted = false
  }
  onClicked: function(mouse) {
    if (mouse.button !== Qt.RightButton) return
    // The menu lives in canvasRoot's parent, outside the pan/zoom transform.
    var pt = mapToItem(root.canvasRoot.parent, mouse.x, mouse.y)
    root.contextMenuAt(pt.x, pt.y)
  }

  PanelToolTip {
    visible: root.containsMouse && root.tooltipText !== ""
    text: root.tooltipText
    fontFamily: root.fontFamily
  }
}
