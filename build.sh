#!/bin/bash
set -euo pipefail
# Exercise the parser from this source on the macOS host.
check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
echo 'import Foundation' > "$check/test.swift"
sed -n '/^private struct TimedLine: Decodable {/,/^}/p' Companion.swift >> "$check/test.swift"
sed -n '/^private struct ReadingPoint:/,/^}/p; /^private typealias FilmTracks/p; /^private struct FilmOption:/,/^}/p; /^private struct EventLine:/,/^}/p; /^private struct EventPage:/,/^}/p; /^private struct StoryData {/,/^}/p' Companion.swift >> "$check/test.swift"
cat >> "$check/test.swift" <<'TEST'
private let cues = try TimedLine.parse("1\r\n00:00:08,100 --> 00:00:10,500\r\nТест\r\nдва\r\n\r\n2\r\n00:00:11,100 --> 00:00:12,100\r\nСледующая")
precondition(cues.count == 2 && cues[0].start == 0 && cues[0].text == "Тест\nдва")
precondition(abs(cues[1].start - 3) < 0.00001 && cues[0].end < cues[1].start)
precondition((try? TimedLine.parse("1\n00:00:02,000 --> 00:00:01,500\nOops")) == nil)
precondition(TimedLine.demo.last?.end == 26)
private let named = try TimedLine.parse("1\n00:00:00,000 --> 00:00:01,000\n[Рин] Привет!\n\n2\n00:00:01,000 --> 00:00:02,000\nВинсент: Да.")
precondition(named.map(\.speaker) == ["Рин","Винсент"] && named[0].text == "Привет!" && cues[0].speaker.isEmpty)
private let sample = Data(#"[{"id":"a","title":"A","start":true,"day":6,"lines":[{"key":"a","ru":"Да","speaker":"","source":"Yes"}],"next":"b"},{"id":"b","title":"B","lines":[{"key":"b","ru":"Нет","speaker":"","source":"No"}],"left":"a","right":"a","film":"01"}]"#.utf8)
private let film = Data(#"{"ru":{"01":[{"start":0,"end":1.5,"speaker":"","text":"OK"}]}}"#.utf8)
private var files = ["Story/events.json":sample,"Story/films.json":film]
precondition(StoryData(files,"legacy") == nil)
files["Story/route.json"] = sample
private let testPack = try PropertyListEncoder().encode(files)
private let loaded = try PropertyListDecoder().decode([String:Data].self, from:testPack)
private let library = StoryData(loaded,"test")
precondition(library?.route.first?.day == 6 && library?.route.first?.next == "b")
precondition(library?.route.last?.left == "a" && library?.films["ru"]?["01"]?.count == 1)
files["Story/films.json"] = Data()
precondition(StoryData(files,"broken") == nil)
private let fixture: FilmTracks = ["ru": Dictionary(uniqueKeysWithValues: (1...18).map { (String(format:"%03d",$0),cues) }),"ja":["400":named]]
precondition(FilmOption.list(fixture,"ru","").count == 18)
precondition(FilmOption.list(fixture,"ru","MOV 002").first?.lines.count == 2)
precondition(FilmOption.list(fixture,"ru","тест").count == 18)
precondition(FilmOption.list(fixture,"ja","").count == 1)
precondition(FilmOption.list(fixture,"ru","no match").isEmpty)
private let more = try TimedLine.parse("WEBVTT\n\n00:01.000 --> 00:04.000 align:start\n<v Рин>Да &amp; нет</v>\n\n00:04.500 --> 00:05.500\nКонец")
precondition(more.count == 2 && more[0].text == "Да & нет" && more[0].speaker == "Рин")
precondition(FilmOption.list(fixture,"ru","Следующая").first?.match == 1)
precondition(FilmOption.list(fixture,"ru","MOV002").first?.id == "MOV 002")
precondition(FilmOption.list(fixture,"ru","поезд",["002":"Поезд"]).count == 1)
precondition(abs(FilmOption.step(cues,0,true)-3) < 0.001 && FilmOption.step(cues,3,false) == 0)
private let page = library!.route[0]
precondition(ReadingPoint.locate(page,false," да ")?.line == 0)
precondition(ReadingPoint.locate(page,true,"yes")?.line == 0)
precondition(ReadingPoint.locate(page,false,"missing") == nil)
files["Story/films.json"] = Data(#"{"ru":{"01":[{"start":2,"end":1,"speaker":"","text":"bad"}]}}"#.utf8)
precondition(StoryData(files,"bad order") == nil)
print("Deep links, cue stepping, VTT and pack validation checks passed")
print("Film list checks passed")
print("Story import and branch checks passed")
print("Cue timing and speaker checks passed")
TEST
xcrun --sdk macosx swift "$check/test.swift"
app=Payload/Companion.app
mkdir -p "$app"
if [[ -d Assets ]]; then
cp -R Assets "$app/"
python3 - <<'PYPLIST'
from pathlib import Path
import plistlib
p = Path('Assets/Story')
if p.is_dir():
    Path('Payload/Companion.app/Story.plist').write_bytes(plistlib.dumps({'Story/'+f.name:f.read_bytes() for f in p.glob('*.json')},fmt=plistlib.FMT_BINARY))
PYPLIST
for size in 120 152 167 180; do
  sips -z "$size" "$size" "Assets/App Icon/appicon.png" --out "$app/Icon$size.png"
done
fi
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos swiftc -parse-as-library -target arm64-apple-ios16.0 -sdk "$sdk" -O Companion.swift -o "$app/Companion"
python3 - <<'PY'
import plistlib
with open('Payload/Companion.app/Info.plist','wb') as f:
    plistlib.dump(dict(CFBundleIdentifier='app.catherinecompanion.reader',CFBundleName='Companion',CFBundleExecutable='Companion',CFBundlePackageType='APPL',CFBundleIcons={'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon120','Icon180']}}, **{'CFBundleIcons~ipad':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon152','Icon167']}}},CFBundleVersion='20',CFBundleShortVersionString='0.3.0',CFBundleInfoDictionaryVersion='6.0',CFBundleSupportedPlatforms=['iPhoneOS'],UIDeviceFamily=[1,2],MinimumOSVersion='16.0',LSRequiresIPhoneOS=True,UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientation'+x for x in ('Portrait','LandscapeLeft','LandscapeRight','PortraitUpsideDown')]), f)
PY
plutil -lint "$app/Info.plist"
lipo "$app/Companion" -verify_arch arm64
rm -f CatherineCompanion.ipa
zip -qr CatherineCompanion.ipa Payload
unzip -t CatherineCompanion.ipa

