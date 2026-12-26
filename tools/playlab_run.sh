#!/bin/bash
# Pinball Lab · Play Lab runner (macOS). Builds the app for the iOS Simulator, launches it with `-playlab <table>` so the
# Play Lab runs unattended (robot players at four skills, 120 Hz and 60 Hz passes), waits for it to quit, then prints
# the report. Run from the project root in Terminal:
#
#   tools/playlab_run.sh lamplight                  # all skills, both passes, 2 games each (~1 h)
#   tools/playlab_run.sh lamplight 1 120            # 1 game per skill, 120 Hz only (~20 min)
#   tools/playlab_run.sh lamplight 2 both expert    # one skill
#   SKIP_BUILD=1 tools/playlab_run.sh lamplight     # reuse the last build
#   tools/playlab_run.sh monsoon plunge [hz]        # plan 2 round 7a: the plunge sweep (33 powers × 2 balls per pass)
#   BUILD_ONLY=1 tools/playlab_run.sh lamplight     # build (and write the build id), then stop — the sweep uses this
#   INTO=/full/path/ShotLab/playlab-….json SEED=… HEADLESS=1 … tools/playlab_run.sh …   # go on with a seeded run that was
#                                                   cut off (same settings, same build): the games it lacks are added to it
#   DEVICE="iPhone 18 Pro Max · lab 2" tools/playlab_run.sh …   # another Simulator device (the sweep's --parallel clones)
#
# Tables: lamplight, greyinvasion, cthulhu, monsoon, grandtour (as they adopt PlayLabHost). Reports go to ShotLab/.
set -euo pipefail
TABLE=${1:?table (lamplight, greyinvasion, cthulhu, monsoon, grandtour)}
GAMES=${2:-2}
HZ=${3:-120}     # 2026-11-21: 120 Hz by default (devices no longer step at 1/60 s); 60 or both on request
SKILLS=${4:-}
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
# 2026-10-29: a launch on a Simulator that is already up can stall for the whole budget (app up, "no drawables",
# the lab never starting); a launch on a freshly booted one hasn't yet. Headless mode doesn't use drawables.
if [ "${HEADLESS:-0}" != "1" ] && [ "${FRESH_BOOT:-1}" != "0" ]; then
  xcrun simctl shutdown "$UDID" 2>/dev/null || true
  sleep 5
fi
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b 2>/dev/null || true
if [ "${HEADLESS:-0}" != "1" ]; then
  # Simulator.app moves between Xcode versions: open it by bundle id.
  open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$UDID" || true
fi

if [ -z "${SKIP_BUILD:-}" ]; then
  echo "▶ Building (Debug, simulator)…"
  mkdir -p "$DERIVED"
  BUILD_ID=$(tools/lab_build_id.sh describe)   # before the build: what is being compiled, not what is there after it
  # No code signing for a simulator build (automatic signing otherwise fails at CodeSign); stop if it fails.
  if ! xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug -sdk iphonesimulator \
      -destination "id=$UDID" -derivedDataPath "$DERIVED" \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > "$DERIVED/build.log" 2>&1; then
    grep -E "error:|BUILD FAILED" "$DERIVED/build.log" | head -20
    echo "Build failed (full log: $DERIVED/build.log)"; exit 1
  fi
  grep -E "warning:" "$DERIVED/build.log" | grep -v "appintentsmetadataprocessor" | head -10 || true
  echo "▶ Build OK"
fi
APP=$(find "$DERIVED/Build/Products" -name "*.app" -path "*iphonesimulator*" 2>/dev/null | head -1)
[ -n "$APP" ] || { echo "No .app built under $DERIVED"; exit 1; }
# Every report names the commit of the app that played. The id travels inside the app (tools/lab_build_id.sh), so a
# SKIP_BUILD run can't pick up the id of an older build (2026-12-21: shotlab_run.sh built without writing one).
if [ -z "${SKIP_BUILD:-}" ]; then tools/lab_build_id.sh write "$APP" "$BUILD_ID"; fi
BUILD_ID=$(tools/lab_build_id.sh read "$APP")
if [ -n "${SKIP_BUILD:-}" ]; then
  HEAD_NOW=$(git rev-parse --short HEAD 2>/dev/null || echo nogit)
  case "$BUILD_ID" in "$HEAD_NOW"*) ;; *) BUILD_ID="$BUILD_ID · REUSED (HEAD now $HEAD_NOW)";; esac
fi
echo "▶ Build id: $BUILD_ID"
if [ -n "${BUILD_ONLY:-}" ]; then
  echo "▶ Build only — not launching"
  exit 0
fi
echo "▶ Installing $APP"
xcrun simctl install "$UDID" "$APP"
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true

