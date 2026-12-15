#!/bin/bash
# Exercises the vibe-toolkit command in a throwaway HOME with stand-ins for macOS commands:
# install, moving in tools from before Vibe Toolkit, update, status, uninstall, share and new.
# "Hammerspoon starting" runs the real init.lua, hub and tools on the strict fake Hammerspoon
# (test/run-hub.lua), so what's checked is what the installed files actually do.
# Linux only (the cloud sandbox): it fakes /Applications/Hammerspoon.app with sudo.
# It works on a throwaway copy of the package (never the repo itself: update would git pull it).
# Run: bash test/install-test.sh
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
PKG=$(mktemp -d)/vibe-toolkit; mkdir -p "${PKG}"
v() { awk '/^## /{print $2; exit}' "${REPO}/$1"; }  # the version a CHANGELOG says
TN=$(v tools/typing-nag/CHANGELOG.md); LF=$(v tools/language-fix/CHANGELOG.md); TMF=$(v tools/telegram-mic-fix/CHANGELOG.md); LA=$(v tools/look-away/CHANGELOG.md); VT=$(v CHANGELOG.md)
cp -R "${REPO}"/{vibe-toolkit,CHANGELOG.md,README.md,hub,tools,templates,test,lib} "${PKG}/"
T=$(mktemp -d); STUB="${T}/stub"; mkdir -p "${STUB}" "${T}/brew/bin"; LOG="${T}/log"; DEF="${T}/defaults"; mkdir -p "${DEF}/.typed"
export LOG DEF T REPO
cat > "${STUB}/open" <<'S'
#!/bin/bash
echo "open $*" >> "${LOG}"
case "$*" in *"-a Hammerspoon"*)
  touch "${T}/hs-running"
  lua "${REPO}/test/run-hub.lua" "${HOME}/.hammerspoon" "${DEF}" >> "${LOG}" 2>&1 ;;
