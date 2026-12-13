import QtQuick
import QtTest
import "../panel/Commands.js" as Commands

TestCase {
  name: "Commands"

  function test_setDefaultDeviceArgs() {
    var node = { id: 42, name: "alsa_output.usb" }
    compare(Commands.setDefaultDeviceArgs("output", node, ""), ["omarchy-audio-output-set-default", "42", "alsa_output.usb"])
    compare(Commands.setDefaultDeviceArgs("input", node, ""), ["omarchy-audio-input-set-default", "42", "alsa_output.usb"])
    compare(Commands.setDefaultDeviceArgs("output", node, "my-setter"), ["my-setter", "42", "alsa_output.usb"])
    compare(Commands.setDefaultDeviceArgs("output", { id: 0, name: "x" }, "")[1], "0")
    compare(Commands.setDefaultDeviceArgs("output", { name: "x" }, ""), null)
    compare(Commands.setDefaultDeviceArgs("output", { id: 1 }, ""), null)
    compare(Commands.setDefaultDeviceArgs("output", null, ""), null)
  }

  function test_moveStreamArgs() {
    compare(Commands.moveStreamArgs("playback", "12", "alsa_output.usb"), ["pactl", "move-sink-input", "12", "alsa_output.usb"])
    compare(Commands.moveStreamArgs("recording", "12", "alsa_input.mic"), ["pactl", "move-source-output", "12", "alsa_input.mic"])
    compare(Commands.moveStreamArgs("playback", "", "x"), null)
    compare(Commands.moveStreamArgs("playback", "12", ""), null)
  }

  function test_killStreamArgs() {
    compare(Commands.killStreamArgs("playback", "12"), ["pactl", "kill-sink-input", "12"])
    compare(Commands.killStreamArgs("recording", "12"), ["pactl", "kill-source-output", "12"])
    compare(Commands.killStreamArgs("playback", ""), null)
  }

  function test_setCardProfileArgs() {
    compare(Commands.setCardProfileArgs("alsa_card.usb", "pro-audio"), ["pactl", "set-card-profile", "alsa_card.usb", "pro-audio"])
    compare(Commands.setCardProfileArgs("", "x"), null)
    compare(Commands.setCardProfileArgs("x", ""), null)
  }

  function test_copyArgs() {
    compare(Commands.copyArgs("text"), ["wl-copy", "text"])
    compare(Commands.copyArgs(""), null)
  }

  function test_defaults() {
    compare(Commands.DEFAULT_SETTERS, { output: "omarchy-audio-output-set-default", input: "omarchy-audio-input-set-default" })
  }
  function test_validSurroundSinkName() {
    verify(Commands.validSurroundSinkName("alsa_output.pci-0000_00_1f.3.hdmi-stereo"))
    verify(Commands.validSurroundSinkName("bluez_output.11_22_33_44_55_66.1"))
    verify(Commands.validSurroundSinkName("a@b.c-d_e"))
    // These names end up in a generated pipewire config, so nothing beyond
    // the characters PipeWire itself puts in a node name may pass.
    verify(!Commands.validSurroundSinkName(""))
    verify(!Commands.validSurroundSinkName("has space"))
    verify(!Commands.validSurroundSinkName("quote\"sink"))
    verify(!Commands.validSurroundSinkName("dollar$sign"))
    verify(!Commands.validSurroundSinkName(null))
    verify(!Commands.validSurroundSinkName(42))
    verify(!Commands.validSurroundSinkName(new Array(257).join("a")))
  }

  function test_surroundMode() {
    compare(Commands.surroundMode("separate"), "separate")
    compare(Commands.surroundMode("main"), "main")
    compare(Commands.surroundMode("bogus"), "main")
    compare(Commands.surroundMode(undefined), "main")
  }

  function test_surroundFrontPosition() {
    compare(Commands.surroundFrontPosition(false, false), "[ FL FR ]")
    // The channel the main sink doesn't get to handle is folded into
    // the front loopback so the channelmixer can downmix it.
    compare(Commands.surroundFrontPosition(true, false), "[ FL FR LFE ]")
    compare(Commands.surroundFrontPosition(false, true), "[ FL FR FC ]")
    compare(Commands.surroundFrontPosition(true, true), "[ FL FR ]")
  }

  // The front route's playback.props, isolated: the rear route has the same
  // position line, so a whole-config search would match the wrong block.
  function frontBlock(config) {
    var at = config.indexOf('node.name = "route_front_output"')
    return at < 0 ? "" : config.substring(at, at + 200)
  }

  function test_surroundConfigText() {
    var plain = Commands.surroundConfigText("main", "main")
    verify(plain.indexOf("audio.position = [ FL FR RL RR ]") !== -1)
    verify(plain.indexOf("audio.channels = 4") !== -1)
    verify(plain.indexOf("route_center_capture") === -1)
    verify(plain.indexOf("route_lfe_capture") === -1)
    verify(plain.indexOf('node.name = "virtual_4.0_sink"') !== -1)
    verify(plain.indexOf("channelmix.mix-lfe = true") !== -1)
    // 4.0 keeps the front loopback bit-exact.
    var plainFront = frontBlock(plain)
    verify(plainFront.indexOf("stream.dont-remix = true") !== -1)

    var full = Commands.surroundConfigText("separate", "separate")
    verify(full.indexOf("audio.position = [ FL FR FC LFE RL RR ]") !== -1)
    verify(full.indexOf("audio.channels = 6") !== -1)
    verify(full.indexOf("route_center_capture") !== -1)
    verify(full.indexOf("route_lfe_capture") !== -1)
    // With FC/LFE folded in, the front loopback drops dont-remix so
    // WirePlumber's channelmixer downmixes them into the stereo main sink.
    verify(frontBlock(full).indexOf("stream.dont-remix = true") === -1)

    var centerOnly = Commands.surroundConfigText("separate", "main")
    verify(centerOnly.indexOf("route_center_capture") !== -1)
    verify(centerOnly.indexOf("route_lfe_capture") === -1)
    var bassOnly = Commands.surroundConfigText("main", "separate")
    verify(bassOnly.indexOf("route_lfe_capture") !== -1)
    verify(bassOnly.indexOf("route_center_capture") === -1)
  }

  function test_surroundApplyArgs() {
    var argv = Commands.surroundApplyArgs(
      "alsa_output.pci-0000_00_1f.3.hdmi-stereo", "bluez_output.11_22_33_44_55_66.1",
      150, "main", "", "main", "")
    compare(argv[0], "sh")
    compare(argv[1], "-c")
    verify(argv[2].indexOf("90-omarchy-surround-4.0.conf") !== -1)
    verify(argv[2].indexOf("systemctl --user restart pipewire") !== -1)
    compare(argv[3], "surround-apply")
    compare(argv[4], "alsa_output.pci-0000_00_1f.3.hdmi-stereo")
    compare(argv[5], "bluez_output.11_22_33_44_55_66.1")
    compare(argv[6], "0.150")
    // Center and LFE default to the main sink when not split out.
    compare(argv[7], "alsa_output.pci-0000_00_1f.3.hdmi-stereo")
    compare(argv[8], "alsa_output.pci-0000_00_1f.3.hdmi-stereo")

    // The drop-in carries our marker, a config we did not write is refused
    // instead of silently replaced, the first backup survives re-applying,
    // and a failed restart puts back exactly what was live — the backup is
    // the user's original, so restoring it would lose the latest working
    // configuration.
    verify(argv[2].indexOf("managed-by: huang.audioplus") !== -1)
    verify(argv[2].indexOf("grep -qF") !== -1)
    verify(argv[2].indexOf("exit 3") !== -1)
    verify(argv[2].indexOf('[ ! -e "$conf.bak" ]') !== -1)
    verify(argv[2].indexOf('cp -f "$conf" "$tmpd/live"') !== -1)
    verify(argv[2].indexOf('mv -f "$tmpd/live" "$conf"') !== -1)
    // The rollback must never read the first backup as the fallback.
    verify(argv[2].indexOf('cp -f "$conf.bak" "$conf"') === -1)
    verify(argv[2].indexOf("exit 4") !== -1)
    // The restart is followed by waiting for the two targets instead of a
    // fixed sleep: the Bluetooth sink came back ~6 s late on this machine,
    // which left the panel refreshing against a sink list missing the rear
    // target.
    verify(argv[2].indexOf('pactl list short sinks') !== -1)
    verify(argv[2].indexOf('grep -qxF "$1"') !== -1)
    verify(argv[2].indexOf('grep -qxF "$2"') !== -1)
    verify(argv[2].indexOf('sleep 0.5') !== -1)
    verify(argv[2].indexOf('未出现') !== -1)
    verify(argv[2].indexOf("sleep 2") === -1)
    compare(Commands.surroundConfigText("main", "main").indexOf("# managed-by: huang.audioplus"), 0)

    var split = Commands.surroundApplyArgs("a", "b", 0, "separate", "c", "separate", "d")
    compare(split[7], "d")
    compare(split[8], "c")

    // Invalid names are refused outright: this script writes a pipewire config.
    compare(Commands.surroundApplyArgs("", "bluez_output.11_22_33_44_55_66.1", 0, "main", "", "main", ""), null)
    compare(Commands.surroundApplyArgs("bad name", "b", 0, "main", "", "main", ""), null)
    compare(Commands.surroundApplyArgs("a", "bad\"name", 0, "main", "", "main", ""), null)
    // A separate center or subwoofer needs its own sink, or nothing is written.
    compare(Commands.surroundApplyArgs("a", "b", 0, "separate", "", "main", ""), null)
    compare(Commands.surroundApplyArgs("a", "b", 0, "main", "", "separate", ""), null)

    // Delay is clamped to what the loopback module accepts.
    compare(Commands.surroundApplyArgs("a", "b", -5, "main", "", "main", "")[6], "0.000")
    compare(Commands.surroundApplyArgs("a", "b", 99999, "main", "", "main", "")[6], "5.000")
    compare(Commands.surroundApplyArgs("a", "b", "nan", "main", "", "main", "")[6], "0.000")
  }
  function test_surroundRemoveArgs() {
    var argv = Commands.surroundRemoveArgs()
    compare(argv[0], "sh")
    compare(argv[1], "-c")
    // Only our own drop-in is removed; a foreign one is refused untouched.
    verify(argv[2].indexOf("grep -qF") !== -1)
    verify(argv[2].indexOf("exit 3") !== -1)
    // A backup that isn't ours is the user's original config: restore it.
    verify(argv[2].indexOf('mv -f "$tmpd/bak" "$conf"') !== -1)
    verify(argv[2].indexOf("restored_bak=1") !== -1)
    // A failed restart puts both files back under their own names: the user
    // backup returns to $conf.bak instead of being deleted with the live path.
    verify(argv[2].indexOf('mv -f "$conf" "$conf.bak"') !== -1)
    verify(argv[2].indexOf('mv -f "$tmpd/live" "$conf"') !== -1)
    verify(argv[2].indexOf("exit 4") !== -1)
    // Disable only waits for a Bluetooth sink when the removed config used
    // one, so a plain stereo 4.0 disable does not idle waiting for none.
    verify(argv[2].indexOf("grep -qF 'bluez_output'") !== -1)
    verify(argv[2].indexOf("sleep 0.5") !== -1)
    verify(argv[2].indexOf("sleep 2") === -1)
    compare(argv[3], "surround-remove")
  }

  function test_surroundPending() {
    // The tab can only tell "changed but not applied" from "running" if the
    // comparison is exact; without it a moved slider looks live.
    var applied = Commands.surroundSelection(
      "alsa_main", "bluez_out", 150, "main", "", "main", "")
    compare(Commands.surroundPending(applied, applied), false)
    compare(Commands.surroundPending(null, applied), false)
    compare(Commands.surroundPending(applied, null), false)

    var slow = Commands.surroundSelection(
      "alsa_main", "bluez_out", 300, "main", "", "main", "")
    compare(Commands.surroundPending(slow, applied), true)

    var otherMain = Commands.surroundSelection(
      "alsa_other", "bluez_out", 150, "main", "", "main", "")
    compare(Commands.surroundPending(otherMain, applied), true)

    var otherBluetooth = Commands.surroundSelection(
      "alsa_main", "bluez_other", 150, "main", "", "main", "")
    compare(Commands.surroundPending(otherBluetooth, applied), true)

    // A channel folded into the main sink ignores its own selected device, so
    // picking one there is not a pending change.
    var folded = Commands.surroundSelection(
      "alsa_main", "bluez_out", 150, "main", "alsa_unused", "main", "alsa_also_unused")
    compare(Commands.surroundPending(folded, applied), false)

    // Splitting a channel out changes the sink's channel count and positions
    // even when it resolves to the same device, which is a config change.
    var split = Commands.surroundSelection(
      "alsa_main", "bluez_out", 150, "separate", "alsa_main", "main", "")
    compare(Commands.surroundPending(split, applied), true)
  }
}
