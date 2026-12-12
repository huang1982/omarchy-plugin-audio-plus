import QtQuick
import qs.Commons

// Minimal right-click context menu, plain data entries ({label, action,
// enabled, separator}) instead of a Menu/MenuItem tree — a native popup
// isn't a good fit for anchoring inside a pan/zoom canvas.
Item {
  id: root
  anchors.fill: parent
  visible: false
  z: 1000

  property var entries: []
  property real menuX: 0
  property real menuY: 0

  function openAt(x, y, newEntries) {
    entries = newEntries
    menuX = x
    menuY = y
    visible = true
  }
  function close() {
    visible = false
  }

  MouseArea {
    anchors.fill: parent
    visible: root.visible
    enabled: root.visible
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: root.close()
  }

  Rectangle {
    id: box
    visible: root.visible
    x: Math.max(0, Math.min(root.menuX, root.width - width))
    y: Math.max(0, Math.min(root.menuY, root.height - height))
    width: col.width + Style.space(16)
    height: col.implicitHeight + Style.space(8)
    radius: Style.cornerRadius
    color: Color.menu.background
    border.width: 1
    border.color: Color.menu.border

    Column {
      id: col
      x: Style.space(8)
      y: Style.space(4)
      width: Style.space(220)
      spacing: 0

      Repeater {
        model: root.entries
        delegate: Item {
          id: rowItem
          required property var modelData
          width: col.width
          height: modelData.separator ? Style.space(9) : Style.space(26)

          Rectangle {
            visible: rowItem.modelData.separator === true
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Color.menu.border
          }

          Rectangle {
            visible: !rowItem.modelData.separator
            anchors.fill: parent
            color: rowMouse.containsMouse && rowItem.modelData.enabled !== false
              ? Color.menu.selectedBackground : "transparent"
          }

          Text {
            visible: !rowItem.modelData.separator
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(8)
            text: rowItem.modelData.label || ""
            elide: Text.ElideRight
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            color: rowItem.modelData.enabled === false ? Color.muted
              : (rowMouse.containsMouse ? Color.menu.selectedText : Color.menu.text)
          }

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            visible: !rowItem.modelData.separator
            enabled: !rowItem.modelData.separator && rowItem.modelData.enabled !== false
            hoverEnabled: true
            onClicked: {
              root.close()
              if (rowItem.modelData.action) rowItem.modelData.action()
            }
          }
        }
      }
    }
  }
}
