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
#   tools/shotlab_run.sh kaijucut ruleslab                # Table 13's Rules Lab (RULES_SCRIPT=shield: one script)
#
# A Rules Lab run can't hang: it is ended after RULES_TIMEOUT seconds (default: 5 min, and for each script 1 min more, 3 at
# normal speed), or when nothing is printed for RULES_STALL seconds (300). It then prints RULES TIMEOUT and exits 124.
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

# scatter: first ask the table for its walls, then drop balls only where one can be (tools/shotlab_drops.py). ANYWHERE=1 drops
# them all over, as before 2026-12-28.
choose_drops() {
  [ -z "${PATHS:-}${SHOTS:-}${ANYWHERE:-}" ] || return 0
  local WALLS FILE
  WALLS=$(START= SCENARIO= DROPS= SHOTS= SKIP_BUILD=1 HEADLESS=1 tools/shotlab_run.sh "$TABLE" "$SCENARIO" "" walls | sed -n 's/^SHOT LAB: walls saved to //p' | tail -1)
  FILE=$(mktemp)
  if [ -n "$WALLS" ] && python3 tools/shotlab_drops.py "$WALLS" "${DROPS:-150}" --seed "${SEED:-$RANDOM}" --balls "${BALLS:-1}" --fastest "${FASTEST:-600}" --out "$FILE" && [ -s "$FILE" ]; then
    SHOTS=$FILE
  else
    echo "▶ Couldn't tell where a ball can be: dropping all over"
  fi
}

# Midnight Coaster runs straight on the Mac, no simulator (tools/lab_mac): seconds instead of minutes, one exact 1/120 s step
# at a time. Starts: cradle, inlane, pass, scatter, walls, leak, layout, rides (ramps, loops and lifts). AIMS=rides: only a ride
# ends a flip (what shotlab_rides.py wants). GAME=<folder> reads the table from another checkout.
if [ "$TABLE" = "midnight" ]; then
  MAC=${MAC_DERIVED:-build/lab_mac}
  if [ -z "${SKIP_BUILD:-}" ] || [ ! -x "$MAC/lab_mac" ]; then echo "▶ Building for the Mac…"; tools/lab_mac/build.sh "$MAC" || exit 1; fi
  ARGS=(-playlab-build "$(tools/lab_build_id.sh describe)" -lab-seed "${SEED:-7}" -shotlab-start "${START:-cradle}")
  [ -n "$FLIPPERS" ] && ARGS+=(-shotlab-flippers "$FLIPPERS")
  [ -n "${DROPS:-}" ] && ARGS+=(-shotlab-drops "$DROPS")
  [ -n "${PATHS:-}" ] && ARGS+=(-shotlab-paths "$PATHS")
  if [ "$START" = "scatter" ]; then choose_drops; fi
  [ -n "${FINE:-}" ] && ARGS+=(-shotlab-fine "$FINE")
[ -n "${BALLS:-}" ] && ARGS+=(-shotlab-balls "$BALLS")
[ -n "${ANYCRADLE:-}" ] && ARGS+=(-shotlab-anycradle YES)
  [ -n "${SHOTS:-}" ] && ARGS+=(-shotlab-shots "$SHOTS")
  [ -n "${OVERRIDE:-}" ] && ARGS+=(-override "$OVERRIDE")
  [ -n "${AIMS:-}" ] && ARGS+=(-lab-aims "$AIMS")
  OUT=$("$MAC/lab_mac" "${ARGS[@]}" 2>&1 | grep -E "^(LAYOUT|SHOT LAB|LAB:|cradle|[0-9]+ trials)" || true)
  echo "$OUT"
  SAVED=$(echo "$OUT" | sed -n 's/^SHOT LAB: saved .* to //p' | tail -1)
  case "$SAVED" in
    "") case "$OUT" in *"LAYOUT HASH"*|*"walls saved"*) ;; *) echo "The lab saved nothing"; exit 1;; esac;;
    *-leak-*|*-sling-*) ;;
    *-scatter-*) python3 tools/shotlab_stuck.py "$SAVED";;
    *-rides-*) python3 tools/shotlab_rides.py "$SAVED";;
    *) python3 tools/shotlab_windows.py "$SAVED";;
  esac
  exit 0
fi

