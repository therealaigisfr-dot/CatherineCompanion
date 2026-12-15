#!/bin/bash
set -euo pipefail
app=Payload/Companion.app
mkdir -p "$app"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos swiftc -parse-as-library -target arm64-apple-ios16.0 -sdk "$sdk" -O Companion.swift -o "$app/Companion"
python3 - <<'PY'
import plistlib
with open('Payload/Companion.app/Info.plist','wb') as f:
    plistlib.dump(dict(CFBundleIdentifier='app.catherinecompanion.reader.pull',CFBundleName='Companion Pull',CFBundleExecutable='Companion',CFBundlePackageType='APPL',CFBundleIcons={'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon120','Icon180']}}, **{'CFBundleIcons~ipad':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon152','Icon167']}}},CFBundleVersion='6',CFBundleShortVersionString='0.1.4',CFBundleInfoDictionaryVersion='6.0',CFBundleSupportedPlatforms=['iPhoneOS'],UIDeviceFamily=[1,2],MinimumOSVersion='16.0',LSRequiresIPhoneOS=True,UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientation'+x for x in ('Portrait','LandscapeLeft','LandscapeRight','PortraitUpsideDown')]), f)
PY
plutil -lint "$app/Info.plist"
lipo -verify_arch arm64 "$app/Companion"
rm -f CatherineCompanion.ipa
zip -qr CatherineCompanion.ipa Payload
unzip -t CatherineCompanion.ipa

