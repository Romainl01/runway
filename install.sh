#!/usr/bin/env bash
# Installs (or updates) Runway from the latest GitHub release.
#   curl -fsSL https://raw.githubusercontent.com/Romainl01/runway/main/install.sh | bash
set -euo pipefail

# Everything runs from main, called on the last line: a download cut short runs nothing.
main() {
    local url="https://github.com/Romainl01/runway/releases/latest/download/Runway.zip"

    [[ "$(uname -s)" == "Darwin" ]] || fail "macOS only."
    local version major
    version="$(sw_vers -productVersion)"
    major="${version%%.*}"
    (( major >= 26 )) || fail "needs macOS 26 or later (this Mac runs $version)."

    # /Applications when writable, else ~/Applications (no sudo).
    local dest="/Applications"
    [[ -w "$dest" ]] || dest="$HOME/Applications"
    mkdir -p "$dest"

    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    echo "Downloading Runway…"
    curl -fsSL "$url" -o "$tmp/Runway.zip" || fail "download failed ($url)."
    ditto -x -k "$tmp/Runway.zip" "$tmp" || fail "the download is not a valid archive."
    local app="$tmp/Runway.app"
    [[ -d "$app" ]] || fail "the archive has no Runway.app."

    # Same check as Gatekeeper on a downloaded app: intact signature, notarized by Apple.
    codesign --verify --deep --strict "$app" 2>/dev/null || fail "the app's signature is invalid; nothing was installed."
    spctl --assess --type execute "$app" 2>/dev/null || fail "macOS does not accept this app; nothing was installed."

    # Quit a running copy (and only Runway), then replace it.
    pkill -f "/Runway.app/Contents/MacOS/Runway" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -f "/Runway.app/Contents/MacOS/Runway" >/dev/null || break
        sleep 0.5
    done
    rm -rf "$dest/Runway.app"
    ditto "$app" "$dest/Runway.app"

    open "$dest/Runway.app"
    echo "Runway is installed in $dest and running in your menu bar."
}

fail() { printf 'Runway: %s\n' "$1" >&2; exit 1; }

main "$@"
