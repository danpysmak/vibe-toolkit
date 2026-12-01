#!/bin/bash
# Regenerates install.sh from install.src.sh: stamps the version and release notes from the top
# section of CHANGELOG.md and embeds layout-fix.lua. Portable between macOS and Linux.
set -euo pipefail
cd "$(dirname "$0")"
version=$(awk '/^## /{print $2; exit}' CHANGELOG.md)
[ -n "$version" ] || { echo "CHANGELOG.md has no '## <version>' heading" >&2; exit 1; }
notes=$(mktemp); module=$(mktemp)
awk '/^## /{n++; next} n==1 && NF' CHANGELOG.md | sed 's/^- /  • /' > "$notes"
sed "s/__VERSION__/$version/" layout-fix.lua > "$module"
awk -v m="$module" -v n="$notes" -v v="$version" '
  $0 == "__MODULE__" { while ((getline l < m) > 0) print l; next }
  $0 == "__NOTES__"  { while ((getline l < n) > 0) print l; next }
  { gsub(/__VERSION__/, v); print }' install.src.sh > install.sh
rm -f "$module" "$notes"
chmod +x install.sh
echo "install.sh $version: $(du -h install.sh | cut -f1)"
