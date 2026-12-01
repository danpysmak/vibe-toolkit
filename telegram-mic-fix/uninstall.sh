#!/bin/bash
# Removes Telegram Mic Fix completely: the app, its login item, the audio driver, its settings,
# its log and its microphone permission. Your microphone input is switched back first.
# Then it checks that each item is gone.
# Run it with: bash uninstall.sh   (or: tuning fork icon in the menu bar → Uninstall Telegram Mic Fix…)
set -uo pipefail

LABEL=local.telegram-mic-fix
APP="${HOME}/Applications/Telegram Mic Fix.app"
BIN="${APP}/Contents/MacOS/TelegramMicFix"
PROC="Telegram Mic Fix.app/Contents/MacOS/TelegramMicFix"
AGENT="${HOME}/Library/LaunchAgents/${LABEL}.plist"
PREFS="${HOME}/Library/Preferences/${LABEL}.plist"
LOG="${HOME}/Library/Logs/Telegram Mic Fix.log"
OLDLOG="${HOME}/Library/Logs/Telegram Mic Fix.old.log"
DRIVER=/Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver
UID_NOW=$(id -u)

echo "Removing Telegram Mic Fix…"

# 1. Stop the app. On its way out it switches your input back if it had switched it.
launchctl bootout "gui/${UID_NOW}/${LABEL}" 2>/dev/null
pkill -f "${PROC}" 2>/dev/null
for _ in $(seq 1 20); do pgrep -f "${PROC}" >/dev/null || break; sleep 0.25; done
pkill -9 -f "${PROC}" 2>/dev/null
[ -x "${BIN}" ] && "${BIN}" --restore-input >/dev/null 2>&1

# 2. Everything in your home folder.
rm -f "${AGENT}"
rm -rf "${APP}"
defaults delete "${LABEL}" >/dev/null 2>&1
rm -f "${PREFS}" "${LOG}" "${OLDLOG}"
tccutil reset Microphone "${LABEL}" >/dev/null 2>&1

# 3. The driver: needs your password, and restarts macOS's sound system.
if [ -e "${DRIVER}" ]; then
  echo "macOS will ask for your password to remove the audio driver. Sound cuts out for a second."
  if osascript -e 'do shell script "rm -rf /Library/Audio/Plug-Ins/HAL/TelegramMicFix.driver; killall coreaudiod; true" with administrator privileges' >/dev/null; then
    echo "macOS's sound system restarted: if an app stops hearing you (e.g. Wispr Flow), quit and reopen it."
  else
    echo "The password prompt was cancelled, so the audio driver is still installed. Run this again to finish."
  fi
fi

# 4. Check that it's all gone.
for _ in $(seq 1 20); do
  system_profiler SPAudioDataType 2>/dev/null | grep -q "Telegram Mic Fix" || break
  sleep 0.5
done
ok=1
check() {
  if eval "$2"; then echo "  ✓ $1"; else echo "  ✗ $1"; ok=0; fi
}
echo
check "App deleted (~/Applications/Telegram Mic Fix.app)" '[ ! -e "${APP}" ]'
check "Login item deleted" '[ ! -e "${AGENT}" ] && ! launchctl print "gui/${UID_NOW}/${LABEL}" >/dev/null 2>&1'
check "Not running" '! pgrep -f "${PROC}" >/dev/null'
check "Audio driver deleted" '[ ! -e "${DRIVER}" ]'
check "\"Telegram Mic Fix\" is gone from your microphones" '! system_profiler SPAudioDataType 2>/dev/null | grep -q "Telegram Mic Fix"'
check "Settings and log deleted" '[ ! -e "${PREFS}" ] && [ ! -e "${LOG}" ] && [ ! -e "${OLDLOG}" ]'
INPUT=$(system_profiler SPAudioDataType 2>/dev/null \
  | awk '/^        [^ ].*:$/ { name = $0 } /Default Input Device: Yes/ { sub(/^ +/, "", name); sub(/:$/, "", name); print name }')
echo "  Your microphone input is now: ${INPUT:-unknown}"
echo
if [ "${ok}" = 1 ]; then
  echo "Telegram Mic Fix is completely removed."
  osascript -e 'display notification "Completely removed." with title "Telegram Mic Fix"' 2>/dev/null
else
  echo "Some items are still there (✗ above). Run this again, or see README.md → Removing it by hand."
fi

# Started from the menu? Then this is a temporary copy of the script: delete it too.
case "$0" in */telegram-mic-fix-uninstall-*/*) rm -rf "$(dirname "$0")" ;; esac
exit 0
