#!/bin/bash
set -euo pipefail
# Exercise the parser from this source on the macOS host.
check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
echo 'import Foundation' > "$check/test.swift"
sed -n '/^private struct TimedLine: Decodable {/,/^}/p' Companion.swift >> "$check/test.swift"
cat >> "$check/test.swift" <<'TEST'
private let cues = try TimedLine.parse("1\r\n00:00:08,100 --> 00:00:10,500\r\nТест\r\nдва\r\n\r\n2\r\n00:00:11,100 --> 00:00:12,100\r\nСледующая")
precondition(cues.count == 2 && cues[0].start == 0 && cues[0].text == "Тест\nдва")
precondition(abs(cues[1].start - 3) < 0.00001 && cues[0].end < cues[1].start)
precondition((try? TimedLine.parse("1\n00:00:02,000 --> 00:00:01,500\nOops")) == nil)
precondition(TimedLine.demo.last?.end == 26)
private let named = try TimedLine.parse("1\n00:00:00,000 --> 00:00:01,000\n[Рин] Привет!\n\n2\n00:00:01,000 --> 00:00:02,000\nВинсент: Да.")
precondition(named.map(\.speaker) == ["Рин","Винсент"] && named[0].text == "Привет!" && cues[0].speaker.isEmpty)
print("Cue timing and speaker checks passed")
TEST
xcrun --sdk macosx swift "$check/test.swift"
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
    plistlib.dump(dict(CFBundleIdentifier='app.catherinecompanion.reader',CFBundleName='Companion',CFBundleExecutable='Companion',CFBundlePackageType='APPL',CFBundleIcons={'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon120','Icon180']}}, **{'CFBundleIcons~ipad':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon152','Icon167']}}},CFBundleVersion='17',CFBundleShortVersionString='0.2.3',CFBundleInfoDictionaryVersion='6.0',CFBundleSupportedPlatforms=['iPhoneOS'],UIDeviceFamily=[1,2],MinimumOSVersion='16.0',LSRequiresIPhoneOS=True,UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientation'+x for x in ('Portrait','LandscapeLeft','LandscapeRight','PortraitUpsideDown')]), f)
PY
plutil -lint "$app/Info.plist"
lipo "$app/Companion" -verify_arch arm64
rm -f CatherineCompanion.ipa
zip -qr CatherineCompanion.ipa Payload
unzip -t CatherineCompanion.ipa