if [ "$GAMES" = "plunge" ]; then
  GAMES=22   # 33 powers × 2 balls = 66 plunges = 22 three-ball games per pass (for the budget below)
  ARGS=(-playlab "$TABLE" -playlab-plunge 2 -playlab-hz "$HZ" -playlab-build "$BUILD_ID")
  CAP=${CAP:-240}
else
  ARGS=(-playlab "$TABLE" -playlab-games "$GAMES" -playlab-hz "$HZ" -playlab-build "$BUILD_ID")
fi
[ -n "$SKILLS" ] && ARGS+=(-playlab-skills "$SKILLS")
# Plan 2 round 18: OVERRIDE="Mon.ragingPush=2000" — what-if tunables (GreyInvasionPinball/LabOverrides.swift).
[ -n "${OVERRIDE:-}" ] && ARGS+=(-override "$OVERRIDE") && echo "▶ Overrides: $OVERRIDE"
# CAP=1800 → a game is closed after that many seconds of table time instead of 480 (until 2026-11-23 CAP only sized
# the runner's budget and never reached the app).
[ -n "${CAP:-}" ] && ARGS+=(-playlab-cap "$CAP") && echo "▶ Game cap: $CAP s"
# Lab fast-forward: FAST=8 → 8 fixed 1/120 s updates per drawn frame; HEADLESS=1 → zero-render tight stepping.
[ -n "${FAST:-}" ] && ARGS+=(-lab-fast "$FAST") && echo "▶ Fast-forward: $FAST steps per frame"
[ "${HEADLESS:-0}" = "1" ] && ARGS+=(-lab-headless 1) && echo "▶ Headless: zero-render stepping"
# The custom skill's profile: CUSTOM="base=advanced,sigma=0.013,catch=0.86" … custom (tools/playlab_calibrate.py prints it).
[ -n "${CUSTOM:-}" ] && ARGS+=(-playlab-custom "$CUSTOM") && echo "▶ Custom skill: $CUSTOM"
# Deterministic seed: SEED=42 → reproducible robot RNG (recorded in build.seed).
# 2026-12-22: with HEADLESS=1 too, the same seed on the same build plays the same games again, step for step
# (tools/playlab_replay_check.py compares two reports). That needs two things set up outside the app: Swift orders sets and
# dictionaries differently at every launch unless told not to, and SpriteKit's physics orders its contacts by memory
# address (tools/lab_fixed_physics.cpp).
# 2026-12-23: each game of such a run gets a launch of its own, all adding to one report, so any game can be played again
# without the ones before it (tools/lab_replay_game.py). REPLAY=0 leaves all of this out: one launch, not replayable. The
# plunge sweep always runs in one launch (its powers carry on from game to game).
ONE_BY_ONE=
if [ -n "${SEED:-}" ]; then
  ARGS+=(-lab-seed "$SEED") && echo "▶ Seed: $SEED"
  if [ "${HEADLESS:-0}" = "1" ] && [ "${REPLAY:-1}" != "0" ]; then
    FIXED=$(tools/lab_fixed_physics.sh "$DERIVED")
    export SIMCTL_CHILD_SWIFT_DETERMINISTIC_HASHING=1 SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$FIXED"
    if [ "${2:-}" != "plunge" ]; then ONE_BY_ONE=1; fi
    echo "▶ Replayable: same seed + same build = same games${ONE_BY_ONE:+; one game again: tools/lab_replay_game.py <report> <game>}"
  fi
fi
# 2026-12-10: EXTRA_ARGS="-tourStartAt saturn" — a table's own launch arguments, passed through as they are.
[ -n "${EXTRA_ARGS:-}" ] && ARGS+=($EXTRA_ARGS) && echo "▶ Extra launch arguments: $EXTRA_ARGS"
# Flight recorder: FLIGHT_DRAINS=1 → also dump 5-second 120 Hz micro-replays on drains (incidents always dump).
[ "${FLIGHT_DRAINS:-0}" = "1" ] && ARGS+=(-lab-flight-drains 1) && echo "▶ Flight recorder: dumping 5s replays on drains"
echo "▶ Launching the Play Lab: ${ARGS[*]} (the app quits by itself when the report is saved)"
# Round 5: this table's reports only (other tables may be playing on other devices at the same time), and only one
# written after this launch (a marker file's mtime).
case "$TABLE" in
  lamplight)    PAT="playlab-the-lamplight-*.json";;
  greyinvasion) PAT="playlab-grey-invasion-*.json";;
  cthulhu)      PAT="playlab-cthulhu-rising-*.json";;
  grandtour)    PAT="playlab-grand-tour-*.json";;    # was missing: every Grand Tour run ended "No new report"
  *)            PAT="playlab-$TABLE-*.json";;
