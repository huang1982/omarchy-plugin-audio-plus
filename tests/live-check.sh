#!/usr/bin/env bash
# Live smoke test against the running Omarchy shell. Points the plugin link
# at this checkout, restarts the shell, opens the audio panel, walks every
# tab with the keyboard, presses r (reset xruns, which saves
# xrun_baseline.json), and fails on plugin log lines that
# tests/live-baseline.txt doesn't list. On exit it always restores the link
# and the state files and restarts the shell again.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
link="$HOME/.config/omarchy/plugins/ziryt.audio"
original=$(readlink "$link")
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/ziryt.audio"
baseline="$repo/tests/live-baseline.txt"
qs=(qs -p /usr/share/omarchy/shell)

# If a previous run was killed before it restored the link, $original would
# be this worktree, and we'd "back up" and restore the worktree's own state
# while reporting it as the user's original plugin. Fail loudly instead.
if [ "$(readlink -f "$link")" = "$repo" ]; then
  echo "error: $link already points at $repo." >&2
  echo "A previous live-check run likely didn't finish. Restore the link to" >&2
  echo "~/Projects/omarchy-plugin-audio before running this again." >&2
  exit 1
fi

backup=$(mktemp -d)
cp -a "$state/." "$backup/" 2>/dev/null || true

restore() {
  ln -sfn "$original" "$link"
  # Remove anything this run created that wasn't in the backup, then
  # restore the backed-up files, before restarting the shell on the
  # restored link and state.
  while IFS= read -r -d '' f; do
    rel=${f#"$state"/}
    [ -e "$backup/$rel" ] || rm -rf "$f"
  done < <(find "$state" -mindepth 1 -print0 2>/dev/null)
  cp -a "$backup/." "$state/" 2>/dev/null || true
  rm -rf "$backup"
  omarchy-restart-shell >/dev/null 2>&1 || true
  sleep 2
}
trap restore EXIT

ln -sfn "$repo" "$link"
omarchy-restart-shell >/dev/null 2>&1
sleep 4

# A marker the reset below must overwrite; an unchanged ledger would
# otherwise rewrite identical bytes and look like no save at all.
mkdir -p "$state"
echo '{"live_check_marker": 1}' > "$state/xrun_baseline.json"

"${qs[@]}" ipc call omarchy.audio open
sleep 1
# The first key only wakes the cursor; Up from the first row reaches the tabs.
wtype -k Down; sleep 0.3
wtype -k Up; sleep 0.3
for _ in 1 2 3 4 5 6 7; do wtype -k Left; sleep 0.2; done
for _ in 1 2 3 4 5 6 7; do wtype -k Right; sleep 1.5; done
sleep 1.1
wtype r; sleep 1
"${qs[@]}" ipc call omarchy.audio close
sleep 0.5

log=$("${qs[@]}" log 2>&1 | sed 's/\x1b\[[0-9;]*m//g' \
  | grep -E 'plugins/ziryt\.audio|omarchy-plugin-audio' || true)
touch "$baseline"
new=$(printf '%s\n' "$log" | grep -vxFf "$baseline" | grep -v '^$' || true)

status=0
if [ -n "$new" ]; then
  echo "New plugin log lines:"
  echo "$new"
  status=1
fi
if grep -q live_check_marker "$state/xrun_baseline.json" 2>/dev/null; then
  echo "xrun reset (r) did not save xrun_baseline.json"
  status=1
fi
[ $status -eq 0 ] && echo "live check: OK"
exit $status
