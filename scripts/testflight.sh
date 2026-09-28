#!/bin/sh
# Archive Saybol and upload it to App Store Connect for TestFlight.
# Needs: the app record in App Store Connect, and your Apple ID signed in to Xcode > Settings >
# Accounts (Xcode creates the Apple Distribution certificate if it's missing).
# Each upload gets a new build number from the current time (e.g. 202609281530).
set -e
cd "$(dirname "$0")/.."
build=$(date +%Y%m%d%H%M)
tools/xcodegen/bin/xcodegen generate -q
xcodebuild -project EnglishPartner.xcodeproj -scheme EnglishPartner -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/Saybol.xcarchive \
  CURRENT_PROJECT_VERSION="$build" -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/Saybol.xcarchive \
  -exportOptionsPlist scripts/ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
echo "Uploaded build $build. It appears in App Store Connect > TestFlight after processing (5-30 min)."
