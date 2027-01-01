#!/bin/zsh
# compiles the table for the Mac (Catalyst), no simulator needed
set -e
cd ~/Documents/GreyInvasionPinball/build/rw_art/mac
G=~/Documents/GreyInvasionPinball/build/wt_rear/GreyInvasionPinball; SDK=$(xcrun --sdk macosx --show-sdk-path)
if [[ ! -f ws.metallib || $G/WindowSeat/WsShaders.metal -nt ws.metallib ]]; then xcrun -sdk macosx metal -c $G/WindowSeat/WsShaders.metal -o /tmp/ws.air; xcrun -sdk macosx metallib /tmp/ws.air -o ws.metallib; fi
F=($G/WindowSeat/*.swift); F=(${F:#*/Ws(View|Guide|Card|HostView|Lab).swift})
xcrun swiftc -O -wmo -D DEBUG -swift-version 5 -default-isolation MainActor -target arm64-apple-ios27.0-macabi -sdk $SDK -Fsystem $SDK/System/iOSSupport/System/Library/Frameworks -I $SDK/System/iOSSupport/usr/lib/swift -L $SDK/System/iOSSupport/usr/lib/swift \
  -o ws_mac main.swift stubs.swift $F $G/{KitSound,LabGamepad,Nudge,LabOverrides,GameSettings,DisplayRate,InlaneGovernor}.swift $G/Haptics.swift 2>&1 | grep -E "error|Undefined|ld:" | sort -u | head -40
ls -la ws_mac
