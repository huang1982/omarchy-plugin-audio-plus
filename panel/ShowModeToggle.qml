import QtQuick
import qs.Commons
import "../Model.js" as Model

// ‹ APPS ›: cycles which streams a tab shows (apps, all, virtual).
Row {
  id: showModeToggle
  required property var panel
  required property string mode
  signal cycled(int direction)
  spacing: Style.space(6)

  Text {
    text: "‹"
    color: showModeToggle.panel.bar.foreground
    font.family: showModeToggle.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    anchors.verticalCenter: parent.verticalCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: showModeToggle.cycled(-1)
    }
  }

  Text {
    text: Model.streamShowModeLabel(showModeToggle.mode).toUpperCase()
    color: showModeToggle.panel.mutedColor
    font.family: showModeToggle.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    horizontalAlignment: Text.AlignHCenter
    width: Style.space(44)
    anchors.verticalCenter: parent.verticalCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: showModeToggle.cycled(1)
    }
  }

  Text {
    text: "›"
    color: showModeToggle.panel.bar.foreground
    font.family: showModeToggle.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    anchors.verticalCenter: parent.verticalCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: showModeToggle.cycled(1)
    }
  }
}
