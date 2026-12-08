#!/usr/bin/env bash
# Signs a built Gauge.app with a Developer ID certificate, as notarization requires: every
# piece of code inside it, innermost first, with the hardened runtime and a secure
# timestamp. Then checks that every Mach-O file in the bundle is signed by the same team.
#
# Usage: scripts/release/sign-app.sh <path/to/Gauge.app> <signing identity> <team ID>
# Set SIGNING_KEYCHAIN to sign from a keychain other than the default search list.
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <Gauge.app> <signing identity> <team ID>" >&2
  exit 64
fi
APP="$1"
IDENTITY="$2"
TEAM_ID="$3"
ENTITLEMENTS="$(cd "$(dirname "$0")" && pwd)/Gauge.entitlements"

FLAGS=(--force --sign "$IDENTITY" --options runtime --timestamp)
if [[ -n "${SIGNING_KEYCHAIN:-}" ]]; then
  FLAGS+=(--keychain "$SIGNING_KEYCHAIN")
fi

# Sparkle's helpers, then the framework (Sparkle's documented order for Developer ID).
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
codesign "${FLAGS[@]}" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
codesign "${FLAGS[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
codesign "${FLAGS[@]}" "$SPARKLE/Versions/B/Autoupdate"
codesign "${FLAGS[@]}" "$SPARKLE/Versions/B/Updater.app"
codesign "${FLAGS[@]}" "$SPARKLE"

# Libraries Xcode embeds next to it (the Swift back-deployment libraries).
shopt -s nullglob
for library in "$APP"/Contents/Frameworks/*.dylib; do
  codesign "${FLAGS[@]}" "$library"
done
shopt -u nullglob

# The app last, with the release entitlements.
codesign "${FLAGS[@]}" --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict "$APP"

# Every Mach-O file must carry the team's signature and the hardened runtime; anything
# added to the bundle later and missed above fails here instead of at notarization.
status=0
while IFS= read -r -d '' file; do
  [[ "$(file -b "$file")" == Mach-O* ]] || continue
  details="$(codesign --display --verbose=2 "$file" 2>&1)"
  if ! grep -qx "TeamIdentifier=$TEAM_ID" <<<"$details"; then
    echo "error: $file is not signed by team $TEAM_ID" >&2
    status=1
  elif ! grep -q 'flags=.*runtime' <<<"$details"; then
    echo "error: $file is signed without the hardened runtime" >&2
    status=1
  fi
done < <(find "$APP" -type f -print0)
if [[ $status -ne 0 ]]; then
  exit "$status"
fi
echo "Signed $APP for team $TEAM_ID"
