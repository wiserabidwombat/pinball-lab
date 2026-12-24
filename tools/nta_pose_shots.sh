#!/bin/zsh
# Table 10 (9 to Alive) T10 H1: How to Play captures. For each goal, launches the app on the Simulator with
# `-playlab alive -ntaPose <goal>` (the Rules Lab's tall column; a ball goes to the goal's floor, the room is set to show
# the goal, the HUD hides, a ball rests on the left flipper and the scene pauses), then screenshots it.
# Then: python3 tools/nta_howto_goals.py build/nta_poses GreyInvasionPinball/NineToAlive
# Usage: tools/nta_pose_shots.sh <simulator udid> map zombies cubicle server conference break copy hr mail cafeteria gym exec roof escape
U=$1; shift
cd ~/Documents/GreyInvasionPinball
mkdir -p build/nta_poses
for p in "$@"; do
  xcrun simctl terminate $U com.aarontilley.pinballlab 2>/dev/null
  (xcrun simctl launch --console-pty $U com.aarontilley.pinballlab -playlab alive -ntaPose $p > build/nta_poses/$p.log 2>&1 &)
  sleep 12
  xcrun simctl io $U screenshot build/nta_poses/$p.png >/dev/null 2>&1
  grep -a "NTAPOSE\|NLPOSE" build/nta_poses/$p.log | tr -d "\r"
done
xcrun simctl terminate $U com.aarontilley.pinballlab 2>/dev/null
