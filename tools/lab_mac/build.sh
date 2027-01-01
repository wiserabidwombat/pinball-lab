#!/bin/zsh
# The Shot Lab without a simulator:  tools/lab_mac/build.sh <work dir>   then   <work dir>/lab_mac -shotlab-start rides
# So far one table: Midnight Coaster (McLab.swift). GAME=<folder> reads the table from another checkout.
set -e
T=${0:a:h}; L=$T/../../GreyInvasionPinball; G=${GAME:-$L}; O=$1; mkdir -p $O; SDK=$(xcrun --sdk macosx --show-sdk-path)
sed -n '/^nonisolated struct LabRNG/,/^}/p' $L/PlayLab.swift > $O/LabRNG.swift; sed -i '' '1i\
import Foundation
' $O/LabRNG.swift
rm -f $O/lab_mac
# The lab puts several balls on the table at once (BALLS=3): its copy of the scene has add(at:) open to it.
sed 's/private func add(at p: CGPoint) -> McBall/func add(at p: CGPoint) -> McBall/' $G/Midnight/McScene.swift > $O/McScene.swift
xcrun swiftc -O -wmo -D DEBUG -swift-version 5 -default-isolation MainActor -target arm64-apple-ios27.0-macabi -sdk $SDK -Fsystem $SDK/System/iOSSupport/System/Library/Frameworks -I $SDK/System/iOSSupport/usr/lib/swift -L $SDK/System/iOSSupport/usr/lib/swift \
  -o $O/lab_mac $T/main.swift $T/McLab.swift $T/../mc_mac/stubs.swift $O/LabRNG.swift $L/{ShotLab,LabLayout,LabStop}.swift $G/Midnight/Mc{Layout,Tune,Ball,Flipper,Slingshot,Game,Lights,Renderer}.swift $O/McScene.swift $L/{KitSound,SoundFile,LabGamepad,Nudge,LabOverrides,GameSettings,InlaneGovernor,LessFlashing,Haptics,ArtDimming,BallHighlight}.swift > $O/build.log 2>&1 || true
grep -E "error:|Undefined|ld:" $O/build.log | sort -u | head -40 || true
ls -la $O/lab_mac
[ -x $O/lab_mac ]
