#!/bin/bash
# Runs the lab app on the Mac:  tools/play_mac/run.sh <work dir> <most seconds> <launch arguments…>   (LAB_HOME: whose Documents it writes to)
LOAD=$(cd "$(dirname "$0")/.." && pwd)/lab_load.py
D=$(cd "$1" && pwd); S=$2; shift 2
SIMULATOR_HOST_HOME=${LAB_HOME:-$HOME} SIMULATOR_DEVICE_NAME="none, on the Mac" SWIFT_DETERMINISTIC_HASHING=1 LAB_INSERT="$D/lab_fixed_physics.dylib" LAB_SECONDS="$S" \
  exec python3 "$LOAD" run "$D/dd/Build/Products/Debug-maccatalyst/GreyInvasionPinball.app/Contents/MacOS/GreyInvasionPinball" "$@"
