#!/bin/bash
# Builds TelegramMicFix.driver: BlackHole 0.7.2 (github.com/ExistentialAudio/BlackHole, GPL-3.0),
# set up as
#   "Telegram Mic Fix"         a visible 1-channel, 48 kHz-only input (what Telegram records from)
#   "Telegram Mic Fix (feed)"  a hidden output twin; the app plays your real mic into it
# plus one change: Telegram sets the sample rate with a 16-byte value, which stock BlackHole
# rejects (it only accepts 8 bytes). Telegram stops recording when that call fails.
#
# Usage: bash build-driver.sh <output-dir>      (needs Xcode or its Command Line Tools)
set -euo pipefail
OUT="${1:?usage: build-driver.sh <output-dir>}"
TAG=v0.7.2
COMMIT=561d934c77a1fa64987e01ccabe890fed30e181f
FACTORY_UUID=83B3262B-4112-48A0-93FB-026498D69639  # fixed, so an update replaces the same plug-in

WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT
git -c advice.detachedHead=false clone -q 2>/dev/null --depth 1 --branch "${TAG}" \
  https://github.com/ExistentialAudio/BlackHole.git "${WORK}/BlackHole"
[ "$(git -C "${WORK}/BlackHole" rev-parse HEAD)" = "${COMMIT}" ] \
  || { echo "BlackHole ${TAG} is no longer commit ${COMMIT}; check it before building." >&2; exit 1; }

C="${WORK}/BlackHole/BlackHole/BlackHole.c"
OLD='FailWithAction(inDataSize != sizeof(Float64), theAnswer = kAudioHardwareBadPropertySizeError, Done, "BlackHole_SetDevicePropertyData: wrong size for the data for kAudioDevicePropertyNominalSampleRate");'
NEW='FailWithAction(inDataSize < sizeof(Float64), theAnswer = kAudioHardwareBadPropertySizeError, Done, "BlackHole_SetDevicePropertyData: wrong size for the data for kAudioDevicePropertyNominalSampleRate");'
[ "$(grep -cF "${OLD}" "${C}")" = 1 ] || { echo "Patch target not found in BlackHole.c" >&2; exit 1; }
{
  cat <<'DEFS'
// ---- Telegram Mic Fix settings (BlackHole reads these instead of its #ifndef defaults) ----
#define kDriver_Name                "TelegramMicFix"
#define kPlugIn_BundleID            "local.telegram-mic-fix.driver"
#define kHas_Driver_Name_Format     false
#define kManufacturer_Name          "Telegram Mic Fix (BlackHole 0.7.2)"
#define kDevice_Name                "Telegram Mic Fix"
#define kDevice_IsHidden            false
#define kDevice_HasInput            true
#define kDevice_HasOutput           false
#define kDevice2_Name               "Telegram Mic Fix (feed)"
#define kDevice2_IsHidden           true
#define kDevice2_HasInput           false
#define kDevice2_HasOutput          true
#define kNumber_Of_Channels         1
#define kSampleRates                48000
#define kEnableVolumeControl        false
#define kCanBeDefaultSystemDevice   false
// ---- end of Telegram Mic Fix settings ----
DEFS
  awk -v old="${OLD}" -v new="${NEW}" '{ i = index($0, old); if (i) $0 = substr($0, 1, i - 1) new substr($0, i + length(old)); print }' "${C}"
} > "${C}.new"
mv "${C}.new" "${C}"
[ "$(grep -cF "${NEW}" "${C}")" = 1 ] || { echo "Patch didn't apply" >&2; exit 1; }

# Compiled directly with clang, using the Release settings of BlackHole's Xcode project (no
# xcodebuild needed, so the Command Line Tools are enough).
D="${WORK}/TelegramMicFix.driver"
mkdir -p "${D}/Contents/MacOS" "${D}/Contents/Resources"
clang -std=gnu11 -Os -DDEBUG=0 -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 -bundle \
  -framework CoreAudio -framework CoreFoundation -framework Accelerate \
  -o "${D}/Contents/MacOS/TelegramMicFix" "${C}"
cp "${WORK}/BlackHole/BlackHole/BlackHole.icns" "${D}/Contents/Resources/"
cp "${WORK}/BlackHole/LICENSE" "${D}/Contents/Resources/BlackHole-LICENSE.txt"
PLIST="${D}/Contents/Info.plist"
sed -e 's/\${EXECUTABLE_NAME}/TelegramMicFix/' \
    -e 's/\$(PRODUCT_BUNDLE_IDENTIFIER)/local.telegram-mic-fix.driver/' \
    -e 's/\${PRODUCT_NAME}/TelegramMicFix/' \
    -e 's/\$(MARKETING_VERSION)/0.7.2/' \
    -e "s/e395c745-4eea-4d94-bb92-46224221047c/${FACTORY_UUID}/g" \
    "${WORK}/BlackHole/BlackHole/BlackHole.plist" > "${PLIST}"
plutil -lint -s "${PLIST}"
[ "$(grep -c "${FACTORY_UUID}" "${PLIST}")" = 2 ] && ! grep -q '[$][({]' "${PLIST}" \
  || { echo "Unexpected driver Info.plist" >&2; exit 1; }
mkdir -p "${OUT}"
rm -rf "${OUT}/TelegramMicFix.driver"
mv "${D}" "${OUT}/TelegramMicFix.driver"
codesign --force --sign - "${OUT}/TelegramMicFix.driver"
echo "Built ${OUT}/TelegramMicFix.driver"
