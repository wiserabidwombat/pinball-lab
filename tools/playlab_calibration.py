#!/usr/bin/env python3
"""Pinball Lab · are the robots calibrated?  The robots are the same on every table. They are tuned so that, at the MEDIAN
across the lab tables, each skill reaches the four completion milestones (hook / core loop / mini-wizard / final wizard)
at the target rates in playlab_report.DIGITAL_TARGETS. This prints the median across tables per skill, then every table's own
numbers — completion and time per ball — so a table that sits far from the others stands out as a table finding.

    tools/playlab_calibration.py                         # the newest report of each table in ShotLab/
    tools/playlab_calibration.py --since 2026-12-08      # only reports from that date on
    tools/playlab_calibration.py ShotLab/a.json b.json   # these reports

Rule of thumb: retune a robot only when its AVERAGE is outside a band; when one table is outside, look at the table.
Use reports with at least 12 games a skill (the newest report of a table may be a 2-game health check: pass files or
--min-games).
"""
import argparse, glob, json, os, statistics, sys
import lab_reports

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import playlab_report as R  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKILLS = ["beginner", "intermediate", "advanced", "expert"]


def pick(since, min_games):
    best = {}
    for f in sorted(lab_reports.find(os.path.join(ROOT, "ShotLab", "playlab-*.json")), key=os.path.getmtime):
        try:
            d = lab_reports.load(f)
        except Exception:
            continue
        if str(d.get("date", "")) < since or (d.get("build") or {}).get("overrides") or d.get("table") not in R.TABLE_MILESTONES:
            continue
        per = {}
        for g in d.get("games", []):
            per[g.get("skill")] = per.get(g.get("skill"), 0) + 1
        if not per or min(per.get(s, 0) for s in SKILLS if s in per) < min_games:
            continue
        best[d["table"]] = (f, d)          # newest wins
    return [v for _, v in sorted(best.items())]


def print_changes(runs):
    """What really changed per table since its accepted run, before the numbers."""
    import playlab_brief
    print("What changed since each table's accepted run (99% sure; score left out)")
    for f, d in sorted(runs, key=lambda r: r[1]["table"]):
        for line in playlab_brief.changes_text(d, f):
            print("  " + line)
    print()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("reports", nargs="*")
    ap.add_argument("--since", default="")
    ap.add_argument("--min-games", type=int, default=12, help="skip reports with fewer games per skill (default 12)")
    a = ap.parse_args()
    runs = [(f, lab_reports.load(f)) for f in a.reports] if a.reports else pick(a.since, a.min_games)
    if not runs:
        sys.exit("no reports (try --min-games 2, or pass report files)")
    table_rows = {}
    for f, d in runs:
        R.SKILLS[:] = list(SKILLS)
        rows, unknown = R.benchmark_rows(d)
        balls = {r["skill"]: r for r in R.analyze(d)["ball_rows"]}
        table_rows[d["table"]] = (rows, balls, unknown, os.path.basename(f))
    print_changes(runs)
    print("Robot calibration — median across " + str(len(table_rows)) + " tables (share of games reaching each milestone;"
          "\n  the median, so one table that is far too easy or too hard shows as that table's finding, not the robot's)")
    print(f"  {'skill':13}{'tables':>7}{'hook':>12}{'core':>12}{'miniWiz':>12}{'finalWiz':>12}   band")
    for sk in SKILLS:
        got = [r for rows, _, _, _ in table_rows.values() for r in rows if r["skill"] == sk]
        if not got:
            continue
        # A table with no such milestone (None) is left out of that column's median.
        cols = [[r["rates"][i] for r in got if r["rates"][i] is not None] for i in range(4)]
        avg = [statistics.median(c) if c else 0.0 for c in cols]
        t = R.DIGITAL_TARGETS[sk]
        v = [{"ok": "", "low": " low", "high": " high"}[R.band_verdict(avg[i], t[i])] for i in range(4)]
        print(f"  {sk:13}{len(got):>7}" + "".join(f"{f'{avg[i]:.0f}%' + v[i]:>12}" for i in range(4))
              + "   " + R.band_text(t))
    print("\nPer table (completion % hook/core/mini/final · median seconds per ball and its verdict)")
    for table, (rows, balls, unknown, name) in table_rows.items():
        print(f"  {table}  ·  {name}")
        for r in rows:
            b = balls.get(r["skill"])
            marks = "/".join(("–" if x is None else f"{x:.0f}") + ("" if v == "ok" else "↓" if v == "low" else "↑") for x, v in zip(r["rates"], r["verdicts"]))
            ball = f"{b['median']:.0f} s · {b['verdict']}" if b else "-"
            print(f"    {r['skill']:13} n{r['games']:<4} {marks:22} {ball}")
        if unknown:
            print("    ! milestone names with no objective on this table: " + ", ".join(unknown))


if __name__ == "__main__":
    main()
