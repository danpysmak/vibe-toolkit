#!/bin/bash
# Layout fix: select text typed in the wrong keyboard layout, press ⌘' and it's retyped in the
# right one (ghbdtn → привет, руддщ → hello). The keyboard layout switches too.
# Installs Hammerspoon (if missing), drops ~/.hammerspoon/layout-fix.lua, loads it from init.lua.
# Already installed? Running this again updates it in place; layout-fix-config.lua is kept.
# Remove everything: bash ~/.hammerspoon/layout-fix-uninstall.sh
# (install.sh is generated from install.src.sh by build.sh: version + notes from CHANGELOG.md,
# layout-fix.lua embedded)
set -euo pipefail

NEW="__VERSION__"
OLD=""
HS=~/.hammerspoon
if [ -f "${HS}/layout-fix.lua" ]; then
  OLD=$(sed -n 's/^local VERSION = "\(.*\)"$/\1/p' "${HS}/layout-fix.lua")
fi
if [ -z "${OLD}" ]; then echo "Installing layout fix ${NEW}…"
elif [ "${OLD}" = "${NEW}" ]; then echo "Layout fix ${NEW} is already installed. Reinstalling it…"
else echo "Updating layout fix ${OLD} → ${NEW}…"; fi

mkdir -p "${HS}"
# Hammerspoon can be shared with typing nag. The marker file means "one of these tools installed
# Hammerspoon, so the last one uninstalled removes it". While layout fix is installed it holds
# the marker (so uninstalling typing nag leaves Hammerspoon alone), and hands it back on uninstall.
INSTALLED_HS=""
if [ ! -d /Applications/Hammerspoon.app ]; then
  command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
  brew install --cask hammerspoon
  touch "${HS}/.layout-fix-installed-hammerspoon"
  INSTALLED_HS=1
elif [ -f "${HS}/.typing-nag-installed-hammerspoon" ]; then
  mv "${HS}/.typing-nag-installed-hammerspoon" "${HS}/.layout-fix-installed-hammerspoon"
fi

cat > "${HS}/layout-fix.lua" <<'LUA'
__MODULE__
LUA

cat > "${HS}/layout-fix-uninstall.sh" <<'SH'
#!/bin/bash
# Removes layout fix. Removes Hammerspoon too if one of these tools installed it and nothing
# else of theirs (typing nag) still needs it.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
HS=~/.hammerspoon
killall Hammerspoon 2>/dev/null && sleep 1
sed -i '' '/-- layout-fix$/d' "${HS}/init.lua" 2>/dev/null
rm -f "${HS}/layout-fix.lua" "${HS}/layout-fix-config.lua" "${HS}/layout-fix-uninstall.sh"
defaults delete org.hammerspoon.Hammerspoon layoutFix.loadedAt 2>/dev/null
if [ -f "${HS}/.layout-fix-installed-hammerspoon" ] && [ -f "${HS}/typing-nag.lua" ]; then
  mv "${HS}/.layout-fix-installed-hammerspoon" "${HS}/.typing-nag-installed-hammerspoon"
  open -g -a Hammerspoon  # typing nag still uses it
elif [ -f "${HS}/.layout-fix-installed-hammerspoon" ]; then
  rm -f "${HS}/.layout-fix-installed-hammerspoon"
  brew uninstall --cask hammerspoon 2>/dev/null || rm -rf /Applications/Hammerspoon.app
  defaults delete org.hammerspoon.Hammerspoon 2>/dev/null
  tccutil reset All org.hammerspoon.Hammerspoon 2>/dev/null
  [ -s "${HS}/init.lua" ] && grep -q '[^[:space:]]' "${HS}/init.lua" || rm -f "${HS}/init.lua"
  rmdir "${HS}/Spoons" "${HS}" 2>/dev/null
else
  open -g -a Hammerspoon  # it was yours before layout fix; leave it running
fi
osascript -e 'display notification "Layout fix removed." with title "Layout fix"'
echo "Layout fix removed."
SH

# Your settings: created once, never overwritten by updates.
[ -f "${HS}/layout-fix-config.lua" ] || cat > "${HS}/layout-fix-config.lua" <<'LUA'
-- Layout fix settings. Updates never touch this file.
-- Uncomment and change anything, then reload Hammerspoon (typing nag's mic menu → Reload, or the
-- Hammerspoon menu bar icon → Reload Config). All options are at the top of layout-fix.lua.
return {
  -- hotkey       = { mods = { "cmd" }, key = "'" },  -- e.g. { mods = { "cmd", "alt" }, key = "a" }
  -- switchLayout = true,                             -- false: fix the text, leave the layout alone
  -- english      = "com.apple.keylayout.US",
  -- russian      = "com.apple.keylayout.RussianWin",
  -- restoreAfter = 0.5,  -- seconds; raise it if an app ever pastes your old clipboard instead
  -- alertWhenNothingSelected = true,
}
LUA

# Every line layout fix adds to init.lua ends in "-- layout-fix" so uninstall can strip exactly those.
touch "${HS}/init.lua"
grep -q -- 'require("layout-fix") -- layout-fix$' "${HS}/init.lua" \
  || echo 'layoutFix = require("layout-fix") -- layout-fix' >> "${HS}/init.lua"
if [ -f "${HS}/.layout-fix-installed-hammerspoon" ]; then
  grep -q -- '^hs.autoLaunch(true) -- layout-fix$' "${HS}/init.lua" \
    || echo 'hs.autoLaunch(true) -- layout-fix' >> "${HS}/init.lua"
fi

# Restart Hammerspoon and wait for layout fix to report a clean load.
BEFORE=$(defaults read org.hammerspoon.Hammerspoon layoutFix.loadedAt 2>/dev/null || true)
killall Hammerspoon 2>/dev/null && sleep 1 || true
open -g -a Hammerspoon
LOADED=""
for _ in $(seq 1 20); do
  sleep 0.5
  NOW=$(defaults read org.hammerspoon.Hammerspoon layoutFix.loadedAt 2>/dev/null || true)
  if [ -n "${NOW}" ] && [ "${NOW}" != "${BEFORE}" ]; then LOADED=1; break; fi
done

echo
if [ -n "${INSTALLED_HS}" ]; then
  echo "Done. One more step: macOS will ask to allow Hammerspoon under"
  echo "  System Settings → Privacy & Security → Accessibility. Turn it on, then"
  echo "  Hammerspoon menu bar icon → Reload Config."
elif [ -z "${LOADED}" ]; then
  echo "Installed, but Hammerspoon didn't confirm it loaded. Open the Hammerspoon console"
  echo "(Hammerspoon menu bar icon → Console) to see why."
elif [ -n "${OLD}" ] && [ "${OLD}" != "${NEW}" ]; then
  echo "Updated to ${NEW}. Your layout-fix-config.lua is kept."
  echo
  echo "What's new in ${NEW}:"
  cat <<'NOTES'
__NOTES__
NOTES
elif [ -n "${OLD}" ]; then
  echo "Done. Layout fix ${NEW} reinstalled."
else
  echo "Done. Select text typed in the wrong layout and press ⌘' (Cmd + the ' key)."
fi
echo "Remove it later: bash ~/.hammerspoon/layout-fix-uninstall.sh"
