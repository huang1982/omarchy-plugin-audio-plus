import QtQuick
import qs.Commons
import qs.Ui

// The Output or Input tab: one direction's devices as MixerRows.
Column {
  id: devicesTab
  required property var panel
  required property string kind // "output" | "input"
  required property var devices
  required property real rowWidth

  spacing: Style.space(6)

  PanelSectionHeader {
    text: devicesTab.kind === "output" ? "输出设备" : "输入设备"
    foreground: devicesTab.panel.bar.foreground
    fontFamily: devicesTab.panel.bar.fontFamily
  }

  Repeater {
    model: devicesTab.devices

    MixerRow {
      required property var modelData
      required property int index
      panel: devicesTab.panel
      width: devicesTab.rowWidth
      node: modelData
      rowIndex: index
      kind: devicesTab.kind
    }
  }

  EmptyStateLabel {
    panel: devicesTab.panel
    visible: devicesTab.devices.length === 0
    text: devicesTab.kind === "output" ? "未找到输出设备。" : "未找到输入设备。"
  }
}
