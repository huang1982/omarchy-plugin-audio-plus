import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Shows its content in the panel or, detached, in a window of its own that
// stays open beside other apps. The content item itself moves between the
// two, so its state (graph layout, pw-top counters) carries over.
Item {
  id: root

  required property string title
  property string fontFamily: Style.font.family
  property color foreground: Commons.Color.popups.text
  property bool detached: false
  default property alias content: host.data
  // Room the detach button takes in the content's top-right corner.
  readonly property real detachButtonReserve: detachButton.visible ? detachButton.width + Style.space(6) : 0

  // The window closes like any other (the compositor's close keybind or
  // Esc), which docks the content back.
  onDetachedChanged: window.visible = root.detached

  Item {
    id: host
    parent: root.detached ? window.contentItem : root
    anchors.fill: parent
    anchors.margins: root.detached ? Style.space(14) : 0

    Button {
      id: detachButton
      anchors.top: parent.top
      anchors.right: parent.right
      z: 1
      visible: !root.detached
      bordered: true
      iconText: "󰏌"
      iconSize: Style.font.subtitle
      foreground: root.foreground
      fontFamily: root.fontFamily
      onClicked: root.detached = true

      PanelToolTip {
        visible: detachButton.hot
        text: "在单独窗口中打开"
        fontFamily: root.fontFamily
      }
    }
  }

  Text {
    anchors.centerIn: parent
    visible: root.detached
    text: "正在单独窗口中显示。"
    color: Qt.darker(root.foreground, 1.4)
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
  }

  FloatingWindow {
    id: window
    // Quickshell windows start shown; this one only opens on detach.
    visible: false
    title: root.title
    color: Commons.Color.popups.background
    implicitWidth: 1100
    implicitHeight: 760
    onVisibleChanged: root.detached = visible

    Item {
      anchors.fill: parent
      focus: true
      Keys.onEscapePressed: root.detached = false
    }
  }
}
