#!/bin/bash
# Build an unsigned iOS .ipa on a macOS CI runner.
#
# Why unsigned: this runner has no Apple Developer certificate or provisioning
# profile. The produced .ipa is resigned later on Windows (Sideloadly) or on a
# Mac (AltStore/SideStore) using a free Apple ID.
#
# Run from the repository root:
#   bash Scripts/build-ios-ipa.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if command -v xcodegen >/dev/null 2>&1; then
  (cd ios && xcodegen generate)
else
  echo "error: xcodegen is required; install it with: brew install xcodegen" >&2
  exit 1
fi

DERIVED="${DERIVED_DATA_PATH:-$ROOT/build/ios-derived}"
OUT_DIR="$ROOT/build/ios-ipa"
rm -rf "$DERIVED" "$OUT_DIR"
mkdir -p "$OUT_DIR"

xcodebuild \
  -workspace ios/CodaIOS.xcworkspace \
  -scheme CodaIOS \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  PRODUCT_BUNDLE_IDENTIFIER="wow.caicai.coda.local" \
  INFOPLIST_KEY_CFBundleDisplayName="Coda 本地" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="" \
  build

APP_PATH="$(find "$DERIVED/Build/Products" -type d -name 'CodaIOS.app' -print -quit || true)"
if [[ -z "$APP_PATH" ]]; then
  echo "error: CodaIOS.app not found under $DERIVED" >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Info.plist" 2>/dev/null || echo 0.0.0)"
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP_PATH" "$STAGE/Payload/"

IPA="$OUT_DIR/CodaLocal-unsigned-${VERSION}.ipa"
( cd "$STAGE" && zip -rq "$IPA" Payload )

echo "Built IPA: $IPA"
ls -lh "$IPA"
