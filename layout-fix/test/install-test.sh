#!/bin/bash
# Exercises install.sh / layout-fix-uninstall.sh in a throwaway HOME with stand-ins for macOS commands.
# Linux only (the cloud sandbox): it fakes /Applications/Hammerspoon.app with sudo.
# Run: bash layout-fix/test/install-test.sh
set -u
PKG=$(cd "$(dirname "$0")/.." && pwd)
bash "$PKG/build.sh" >/dev/null
T=$(mktemp -d); STUB=$T/stub; mkdir -p "$STUB"; LOG=$T/log; DEF=$T/defaults; mkdir -p "$DEF"
export LOG DEF
cat > "$STUB/open" <<'S'
#!/bin/bash
echo "open $*" >> "$LOG"; date +%s%N > "$DEF/layoutFix.loadedAt"   # Hammerspoon loading the module
S
cat > "$STUB/killall" <<'S'
#!/bin/bash
echo "killall $*" >> "$LOG"; exit 0
S
cat > "$STUB/defaults" <<'S'
#!/bin/bash
case "$1" in read) cat "$DEF/$3" 2>/dev/null || exit 1;; delete) echo "defaults delete ${3:-ALL}" >> "$LOG"; rm -f "$DEF/${3:-*}";; esac
S
cat > "$STUB/brew" <<'S'
#!/bin/bash
echo "brew $*" >> "$LOG"; [ "$1" = install ] && sudo mkdir -p /Applications/Hammerspoon.app; [ "$1" = uninstall ] && sudo rm -rf /Applications/Hammerspoon.app; exit 0
S
cat > "$STUB/osascript" <<'S'
#!/bin/bash
echo "osascript" >> "$LOG"
S
cat > "$STUB/tccutil" <<'S'
#!/bin/bash
echo "tccutil $*" >> "$LOG"
S
cat > "$STUB/sed" <<'S'
#!/bin/bash
# BSD "sed -i ''" → GNU "sed -i"
if [ "$1" = "-i" ] && [ "$2" = "" ]; then shift 2; exec /usr/bin/sed -i "$@"; fi
exec /usr/bin/sed "$@"
S
cat > "$STUB/sleep" <<'S'
#!/bin/bash
exit 0
S
chmod +x "$STUB"/*
export PATH="$STUB:$PATH"
pass=0; fail=0
ok() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
newhome() { export HOME=$(mktemp -d); : > "$LOG"; rm -f "$DEF"/*; }
typingnag() { mkdir -p "$HOME/.hammerspoon"; printf 'typingNag = require("typing-nag") -- typing-nag\nhs.autoLaunch(true) -- typing-nag\n' > "$HOME/.hammerspoon/init.lua"; echo "-- tn" > "$HOME/.hammerspoon/typing-nag.lua"; touch "$HOME/.hammerspoon/.typing-nag-installed-hammerspoon"; }
H() { echo "$HOME/.hammerspoon"; }

echo "== A: your Mac today (Hammerspoon + typing nag, which installed it)"
sudo mkdir -p /Applications/Hammerspoon.app; newhome; typingnag
out=$(bash "$PKG/install.sh" 2>&1); echo "$out" | sed 's/^/   | /'
ok "A fresh message" '[[ "$out" == *"Installing layout fix 1.0"* && "$out" == *"press ⌘'"'"'"* ]]'
ok "A module installed + version stamped" 'grep -q "^local VERSION = \"1.0\"$" "$(H)/layout-fix.lua"'
ok "A embedded module identical to source" '[ "$(sed "s/__VERSION__/1.0/" "$PKG/layout-fix.lua" | sha256sum)" = "$(sha256sum < "$(H)/layout-fix.lua")" ]'
ok "A typing nag lines kept" 'grep -q "typing-nag$" "$(H)/init.lua" && [ $(grep -c "typing-nag$" "$(H)/init.lua") = 2 ]'
ok "A require + autoLaunch lines added" '[ $(grep -c "layout-fix$" "$(H)/init.lua") = 2 ]'
ok "A marker adopted" '[ -f "$(H)/.layout-fix-installed-hammerspoon" ] && [ ! -f "$(H)/.typing-nag-installed-hammerspoon" ]'
ok "A config + uninstaller created" '[ -f "$(H)/layout-fix-config.lua" ] && [ -f "$(H)/layout-fix-uninstall.sh" ]'
ok "A no brew install" '! grep -q "brew install" "$LOG"'

echo "== B: run again (same version), with your own settings"
echo 'return { switchLayout = false } -- mine' > "$(H)/layout-fix-config.lua"
out=$(bash "$PKG/install.sh" 2>&1)
ok "B reinstall message" '[[ "$out" == *"already installed. Reinstalling"* && "$out" == *"reinstalled"* ]]'
ok "B no duplicate init lines" '[ $(grep -c "layout-fix$" "$(H)/init.lua") = 2 ]'
ok "B your config kept" 'grep -q "mine" "$(H)/layout-fix-config.lua"'

echo "== C: update from an older version"
sed -i 's/^local VERSION = "1.0"$/local VERSION = "0.9"/' "$(H)/layout-fix.lua"
out=$(bash "$PKG/install.sh" 2>&1); echo "$out" | sed 's/^/   | /' | head -12
ok "C update message + notes" '[[ "$out" == *"Updating layout fix 0.9 → 1.0"* && "$out" == *"What'"'"'s new in 1.0"* && "$out" == *"  • First release"* ]]'
ok "C config still kept" 'grep -q "mine" "$(H)/layout-fix-config.lua"'

echo "== D: uninstall while typing nag is still installed"
out=$(bash "$(H)/layout-fix-uninstall.sh" 2>&1)
ok "D files removed" '[ ! -f "$(H)/layout-fix.lua" ] && [ ! -f "$(H)/layout-fix-config.lua" ] && [ ! -f "$(H)/layout-fix-uninstall.sh" ]'
ok "D only layout-fix lines removed" '[ $(grep -c "layout-fix$" "$(H)/init.lua") = 0 ] && [ $(grep -c "typing-nag$" "$(H)/init.lua") = 2 ]'
ok "D marker handed back to typing nag" '[ -f "$(H)/.typing-nag-installed-hammerspoon" ] && [ ! -f "$(H)/.layout-fix-installed-hammerspoon" ]'
ok "D Hammerspoon kept + restarted" '[ -d /Applications/Hammerspoon.app ] && ! grep -q "brew uninstall" "$LOG" && grep -q "open -g -a Hammerspoon" "$LOG"'

echo "== E: typing nag uninstalled first (its uninstaller must leave Hammerspoon alone)"
newhome; typingnag; bash "$PKG/install.sh" >/dev/null 2>&1
# what typing nag's uninstaller does: strip its lines + files; it removes Hammerspoon only if ITS marker exists
sed -i '/-- typing-nag$/d' "$(H)/init.lua"; rm -f "$(H)/typing-nag.lua"
ok "E typing nag's marker is gone, so its uninstaller keeps Hammerspoon" '[ ! -f "$(H)/.typing-nag-installed-hammerspoon" ]'
ok "E layout fix still loads at login" 'grep -q "^hs.autoLaunch(true) -- layout-fix$" "$(H)/init.lua"'
out=$(bash "$(H)/layout-fix-uninstall.sh" 2>&1)
ok "E last one out removes Hammerspoon" 'grep -q "brew uninstall --cask hammerspoon" "$LOG" && [ ! -d /Applications/Hammerspoon.app ] && [ ! -d "$(H)" ]'

echo "== F: Mac without Hammerspoon"
sudo rm -rf /Applications/Hammerspoon.app; newhome
out=$(bash "$PKG/install.sh" 2>&1)
ok "F brew installs Hammerspoon + own marker" 'grep -q "brew install --cask hammerspoon" "$LOG" && [ -f "$(H)/.layout-fix-installed-hammerspoon" ]'
ok "F permission instructions" '[[ "$out" == *"Accessibility"* ]]'
ok "F init.lua has exactly our 2 lines" '[ $(wc -l < "$(H)/init.lua") = 2 ]'

echo "== G: your own Hammerspoon (no marker): uninstall leaves it"
sudo mkdir -p /Applications/Hammerspoon.app; newhome; mkdir -p "$(H)"; echo 'print("my config")' > "$(H)/init.lua"
bash "$PKG/install.sh" >/dev/null 2>&1
ok "G no autoLaunch line added to your setup" '! grep -q "autoLaunch" "$(H)/init.lua"'
bash "$(H)/layout-fix-uninstall.sh" >/dev/null 2>&1
ok "G your config untouched, Hammerspoon kept" '[ "$(cat "$(H)/init.lua")" = "print(\"my config\")" ] && [ -d /Applications/Hammerspoon.app ]'

echo "== H: Hammerspoon never confirms the load"
newhome; typingnag
cat > "$STUB/open" <<'S'
#!/bin/bash
echo "open $*" >> "$LOG"
S
chmod +x "$STUB/open"; out=$(bash "$PKG/install.sh" 2>&1)
ok "H warns instead of claiming success" '[[ "$out" == *"didn'"'"'t confirm it loaded"* ]]'
sudo rm -rf /Applications/Hammerspoon.app /Applications 2>/dev/null
echo "installer: $pass passed, $fail failed"
