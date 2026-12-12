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
}
