QMLTESTRUNNER ?= /usr/lib/qt6/bin/qmltestrunner

.PHONY: test coverage live-check

# Headless; the same QV4 engine Quickshell runs the plugin in.
test:
	QT_QPA_PLATFORM=offscreen $(QMLTESTRUNNER) -silent -input tests
	tests/static-checks.sh
	tests/rollback.sh

coverage:
	tests/coverage.sh

# Restarts the running Omarchy shell (twice). See tests/README.md.
live-check:
	tests/live-check.sh
