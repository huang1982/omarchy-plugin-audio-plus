import QtQuick
import qs.Commons

Text {
  required property var panel
  color: panel.mutedColor
  font.family: panel.bar.fontFamily
  font.pixelSize: Style.font.body
}
