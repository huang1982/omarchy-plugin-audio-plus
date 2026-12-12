import QtQuick
import QtTest
import "../Model.js" as Model
import "../panel/Devices.js" as Devices

TestCase {
  name: "Devices"

  function g(cp) { return String.fromCodePoint(cp) }

  // Built fresh per test: the list helpers compare nodes by identity.
  function fx() {
    var f = {
      sinkA: { id: 1, name: "alsa_output.a", isSink: true, isStream: false, audio: { volume: 0.5 } },
      sinkB: { id: 2, name: "alsa_output.b", isSink: true, isStream: false, audio: {} },
      src: { id: 3, name: "alsa_input.mic", isSink: false, isStream: false, audio: {} },
      qsMeter: { id: 4, name: "quickshell", isSink: false, isStream: false, audio: {} },
      play: { id: 5, name: "firefox", isSink: true, isStream: true },
      playInternal: { id: 6, name: "quickshell", isSink: true, isStream: true },
      rec: { id: 7, name: "obs", isSink: false, isStream: true },
      // A sink PipeWire has already torn down: not in `nodes` below.
      gone: { id: 9, name: "bluez_output.dead", isSink: true, isStream: false, audio: {} }
    }
    // null entries happen while Pipewire.nodes updates.
    f.nodes = [null, f.sinkA, f.sinkB, f.src, f.qsMeter, f.play, f.playInternal, f.rec]
    return f
  }

  function test_filterNodes() {
    var f = fx()
    compare(Devices.filterNodes(f.nodes, function(n) { return n.id > 6 }), [f.rec])
  }

  function test_candidates() {
    var f = fx()
    compare(Devices.candidateSinks(f.nodes), [f.sinkA, f.sinkB])
    compare(Devices.candidateSources(f.nodes), [f.src])
    compare(Devices.appStreams(f.nodes, Model.isPlaybackStream), [f.play])
    compare(Devices.appStreams(f.nodes, Model.isRecordingStream), [f.rec])
  }

  function test_sinkAvailable() {
    var f = fx()
    verify(Devices.sinkAvailable(f.sinkB, { "alsa_output.b": false }, false))
    verify(!Devices.sinkAvailable(f.sinkB, { "alsa_output.b": false }, true))
    verify(Devices.sinkAvailable(f.sinkA, { "alsa_output.b": false }, true))
    verify(Devices.sinkAvailable(null, {}, true))
  }

  function test_withDefaultFirst() {
    var f = fx()
    var withB = Devices.withDefaultFirst([f.sinkA], f.sinkB)
    verify(withB[0] === f.sinkB && withB[1] === f.sinkA)
    compare(Devices.withDefaultFirst([f.sinkA, f.sinkB], f.sinkB).length, 2)
    compare(Devices.withDefaultFirst([f.sinkA], null).length, 1)
  }

  function test_availableSinks() {
    var f = fx()
    var unavailableB = { "alsa_output.b": false }
    var onlyA = Devices.availableSinks([f.sinkA, f.sinkB], f.sinkA, unavailableB, true)
    verify(onlyA.length === 1 && onlyA[0] === f.sinkA)
    // The default always shows, even when reported unavailable.
    var defaultB = Devices.availableSinks([f.sinkA, f.sinkB], f.sinkB, unavailableB, true)
    verify(defaultB.length === 2 && defaultB[0] === f.sinkB && defaultB[1] === f.sinkA)
    compare(Devices.availableSinks([f.sinkA, f.sinkB], f.sinkA, unavailableB, false).length, 2)
  }

  function test_retainLive() {
    var f = fx()
    compare(Devices.retainLive([f.sinkA, f.sinkB], f.nodes), [f.sinkA, f.sinkB])
    // A node PipeWire has destroyed must never reach a Repeater model.
    compare(Devices.retainLive([f.sinkA, f.gone], f.nodes), [f.sinkA])
    compare(Devices.retainLive([null], f.nodes), [])
    compare(Devices.retainLive(null, f.nodes), [])
  }

  function test_orCached() {
    var f = fx()
    verify(Devices.orCached([], [f.sinkA], f.nodes)[0] === f.sinkA)
    verify(Devices.orCached([f.sinkB], [f.sinkA], f.nodes)[0] === f.sinkB)
    // The cache outlives its nodes: only the live ones survive the fallback.
    compare(Devices.orCached([], [f.gone], f.nodes), [])
    verify(Devices.orCached([], [f.gone, f.sinkB], f.nodes)[0] === f.sinkB)
  }

  function test_volumeSink() {
    var f = fx()
    verify(Devices.volumeSink(f.nodes, f.sinkA, "") === f.sinkA)
    verify(Devices.volumeSink(f.nodes, f.sinkA, "alsa_output.a") === f.sinkA)
    verify(Devices.volumeSink(f.nodes, f.sinkA, "alsa_output.b") === f.sinkB)
    verify(Devices.volumeSink(f.nodes, f.sinkA, "missing") === f.sinkA)
    compare(Devices.volumeSink(f.nodes, null, "alsa_output.b"), null)
  }

  function test_outputIcon() {
    var f = fx()
    compare(Devices.GLYPH_MUTED, "")
    compare(Devices.GLYPH_HEADPHONES, g(0xF02CB))
    compare(Devices.outputIcon(null, false, 0.5), "")
    compare(Devices.outputIcon({ name: "headphones", audio: {} }, false, 0.5), g(0xF02CB))
    compare(Devices.outputIcon(f.sinkA, true, 0.5), "")
    compare(Devices.outputIcon(f.sinkA, false, 0.7), "")
    compare(Devices.outputIcon(f.sinkA, false, 0.5), "")
    compare(Devices.outputIcon(f.sinkA, false, 0.1), "")
    compare(Devices.outputIcon(f.sinkA, false, 0), "")
  }

  function test_profileOptions() {
    compare(Devices.profileOptions({ profiles: [{ name: "a", label: "A" }] }), [{ value: "a", label: "A" }])
    compare(Devices.profileOptions({}), [])
  }
}
