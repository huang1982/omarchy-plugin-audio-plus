import QtQuick
import qs.Commons

// A single connection point on a node. Its signals carry a one-port list,
// the same shape PortGroupHandle emits for a stereo pair.
Item {
  id: root

  required property int portSerial
  required property string portName
  required property string direction // "input" | "output"
  required property Item canvasRoot
  required property var portHandles  // serial -> Item registry owned by GraphView
  property string fontFamily: Style.font.family
  // Set by NodeItem from GraphView's connect-drag state.
  property bool isSource: false
  property bool targeted: false
  // On a stereo pair's pill.
  property bool inPill: false
  property bool showTooltip: true
  readonly property bool hovered: area.containsMouse

  signal pressedAt(var serials, string direction, real canvasX, real canvasY)
  signal contextMenuAt(var serials, string direction, real menuX, real menuY)

  width: Style.space(14)
  height: Style.space(14)

  Component.onCompleted: portHandles[portSerial] = root
  // combineNode() registers the origin's new handles before these die, so
  // only remove the entry if it is still ours.
  Component.onDestruction: if (portHandles[portSerial] === root) delete portHandles[portSerial]

  HandleSurface {
    anchors.fill: parent
    direction: root.direction
    emphasized: root.isSource || area.containsMouse
    targeted: root.targeted
    separated: root.inPill
  }

  // Tight, so a pair's pill keeps a grab area beside its dots.
  ConnectArea {
    id: area
    anchors.fill: parent
    anchors.margins: -Style.space(2)
    canvasRoot: root.canvasRoot
    fontFamily: root.fontFamily
    tooltipText: root.showTooltip ? root.portName + " · " + (root.direction === "output" ? "输出" : "输入") : ""
    onPressedAt: function(cx, cy) { root.pressedAt([root.portSerial], root.direction, cx, cy) }
    onContextMenuAt: function(mx, my) { root.contextMenuAt([root.portSerial], root.direction, mx, my) }
  }
}
