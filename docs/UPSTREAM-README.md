# Extended Audio

A PipeWire audio panel for the [Omarchy](https://omarchy.org) bar. It replaces
the stock audio widget and puts everything in one place: volume, devices,
per-app mixing, the ALSA mixer, `pw-top`, and a patchbay graph.

![Extended Audio walkthrough](assets/walkthrough.gif)

## Features

The panel has eight views:

- **Playback / Recording**: per-app volume and mute for every output and input stream
- **Output / Input**: device picker with volume, mute, and default-device switching
- **Config**: profile picker for each sound card
- **ALSA Mixer**: hardware mixer controls through `amixer`
- **PW-TOP**: live `pw-top` table with sample rate, quantum, latency, DSP load, and xrun counters
- **Graph**: PipeWire patchbay. Drag between ports to link or unlink nodes. Node positions are saved.

PW-TOP and Graph can be detached into their own window and keep updating
while the panel is closed. The panel can be driven entirely from the keyboard.

## Requirements

- Omarchy 4 (Quattro) shell
- `pipewire` (`pw-dump`, `pw-link`, `pw-top`, `pw-profiler`)
- `libpulse` (`pactl`)
- `alsa-utils` (`amixer`, `alsactl`), for the ALSA Mixer view

All of these come with a standard Omarchy install. The plugin needs no root
access and installs no packages.

## Install

```bash
omarchy plugin add https://github.com/Ziryt/omarchy-plugin-audio.git --enable
```

Enabling it swaps it in for the stock `omarchy.audio` widget, at the same spot
in the bar. If the stock widget isn't in your bar, it lands in the right section.

## Update

```bash
omarchy plugin update ziryt.audio
```

## Remove

```bash
omarchy plugin remove ziryt.audio
```

This disables the plugin, which puts the stock audio widget back, and then
deletes the plugin folder. The panel keeps its saved state (graph layout,
stream filters, xrun baseline) in `~/.local/state/omarchy/ziryt.audio/`. To
remove that too:

```bash
rm -rf ~/.local/state/omarchy/ziryt.audio
```

## Configuration

Both settings are optional and can be set from the bar widget settings or in
`~/.config/omarchy/shell.json`:

| Key | Default | Description |
| --- | --- | --- |
| `outputSetDefaultScript` | `""` | Command run with `<node-id> <sink-name>` when you pick a default output. Empty uses `omarchy-audio-output-set-default`. |
| `inputSetDefaultScript` | `""` | Command run with `<node-id> <source-name>` when you pick a default input. Empty uses `omarchy-audio-input-set-default`. |

## Development

```bash
make test        # headless Qt Quick tests for the .js modules
make coverage    # fails if a module function has no test
make live-check  # restarts the running shell and walks every view
```

See [`tests/README.md`](tests/README.md). Quickshell caches compiled `.js`
modules, so after a `.js` change run `omarchy-restart-shell`, not just a reload.

### Screenshots

`preview.png` and `assets/walkthrough.gif` are recorded from made-up devices
and apps, never your own audio setup:

```bash
demo/capture.sh            # focused monitor, workspace 3 (keep it empty)
```

It runs a private PipeWire with fake devices and streams beside your real one,
builds a demo copy of the plugin, runs the shell against the sandbox for about a
minute, and puts everything back afterwards. See [`demo/README.md`](demo/README.md).

## License

[MIT](LICENSE).
