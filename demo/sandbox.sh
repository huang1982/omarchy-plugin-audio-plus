#!/bin/bash

# A private PipeWire + pipewire-pulse + WirePlumber with made-up devices and
# app streams, for screenshots that show no real local audio setup. It runs
# beside the real audio stack on its own socket and never opens hardware:
# every device is a null sink, and the streams play generated tones into them.
#
#   demo/sandbox.sh start   # prints the env a client needs to see the sandbox
#   demo/sandbox.sh env     # same, for eval
#   demo/sandbox.sh stop

set -euo pipefail

KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
RUN="${XDG_RUNTIME_DIR:?}/huang-audioplus-demo.d"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/huang-audioplus-demo"
REMOTE=huang-audioplus-demo
PULSE="$RUN/pulse"

print_env() {
  echo "export PIPEWIRE_REMOTE=$REMOTE PULSE_SERVER=unix:$PULSE"
}

# Each background job gets its own process group, recorded so stop can end
# exactly what start began and nothing else.
spawn() {
  setsid "${SANDBOX_ENV[@]}" "$@" >>"$RUN/log" 2>&1 &
  echo $! >>"$RUN/pids"
}

# A clean environment: the user's PipeWire and WirePlumber config, state and
# session bus stay out of the sandbox.
SANDBOX_ENV=(env -i HOME="$HOME" PATH="$PATH" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR"
  XDG_CONFIG_HOME="$RUN/config" XDG_STATE_HOME="$RUN/state"
  PIPEWIRE_CONFIG_DIR="$RUN/pipewire" PIPEWIRE_REMOTE=$REMOTE
  WIREPLUMBER_CONFIG_DIR="$RUN/wireplumber" PULSE_SERVER="unix:$PULSE")

make_audio() {
  mkdir -p "$CACHE"
  [[ -f $CACHE/music.ogg ]] || ffmpeg -loglevel error -y -f lavfi \
    -i "aevalsrc='0.25*(sin(2*PI*220*t)+sin(2*PI*277*t)+sin(2*PI*330*t))*(0.55+0.45*sin(2*PI*2*t))|0.25*(sin(2*PI*220*t)+sin(2*PI*330*t)+sin(2*PI*415*t))*(0.55+0.45*cos(2*PI*2*t))':s=48000:d=120" \
    "$CACHE/music.ogg"
  [[ -f $CACHE/video.ogg ]] || ffmpeg -loglevel error -y -f lavfi \
    -i "anoisesrc=c=pink:a=0.5:d=120:r=48000,volume='0.3+0.7*abs(sin(2*PI*0.7*t))*abs(sin(2*PI*3.1*t))':eval=frame,aformat=channel_layouts=stereo" \
    "$CACHE/video.ogg"
  [[ -f $CACHE/voice.ogg ]] || ffmpeg -loglevel error -y -f lavfi \
    -i "anoisesrc=c=brown:a=0.6:d=120:r=48000,volume='if(lt(mod(t,4),2.6),0.8*abs(sin(2*PI*4*t)),0.02)':eval=frame,aformat=channel_layouts=mono" \
    "$CACHE/voice.ogg"
}

# play <node> <app> <binary> <title> <file> <target> <latency>
play() {
  spawn sh -c 'while :; do pw-cat -p --latency "$7" --target "$6" --properties "{ node.name=$1 node.description=\"$2\" application.name=\"$2\" application.process.binary=$3 media.name=\"$4\" }" "$5" || sleep 1; done' \
    sh "$1" "$2" "$3" "$4" "$CACHE/$5" "$6" "$7"
}

# record <node> <app> <binary> <title> <target>
record() {
  spawn sh -c 'pw-cat -r --raw --format s16 --channels 2 --target "$5" --properties "{ node.name=$1 node.description=\"$2\" application.name=\"$2\" application.process.binary=$3 media.name=\"$4\" }" - >/dev/null' \
    sh "$1" "$2" "$3" "$4" "$5"
}

