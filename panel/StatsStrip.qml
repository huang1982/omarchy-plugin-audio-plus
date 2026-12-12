import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../profiler/PwProfilerModel.js" as PwProfilerModel

// Like the network panel's details. Reads "--" until the first sample.
GridLayout {
  id: statsGrid
  required property var panel
  readonly property var profiler: panel.profiler
  readonly property var mainGraph: panel.mainGraph

  columns: 4
  columnSpacing: Style.space(20)
  rowSpacing: Style.spacing.labelGap
  // Equal fixed columns, so a value gaining a digit can't shift them.
  readonly property real cellWidth: (width - columnSpacing * (columns - 1)) / columns
  readonly property bool hasData: !!mainGraph

  InfoLabel { text: "采样率"; tip: rateValue.tip }
  InfoValue {
    id: rateValue
    text: statsGrid.hasData ? PwProfilerModel.formatSampleRate(statsGrid.mainGraph.rate) : "--"
    tip: statsGrid.panel.sharedOrPerClock(function(g) { return PwProfilerModel.formatSampleRate(g.rate) })
  }
  InfoLabel { text: "量子"; tip: quantumValue.tip }
  InfoValue {
    id: quantumValue
    text: statsGrid.hasData ? statsGrid.mainGraph.quantum : "--"
    tip: statsGrid.panel.sharedOrPerClock(function(g) { return g.quantum + " samples" })
  }

  InfoLabel { text: "延迟"; tip: latencyValue.tip }
  InfoValue {
    id: latencyValue
    text: statsGrid.hasData ? statsGrid.panel.formatGraphLatency(statsGrid.mainGraph) : "--"
    tip: statsGrid.panel.sharedOrPerClock(statsGrid.panel.formatGraphLatency)
  }
  InfoLabel { text: "DSP 负载"; tip: loadValue.tip }
  InfoValue {
    id: loadValue
    text: statsGrid.profiler.available ? PwProfilerModel.formatLoad(statsGrid.profiler.maxLoad) : "--"
    color: statsGrid.profiler.maxLoad >= 0.8 ? Commons.Color.urgent : statsGrid.panel.bar.foreground
    tip: statsGrid.panel.perClockLines(function(g) { return PwProfilerModel.formatLoad(g.medium) })
  }

  InfoLabel { text: "断音次数"; tip: statsGrid.panel.xrunTip }
  InfoValue {
    text: statsGrid.profiler.available ? statsGrid.profiler.xrunTotal : "--"
    color: statsGrid.profiler.xrunTotal > 0 ? Commons.Color.urgent : statsGrid.panel.bar.foreground
    tip: statsGrid.panel.xrunTip

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.PointingHandCursor
      onClicked: statsGrid.profiler.resetXruns()
    }
  }
  InfoLabel { text: "节点数"; tip: nodesValue.tip }
  InfoValue {
    id: nodesValue
    text: statsGrid.profiler.available ? PwProfilerModel.nodeCount(statsGrid.profiler.graphs) : "--"
    tip: statsGrid.panel.perClockLines(function(g) { return g.nodes.length })
  }

  // Same look as the network panel's detail grid, plus a hover tooltip.
  component InfoLabel: Text {
    id: infoLabel
    property string tip
    textFormat: Text.PlainText
    Layout.preferredWidth: statsGrid.cellWidth
    elide: Text.ElideRight
    color: statsGrid.panel.bar.foreground
    opacity: 0.6
    font.family: statsGrid.panel.bar.fontFamily
    font.pixelSize: Style.font.bodySmall

    HoverHandler { id: labelHover }
    PanelToolTip {
      visible: labelHover.hovered && infoLabel.tip !== ""
      text: infoLabel.tip
      fontFamily: statsGrid.panel.bar.fontFamily
    }
  }

  component InfoValue: Text {
    id: infoValue
    property string tip
    textFormat: Text.PlainText
    Layout.preferredWidth: statsGrid.cellWidth
    horizontalAlignment: Text.AlignRight
    color: statsGrid.panel.bar.foreground
    font.family: statsGrid.panel.bar.fontFamily
    font.pixelSize: Style.font.bodySmall

    HoverHandler { id: valueHover }
    PanelToolTip {
      visible: valueHover.hovered && infoValue.tip !== ""
      text: infoValue.tip
      fontFamily: statsGrid.panel.bar.fontFamily
    }
  }
}
