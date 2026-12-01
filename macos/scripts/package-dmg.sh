#!/bin/sh
# Build an architecture-specific drag-to-Applications disk image.
set -eu

cd "$(dirname "$0")/.."

case "$(uname -m)" in
    x86_64) arch=amd64 ;;
    arm64) arch=arm64 ;;
    *) printf '%s\n' 'Unsupported macOS architecture.' >&2; exit 1 ;;
esac

./scripts/build-app.sh
codesign --verify --deep --strict dist/NautaConnect.app

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto dist/NautaConnect.app "$staging/NautaConnect.app"
ln -s /Applications "$staging/Applications"
dmg="dist/NautaConnect-macos-$arch.dmg"
hdiutil create -ov -format UDZO -volname NautaConnect -srcfolder "$staging" "$dmg"
hdiutil verify "$dmg"
