#!/bin/sh
# Launches KiBunpro from KUAL (or from the library shortcut).
#
# Settings are kept in ../config so they can be edited over USB, and output
# goes to ../kibunpro.log for debugging.

EXTENSION_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$EXTENSION_DIR/bin/kibunpro" \
    --kindle \
    --config-dir "$EXTENSION_DIR/config" \
    >"$EXTENSION_DIR/kibunpro.log" 2>&1