# ON_MAC=1: the app built for the Mac itself (tools/play_mac), no simulator. Same steps, same results, and nothing to boot.
if [ -n "${ON_MAC:-}" ]; then
  PLAY_MAC=${PLAY_MAC:-build/play_mac}
  [ -n "${SKIP_BUILD:-}" ] && [ -f "$PLAY_MAC/build_id" ] || tools/play_mac/build.sh "$PLAY_MAC" || exit 1
  BUILD_ID="$(cat "$PLAY_MAC/build_id") · on the Mac"
  FAST=${FAST:-8} HEADLESS=1
  app() { tools/play_mac/run.sh "$PLAY_MAC" "${APP_SECONDS:-3600}" "$@"; }
  app_stop() { :; }
else
app() { xcrun simctl launch --console "$UDID" "$BUNDLE" "$@"; }
app_stop() { xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true; }
echo "▶ Simulator: $DEVICE"
UDID=$(python3 tools/lab_device.py "$DEVICE") || exit 1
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
app_stop
sleep 1
fi

ARGS=(-shotlab "$TABLE" -playlab-build "$BUILD_ID")   # the sweep names the commit it measured
if [ "$TABLE" = "kaijucut" ] && [ "$SCENARIO" = "ruleslab" ]; then   # its view starts its Rules Lab itself (KcTableView, -kcRules)
  # 2026-12-26: headless, a table opened with -playlab stands still until the Play Lab begins its first game, and Table 13
  # has no Play Lab: the run hung. -shotlab opens it too (259 checks, line for line the same as at normal speed).
  OPEN=-playlab
  if [ "${HEADLESS:-0}" = "1" ] || [ "${FAST:-0}" != "0" ]; then OPEN=-shotlab; fi
  ARGS=("$OPEN" kaijucut -playlab-build "$BUILD_ID" -kcRules "${RULES_SCRIPT:-all}")
  SCENARIO_ARG=
