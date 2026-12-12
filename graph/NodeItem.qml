import QtQuick
import qs.Commons
import qs.Commons as Commons
import "PortGroups.js" as PortGroups

// One node box in the patchbay: draggable body, inputs on the left and
// outputs on the right. `model` is declared so model roles resolve on it
// instead of being shadowed.
Item {
  id: root

  required property var model
  required property var portHandles
  required property var nodeItems
  required property Item canvasRoot
  required property var graphView
  property int draggingSerial: -1
  property var selectedSerials: []
  property string fontFamily: Style.font.family
  readonly property bool highlighted: root.draggingSerial === model.serial
    || root.selectedSerials.indexOf(model.serial) !== -1

  signal dragStarted(int serial)
  signal dragMoved(real canvasDx, real canvasDy)
  signal dragEnded()
  signal nodeClicked(int serial)
  signal nodeDoubleClicked(int serial)
  // `serials` is one port, or both ports of a stereo pair.
  signal portPressed(var serials, string direction, real canvasX, real canvasY)
  signal portContextMenu(var serials, string direction, real menuX, real menuY)
  signal headerContextMenu(real menuX, real menuY)

  Component.onCompleted: root.nodeItems[model.serial] = root
  Component.onDestruction: delete root.nodeItems[model.serial]

  readonly property var portsData: root.graphView.rowPorts(model)
  // A split node's parts render its ports. Emptying these (rather than just
  // hiding) destroys its PortHandles, so each serial has one registered
  // handle. Folding only hides portsRow and keeps them.
  readonly property var inputPorts: model.split ? [] : portsData.filter(function(p) { return p.direction === "input" })
  readonly property var outputPorts: model.split ? [] : portsData.filter(function(p) { return p.direction === "output" })
  readonly property var inputGroups: PortGroups.groupPorts(inputPorts)
  readonly property var outputGroups: PortGroups.groupPorts(outputPorts)
  readonly property bool hasPorts: inputPorts.length > 0 || outputPorts.length > 0
  // Fixed, so output dots line up whatever their label length.
  readonly property real portColumnWidth: Style.space(100)
  readonly property real portRowHeight: Style.space(16)
  readonly property real portDotSize: Style.space(14)
  // A pair's pill wraps its dots with this much room, plus a grip area on
  // the inner side to drag both by.
  readonly property real pillPadding: Style.space(3)
  readonly property real pillGripWidth: Style.space(10)
  // Every label starts past the pill, paired or not, so labels line up.
  readonly property real portLabelInset: portDotSize + pillGripWidth + Style.space(5)

  // Connect-drag feedback: the dragged ports, the ports a drop would land
  // on, and the same-side ports that can't take the drop.
  function isConnectSource(serial) {
    return root.graphView.connecting && root.graphView.connectFromSerials.indexOf(serial) !== -1
  }
  function isDropTarget(serial) {
    return root.graphView.dropTargetSerials.indexOf(serial) !== -1
  }
  function isDimmed(serial, direction) {
    return root.graphView.connecting && direction === root.graphView.connectFromDirection
      && !root.isConnectSource(serial)
  }

  x: model.x
  y: model.y
  width: Math.max(150, nameText.implicitWidth + Style.space(24),
    hasPorts ? (portColumnWidth * 2 + Style.space(20)) : 0)
  height: content.implicitHeight + Style.space(16)
  visible: !model.split

  // Height settles a polish pass after a fold; links follow from here.
  onHeightChanged: root.bumpLinks()

  function bumpLinks() {
    if (root.graphView) root.graphView.positionRevision++
  }

  // Glides when pushed off an overlap or synced from another monitor, never
  // during a drag. Links follow only on positionRevision bumps, hence those.
  Behavior on x {
    enabled: root.draggingSerial === -1
    NumberAnimation { id: xAnimation; duration: 220; easing.type: Easing.OutCubic; onRunningChanged: if (!running) root.bumpLinks() }
  }
  Behavior on y {
    enabled: root.draggingSerial === -1
    NumberAnimation { id: yAnimation; duration: 220; easing.type: Easing.OutCubic; onRunningChanged: if (!running) root.bumpLinks() }
  }
  onXChanged: if (xAnimation.running) root.bumpLinks()
  onYChanged: if (yAnimation.running) root.bumpLinks()

  component NodePort: PortHandle {
    canvasRoot: root.canvasRoot
    portHandles: root.portHandles
    fontFamily: root.fontFamily
    showTooltip: !root.graphView.connecting
    // A dragged pair rings its pill, not each dot.
    isSource: root.isConnectSource(portSerial) && root.graphView.connectFromSerials.length === 1
    opacity: root.isDimmed(portSerial, direction) ? 0.3 : 1
    onPressedAt: function(serials, direction, cx, cy) { root.portPressed(serials, direction, cx, cy) }
    onContextMenuAt: function(serials, direction, mx, my) { root.portContextMenu(serials, direction, mx, my) }
  }

  component NodePortGroupHandle: PortGroupHandle {
    canvasRoot: root.canvasRoot
    groupHandles: root.graphView.groupHandles
    fontFamily: root.fontFamily
    showTooltip: !root.graphView.connecting
    isSource: portSerials.every(root.isConnectSource)
    targeted: portSerials.every(root.isDropTarget)
    // Dimmed with the rest of the dragged side unless the whole pair is the
    // source; a drag from one dot leaves only that dot lit.
    opacity: root.graphView.connecting && direction === root.graphView.connectFromDirection && !isSource ? 0.3 : 1
    onPressedAt: function(serials, direction, cx, cy) { root.portPressed(serials, direction, cx, cy) }
    onContextMenuAt: function(serials, direction, mx, my) { root.portContextMenu(serials, direction, mx, my) }
  }

  // One port, or a stereo pair in its pill. Inputs sit on the node's left
  // edge, outputs mirror them on the right.
  component PortGroupRow: Item {
    id: groupRow
    required property var modelData // [port] or [left, right]
    required property string direction
    readonly property bool isOutput: direction === "output"
    readonly property bool paired: modelData.length > 1
    // Dots under the pointer; the pill steps aside while there are any.
    property int hoveredDots: 0
    // A pill as the target lights itself, not its dots.
    readonly property bool pairTargeted: paired
      && modelData.every(function(p) { return root.isDropTarget(p.serial) })

    width: root.portColumnWidth
    height: portRows.implicitHeight

    // Beneath the rows, so a dot's own area wins over the pill's.
    Loader {
      active: groupRow.paired
      x: groupRow.isOutput ? groupRow.width - root.portDotSize - root.pillGripWidth : -root.pillPadding
      // Even padding around the dots, which are inset in their rows.
      readonly property real dotInset: (root.portRowHeight - root.portDotSize) / 2
      y: dotInset - root.pillPadding
      width: root.pillPadding + root.portDotSize + root.pillGripWidth
      height: portRows.height - dotInset * 2 + root.pillPadding * 2
      sourceComponent: NodePortGroupHandle {
        ports: groupRow.modelData
        direction: groupRow.direction
        dotHovered: groupRow.hoveredDots > 0
      }
    }

    Column {
      id: portRows
      width: parent.width
      spacing: Style.space(4)

      Repeater {
        model: groupRow.modelData
        delegate: Item {
          id: portRow
          required property var modelData
          readonly property bool targeted: root.isDropTarget(modelData.serial)
          width: portRows.width
          height: root.portRowHeight

          NodePort {
            width: root.portDotSize
            height: root.portDotSize
            x: groupRow.isOutput ? portRow.width - width : 0
            anchors.verticalCenter: parent.verticalCenter
            portSerial: portRow.modelData.serial
            portName: portRow.modelData.name
            direction: groupRow.direction
            targeted: portRow.targeted && !groupRow.pairTargeted
            inPill: groupRow.paired
            onHoveredChanged: groupRow.hoveredDots += hovered ? 1 : -1
            Component.onDestruction: if (hovered) groupRow.hoveredDots--
          }
          Text {
            x: groupRow.isOutput ? 0 : root.portLabelInset
            width: portRow.width - root.portLabelInset
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: groupRow.isOutput ? Text.AlignRight : Text.AlignLeft
            text: portRow.modelData.name
            color: portRow.targeted ? Commons.Color.popups.text : Commons.Color.muted
            font.pixelSize: Style.font.caption
            font.bold: portRow.targeted
            elide: Text.ElideRight
          }
        }
      }
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    border.width: root.highlighted ? 2 : 1
    border.color: root.highlighted ? Commons.Color.accent : Commons.Color.popups.border
  }

  // Beneath `content`, so port handles win for drag-to-connect.
  MouseArea {
    id: dragArea
    anchors.fill: parent
    property real pressedX: 0
    property real pressedY: 0
    property bool dragging: false

    // In canvasRoot's frame: dragArea moves with the node, so a local delta
    // would feed the motion back into itself.
    onPressed: function(mouse) {
      // A port handle above just started a connect drag; GraphView's pan
      // area takes this press.
      if (root.graphView.connecting) {
        mouse.accepted = false
        return
      }
      var pt = mapToItem(root.canvasRoot, mouse.x, mouse.y)
      pressedX = pt.x
      pressedY = pt.y
      dragging = false
    }
    onPositionChanged: function(mouse) {
      if (!pressed) return
      var pt = mapToItem(root.canvasRoot, mouse.x, mouse.y)
      var dx = pt.x - pressedX
      var dy = pt.y - pressedY
      if (!dragging) {
        if (Math.sqrt(dx * dx + dy * dy) < root.graphView.dragThreshold) return
        dragging = true
        root.dragStarted(model.serial)
      }
      root.dragMoved(dx, dy)
    }
    onReleased: {
      if (dragging) root.dragEnded()
      else root.nodeClicked(model.serial)
      dragging = false
    }
    onDoubleClicked: function(mouse) {
      if (mouse.button === Qt.LeftButton) root.nodeDoubleClicked(model.serial)
    }
  }

  Column {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.space(8)
    spacing: Style.space(8)

    Item {
      id: header
      width: parent.width
      implicitHeight: nameText.implicitHeight + (descText.visible ? descText.implicitHeight + Style.space(2) : 0)

      // Right-click on the title only, so it doesn't compete with node drag.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: function(mouse) {
          var pt = mapToItem(root.canvasRoot.parent, mouse.x, mouse.y)
          root.headerContextMenu(pt.x, pt.y)
        }
      }

      Column {
        width: parent.width
        Text {
          id: nameText
          width: parent.width
          text: model.description && model.description.length > 0 ? model.description : model.name
          color: Commons.Color.popups.text
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }
        Text {
          id: descText
          width: parent.width
          visible: text.length > 0 && !model.folded
          text: model.mediaClass
          color: Commons.Color.muted
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }

    Item {
      id: portsRow
      width: parent.width
      visible: !model.folded
      implicitHeight: Math.max(inputsColumn.implicitHeight, outputsColumn.implicitHeight, Style.space(12))

      Column {
        id: inputsColumn
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)
        Repeater {
          model: root.inputGroups
          delegate: PortGroupRow { direction: "input" }
        }
      }

      Column {
        id: outputsColumn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)
        Repeater {
          model: root.outputGroups
          delegate: PortGroupRow { direction: "output" }
        }
      }
    }
  }
}
