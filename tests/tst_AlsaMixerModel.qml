import QtQuick
import QtTest
import "../alsa/AlsaMixerModel.js" as AlsaMixerModel
import "fixtures/Captures.js" as Captures

TestCase {
  name: "AlsaMixerModel"

  readonly property string cardsText:
    " 0 [PCH            ]: HDA-Intel - HDA Intel PCH\n" +
    "                      HDA Intel PCH at 0xf7f10000 irq 32\n" +
    " 1 [USB44          ]: USB-Audio - USB Audio 4x4\n" +
    "                      Generic USB Audio 4x4 at usb-0000:00:00.0-1, high speed\n"

  readonly property string controlsText: [
    "Simple mixer control 'Master',0",
    "  Capabilities: pvolume pswitch",
    "  Playback channels: Front Left - Front Right",
    "  Limits: Playback 0 - 87",
    "  Mono:",
    "  Front Left: Playback 44 [50%] [-32.25dB] [on]",
    "  Front Right: Playback 87 [100%] [0.00dB] [off]",
    "Simple mixer control 'Capture',0",
    "  Capabilities: cvolume cswitch",
    "  Capture channels: Front Left - Front Right",
    "  Limits: Capture 0 - 63",
    "  Front Left: Capture 0 [0%] [-17.25dB] [off]",
    "  Front Right: Capture 0 [0%] [-17.25dB] [off]",
    "Simple mixer control 'Input Source',0",
    "  Capabilities: cenum",
    "  Items: 'Front Mic' 'Rear Mic' 'Line'",
    "  Item0: 'Rear Mic'",
    "Simple mixer control 'Beep',1",
    "  Capabilities: pswitch",
    "  Mono: Playback [on]",
    "Simple mixer control 'PCM',0",
    "  Capabilities: volume",
    "  Mono: 63 [100%] [0.00dB] [on]",
    "Simple mixer control 'Nothing',0",
    "  Capabilities: pvolume"
  ].join("\n")

  function test_parseCards() {
    compare(AlsaMixerModel.parseCards(cardsText), [
      { index: 0, id: "PCH", name: "HDA Intel PCH", longName: "HDA Intel PCH at 0xf7f10000 irq 32" },
      { index: 1, id: "USB44", name: "USB Audio 4x4", longName: "Generic USB Audio 4x4 at usb-0000:00:00.0-1, high speed" }
    ])
    verify(AlsaMixerModel.parseCards(Captures.procAsoundCards).length > 0)
  }

  function test_pickCardAndCardById() {
    var cards = AlsaMixerModel.parseCards(cardsText)
    compare(AlsaMixerModel.pickCard(cards, "USB44"), "USB44")
    compare(AlsaMixerModel.pickCard(cards, "gone"), "PCH")
    compare(AlsaMixerModel.pickCard([{ id: "Loopback" }, { id: "X" }], ""), "X")
    compare(AlsaMixerModel.pickCard([{ id: "Loopback" }], ""), "Loopback")
    compare(AlsaMixerModel.pickCard([], "x"), "")
    compare(AlsaMixerModel.cardById(cards, "USB44").index, 1)
    compare(AlsaMixerModel.cardById(cards, "nope"), null)
  }

  function test_readingHelpers() {
    var d = AlsaMixerModel.newDirection()
    compare(d, { percent: -1, db: "", on: null, channels: 0 })
    AlsaMixerModel.addReading(d, "50", "-3dB", "on")
    AlsaMixerModel.addReading(d, "20", "x", "off")
    compare(d, { percent: 50, db: "-3dB", on: true, channels: 2 })
    var off = AlsaMixerModel.newDirection()
    AlsaMixerModel.addReading(off, undefined, undefined, "off")
    compare(off.on, false)
    verify(AlsaMixerModel.isMetaLine("Limits: Playback 0 - 87"))
    verify(!AlsaMixerModel.isMetaLine("Front Left: Playback 1 [1%]"))
    compare(AlsaMixerModel.parseQuoted(" 'a' 'b c'"), ["a", "b c"])
  }

  function test_readChannelLine() {
    var ctl = { playback: AlsaMixerModel.newDirection(), capture: AlsaMixerModel.newDirection() }
    AlsaMixerModel.readChannelLine(ctl, "Front Left: Playback 0 [0%] [off] Capture 0 [0%] [on]")
    compare(ctl.playback.percent, 0)
    compare(ctl.playback.on, false)
    compare(ctl.capture.on, true)
  }

  function test_capsAndFinalize() {
    verify(AlsaMixerModel.hasCap({ caps: ["pvolume"] }, ["volume", "pvolume"]))
    verify(!AlsaMixerModel.hasCap({ caps: [] }, ["volume"]))
    var ctl = { name: "PCM", index: 2, caps: ["pvolume"], playback: { percent: 10, db: "", on: null, channels: 1 },
      capture: AlsaMixerModel.newDirection(), enumItems: [], enumCurrent: "" }
    AlsaMixerModel.finalize(ctl)
    verify(ctl.hasPlaybackVolume)
    verify(!ctl.hasPlaybackSwitch)
    compare(ctl.key, "PCM,2")
    compare(ctl.label, "PCM 3")
    compare(AlsaMixerModel.controlSpec({ name: "Master", index: 0 }), "Master,0")
  }

  function test_parseControls() {
    var controls = AlsaMixerModel.parseControls(controlsText)
    compare(controls.map(function(c) { return c.label }), ["Master", "Capture", "Input Source", "Beep 2", "PCM"])
    compare(controls[0].playback, { percent: 100, db: "0.00dB", on: true, channels: 2 })
    verify(controls[0].hasPlaybackVolume && controls[0].hasPlaybackSwitch)
    compare(controls[1].capture.on, false)
    verify(controls[1].hasCaptureVolume && controls[1].hasCaptureSwitch)
    compare(controls[2].enumItems, ["Front Mic", "Rear Mic", "Line"])
    compare(controls[2].enumCurrent, "Rear Mic")
    verify(controls[2].isEnum)
    verify(controls[3].hasPlaybackSwitch && !controls[3].hasPlaybackVolume)
    compare(controls[4].playback.percent, 100)

    var real = AlsaMixerModel.parseControls(Captures.amixerScontents)
    verify(real.length > 0)
    for (var i = 0; i < real.length; i++) verify(real[i].key.indexOf(",") > 0)
  }

  function test_args() {
    var master = { key: "Master,0" }
    compare(AlsaMixerModel.volumeArgs(1, master, "playback", 104.6),
      ["amixer", "-q", "-M", "-c", "1", "sset", "Master,0", "100%", "playback"])
    compare(AlsaMixerModel.volumeArgs(1, master, "capture", -3)[7], "0%")
    compare(AlsaMixerModel.switchArgs(1, { key: "Capture,0" }, "capture", true),
      ["amixer", "-q", "-c", "1", "sset", "Capture,0", "cap"])
    compare(AlsaMixerModel.switchArgs(1, master, "playback", false)[6], "mute")
    compare(AlsaMixerModel.switchArgs(1, master, "playback", true)[6], "unmute")
    compare(AlsaMixerModel.switchArgs(1, master, "capture", false)[6], "nocap")
    compare(AlsaMixerModel.enumArgs(0, { key: "Input Source,0" }, "Line"),
      ["amixer", "-q", "-c", "0", "sset", "Input Source,0", "Line"])
  }

  function test_cycleEnum() {
    compare(AlsaMixerModel.cycleEnum({ enumItems: ["a", "b", "c"], enumCurrent: "c" }, 1), "a")
    compare(AlsaMixerModel.cycleEnum({ enumItems: ["a", "b", "c"], enumCurrent: "a" }, -1), "c")
    compare(AlsaMixerModel.cycleEnum({ enumItems: ["a", "b"], enumCurrent: "?" }, 1), "b")
    compare(AlsaMixerModel.cycleEnum({ enumItems: [], enumCurrent: "" }, 1), "")
  }

  function test_eventTouchesCard() {
    verify(AlsaMixerModel.eventTouchesCard("node hw:2, #4 (2,0,0,PCM Playback Volume,0) VALUE", 2))
    verify(!AlsaMixerModel.eventTouchesCard("node hw:2, #4 (2,0,0,PCM Playback Volume,0) VALUE", 1))
  }

  function test_rows() {
    var rows = AlsaMixerModel.flattenRows(AlsaMixerModel.parseControls(controlsText))
    compare(rows.map(function(r) { return r.type + ":" + r.direction }),
      ["volume:playback", "volume:capture", "enum:", "switch:playback", "volume:playback"])
    compare(AlsaMixerModel.rowReading(rows[1]), rows[1].ctl.capture)
    compare(AlsaMixerModel.rowReading(rows[0]), rows[0].ctl.playback)
    verify(AlsaMixerModel.rowHasSwitch(rows[0]))
    verify(!AlsaMixerModel.rowHasSwitch(rows[2]))
  }
}
