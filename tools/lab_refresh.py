#!/usr/bin/env python3
"""Pinball Lab · one-command calibration refresh (macOS, Simulator).
Runs Shot Lab sweeps (cradle, inlane, pass) and the Play Lab plunge sweep for a table,
then regenerates PlayLabWindows.swift and PlayLabReturns.swift.

    tools/lab_refresh.py chomp
    tools/lab_refresh.py chomp --only cradle,inlane,pass
    tools/lab_refresh.py chomp --skip-build

    tools/lab_refresh.py chomp --only feeds         # cradle or flip at inlane feeds, measured (not part of the default)

`feeds` plays FEED_GAMES games (default 40) each of FEED_SKILLS (default expert,advanced) with a coin toss for every feed,
and tools/playlab_feeds.py --policy writes the winners.

Environment: FAST (default 8), HZ (default 120), SEED (default 12345), DEVICE, DERIVED.
"""
import argparse
import lab_reports
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import playlab_feeds  # noqa: E402
import shotlab_windows  # noqa: E402
STEPS = ("cradle", "inlane", "pass", "plunge")
ALL_STEPS = STEPS + ("feeds",)
ALL_TABLES = ("greyinvasion", "lamplight", "cthulhu", "monsoon", "grandtour", "chomp", "neon", "quest")


def run(cmd, env):
    print("  $ " + " ".join(cmd), flush=True)
    rc = subprocess.call(cmd, cwd=ROOT, env=env)
    if rc != 0:
        print(f"Command failed with exit code {rc}: {' '.join(cmd)}", file=sys.stderr)
        sys.exit(rc)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("table", nargs="?", help="table name (e.g. chomp, quest, or 'all')")
    ap.add_argument("--all", action="store_true", help="refresh all 8 tables in one batch")
    ap.add_argument("--only", default=",".join(STEPS), help="comma-separated steps: cradle,inlane,pass,plunge,feeds")
    ap.add_argument("--skip-build", action="store_true", help="skip Xcode build on the first step too")
    ap.add_argument("--gui", action="store_true", help="render Metal frames instead of HEADLESS=1")
    ap.add_argument("--dry-run", action="store_true", help="preview PlayLabWindows.swift diff without writing")
    ap.add_argument("--min-trials", type=int, default=3, help="minimum trials per window for shotlab_windows.py")
    ap.add_argument("--add-new", action="store_true", help="also give the robots every new shot the sweep found (else they are only listed)")
    args = ap.parse_args()

    if args.all or args.table == "all":
        tables = list(ALL_TABLES)
    elif args.table:
        tables = [args.table]
    else:
        ap.error("table (e.g. chomp, quest) or --all")

    steps = [s.strip() for s in args.only.split(",") if s.strip()]
    unknown = set(steps) - set(ALL_STEPS)
    if unknown:
        ap.error(f"unknown step(s): {', '.join(sorted(unknown))}")

    env = dict(os.environ)
    env.setdefault("FAST", "8")
    env.setdefault("SEED", "12345")
    if "HEADLESS" not in env:
        env["HEADLESS"] = "0" if args.gui else "1"
    if args.skip_build:
        env["SKIP_BUILD"] = "1"

    hz = env.get("HZ", "120")

    for idx, table in enumerate(tables, 1):
        if len(tables) > 1:
            print(f"\n=== [{idx}/{len(tables)}] Refreshing {table} ===", flush=True)

        if "cradle" in steps:
            print("▶ Refresh 1/4: Shot Lab cradle sweep", flush=True)
            run(["tools/shotlab_run.sh", table], env)
            env["SKIP_BUILD"] = "1"

        if "inlane" in steps:
            print("▶ Refresh 2/4: Shot Lab inlane sweep", flush=True)
            run(["tools/shotlab_run.sh", table, "", "", "inlane"], env)
            env["SKIP_BUILD"] = "1"

        if "pass" in steps:
            print("▶ Refresh 3/4: Shot Lab pass sweep", flush=True)
            run(["tools/shotlab_run.sh", table, "", "", "pass"], env)
            env["SKIP_BUILD"] = "1"

        if "plunge" in steps:
            print("▶ Refresh 4/4: Play Lab plunge sweep", flush=True)
            run(["tools/playlab_run.sh", table, "plunge", hz], env)
            env["SKIP_BUILD"] = "1"

    sweeps = [s for s in steps if s != "feeds"]
    if sweeps:
        update_windows(tables, sweeps, args, env)
    if "feeds" in steps:
        if sweeps:
            env.pop("SKIP_BUILD", None)      # the feeds must be played with the timings just measured
        measure_feeds(tables, args, env, hz)
    print("▶ Calibration refresh complete.")


def measure_feeds(tables, args, env, hz):
    env = dict(env, OVERRIDE=",".join(f"{k}={v:g}" for k, v in playlab_feeds.COIN.items()))
    reports = []
    for table in tables:
        print(f"▶ Coin-toss games for {table}'s inlane feeds", flush=True)
        cmd = ["tools/playlab_run.sh", table, env.get("FEED_GAMES", "40"), hz, env.get("FEED_SKILLS", "expert,advanced")]
        print("  $ " + " ".join(cmd), flush=True)
        out = subprocess.run(cmd, cwd=ROOT, env=env, stdout=subprocess.PIPE, text=True)
        found = [l.split("▶ Report: ", 1)[1].strip() for l in out.stdout.splitlines() if l.startswith("▶ Report: ")]
        if out.returncode != 0 or not found:
            print(out.stdout[-2000:], file=sys.stderr)
            sys.exit(out.returncode or 1)
        env["SKIP_BUILD"] = "1"
        # 2026-12-24: a run that was cut short leaves a report too; 14 of 80 games once became Cthulhu's picks.
        want = int(cmd[2]) * len(cmd[4].split(","))
        played = len(lab_reports.load(found[-1])["games"])
        if played < want:
            sys.exit(f"Only {played} of {want} coin-toss games were played: no picks written")
        reports.append(found[-1])
    run([sys.executable, "tools/playlab_feeds.py", "--policy", *reports] + ([] if args.dry_run else ["--write"]), env)


def update_windows(tables, steps, args, env):
    print("▶ Updating PlayLabWindows.swift (scoped to " + ",".join(tables) + " · " + ",".join(steps) + ")", flush=True)
    win_cmd = [
        sys.executable, "tools/shotlab_windows.py", "--swift",
        "--table", ",".join(tables),
        "--only", ",".join(steps),
        "--min-trials", str(args.min_trials),
    ]
    if args.add_new:
        win_cmd.append("--add-new")
    if args.dry_run:
        win_cmd.append("--dry-run")
    run(win_cmd, env)

    if not args.dry_run:
        # 2026-12-24: this table's rows only. It used to rewrite every table's, so refreshing one changed the others' robots.
        print("▶ Regenerating PlayLabReturns.swift", flush=True)
        names = [n for t in tables for n in sorted(shotlab_windows.resolve_table_filter(t))]
        run([sys.executable, "tools/playlab_returns.py"] + [x for n in names for x in ("--table", n)], env)


if __name__ == "__main__":
    main()
