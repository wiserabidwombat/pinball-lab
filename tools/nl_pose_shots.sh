#!/bin/zsh
# Table 08 (Neon Labyrinth) T8 M9: How to Play captures. For each room, launches the app on the Simulator with
# `-nlPose <Room>` (the test maze with that room in A1; the game starts, the HUD hides, a ball rests on the left flipper,
# the room poses and the scene pauses), then screenshots it. Then: python3 tools/nl_howto_goals.py build/nl_poses <out>
# Usage: tools/nl_pose_shots.sh <simulator udid> Vault Switchyard Lock Stream Toll Word Bumper Whack PowerRing Sentinel GravityWell Core
U=$1; shift
cd ~/Documents/GreyInvasionPinball
mkdir -p build/nl_poses
for p in "$@"; do
  xcrun simctl terminate $U com.aarontilley.pinballlab 2>/dev/null
  (xcrun simctl launch --console-pty $U com.aarontilley.pinballlab -playlab neon -nlPose $p > build/nl_poses/$p.log 2>&1 &)
  sleep 10
  xcrun simctl io $U screenshot build/nl_poses/$p.png >/dev/null 2>&1
  grep -a -m1 NLPOSE build/nl_poses/$p.log
done
xcrun simctl terminate $U com.aarontilley.pinballlab 2>/dev/null
