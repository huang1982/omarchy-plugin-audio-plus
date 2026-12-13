import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui
import ".."
import "../Model.js" as Model

// 4.0 无线环绕页签：选择前置、后置、中置和低音分别送到哪里，
// 由面板负责持久化，这里只负责显示与转发操作。
Column {
  id: surroundTab
  required property var panel

  spacing: Style.space(6)

  readonly property var mainSinks: surroundTab.panel ? surroundTab.panel.surroundMainSinks : []
  readonly property var bluetoothSinks: surroundTab.panel ? surroundTab.panel.surroundBluetoothSinks : []
  readonly property var bassSinks: surroundTab.panel ? surroundTab.panel.surroundBassSinks : []
  readonly property var centerSinks: surroundTab.panel ? surroundTab.panel.surroundCenterSinks : []

  readonly property var mainOptions: surroundTab.mainSinks.map(function(node) {
    return { value: node.name, label: Model.nodeLabel(node) }
  })
  readonly property var bluetoothOptions: surroundTab.bluetoothSinks.map(function(node) {
    return { value: node.name, label: Model.nodeLabel(node) }
  })
  readonly property var bassOptions: surroundTab.bassSinks.map(function(node) {
    return { value: node.name, label: Model.nodeLabel(node) }
  })
  readonly property var centerOptions: surroundTab.centerSinks.map(function(node) {
    return { value: node.name, label: Model.nodeLabel(node) }
  })

  PanelSectionHeader {
    text: "4.0 无线环绕"
    foreground: surroundTab.panel.bar.foreground
    fontFamily: surroundTab.panel.bar.fontFamily
  }

  // The edits on this page are a selection; the drop-in only changes when it
  // is applied. Say so instead of letting a moved slider look live.
  Text {
    width: parent.width
    visible: surroundTab.panel.surroundEnabled && surroundTab.panel.surroundPending
    textFormat: Text.PlainText
    text: "改动尚未生效（当前生效延迟 " + surroundTab.panel.surroundAppliedDelayText
      + "）：按「重新应用 4.0」，会静音约 2 秒"
    color: surroundTab.panel.mutedColor
    font.family: surroundTab.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: "前置左右送到主声卡，后置左右送到蓝牙设备。中置对白与低音默认混入前置，也可分别指定输出设备。请在播放器中选择 “Surround 4.0 (Virtual)”。"
    color: surroundTab.panel.mutedColor
    font.family: surroundTab.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }

  // --- 前置 / 主声卡 ---
  Column {
    width: parent.width
    spacing: Style.space(2)

    Text {
      textFormat: Text.PlainText
      text: "主声卡 · 前置左右"
      color: surroundTab.panel.mutedColor
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    PatchedDropdown {
      width: parent.width
      label: "主设备"
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      options: surroundTab.mainOptions
      value: surroundTab.panel.surroundMainSinkName
      enabled: options.length > 0 && !surroundTab.panel.surroundBusy
      onChanged: function(v) { surroundTab.panel.setSurroundMainSink(v) }
      onPopupOpenChanged: surroundTab.panel.surroundDropdownOpen = popupOpen
    }
  }

  EmptyStateLabel {
    panel: surroundTab.panel
    visible: surroundTab.mainOptions.length === 0
    text: "未找到 USB/ALSA 输出设备。"
  }

  // --- 后置 / 蓝牙 ---
  Column {
    width: parent.width
    spacing: Style.space(2)

    Text {
      textFormat: Text.PlainText
      text: "蓝牙 · 后置左右"
      color: surroundTab.panel.mutedColor
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    PatchedDropdown {
      width: parent.width
      label: "蓝牙设备"
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      options: surroundTab.bluetoothOptions
      value: surroundTab.panel.surroundBluetoothSinkName
      enabled: options.length > 0 && !surroundTab.panel.surroundBusy
      onChanged: function(v) { surroundTab.panel.setSurroundBluetoothSink(v) }
      onPopupOpenChanged: surroundTab.panel.surroundDropdownOpen = popupOpen
    }
  }

  EmptyStateLabel {
    panel: surroundTab.panel
    visible: surroundTab.bluetoothOptions.length === 0
    text: "未找到蓝牙输出，请先配对设备。"
  }

  // --- 中置 / 对白 ---
  Column {
    width: parent.width
    spacing: Style.space(2)

    Text {
      textFormat: Text.PlainText
      text: "中置 · 对白 (FC)"
      color: surroundTab.panel.mutedColor
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    PatchedDropdown {
      width: parent.width
      label: "中置输出"
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      options: [
        { value: "main", label: "混入前置（默认）" },
        { value: "separate", label: "独立声卡输出" }
      ]
      value: surroundTab.panel.surroundCenterMode
      enabled: !surroundTab.panel.surroundBusy
      onChanged: function(v) { surroundTab.panel.setSurroundCenterMode(v) }
      onPopupOpenChanged: surroundTab.panel.surroundDropdownOpen = popupOpen
    }

    PatchedDropdown {
      width: parent.width
      label: "中置设备"
      visible: surroundTab.panel.surroundCenterMode === "separate"
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      options: surroundTab.centerOptions
      value: surroundTab.panel.surroundCenterSinkName
      enabled: options.length > 0 && !surroundTab.panel.surroundBusy
      onChanged: function(v) { surroundTab.panel.setSurroundCenterSink(v) }
      onPopupOpenChanged: surroundTab.panel.surroundDropdownOpen = popupOpen
    }

    EmptyStateLabel {
      panel: surroundTab.panel
      visible: surroundTab.panel.surroundCenterMode === "separate" && surroundTab.centerOptions.length === 0
      text: "未找到可用的独立输出设备。"
    }
  }

  // --- 低音 / LFE ---
  Column {
    width: parent.width
    spacing: Style.space(2)

    Text {
      textFormat: Text.PlainText
      text: "低音 · LFE"
      color: surroundTab.panel.mutedColor
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    PatchedDropdown {
      width: parent.width
      label: "低音输出"
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      options: [
        { value: "main", label: "混入前置（默认）" },
        { value: "separate", label: "独立声卡输出" }
      ]
      value: surroundTab.panel.surroundBassMode
      enabled: !surroundTab.panel.surroundBusy
      onChanged: function(v) { surroundTab.panel.setSurroundBassMode(v) }
      onPopupOpenChanged: surroundTab.panel.surroundDropdownOpen = popupOpen
    }

    PatchedDropdown {
      width: parent.width
      label: "低音设备"
      visible: surroundTab.panel.surroundBassMode === "separate"
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      options: surroundTab.bassOptions
      value: surroundTab.panel.surroundBassSinkName
      enabled: options.length > 0 && !surroundTab.panel.surroundBusy
      onChanged: function(v) { surroundTab.panel.setSurroundBassSink(v) }
      onPopupOpenChanged: surroundTab.panel.surroundDropdownOpen = popupOpen
    }

    EmptyStateLabel {
      panel: surroundTab.panel
      visible: surroundTab.panel.surroundBassMode === "separate" && surroundTab.bassOptions.length === 0
      text: "未找到可用的独立输出设备。"
    }
  }

  // --- 前置延迟（加在前置路由上） ---
  Row {
    width: parent.width
    spacing: Style.space(8)

    Text {
      textFormat: Text.PlainText
      text: "前置延迟"
      color: surroundTab.panel.mutedColor
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      anchors.verticalCenter: parent.verticalCenter
    }

    Slider {
      id: delaySlider
      width: parent.width - delayLabel.width - Style.space(8)
      from: 0
      to: 2000
      stepSize: 10
      value: surroundTab.panel.surroundDelayMs
      enabled: !surroundTab.panel.surroundBusy
      anchors.verticalCenter: parent.verticalCenter
      onValueChanged: {
        if (surroundTab.panel) surroundTab.panel.setSurroundDelayMs(Math.round(value))
      }
      onPressedChanged: {
        if (surroundTab.panel) surroundTab.panel.sliderDragging = pressed
      }
    }

    Text {
      id: delayLabel
      textFormat: Text.PlainText
      text: Math.round(delaySlider.value) + " 毫秒"
        + (surroundTab.panel.surroundPending ? " · 未生效" : "")
      color: surroundTab.panel.bar.foreground
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      width: Style.space(56)
      horizontalAlignment: Text.AlignRight
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  Row {
    width: parent.width
    spacing: Style.space(6)

    // Re-applying is the only way a changed delay or sink reaches the running
    // loopback modules: target.delay.sec is an instantiation argument, so the
    // daemon has to come back with the new drop-in. Stop stays independent.
    Button {
      visible: surroundTab.panel.surroundEnabled
      text: "重新应用 4.0"
      bordered: true
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      // An older state file has no `applied` snapshot, so this must not be
      // gated on there being a difference: re-applying is always allowed.
      enabled: !surroundTab.panel.surroundBusy
      onClicked: surroundTab.panel.reapplySurround()
    }

    Button {
      text: surroundTab.panel.surroundEnabled ? "关闭 4.0" : "启用 4.0"
      bordered: true
      foreground: surroundTab.panel.bar.foreground
      fontFamily: surroundTab.panel.bar.fontFamily
      enabled: !surroundTab.panel.surroundBusy
      onClicked: {
        if (surroundTab.panel.surroundEnabled) surroundTab.panel.disableSurround()
        else surroundTab.panel.reapplySurround()
      }
    }

    Text {
      textFormat: Text.PlainText
      text: surroundTab.panel.surroundBusy ? "正在应用…" : ""
      color: surroundTab.panel.mutedColor
      font.family: surroundTab.panel.bar.fontFamily
      font.pixelSize: Style.font.caption
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: surroundTab.panel.surroundStatusText
    color: surroundTab.panel.mutedColor
    font.family: surroundTab.panel.bar.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
}
