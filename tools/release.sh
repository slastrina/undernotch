#!/usr/bin/env bash
# Builds Undernotch for release. See STORES.md.
#   tools/release.sh store              sandboxed, signed .pkg for the Mac App Store
#   UPLOAD=1 tools/release.sh store     and upload it to App Store Connect
#   tools/release.sh direct             Developer ID .dmg (add NOTARIZE=1 to notarize)
# Uploading and notarizing need ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH, like the other iokig apps.
set -euo pipefail
cd "$(dirname "$0")/.."
KIND="${1:?store or direct}"; OUT="build/release/$KIND"; rm -rf "$OUT"; mkdir -p "$OUT"
BUILD="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
xcodegen -q
# Signing uses the store certificates in the login keychain. The first run shows two password boxes: choose Always Allow.
if [ "$KIND" = store ]; then
  : "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_PATH:?}"
  AUTH=(-authenticationKeyPath "${ASC_KEY_PATH/#\~/$HOME}" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" -allowProvisioningUpdates)
  xcodebuild -project Undernotch.xcodeproj -scheme Undernotch -configuration Release -derivedDataPath build/dd-store \
    -destination 'generic/platform=macOS' -archivePath "$OUT/Undernotch.xcarchive" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual CODE_SIGN_ENTITLEMENTS=Resources/AppStore.entitlements \
    CURRENT_PROJECT_VERSION="$BUILD" archive > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log"; exit 1; }
  DEST=export; [ -n "${UPLOAD:-}" ] && DEST=upload
  cat > "$OUT/export.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>method</key><string>app-store-connect</string><key>destination</key><string>$DEST</string>
<key>teamID</key><string>LN23P43535</string><key>signingStyle</key><string>automatic</string><key>manageAppVersionAndBuildNumber</key><false/></dict></plist>
P
  xcodebuild -exportArchive -archivePath "$OUT/Undernotch.xcarchive" -exportPath "$OUT/export" -exportOptionsPlist "$OUT/export.plist" "${AUTH[@]}" > "$OUT/export.log" 2>&1 || { grep -E 'error|Error' "$OUT/export.log" | head; exit 1; }
  echo "Store build $BUILD: $DEST done"; exit 0
fi
xcodebuild -project Undernotch.xcodeproj -scheme Undernotch -configuration Release -derivedDataPath "build/dd-$KIND" \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
  CURRENT_PROJECT_VERSION="$BUILD" build > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log"; exit 1; }
cp -R "build/dd-$KIND/Build/Products/Release/Undernotch.app" "$OUT/"; APP="$OUT/Undernotch.app"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")
id() { security find-identity -v | grep -Eo "\"$1: [^\"]+\"" | head -1 | tr -d '"'; }

  codesign -f --options runtime --timestamp --entitlements Resources/Undernotch.entitlements -s "$(id 'Developer ID Application')" "$APP"
  codesign --verify --strict "$APP"
  mkdir "$OUT/dmg"; cp -R "$APP" "$OUT/dmg/"; ln -s /Applications "$OUT/dmg/Applications"
  DMG="$OUT/Undernotch-macos.dmg"; hdiutil create -quiet -volname Undernotch -srcfolder "$OUT/dmg" -format UDZO "$DMG"
  codesign --timestamp -s "$(id 'Developer ID Application')" "$DMG"
  if [ -n "${NOTARIZE:-}" ]; then
    xcrun notarytool submit "$DMG" --key "${ASC_KEY_PATH/#\~/$HOME}" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait
    xcrun stapler staple "$DMG"
  fi
  echo "Built $DMG"
