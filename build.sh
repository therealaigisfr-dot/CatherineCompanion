#!/bin/bash
set -euo pipefail
app=Payload/Companion.app
mkdir -p "$app"
if [[ -d Assets ]]; then
cp -R Assets "$app/"
for size in 120 152 167 180; do
  sips -z "$size" "$size" "Assets/App Icon/appicon.png" --out "$app/Icon$size.png"
done
fi
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos swiftc -parse-as-library -target arm64-apple-ios16.0 -sdk "$sdk" -O Companion.swift -o "$app/Companion"
python3 - <<'PY'
import plistlib
with open('Payload/Companion.app/Info.plist','wb') as f:
    plistlib.dump(dict(CFBundleIdentifier='app.catherinecompanion.reader',CFBundleName='Companion',CFBundleExecutable='Companion',CFBundlePackageType='APPL',CFBundleIcons={'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon120','Icon180']}}, **{'CFBundleIcons~ipad':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon152','Icon167']}}},CFBundleVersion='12',CFBundleShortVersionString='0.1.10',CFBundleInfoDictionaryVersion='6.0',CFBundleSupportedPlatforms=['iPhoneOS'],UIDeviceFamily=[1,2],MinimumOSVersion='16.0',LSRequiresIPhoneOS=True,UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientation'+x for x in ('Portrait','LandscapeLeft','LandscapeRight','PortraitUpsideDown')]), f)
PY
plutil -lint "$app/Info.plist"
lipo "$app/Companion" -verify_arch arm64
rm -f CatherineCompanion.ipa
zip -qr CatherineCompanion.ipa Payload
unzip -t CatherineCompanion.ipa

