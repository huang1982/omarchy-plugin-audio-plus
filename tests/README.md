# Tests

`make test` runs every `tst_*.qml` here with Qt Quick Test, headless, in the
same QV4 engine Quickshell uses. Tests cover the plugin's `.js` modules. The
QML imports the Omarchy shell's `qs.*` modules, which the test runner can't
load, so QML stays thin and is checked live instead.

## Conventions

- One `tst_<Module>.qml` per module, importing it with the file's basename as
  the qualifier: `import "../graph/PortGroups.js" as PortGroups`.
- `make coverage` fails if a module's top-level function is never called as
  `Module.fn` from a test.
- Synthetic fixtures, shaped like real hardware captures, live in `fixtures/Captures.js`.
- Glyphs are compared by code point (`String.fromCodePoint(0xF02CB)`).

## Live check

`make live-check` restarts the running Omarchy shell with this checkout as
the plugin. It opens the panel, walks every tab, presses `r`, and fails on
new plugin log lines (`live-baseline.txt` lists the ones that were already
there). It then puts the original plugin and state files back and restarts
again. Run it after any QML or `.js` change: Quickshell caches compiled `.js`
until a restart.

## Coverage map

`COVERAGE.md` lists every module function with the tests that call it.
Regenerate it with:

```bash
{
  echo "# Coverage map"
  echo
  echo "Each plugin function and the test files that call it. Regenerate with the"
  echo "command in tests/README.md."
  echo
  for f in $({ git ls-files '*.js'; git ls-files --others --exclude-standard '*.js'; } | grep -v '^tests/' | sort -u); do
    m=$(basename "$f" .js)
    echo "## $f"
    echo
    for fn in $(grep -oE '^function [A-Za-z0-9_]+' "$f" | cut -d' ' -f2); do
      echo "- \`$fn\`: $(grep -lE "\\b$m\\.$fn\\b" tests/*.qml | xargs -n1 basename | paste -sd, -)"
    done
    echo
  done
} > tests/COVERAGE.md
```

Then check that no line ends in `: ` with nothing after it.
