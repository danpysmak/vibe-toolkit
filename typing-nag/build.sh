#!/bin/bash
# Regenerates install.sh from install.src.sh: stamps the version and release notes from the top
# section of CHANGELOG.md, and embeds sounds/*.mp3 and icons/*.png as base64 tarballs.
# Portable between macOS (BSD tools) and Linux (GNU tools).
set -euo pipefail
cd "$(dirname "$0")"
version=$(awk '/^## /{print $2; exit}' CHANGELOG.md)
[ -n "$version" ] || { echo "CHANGELOG.md has no '## <version>' heading" >&2; exit 1; }
notes=$(mktemp); b64=$(mktemp); icons=$(mktemp)
awk '/^## /{n++; next} n==1 && NF' CHANGELOG.md | sed 's/^- /  • /' > "$notes"
(cd sounds && COPYFILE_DISABLE=1 tar -czf - *.mp3) | base64 | tr -d '\n' | fold -w 76 > "$b64"
(cd icons && COPYFILE_DISABLE=1 tar -czf - *.png) | base64 | tr -d '\n' | fold -w 76 > "$icons"
awk -v f="$b64" -v i="$icons" -v n="$notes" -v v="$version" '
  $0 == "__SOUNDS_B64__" { while ((getline l < f) > 0) print l; next }
  $0 == "__ICONS_B64__"  { while ((getline l < i) > 0) print l; next }
  $0 == "__NOTES__"      { while ((getline l < n) > 0) print l; next }
  { gsub(/__VERSION__/, v); print }' install.src.sh > install.sh
rm -f "$b64" "$icons" "$notes"
chmod +x install.sh
echo "install.sh $version: $(du -h install.sh | cut -f1)"
