#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Keep the XCTest host outside Documents and cloud-backed checkouts.
data="$HOME/Library/Developer/Xcode/DerivedData/FolderInBar-Checks"
# XCTest can also build the Store target through implicit dependencies.
options=(-project OneButton.xcodeproj -derivedDataPath "$data"
         -clonedSourcePackagesDirPath "$PWD/build/SourcePackages"
         CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
         -disableAutomaticPackageResolution -destination "platform=macOS,arch=$(uname -m)")

# Older hosted SDKs cannot compile the PhotosUI APIs even behind #available.
sdk=$(xcrun --sdk macosx --show-sdk-version)
IFS=. read -r major minor patch <<< "$sdk"
# SDK 26 ships removefileat but its Darwin module omits removefile.h.
if (( major < 27 )); then
    options+=("SWIFT_OBJC_BRIDGING_HEADER=$(xcrun --sdk macosx --show-sdk-path)/usr/include/removefile.h")
fi
if (( major < 27 || (major == 27 && minor < 3) )); then
    echo "Using the PhotosUI fallback with macOS SDK $sdk"
    options+=('OTHER_SWIFT_FLAGS=$(inherited) -DLEGACY_PHOTOS_SDK')
fi

# XCTest launches the app. Keep its sandbox separate from the installed app.
# Link tests to the host executable so Xcode can't pick the Store app's same-named debug dylib.
xcodebuild "${options[@]}" -scheme OneButton -configuration Debug \
    ENABLE_DEBUG_DYLIB=NO \
    'PRODUCT_BUNDLE_IDENTIFIER=com.onebutton.desktop.check.$(TARGET_NAME:rfc1034identifier)' \
    -only-testing:OneButtonTests test

# Verify the Store binary and resources with an ad hoc signature, without team credentials.
xcodebuild "${options[@]}" -scheme FolderInBarAppStore -configuration Release build
python3 -E script/verify_app_store.py "$data/Build/Products/AppStore/Release/Folder In Bar.app"
