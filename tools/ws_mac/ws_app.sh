#!/bin/zsh
# builds WindowSeat.app for the Mac: the real menus and screen, no Simulator
set -e; setopt extendedglob
cd ~/Documents/GreyInvasionPinball/build/rw_art/mac
G=~/Documents/GreyInvasionPinball/build/wt_rear/GreyInvasionPinball; SDK=$(xcrun --sdk macosx --show-sdk-path); A=WindowSeat.app/Contents
rm -rf WindowSeat.app; mkdir -p $A/MacOS $A/Resources cat/A.xcassets; rm -rf cat/A.xcassets; mkdir -p cat/A.xcassets; cp -R $G/Assets.xcassets/WsArt cat/A.xcassets/; echo '{"info":{"author":"xcode","version":1}}' > cat/A.xcassets/Contents.json
xcrun actool $PWD/cat/A.xcassets --compile $PWD/$A/Resources --platform macosx --ui-framework-family uikit --target-device mac --minimum-deployment-target 27.0 > /tmp/ws_actool.log
cp $G/WindowSeat/ws_* $G/WindowSeat/Sounds/ws_* $A/Resources/; cp ws.metallib $A/Resources/default.metallib
cat > $A/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>WindowSeat</string><key>CFBundleIdentifier</key><string>com.aarontilley.pinballlab.windowseat.mac</string><key>CFBundleName</key><string>Window Seat test</string><key>CFBundlePackageType</key><string>APPL</string><key>LSMinimumSystemVersion</key><string>27.0</string><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer><integer>6</integer></array><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict></dict></plist>
P
xcrun swiftc -Onone -D DEBUG -parse-as-library -swift-version 5 -default-isolation MainActor -target arm64-apple-ios27.0-macabi -sdk $SDK -Fsystem $SDK/System/iOSSupport/System/Library/Frameworks -I $SDK/System/iOSSupport/usr/lib/swift -L $SDK/System/iOSSupport/usr/lib/swift \
  -o $A/MacOS/WindowSeat app/App.swift stubs.swift $G/WindowSeat/*.swift~*/WsLab.swift $G/{KitSound,LabGamepad,Nudge,LabOverrides,GameSettings,DisplayRate,InlaneGovernor}.swift $G/Haptics.swift 2>&1 | grep -E "error|Undefined|ld:" | sort -u | grep -v "^  " | head -30 || true
codesign -s - -f WindowSeat.app 2>&1 | tail -1; ls -la $A/MacOS
