#!/bin/bash
# Builds share/typing-nag-<version>.zip: README, CHANGELOG, install.sh, offline listen.html, and src/ to rebuild.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
version=$(awk '/^## /{print $2; exit}' CHANGELOG.md)
rm -rf share && mkdir -p share/typing-nag/src/sounds share/typing-nag/src/icons
cp README.md CHANGELOG.md install.sh share/typing-nag/
cp install.src.sh build.sh make_sounds.py make_icons.swift CHANGELOG.md share/typing-nag/src/
cp icons/*.png share/typing-nag/src/icons/
cp sounds/*.mp3 share/typing-nag/src/sounds/
python3 - <<'PY'
import base64, pathlib, re
html = pathlib.Path("preview/index.html").read_text()
uris = {p.stem: "data:audio/mpeg;base64," + base64.b64encode(p.read_bytes()).decode()
        for p in sorted(pathlib.Path("sounds").glob("*.mp3"))}
html = html.replace("cur=new Audio(`sounds/${n}.mp3`)", "cur=new Audio(SND[n])")
html = html.replace("<script>", "<script>\nconst SND=" + repr(uris).replace("'", '"') + ";", 1)
html = html.replace("Pick your favourite later from the 🎙 menu bar icon → Sound.",
                    "After installing, pick one from the menu bar microphone → Sound.")
pathlib.Path("share/typing-nag/listen.html").write_text(html)
PY
(cd share && python3 -c "import shutil; shutil.make_archive('typing-nag-$version', 'zip', '.', 'typing-nag')")
echo "share/typing-nag-$version.zip: $(du -h "share/typing-nag-$version.zip" | cut -f1)"
