#!/bin/bash
# Builds the app and the driver on a Mac with Xcode or its Command Line Tools, into
# share/telegram-mic-fix/ (with install.sh), plus share/telegram-mic-fix-<version>.zip.
# The version is the first "## " heading in CHANGELOG.md. vibe-toolkit runs this to install it.
# Usage: bash package.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
VERSION=$(sed -n 's/^## \([0-9][0-9.]*\) .*/\1/p' "${HERE}/CHANGELOG.md" | head -1)
[ -n "${VERSION}" ] || { echo "No version heading in CHANGELOG.md" >&2; exit 1; }
SHARE="${HERE}/share"
OUT="${SHARE}/telegram-mic-fix"
WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT
rm -rf "${SHARE}"
mkdir -p "${OUT}/src/app" "${OUT}/src/driver"

echo "Building the driver…"
bash "${HERE}/src/driver/build-driver.sh" "${OUT}"

echo "Building the app…"
APP="${OUT}/Telegram Mic Fix.app"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
sed "s/__VERSION__/${VERSION}/g" "${HERE}/src/app/Info.plist" > "${APP}/Contents/Info.plist"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "${arch}-apple-macos15.0" -o "${WORK}/TelegramMicFix-${arch}" "${HERE}/src/app/main.swift"
done
lipo -create "${WORK}/TelegramMicFix-arm64" "${WORK}/TelegramMicFix-x86_64" -output "${APP}/Contents/MacOS/TelegramMicFix"
cp "${HERE}/uninstall.sh" "${APP}/Contents/Resources/uninstall.sh"
codesign --force --sign - --identifier local.telegram-mic-fix "${APP}"

cp "${HERE}/install.sh" "${HERE}/uninstall.sh" "${HERE}/README.md" "${HERE}/CHANGELOG.md" "${HERE}/package.sh" "${OUT}/"
cp "${HERE}/src/app/main.swift" "${HERE}/src/app/Info.plist" "${OUT}/src/app/"
cp "${HERE}/src/driver/build-driver.sh" "${OUT}/src/driver/"

ZIP="telegram-mic-fix-${VERSION}.zip"
(cd "${SHARE}" && ditto -c -k --norsrc --noextattr --noqtn --keepParent telegram-mic-fix "${ZIP}")
echo "Built ${SHARE}/${ZIP}"
