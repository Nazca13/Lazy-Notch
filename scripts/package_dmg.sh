#!/usr/bin/env bash
# Builds a universal (Intel + Apple Silicon) LazyNotch.app and wraps it in a drag-to-install DMG:
#   build/LazyNotch.dmg  (+ .sha256). The name never changes, so the GitHub link
#   releases/latest/download/LazyNotch.dmg always serves the newest version.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
STAGING_DIR="build/dmg-staging"
DMG_PATH="build/LazyNotch.dmg"

ARCHS="${ARCHS:-x86_64 arm64}" ./scripts/build_app.sh
echo "==> Architectures: $(lipo -archs build/LazyNotch.app/Contents/MacOS/LazyNotch)"

rm -rf "${STAGING_DIR}" "${DMG_PATH}" "${DMG_PATH}.sha256"
mkdir -p "${STAGING_DIR}"
ditto build/LazyNotch.app "${STAGING_DIR}/LazyNotch.app"
ln -s /Applications "${STAGING_DIR}/Applications"
cat > "${STAGING_DIR}/If macOS blocks LazyNotch.txt" <<'TXT'
LazyNotch is free and not signed with a paid Apple Developer ID, so macOS
asks you to confirm the first time you open it.

1. Drag LazyNotch onto Applications.
2. Open LazyNotch from Applications.
3. If macOS says it can't verify the developer (or that the app is damaged):
   open System Settings > Privacy & Security, scroll down, click "Open Anyway".
   On macOS 12-14 you can instead Control-click LazyNotch > Open > Open.

Still blocked? Run this once in Terminal, then open the app again:
   xattr -cr /Applications/LazyNotch.app
TXT

echo "==> Creating ${DMG_PATH}..."
hdiutil create -volname "LazyNotch ${VERSION}" -srcfolder "${STAGING_DIR}" -ov -format UDZO "${DMG_PATH}" >/dev/null
rm -rf "${STAGING_DIR}"
hdiutil verify "${DMG_PATH}" >/dev/null
(cd build && shasum -a 256 "$(basename "${DMG_PATH}")" > "$(basename "${DMG_PATH}").sha256")
echo "==> Done: ${DMG_PATH} ($(du -h "${DMG_PATH}" | cut -f1))"
