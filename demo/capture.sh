#!/bin/bash

# Records the README walkthrough GIF and the marketplace preview from the demo
# copy running on sandbox data, so no real devices or apps show up.
#
#   demo/capture.sh [all] [monitor] [workspace]   # up, shoot, down
#   demo/capture.sh up [monitor] [workspace]      # leave the demo running
#   demo/capture.sh shoot
#   demo/capture.sh down
#
# Defaults: the focused monitor and workspace 3, which should be empty. While
# up, the shell runs against the sandbox, so the bar's audio shows the fake
# devices too. down (also run when `all` exits, even on failure) removes the
# demo plugin, restarts the shell normally, stops the sandbox and focuses the
# previous workspace again.

set -euo pipefail

KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(dirname "$KIT")
ID=huang.audioplus-demo
PLUGIN_DIR="$HOME/.config/omarchy/plugins/$ID"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/$ID"
SHELL_DIR=/usr/share/omarchy/shell
WORK="${XDG_RUNTIME_DIR:?}/huang-audioplus-capture"
VIEWS=(playback recording output input configuration surround alsa pwtop graph)
SECONDS_PER_VIEW=3

qs_ipc() { qs -p "$SHELL_DIR" ipc call "$@"; }
focus_workspace() { hyprctl dispatch "hl.dsp.focus({ workspace = \"$1\" })" >/dev/null; }

kill_shell() {
  while timeout 5 quickshell kill -p "$SHELL_DIR" --any-display >/dev/null 2>&1; do :; done
}

wait_for_shell() {
  local i
  for (( i = 0; i < 50; i++ )); do
    omarchy-shell shell ping >/dev/null 2>&1 && return 0
    sleep 0.2
  done
  echo "capture.sh: shell did not come up" >&2
  return 1
}

