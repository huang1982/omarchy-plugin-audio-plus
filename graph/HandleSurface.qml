import QtQuick
import qs.Commons
import qs.Commons as Commons
import "PortColors.js" as PortColors

// The look shared by a port's dot and a stereo pair's pill, so the two
// read as one family: same radius rule, stroke, emphasis ring and target
// glow, and one muted fill per direction. Idle surfaces have no outline; a
// dot on a pill is set apart by a ring of the node's background. Corners
// follow Hyprland's rounding like the node boxes do, capped at a full
// circle/capsule; square with rounding 0.
Rectangle {
  id: root

  required property string direction
  property bool pill: false
  // A dot sitting on a pill: a background-colored ring separates it.
  property bool separated: false
  // Hovered, or part of the drag in progress.
  property bool emphasized: false
  // Where the pending drop would land.
  property bool targeted: false

  readonly property color directionColor: PortColors.forDirection(direction)
  // Share of the port color in the fill, the rest being the node's
  // background: muted, so handles don't shout over the node's text.
  readonly property real colorShare: 0.8

  function mixed(base, tint, share) {
    return Qt.rgba(base.r + (tint.r - base.r) * share, base.g + (tint.g - base.g) * share,
      base.b + (tint.b - base.b) * share, 1)
  }

  radius: Math.min(Style.cornerRadius, width / 2, height / 2)
  color: mixed(Commons.Color.popups.background, directionColor, colorShare)
  border.width: emphasized || targeted || separated ? 2 : 0
  border.color: emphasized || targeted ? Commons.Color.popups.text : Commons.Color.popups.background
  scale: targeted && !pill ? 1.25 : 1

  Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

  Rectangle {
    id: glow
    z: -1
    anchors.centerIn: parent
    readonly property real spread: Style.space(4)
    width: parent.width + spread * 2
    height: parent.height + spread * 2
    // Concentric with the surface, so square stays square.
    radius: root.radius > 0 ? Math.min(root.radius + spread, width / 2, height / 2) : 0
    color: root.directionColor
    opacity: root.targeted ? 0.35 : 0

    Behavior on opacity { NumberAnimation { duration: 90 } }
  }
}
