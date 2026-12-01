#!/bin/bash
# Prepare a notarized DMG and matching FFmpeg source for a manual GitHub release.
set -euo pipefail
cd "$(dirname "$0")/.."

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export PATH="$DEVELOPER_DIR/usr/bin:$PATH"
CERT_SHA1="${LOCAL_RELEASE_CERT_SHA1:-513F2FE9B8C712B71B7862DC86C2EC49032B48DC}"
PROFILE="${NOTARY_KEYCHAIN_PROFILE:-LoudibleLocal}"
case "$CERT_SHA1" in
    *[!0-9A-Fa-f]*|"") echo "error: LOCAL_RELEASE_CERT_SHA1 must be a SHA-1 fingerprint" >&2; exit 1 ;;
esac
if [ "${#CERT_SHA1}" -ne 40 ]; then
    echo "error: LOCAL_RELEASE_CERT_SHA1 must be 40 hexadecimal characters" >&2
    exit 1
fi
if [ -n "${NOTARY_APPLE_ID:-}${NOTARY_PASSWORD:-}${NOTARY_TEAM_ID:-}" ]; then
    echo "error: local release uses NOTARY_KEYCHAIN_PROFILE, not NOTARY_* credentials" >&2
    exit 1
fi

identity_line="$(security find-identity -v -p codesigning | grep -i " $CERT_SHA1 \"Developer ID Application:" || true)"
if [ -z "$identity_line" ]; then
    echo "error: Developer ID Application certificate $CERT_SHA1 is unavailable" >&2
    exit 1
fi
AUTHORITY="${identity_line#*\"}"
AUTHORITY="${AUTHORITY%\"*}"
echo "Using $AUTHORITY ($CERT_SHA1) and notary profile $PROFILE"

Scripts/test.sh
SIGNING_IDENTITY="$CERT_SHA1" Scripts/build-app.sh
SIGNING_IDENTITY="$AUTHORITY" Scripts/verify-app.sh
env -u NOTARY_KEYCHAIN_PROFILE SIGNING_IDENTITY="$CERT_SHA1" Scripts/make-dmg.sh

APP="build/Loudible.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
case "$VERSION" in
    *[!0-9.]*|.*|*.|*..*|"") echo "error: invalid app version '$VERSION'" >&2; exit 1 ;;
esac
DIST="build/local-release/v$VERSION"
mkdir -p "$DIST"
if [ -n "$(find "$DIST" -mindepth 1 -maxdepth 1 ! -name "Loudible-v$VERSION-arm64.dmg" \
    ! -name "Loudible-v$VERSION-FFmpeg-source.zip" -print -quit)" ]; then
    echo "error: $DIST contains files other than the two release assets" >&2
    exit 1
fi
ZIP="$DIST/Loudible-v$VERSION-FFmpeg-source.zip"
DMG="$DIST/Loudible-v$VERSION-arm64.dmg"
ditto build/Loudible.dmg "$DMG"

echo "Notarizing ${DMG}…"
if ! result="$(xcrun notarytool submit "$DMG" --wait --output-format json --keychain-profile "$PROFILE")"; then
    echo "error: notarization submission failed for $DMG: $result" >&2
    submission_id="$(plutil -extract id raw -o - - <<< "$result" 2>/dev/null || true)"
    if [ -n "$submission_id" ]; then
        xcrun notarytool log "$submission_id" --keychain-profile "$PROFILE" >&2 || true
    fi
    exit 1
fi
status="$(plutil -extract status raw -o - - <<< "$result")"
if [ "$status" != Accepted ]; then
    submission_id="$(plutil -extract id raw -o - - <<< "$result")"
    echo "error: notarization of $DMG finished as '$status'; Apple's log:" >&2
    xcrun notarytool log "$submission_id" --keychain-profile "$PROFILE" >&2 || true
    exit 1
fi
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
hdiutil verify "$DMG"
spctl --assess --type open --context context:primary-signature -vv "$DMG"

source Packages/LoudibleFFmpeg/Scripts/ffmpeg-version.sh
FFMPEG_SOURCE="Packages/LoudibleFFmpeg/Vendor/downloads/ffmpeg-$FFMPEG_VERSION.tar.xz"
[ -s "$FFMPEG_SOURCE" ] || { echo "error: missing FFmpeg source $FFMPEG_SOURCE" >&2; exit 1; }
shasum -a 256 -c <<< "$FFMPEG_SHA256  $FFMPEG_SOURCE"
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/loudible-local-release.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT
ditto "$FFMPEG_SOURCE" "$WORK_DIR/ffmpeg-$FFMPEG_VERSION.tar.xz"
ditto Packages/LoudibleFFmpeg/Scripts/build-ffmpeg.sh "$WORK_DIR/build-ffmpeg.sh"
ditto Packages/LoudibleFFmpeg/Scripts/ffmpeg-version.sh "$WORK_DIR/ffmpeg-version.sh"
(cd "$WORK_DIR" && zip -q -j source.zip "ffmpeg-$FFMPEG_VERSION.tar.xz" \
    build-ffmpeg.sh ffmpeg-version.sh)
mkdir "$WORK_DIR/extracted"
ditto -x -k "$WORK_DIR/source.zip" "$WORK_DIR/extracted"
shasum -a 256 -c <<< "$FFMPEG_SHA256  $WORK_DIR/extracted/ffmpeg-$FFMPEG_VERSION.tar.xz"
expected_contents="$(printf '%s\n' "ffmpeg-$FFMPEG_VERSION.tar.xz" build-ffmpeg.sh ffmpeg-version.sh | sort)"
actual_contents="$(unzip -Z -1 "$WORK_DIR/source.zip" | sort)"
if [ "$actual_contents" != "$expected_contents" ]; then
    echo "error: FFmpeg source ZIP has unexpected contents" >&2
    exit 1
fi
ditto "$WORK_DIR/source.zip" "$ZIP"
echo "Release assets in $DIST:"
shasum -a 256 "$DMG" "$ZIP"
