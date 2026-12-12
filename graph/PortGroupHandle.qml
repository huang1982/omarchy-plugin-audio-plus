import QtQuick
import qs.Commons
import "GeometryUtils.js" as GeometryUtils

// The solid pill a stereo pair's two dots sit on. Dragging it anywhere
// off the dots takes both channels at once, and a drop on it links both.
Item {
  id: root

  required property var ports        // [left, right], from PortGroups.groupPorts()
  required property string direction // "input" | "output"
  required property Item canvasRoot
  required property var groupHandles // first port serial -> Item registry owned by GraphView
  property string fontFamily: Style.font.family
  // Set by NodeItem from GraphView's connect-drag state.
  property bool isSource: false
  property bool targeted: false
  property bool showTooltip: true
  // True while the pointer is on one of the pair's dots. The pill's area
  // sits under them, and a MouseArea marks itself hovered on any press it
  // receives, even one it lets through, with no hover-leave afterwards; so
  // it stays out of the way while a dot has the pointer.
  property bool dotHovered: false
  readonly property bool hovered: area.containsMouse

  readonly property var portSerials: root.ports.map(function(p) { return p.serial })
  readonly property int registryKey: root.portSerials[0]

  signal pressedAt(var serials, string direction, real canvasX, real canvasY)
  signal contextMenuAt(var serials, string direction, real menuX, real menuY)

  Component.onCompleted: groupHandles[registryKey] = root
  Component.onDestruction: if (groupHandles[registryKey] === root) delete groupHandles[registryKey]

  // Distance from a canvas point to the pill; 0 anywhere on it.
  function canvasDistance(cx, cy) {
    var topLeft = mapToItem(root.canvasRoot, 0, 0)
    var bottomRight = mapToItem(root.canvasRoot, width, height)
    return GeometryUtils.distanceToRect(cx, cy, topLeft.x, topLeft.y, bottomRight.x, bottomRight.y)
  }

  HandleSurface {
    anchors.fill: parent
    direction: root.direction
    pill: true
    emphasized: root.hovered || root.isSource
    targeted: root.targeted
  }

  // Under the dots, whose own areas win where they overlap.
  ConnectArea {
    id: area
    anchors.fill: parent
    enabled: !root.dotHovered
    canvasRoot: root.canvasRoot
    fontFamily: root.fontFamily
    tooltipText: root.showTooltip
      ? root.ports.map(function(p) { return p.name }).join(" + ") + " · drag to connect both"
      : ""
    onPressedAt: function(cx, cy) { root.pressedAt(root.portSerials, root.direction, cx, cy) }
    onContextMenuAt: function(mx, my) { root.contextMenuAt(root.portSerials, root.direction, mx, my) }
  }
}
