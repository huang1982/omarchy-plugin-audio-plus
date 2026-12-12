import QtQuick
import QtTest
import "../panel/Streams.js" as Streams

TestCase {
  name: "Streams"

  function g(cp) { return String.fromCodePoint(cp) }
  function stream(serial, withAudio) {
    var n = { ready: true, properties: { "object.serial": serial } }
    if (withAudio) n.audio = {}
    return n
  }

  // 1 is an app, 2 is virtual, 3 is listed but not classified, 4 is unknown.
  readonly property var pactl: ({ isClient: { "1": true, "2": false }, covered: { "1": true, "2": true, "3": true } })

  function test_visibleForShowMode() {
    verify(Streams.visibleForShowMode("1", "apps", pactl))
    verify(!Streams.visibleForShowMode("2", "apps", pactl))
    verify(Streams.visibleForShowMode("2", "virtual", pactl))
    verify(!Streams.visibleForShowMode("1", "virtual", pactl))
    verify(Streams.visibleForShowMode("3", "apps", pactl))
    verify(!Streams.visibleForShowMode("3", "virtual", pactl))
    verify(Streams.visibleForShowMode("4", "all", pactl))
  }

  // Before pactl's first read, streams stay hidden (except in All) rather
  // than appearing and then being filtered away.
  function test_hiddenUntilClassified() {
    var empty = { isClient: {}, covered: {} }
    verify(!Streams.visibleForShowMode("4", "apps", empty))
    verify(!Streams.visibleForShowMode("4", "virtual", empty))
    verify(Streams.visibleForShowMode("4", "all", empty))
  }

  function test_shownStreams() {
    var app = stream(1, true), noAudio = stream(1, false), virtual = stream(2, true)
    compare(Streams.shownStreams([app, noAudio, virtual], "apps", pactl), [app])
    compare(Streams.shownStreams([app, noAudio, virtual], "all", pactl), [app, virtual])
  }

  function test_routing() {
    var a = { name: "a", ready: true, properties: { "object.serial": 76 } }
    var b = { name: "b", description: "Built-in Audio Analog Stereo", ready: true, properties: { "object.serial": 77 } }
    compare(Streams.routingOptions([b]), [{ value: "b", label: "Analog Stereo" }])
    compare(Streams.routingValue(stream(5), { "5": "77" }, [a, b]), "b")
    compare(Streams.routingValue(stream(5), { "5": "99" }, [a, b]), "")
    compare(Streams.routingValue(stream(6), { "5": "77" }, [a, b]), "")
    compare(Streams.routingValue({}, { "5": "77" }, [a, b]), "")
    compare(Streams.routingValue(null, {}, [a]), "")
    compare(Streams.targetByName([a, b], "b"), b)
    compare(Streams.targetByName([a, b], "z"), null)
  }

  function test_rowGlyph() {
    compare(Streams.GLYPH_STREAM, g(0xF057E))
    compare(Streams.GLYPH_STREAM_MUTED, g(0xF075F))
    compare(Streams.rowGlyph("playback", null, true), g(0xF075F))
    compare(Streams.rowGlyph("recording", null, false), g(0xF057E))
    compare(Streams.rowGlyph("output", null, false), g(0xF04C3))
    compare(Streams.rowGlyph("input", null, false), g(0xF036C))
  }

  function test_smoothPeak() {
    compare(Streams.smoothPeak(0.2, 0.5), 0.5)
    fuzzyCompare(Streams.smoothPeak(0.5, 0.1), 0.38, 1e-9)
    compare(Streams.smoothPeak(0, 2), 1)
  }
}
