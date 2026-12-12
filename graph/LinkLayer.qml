import QtQuick
import QtQml.Models
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import "GeometryUtils.js" as GeometryUtils

// Bezier links plus the dashed preview of a connect drag.
//
// ShapePath isn't an Item, so Repeater can't create them: Instantiator does,
// and rebuildLinkPaths() reassigns Shape.data wholesale, the only way
// removals show up, re-including the static preview paths each time.
Item {
  id: root

  required property ListModel linksModel
  required property var graphView

  function rebuildLinkPaths() {
    var paths = [previewPath0, previewPath1]
    for (var i = 0; i < linkInstantiator.count; i++) paths.push(linkInstantiator.objectAt(i))
    shape.data = paths
  }

  Shape {
    id: shape
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    // A drop links at most two port pairs (stereo, or mono fanned out).
    PreviewPath { id: previewPath0; segment: root.graphView.connectPreview[0] || null }
    PreviewPath { id: previewPath1; segment: root.graphView.connectPreview[1] || null }
  }

  // One curve of GraphView.connectPreview; red when the drop would unlink.
  component PreviewPath: ShapePath {
    id: previewPath
    property var segment: null
    readonly property var seg: segment || ({ x1: 0, y1: 0, x2: 0, y2: 0 })
    property var ctrl: GeometryUtils.linkControlPoints(seg.x1, seg.y1, seg.x2, seg.y2)

    // ShapePath has no `visible`; a zero stroke hides it.
    strokeColor: root.graphView.connectUnlinks ? Commons.Color.urgent : Commons.Color.popups.text
    strokeWidth: root.graphView.connecting && segment ? 2 : 0
    fillColor: "transparent"
    strokeStyle: ShapePath.DashLine
    dashPattern: [3, 2]
    capStyle: ShapePath.RoundCap
    startX: seg.x1
    startY: seg.y1

    PathCubic {
      x: previewPath.seg.x2
      y: previewPath.seg.y2
      control1X: previewPath.ctrl.c1x
      control1Y: previewPath.ctrl.c1y
      control2X: previewPath.ctrl.c2x
      control2Y: previewPath.ctrl.c2y
    }
  }

  Instantiator {
    id: linkInstantiator
    model: root.linksModel

    delegate: ShapePath {
      required property var model

      // portPos() goes through mapToItem(), which the binding engine can't
      // track, so each endpoint reads the layout state it depends on itself.
      function endpoint(serial) {
        var _deps = [root.graphView.positionRevision, root.graphView.offsetX,
          root.graphView.offsetY, root.graphView.zoomLevel]
        return root.graphView.portPos(serial)
      }
      property var fromPos: endpoint(model.outputPortSerial)
      property var toPos: endpoint(model.inputPortSerial)
      property var ctrl: GeometryUtils.linkControlPoints(fromPos.x, fromPos.y, toPos.x, toPos.y)
      // A handle can be briefly missing mid split/combine.
      property bool hasEndpoints: {
        var _dep = root.graphView.positionRevision
        return !!root.graphView.portHandles[model.outputPortSerial]
          && !!root.graphView.portHandles[model.inputPortSerial]
      }

      strokeColor: model.state === "active" ? Commons.Color.accent : Commons.Color.muted
      strokeWidth: hasEndpoints ? 2 : 0
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      startX: fromPos.x
      startY: fromPos.y

      PathCubic {
        x: toPos.x
        y: toPos.y
        control1X: ctrl.c1x
        control1Y: ctrl.c1y
        control2X: ctrl.c2x
        control2Y: ctrl.c2y
      }
    }

    onObjectAdded: root.rebuildLinkPaths()
    onObjectRemoved: root.rebuildLinkPaths()
  }

  // Click-to-disconnect hit-testing is in GraphView's panArea: a MouseArea
  // here would swallow the presses meant for panning.
}
