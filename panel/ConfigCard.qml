import QtQuick
import qs.Commons
import qs.Ui
import ".."
import "Devices.js" as Devices

// A sound card and its profile dropdown; picking a profile applies it.
CursorSurface {
  id: configCard
  required property var panel
  required property var card
  required property int rowIndex

  readonly property var profileOptions: Devices.profileOptions(card)

  function toggleDropdown() { profileDropdown.toggle() }

  hasCursor: panel.contentCursorAt(rowIndex)
  onHasCursorChanged: if (hasCursor) panel.ensureCursorVisible(configCard)
  foreground: panel.bar.foreground
  fill: panel.hoverFill
  currentFill: panel.selectedFill
  implicitHeight: cardColumn.implicitHeight + Style.spacing.xl

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    onContainsMouseChanged: if (containsMouse) configCard.panel.setContentCursor(configCard.rowIndex)
  }

  Column {
    id: cardColumn
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.space(6)
    anchors.rightMargin: Style.space(6)
    spacing: Style.space(2)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        id: cardIcon
        text: configCard.card.glyph || String.fromCodePoint(0xF08AE)
        color: configCard.panel.bar.foreground
        font.family: configCard.panel.bar.fontFamily
        font.pixelSize: Style.font.title
        width: Style.space(22)
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        text: configCard.card.label
        color: configCard.panel.bar.foreground
        font.family: configCard.panel.bar.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
        width: parent.width - cardIcon.width - Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    PatchedDropdown {
      id: profileDropdown
      width: parent.width
      showLabel: false
      foreground: configCard.panel.bar.foreground
      fontFamily: configCard.panel.bar.fontFamily
      options: configCard.profileOptions
      value: configCard.card.activeProfile
      onChanged: function(v) { configCard.panel.setCardProfile(configCard.card.name, v) }
      onPopupOpenChanged: configCard.panel.configDropdownOpen = popupOpen
    }
  }
}