esac
S
cat > "${STUB}/killall" <<'S'
#!/bin/bash
echo "killall $*" >> "${LOG}"; rm -f "${T}/hs-running"
S
cat > "${STUB}/pgrep" <<'S'
#!/bin/bash
[ "$*" = "-x Hammerspoon" ] && [ -f "${T}/hs-running" ]
S
cat > "${STUB}/defaults" <<'S'
#!/bin/bash
# Hammerspoon's settings, one file per key (what `defaults read` prints; .typed/ has the Lua value).
cmd=$1; dom=$2; key=${3:-}
[ "${dom}" = org.hammerspoon.Hammerspoon ] || { echo "defaults: unexpected domain ${dom}" >> "${LOG}"; exit 1; }
case "${cmd}" in
  read)
    if [ -n "${key}" ]; then cat "${DEF}/${key}" 2>/dev/null || exit 1
    else echo "{"; for f in "${DEF}"/*; do [ -f "${f}" ] && printf '    "%s" = "%s";\n' "$(basename "${f}")" "$(cat "${f}")"; done; echo "}"; fi ;;
  delete)
    if [ -n "${key}" ]; then echo "defaults delete ${key}" >> "${LOG}"; [ -f "${DEF}/${key}" ] || exit 1; rm -f "${DEF}/${key}" "${DEF}/.typed/${key}"
    else echo "defaults delete ALL" >> "${LOG}"; rm -f "${DEF}"/* "${DEF}"/.typed/*; fi ;;
  *) echo "defaults: unexpected ${cmd}" >> "${LOG}"; exit 1 ;;
esac
S
cat > "${STUB}/brew" <<'S'
#!/bin/bash
echo "brew $*" >> "${LOG}"
case "$1" in
  --prefix) echo "${T}/brew" ;;
  list) [ -d /Applications/Hammerspoon.app ]; exit $? ;;
  install) sudo mkdir -p /Applications/Hammerspoon.app ;;
  uninstall) [ -n "${BREW_FAIL:-}" ] && exit 1; sudo rm -rf /Applications/Hammerspoon.app ;;
esac
exit 0
S
cat > "${STUB}/osascript" <<'S'
#!/bin/bash
# The JavaScript "move to Trash" call: move the last argument into ~/.Trash.
if [ "$1" = "-l" ]; then
  for last; do :; done
  mkdir -p "${HOME}/.Trash"; mv "${last}" "${HOME}/.Trash/" && echo true; exit 0
fi
echo "osascript $*" >> "${LOG}"
S
cat > "${STUB}/rm" <<'S'
#!/bin/bash
# With BREW_FAIL set, Hammerspoon can't be removed (this sandbox would let anyone delete it).
if [ -n "${BREW_FAIL:-}" ]; then for a; do [ "${a}" = /Applications/Hammerspoon.app ] && exit 1; done; fi
exec /usr/bin/rm "$@"
S
for c in tccutil sleep; do printf '#!/bin/bash\necho "%s $*" >> "${LOG}"\n' "${c}" > "${STUB}/${c}"; done
chmod +x "${STUB}"/*
export PATH="${STUB}:${PATH}"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

pass=0; fail=0
ok() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
newhome() { export HOME=$(mktemp -d); : > "${LOG}"; rm -rf "${DEF}"; mkdir -p "${DEF}/.typed"; rm -f "${T}/hs-running" "${T}/brew/bin/vibe-toolkit"; unset FAKE_AX; }
H() { echo "${HOME}/.hammerspoon"; }
R() { echo "${HOME}/.hammerspoon/vibe-toolkit"; }
set_setting() { printf '%s' "$2" > "${DEF}/$1"; printf '%s' "$3" > "${DEF}/.typed/$1"; }  # key, shown, typed
setting() { cat "${DEF}/$1" 2>/dev/null; }
vt() { bash "${PKG}/vibe-toolkit" "$@" 2>&1 < /dev/null; }
hs_lines() { grep -c -- "$1\$" "$(H)/init.lua" 2>/dev/null || true; }
show() { echo "$1" | sed 's/^/   | /'; }
# Typing nag 1.1 as its old installer left it (what's on the owner's Mac on 2026-12-01).
legacy_typing_nag() {
  local v=${1:-1.1}
  mkdir -p "$(H)/typing-nag-sounds" "$(H)/Spoons"
  printf 'typingNag = require("typing-nag") -- typing-nag\nhs.autoLaunch(true) -- typing-nag\n' >> "$(H)/init.lua"
  printf -- '-- old module\nlocal VERSION = "%s"\n' "${v}" > "$(H)/typing-nag.lua"
  echo 'return { threshold = 80 } -- mine' > "$(H)/typing-nag-config.lua"
  echo '#!/bin/bash' > "$(H)/typing-nag-uninstall.sh"; touch "$(H)/typing-nag-sounds/club-bonk.mp3"
  touch "$(H)/.typing-nag-installed-hammerspoon"
  set_setting typingNag.voice 0 b:0
  set_setting typingNag.day "$(date +%Y-%m-%d)" "s:$(date +%Y-%m-%d)"
  set_setting typingNag.nags 4 n:4
  set_setting typingNag.loadedAt "2026-11-28 15:59:14" "s:2026-11-28 15:59:14"
}

echo "== A: the owner's Mac today (Hammerspoon + typing nag 1.1, which installed it) → install --all"
sudo mkdir -p /Applications/Hammerspoon.app; newhome; legacy_typing_nag 1.1
out=$(vt install --all); show "${out}"
ok "A moves typing nag in" '[[ "${out}" == *"Moving Typing Nag 1.1 into Vibe Toolkit"* ]]'
ok "A says it updates 1.1 → ${TN}" '[[ "${out}" == *"Updating Typing Nag 1.1 → ${TN}"* ]]'
ok "A installs language fix" '[[ "${out}" == *"Installing Language Fix ${LF}"* ]]'
ok "A both confirmed running by the hub" '[[ "${out}" == *"✓ Language Fix ${LF} is running"* && "${out}" == *"✓ Typing Nag ${TN} is running"* ]]'
ok "A what's new covers 1.2 to ${TN}" '[[ "${out}" == *"What'"'"'s new in Typing Nag since 1.1"* && "${out}" == *"  ${TN}"* && "${out}" == *"  1.2"* && "${out}" != *"  1.1"$'"'"'\n'"'"'* ]]'
ok "A installs look away, and the hub confirms it" '[[ "${out}" == *"Installing Look Away ${LA}"* && "${out}" == *"✓ Look Away ${LA} is running"* ]]'
ok "A look away got its chime, icons and settings template" '[ -f "$(R)/tools/look-away/sounds/chime.mp3" ] && [ -f "$(R)/tools/look-away/icons/on.png" ] && grep -q "Look Away settings" "$(R)/config/look-away.lua"'
ok "A telegram mic fix skipped off a Mac" '[[ "${out}" == *"Skipping Telegram Mic Fix: it can only be installed on a Mac"* ]]'
ok "A old files moved to the Trash" '[ -f "${HOME}/.Trash/typing-nag.lua" ] && [ -d "${HOME}/.Trash/typing-nag-sounds" ] && [ -f "${HOME}/.Trash/typing-nag-uninstall.sh" ]'
ok "A nothing old left in ~/.hammerspoon" '[ ! -e "$(H)/typing-nag.lua" ] && [ ! -e "$(H)/typing-nag-sounds" ] && [ ! -e "$(H)/typing-nag-config.lua" ]'
ok "A your settings file moved, content kept" 'grep -q "mine" "$(R)/config/typing-nag.lua"'
ok "A language fix got the settings template" 'grep -q "Language Fix settings" "$(R)/config/language-fix.lua"'
ok "A init.lua: old lines gone, 4 new ones, the icon line first" '[ "$(hs_lines "-- typing-nag")" = 0 ] && [ "$(hs_lines "-- vibe-toolkit")" = 4 ] && [ "$(head -1 "$(H)/init.lua")" = "hs.menuIcon(true) -- vibe-toolkit" ] && grep -q "^hs.autoLaunch(true) -- vibe-toolkit$" "$(H)/init.lua"'
ok "A marker handed to Vibe Toolkit" '[ -f "$(H)/.vibe-toolkit-installed-hammerspoon" ] && [ ! -f "$(H)/.typing-nag-installed-hammerspoon" ]'
ok "A typing nag settings kept (voice off, today's count)" '[ "$(setting typingNag.voice)" = 0 ] && [ "$(setting typingNag.nags)" = 4 ]'
ok "A old loadedAt removed" '[ -z "$(setting typingNag.loadedAt)" ]'
ok "A the hub hid Hammerspoon's icon (it installed Hammerspoon), keeps it at login; one icon: the bag" 'grep -q "hammerspoon: menuIcon=false autoLaunch=true icons=vibe-toolkit$" "${LOG}"'
ok "A command linked into Homebrew's bin" '[ "$(readlink "${T}/brew/bin/vibe-toolkit")" = "$(R)/vibe-toolkit" ]'
ok "A installed copy remembers its package" '[ "$(cat "$(R)/source")" = "${PKG}" ]'
ok "A icons installed: the hub's and each tool's" '[ -f "$(R)/icons/on.png" ] && [ -f "$(R)/icons/off.png" ] && [ -f "$(R)/tools/language-fix/icons/on.png" ] && [ -f "$(R)/tools/typing-nag/icons/off.png" ]'
ok "A versions stamped" 'grep -q "^version=${TN}$" "$(R)/tools/typing-nag/tool.conf" && grep -q "^local VERSION = \"${VT}\"$" "$(R)/hub.lua"'
ok "A no Hammerspoon install" '! grep -q "brew install" "${LOG}"'
ok "A no errors from the hub" '! grep -q "vibe-toolkit:\|init.lua failed" "${LOG}"'

echo "== B: status, through the link in Homebrew's bin"
out=$(bash "${T}/brew/bin/vibe-toolkit" 2>&1); show "${out}"
row() { printf '  %-20s %-10s %-10s %s' "$@"; }  # a line of the status table, padded like the command pads it
ok "B lists both tools as on" '[[ "${out}" == *"$(row "Typing Nag" "${TN}" "${TN}" on)"* && "${out}" == *"$(row "Language Fix" "${LF}" "${LF}" on)"* ]]'
ok "B telegram not installed" '[[ "${out}" == *"$(row "Telegram Mic Fix" - "${TMF}" "not installed")"* ]]'
ok "B health checks" '[[ "${out}" == *"✓ Hammerspoon is running"* && "${out}" == *"✓ Hammerspoon has Accessibility permission"* ]]'
set_setting vibeToolkit.language-fix.off 1 b:1
p=$(( $(date +%s) + 1800 )); set_setting vibeToolkit.typing-nag.pausedUntil "${p}" "n:${p}"
out=$(vt)
ok "B shows off and paused" '[[ "${out}" == *"Language Fix "*" off"* && "${out}" == *"paused until $(date -d "@${p}" +%H:%M)"* ]]'
rm -f "${DEF}/vibeToolkit.language-fix.off" "${DEF}/vibeToolkit.typing-nag.pausedUntil" "${DEF}/.typed/vibeToolkit."*

echo "== C: install again (same versions)"
echo 'return { switchLayout = false } -- mine too' > "$(R)/config/language-fix.lua"
out=$(vt install typing-nag language-fix)
ok "C reinstall messages" '[[ "${out}" == *"Typing Nag ${TN} is already installed. Reinstalling it"* && "${out}" == *"✓ Language Fix ${LF} is running"* ]]'
ok "C no duplicate init lines" '[ "$(hs_lines "-- vibe-toolkit")" = 4 ]'
ok "C your settings kept" 'grep -q "mine too" "$(R)/config/language-fix.lua" && grep -q "mine" "$(R)/config/typing-nag.lua"'
ok "C no what's new" '[[ "${out}" != *"What'"'"'s new"* ]]'

echo "== D: update from a copy that isn't a git clone"
out=$(vt update)
ok "D nothing to download, nothing to do" '[[ "${out}" == *"isn'"'"'t a git clone"* && "${out}" == *"Everything installed is up to date."* ]]'

echo "== E: a tool that doesn't load"
PKG2=$(mktemp -d); cp -R "${PKG}"/. "${PKG2}/"
echo "local broken = = 1" >> "${PKG2}/tools/language-fix/language-fix.lua"
out=$(bash "${PKG2}/vibe-toolkit" install language-fix 2>&1 < /dev/null); show "$(echo "${out}" | grep '✗')"
ok "E says which tool and why" '[[ "${out}" == *"✗ Language Fix didn'"'"'t load: "*"language-fix.lua:"*"expected"* && "${out}" != *"load: didn"* ]]'
ok "E status shows it" '[[ "$(vt)" == *"didn'"'"'t load"* ]]'
ok "E the other tool still runs" '[ "$(setting vibeToolkit.typing-nag.loaded)" = ok ]'
out=$(vt install language-fix)
ok "E reinstalling the good version fixes it" '[[ "${out}" == *"✓ Language Fix ${LF} is running"* ]]'
ok "E …and points the installed copy back at its package" '[ "$(cat "$(R)/source")" = "${PKG}" ]'

echo "== F: uninstall one tool"
set_setting languageFix.something 1 n:1; set_setting vibeToolkit.language-fix.pinned 1 b:1
out=$(vt uninstall language-fix); show "${out}"
ok "F checks pass" '[[ "${out}" == *"✓ Language Fix: its files are gone"* && "${out}" == *"✓ Language Fix: its settings are gone"* && "${out}" == *"Done: completely removed."* ]]'
ok "F files and settings gone" '[ ! -e "$(R)/tools/language-fix" ] && [ ! -e "$(R)/config/language-fix.lua" ] && [ -z "$(setting languageFix.something)" ] && [ -z "$(setting vibeToolkit.language-fix.pinned)" ]'
ok "F the rest stays" '[ -d "$(R)/tools/typing-nag" ] && [ "$(hs_lines "-- vibe-toolkit")" = 4 ] && [ "$(setting typingNag.voice)" = 0 ]'
ok "F hub reloaded without it" '[[ "${out}" == *"✓ Vibe Toolkit reloaded without it"* ]] && [ -z "$(setting vibeToolkit.language-fix.loaded)" ]'

echo "== G: the installed command without its package folder"
mv "${PKG}" "${PKG}.away"
out=$(bash "$(R)/vibe-toolkit" 2>&1); out2=$(bash "$(R)/vibe-toolkit" install --all 2>&1)
mv "${PKG}.away" "${PKG}"
ok "G status still works" '[[ "${out}" == *"Typing Nag"*"${TN}"*"on"* ]]'
ok "G install explains what to do" '[[ "${out2}" == *"is gone. Clone it again"* ]]'

echo "== H: uninstall everything (Vibe Toolkit installed Hammerspoon)"
out=$(bash "${T}/brew/bin/vibe-toolkit" uninstall --all 2>&1); show "${out}"
ok "H all checks pass" '[[ "${out}" == *"Done: completely removed."* && "${out}" != *"✗"* ]]'
ok "H Hammerspoon removed, with its settings and permission" '[ ! -d /Applications/Hammerspoon.app ] && grep -q "brew uninstall --cask hammerspoon" "${LOG}" && grep -q "defaults delete ALL" "${LOG}" && grep -q "tccutil reset All org.hammerspoon.Hammerspoon" "${LOG}"'
ok "H ~/.hammerspoon gone (only our lines were in init.lua)" '[ ! -e "$(H)" ]'
ok "H link removed" '[ ! -e "${T}/brew/bin/vibe-toolkit" ] && [ ! -L "${T}/brew/bin/vibe-toolkit" ]'
ok "H asked the hub to take Hammerspoon out of login items first" 'grep -q "open -g hammerspoon://vibe-toolkit-autolaunch-off" "${LOG}"'
ok "H checked Hammerspoon and the tool's own settings" '[[ "${out}" == *"✓ Hammerspoon is removed"* && "${out}" == *"✓ Typing Nag: its settings are gone"* ]]'

echo "== I: a Mac without Hammerspoon, no Accessibility yet"
newhome; export FAKE_AX=0
out=$(vt install typing-nag); show "$(echo "${out}" | tail -6)"
ok "I Hammerspoon installed by Homebrew, marked as ours" 'grep -q "brew install --cask hammerspoon" "${LOG}" && [ -f "$(H)/.vibe-toolkit-installed-hammerspoon" ]'
ok "I says how to give Accessibility" '[[ "${out}" == *"Privacy & Security → Accessibility"* ]]'
ok "I only typing nag installed" '[ -d "$(R)/tools/typing-nag" ] && [ ! -e "$(R)/tools/language-fix" ]'
ok "I init.lua is exactly our 4 lines" '[ "$(wc -l < "$(H)/init.lua")" = 4 ]'
unset FAKE_AX
out=$(vt uninstall typing-nag)
ok "I last tool out removes Vibe Toolkit and Hammerspoon" '[[ "${out}" == *"Removing Vibe Toolkit'"'"'s menu"* ]] && [ ! -d /Applications/Hammerspoon.app ] && [ ! -e "$(H)" ]'

echo "== J: your own Hammerspoon and init.lua (no marker)"
sudo mkdir -p /Applications/Hammerspoon.app; newhome; mkdir -p "$(H)"; echo 'print("my config")' > "$(H)/init.lua"
set_setting myOwnSetting 7 n:7
set_setting "NSStatusItem Preferred Position mine" 120 n:120
out=$(vt install --all)
set_setting "NSStatusItem Preferred Position vibe-toolkit" 300 n:300
set_setting "NSStatusItem Visible vibe-toolkit.typing-nag" 1 b:1
ok "J your line kept, ours added, no autoLaunch" 'grep -q "my config" "$(H)/init.lua" && [ "$(hs_lines "-- vibe-toolkit")" = 2 ] && ! grep -q autoLaunch "$(H)/init.lua"'
ok "J Hammerspoon's icon left alone" 'grep -q "hammerspoon: menuIcon=nil autoLaunch=nil" "${LOG}"'
out=$(vt uninstall --all)
ok "J init.lua back to yours exactly" '[ "$(cat "$(H)/init.lua")" = "print(\"my config\")" ]'
ok "J Hammerspoon kept, restarted, your settings untouched" '[ -d /Applications/Hammerspoon.app ] && ! grep -q "brew uninstall" "${LOG}" && [ "$(setting myOwnSetting)" = 7 ] && [ -z "$(ls "${DEF}" | grep vibeToolkit)" ]'
ok "J where macOS kept our icons' positions is cleaned up, yours stays" '[ -z "$(ls "${DEF}" | grep "vibe-toolkit")" ] && [ "$(setting "NSStatusItem Preferred Position mine")" = 120 ]'
ok "J no login item call for a Hammerspoon that isn't ours" '! grep -q "autolaunch-off" "${LOG}"'
ok "J Hammerspoon left running" '[ -f "${T}/hs-running" ]'

echo "== K: the other Mac: typing nag 1.4 + layout fix 1.0 (now Language Fix) from the old installers"
newhome; legacy_typing_nag 1.4
printf 'layoutFix = require("layout-fix") -- layout-fix\nhs.autoLaunch(true) -- layout-fix\n' >> "$(H)/init.lua"
printf 'local VERSION = "1.0"\n' > "$(H)/layout-fix.lua"; echo 'return {} -- lf' > "$(H)/layout-fix-config.lua"; touch "$(H)/layout-fix-uninstall.sh"
mv "$(H)/.typing-nag-installed-hammerspoon" "$(H)/.layout-fix-installed-hammerspoon"
set_setting layoutFix.loadedAt x s:x
out=$(vt install typing-nag)
ok "K both move in, even though only one was named" '[[ "${out}" == *"Moving Typing Nag 1.4"* && "${out}" == *"Moving layout-fix 1.0 into Vibe Toolkit as Language Fix (its new name)"* && "${out}" == *"Updating Language Fix 1.0 → ${LF}"* ]]'
ok "K what's new lists each version since 1.0" '[[ "${out}" == *"What'"'"'s new in Language Fix since 1.0:"$'"'"'\n'"'"'"  ${LF}"* && "${out}" == *"    • Layout Fix is now called Language Fix"* ]]'
ok "K old lines and files gone, configs moved" '[ "$(hs_lines "-- layout-fix")" = 0 ] && [ ! -e "$(H)/layout-fix.lua" ] && grep -q "lf" "$(R)/config/language-fix.lua" && [ -z "$(setting layoutFix.loadedAt)" ]'
ok "K the old layout-fix files went to the Trash under their old names" '[ -f "${HOME}/.Trash/layout-fix.lua" ] && [ -f "${HOME}/.Trash/layout-fix-config.lua" ] && [ -f "${HOME}/.Trash/layout-fix-uninstall.sh" ]'
ok "K status lists it as Language Fix, on" '[[ "$(vt)" == *"$(row "Language Fix" "${LF}" "${LF}" on)"* ]]'
ok "K marker converted" '[ -f "$(H)/.vibe-toolkit-installed-hammerspoon" ] && [ ! -f "$(H)/.layout-fix-installed-hammerspoon" ]'

echo "== L: update through git"
ORIGIN=$(mktemp -d); cp -R "${PKG}"/. "${ORIGIN}/"
(cd "${ORIGIN}" && git init -q && git add -A && git commit -qm init)
CLONE=$(mktemp -d)/vt; git clone -q "${ORIGIN}" "${CLONE}"
newhome; vt_clone() { bash "${CLONE}/vibe-toolkit" "$@" 2>&1 < /dev/null; }
vt_clone install --all >/dev/null
out=$(vt_clone update)
ok "L nothing new" '[[ "${out}" == *"Everything installed is up to date."* && "${out}" != *"New in Vibe Toolkit"* ]]'
(cd "${ORIGIN}" && sed -i "0,/^## /s//## 9.9 — 2026-12-02\n- Louder.\n\n## /" tools/typing-nag/CHANGELOG.md && git commit -qam "typing nag 9.9")
out=$(bash "${T}/brew/bin/vibe-toolkit" update 2>&1 < /dev/null); show "${out}"
ok "L pulls and updates only what changed" '[[ "${out}" == *"Updating Typing Nag ${TN} → 9.9"* && "${out}" != *"Language Fix"* && "${out}" == *"  • Louder."* ]]'
ok "L installed" 'grep -q "^version=9.9$" "$(R)/tools/typing-nag/tool.conf"'
# A tool built later (the way Claude starts one: a copy of the template) reaches you through update.
new_tool() {  # new_tool <package dir> <id> <Name>
  cp -R "$1/templates/hammerspoon-tool" "$1/tools/$2"; mv "$1/tools/$2/tool.lua" "$1/tools/$2/$2.lua"
  find "$1/tools/$2" -type f | while read -r f; do sed -i -e "s/__ID__/$2/g" -e "s/__NAME__/$3/g" -e "s/__DATE__/2026-12-02/g" "${f}"; done
}
(cd "${ORIGIN}" && new_tool . clipboard-fix "Clipboard Fix" && git add -A && git commit -qm "clipboard fix")
out=$(bash "${T}/brew/bin/vibe-toolkit" update 2>&1 < /dev/null); show "${out}"
ok "L a new tool is offered, with how to install it" '[[ "${out}" == *"New in Vibe Toolkit: Clipboard Fix: One line"*"To install it: vibe-toolkit install clipboard-fix"* ]] && [ ! -e "$(R)/tools/clipboard-fix" ]'
out=$(bash "${T}/brew/bin/vibe-toolkit" update 2>&1 < /dev/null)
ok "L …only once" '[[ "${out}" != *"New in Vibe Toolkit"* && "${out}" == *"Everything installed is up to date."* ]]'
(cd "${ORIGIN}" && new_tool . window-fix "Window Fix" && git add -A && git commit -qm "window fix")
out=$(printf 'y\n' | script -qec "bash ${T}/brew/bin/vibe-toolkit update" /dev/null 2>&1); show "$(echo "${out}" | tr -d '\r' | grep -i "window fix")"
ok "L in a Terminal window it asks, and yes installs it" '[[ "${out}" == *"Install it? [Y/n]"* && "${out}" == *"Installing Window Fix 0.1"* && "${out}" == *"Window Fix 0.1 is running"* ]]'

echo "== M: share"
SH=$(mktemp -d); cp -R "${PKG}"/. "${SH}/"
out=$(bash "${SH}/vibe-toolkit" share 2>&1); show "${out}"
ZIP=$(ls "${SH}"/share/vibe-toolkit-*.zip 2>/dev/null)
ok "M one zip" '[ -f "${ZIP}" ] && [[ "${out}" == *"can only be built on a Mac"* ]]'
list=$(python3 -c "import zipfile,sys; print('\n'.join(zipfile.ZipFile(sys.argv[1]).namelist()))" "${ZIP}")
ok "M has the command, hub and tools" '[[ "${list}" == *"vibe-toolkit/vibe-toolkit"* && "${list}" == *"vibe-toolkit/hub/hub.lua"* && "${list}" == *"vibe-toolkit/tools/typing-nag/sounds/club-bonk.mp3"* ]]'
ok "M no tests, history or git" '[[ "${list}" != *"/test/"* && "${list}" != *"docs/"* && "${list}" != *".git"* ]]'
U=$(mktemp -d); (cd "${U}" && python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall()" "${ZIP}")
newhome
out=$(bash "${U}/vibe-toolkit/vibe-toolkit" install --all 2>&1 < /dev/null)
ok "M a friend installs from the unzipped folder" '[[ "${out}" == *"✓ Typing Nag ${TN} is running"* && "${out}" == *"✓ Language Fix ${LF} is running"* ]]'
vt uninstall --all >/dev/null

echo "== N: the template a new tool starts from"
cp -R "${PKG}/templates/hammerspoon-tool" "${SH}/tools/clipboard-fix"; mv "${SH}/tools/clipboard-fix/tool.lua" "${SH}/tools/clipboard-fix/clipboard-fix.lua"
find "${SH}/tools/clipboard-fix" -type f | while read -r f; do sed -i -e "s/__ID__/clipboard-fix/g" -e "s/__NAME__/Clipboard Fix/g" -e "s/__DATE__/2026-12-02/g" "${f}"; done
ok "N its test runs as it is" 'lua "${SH}/tools/clipboard-fix/test/test.lua" >/dev/null'
newhome; out=$(bash "${SH}/vibe-toolkit" install clipboard-fix 2>&1 < /dev/null)
ok "N it installs and the hub runs it" '[[ "${out}" == *"✓ Clipboard Fix 0.1 is running"* ]]'
vt uninstall --all >/dev/null

echo "== P: only an app tool: no Hammerspoon, no hub"
sudo rm -rf /Applications/Hammerspoon.app; newhome
out=$(vt install telegram-mic-fix)
ok "P nothing installed off a Mac, and no Hammerspoon" '[[ "${out}" == *"Skipping Telegram Mic Fix"* && "${out}" == *"Nothing to install."* ]] && ! grep -q "brew install" "${LOG}" && [ ! -e "$(H)" ]'
out=$(vt update)
ok "P update with nothing installed says so" '[[ "${out}" == *"Nothing is installed yet"* ]] && [ ! -e "$(H)" ]'

echo "== Q: a Hammerspoon in ~/Applications isn't replaced, or treated as ours"
newhome; mkdir -p "${HOME}/Applications/Hammerspoon.app"
out=$(vt install language-fix)
ok "Q no Homebrew install, no marker, icon left alone" '! grep -q "brew install" "${LOG}" && [ ! -e "$(H)/.vibe-toolkit-installed-hammerspoon" ] && [ "$(hs_lines "-- vibe-toolkit")" = 2 ]'
vt uninstall --all >/dev/null
ok "Q uninstall leaves it" '[ -d "${HOME}/Applications/Hammerspoon.app" ] && ! grep -q "brew uninstall" "${LOG}"'

echo "== R: removing Hammerspoon fails"
newhome; out=$(vt install typing-nag)
set_setting "MJShowMenuIconKey" 0 b:0
export BREW_FAIL=1; out=$(vt uninstall --all); unset BREW_FAIL; show "$(echo "${out}" | tail -6)"
ok "R says so, doesn't claim success" '[[ "${out}" == *"✗ Hammerspoon is removed"* && "${out}" == *"Some items are still there"* && "${out}" != *"Done: completely removed"* ]]'
ok "R marker kept, so the next run tries again" '[ -f "$(H)/.vibe-toolkit-installed-hammerspoon" ]'
ok "R its settings were reset (so its icon shows) and it's running" '[ -z "$(setting MJShowMenuIconKey)" ] && [ -f "${T}/hs-running" ]'
ok "R the command stays, so you can run it again" '[ -x "$(R)/vibe-toolkit" ] && [ -L "${T}/brew/bin/vibe-toolkit" ]'
out=$(bash "${T}/brew/bin/vibe-toolkit" uninstall --all 2>&1 < /dev/null); show "$(echo "${out}" | tail -4)"
ok "R running it again removes Hammerspoon and finishes" '[[ "${out}" == *"✓ Hammerspoon is removed"* && "${out}" == *"Done: completely removed."* ]] && [ ! -d /Applications/Hammerspoon.app ] && [ ! -e "$(H)" ] && [ ! -L "${T}/brew/bin/vibe-toolkit" ]'
sudo rm -rf /Applications/Hammerspoon.app

echo "== S: something fails halfway through an install"
sudo mkdir -p /Applications/Hammerspoon.app; newhome; legacy_typing_nag 1.1; touch "${T}/hs-running"
BAD=$(mktemp -d); cp -R "${PKG}"/. "${BAD}/"; sed -i 's/^files=.*/files=typing-nag.lua missing-folder/' "${BAD}/tools/typing-nag/tool.conf"
out=$(bash "${BAD}/vibe-toolkit" install typing-nag 2>&1 < /dev/null)
ok "S says what's wrong" '[[ "${out}" == *"lists missing-folder, which doesn'"'"'t exist"* ]]'
ok "S the old typing nag is untouched and still loads" '[ -f "$(H)/typing-nag.lua" ] && [ -f "$(H)/typing-nag-config.lua" ] && [ "$(hs_lines "-- typing-nag")" = 2 ] && [ ! -e "${HOME}/.Trash/typing-nag.lua" ]'
ok "S Hammerspoon was started again" '[ -f "${T}/hs-running" ] && grep -q "killall Hammerspoon" "${LOG}" && [ "$(grep -c "open -g -a Hammerspoon" "${LOG}")" -ge 1 ]'

