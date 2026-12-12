import QtQuick
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import ".."
import "../Model.js" as Model
import "Cursor.js" as Cursor
import "Streams.js" as Streams

// A device or stream with its volume. The icon toggles mute; clicking a
// device row elsewhere makes it the default.
CursorSurface {
  id: mixerRow
  required property var panel
  required property var node
  required property int rowIndex
  required property string kind // "output" | "input" | "playback" | "recording"

  readonly property bool isDevice: kind === "output" || kind === "input"
  readonly property var activeNode: kind === "output" ? panel.sink : (kind === "input" ? panel.source : null)
  readonly property bool isCurrent: isDevice
    ? !!(activeNode && node && activeNode.id === node.id)
    : (kind === "playback" && panel.streamRepresentsPlayer(node, panel.activeMediaPlayer))

  readonly property real rowVolume: node && node.audio ? node.audio.volume : 0
  readonly property bool rowMuted: node && node.audio ? node.audio.muted : false
  readonly property real volumeMax: panel.volumeCeiling(kind)

  // Per-app routing, as in pavucontrol. Options come from the display
  // snapshots, never the live Pipewire model (see displayAudioSinks).
  readonly property bool isRoutable: kind === "playback" || kind === "recording"
  readonly property var routingTargets: kind === "playback" ? panel.displayAudioSinks : panel.displayAudioSources
  readonly property var routingOptions: isRoutable ? Streams.routingOptions(routingTargets) : []
  readonly property string routingValue: isRoutable
    ? Streams.routingValue(node, panel.pactlStreamsFor(kind).routing, routingTargets) : ""

  function targetByName(name) {
    return Streams.targetByName(routingTargets, name)
  }

  readonly property string glyph: Streams.rowGlyph(kind, node, rowMuted)
  readonly property string label: isDevice ? Model.nodeLabel(node) : panel.streamLabel(node)

  readonly property bool showsMeter: panel.opened && panel.activeView === kind && !!(node && node.audio)
  readonly property bool peakMonitorEnabled: showsMeter && panel.meterAllowed(node)
  property real displayedPeak: 0

  PwNodePeakMonitor {
    id: peakMonitor
    node: mixerRow.node
    enabled: mixerRow.peakMonitorEnabled
  }

  Timer {
    interval: 50
    repeat: true
    running: mixerRow.peakMonitorEnabled
    onTriggered: mixerRow.displayedPeak = Streams.smoothPeak(mixerRow.displayedPeak, peakMonitor.peak)
  }
  onPeakMonitorEnabledChanged: if (!peakMonitorEnabled) displayedPeak = 0

  hasCursor: panel.contentCursorAt(rowIndex)
  onHasCursorChanged: if (hasCursor) panel.ensureCursorVisible(mixerRow)
  current: isCurrent
  foreground: panel.bar.foreground
  fill: panel.hoverFill
  currentFill: panel.selectedFill
  implicitHeight: rowColumn.implicitHeight + Style.spacing.xl

  // Below rowColumn in the z-order so the icon and slider (declared
  // after, and thus on top) keep first claim on their own clicks.
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: mixerRow.isDevice ? Qt.LeftButton : (mixerRow.isRoutable ? Qt.RightButton : Qt.NoButton)
    cursorShape: mixerRow.isDevice ? Qt.PointingHandCursor : Qt.ArrowCursor
    onContainsMouseChanged: if (containsMouse) mixerRow.panel.setContentCursor(mixerRow.rowIndex)
    onClicked: function(mouse) {
      if (mixerRow.kind === "output") mixerRow.panel.setDefaultSink(mixerRow.node)
      else if (mixerRow.kind === "input") mixerRow.panel.setDefaultSource(mixerRow.node)
      else if (mouse.button === Qt.RightButton) mixerRow.panel.openStreamContextMenu(mixerRow, mouse.x, mouse.y)
    }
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
        text: mixerRow.glyph
        color: mixerRow.panel.bar.foreground
        font.family: mixerRow.panel.bar.fontFamily
        font.pixelSize: Style.font.title
        width: Style.space(22)
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
        opacity: mixerRow.rowMuted ? 0.5 : 1.0

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (mixerRow.node && mixerRow.node.audio) mixerRow.node.audio.muted = !mixerRow.node.audio.muted
        }
      }

      Text {
        text: mixerRow.label
        color: mixerRow.panel.bar.foreground
        font.family: mixerRow.panel.bar.fontFamily
        font.pixelSize: Style.font.body
        font.bold: mixerRow.isCurrent
        elide: Text.ElideRight
        width: parent.width - rowIcon.width - rowPct.width - Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        id: rowPct
        text: Math.round(mixerRow.rowVolume * 100) + "%"
        color: Qt.darker(mixerRow.panel.bar.foreground, 1.5)
        font.family: mixerRow.panel.bar.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        width: Style.space(36)
        horizontalAlignment: Text.AlignRight
        anchors.verticalCenter: parent.verticalCenter
        opacity: mixerRow.rowMuted ? 0.5 : 1.0
      }
    }

    PanelSlider {
      objectName: "volumeSlider" // found by WheelRouter
      bar: mixerRow.panel.bar
      width: parent.width
      minimum: 0
      maximum: mixerRow.volumeMax
      step: Cursor.VOLUME_STEP
      value: mixerRow.rowVolume
      opacity: mixerRow.rowMuted ? 0.5 : 1.0
      enabled: !!(mixerRow.node && mixerRow.node.audio)

      onMoved: function(v) { if (mixerRow.node && mixerRow.node.audio) mixerRow.node.audio.volume = v }
      onRightClicked: if (mixerRow.node && mixerRow.node.audio) mixerRow.node.audio.muted = !mixerRow.node.audio.muted
      onDraggingChanged: mixerRow.panel.sliderDragging = dragging
    }

    // Kept while the meter is blocked (see meterAllowed), so rows don't
    // shift when profiler data arrives.
    Item {
      width: parent.width
      height: Style.space(3)
      visible: mixerRow.showsMeter

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: mixerRow.panel.bar.foreground
        opacity: mixerRow.peakMonitorEnabled ? 0.12 : 0.05
      }

      Rectangle {
        height: parent.height
        radius: height / 2
        color: Commons.Color.accent
        opacity: mixerRow.rowMuted ? 0.25 : 0.75
        width: parent.width * mixerRow.displayedPeak

        Behavior on width { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
      }
    }

    PatchedDropdown {
      id: routingDropdown
      visible: mixerRow.isRoutable && mixerRow.routingOptions.length > 0
      width: parent.width
      showLabel: false
      foreground: mixerRow.panel.bar.foreground
      fontFamily: mixerRow.panel.bar.fontFamily
      options: mixerRow.routingOptions
      value: mixerRow.routingValue
      onChanged: function(v) {
        var target = mixerRow.targetByName(v)
        if (target) mixerRow.panel.moveStream(mixerRow.kind, mixerRow.node, target)
      }
      onPopupOpenChanged: mixerRow.panel.streamRoutingDropdownOpen = popupOpen
    }
  }
}
