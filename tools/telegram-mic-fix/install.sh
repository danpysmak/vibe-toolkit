#!/bin/bash
# Telegram Mic Fix: makes Telegram for Mac voice messages play at the right speed with mics that
# only support 44.1 kHz, like the JOUNIVO USB mic. Details in README.md.
#
# Installs three things, and nothing else:
#   ~/Applications/Telegram Mic Fix.app                   the app (in the Vibe Toolkit menu, or its own tuning fork icon)
#   ~/Library/LaunchAgents/local.telegram-mic-fix.plist   starts it at login
#   /Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver     the "Telegram Mic Fix" virtual mic (needs your password)
# Already installed? Running this again updates it in place. Your On/Off setting is kept.
# Remove everything: its menu → Uninstall Telegram Mic Fix…  (or: vibe-toolkit uninstall telegram-mic-fix, or bash uninstall.sh)
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
LABEL=local.telegram-mic-fix
APP_NAME="Telegram Mic Fix.app"
APP="${HOME}/Applications/${APP_NAME}"
AGENT="${HOME}/Library/LaunchAgents/${LABEL}.plist"
DRIVER=/Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver
UID_NOW=$(id -u)

[ -d "${HERE}/${APP_NAME}" ] && [ -d "${HERE}/TelegramMicFix.driver" ] \
  || { echo "Run this from the unzipped telegram-mic-fix folder."; exit 1; }
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || { echo "Telegram Mic Fix needs macOS 15 or newer."; exit 1; }

version_of() { /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$1/Contents/Info.plist" 2>/dev/null || true; }
NEW=$(version_of "${HERE}/${APP_NAME}")
OLD=""
[ -d "${APP}" ] && OLD=$(version_of "${APP}")
if [ -z "${OLD}" ]; then
  echo "Installing Telegram Mic Fix ${NEW}…"
elif [ "${OLD}" = "${NEW}" ]; then
  echo "Telegram Mic Fix ${NEW} is already installed. Reinstalling it…"
else
  echo "Updating Telegram Mic Fix ${OLD} → ${NEW}…"
  echo "What's new:"
  awk '/^## /{n++} n==1 && /^- /{print "  " $0}' "${HERE}/CHANGELOG.md"
fi

# 1. The driver. Only touched when it changed, because installing it needs your password and
#    restarts macOS's sound system. Done first so a cancelled password prompt changes nothing.
if [ -d "${DRIVER}" ] && diff -rq "${HERE}/TelegramMicFix.driver" "${DRIVER}" >/dev/null 2>&1; then
  echo "• Audio driver: already up to date"
else
  echo "• Audio driver: macOS will ask for your password to install it. Sound cuts out for a second."
  PRIV=$(mktemp -t telegram-mic-fix)
  cat > "${PRIV}" <<'ROOT'
set -e
SRC="$1"
DST=/Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver
mkdir -p /Library/Audio/Plug-Ins/HAL
rm -rf "${DST}"
cp -R "${SRC}" "${DST}"
chown -R root:wheel "${DST}"
chmod -R go-w "${DST}"
xattr -dr com.apple.quarantine "${DST}" 2>/dev/null || true
killall coreaudiod 2>/dev/null || true
ROOT
  if ! osascript -e 'on run argv' \
       -e 'do shell script "/bin/bash " & quoted form of (item 1 of argv) & " " & quoted form of (item 2 of argv) with administrator privileges' \
       -e 'end run' "${PRIV}" "${HERE}/TelegramMicFix.driver" >/dev/null; then
    rm -f "${PRIV}"
    echo "Cancelled: nothing was installed or changed."
    exit 1
  fi
  rm -f "${PRIV}"
  printf "  waiting for the new mic to appear"
  for _ in $(seq 1 40); do
    "${HERE}/${APP_NAME}/Contents/MacOS/TelegramMicFix" --status 2>/dev/null | grep -q '^driver=loaded' && break
    printf "."
    sleep 0.5
  done
  echo
  "${HERE}/${APP_NAME}/Contents/MacOS/TelegramMicFix" --status | grep -q '^driver=loaded' \
    || { echo "The driver was copied, but macOS hasn't loaded it. Restart the Mac, then run this again."; exit 1; }
  echo "  \"Telegram Mic Fix\" is now in your list of microphones (48 kHz)"
  echo "  macOS's sound system restarted: if an app stops hearing you (e.g. Wispr Flow), quit and reopen it."
fi

# 2. The app. Stopping the old copy switches your input back if it had switched it.
#    macOS ties the microphone permission to the exact app build, so a changed app asks again.
APP_CHANGED=""
if [ -d "${APP}" ] && ! cmp -s "${HERE}/${APP_NAME}/Contents/MacOS/TelegramMicFix" "${APP}/Contents/MacOS/TelegramMicFix"; then
  APP_CHANGED=1
fi
launchctl bootout "gui/${UID_NOW}/${LABEL}" 2>/dev/null || true
pkill -f "${APP_NAME}/Contents/MacOS/TelegramMicFix" 2>/dev/null || true
sleep 0.5
mkdir -p "${HOME}/Applications"
rm -rf "${APP}"
ditto "${HERE}/${APP_NAME}" "${APP}"
xattr -dr com.apple.quarantine "${APP}" 2>/dev/null || true
if [ -n "${APP_CHANGED}" ]; then tccutil reset Microphone "${LABEL}" >/dev/null 2>&1 || true; fi
echo "• App: ${APP}"

# 3. Start it at login (and again if it ever crashes; quitting cleanly keeps it stopped).
mkdir -p "$(dirname "${AGENT}")"
cat > "${AGENT}" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>${LABEL}</string>
	<key>ProgramArguments</key>
	<array>
		<string>${APP}/Contents/MacOS/TelegramMicFix</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<dict>
		<key>SuccessfulExit</key>
		<false/>
	</dict>
	<key>ThrottleInterval</key>
	<integer>10</integer>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>AssociatedBundleIdentifiers</key>
	<string>${LABEL}</string>
</dict>
</plist>
PLIST
launchctl bootstrap "gui/${UID_NOW}" "${AGENT}"
echo "• Starts at login: ${AGENT}"
for _ in $(seq 1 20); do pgrep -f "${APP_NAME}/Contents/MacOS/TelegramMicFix" >/dev/null && break; sleep 0.25; done
pgrep -f "${APP_NAME}/Contents/MacOS/TelegramMicFix" >/dev/null \
  || { echo "The app didn't start. Its log: ~/Library/Logs/Telegram Mic Fix.log"; exit 1; }

echo
echo "Done: Telegram Mic Fix ${NEW} is running. It's in the Vibe Toolkit menu (or, without that menu, its own tuning fork icon)."
if [ -z "${OLD}" ] || [ -n "${APP_CHANGED}" ]; then
  echo "If macOS asks to let Telegram Mic Fix use the microphone, click Allow."
fi
echo "Turn it off or remove it from its menu: Turn Off, Uninstall Telegram Mic Fix…"
