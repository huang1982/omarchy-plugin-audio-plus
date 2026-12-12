import QtQuick
import QtTest
import "../Model.js" as Model

TestCase {
  name: "Model"

  function g(cp) { return String.fromCodePoint(cp) }
  // A Pipewire node whose properties are bound, as Model.nodeProps expects.
  function bound(props, extra) {
    return Object.assign({ ready: true, properties: props }, extra || {})
  }

  function test_streamKinds() {
    verify(Model.isPlaybackStream({ isStream: true, isSink: true }))
    verify(!Model.isPlaybackStream({ isStream: true, isSink: false }))
    verify(!Model.isPlaybackStream({ isStream: false, isSink: true }))
    verify(!Model.isPlaybackStream(null))
    verify(Model.isRecordingStream({ isStream: true, isSink: false }))
    verify(Model.isRecordingStream({ isStream: true }))
    verify(!Model.isRecordingStream({ isStream: true, isSink: true }))
    verify(!Model.isRecordingStream(null))
  }

  function test_isInternalStreamName() {
    verify(Model.isInternalStreamName("quickshell"))
    verify(Model.isInternalStreamName("omarchy_speaker_tuning.output"))
    verify(!Model.isInternalStreamName("firefox"))
    verify(!Model.isInternalStreamName(undefined))
  }

  function test_nodeProps() {
    compare(Model.nodeProps(bound({ a: 1 })), { a: 1 })
    compare(Model.nodeProps({ ready: false, properties: { a: 1 } }), {})
    compare(Model.nodeProps(null), {})
  }

  function test_isEventRoleStream() {
    verify(Model.isEventRoleStream(bound({ "module-stream-restore.id": "sink-input-by-media-role:event" })))
    verify(Model.isEventRoleStream(bound({ "module-stream-restore.id": "source-output-by-media-role:x" })))
    verify(!Model.isEventRoleStream(bound({ "module-stream-restore.id": "sink-input-by-application-name:x" })))
    verify(!Model.isEventRoleStream({ ready: false }))
  }

  function test_nodeSerial() {
    compare(Model.nodeSerial(bound({ "object.serial": 42 })), "42")
    compare(Model.nodeSerial(bound({})), "")
    compare(Model.nodeSerial(null), "")
  }

  function test_parseJsonArray() {
    compare(Model.parseJsonArray("[1,2]"), [1, 2])
    compare(Model.parseJsonArray("{}"), [])
    compare(Model.parseJsonArray("not json"), [])
  }

  function test_parseStreamRouting() {
    compare(Model.parseStreamRouting('[{"index":5,"sink":3},{"index":6},{"sink":1},null]', "sink"), { "5": "3" })
  }

  function test_parseStreamClientMap() {
    compare(Model.parseStreamClientMap('[{"index":5,"client":7},{"index":6,"client":null},{"index":8}]'),
      { "5": true, "6": false, "8": false })
  }

  function test_showModes() {
    compare(Model.normalizeStreamShowMode("all"), "all")
    compare(Model.normalizeStreamShowMode("bogus"), "apps")
    compare(Model.cycleStreamShowMode("apps", 1), "all")
    compare(Model.cycleStreamShowMode("all", 1), "virtual")
    compare(Model.cycleStreamShowMode("virtual", 1), "apps")
    compare(Model.cycleStreamShowMode("apps", -1), "virtual")
    compare(Model.cycleStreamShowMode("bogus", 1), "all")
    compare(Model.streamShowModeLabel("all"), "全部")
    compare(Model.streamShowModeLabel("virtual"), "虚拟")
    compare(Model.streamShowModeLabel("x"), "应用")
  }

  function test_streamFilterConfig() {
    compare(Model.parseStreamFilterConfig('{"playback":"all","recording":"bad"}'), { playback: "all", recording: "apps" })
    compare(Model.parseStreamFilterConfig("garbage"), { playback: "apps", recording: "apps" })
    compare(Model.parseStreamFilterConfig(Model.serializeStreamFilterConfig("virtual", "all")),
      { playback: "virtual", recording: "all" })
  }

  function test_isAudioSource() {
    verify(Model.isAudioSource({ audio: {} }))
    verify(Model.isAudioSource({ type: "AudioSource" }))
    verify(!Model.isAudioSource({ type: "AudioSink" }))
    verify(!Model.isAudioSource(null))
  }

  function test_listSnapshot() {
    var list = [1, 2]
    var copy = Model.listSnapshot(list)
    compare(copy, [1, 2])
    verify(copy !== list)
    compare(Model.listSnapshot(null), [])

    // With the live node list, a node destroyed since the list was read is
    // dropped: its object is gone, and a Repeater enumerating it crashed the
    // shell (QQmlDelegateModel::variantValue).
    var a = { id: 1 }
    var b = { id: 2 }
    var nodes = [null, a]
    compare(Model.listSnapshot([a, b], nodes), [a])
    compare(Model.listSnapshot([b], nodes), [])
    verify(Model.isLiveNode(a, nodes))
    verify(!Model.isLiveNode(b, nodes))
    verify(!Model.isLiveNode(null, nodes))
    verify(!Model.isLiveNode(a, null))
  }

  function test_parseSinkAvailability() {
    compare(Model.parseSinkAvailability("a\t1\nb\t0\n\nc\n"), { a: true, b: false })
    compare(Model.parseSinkAvailability(""), {})
  }

  function test_friendlyDeviceLabel() {
    compare(Model.friendlyDeviceLabel("sof-soundwire Speaker Output"), "Speaker")
    compare(Model.friendlyDeviceLabel("Built-in Audio Analog Stereo"), "Analog Stereo")
    compare(Model.friendlyDeviceLabel("Digital Microphones Input"), "Digital 麦克风")
    compare(Model.friendlyDeviceLabel(undefined), "")
  }

  function test_nodeLabel() {
    compare(Model.nodeLabel(null), "未知")
    compare(Model.nodeLabel({ nickname: "USB Output" }), "USB")
    compare(Model.nodeLabel({ description: "Built-in Audio Analog Stereo", name: "x" }), "Analog Stereo")
    compare(Model.nodeLabel({ name: "alsa_output.x" }), "alsa_output.x")
    compare(Model.nodeLabel(bound({ "node.nick": "Nick" }, { name: "n" })), "Nick")
  }

  function test_nodeTextBlob() {
    compare(Model.nodeTextBlob(bound({ x: "D" }, { name: "A", description: "B", nickname: "C" }), ["x"]), "a b c d")
  }

  function test_isHeadphones() {
    verify(Model.isHeadphones({ name: "bluez_output.AirPods_Pro" }))
    verify(Model.isHeadphones({ description: "USB Headset" }))
    verify(!Model.isHeadphones({ name: "speakers" }))
    verify(!Model.isHeadphones(null))
  }

  function test_sinkGlyph() {
    compare(Model.sinkGlyph(null), g(0xF04C3))
    compare(Model.sinkGlyph({ description: "Headphones" }), g(0xF02CB))
    compare(Model.sinkGlyph({ description: "Bluetooth Speaker" }), g(0xF00AF))
    compare(Model.sinkGlyph({ name: "alsa_output.pci.hdmi-stereo" }), g(0xF0379))
    compare(Model.sinkGlyph({ name: "speaker" }), g(0xF04C3))
  }

  function test_sourceGlyph() {
    compare(Model.sourceGlyph(null), g(0xF036C))
    compare(Model.sourceGlyph({ description: "Headset Microphone" }), g(0xF02CB))
    compare(Model.sourceGlyph({ description: "Bluetooth mic" }), g(0xF00AF))
    compare(Model.sourceGlyph({ name: "webcam" }), g(0xF0100))
    compare(Model.sourceGlyph({ name: "mic" }), g(0xF036C))
  }

  function test_streamLabelHelpers() {
    compare(Model.friendlyStreamLabel("spotify"), "Spotify")
    compare(Model.friendlyStreamLabel(" Firefox "), "Firefox")
    compare(Model.friendlyStreamLabel(""), "")
    compare(Model.streamLabelKey(" AbC "), "abc")
    verify(Model.streamLabelIsGeneric("Audio-Src "))
    verify(!Model.streamLabelIsGeneric("firefox"))
    compare(Model.rawStreamLabel(bound({ "application.name": "Firefox" }, { description: "d" })), "Firefox")
    compare(Model.rawStreamLabel({ description: "d", name: "n" }), "d")
    compare(Model.rawStreamLabel(null), "")
  }

  function test_mprisPlayerHelpers() {
    compare(Model.mprisPlayerLabel({ identity: "spotify" }), "Spotify")
    compare(Model.mprisPlayerLabel({ desktopEntry: "vlc" }), "vlc")
    compare(Model.mprisPlayerLabel(null), "")
    verify(Model.mprisPlayerIsProxy({ dbusName: "org.mpris.MediaPlayer2.playerctld" }))
    verify(Model.mprisPlayerIsProxy({ desktopEntry: "playerctld" }))
    verify(!Model.mprisPlayerIsProxy({ dbusName: "org.mpris.MediaPlayer2.spotify" }))
  }

  function test_streamRepresentsMprisPlayer() {
    verify(Model.streamRepresentsMprisPlayer("spotify", "Spotify"))
    verify(Model.streamRepresentsMprisPlayer("Brave", "Brave Browser"))
    verify(!Model.streamRepresentsMprisPlayer("Firefox", "Spotify"))
    verify(!Model.streamRepresentsMprisPlayer("", "Spotify"))
  }

  function test_mprisLabelsFor() {
    var always = function() { return true }
    compare(Model.mprisLabelsFor([{ identity: "Spotify", isPlaying: true }, { identity: "Firefox", canPlay: true }], always), "Spotify")
    compare(Model.mprisLabelsFor([{ identity: "A", isPlaying: true }, { identity: "B", isPlaying: true }], always), "")
    compare(Model.mprisLabelsFor([{ identity: "playerctld", desktopEntry: "playerctld", isPlaying: true }], always), "playerctld")
    compare(Model.mprisLabelsFor([{ identity: "Idle" }], always), "")
    compare(Model.mprisLabelsFor(null, always), "")
  }

  function test_matchingAndUnmatchedMprisLabels() {
    var spotify = [{ identity: "Spotify", isPlaying: true }]
    compare(Model.matchingMprisStreamLabel("spotify", spotify), "Spotify")
    compare(Model.matchingMprisStreamLabel("audio-src", spotify), "")
    compare(Model.unmatchedMprisStreamLabel("audio-src", spotify, []), "Spotify")
    compare(Model.unmatchedMprisStreamLabel("audio-src", spotify, [{ description: "Spotify" }]), "")
    compare(Model.unmatchedMprisStreamLabel("firefox", spotify, []), "")
  }

  function test_streamLabel() {
    var spotify = [{ identity: "Spotify", isPlaying: true }]
    compare(Model.streamLabel(null, [], []), "音频流")
    compare(Model.streamLabel(bound({ "module-stream-restore.id": "sink-input-by-media-role:event" }), [], []), "系统声音")
    compare(Model.streamLabel({ description: "spotify" }, [], []), "Spotify")
    compare(Model.streamLabel({ description: "audio-src" }, spotify, []), "Spotify")
    compare(Model.streamLabel({}, [], []), "Stream")
  }

  function test_streamRepresentsPlayer() {
    var player = { identity: "Spotify", isPlaying: true }
    verify(Model.streamRepresentsPlayer({ description: "Spotify" }, player, [player], []))
    verify(Model.streamRepresentsPlayer({ description: "audio-src" }, player, [player], []))
    verify(!Model.streamRepresentsPlayer({ description: "Firefox" }, player, [player], []))
    verify(!Model.streamRepresentsPlayer({ description: "Spotify" }, null, [], []))
  }

  function test_activeMprisPlayer() {
    var paused = { identity: "Firefox", isPlaying: false, canPlay: true }
    var playing = { identity: "Spotify", isPlaying: true, canPlay: true }
    compare(Model.activeMprisPlayer([paused, playing]), playing)
    compare(Model.activeMprisPlayer([paused]), paused)
    compare(Model.activeMprisPlayer([]), null)
    compare(Model.activeMprisPlayer(null), null)
    compare(Model.activeMprisPlayer([null, { identity: "x" }]), null)
  }

  function test_cardGlyph() {
    compare(Model.cardGlyph({ "device.bus": "bluetooth" }), g(0xF00AF))
    compare(Model.cardGlyph({ "device.form_factor": "headset" }), g(0xF02CB))
    compare(Model.cardGlyph({ "device.description": "HDMI" }), g(0xF0379))
    compare(Model.cardGlyph({}), g(0xF08AE))
  }

  function test_parseCards() {
    var raw = JSON.stringify([
      {
        name: "alsa_card.usb",
        properties: { "device.description": "USB Audio 4x4" },
        active_profile: "pro-audio",
        profiles: {
          off: { description: "Off", available: true },
          x: { description: "X", available: false },
          "pro-audio": { description: "Pro Audio" }
        }
      },
      { properties: {} }
    ])
    compare(Model.parseCards(raw), [{
      name: "alsa_card.usb", label: "USB Audio 4x4", glyph: g(0xF08AE), activeProfile: "pro-audio",
      profiles: [{ name: "off", label: "Off" }, { name: "pro-audio", label: "Pro Audio" }]
    }])
    compare(Model.parseCards("nope"), [])
  }
  function test_isBluetoothSink() {
    verify(Model.isBluetoothSink({ name: "bluez_output.11_22_33_44_55_66.1" }))
    verify(Model.isBluetoothSink({ name: "x", ready: true, properties: { "device.bus": "bluetooth" } }))
    verify(!Model.isBluetoothSink({ name: "alsa_output.pci-0000_00_1f.3.hdmi-stereo" }))
    verify(!Model.isBluetoothSink(null))
  }

  function test_isUsbSink() {
    verify(Model.isUsbSink({ name: "alsa_output.usb-Foo-00.analog-stereo" }))
    verify(Model.isUsbSink({ name: "x", ready: true, properties: { "device.bus": "usb" } }))
    verify(!Model.isUsbSink({ name: "alsa_output.pci-0000_00_1f.3.hdmi-stereo" }))
    verify(!Model.isUsbSink(null))
  }

  function test_isVirtualSurroundSink() {
    verify(Model.isVirtualSurroundSink({ name: "virtual_4.0_sink" }))
    // The loopback's playback half is not the sink the surround config targets.
    verify(!Model.isVirtualSurroundSink({ name: "virtual_4.0_sink.output" }))
    verify(!Model.isVirtualSurroundSink(null))
  }

  function test_surroundSinkChoices() {
    var bt = { name: "bluez_output.11_22_33_44_55_66.1", audio: {} }
    var hdmi = { name: "alsa_output.pci-0000_00_1f.3.hdmi-stereo", audio: {} }
    var usb = { name: "alsa_output.usb-X-00.analog-stereo", audio: {} }
    var virt = { name: "virtual_4.0_sink", audio: {} }
    var mic = { name: "alsa_input.pci-0000_00_1f.3.analog-stereo", audio: {} }
    var noAudio = { name: "alsa_output.pci-0000_00_1f.3.pro-audio" }
    var nodes = [null, bt, hdmi, usb, virt, mic, noAudio]

    // Front output: wired, not the virtual sink, not Bluetooth.
    compare(Model.surroundMainSinkChoices(nodes), [hdmi, usb])
    compare(Model.surroundBluetoothSinkChoices(nodes), [bt])
    // Extra outputs (center/LFE) may use anything but the main sink.
    compare(Model.surroundExtraSinkChoices(nodes, hdmi.name), [usb])
    compare(Model.surroundExtraSinkChoices(nodes, ""), [hdmi, usb])
    compare(Model.surroundMainSinkChoices(null), [])
    compare(Model.surroundBluetoothSinkChoices(undefined), [])
  }
}