up() {
  local monitor=${1:-$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')}
  local workspace=${2:-3}
  mkdir -p "$WORK"
  hyprctl activeworkspace -j | jq -r .id >"$WORK/previous-workspace"
  echo "$monitor" >"$WORK/monitor"

  "$KIT/sandbox.sh" start >/dev/null
  eval "$("$KIT/sandbox.sh" env)"
  "$KIT/make-copy.sh" "$PLUGIN_DIR" >/dev/null
  rm -rf "$STATE_DIR"
  mkdir -p "$STATE_DIR"
  cp "$KIT/data/graph.json" "$STATE_DIR/graph.json"
  # Seed a picked 4.0 pair (and a non-zero delay) so the surround tab shows
  # real selections in the preview instead of empty combos. disabled, so no
  # "virtual sink missing" warning is drawn over it.
  cat >"$STATE_DIR/surround.json" <<'JSON'
{"main":"alsa_output.usb-Studio_Interface-00.analog-stereo","bluetooth":"bluez_output.00_11_22_33_44_55.1","enabled":false,"delayMs":150,"bassMode":"main","bass":"","centerMode":"main","center":""}
JSON

  # The shell's Pipewire service and every command it runs follow these.
  kill_shell
  hyprctl dispatch "hl.dsp.exec_cmd(\"env PIPEWIRE_REMOTE=$PIPEWIRE_REMOTE PULSE_SERVER=$PULSE_SERVER omarchy-launch-shell\")" >/dev/null
  wait_for_shell
  omarchy-shell shell rescanPlugins >/dev/null
  omarchy plugin enable $ID >/dev/null

  hyprctl dispatch "hl.dsp.focus({ monitor = \"$monitor\" })" >/dev/null
  focus_workspace "$workspace"
  # Park the pointer in the corner so no button shows a hover state.
  hyprctl dispatch "hl.dsp.cursor.move($(hyprctl monitors -j | jq -r --arg m "$monitor" \
    '.[] | select(.name == $m) | "{ x = \(.x + 2), y = \(.y + (.height / .scale | floor) - 2) }"'))" >/dev/null
  sleep 2
  grim -o "$monitor" "$WORK/empty.png"
}

down() {
  set +e
  qs_ipc $ID close >/dev/null 2>&1
  omarchy plugin disable $ID >/dev/null 2>&1
  rm -rf "$PLUGIN_DIR" "$STATE_DIR"
  omarchy-restart-shell
  "$KIT/sandbox.sh" stop
  [[ -f $WORK/previous-workspace ]] && focus_workspace "$(cat "$WORK/previous-workspace")"
  rm -rf "$WORK"
}

shoot() {
  local monitor bar_px
  monitor=$(cat "$WORK/monitor")

  # The bar's clock and icons change between shots; leave it out of the diff.
  bar_px=$(hyprctl layers -j | jq --arg m "$monitor" '[.[$m].levels[][] | select(.namespace == "omarchy-bar") | .h][0] // 0')
  bar_px=$(hyprctl monitors -j | jq --arg m "$monitor" --argjson h "$bar_px" '.[] | select(.name == $m) | ($h * .scale | ceil)')

  # The panel's box on screen (WxH+X+Y): where a shot differs from the
  # empty workspace.
  panel_box() {
    magick "$WORK/empty.png" "$1" -compose difference -composite -colorspace gray \
      -fill black -draw "rectangle 0,0 100000,$bar_px" -threshold 2% -format '%@' info:
  }

  show() {
    qs_ipc $ID.tour view "$1" >/dev/null
    sleep "${2:-1.5}"
  }

  # The panel's own background: the most common color inside its box.
  panel_color() {
    magick "$1" -format %c histogram:info:- | sort -rn |
      awk 'NR == 1 { for (i = 1; i <= NF; i++) if ($i ~ /^#[0-9A-Fa-f]{6}$/) { print $i; break } }'
  }

  qs_ipc $ID open >/dev/null
  show playback 3 # first open: give pw-dump, pw-top and the profiler time to fill in

  local view box
  local -A boxes=()
  for view in "${VIEWS[@]}"; do
    show "$view" 2.5
    grim -o "$monitor" "$WORK/$view.png"
    box=$(panel_box "$WORK/$view.png")
    boxes[$view]=$box
    magick "$WORK/$view.png" -crop "$box" +repage "$WORK/$view-panel.png"
  done

  local bg w h
  bg=$(panel_color "$WORK/playback-panel.png")
  read -r w h < <(for view in "${VIEWS[@]}"; do magick identify -format '%w %h\n' "$WORK/$view-panel.png"; done |
    awk '{ if ($1 > w) w = $1; if ($2 > h) h = $2 } END { print w, h }')

  # Preview: the 4.0 surround tab next to the Graph, on the panel's
  # background - the surround tab is what this fork adds.
  magick "$WORK/surround-panel.png" "$WORK/graph-panel.png" -background "$bg" -gravity north \
    +smush 32 -bordercolor "$bg" -border 32 "$REPO/preview.png"

  # Walkthrough: a short clip per view, each cropped to its own panel and
  # padded top-right (where the panel is anchored) to one canvas.
  local clips=()
  for view in "${VIEWS[@]}"; do
    show "$view" 1
    gpu-screen-recorder -w "$monitor" -f 30 -c mp4 -o "$WORK/$view.mp4" >/dev/null 2>&1 &
    local recorder=$!
    sleep $(( SECONDS_PER_VIEW + 1 ))
    kill -INT $recorder
    wait $recorder || true
    local bw bh bx by
    IFS='x+' read -r bw bh bx by <<<"${boxes[$view]}"
    ffmpeg -loglevel error -y -ss 0.7 -t $SECONDS_PER_VIEW -i "$WORK/$view.mp4" \
      -vf "crop=$bw:$bh:$bx:$by,pad=$w:$h:$(( w - bw )):0:color=$bg,fps=15,setsar=1" -an "$WORK/$view-clip.mp4"
    clips+=("file '$WORK/$view-clip.mp4'")
  done
  printf '%s\n' "${clips[@]}" >"$WORK/clips.txt"

  mkdir -p "$REPO/assets"
  ffmpeg -loglevel error -y -f concat -safe 0 -i "$WORK/clips.txt" \
    -vf "scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
    "$REPO/assets/walkthrough.gif"

  echo "$REPO/preview.png"
  echo "$REPO/assets/walkthrough.gif"
}

case "${1:-all}" in
  up) shift; up "$@" ;;
  shoot) shoot ;;
  down) down ;;
  all)
    [[ ${1:-} == all ]] && shift
    trap down EXIT
    up "$@"
    shoot
    ;;
  *) trap down EXIT; up "$@"; shoot ;;
esac