esac
DEV_KEY=$(printf '%s' "$DEVICE" | tr -cs 'A-Za-z0-9_-' '_')
MARKER="$DERIVED/launch-$TABLE-$DEV_KEY.marker"
touch "$MARKER"
# Plan 2 round 4: the run gets a budget — the app's game cap (480 s unless CAP is set) × the games planned, plus 10 min
# for serves, saves and screenshots. A run that hasn't quit by then has stalled (a hung app, a wedged Simulator): the
# app is terminated, there is no report, and the runner exits 2 so a sweep can retry.
NSK=4; [ -n "$SKILLS" ] && NSK=$(echo "$SKILLS" | tr ',' '\n' | grep -c .)
NPASS=2; [ "$HZ" != "both" ] && NPASS=1
BUDGET=$(( 3 * (GAMES * NSK * NPASS * ${CAP:-480} + 600) ))
# 2026-10-29: slow runs are not stalls — the app saves the report after every game now, so the run is stopped only
# when nothing in ShotLab/ has been written for IDLE_MIN minutes (default 25), or at the hard cap above.
IDLE_MIN=${IDLE_MIN:-25}
echo "▶ Stops if nothing is written for $IDLE_MIN min (hard cap $(( BUDGET / 60 )) min); the report is saved after every game"
# --console attaches to the app's stdout and returns when it exits; watched from here so it can be cut short.
OUT="$DERIVED/launch-$TABLE-$DEV_KEY.out"
: > "$OUT"; rm -f "$OUT.report"
launch() { xcrun simctl launch --console "$UDID" "$BUNDLE" "${ARGS[@]}" "$@" | grep --line-buffered -E "LAB:|PLAY LAB" | tee -a "$OUT" || true; }
# 2026-12-25: twice a launch came up paused and never began its game, and the run ended there 25 min later.
# 2026-12-26: judged by processor time, not by what is printed (the app may hold its lines back until it quits, so a long
# game looked hung). A headless game uses about a whole core; the paused one used 5% of one. An app that used less than 15%
# over START_SEC seconds is ended, and the loop below tries that game again. An app that can't be found is left alone.
START_SEC=${START_SEC:-60}
app_cpu() {   # "<pid> <seconds of processor time>" of the app on this Simulator, or nothing
  local pid
  pid=$(pgrep -f "/Devices/$UDID/.*GreyInvasionPinball.app/GreyInvasionPinball" | head -1) || true
  [ -n "$pid" ] || return 0
  ps -o time= -p "$pid" | awk -v pid="$pid" '{ n = split($1, t, ":"); s = 0; for (i = 1; i <= n; i++) s = s * 60 + t[i]; print pid, s }' || true
}
watch_game() {
  local before="" now
  sleep $(( START_SEC < 5 ? 1 : 5 ))
  while :; do
    before=$(app_cpu)
    sleep "$START_SEC"
    now=$(app_cpu)
    if [ -n "$now" ] && [ "${before% *}" = "${now% *}" ] &&
       awk -v a="${before#* }" -v b="${now#* }" -v t="$START_SEC" 'BEGIN { exit !(b - a < 0.15 * t) }'; then
      touch "$OUT.hung"
      xcrun simctl terminate "$UDID" "$BUNDLE"
      return 0
    fi
  done
}
launch_game() {
  rm -f "$OUT.hung"
  watch_game >/dev/null 2>&1 &
  local timer=$!
  launch "$@"
  kill "$timer" 2>/dev/null || true
  wait "$timer" 2>/dev/null || true
}
# The report's path, from the app's own "LAB: saved …" line.
saved() { sed -n 's/^.*LAB: saved \(.*\.json\).*$/\1/p' "$OUT" | tail -1; }
one_by_one() {
  local n=1 of=1 into=()
  if [ -n "${INTO:-}" ]; then
    n=$(( $(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))['games']))" "$INTO") + 1 )); of=$n
    into=(-playlab-into "$INTO")
    echo "▶ Going on with $INTO from game $n"
  fi
  while [ "$n" -le "$of" ]; do
    : > "$OUT"
    launch_game -playlab-only "$n" ${into[@]+"${into[@]}"}
    # Once in a few hundred launches the Simulator doesn't start the app at all: try that game again.
    for _ in 1 2 3 4 5 6; do
      if [ -e "$OUT.hung" ] && [ -z "$(saved)" ]; then
        echo "▶ Game $n stood still — ended it, again"
      elif grep -q "LAB: game" "$OUT"; then
        break
      else
        echo "▶ Game $n didn't launch — again"
      fi
      sleep 3
      : > "$OUT"
      launch_game -playlab-only "$n" ${into[@]+"${into[@]}"}
    done
    [ -n "$(saved)" ] || { echo "▶ Game $n left no record — stopping (finished games are in the report)"; break; }
    saved > "$OUT.report"
    into=(-playlab-into "$(cat "$OUT.report")")
    of=$(sed -n 's/^.*LAB: game [0-9]* of \([0-9]*\).*$/\1/p' "$OUT" | tail -1)
    n=$((n + 1))
  done
}
( if [ -n "$ONE_BY_ONE" ]; then one_by_one; else launch; saved > "$OUT.report"; fi ) &
WATCH=$!
T_LAUNCH=$(date +%s)
STALLED=
while kill -0 "$WATCH" 2>/dev/null; do
  sleep 20
  ELAPSED=$(( $(date +%s) - T_LAUNCH ))
  IDLE=
  if [ "$ELAPSED" -gt $(( IDLE_MIN * 60 )) ] && [ -z "$(find ShotLab "$OUT" -newer "$MARKER" -mmin -"$IDLE_MIN" 2>/dev/null | head -1)" ]; then
    IDLE=1
  fi
  if [ -n "$IDLE" ] || [ "$ELAPSED" -gt "$BUDGET" ]; then
    if [ -n "$IDLE" ]; then
      echo "▶ STALLED: nothing written to ShotLab/ for $IDLE_MIN min — terminating it"
    else
      echo "▶ STOPPED: the hard cap of $(( BUDGET / 60 )) min — terminating it (finished games are in the report)"
    fi
    STALLED=1
    # 2026-12-10: before ending a stalled run, record what the app was doing (5 s of call stacks) — a game that stops
    # advancing leaves no report line and no flight dump, so this is the only evidence. Read the main thread's stack.
    if [ -n "$IDLE" ]; then
      APP_PID=$(pgrep -f "$UDID.*GreyInvasionPinball.app/GreyInvasionPinball" | head -1 || true)
      if [ -n "$APP_PID" ]; then
        STALL_FILE="ShotLab/stall-$TABLE-$(date -u +%Y-%m-%dT%H-%M-%SZ).txt"
        sample "$APP_PID" 5 -file "$STALL_FILE" >/dev/null 2>&1 && echo "▶ Stall sample: $STALL_FILE" || true
      fi
    fi
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    sleep 5
    kill "$WATCH" 2>/dev/null || true
    break
  fi
