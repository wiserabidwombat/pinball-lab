#!/bin/zsh
# Builds The Naturalist for the Mac (Catalyst), no Simulator needed: Nat.app with the real screens, and inside it nat_mac, which
# runs the robot flat out or draws a picture of any state. Usage: nat_mac.sh [art]   (art: also compile the pictures and copy the sounds)
set -e
R=${0:A:h:h:h}; G=$R/GreyInvasionPinball; O=$R/build/nat_mac; SDK=$(xcrun --sdk macosx --show-sdk-path); A=$O/Nat.app/Contents
mkdir -p $A/MacOS $A/Resources $O/cat/A.xcassets
FLAGS=(-D DEBUG -swift-version 5 -default-isolation MainActor -target arm64-apple-ios27.0-macabi -sdk $SDK -Fsystem $SDK/System/iOSSupport/System/Library/Frameworks -I $SDK/System/iOSSupport/usr/lib/swift -L $SDK/System/iOSSupport/usr/lib/swift)
SHARED=($G/{KitSound,LabGamepad,Nudge,LabOverrides,GameSettings,DisplayRate,InlaneGovernor,Haptics,Effects}.swift)
cp $G/Naturalist/nat_roster.json $A/Resources/
if [[ $1 == art ]]; then
  rm -rf $O/cat/A.xcassets/*(N); cp -R $G/Assets.xcassets/NatArt $O/cat/A.xcassets/
  echo '{"info":{"author":"xcode","version":1}}' > $O/cat/A.xcassets/Contents.json
  xcrun actool $O/cat/A.xcassets --compile $A/Resources --platform macosx --ui-framework-family uikit --target-device mac --minimum-deployment-target 27.0 > $O/actool.log
  cp $G/Naturalist/Sounds/nat_* $G/Naturalist/Fonts/nat_* $G/{ball,ballshadow}.png $G/KitSounds/* $A/Resources/
fi
cat > $A/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Nat</string><key>CFBundleIdentifier</key><string>com.aarontilley.pinballlab.naturalist.mac</string><key>CFBundleName</key><string>Naturalist test</string><key>CFBundlePackageType</key><string>APPL</string><key>LSMinimumSystemVersion</key><string>27.0</string><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer><integer>6</integer></array><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict></dict></plist>
P
T=$R/tools/nat_mac; F=($G/Naturalist/*.swift); F=(${F:#*/NatLab.swift}); CORE=(${F:#*/Nat(TableView|Journal|Guide|Hud).swift})
xcrun swiftc -O -wmo $FLAGS -o $A/MacOS/nat_mac $T/main.swift $T/NatPoses.swift $T/stubs.swift $CORE $SHARED 2>&1 | grep -E "error|Undefined|ld:" | sort -u | head -40 || true
if [[ $1 == art || $1 == app ]]; then
  xcrun swiftc -Onone $FLAGS -parse-as-library -o $A/MacOS/Nat $T/App.swift $T/stubs.swift $F $SHARED 2>&1 | grep -E "error|Undefined|ld:" | sort -u | head -40 || true
fi
codesign -s - -f --deep $O/Nat.app 2>&1 | tail -1; ls -la $A/MacOS
