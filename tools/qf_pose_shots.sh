#!/bin/zsh
# Table 09 (Quest & Flipper) T9 M4 v1: How to Play captures. For each goal, launches the app on the Simulator with
# `-playlab quest -questPose <goal>` (the table opens, poses itself in the Top-Down camera and pauses), then screenshots it.
# Usage: tools/qf_pose_shots.sh <simulator udid> map bark trunk gate witch glade ghosts scoops
U=$1; shift
cd ~/Documents/GreyInvasionPinball
mkdir -p build/qf_poses
for p in "$@"; do
  xcrun simctl terminate $U com.aarontilley.pinballlab 2>/dev/null
  (xcrun simctl launch --console-pty $U com.aarontilley.pinballlab -playlab quest -questPose $p > build/qf_poses/$p.log 2>&1 &)
  sleep 9
  xcrun simctl io $U screenshot build/qf_poses/$p.png >/dev/null 2>&1
  grep -a -m1 QFPOSE build/qf_poses/$p.log
done
xcrun simctl terminate $U com.aarontilley.pinballlab 2>/dev/null
