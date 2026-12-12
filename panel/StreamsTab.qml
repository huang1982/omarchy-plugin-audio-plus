import QtQuick
import qs.Commons
import qs.Ui

// The Playback or Recording tab: apps' streams, filtered by show mode.
Column {
  id: streamsTab
  required property var panel
  required property string kind // "playback" | "recording"
  required property var streams
  required property string showMode
  // pactl has classified the streams once, so an empty list means none.
  required property bool loaded
  required property real rowWidth

  signal showModeCycled(int direction)

  spacing: Style.space(6)

  Item {
    width: parent.width
    height: Math.max(sectionHeader.implicitHeight, showModeToggle.implicitHeight)

    PanelSectionHeader {
      id: sectionHeader
      text: streamsTab.kind === "playback" ? "播放" : "录音"
      foreground: streamsTab.panel.bar.foreground
      fontFamily: streamsTab.panel.bar.fontFamily
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    ShowModeToggle {
      id: showModeToggle
      panel: streamsTab.panel
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      mode: streamsTab.showMode
      onCycled: function(direction) { streamsTab.showModeCycled(direction) }
    }
  }

  Repeater {
    model: streamsTab.streams

    MixerRow {
      required property var modelData
      required property int index
      panel: streamsTab.panel
      width: streamsTab.rowWidth
      node: modelData
      rowIndex: index
      kind: streamsTab.kind
    }
  }

  EmptyStateLabel {
    panel: streamsTab.panel
    visible: streamsTab.streams.length === 0 && streamsTab.loaded
    text: streamsTab.kind === "playback" ? "播放" : "录音"
  }
}
