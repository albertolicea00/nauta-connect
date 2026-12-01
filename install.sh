#!/bin/sh
# Install or update the standalone NautaConnect CLI from GitHub Releases.
set -eu

repository=https://github.com/albertolicea00/nauta-connect
directory="${HOME}/.local/bin"
version=

usage() {
    printf '%s\n' 'Usage: install.sh [--version VERSION] [--dir DIRECTORY]' \
        'Install or update nauta and its nautaconnect alias from a published release.'
}

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --version)
            [ "$#" -ge 2 ] && [ -n "$2" ] || fail 'Specify a version after --version.'
            version="$2"
            shift 2
            ;;
        --dir)
            [ "$#" -ge 2 ] && [ -n "$2" ] || fail 'Specify a directory after --dir.'
            directory="$2"
            shift 2
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            fail "Unknown option: $1"
            ;;
    esac
done

case "$(uname -s)" in
    Darwin) os=darwin ;;
    Linux) os=linux ;;
    *) fail 'Use the standalone CLI ZIP from GitHub Releases on Windows.' ;;
esac
case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;;
    arm64|aarch64) arch=arm64 ;;
    *) fail "Unsupported architecture: $(uname -m)" ;;
esac

if [ -z "$version" ]; then
    latest=$(curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' \
        --head --output /dev/null --write-out '%{url_effective}' "$repository/releases/latest") ||
        fail 'Could not find a published NautaConnect release.'
    case "$latest" in
        "$repository"/releases/tag/v[0-9]*) version="${latest##*/}" ;;
        *) fail 'Could not find a published NautaConnect release.' ;;
    esac
else
    case "$version" in
        v*) ;;
        *) version="v$version" ;;
    esac
fi
case "$version" in
    *[!a-zA-Z0-9.-]*) fail 'Invalid version.' ;;
    v[0-9]*) ;;
    *) fail 'Invalid version.' ;;
esac
base="$repository/releases/download/$version"
asset="nautaconnect-$version-$os-$arch.tar.gz"
checksums="nautaconnect-$version-SHA256SUMS"

temporary=$(mktemp -d)
staged=
cleanup() {
    if [ -n "$staged" ]; then rm -f -- "$staged"; fi
    rm -rf -- "$temporary"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

download() {
    curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' "$base/$1" -o "$temporary/$1"
}

download "$checksums" || fail 'Could not download checksums. The release must be published to use this installer.'
download "$asset" || fail "Could not download $asset."

expected=$(awk -v name="$asset" '$2 == name { print $1 }' "$temporary/$checksums")
case "$expected" in
    ''|*[!A-Fa-f0-9]*) fail "Invalid or missing checksum for $asset." ;;
esac
[ "${#expected}" -eq 64 ] || fail "Invalid checksum for $asset."
if command -v sha256sum >/dev/null 2>&1; then
    actual=$(sha256sum "$temporary/$asset")
elif command -v shasum >/dev/null 2>&1; then
    actual=$(shasum -a 256 "$temporary/$asset")
else
    fail 'Install sha256sum or shasum first.'
fi
[ "${actual%% *}" = "$expected" ] || fail "Checksum verification failed for $asset."

mkdir -p -- "$directory"
[ ! -d "$directory/nauta" ] || fail "Cannot replace the directory $directory/nauta."
staged=$(mktemp "$directory/.nauta.XXXXXX")
tar -xOzf "$temporary/$asset" nauta > "$staged"
[ -s "$staged" ] || fail "No CLI executable found in $asset."
chmod 755 "$staged"
mv -f -- "$staged" "$directory/nauta"
staged=
if [ ! -e "$directory/nautaconnect" ] && [ ! -L "$directory/nautaconnect" ]; then
    ln -s nauta "$directory/nautaconnect"
fi
printf 'Installed nauta %s in %s\n' "$version" "$directory"
case ":${PATH:-}:" in
    *":$directory:"*) ;;
    *) printf 'Add %s to PATH to run nauta by name.\n' "$directory" ;;
esac
