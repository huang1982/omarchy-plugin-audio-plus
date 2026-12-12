import QtQuick
import QtTest
import "../graph/GeometryUtils.js" as GeometryUtils

TestCase {
  name: "GeometryUtils"

  function test_linkControlPoints() {
    compare(GeometryUtils.linkControlPoints(0, 0, 100, 0), { c1x: 50, c1y: 0, c2x: 50, c2y: 0 })
    compare(GeometryUtils.linkControlPoints(0, 0, 10, 0), { c1x: 40, c1y: 0, c2x: -30, c2y: 0 })
    compare(GeometryUtils.linkControlPoints(0, 0, 1000, 5), { c1x: 160, c1y: 0, c2x: 840, c2y: 5 })
  }

  function test_cubicPointAt() {
    compare(GeometryUtils.cubicPointAt(0, 0, 0, 1, 1, 2, 2, 3, 3), { x: 0, y: 0 })
    compare(GeometryUtils.cubicPointAt(1, 0, 0, 1, 1, 2, 2, 3, 3), { x: 3, y: 3 })
  }

  function test_distanceToSegment() {
    compare(GeometryUtils.distanceToSegment(0, 1, 0, 0, 2, 0), 1)
    compare(GeometryUtils.distanceToSegment(3, 0, 0, 0, 2, 0), 1)
    fuzzyCompare(GeometryUtils.distanceToSegment(1, 1, 0, 0, 0, 0), Math.SQRT2, 1e-9)
  }

  function test_distanceToCubic() {
    fuzzyCompare(GeometryUtils.distanceToCubic(50, 10, 0, 0, 50, 0, 50, 0, 100, 0), 10, 1e-6)
    fuzzyCompare(GeometryUtils.distanceToCubic(50, 10, 0, 0, 50, 0, 50, 0, 100, 0, 4), 10, 1e-6)
  }

  function test_zoomAtPoint() {
    compare(GeometryUtils.zoomAtPoint(100, 100, 0, 0, 1, 2), { x: -100, y: -100 })
    compare(GeometryUtils.zoomAtPoint(50, 50, 10, 10, 2, 2), { x: 10, y: 10 })
  }

  function test_resolveOverlaps() {
    var pinnedA = { key: "a", x: 0, y: 0, w: 10, h: 10, pinned: true }
    compare(GeometryUtils.resolveOverlaps([pinnedA, { key: "b", x: 5, y: 0, w: 10, h: 10 }], 0), { b: { x: 10, y: 0 } })
    compare(GeometryUtils.resolveOverlaps([{ key: "a", x: 0, y: 0, w: 10, h: 10 }, { key: "b", x: 5, y: 0, w: 10, h: 10 }], 0),
      { a: { x: -2, y: 0 }, b: { x: 8, y: 0 } })
    compare(GeometryUtils.resolveOverlaps([pinnedA, { key: "b", x: 50, y: 0, w: 10, h: 10 }], 0), {})
    compare(GeometryUtils.resolveOverlaps([pinnedA, { key: "b", x: 5, y: 0, w: 10, h: 10, pinned: true }], 0), {})
  }

  function test_distanceToRect() {
    compare(GeometryUtils.distanceToRect(5, 5, 0, 0, 10, 10), 0)
    compare(GeometryUtils.distanceToRect(13, 14, 0, 0, 10, 10), 5)
  }
}
