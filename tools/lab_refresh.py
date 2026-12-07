#!/usr/bin/env python3
"""Pinball Lab · one-command calibration refresh (macOS, Simulator).
Runs Shot Lab sweeps (cradle, inlane, pass) and the Play Lab plunge sweep for a table,
then regenerates PlayLabWindows.swift and PlayLabReturns.swift.

    tools/lab_refresh.py chomp
    tools/lab_refresh.py chomp --only cradle,inlane,pass
    tools/lab_refresh.py chomp --skip-build

Environment: FAST (default 8), HZ (default 120), SEED (default 12345), DEVICE, DERIVED.
"""
import argparse
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ALL_STEPS = ("cradle", "inlane", "pass", "plunge")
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
    ap.add_argument("--only", default=",".join(ALL_STEPS), help="comma-separated steps: cradle,inlane,pass,plunge")
    ap.add_argument("--skip-build", action="store_true", help="skip Xcode build on the first step too")
    ap.add_argument("--gui", action="store_true", help="render Metal frames instead of HEADLESS=1")
    ap.add_argument("--dry-run", action="store_true", help="preview PlayLabWindows.swift diff without writing")
    ap.add_argument("--min-trials", type=int, default=3, help="minimum trials per window for shotlab_windows.py")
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

    print("▶ Updating PlayLabWindows.swift (scoped to " + ",".join(tables) + " · " + ",".join(steps) + ")", flush=True)
    win_cmd = [
        sys.executable, "tools/shotlab_windows.py", "--swift",
        "--table", ",".join(tables),
        "--only", ",".join(steps),
        "--min-trials", str(args.min_trials),
    ]
    if args.dry_run:
        win_cmd.append("--dry-run")
    run(win_cmd, env)

    if not args.dry_run:
        print("▶ Regenerating PlayLabReturns.swift", flush=True)
        run([sys.executable, "tools/playlab_returns.py"], env)

    print("▶ Calibration refresh complete.")


if __name__ == "__main__":
    main()