pactl_sandbox() {
  "${SANDBOX_ENV[@]}" pactl "$@"
}

wait_for() {
  local i
  for (( i = 0; i < 50; i++ )); do "$@" >/dev/null 2>&1 && return 0; sleep 0.1; done
  echo "sandbox.sh: timed out waiting for: $*" >&2
  return 1
}

start() {
  [[ -f $RUN/pids ]] && { echo "sandbox.sh: already running ($RUN)" >&2; exit 1; }
  mkdir -p "$RUN/pipewire/pipewire.conf.d" "$RUN/wireplumber/wireplumber.conf.d" "$RUN/config" "$RUN/state"
  : >"$RUN/log"

  sed "s/^\(\s*core.name\s*=\s*\)pipewire-0/\1$REMOTE/" /usr/share/pipewire/pipewire.conf |
    sed '/libpipewire-module-x11-bell/,/^    }/d; /libpipewire-module-jackdbus-detect/,/^    }/d' |
    sed 's|^\(\s*\)#\(audiotestsrc\s*=\)|\1\2|' >"$RUN/pipewire/pipewire.conf"
  sed "s|\"unix:native\"|\"unix:$PULSE\"|" /usr/share/pipewire/pipewire-pulse.conf >"$RUN/pipewire/pipewire-pulse.conf"
  cp /usr/share/pipewire/client.conf "$RUN/pipewire/"
  cp "$KIT/pipewire/"*.conf "$RUN/pipewire/pipewire.conf.d/"
  cp /usr/share/wireplumber/wireplumber.conf "$RUN/wireplumber/"
  cp "$KIT/wireplumber/"*.conf "$RUN/wireplumber/wireplumber.conf.d/"

  make_audio

  spawn pipewire
  wait_for test -S "$XDG_RUNTIME_DIR/$REMOTE"
  spawn wireplumber -p demo
  spawn pipewire -c pipewire-pulse.conf
  wait_for pactl_sandbox info

  local studio_out=alsa_output.usb-Studio_Interface-00.analog-stereo
  local studio_in=alsa_input.usb-Studio_Interface-00.analog-stereo
  wait_for pactl_sandbox set-default-sink $studio_out
  pactl_sandbox set-default-source $studio_in
  pactl_sandbox set-sink-volume $studio_out 72%
  pactl_sandbox set-sink-volume alsa_output.pci-0000_00_1f.3.analog-stereo 45%
  pactl_sandbox set-sink-mute alsa_output.pci-0000_01_00.1.hdmi-stereo 1
  pactl_sandbox set-sink-volume bluez_output.00_11_22_33_44_55.1 60%
  pactl_sandbox set-source-volume $studio_in 85%

  play spotify Spotify spotify "Night Drive" music.ogg $studio_out 512
  play firefox Firefox firefox "Conference Talk - YouTube" video.ogg $studio_out 1024
  play discord Discord Discord "Voice Chat" voice.ogg bluez_output.00_11_22_33_44_55.1 256
  record discord-mic Discord Discord "Voice Chat" $studio_in
  record obs "OBS Studio" obs "Mic/Aux" $studio_in

  # Varied app volumes, once all three players are connected.
  wait_for sh -c "[ \$(${SANDBOX_ENV[*]} pactl list short sink-inputs | wc -l) -ge 3 ]"
  local id
  for id in $(pactl_sandbox list short sink-inputs | awk '{print $1}'); do
    pactl_sandbox set-sink-input-volume "$id" $(( 55 + RANDOM % 40 ))%
  done
  print_env
}

stop() {
  [[ -f $RUN/pids ]] || { echo "sandbox.sh: not running" >&2; return 0; }
  local pid
  # Streams first, daemons last, so nothing reconnects in between.
  for pid in $(tac "$RUN/pids"); do kill -- "-$pid" 2>/dev/null || true; done
  sleep 0.3
  rm -rf "$RUN"
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  env) print_env ;;
  *) echo "Usage: $0 start|stop|env" >&2; exit 2 ;;
esac
