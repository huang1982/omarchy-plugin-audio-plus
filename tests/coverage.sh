#!/usr/bin/env bash
# Fails when a top-level function of a plugin .js module is never called as
# Module.fn from a test. QV4 has no coverage tool; this keeps every function
# at least exercised.
set -euo pipefail
cd "$(dirname "$0")/.."

missing=0
while IFS= read -r file; do
  module=$(basename "$file" .js)
  for fn in $(grep -oE '^function [A-Za-z0-9_]+' "$file" | cut -d' ' -f2); do
    if ! grep -rqE --include='*.qml' --include='*.js' "\\b$module\\.$fn\\b" tests/; then
      echo "untested: $file $fn"
      missing=1
    fi
  done
done < <({ git ls-files '*.js'; git ls-files --others --exclude-standard '*.js'; } | grep -v '^tests/' | sort -u)
exit $missing