fi
[ -n "${SCENARIO_ARG-$SCENARIO}" ] && ARGS+=(-shotlab-scenario "$SCENARIO")
[ -n "$FLIPPERS" ] && ARGS+=(-shotlab-flippers "$FLIPPERS")
[ -n "$START" ] && ARGS+=(-shotlab-start "$START")
[ -n "${DROPS:-}" ] && ARGS+=(-shotlab-drops "$DROPS")
[ -n "${PATHS:-}" ] && ARGS+=(-shotlab-paths "$PATHS") && echo "▶ Drops along: $PATHS"   # scatter: "x,y,vx,vy;…" instead of all over
if [ "$START" = "scatter" ]; then choose_drops; fi
[ -n "${SHOTS:-}" ] && ARGS+=(-shotlab-shots "$SHOTS")   # leak: the file of shots (tools/shotlab_leaks.py writes it)
# 2026-11-21: 120 Hz only by default; HZ=60 or HZ=both for the old 60 Hz pass.
[ -n "${HZ:-}" ] && ARGS+=(-shotlab-hz "$HZ")
[ -n "${FINE:-}" ] && ARGS+=(-shotlab-fine "$FINE")
[ -n "${BALLS:-}" ] && ARGS+=(-shotlab-balls "$BALLS")
[ -n "${ANYCRADLE:-}" ] && ARGS+=(-shotlab-anycradle YES)   # sweep even if the held ball is still creeping
# Plan 2 round 18: OVERRIDE="Mon.ragingPush=2000,Mon.calmBend=0.0009" — what-if tunables (GreyInvasionPinball/LabOverrides.swift).
[ -n "${OVERRIDE:-}" ] && ARGS+=(-override "$OVERRIDE") && echo "▶ Overrides: $OVERRIDE"
# Lab fast-forward: FAST=8 → 8 fixed 1/120 s updates per drawn frame; HEADLESS=1 → zero-render tight stepping.
[ -n "${FAST:-}" ] && ARGS+=(-lab-fast "$FAST") && echo "▶ Fast-forward: $FAST steps per frame"
[ "${HEADLESS:-0}" = "1" ] && ARGS+=(-lab-headless 1) && echo "▶ Headless: zero-render stepping"
# FRAMES=60 (iPad) or 120 (iPhone): headless, but in uneven frames as on the device (some dropped; FRAME_SEED=2: other ones; FRAME_SPREAD=0.001: all but even).
# SCREEN=820x1180: the screen the table thinks it is on (tools/lab_speed.py).
[ -n "${FRAMES:-}" ] && ARGS+=(-lab-frames "$FRAMES" -lab-frame-seed "${FRAME_SEED:-1}" -lab-frame-spread "${FRAME_SPREAD:-0.3}") && echo "▶ Stepped as on a device: $FRAMES frames a second"
[ -n "${SCREEN:-}" ] && ARGS+=(-lab-size "$SCREEN") && echo "▶ Screen: $SCREEN"
# Deterministic seed: SEED=42 → reproducible Shot Lab RNG (recorded in results.seed).
[ -n "${SEED:-}" ] && ARGS+=(-lab-seed "$SEED") && echo "▶ Seed: $SEED"
[ -n "${RULES_SCRIPT:-}" ] && [ "$TABLE" != "kaijucut" ] && ARGS+=(-ruleslab-script "$RULES_SCRIPT")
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
  if [ -z "${RULES_TIMEOUT:-}" ]; then
    EACH=180; if [ "${HEADLESS:-0}" = "1" ] || [ "${FAST:-0}" != "0" ]; then EACH=60; fi
    COUNT=$(python3 -c "
import os, sys; sys.path.insert(0, 'tools'); import rules_doc as R
want = sys.argv[2]
if want.lower().startswith('mix'): print(2 * int((want.split(':') + ['', '', ''])[2] or 12)); sys.exit()
if want.strip().lower() != 'all': print(len([w for w in want.split(',') if w.strip()])); sys.exit()
path = R.rulesheet(sys.argv[1])
scene = R.parse_frontmatter(open(path, encoding='utf-8').read()).get('scene', '') if os.path.isfile(path) else ''
print(len(R.extract_swift_scripts(scene) or []) or 20)" "$TABLE" "${RULES_SCRIPT:-all}" 2>/dev/null || echo 20)
    RULES_TIMEOUT=$(( 300 + EACH * COUNT ))
  fi
  RULES_STALL=${RULES_STALL:-300}
  echo "▶ Ends after $RULES_TIMEOUT s, or $RULES_STALL s without a word"
  watched() {
    if [ -n "${ON_MAC:-}" ]; then APP_SECONDS=$RULES_TIMEOUT app "${ARGS[@]}" 2>&1 | grep --line-buffered "RULES \|SHOT LAB\|^LAB SPEED" | tee "$LOG"; return "${PIPESTATUS[0]}"; fi
    python3 tools/lab_watch.py --udid "$UDID" --bundle "$BUNDLE" --log "$LOG" --cap "$RULES_TIMEOUT" --stall "$RULES_STALL" -- "${ARGS[@]}"
  }
  set +e
  watched
  RC=$?
  # Again if it crashed, or if it never got as far as starting the scripts. Not if the scripts themselves ran out of time.
  if ! grep -q "^RULES DONE " "$LOG" && ! { [ "$RC" = "124" ] && grep -q "^RULES start " "$LOG"; }; then
    echo "▶ Retrying launch (no RULES DONE, rc=$RC)…"
    app_stop
    sleep 2
    watched
    RC=$?
  fi
  set -e
  grep -qE "SHOT LAB|RULES " "$LOG" || tail -20 "$LOG"     # its RULES lines were printed as they came (lab_watch.py)
  exit "$RC"
fi

if [ "$START" = "layout" ]; then
  # 2026-12-24: the layout fingerprint alone (GreyInvasionPinball/LabLayout.swift): no sweep, nothing saved.
  for ATTEMPT in 1 2 3; do
    LINE=$(app "${ARGS[@]}" 2>&1 | grep "^LAYOUT " || true)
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
    LINE=$(app "${ARGS[@]}" 2>&1 | grep "^SHOT LAB: walls saved to " || true)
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
  app "${ARGS[@]}" > "$LOG" 2>&1
  RC=$?
  set -e
  grep -E "SHOT LAB|RULES |^LAB SPEED" "$LOG" || true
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
    app_stop
    sleep 2
  fi
done

if [ -n "$AFTER" ] && [ "$AFTER" != "$BEFORE" ]; then
  echo "▶ Results: $AFTER"
  case "$AFTER" in
    *-leak-*|*-sling-*) ;;                                      # tools/slinglab.py, or tools/shotlab_leaks.py started this and reads it
    *-rides-*) python3 tools/shotlab_rides.py "$AFTER" ;;       # ramps, loops and lifts
    *-scatter-*) python3 tools/shotlab_stuck.py "$AFTER" ;;     # the stuck-ball finder: its own report + map
    *) python3 tools/shotlab_windows.py "$AFTER" ;;
  esac
else
  echo "No new results in ShotLab/ (did the app quit early? check the Simulator)."
fi
