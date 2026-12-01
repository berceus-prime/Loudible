#!/bin/bash
# Packages build/Loudible.app into build/Loudible.dmg with an Applications shortcut.
# With SIGNING_IDENTITY and a Keychain profile or all NOTARY_* credentials, notarizes and staples the app
# before packaging it, then signs, notarizes, and staples the DMG. Build the app with
# the same signing identity first; package the release ZIP after this script runs.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Loudible.app"
DMG="build/Loudible.dmg"
[ -d "$APP" ] || { echo "error: $APP is missing; run Scripts/build-app.sh first" >&2; exit 1; }

NOTARY_COUNT=0
for value in "${NOTARY_APPLE_ID:-}" "${NOTARY_PASSWORD:-}" "${NOTARY_TEAM_ID:-}"; do
    if [ -n "$value" ]; then NOTARY_COUNT=$((NOTARY_COUNT + 1)); fi
done
if [ "$NOTARY_COUNT" -ne 0 ] && [ "$NOTARY_COUNT" -ne 3 ]; then
    echo "error: set all three NOTARY_* credentials together" >&2
    exit 1
fi
if [ "$NOTARY_COUNT" -ne 0 ] && [ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]; then
    echo "error: choose a Keychain profile or the three NOTARY_* credentials" >&2
    exit 1
fi
if { [ "$NOTARY_COUNT" -ne 0 ] || [ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]; } \
    && [ -z "${SIGNING_IDENTITY:-}" ]; then
    echo "error: notarization requires SIGNING_IDENTITY" >&2
    exit 1
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/loudible-dmg.XXXXXX")"
STAGED_DMG="$WORK_DIR/Loudible.dmg"
STAGING_DIR="$(mktemp -d build/.loudible-staple.XXXXXX)"
cleanup() {
    rm -rf "$WORK_DIR"
    if [ -d "$STAGING_DIR/previous.app" ]; then
        echo "error: previous app retained at $STAGING_DIR/previous.app" >&2
    else
        rm -rf "$STAGING_DIR"
    fi
}
trap cleanup EXIT

if [ "$NOTARY_COUNT" -eq 3 ] || [ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]; then
    signature_details="$(codesign -dvv "$APP" 2>&1)"
    if ! grep -q '^Authority=Developer ID Application:' <<< "$signature_details"; then
        echo "error: $APP is not signed with a Developer ID Application certificate" >&2
        exit 1
    fi

    if [ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]; then
        CREDENTIALS=(--keychain-profile "$NOTARY_KEYCHAIN_PROFILE")
    else
        CREDENTIALS=(--apple-id "$NOTARY_APPLE_ID" --password "$NOTARY_PASSWORD" --team-id "$NOTARY_TEAM_ID")
    fi
    notarize() {
        local artifact="$1" result status submission_id
        echo "Notarizing ${artifact}…"
        if ! result="$(xcrun notarytool submit "$artifact" --wait --output-format json "${CREDENTIALS[@]}")"; then
            echo "error: notarization submission failed for $artifact: $result" >&2
            exit 1
        fi
        status="$(plutil -extract status raw -o - - <<< "$result")"
        if [ "$status" != Accepted ]; then
            submission_id="$(plutil -extract id raw -o - - <<< "$result")"
            echo "error: notarization of $artifact finished as '$status'; Apple's log:" >&2
            xcrun notarytool log "$submission_id" "${CREDENTIALS[@]}" >&2 || true
            exit 1
        fi
    }

    ditto -c -k --sequesterRsrc --keepParent "$APP" "$WORK_DIR/Loudible-notary.zip"
    notarize "$WORK_DIR/Loudible-notary.zip"
    # macOS blocks changes inside the built app, so staple a copy before moving it back.
    STAGED_APP="$STAGING_DIR/Loudible.app"
    ditto "$APP" "$STAGED_APP"
    # On this macOS release, stapler fails with error 73 if its ticket file is absent.
    if [ ! -e "$STAGED_APP/Contents/CodeResources" ]; then
        touch "$STAGED_APP/Contents/CodeResources"
    fi
    xcrun stapler staple "$STAGED_APP"
    xcrun stapler validate "$STAGED_APP"
    spctl --assess --type execute -vv "$STAGED_APP"
    mv "$APP" "$STAGING_DIR/previous.app"
    if ! mv "$STAGED_APP" "$APP"; then
        mv "$STAGING_DIR/previous.app" "$APP" || true
        echo "error: could not replace $APP with its stapled copy" >&2
        exit 1
    fi
    if ! xcrun stapler validate "$APP" || ! codesign --verify --deep --strict "$APP"; then
        rm -rf "$APP"
        mv "$STAGING_DIR/previous.app" "$APP" || true
        echo "error: the stapled copy failed verification; restoring the previous app" >&2
        exit 1
    fi
    rm -rf "$STAGING_DIR/previous.app"
fi

mkdir -p "$WORK_DIR/dmg"
ditto "$APP" "$WORK_DIR/dmg/Loudible.app"
ln -s /Applications "$WORK_DIR/dmg/Applications"
hdiutil create -volname Loudible -srcfolder "$WORK_DIR/dmg" -format UDZO "$STAGED_DMG" > /dev/null

if [ -z "${SIGNING_IDENTITY:-}" ]; then
    mv -f "$STAGED_DMG" "$DMG"
    echo "Built $DMG (app signed ad hoc; DMG unsigned)"
    exit 0
fi
codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$STAGED_DMG"

if [ "$NOTARY_COUNT" -eq 0 ] && [ -z "${NOTARY_KEYCHAIN_PROFILE:-}" ]; then
    mv -f "$STAGED_DMG" "$DMG"
    echo "Built $DMG (signed, not notarized)"
    exit 0
fi

notarize "$STAGED_DMG"
xcrun stapler staple "$STAGED_DMG"
xcrun stapler validate "$STAGED_DMG"
spctl --assess --type open --context context:primary-signature -vv "$STAGED_DMG"
mv -f "$STAGED_DMG" "$DMG"
echo "Built $DMG (signed and notarized)"
