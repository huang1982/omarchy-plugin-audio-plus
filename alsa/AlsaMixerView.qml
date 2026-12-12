import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import ".."
import "AlsaMixerModel.js" as AlsaMixerModel

// Hardware mixer for one ALSA card, like alsamixer or Cable's ALSA Mixer,
// as rows in the panel's list like the Output/Input tabs.
Column {
  id: root

  // The audio Panel, for its cursor state, row fills and dropdown flag.
  required property var panel
  required property bool active
  property QtObject bar: null
  property string fontFamily: Style.font.family
  property color foreground: Commons.Color.popups.text

  property var cards: []
  // Survives tab switches and panel closes; the view outlives both.
  property string selectedCardId: ""
  readonly property var selectedCard: AlsaMixerModel.cardById(cards, selectedCardId)
  // What the list renders and the panel's cursor walks.
  property var rows: []
  property bool loaded: false
  // Stand-in while a row outlives its control during a refresh.
  readonly property var emptyRow: ({
    type: "", direction: "",
    ctl: {
      key: "", label: "", enumItems: [], enumCurrent: "",
      playback: { percent: 0, db: "", on: null }, capture: { percent: 0, db: "", on: null },
      hasPlaybackVolume: false, hasCaptureVolume: false,
      hasPlaybackSwitch: false, hasCaptureSwitch: false, isEnum: false
    }
  })

  readonly property color mutedColor: Qt.darker(root.foreground, 1.4)

  spacing: Style.space(6)

  function applyCards(text) {
    cards = AlsaMixerModel.parseCards(text)
    var next = AlsaMixerModel.pickCard(cards, selectedCardId)
    if (next !== selectedCardId) selectCard(next)
  }

  function selectCard(id) {
    selectedCardId = id
    setControls([])
    loaded = false
    refreshControls()
  }

  function refreshControls() {
    if (!root.active || !root.selectedCard) return
    if (controlsProc.running) { controlsRefreshDebounce.restart(); return }
    controlsProc.command = ["amixer", "-M", "-c", String(root.selectedCard.index), "scontents"]
    controlsProc.running = true
  }

  function setControls(list) {
    rows = AlsaMixerModel.flattenRows(list)
    if (panel.activeView === "alsa") panel.clampCursor()
  }

  // Shows a change before amixer confirms it, so repeated h/l presses add up.
  function touch(row, change) {
    change(AlsaMixerModel.rowReading(row))
    rows = rows.slice()
  }

  function rowAt(index) {
    return index >= 0 && index < rows.length ? rows[index] : null
  }

  // ---- Panel keyboard hooks (h/l, Enter, m) ----
  function adjust(index, direction) {
    var row = rowAt(index)
    if (!row) return
    if (row.type === "enum") { setEnum(row.ctl, AlsaMixerModel.cycleEnum(row.ctl, direction)); return }
    if (row.type === "switch") { toggleSwitch(index); return }
    var reading = AlsaMixerModel.rowReading(row)
    var next = Math.max(0, Math.min(100, reading.percent + direction * 5))
    touch(row, function(r) { r.percent = next })
    setVolume(row.ctl, row.direction, next)
  }

  function activate(index) {
    var row = rowAt(index)
    if (!row) return
    if (row.type === "enum") {
      var item = rowsRepeater.itemAt(index)
      if (item) item.toggleDropdown()
      return
    }
    toggleSwitch(index)
  }

  function toggleSwitch(index) {
    var row = rowAt(index)
    if (!row || !AlsaMixerModel.rowHasSwitch(row)) return
    var on = AlsaMixerModel.rowReading(row).on !== true
    touch(row, function(r) { r.on = on })
    setSwitch(row.ctl, row.direction, on)
  }

  // amixer runs one call at a time; a drag keeps only its newest value queued.
  CommandQueue {
    id: setQueue
    // Also catches rejected values, which alsactl monitor never reports.
    onFinished: controlsRefreshDebounce.restart()
  }

  function queueSet(tag, args) {
    setQueue.enqueue(args, tag)
  }

  function setVolume(ctl, direction, percent) {
    if (!root.selectedCard) return
    queueSet(ctl.key + "|" + direction + "|vol",
      AlsaMixerModel.volumeArgs(root.selectedCard.index, ctl, direction, percent))
  }

  function setSwitch(ctl, direction, on) {
    if (!root.selectedCard) return
    queueSet(ctl.key + "|" + direction + "|sw",
      AlsaMixerModel.switchArgs(root.selectedCard.index, ctl, direction, on))
  }

  function setEnum(ctl, item) {
    if (!root.selectedCard || item === "") return
    queueSet(ctl.key + "|enum", AlsaMixerModel.enumArgs(root.selectedCard.index, ctl, item))
  }

  onActiveChanged: {
    if (!active) return
    if (!cardsProc.running) cardsProc.running = true
    refreshControls()
  }

  Process {
    id: cardsProc
    command: ["cat", "/proc/asound/cards"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyCards(text)
    }
  }

  Process {
    id: controlsProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.setControls(AlsaMixerModel.parseControls(text))
        root.loaded = true
      }
    }
  }

  // Reports changes from any client (alsamixer, PipeWire, hardware knobs),
  // so nothing needs polling.
  Process {
    id: monitorProc
    command: ["stdbuf", "-oL", "alsactl", "monitor"]
    running: root.active
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        if (root.selectedCard && AlsaMixerModel.eventTouchesCard(line, root.selectedCard.index))
          controlsRefreshDebounce.restart()
      }
    }
  }

  Timer {
    id: controlsRefreshDebounce
    interval: 80
    onTriggered: root.refreshControls()
  }

  // Catches cards being plugged in or removed.
  Timer {
    interval: 5000
    running: root.active
    repeat: true
    onTriggered: if (!cardsProc.running) cardsProc.running = true
  }

  // ---- Section header and card picker ----
  Item {
    width: parent.width
    height: Math.max(sectionHeader.implicitHeight, cardDropdown.implicitHeight)

    PanelSectionHeader {
      id: sectionHeader
      text: "ALSA 混音"
      foreground: root.foreground
      fontFamily: root.fontFamily
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    PatchedDropdown {
      id: cardDropdown
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width * 0.6
      showLabel: false
      foreground: root.foreground
      fontFamily: root.fontFamily
      options: root.cards.map(function(c) { return { value: c.id, label: c.name } })
      value: root.selectedCardId
      onChanged: function(v) { root.selectCard(v) }
      onPopupOpenChanged: root.panel.alsaDropdownOpen = popupOpen
    }
  }

  // ---- Rows ----
  Repeater {
    id: rowsRepeater
    // A count, not the array: a refresh then rebinds rows in place instead
    // of rebuilding them, which would cut a slider drag short.
    model: root.rows.length

    CursorSurface {
      id: rowItem
      required property int index
      readonly property var row: root.rows[index] || root.emptyRow
      readonly property var ctl: row.ctl
      readonly property bool isVolume: row.type === "volume"
      readonly property bool isEnum: row.type === "enum"
      readonly property bool isCapture: row.direction === "capture"
      readonly property var reading: AlsaMixerModel.rowReading(row)
      readonly property bool hasSwitch: AlsaMixerModel.rowHasSwitch(row)
      readonly property bool switchedOff: hasSwitch && reading.on === false

      function toggleDropdown() { enumDropdown.toggle() }

      width: root.width
      hasCursor: root.panel.contentCursorAt(index)
      onHasCursorChanged: if (hasCursor) root.panel.ensureCursorVisible(rowItem)
      foreground: root.foreground
      fill: root.panel.hoverFill
      currentFill: root.panel.selectedFill
      implicitHeight: rowColumn.implicitHeight + Style.spacing.xl

      // Below rowColumn, so the icon, slider and dropdown keep their clicks.
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: rowItem.row.type === "switch" ? Qt.LeftButton : Qt.NoButton
        cursorShape: rowItem.row.type === "switch" ? Qt.PointingHandCursor : Qt.ArrowCursor
        onContainsMouseChanged: if (containsMouse) root.panel.setContentCursor(rowItem.index)
        onClicked: root.toggleSwitch(rowItem.index)
      }

      Column {
        id: rowColumn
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
            id: rowIcon
            text: rowItem.isEnum ? "󰉹"
              : rowItem.isCapture ? (rowItem.switchedOff ? "󰍭" : "󰍬")
              : (rowItem.switchedOff ? "󰝟" : "󰕾")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            width: Style.space(22)
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            opacity: rowItem.switchedOff ? 0.5 : 1.0

            MouseArea {
              anchors.fill: parent
              enabled: rowItem.hasSwitch
              cursorShape: Qt.PointingHandCursor
              onClicked: root.toggleSwitch(rowItem.index)
            }
          }

          Text {
            text: rowItem.ctl.label
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
            width: parent.width - rowIcon.width - rowDb.width - rowValue.width - Style.space(24)
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            id: rowDb
            text: rowItem.isVolume ? rowItem.reading.db : ""
            color: root.mutedColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            width: Style.space(64)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            opacity: rowItem.switchedOff ? 0.5 : 1.0
          }

          Text {
            id: rowValue
            text: rowItem.isVolume ? rowItem.reading.percent + "%"
              : rowItem.row.type === "switch" ? (rowItem.reading.on ? "On" : "Off") : ""
            color: Qt.darker(root.foreground, 1.5)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            width: Style.space(36)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            opacity: rowItem.switchedOff ? 0.5 : 1.0
          }
        }

        PanelSlider {
          objectName: "volumeSlider" // found by WheelRouter
          visible: rowItem.isVolume
          bar: root.bar
          width: parent.width
          minimum: 0
          maximum: 100
          step: 5
          integer: true
          value: rowItem.reading.percent
          opacity: rowItem.switchedOff ? 0.5 : 1.0
          onMoved: function(v) { root.setVolume(rowItem.ctl, rowItem.row.direction, v) }
          onRightClicked: root.toggleSwitch(rowItem.index)
          onDraggingChanged: root.panel.sliderDragging = dragging
        }

        PatchedDropdown {
          id: enumDropdown
          visible: rowItem.isEnum
          width: parent.width
          showLabel: false
          foreground: root.foreground
          fontFamily: root.fontFamily
          options: rowItem.ctl.enumItems.map(function(i) { return { value: i, label: i } })
          value: rowItem.ctl.enumCurrent
          onChanged: function(v) { root.setEnum(rowItem.ctl, v) }
          onPopupOpenChanged: root.panel.alsaDropdownOpen = popupOpen
        }
      }
    }
  }

  Text {
    visible: root.rows.length === 0
    text: !root.selectedCard ? (root.cards.length === 0 ? "未找到 ALSA 声卡。" : "")
      : (root.loaded ? "此声卡没有混音控制项。" : "正在读取混音器…")
    color: root.mutedColor
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
  }
}
