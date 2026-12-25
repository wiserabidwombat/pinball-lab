#!/bin/bash
# Pinball Lab · Shot Lab runner (macOS). Builds the app for the iOS Simulator, launches it with `-shotlab <table>` so the
# Shot Lab sweep runs unattended (every flip delay from each flipper, 120 Hz and 60 Hz passes), waits for it to quit,
# then prints the timing windows. Run from the project root in Terminal:
#
#   tools/shotlab_run.sh lamplight                        # the whole sweep (~40 min)
#   tools/shotlab_run.sh lamplight booksdown left,right   # bookshelf down (measures the fireplace), two flippers (~25 min)
#   SKIP_BUILD=1 tools/shotlab_run.sh lamplight           # reuse the last build
#   tools/shotlab_run.sh cthulhu "" "" inlane             # plan 2 round 15: start from the inlane (or: drop); or START=inlane
#   tools/shotlab_run.sh chomp "" "" layout               # only print the table's layout fingerprint (LAYOUT HASH …), a few seconds
#   tools/shotlab_leaks.py chomp                          # the wall-leak test (it runs this script with START=walls, then leak)
#   tools/shotlab_run.sh chomp "" "" scatter              # the stuck-ball finder: random drops all over (DROPS=150 per pass)
#
# Tables: lamplight, cthulhu, monsoon, greyinvasion. Scenarios (2nd argument): lamplight booksdown, catmantel,
# catkettle · cthulhu cthulhuup,
# sigilsdown, ritual ·
# monsoon devilraging · greyinvasion bankdown (plan 2 round 16). Results go to ShotLab/.
set -euo pipefail
TABLE=${1:?table (lamplight)}
SCENARIO=${2:-}
FLIPPERS=${3:-}
START=${4:-${START:-}}
DEVICE=${DEVICE:-iPhone 18 Pro Max}
BUNDLE=com.aarontilley.pinballlab
PROJECT=GreyInvasionPinball.xcodeproj
SCHEME=GreyInvasionPinball
cd "$(dirname "$0")/.."
DERIVED=${DERIVED:-build/playlab}   # another session's builds can live elsewhere: DERIVED=build/playlab-lab

echo "▶ Simulator: $DEVICE"
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys; d=json.load(sys.stdin)
for devs in d['devices'].values():
    for x in devs:
        if x['name']=='$DEVICE': print(x['udid']); sys.exit()
print('')")
[ -n "$UDID" ] || { echo "No simulator named '$DEVICE' (set DEVICE=...)"; xcrun simctl list devices available | grep iPhone; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b 2>/dev/null || true
if [ "${HEADLESS:-0}" != "1" ]; then
  open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$UDID" || true
fi

if [ -z "${SKIP_BUILD:-}" ]; then
  echo "▶ Building (Debug, simulator)…"
  mkdir -p "$DERIVED"
  BUILD_ID=$(tools/lab_build_id.sh describe)
  if ! xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug -sdk iphonesimulator \
      -destination "id=$UDID" -derivedDataPath "$DERIVED" \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > "$DERIVED/build.log" 2>&1; then
    grep -E "error:|BUILD FAILED" "$DERIVED/build.log" | head -20
    echo "Build failed (full log: $DERIVED/build.log)"; exit 1
  fi
  grep -E "warning:" "$DERIVED/build.log" | grep -v "appintentsmetadataprocessor" | head -10 || true
  echo "▶ Build OK"
fi
APP=$(find "$DERIVED/Build/Products" -name "*.app" -path "*iphonesimulator*" | head -1)
[ -n "$APP" ] || { echo "No .app built under $DERIVED"; exit 1; }
# The app carries its own build id, so a playlab_run.sh SKIP_BUILD=1 after this build names the right commit.
if [ -z "${SKIP_BUILD:-}" ]; then tools/lab_build_id.sh write "$APP" "$BUILD_ID"; fi
BUILD_ID=$(tools/lab_build_id.sh read "$APP")
echo "▶ Build id: $BUILD_ID"

echo "▶ Installing $APP"
xcrun simctl install "$UDID" "$APP"
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
sleep 1

ARGS=(-shotlab "$TABLE" -playlab-build "$BUILD_ID")   # the sweep names the commit it measured
[ -n "$SCENARIO" ] && ARGS+=(-shotlab-scenario "$SCENARIO")
[ -n "$FLIPPERS" ] && ARGS+=(-shotlab-flippers "$FLIPPERS")
[ -n "$START" ] && ARGS+=(-shotlab-start "$START")
[ -n "${DROPS:-}" ] && ARGS+=(-shotlab-drops "$DROPS")
[ -n "${PATHS:-}" ] && ARGS+=(-shotlab-paths "$PATHS") && echo "▶ Drops along: $PATHS"   # scatter: "x,y,vx,vy;…" instead of all over
[ -n "${SHOTS:-}" ] && ARGS+=(-shotlab-shots "$SHOTS")   # leak: the file of shots (tools/shotlab_leaks.py writes it)
# 2026-11-21: 120 Hz only by default; HZ=60 or HZ=both for the old 60 Hz pass.
[ -n "${HZ:-}" ] && ARGS+=(-shotlab-hz "$HZ")
# Plan 2 round 18: OVERRIDE="Mon.ragingPush=2000,Mon.calmBend=0.0009" — what-if tunables (GreyInvasionPinball/LabOverrides.swift).
[ -n "${OVERRIDE:-}" ] && ARGS+=(-override "$OVERRIDE") && echo "▶ Overrides: $OVERRIDE"
# Lab fast-forward: FAST=8 → 8 fixed 1/120 s updates per drawn frame; HEADLESS=1 → zero-render tight stepping.
[ -n "${FAST:-}" ] && ARGS+=(-lab-fast "$FAST") && echo "▶ Fast-forward: $FAST steps per frame"
[ "${HEADLESS:-0}" = "1" ] && ARGS+=(-lab-headless 1) && echo "▶ Headless: zero-render stepping"
# Deterministic seed: SEED=42 → reproducible Shot Lab RNG (recorded in results.seed).
[ -n "${SEED:-}" ] && ARGS+=(-lab-seed "$SEED") && echo "▶ Seed: $SEED"
[ -n "${RULES_SCRIPT:-}" ] && ARGS+=(-ruleslab-script "$RULES_SCRIPT")
echo "▶ Launching the Shot Lab: ${ARGS[*]} (the app quits by itself when the results are saved)"
case "$TABLE" in
  greyinvasion) SLUG="grey-invasion";;
  cthulhu)      SLUG="cthulhu-rising";;
  lamplight)    SLUG="the-lamplight";;
  grandtour)    SLUG="grand-tour";;
  quest)        SLUG="quest---flipper";;
  *)            SLUG="$TABLE";;
