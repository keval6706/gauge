#!/usr/bin/env bash
# Signs a Gauge .dmg with a Developer ID certificate, notarizes it with Apple, staples the
# notarization ticket to it and checks that Gatekeeper accepts it. Run it after the .dmg
# is built from an app signed by sign-app.sh, and before Sparkle signs the .dmg: stapling
# changes the file, so Sparkle's signature has to be made afterwards.
#
# Usage: scripts/release/notarize-dmg.sh <path/to/Gauge.dmg> <signing identity>
#
# Notarization credentials, one of:
#   NOTARY_KEYCHAIN_PROFILE  a profile saved with `xcrun notarytool store-credentials`
#   NOTARY_API_KEY_PATH, NOTARY_API_KEY_ID
#                            an App Store Connect API key (.p8 file) and its key ID; for a
#                            team key also NOTARY_API_ISSUER_ID (individual keys have none)
# Set SIGNING_KEYCHAIN to sign from a keychain other than the default search list.
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <Gauge.dmg> <signing identity>" >&2
  exit 64
fi
DMG="$1"
IDENTITY="$2"

if [[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
  AUTH=(--keychain-profile "$NOTARY_KEYCHAIN_PROFILE")
elif [[ -n "${NOTARY_API_KEY_PATH:-}" && -n "${NOTARY_API_KEY_ID:-}" ]]; then
  AUTH=(--key "$NOTARY_API_KEY_PATH" --key-id "$NOTARY_API_KEY_ID")
  if [[ -n "${NOTARY_API_ISSUER_ID:-}" ]]; then
    AUTH+=(--issuer "$NOTARY_API_ISSUER_ID")
  fi
else
  echo "error: set NOTARY_KEYCHAIN_PROFILE, or NOTARY_API_KEY_PATH and NOTARY_API_KEY_ID" >&2
  exit 64
fi

FLAGS=(--force --sign "$IDENTITY" --timestamp)
if [[ -n "${SIGNING_KEYCHAIN:-}" ]]; then
  FLAGS+=(--keychain "$SIGNING_KEYCHAIN")
fi
codesign "${FLAGS[@]}" "$DMG"

RESULT="$(mktemp)"
trap 'rm -f "$RESULT"' EXIT
# Notarization usually takes a few minutes; give up after 30.
xcrun notarytool submit "$DMG" "${AUTH[@]}" --wait --timeout 30m --output-format plist >"$RESULT"
STATUS="$(/usr/libexec/PlistBuddy -c 'Print :status' "$RESULT" 2>/dev/null || echo unknown)"
if [[ "$STATUS" != "Accepted" ]]; then
  echo "error: notarization finished with status \"$STATUS\"" >&2
  if ID="$(/usr/libexec/PlistBuddy -c 'Print :id' "$RESULT" 2>/dev/null)"; then
    # Apple's log names each file it rejected and why.
    xcrun notarytool log "$ID" "${AUTH[@]}" >&2 || true
  fi
  exit 1
fi

xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
# What Gatekeeper checks when someone opens the downloaded .dmg.
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
echo "Notarized and stapled $DMG"
