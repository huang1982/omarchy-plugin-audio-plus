#!/usr/bin/env bash
# Static checks qmllint does not do.
#
# An `id:` is a compile-time handle, not a property: it is only reachable as a
# bare identifier. Writing `root.<id>` (or `panel.<id>`) reads a property that
# does not exist, which evaluates to undefined and throws at call time —
# "Cannot call method 'restart' of undefined" — long after the file linted
# clean. Two such typos left the panel without device lists, so they are
# checked here.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
status=0

for file in $(find "$repo" -name '*.qml' -not -path '*/tests/*' | sort); do
  for id in $(grep -oE '^[[:space:]]*id: [A-Za-z_][A-Za-z0-9_]*' "$file" | awk '{print $2}' | sort -u); do
    # A property of the same name wins over the id at runtime, so only ids with
    # no such property are wrong to reach through a parent object.
    grep -qE "property[^(]*\b$id\b" "$file" && continue
    hits=$(grep -nE "(^|[^A-Za-z0-9_.])(root|panel)\.$id\b" "$file" || true)
    if [ -n "$hits" ]; then
      echo "${file#"$repo"/}: reaches id '$id' as a property of root/panel:" >&2
      printf '%s\n' "$hits" | sed 's/^/    /' >&2
      status=1
    fi
  done
done

# The 4.0 tab must not be able to look live while the loopback modules still run
# the previous drop-in: `target.delay.sec` is an instantiation argument, so the
# only path to a new value is rewrite + restart, and that path must exist.
check_wiring() {
  local file=$1 pattern=$2 what=$3
  if ! grep -qE "$pattern" "$repo/$file"; then
    echo "$file: missing $what" >&2
    status=1
  fi
}
check_wiring Panel.qml 'function reapplySurround\(\)' 'reapplySurround()'
check_wiring Panel.qml 'applySurround\(surroundMainSinkName' 'reapplySurround delegating to applySurround'
check_wiring Panel.qml 'surroundApplied = Commands\.surroundAppliedFromText\(' 'reading applied state from the drop-in'
check_wiring Panel.qml 'surroundApplied = null' 'forgetting applied state on disable'
check_wiring panel/SurroundTab.qml 'panel\.reapplySurround\(\)' 'the re-apply button'
check_wiring panel/SurroundTab.qml 'surroundPending' 'the not-in-effect notice'

if [ "$status" -eq 0 ]; then
  echo "static-checks: ok"
fi
exit "$status"
