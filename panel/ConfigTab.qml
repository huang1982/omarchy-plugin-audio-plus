import QtQuick
import qs.Commons
import qs.Ui

// The Configuration tab: each sound card with its profile picker.
Column {
  id: configTab
  required property var panel
  required property var cards
  required property real rowWidth

  spacing: Style.space(6)

  // Enter on a card opens its profile dropdown.
  function toggleDropdownAt(index) {
    var item = cardsRepeater.itemAt(index)
    if (item) item.toggleDropdown()
  }

  PanelSectionHeader {
    text: "配置"
    foreground: configTab.panel.bar.foreground
    fontFamily: configTab.panel.bar.fontFamily
  }

  Repeater {
    id: cardsRepeater
    model: configTab.cards

    ConfigCard {
      required property var modelData
      required property int index
      panel: configTab.panel
      width: configTab.rowWidth
      card: modelData
      rowIndex: index
    }
  }

  EmptyStateLabel {
    panel: configTab.panel
    visible: configTab.cards.length === 0
    text: "未找到音频设备。"
  }
}
