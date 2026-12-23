#!/bin/bash
# Builds tools/lab_fixed_physics.cpp (when it has changed) into a build folder and prints the library's path. Used by
# playlab_run.sh and lab_replay_game.py, which load it into the lab's process.
#   tools/lab_fixed_physics.sh build/playlab
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=${1:?build folder}
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT";; esac
FIXED="$OUT/lab_fixed_physics.dylib"
if [ ! -f "$FIXED" ] || [ tools/lab_fixed_physics.cpp -nt "$FIXED" ]; then
  xcrun --sdk iphonesimulator clang++ -std=c++17 -O2 -dynamiclib -target "$(uname -m)-apple-ios17.0-simulator" \
    -isysroot "$(xcrun --sdk iphonesimulator --show-sdk-path)" tools/lab_fixed_physics.cpp -o "$FIXED.$$"
  codesign -f -s - "$FIXED.$$" 2>/dev/null
  mv "$FIXED.$$" "$FIXED"
fi
echo "$FIXED"
