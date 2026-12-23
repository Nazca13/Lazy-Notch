#!/usr/bin/env bash
set -euo pipefail

# 1. Build LazyNotch.app (Release + Ad-hoc Sign)
./scripts/build_app.sh

# 2. Siapkan isi DMG
STAGING_DIR="build/dmg-staging"
DMG_PATH="build/LazyNotch.dmg"

rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"

cp -R "build/LazyNotch.app" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

# 3. Buat file DMG terkompresi
hdiutil create -volname "LazyNotch" \
  -srcfolder "$STAGING_DIR" \
  -ov -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGING_DIR"
echo "Installer selesai dibuat di: $DMG_PATH"