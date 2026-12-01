#!/bin/bash
# Packages build/Loudible.app into build/Loudible.dmg with an Applications shortcut.
# With SIGNING_IDENTITY and all NOTARY_* credentials, notarizes and staples the app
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
if [ "$NOTARY_COUNT" -ne 0 ] && [ -z "${SIGNING_IDENTITY:-}" ]; then
    echo "error: notarization requires SIGNING_IDENTITY" >&2
    exit 1
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/loudible-dmg.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

if [ "$NOTARY_COUNT" -eq 3 ]; then
    if ! codesign -dvv "$APP" 2>&1 | grep -q '^Authority=Developer ID Application:'; then
        echo "error: $APP is not signed with a Developer ID Application certificate" >&2
        exit 1
    fi

    CREDENTIALS=(--apple-id "$NOTARY_APPLE_ID" --password "$NOTARY_PASSWORD" --team-id "$NOTARY_TEAM_ID")
    notarize() {
        local artifact="$1" result status submission_id
        echo "Notarizing $artifact…"
        result="$(xcrun notarytool submit "$artifact" --wait --output-format json "${CREDENTIALS[@]}")"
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
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute -vv "$APP"
fi

mkdir -p "$WORK_DIR/dmg"
ditto "$APP" "$WORK_DIR/dmg/Loudible.app"
ln -s /Applications "$WORK_DIR/dmg/Applications"
hdiutil create -volname Loudible -srcfolder "$WORK_DIR/dmg" -format UDZO -ov "$DMG" > /dev/null

if [ -z "${SIGNING_IDENTITY:-}" ]; then
    echo "Built $DMG (app signed ad hoc; DMG unsigned)"
    exit 0
fi
codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$DMG"

if [ "$NOTARY_COUNT" -eq 0 ]; then
    echo "Built $DMG (signed, not notarized)"
    exit 0
fi

notarize "$DMG"
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
spctl --assess --type open --context context:primary-signature -vv "$DMG"
echo "Built $DMG (signed and notarized)"
