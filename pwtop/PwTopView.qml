import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PwTopModel.js" as PwTopModel
import "CycleFramer.js" as CycleFramer
import "../panel/Commands.js" as Commands

// Live `pw-top -b` as a table.
Item {
  id: root

  required property bool active
  property string fontFamily: Style.font.family
  property color foreground: Commons.Color.popups.text
  // Keeps the toolbar's buttons clear of whatever overlays its right end.
  property real toolbarRightInset: 0

  property var framer: CycleFramer.newFramer()

  // Raw text of the last rendered cycle, for Copy.
  property string latestText: ""

  property int runningCount: 0
  property bool justCopied: false

  // ERR since the last clear, local to this view like pw-top's own `c`.
  property var errBaseline: ({})
  property var latestRawErr: ({})
  property int errTotal: 0

  readonly property color mutedColor: Qt.darker(root.foreground, 1.4)
  readonly property real columnSpacing: Style.space(10)
  // pw-top's columns; NAME takes the remaining width.
  readonly property var columns: [
    { key: "state", label: "S", width: Style.space(14), right: false, tip: "R 运行 · I 空闲 · S 挂起 · C 已创建" },
    { key: "id", label: "ID", width: Style.space(40), right: true },
    { key: "quant", label: "量子", width: Style.space(52), right: true, tip: "量子（缓冲区大小，采样数）" },
    { key: "rate", label: "速率", width: Style.space(52), right: true },
    { key: "wait", label: "等待", width: Style.space(64), right: true, tip: "等待调度的时间" },
    { key: "busy", label: "忙碌", width: Style.space(64), right: true, tip: "处理所用时间" },
    { key: "waitQuant", label: "等待/量子", width: Style.space(40), right: true, tip: "等待占量子的比例" },
    { key: "busyQuant", label: "忙碌/量子", width: Style.space(40), right: true, tip: "忙碌占量子的比例" },
    { key: "err", label: "错误", width: Style.space(40), right: true, tip: "自上次清除（c）以来的断音/错误" },
    { key: "format", label: "格式", width: Style.space(110), right: false }
  ]
  readonly property real fixedColumnsWidth: {
    var total = 0
    for (var i = 0; i < columns.length; i++) total += columns[i].width + columnSpacing
    return total
  }
  readonly property real nameColumnWidth: Math.max(Style.space(80), table.width - fixedColumnsWidth - Style.space(12))

  function copyToClipboard() {
    var argv = Commands.copyArgs(root.latestText)
    if (!argv) return
    Quickshell.execDetached(argv)
    root.justCopied = true
    copiedTimer.restart()
  }

  function clearErrors() {
    root.errBaseline = Object.assign({}, root.latestRawErr)
    for (var i = 0; i < rowsModel.count; i++) rowsModel.setProperty(i, "err", 0)
    root.errTotal = 0
  }

  // Updates rows in place (never clear()) so scroll position survives.
  function applyCycle(lines) {
    var rows = PwTopModel.parseCycle(lines)
    var errors = PwTopModel.applyErrBaseline(rows, root.errBaseline)

    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (i < rowsModel.count) rowsModel.set(i, row)
      else rowsModel.append(row)
    }
    while (rowsModel.count > rows.length) rowsModel.remove(rowsModel.count - 1)
    root.runningCount = PwTopModel.runningCount(rows)
    root.errTotal = errors.total
    root.latestRawErr = errors.raw
    root.latestText = lines.join("\n")
  }

  ListModel { id: rowsModel }

  Process {
    id: proc
    command: ["pw-top", "-b"]
    running: root.active

    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) { CycleFramer.push(root.framer, line) }
    }

    onRunningChanged: if (!running) {
      CycleFramer.reset(root.framer)
      rowsModel.clear()
    }
  }

  // pw-top's first cycles arrive in a burst; render on a fixed cadence.
  Timer {
    interval: 250
    running: root.active
    repeat: true
    onTriggered: {
      var lines = CycleFramer.takeLatest(root.framer)
      if (lines) root.applyCycle(lines)
    }
  }

  Timer {
    id: copiedTimer
    interval: 1500
    onTriggered: root.justCopied = false
  }

  component CellText: Text {
    color: root.foreground
    font.family: "monospace"
    font.pixelSize: Style.font.caption
  }

  // Button's own tooltip is square; PanelToolTip follows the theme's corners.
  component ToolbarButton: Button {
    id: toolbarButton
    property string tip
    anchors.verticalCenter: parent.verticalCenter
    bordered: true
    opacity: enabled ? 1 : 0.5
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.caption

    PanelToolTip {
      visible: toolbarButton.hot
      text: toolbarButton.tip
      fontFamily: root.fontFamily
    }
  }

  Item {
    id: toolbar
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    implicitHeight: copyButton.implicitHeight

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: rowsModel.count + " nodes · " + root.runningCount + " running · " + root.errTotal + " errors"
      color: root.mutedColor
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    ToolbarButton {
      id: clearButton
      anchors.right: copyButton.left
      anchors.rightMargin: Style.space(6)
      iconText: "󰇾"
      iconSize: Style.font.subtitle
      tip: "清除错误计数（c）"
      enabled: root.errTotal > 0
      onClicked: root.clearErrors()
    }

    ToolbarButton {
      id: copyButton
      anchors.right: parent.right
      anchors.rightMargin: root.toolbarRightInset
      iconText: root.justCopied ? "󰄬" : "󰆏"
      iconSize: Style.font.subtitle
      tip: root.justCopied ? "已复制" : "复制当前 pw-top 输出（y）"
      enabled: root.latestText !== ""
      onClicked: root.copyToClipboard()
    }
  }

  Row {
    id: headerRow
    anchors.top: toolbar.bottom
    anchors.topMargin: Style.space(10)
    anchors.left: parent.left
    anchors.leftMargin: Style.space(6)
    spacing: root.columnSpacing

    Repeater {
      model: root.columns
      delegate: CellText {
        required property var modelData
        width: modelData.width
        horizontalAlignment: modelData.right ? Text.AlignRight : Text.AlignLeft
        text: modelData.label
        color: root.mutedColor
        font.bold: true

        HoverHandler { id: headerHover }
        PanelToolTip {
          visible: headerHover.hovered && !!modelData.tip
          text: modelData.tip || ""
          fontFamily: root.fontFamily
        }
      }
    }

    CellText {
      width: root.nameColumnWidth
      text: "名称"
      color: root.mutedColor
      font.bold: true
    }
  }

  Rectangle {
    id: headerRule
    anchors.top: headerRow.bottom
    anchors.topMargin: Style.space(4)
    anchors.left: parent.left
    anchors.right: parent.right
    height: 1
    color: root.foreground
    opacity: 0.15
  }

  ListView {
    id: table
    anchors.top: headerRule.bottom
    anchors.topMargin: Style.space(2)
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    clip: true
    model: rowsModel
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: table.contentHeight > table.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

    delegate: Rectangle {
      id: rowItem
      required property var model
      required property int index
      width: table.width
      height: rowCells.implicitHeight + Style.space(6)
      color: index % 2 === 1 ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.04) : "transparent"

      Row {
        id: rowCells
        anchors.left: parent.left
        anchors.leftMargin: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.columnSpacing
        opacity: rowItem.model.state === "R" ? 1 : 0.55

        Repeater {
          model: root.columns
          delegate: CellText {
            required property var modelData
            readonly property var value: rowItem.model[modelData.key]
            width: modelData.width
            horizontalAlignment: modelData.right ? Text.AlignRight : Text.AlignLeft
            text: value === undefined ? "" : value
            elide: Text.ElideRight
          }
        }

        CellText {
          id: nameCell
          width: root.nameColumnWidth
          leftPadding: rowItem.model.follower ? Style.space(12) : 0
          text: (rowItem.model.follower ? "+ " : "") + rowItem.model.name
          elide: Text.ElideMiddle

          HoverHandler { id: nameHover }
          PanelToolTip {
            visible: nameHover.hovered && nameCell.truncated
            text: rowItem.model.name
            fontFamily: root.fontFamily
          }
        }
      }
    }

    Text {
      anchors.centerIn: parent
      visible: rowsModel.count === 0
      text: "正在等待 pw-top…"
      color: root.mutedColor
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }
  }
}
