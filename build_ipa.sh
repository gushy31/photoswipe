#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
APP_PATH="$BUILD_DIR/Build/Products/Release-iphoneos/PhotoSwipe.app"
PAYLOAD_DIR="$BUILD_DIR/Payload"
IPA_PATH="$PROJECT_DIR/PhotoSwipe.ipa"

if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
  echo "Error: Xcode / iPhoneOS SDK not found on this Mac."
  echo "Install Xcode (or build PhotoSwipe.ipa via .github/workflows/build-ipa.yml on GitHub Actions)."
  exit 1
fi

rm -rf "$BUILD_DIR" "$IPA_PATH"

xcodebuild \
  -project "$PROJECT_DIR/PhotoSwipe.xcodeproj" \
  -scheme PhotoSwipe \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$BUILD_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

mkdir -p "$PAYLOAD_DIR"
cp -R "$APP_PATH" "$PAYLOAD_DIR/PhotoSwipe.app"
(cd "$BUILD_DIR" && zip -qry "$IPA_PATH" Payload)

echo "Built unsigned IPA for SideStore / LiveContainer:"
echo "$IPA_PATH"