esac
BEFORE=$(ls -t ShotLab/shotlab-${SLUG}-*.json 2>/dev/null | head -1 || true)
if [ "$SCENARIO" = "ruleslab" ]; then
  LOG=$(mktemp)
  trap 'rm -f "$LOG"' EXIT
  set +e
  xcrun simctl launch --console "$UDID" "$BUNDLE" "${ARGS[@]}" > "$LOG" 2>&1
  RC=$?
  if ! grep -q "^RULES DONE " "$LOG"; then
    echo "▶ Retrying launch (no RULES DONE, rc=$RC)…"
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    sleep 2
    xcrun simctl launch --console "$UDID" "$BUNDLE" "${ARGS[@]}" > "$LOG" 2>&1
    RC=$?
  fi
  set -e
  grep -E "SHOT LAB|RULES " "$LOG" || tail -20 "$LOG"
  exit "$RC"
fi

if [ "$START" = "layout" ]; then
  # 2026-12-24: the layout fingerprint alone (GreyInvasionPinball/LabLayout.swift): no sweep, nothing saved.
  for ATTEMPT in 1 2 3; do
    LINE=$(xcrun simctl launch --console "$UDID" "$BUNDLE" "${ARGS[@]}" 2>&1 | grep "^LAYOUT " || true)
    case "$LINE" in *"LAYOUT HASH "*) break;; esac
    sleep 2
  done
  case "$LINE" in *"LAYOUT HASH "*) ;; *) echo "The table printed no layout"; exit 1;; esac
  echo "$LINE"
  exit 0
fi

if [ "$START" = "walls" ]; then
  # Every fixed body's shape, to ShotLab/walls-<layout code>.json (tools/shotlab_leaks.py plans its shots from it).
  for ATTEMPT in 1 2 3; do
    LINE=$(xcrun simctl launch --console "$UDID" "$BUNDLE" "${ARGS[@]}" 2>&1 | grep "^SHOT LAB: walls saved to " || true)
    [ -n "$LINE" ] && break
    sleep 2
  done
  [ -n "$LINE" ] || { echo "The table wrote no walls"; exit 1; }
  echo "$LINE"
  exit 0
fi

LOG=$(mktemp)
trap 'rm -f "$LOG"' EXIT
AFTER=""
for ATTEMPT in 1 2; do
  set +e
  xcrun simctl launch --console "$UDID" "$BUNDLE" "${ARGS[@]}" > "$LOG" 2>&1
  RC=$?
  set -e
  grep -E "SHOT LAB|RULES " "$LOG" || true
  SAVED=$(sed -n 's/^SHOT LAB: saved .* to //p' "$LOG" | tail -1)
  if [ -n "$SAVED" ] && [ -f "$SAVED" ]; then
    AFTER="$SAVED"
    break
  fi
  CAND=$(ls -t ShotLab/shotlab-${SLUG}-*.json 2>/dev/null | head -1 || true)
  if [ -n "$CAND" ] && [ "$CAND" != "$BEFORE" ]; then
    AFTER="$CAND"
    break
  fi
  if [ "$ATTEMPT" = "1" ]; then
    echo "▶ Retrying launch (no results yet, rc=$RC)…"
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    sleep 2
  fi
done

if [ -n "$AFTER" ] && [ "$AFTER" != "$BEFORE" ]; then
  echo "▶ Results: $AFTER"
  case "$AFTER" in
    *-leak-*) ;;                                                # tools/shotlab_leaks.py started this and reads it
    *-scatter-*) python3 tools/shotlab_stuck.py "$AFTER" ;;     # the stuck-ball finder: its own report + map
    *) python3 tools/shotlab_windows.py "$AFTER" ;;
  esac
else
  echo "No new results in ShotLab/ (did the app quit early? check the Simulator)."
fi
