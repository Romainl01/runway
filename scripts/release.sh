#!/usr/bin/env bash
# Builds, notarizes and publishes Runway as a GitHub release: ./scripts/release.sh 0.3.0
#   RUNWAY_SIGN_IDENTITY  "Developer ID Application: …" codesigning identity
#   RUNWAY_NOTARY_PROFILE notarytool keychain profile (xcrun notarytool store-credentials)
# Assets: Runway.dmg (download link), Runway.zip (install.sh and Sparkle) and appcast.xml (Sparkle feed,
# read from releases/latest/download/). The EdDSA key that signs the zip is in the login keychain,
# account "runway" (Sparkle's generate_keys).
set -euo pipefail

VERSION="${1:?usage: scripts/release.sh <version, e.g. 0.3.0>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
REPO="Romainl01/runway"

fail() { echo "release.sh: $1" >&2; exit 1; }

# Everything that can refuse runs before the build and the notarization wait.
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version must look like 1.2.3."
[[ -n "${RUNWAY_SIGN_IDENTITY:-}" && "$RUNWAY_SIGN_IDENTITY" != "-" ]] || fail "set RUNWAY_SIGN_IDENTITY to a Developer ID identity."
[[ -n "${RUNWAY_NOTARY_PROFILE:-}" ]] || fail "set RUNWAY_NOTARY_PROFILE: a release is always notarized."
[[ -z "$(git status --porcelain)" ]] || fail "uncommitted changes: a release is built from a commit."
git fetch --quiet origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "HEAD is not origin/main: push first."
if gh release view "v$VERSION" --repo "$REPO" >/dev/null 2>&1; then
    fail "v$VERSION already exists on GitHub; pick another version."
fi
[[ ! -e "/Volumes/Runway" ]] || fail "eject /Volumes/Runway first (the DMG layout needs the name)."

swift test
COMMIT="$(git rev-parse HEAD)"
# Sparkle compares CFBundleVersion: the commit count only goes up.
BUILD_NUMBER="$(git rev-list --count HEAD)"
RUNWAY_VERSION="$VERSION" RUNWAY_BUILD_NUMBER="$BUILD_NUMBER" ./scripts/build-app.sh
rm -f build/Runway.zip build/Runway.dmg build/appcast.xml

ditto -c -k --keepParent build/Runway.app build/Runway.zip
xcrun notarytool submit build/Runway.zip --keychain-profile "$RUNWAY_NOTARY_PROFILE" --wait
xcrun stapler staple build/Runway.app
spctl --assess --type execute --verbose build/Runway.app
# Re-zip so Sparkle and install.sh get the stapled app too.
rm -f build/Runway.zip
ditto -c -k --keepParent build/Runway.app build/Runway.zip

./scripts/make-dmg.sh build/Runway.app build/Runway.dmg
codesign --force --timestamp --sign "$RUNWAY_SIGN_IDENTITY" build/Runway.dmg
xcrun notarytool submit build/Runway.dmg --keychain-profile "$RUNWAY_NOTARY_PROFILE" --wait
xcrun stapler staple build/Runway.dmg
spctl --assess --type open --context context:primary-signature --verbose build/Runway.dmg

# sign_update prints: sparkle:edSignature="…" length="…"
SIGNATURE="$("$ROOT/.build/artifacts/sparkle/Sparkle/bin/sign_update" --account runway build/Runway.zip)"
[[ "$SIGNATURE" == *edSignature=* ]] || fail "sign_update gave no signature."

# No release notes on purpose: without them Sparkle shows its compact alert. A releaseNotesLink to
# the GitHub release loaded GitHub's mobile page into the dialog.
cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Runway</title>
    <item>
      <title>Runway ${VERSION}</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>${BUILD_NUMBER}</sparkle:version>
      <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/${REPO}/releases/download/v${VERSION}/Runway.zip" type="application/octet-stream" ${SIGNATURE} />
    </item>
  </channel>
</rss>
XML

gh release create "v$VERSION" build/Runway.dmg build/Runway.zip build/appcast.xml \
    --repo "$REPO" --target "$COMMIT" --title "Runway $VERSION" --generate-notes
