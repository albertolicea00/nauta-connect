#!/bin/sh
# Regenerates the manifest icons from the shared repository icon.
set -eu

cd "$(dirname "$0")/.."

command -v rsvg-convert >/dev/null 2>&1 || {
    echo "rsvg-convert not found. Install librsvg first." >&2
    exit 1
}

for size in 16 32 48 128; do
    rsvg-convert -w "$size" -h "$size" ../icon.svg -o "icons/icon${size}.png"
done