echo "== T: the install summary and Vibe Toolkit's own what's new"
newhome; vt install language-fix >/dev/null
set_setting vibeToolkit.language-fix.off 1 b:1
sed -i 's/^local VERSION = .*/local VERSION = "0.9"/' "$(R)/hub.lua"
out=$(vt install language-fix)
ok "T an off tool isn't called running" '[[ "${out}" == *"✓ Language Fix ${LF} is installed (turned off in its menu)"* ]]'
ok "T Vibe Toolkit's update shows its what's new" '[[ "${out}" == *"Updating Vibe Toolkit 0.9 → ${VT}"* && "${out}" == *"What'"'"'s new in Vibe Toolkit since 0.9:"* && "${out}" == *"One menu bar icon for all your tools"* ]]'
vt uninstall --all >/dev/null

echo "== U: an app tool whose uninstaller leaves something behind"
newhome; vt install language-fix >/dev/null
APP=$(mktemp -d); cp -R "${PKG}"/. "${APP}/"; mkdir -p "${APP}/tools/fake-app"
printf 'name=Fake App\nkind=app\nuninstaller=uninstall.sh\npaths=~/Applications/Fake App.app;~/Library/fake.plist\n' > "${APP}/tools/fake-app/tool.conf"
printf '## 1.0 — 2026-12-01\n- x\n' > "${APP}/tools/fake-app/CHANGELOG.md"
printf 'rm -rf "${HOME}/Applications/Fake App.app"; echo "fake uninstaller ran"\n' > "${APP}/tools/fake-app/uninstall.sh"
mkdir -p "${HOME}/Applications/Fake App.app" "${HOME}/Library"; touch "${HOME}/Library/fake.plist"
mkdir -p "$(R)/tools/fake-app"; { cat "${APP}/tools/fake-app/tool.conf"; echo "version=1.0"; } > "$(R)/tools/fake-app/tool.conf"
out=$(bash "${APP}/vibe-toolkit" uninstall fake-app 2>&1 < /dev/null); show "${out}"
ok "U each path is checked" '[[ "${out}" == *"✓ Fake App: ~/Applications/Fake App.app is gone"* && "${out}" == *"✗ Fake App: ~/Library/fake.plist is gone"* ]]'
ok "U no success claimed, record kept to try again" '[[ "${out}" != *"Done: completely removed"* ]] && [ -f "$(R)/tools/fake-app/tool.conf" ]'
rm -f "${HOME}/Library/fake.plist"
out=$(bash "${APP}/vibe-toolkit" uninstall fake-app 2>&1 < /dev/null)
ok "U once it's all gone, done" '[[ "${out}" == *"Done: completely removed."* ]] && [ ! -e "$(R)/tools/fake-app" ] && [ -f "$(R)/hub.lua" ]'
vt uninstall --all >/dev/null

echo "== O: mistakes"
newhome
out=$(vt install)
ok "O install with no names and no keyboard explains" '[[ "${out}" == *"Name the tools to install, or use --all"* ]]'
out=$(vt install nosuchtool)
ok "O unknown tool" '[[ "${out}" == *"There'"'"'s no tool called nosuchtool"* ]]'
out=$(vt uninstall typing-nag)
ok "O uninstalling something not installed" '[[ "${out}" == *"typing-nag isn'"'"'t installed"* ]]'
out=$(vt frobnicate)
ok "O unknown command" '[[ "${out}" == *"Unknown command frobnicate"* ]]'

sudo rm -rf /Applications/Hammerspoon.app; sudo rmdir /Applications 2>/dev/null
echo "installer: ${pass} passed, ${fail} failed"
[ "${fail}" = 0 ]
