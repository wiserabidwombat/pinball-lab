#!/usr/bin/env python3
"""Pinball Lab · robot games on the Mac itself, many at once, no simulator. Same robots, same steps, same report.

    tools/playlab_mac.py monsoon                    # 60 games a skill, about a minute or two
    tools/playlab_mac.py quest --games 200 --skills advanced,expert
    tools/playlab_mac.py monsoon --only 61,62       # only these games

It builds the whole app for the Mac first (tools/play_mac/build.sh; SKIP_BUILD=1 for the last build), then starts one app a game,
JOBS at a time (2, never more: tools/lab_load.py), and stops starting them when the Mac gets too busy. The same seed on the same build plays the same games again. Whether they are also the simulator's
games, step for step: tools/playlab_replay_check.py <simulator report> <this report>.

Environment: SEED (random), CAP (seconds a game), OVERRIDE, EXTRA_ARGS, COMPRESS=1, PLAY_MAC (build/play_mac), JOBS, SHOTLAB (where the report goes).
"""
import argparse, concurrent.futures, glob, json, math, os, random, re, shutil, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_load  # noqa: E402
SKILLS = ("beginner", "intermediate", "advanced", "expert")

STOPPED = []                                     # why no more games are started


def play(app, fixed, args, n, home, cap):
    os.makedirs(os.path.join(home, "Documents/GreyInvasionPinball/ShotLab"))
    env = dict(os.environ, SIMULATOR_HOST_HOME=home, SIMULATOR_DEVICE_NAME="none, on the Mac", SWIFT_DETERMINISTIC_HASHING="1", DYLD_INSERT_LIBRARIES=fixed)
    for _ in range(3):
        with lab_load.turn():
          why = STOPPED[0] if STOPPED else lab_load.busy(900)
          if why:
              STOPPED.append(why)
              return n, None, None
          try:
            p = subprocess.run([app, *args, "-playlab-only", str(n)], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60 + cap / 4)
          except subprocess.TimeoutExpired:
            continue                             # it stood still: again
        of = re.search(r"LAB: game \d+ of (\d+)", p.stdout)
        got = glob.glob(os.path.join(home, "Documents/GreyInvasionPinball/ShotLab/playlab-*.json"))
        if got and of:
            d = json.load(open(got[0]))
            shutil.rmtree(home, ignore_errors=True)
            return n, int(of.group(1)), d
    return n, None, None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table")
    ap.add_argument("--games", type=int, default=60, help="a skill")
    ap.add_argument("--skills", default="")
    ap.add_argument("--only", default="", help="game numbers")
    a = ap.parse_args()
    env = os.environ
    work = os.path.abspath(env.get("PLAY_MAC") or os.path.join(ROOT, "build/play_mac"))
    if not env.get("SKIP_BUILD") and subprocess.run(["tools/play_mac/build.sh", work], cwd=ROOT).returncode:
        sys.exit("▶ The Mac build failed")
    app = os.path.join(work, "dd/Build/Products/Debug-maccatalyst/GreyInvasionPinball.app/Contents/MacOS/GreyInvasionPinball")
    if not os.path.isfile(app):
        sys.exit("▶ No Mac build: run it without SKIP_BUILD")
    seed, cap = env.get("SEED") or str(random.randrange(1, 2 ** 31)), float(env.get("CAP") or 1200)
    args = ["-playlab", a.table, "-playlab-games", str(a.games), "-playlab-hz", "120", "-playlab-build", open(os.path.join(work, "build_id")).read().strip() + " · on the Mac",
            "-lab-fast", "8", "-lab-headless", "1", "-lab-seed", seed]
    if a.skills:
        args += ["-playlab-skills", a.skills]
    if env.get("CAP"):
        args += ["-playlab-cap", env["CAP"]]
    if env.get("OVERRIDE"):
        args += ["-override", env["OVERRIDE"]]
    args += (env.get("EXTRA_ARGS") or "").split()
    jobs, t0 = max(1, min(lab_load.TURNS, int(env.get("JOBS") or lab_load.TURNS))), time.time()
    tmp = tempfile.mkdtemp(prefix="playmac-")
    fixed = os.path.join(work, "lab_fixed_physics.dylib")
    got, lost = {}, []
    try:
        numbers = [int(v) for v in a.only.split(",")] if a.only else None
        with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
            go = lambda n: play(app, fixed, args, n, os.path.join(tmp, str(n)), cap)
            if not numbers:
                n, of, d = go(1)                 # the first game says how many there are
                if STOPPED:
                    sys.exit("▶ Not started: " + STOPPED[0])
                if not d:
                    sys.exit("▶ The first game never finished")
                got[1], numbers = d, range(2, of + 1)
                print(f"▶ {of} games, {jobs} at a time (seed {seed})", flush=True)
            for n, _, d in pool.map(go, numbers):
                if d:
                    got[n] = d
                else:
                    lost.append(n)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    if STOPPED:
        sys.exit(f"▶ Stopped after {len(got)} games, nothing saved: {STOPPED[0]}")
    if not got:
        sys.exit("▶ No game finished")
    whole = got[min(got)]
    whole["games"] = [g for n in sorted(got) for g in got[n]["games"]]
    slug = "".join(c if c.isalnum() else "-" for c in whole["table"].split(" (")[0].lower())
    folder = env.get("SHOTLAB") or os.path.join(ROOT, "ShotLab")
    out = os.path.join(folder, f"playlab-{slug}-{whole['date'].replace(':', '-')}-mac.json")
    json.dump(whole, open(out, "w"), separators=(",", ":"))
    if env.get("COMPRESS") == "1":
        out = subprocess.run([sys.executable, "tools/lab_reports.py", "compress", out], cwd=ROOT, stdout=subprocess.PIPE, text=True).stdout.strip() or out
    table = sum(g["seconds"] for g in whole["games"])
    took = time.time() - t0
    print(f"▶ {len(whole['games'])} games, {table / 3600:.1f} h of play in {took / 60:.1f} min ({table / took:.0f} times real speed)" + (f"; never finished: {lost}" if lost else ""))
    print(f"▶ Report: {out}")


if __name__ == "__main__":
    main()
