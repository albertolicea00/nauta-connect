#!/bin/sh
# Packages the versioned Chrome and Firefox ZIPs.
set -eu

cd "$(dirname "$0")/.."

version=$(sed -nE 's/^[[:space:]]*"version":[[:space:]]*"([0-9]+\.[0-9]+\.[0-9]+)".*$/\1/p' manifest.json)
[ -n "$version" ] || { echo 'Could not read the extension version.' >&2; exit 1; }
prefix="nautaconnect-v$version"

rm -rf dist
mkdir -p dist

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

copy_common() {
    cp -R src _locales icons "$1/"
}

# Chrome build: manifest.json as-is.
mkdir -p "$STAGE/chrome"
copy_common "$STAGE/chrome"
cp manifest.json "$STAGE/chrome/manifest.json"
(cd "$STAGE/chrome" && zip -qr "$OLDPWD/dist/$prefix-chrome.zip" .)

# Firefox build: manifest.firefox.json becomes manifest.json.
mkdir -p "$STAGE/firefox"
copy_common "$STAGE/firefox"
cp manifest.firefox.json "$STAGE/firefox/manifest.json"
(cd "$STAGE/firefox" && zip -qr "$OLDPWD/dist/$prefix-firefox.zip" .)

echo "Built:"
ls -la dist/
