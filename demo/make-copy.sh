#!/bin/bash

# Builds huang.audioplus-demo: a copy of the plugin whose ALSA, card and Omarchy
# helper commands are canned (see shims/ and data/), with its own id, IPC
# target and state dir so it never touches the real plugin or its state.
# PipeWire data comes from the sandbox (sandbox.sh) through the shell's env.
#
#   demo/make-copy.sh [target-dir]   # default ~/.config/omarchy/plugins/huang.audioplus-demo

set -euo pipefail

KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC=$(dirname "$KIT")
DEST=${1:-$HOME/.config/omarchy/plugins/huang.audioplus-demo}
ID=huang.audioplus-demo

rm -rf "$DEST"
mkdir -p "$DEST"
tar -C "$SRC" --exclude=./.git --exclude=./.claude --exclude=./tests --exclude=./docs --exclude=./demo -cf - . | tar -C "$DEST" -xf -
mkdir -p "$DEST/demo"
cp -r "$KIT/shims" "$KIT/data" "$DEST/demo/"
SHIMS="$DEST/demo/shims"

jq --arg id $ID '.id = $id | .name += " (demo)" | .barWidget.displayName += " (demo)" | del(.omarchy)' \
  "$SRC/manifest.json" >"$DEST/manifest.json"

mapfile -t files < <(find "$DEST" -path "$DEST/demo" -prune -o \( -name '*.qml' -o -name '*.js' \) -print)
sed -i \
  -e "s|\"cat\", \"/proc/asound/cards\"|\"$SHIMS/asound-cards\"|" \
  -e "s#\"\(amixer\|alsactl\|pactl\|omarchy-audio-[a-z-]*\)\"#\"$SHIMS/\1\"#g" \
  "${files[@]}"

sed -i \
  -e "s|moduleName: \"[^\"]*\"|moduleName: \"$ID\"|" \
  -e "s|ipcTarget: \"[^\"]*\"|ipcTarget: \"$ID\"|" \
  -e "s|+ \"/omarchy/[^\"]*\"|+ \"/omarchy/$ID\"|" \
  -e "s|legacyStateDir: .*|legacyStateDir: \"/nonexistent\"|" \
  "$DEST/Panel.qml"

# `qs ipc call huang.audioplus-demo.tour view graph` switches tabs for recordings.
sed -i '$d' "$DEST/Panel.qml"
cat >>"$DEST/Panel.qml" <<QML

  IpcHandler {
    target: "$ID.tour"
    function view(id: string): void { root.cursorActive = false; root.activeView = id }
    function state(): string {
      return JSON.stringify({ sink: root.sink ? String(root.sink.name) : null, sinkAudio: !!(root.sink && root.sink.audio),
        source: root.source ? String(root.source.name) : null, volumeSinkName: root.volumeSinkName,
        nodes: root.nodes.length, sinks: root.audioSinks.length, sources: root.audioSources.length })
    }
  }
}
QML

omarchy-plugin-validate "$DEST"
echo "$DEST"
