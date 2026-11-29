#!/usr/bin/env bash
# Packs an app into a drag-and-drop DMG: Runway next to an Applications alias, on a background
# with an arrow. ./scripts/make-dmg.sh build/Runway.app build/Runway.dmg
# Finder lays out the window, so the first run asks to let the terminal control Finder.
set -euo pipefail

APP="${1:?usage: scripts/make-dmg.sh <Runway.app> <out.dmg>}"
OUT="${2:?usage: scripts/make-dmg.sh <Runway.app> <out.dmg>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VOLUME="Runway"

# Finder addresses the disk by its name: another mounted "Runway" would get the layout instead.
if [[ -e "/Volumes/$VOLUME" ]]; then
    echo "make-dmg.sh: eject /Volumes/$VOLUME first." >&2
    exit 1
fi

WORK="$(mktemp -d)"
MOUNT=""
cleanup() {
    [[ -z "$MOUNT" ]] || hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

# Background at 1x and 2x, merged into one TIFF so Finder picks the right one per screen.
mkdir -p "$WORK/stage/.background"
swift "$ROOT/scripts/make-dmg-background.swift" "$WORK/bg.png" 1
swift "$ROOT/scripts/make-dmg-background.swift" "$WORK/bg@2x.png" 2
tiffutil -cathidpicheck "$WORK/bg.png" "$WORK/bg@2x.png" -out "$WORK/stage/.background/background.tiff" 2>/dev/null
ditto "$APP" "$WORK/stage/Runway.app"
ln -s /Applications "$WORK/stage/Applications"

hdiutil create -volname "$VOLUME" -srcfolder "$WORK/stage" -fs HFS+ -format UDRW -ov "$WORK/rw.dmg" -quiet
MOUNT="$(hdiutil attach "$WORK/rw.dmg" -noautoopen | awk -F'\t' '/\/Volumes\// { print $NF }')"
[[ "$MOUNT" == "/Volumes/$VOLUME" ]] || { echo "make-dmg.sh: mounted at '$MOUNT', expected /Volumes/$VOLUME." >&2; exit 1; }

osascript <<APPLESCRIPT
tell application "Finder"
    set theDisk to disk "$VOLUME"
    open theDisk
    set theWindow to container window of theDisk
    set current view of theWindow to icon view
    set toolbar visible of theWindow to false
    set statusbar visible of theWindow to false
    set bounds of theWindow to {200, 120, 800, 528}
    set opts to icon view options of theWindow
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff" of theDisk
    set position of item "Runway.app" of theDisk to {160, 170}
    set position of item "Applications" of theDisk to {440, 170}
    close theWindow
    update theDisk without registering applications
end tell
APPLESCRIPT

# Finder writes .DS_Store asynchronously.
sync
sleep 2
[[ -f "$MOUNT/.DS_Store" ]] || { echo "make-dmg.sh: Finder did not save the layout." >&2; exit 1; }
rm -rf "$MOUNT/.fseventsd"
hdiutil detach "$MOUNT" -quiet
MOUNT=""

rm -f "$OUT"
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT" -quiet
echo "OK: $OUT"
