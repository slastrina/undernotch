#!/usr/bin/env bash
# Builds the signed, notarized disk image for a release into build/release.
# Notarizing needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH; NOTARIZE=0 skips it for a test build.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=build/release; rm -rf "$OUT"; mkdir -p "$OUT"
[ "${NOTARIZE:-1}" = 0 ] || : "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_PATH:?}"
xcodegen -q
xcodebuild -project Undernotch.xcodeproj -scheme Undernotch -configuration Release -derivedDataPath build/dd-release \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
  CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)" build > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log"; exit 1; }
APP="$OUT/Undernotch.app"; cp -R build/dd-release/Build/Products/Release/Undernotch.app "$APP"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")
ID=$(security find-identity -v -p codesigning | grep -Eo '"Developer ID Application: [^"]+"' | head -1 | tr -d '"')
codesign -f --options runtime --timestamp --entitlements Resources/Undernotch.entitlements -s "$ID" "$APP"
codesign --verify --strict "$APP"
mkdir "$OUT/dmg"; cp -R "$APP" "$OUT/dmg/"; ln -s /Applications "$OUT/dmg/Applications"
DMG="$OUT/Undernotch_${VERSION}_universal.dmg"
hdiutil create -quiet -volname Undernotch -srcfolder "$OUT/dmg" -format UDZO "$DMG"
codesign --timestamp -s "$ID" "$DMG"
if [ "${NOTARIZE:-1}" != 0 ]; then
  xcrun notarytool submit "$DMG" --key "${ASC_KEY_PATH/#\~/$HOME}" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait | grep -E "status|id:" | tail -2
  xcrun stapler staple -q "$DMG"; spctl -a -t open --context context:primary-signature -v "$DMG"
fi
cp "$DMG" "$OUT/Undernotch-macos.dmg"   # the copy without a version, for iokig.com
rm -rf "$OUT/dmg"
echo "Built $DMG"
echo "Next: git tag v$VERSION && git push origin v$VERSION, gh release create v$VERSION with both disk images,"
echo "then run the tap's Sync Homebrew casks workflow."
