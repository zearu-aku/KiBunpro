#!/bin/sh
# Cross-compiles KiBunpro for the Kindle and assembles the KUAL extension.
#
# Usage: scripts/package-kindle.sh
#
# Needs the koxtoolchain kindlehf toolchain with the KindleModding Kindle
# SDK installed. The Docker image in docker/ provides both;
# scripts/build-kindle-docker.sh runs this script inside it.
#
# Environment:
#   KINDLE_SDK_CROSS_FILE  the SDK's meson-crosscompile.txt (default:
#                          ~/x-tools/arm-kindlehf-linux-gnueabihf/meson-crosscompile.txt)
#
# Output: dist/kibunpro (the extension folder) and dist/kibunpro.zip.

set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK_CROSS_FILE="${KINDLE_SDK_CROSS_FILE:-$HOME/x-tools/arm-kindlehf-linux-gnueabihf/meson-crosscompile.txt}"
BUILD_DIR="$ROOT/build-kindle"
DIST_DIR="$ROOT/dist"
EXTENSION_DIR="$DIST_DIR/kibunpro"

if [ ! -f "$SDK_CROSS_FILE" ]; then
    echo "error: Kindle SDK cross file not found: $SDK_CROSS_FILE" >&2
    echo "Set KINDLE_SDK_CROSS_FILE, or use scripts/build-kindle-docker.sh." >&2
    exit 1
fi

if [ ! -d "$BUILD_DIR" ]; then
    meson setup "$BUILD_DIR" "$ROOT" \
        --cross-file "$SDK_CROSS_FILE" \
        --cross-file "$ROOT/cross/kindlehf.ini" \
        --buildtype=release -Dtests=false
fi
meson compile -C "$BUILD_DIR"

rm -rf "$EXTENSION_DIR"
mkdir -p "$EXTENSION_DIR/config"
cp -R "$ROOT/kindle/extension/kibunpro/." "$EXTENSION_DIR/"
cp "$BUILD_DIR/kibunpro" "$EXTENSION_DIR/bin/kibunpro"
chmod +x "$EXTENSION_DIR/bin/kibunpro" "$EXTENSION_DIR/bin/kibunpro.sh" \
    "$EXTENSION_DIR/shortcut_kibunpro.sh"

(cd "$DIST_DIR" && rm -f kibunpro.zip && zip -qr kibunpro.zip kibunpro)
echo "Extension ready: $EXTENSION_DIR (and $DIST_DIR/kibunpro.zip)"
