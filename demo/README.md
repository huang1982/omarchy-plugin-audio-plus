# Demo capture kit

Records `preview.png` (Graph and PW-TOP side by side) and
`assets/walkthrough.gif` (every view in tab order) without showing anything
from the machine it runs on.

```bash
demo/capture.sh [monitor] [workspace]   # all: up, shoot, down
demo/capture.sh up                      # leave the demo running to look around
demo/capture.sh shoot
demo/capture.sh down
```

- `sandbox.sh` starts a private PipeWire, pipewire-pulse and WirePlumber on
  their own socket (`huang-audioplus-demo`) with their own config and state dirs.
  Outputs are null sinks, inputs are test tones, and Spotify, Firefox, Discord
  and OBS are `pw-cat` streams playing generated audio. No hardware is opened,
  and your PipeWire and WirePlumber config and state are not read or written.
- `make-copy.sh` builds `huang.audioplus-demo`, a copy of the plugin with its own
  id, IPC target and state dir. Its ALSA, card and Omarchy helper commands
  point at `shims/`, which serve the made-up `data/` instead of real hardware.
- `capture.sh` restarts the shell with `PIPEWIRE_REMOTE`/`PULSE_SERVER`
  pointing at the sandbox, enables the demo copy, seeds the graph layout from
  `data/graph.json`, and records each view. `down` (run automatically on exit)
  disables and deletes the demo copy, restarts the shell normally and stops the
  sandbox.

Needs `ffmpeg`, `grim`, `gpu-screen-recorder` and ImageMagick.
