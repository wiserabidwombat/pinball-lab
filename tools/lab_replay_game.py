#!/usr/bin/env python3
"""Play one game of a Play Lab report again, on its own: checked against the report, or shown in the Simulator.

  python3 tools/lab_replay_game.py ShotLab/playlab-cthulhu-rising-….json 7            # headless: is it the same game?
  python3 tools/lab_replay_game.py ShotLab/playlab-cthulhu-rising-….json 7 --show     # watch it at real speed
  python3 tools/lab_replay_game.py ShotLab/playlab-cthulhu-rising-….json 7 --show --from 95     # … from 95 s into the game
  python3 tools/lab_replay_game.py ShotLab/playlab-cthulhu-rising-….json              # list the games

Works for games of HEADLESS=1 SEED=… runs of tools/playlab_run.sh since 2026-12-23, on the build that played them (the last
one in build/playlab, or DERIVED=…). Nothing is written to ShotLab/. Exit code 0 = the same game: every flip, plunge, shot,
objective, banner and drain at the same time, and every ball at the same place and speed on every step.
"""
import argparse, glob, json, os, subprocess, sys, tempfile, time
import lab_reports

import playlab_replay_check as check

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUNDLE = "com.aarontilley.pinballlab"


def out(*cmd):
    return subprocess.run(cmd, cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()


def device(name):
    found = [d for ds in json.loads(out("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"].values()
             for d in ds if d["name"] == name]
    if not found:
        sys.exit(f"No Simulator named '{name}': pick one of the same model with --device")
    return found[0]


def game_line(g):
    ends = "balls gone" if g["endedBy"] == "gameOver" else "time"
    stuck = f", {len(g['incidents'])} incidents" if g["incidents"] else ""
    return f"game {g['number']:>3}  {g['skill']:<12} {g['score']:>14,}  {g['seconds']:>5.0f} s  {ends}{stuck}"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("report")
    ap.add_argument("game", nargs="?", type=int, help="the game's number in the report (1 = the first)")
    ap.add_argument("--show", action="store_true", help="draw it in the Simulator at real speed")
    ap.add_argument("--from", dest="start", type=float, default=0, metavar="S",
                    help="with --show: fast-forward to S seconds into the game")
    ap.add_argument("--device", help="Simulator to use (default: the one in the report)")
    a = ap.parse_args()
    if a.start and not a.show:
        ap.error("--from needs --show")

    report = lab_reports.load(a.report)
    build, games = report["build"], report["games"]
    alone = [g for g in games if g.get("ownLaunch")]
    if not alone or not build.get("arguments"):
        sys.exit("This report's games can't be replayed one at a time: it needs a HEADLESS=1 SEED=… run of a build from "
                 "2026-12-23 or later.")
    if a.game is None:
        print("\n".join(game_line(g) for g in alone))
        return
    game = next((g for g in alone if g["number"] == a.game), None)
    if not game:
        sys.exit(f"No game {a.game} in this report (it has {alone[0]['number']}–{alone[-1]['number']})")
    print(f"▶ {report['table']}, {game_line(game).strip()}")

    derived = os.path.join(ROOT, os.environ.get("DERIVED", "build/playlab"))
    apps = glob.glob(derived + "/Build/Products/*iphonesimulator/*.app")
    if not apps:
        sys.exit(f"No Simulator build in {derived} (BUILD_ONLY=1 tools/playlab_run.sh <table>, or DERIVED=…)")
    now = out("tools/lab_build_id.sh", "read", apps[0])
    if now != (build.get("id") or "").split(" · REUSED")[0]:
        print(f"  WARNING: another build, so the game may go differently\n    report: {build.get('id')}\n    now:    {now}")

    dev = device(a.device or build["device"].removeprefix("simulator "))
    udid, booted_here = dev["udid"], dev["state"] != "Booted"
    if booted_here:
        subprocess.run(["xcrun", "simctl", "boot", udid], capture_output=True)
    subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], capture_output=True)
    if a.show:
        # Xcode 27 shows Simulators in DeviceHub; before that it was Simulator.app.
        hub = os.path.join(os.path.dirname(out("xcode-select", "-p")), "Applications", "DeviceHub.app")
        subprocess.run(["open", hub] if os.path.isdir(hub) else
                       ["open", "-b", "com.apple.iphonesimulator", "--args", "-CurrentDeviceUDID", udid])
        print(f"  on “{dev['name']}” (in DeviceHub, pick it in the list if it isn't in front)")
    same = False
    try:
        out("xcrun", "simctl", "install", udid, apps[0])
        subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE], capture_output=True)
        args = list(build["arguments"])
        if a.show:
            i = args.index("-lab-headless")
            args[i:i + 2] = ["-lab-show", "1", "-lab-from", str(a.start)]
        env = dict(os.environ, SIMCTL_CHILD_SWIFT_DETERMINISTIC_HASHING="1",
                   SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=out("tools/lab_fixed_physics.sh", derived))
        with tempfile.TemporaryDirectory(prefix="lab-replay-") as tmp:
            t0 = time.time()
            into = os.path.join(tmp, "replay.json")
            log = subprocess.run(["xcrun", "simctl", "launch", "--console", udid, BUNDLE, *args, "-playlab-only", str(a.game),
                                  "-playlab-into", into, "-lab-folder", tmp], env=env, capture_output=True, text=True)
            if not os.path.exists(into):
                print("\n".join(l for l in log.stdout.splitlines() + log.stderr.splitlines() if "LAB:" in l or "rror" in l))
                sys.exit("The game left no record (closed early, or it crashed)")
            again = json.load(open(into))["games"][0]
        for i in again["incidents"]:
            print(f"  {i['kind']} at ({i['x']:.0f}, {i['y']:.0f}) from {i['time']:.0f} s")
        same = (game["eventHash"], game["stateHash"]) == (again["eventHash"], again["stateHash"])
        if same:
            print(f"✓ The same game: {game['events']} events and every ball step match ({time.time() - t0:.0f} s)")
        else:
            what = "same events, but the ball paths" if game["eventHash"] == again["eventHash"] else "the events"
            print(f"✗ NOT the same game: {what} differ; the balls part at {check.parted(game, again)}\n"
                  f"  report: {game['score']:,}, {game['events']} events; now: {again['score']:,}, {again['events']} events")
    finally:
        if booted_here and not a.show:      # a booted Simulator takes about 12 GB
            subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True)
    sys.exit(0 if same else 1)


if __name__ == "__main__":
    main()
