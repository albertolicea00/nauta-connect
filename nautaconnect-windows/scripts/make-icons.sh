#!/bin/sh
# Regenerates res/icon.ico from assets/app-icon.svg.
# Requires rsvg-convert (librsvg) and Python 3 with Pillow.
set -eu

cd "$(dirname "$0")/.."

command -v rsvg-convert >/dev/null 2>&1 || {
    echo "rsvg-convert not found (brew install librsvg / apt install librsvg2-bin)" >&2
    exit 1
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for size in 16 24 32 48 64 128 256; do
    rsvg-convert -w "$size" -h "$size" assets/app-icon.svg -o "$TMP/icon$size.png"
done

python3 - "$TMP" <<'PY'
import sys
from PIL import Image

tmp = sys.argv[1]
sizes = (16, 24, 32, 48, 64, 128, 256)
images = [Image.open(f"{tmp}/icon{s}.png") for s in sizes]
images[-1].save("res/icon.ico", format="ICO", append_images=images[:-1],
                sizes=[(s, s) for s in sizes])
print("Wrote res/icon.ico")
PY
