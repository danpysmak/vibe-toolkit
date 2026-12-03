#!/bin/bash
# Runs every test that works in the Linux sandbox. Needs lua (5.4) and node.
# telegram-mic-fix is tested by hand on the Mac (see tools/telegram-mic-fix/NOTES.md).
# Last: the version check, which compares this branch with the latest main (see CLAUDE.md,
# "Versioning"). It fails until a change that reaches the Mac has a new version.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
cd "${REPO}"
status=0
run() { echo "== $*"; "$@" || status=1; }
run node tools/language-fix/test/reference.js
run lua tools/language-fix/test/test.lua
run lua tools/typing-nag/test/test.lua
run lua hub/test/test.lua
run bash test/install-test.sh
for t in tools/*/test/test.lua; do
  case "${t}" in tools/language-fix/*|tools/typing-nag/*) ;; *) run lua "${t}" ;; esac
done
run bash test/version-check-test.sh
run bash test/version-check.sh
echo
if [ "${status}" = 0 ]; then echo "All tests passed."; else echo "Some tests failed (see above)."; fi
exit "${status}"
