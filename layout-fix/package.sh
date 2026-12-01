#!/bin/bash
# Builds share/layout-fix-<version>.zip: README, CHANGELOG, install.sh, and src/ to rebuild + test.
# Runs the tests first when node and lua are available.
set -euo pipefail
cd "$(dirname "$0")"
if command -v node >/dev/null && command -v lua >/dev/null; then
  node test/reference.js && lua test/test.lua
else
  echo "(skipping tests: needs node and lua)"
fi
./build.sh
version=$(awk '/^## /{print $2; exit}' CHANGELOG.md)
rm -rf share && mkdir -p share/layout-fix/src/test
cp README.md CHANGELOG.md install.sh share/layout-fix/
cp layout-fix.lua install.src.sh build.sh CHANGELOG.md share/layout-fix/src/
cp test/test.lua test/reference.js test/original-convert-en-ru.js share/layout-fix/src/test/
[ -d reference ] && cp -R reference share/layout-fix/
(cd share && python3 -c "import shutil; shutil.make_archive('layout-fix-$version', 'zip', '.', 'layout-fix')")
echo "share/layout-fix-$version.zip: $(du -h "share/layout-fix-$version.zip" | cut -f1)"