done
wait "$WATCH" 2>/dev/null || true

# 2026-11-22: another session may be playing the same table on another Simulator (its report matched too and was read
# instead of ours): of the new reports, take the one whose build names this device; else the first.
AFTER=$(find ShotLab -maxdepth 1 -name "$PAT" ! -name "*-sweep.json" -newer "$MARKER" 2>/dev/null | sort | python3 -c "
import json, sys
files = [l.strip() for l in sys.stdin if l.strip()]
def device(f):
    try: return (json.load(open(f)).get('build') or {}).get('device', '')
    except Exception: return ''
mine = [f for f in files if device(f) == 'simulator ' + sys.argv[1]]
print((mine or files or [''])[0])" "$DEVICE" || true)
# The app says which file it wrote; the search above is for a run that was cut off before it could. (The app always writes
# to the main checkout's ShotLab/, so a run from a git worktree found nothing.)
SAVED=$(cat "$OUT.report" 2>/dev/null || true)
[ -n "$SAVED" ] && [ -f "$SAVED" ] && AFTER=$SAVED
if [ -n "$AFTER" ]; then
  # COMPRESS=1 keeps the report as .json.gz (an eighth of the size; every tool here reads both). Off by default for now:
  # other sessions' own scripts still open the .json.
  if [ "${COMPRESS:-0}" = "1" ]; then
    AFTER=$(python3 tools/lab_reports.py compress "$AFTER" 2>/dev/null || echo "$AFTER")
  fi
  echo "▶ Report: $AFTER"
  STEM="${AFTER%.gz}"; STEM="${STEM%.json}"
  # Shots meant to be hard on this table (an expert rate under 15% is noted, not flagged).
  case "$TABLE" in lamplight) PRECISE="mail";; *) PRECISE="";; esac
  # HTML=0 leaves the page (20 MB) out. Later: python3 tools/playlab_report.py <report> --html --open
  if [ "${HTML:-1}" != "0" ]; then
    python3 tools/playlab_report.py "$AFTER" --summary --tracks "$STEM-tracks.svg" --html ${PRECISE:+--precise $PRECISE}
    echo "▶ Report page: $STEM.html (screenshots in $STEM/, tracks in $STEM-tracks.svg)"
    [ "${NO_OPEN:-0}" = "1" ] || open "$STEM.html" 2>/dev/null || true
  else
    python3 tools/playlab_report.py "$AFTER" --summary ${PRECISE:+--precise $PRECISE}
    echo "▶ For the page: python3 tools/playlab_report.py $AFTER --html --open"
  fi
else
  echo "No new report in ShotLab/ (${STALLED:+the run stalled and was terminated}${STALLED:-did the app quit early? check the Simulator})."
  exit 2
fi
