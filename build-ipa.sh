#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
echo "Using Xcode: $(xcodebuild -version | head -1)"
mkdir -p build
xcodebuild \
  -project TvRemote.xcodeproj \
  -scheme TvRemote \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$PWD/build/TvRemote.xcarchive" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  clean archive
APP="$PWD/build/TvRemote.xcarchive/Products/Applications/TvRemote.app"
test -d "$APP"
codesign --force --sign - --preserve-metadata=entitlements,identifier "$APP"
mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/
(cd build/ipa && zip -qry ../TvRemote.ipa Payload)
echo "IPA: $PWD/build/TvRemote.ipa"
