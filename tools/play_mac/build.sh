#!/bin/bash
# The whole app built for the Mac itself (Mac Catalyst), for robot games without a simulator:  tools/play_mac/build.sh [work dir]
# It builds a copy of the sources, so the project and its files stay as they are. What the copy changes: the Mac as a platform, the
# headless lab host (TableSKView.swift) also on the Mac, no window on the screen, no sound, and an app id of its own.
set -euo pipefail
cd "$(dirname "$0")/../.."
LOAD=$PWD/tools/lab_load.py; OUT=${1:-build/play_mac}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
ID=$(tools/lab_build_id.sh describe)
rm -rf "$OUT/src"; mkdir "$OUT/src"
cp -Rc GreyInvasionPinball GreyInvasionPinball.xcodeproj *.plist "$OUT/src/"
rm -rf "$OUT/src/GreyInvasionPinball.xcodeproj/xcuserdata"
python3 - "$OUT/src" <<'P'
import glob, re, sys
src = sys.argv[1]
p = src + "/GreyInvasionPinball.xcodeproj/project.pbxproj"
s = open(p).read()
s, n = re.subn(r'(TARGETED_DEVICE_FAMILY = [^;]*;)', r'\1 SUPPORTS_MACCATALYST = YES; DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER = NO;', s)
assert n, "no TARGETED_DEVICE_FAMILY in the project"
open(p, "w").write(s)
for f in ("TableSKView.swift", "WindowSeat/WsHostView.swift"):
    p = f"{src}/GreyInvasionPinball/{f}"
    s = open(p).read().replace("targetEnvironment(simulator)", "(targetEnvironment(simulator) || targetEnvironment(macCatalyst))")
    if f == "TableSKView.swift":
        a = "        guard timer == nil else { return }\n        timer = Timer"
        assert s.count(a) == 1, "the headless host changed: look at tools/play_mac/build.sh"
        # No window on the owner's screen, and no slowing down because nothing is seen.
        s = s.replace(a, """        guard timer == nil else { return }
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "Play Lab")
        if let app = (NSClassFromString("NSApplication") as? NSObject.Type)?.value(forKey: "sharedApplication") as? NSObject,
           let windows = app.value(forKey: "windows") as? [NSObject] {
            windows.forEach { $0.setValue(0, forKey: "alphaValue"); $0.setValue(true, forKey: "ignoresMouseEvents"); $0.perform(NSSelectorFromString("orderOut:"), with: nil) }
        }
        timer = Timer""").replace("    private var timer: Timer?\n    private var fastClock", "    private var timer: Timer?\n    private var awake: NSObjectProtocol?\n    private var fastClock", 1)
    open(p, "w").write(s)
# No sound, and no word to the Mac's sound service: a dozen games each opening the audio kept it busy on three cores, until new games
# stood still at launch waiting for it. The engines work offline, and every table copes with one that doesn't start.
n = 0
for p in glob.glob(src + "/GreyInvasionPinball/**/*.swift", recursive=True):
    s = open(p).read()
    if "ngine.start()" in s:
        n += s.count("ngine.start()")
        s = s.replace("ngine.start()", "ngine.labStaysSilent()")
        open(p, "w").write(re.sub(r"= AVAudioEngine\(\)", "= AVAudioEngine.labOffline()", s))
assert n, "no audio engine found: look at tools/play_mac/build.sh"
with open(src + "/GreyInvasionPinball/LabSilence.swift", "w") as f:
    f.write("""import AVFoundation
extension AVAudioEngine {
    nonisolated func labStaysSilent() throws { throw CocoaError(.featureUnsupported) }
    nonisolated static func labOffline() -> AVAudioEngine {
        let e = AVAudioEngine()
        if let f = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) { try? e.enableManualRenderingMode(.offline, format: f, maximumFrameCount: 512) }
        return e
    }
}
""")
P
cd "$OUT/src"
# CoreAudio: a table's file uses it without importing it, which only the iPhone SDK allows.
if ! python3 "$LOAD" build nice xcodebuild -jobs 4 -project GreyInvasionPinball.xcodeproj -scheme GreyInvasionPinball -configuration Debug -destination 'platform=macOS,variant=Mac Catalyst' \
    -derivedDataPath "$OUT/dd" OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -import-module -Xfrontend CoreAudio' \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > "$OUT/build.log" 2>&1; then
  grep -E "error:|BUILD FAILED|Not started" "$OUT/build.log" | head -20; exit 1
fi
APP="$OUT/dd/Build/Products/Debug-maccatalyst/GreyInvasionPinball.app"
plutil -replace CFBundleIdentifier -string com.aarontilley.pinballlab.maclab "$APP/Contents/Info.plist"
plutil -replace LSUIElement -bool YES "$APP/Contents/Info.plist"
codesign -f -s - --deep "$APP" 2>/dev/null
cd "$OLDPWD"
xcrun --sdk macosx clang++ -std=c++17 -O2 -dynamiclib -target "$(uname -m)-apple-ios17.0-macabi" -isysroot "$(xcrun --sdk macosx --show-sdk-path)" \
  tools/lab_fixed_physics.cpp -o "$OUT/lab_fixed_physics.dylib"
codesign -f -s - "$OUT/lab_fixed_physics.dylib" 2>/dev/null
echo "$ID" > "$OUT/build_id"
echo "▶ Built for the Mac: $APP"
