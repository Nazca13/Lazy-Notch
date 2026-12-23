#!/usr/bin/env bash
set -euo pipefail

APP_NAME="LazyNotch"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx12.0"

rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

compile_with_swiftpm() {
    echo "==> Building ${APP_NAME} (release) with SwiftPM..."
    swift build -c release
    local bin_path
    bin_path="$(swift build -c release --show-bin-path)/${APP_NAME}"
    if [[ ! -f "${bin_path}" ]]; then
        return 1
    fi
    cp "${bin_path}" "${MACOS_DIR}/${APP_NAME}"
}

compile_with_swiftc() {
    echo "==> SwiftPM unavailable; building ${APP_NAME} directly with swiftc (${TARGET})..."
    local sources=()
    while IFS= read -r file; do
        sources+=("${file}")
    done < <(find Sources/LazyNotch -name '*.swift' | sort)

    if [[ ${#sources[@]} -eq 0 ]]; then
        echo "Error: no Swift source files found under Sources/LazyNotch" >&2
        exit 1
    fi

    swiftc -O -target "${TARGET}" \
        -framework AppKit \
        -framework SwiftUI \
        -framework CoreImage \
        -framework CoreGraphics \
        -framework Combine \
        -framework Foundation \
        "${sources[@]}" \
        -o "${MACOS_DIR}/${APP_NAME}"
}

if ! compile_with_swiftpm 2>/tmp/lazynotch-spm.log; then
    echo "    (SwiftPM failed: $(head -n 1 /tmp/lazynotch-spm.log))"
    compile_with_swiftc
fi

cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [[ ! -f "Resources/AppIcon.icns" ]]; then
    echo "==> Generating AppIcon.icns from Resources/Branding/Logo.png..."
    swift scripts/make_icon.swift
fi
cp "Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"

echo "==> Cleaning extended attributes / AppleDouble files (prevents 'damaged or incomplete')..."
find "${APP_BUNDLE}" -name '._*' -delete
xattr -cr "${APP_BUNDLE}" 2>/dev/null || true

echo "==> Ad-hoc code signing ${APP_BUNDLE}..."
codesign --force --deep --sign - "${APP_BUNDLE}"
codesign --verify --deep --strict "${APP_BUNDLE}"

echo "==> Done! App bundle ready at: ${APP_BUNDLE}"
