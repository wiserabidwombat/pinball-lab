#!/usr/bin/env python3
"""Pinball Lab · where the ball comes back after an aimed flip. Reads Play Lab reports (the aimed-flip tracks and the
game replays of the advanced and expert robots) and, for every cradle shot of the two lower flippers, counts where
the ball next came down: the same flipper, the OTHER flipper, or the drain. Prints the table and writes
GreyInvasionPinball/PlayLabReturns.swift, which the robots use to get a ball across when the lit shot belongs to the
other flipper ("feeder" shots).

    tools/playlab_returns.py                      # every report since 2026-11-23T11 (the robots stopped passing then)
    tools/playlab_returns.py --since 2026-12-01   # only newer reports
    tools/playlab_returns.py --table Monsoon      # this table's rows only; the others stay as they are (repeatable)
    tools/playlab_returns.py --print              # the table only; don't write the Swift file

Run it again after a table's layout or a robot change, then rebuild. Reports made with -override are left out.
"""
import argparse, bisect, collections, glob, json, os, re, statistics
import lab_reports

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "GreyInvasionPinball", "PlayLabReturns.swift")


def frames(replay):
    out = []
    for f in replay.split(";"):
        p = f.split(",")
        out.append((float(p[0]), [(float(p[i]), float(p[i + 1]), int(p[i + 2])) for i in range(2, len(p) - 2, 3)]))
    return out


def collect(since):
    res = collections.defaultdict(lambda: collections.defaultdict(collections.Counter))   # table → (flipper, shot) → outcome
    times = collections.defaultdict(list)
    for f in lab_reports.find(os.path.join(ROOT, "ShotLab", "playlab-*.json")):
        try:
            d = lab_reports.load(f)
        except Exception:
            continue
        if str(d.get("date", "")) < since or (d.get("build") or {}).get("overrides") or not d.get("flippers"):
            continue
        low = [x for x in d["flippers"] if x["name"] in ("left", "right")]   # Cthulhu / Monsoon have a third, upper one
        if len(low) != 2:
            continue
        py = min(x["pivot"][1] for x in low)
        cx = sum(x["pivot"][0] for x in low) / 2
        names = {x["name"] for x in low}
        for g in d.get("games", []):
            if not g.get("replay") or g.get("skill") not in ("advanced", "expert"):
                continue
            fr = frames(g["replay"])
            ts = [x[0] for x in fr]
            for tr in g.get("tracks", []):
                if tr["flipper"] not in names:
                    continue
                key = (tr["flipper"], tr["target"])
                out = "none"
                # `at` is rounded to the second: start looking 0.8 s on, and count an arrival only 1.6 s on (the ball
                # has left the flipper by then). One ball only: with two in play nobody knows which came back.
                for t, balls in fr[bisect.bisect_left(ts, tr["at"] + 0.8):][:250]:
                    if not balls:
                        out = "drain"; break
                    if len(balls) > 1:
                        out = "multi"; break
                    x, y, upper = balls[0]
                    if not upper and y < py - 45:
                        out = "drain"; break
                    if not upper and y < py + 45 and abs(x - cx) < 230 and t > tr["at"] + 1.6:
                        side = min(low, key=lambda fl: abs(fl["pivot"][0] - x))["name"]
                        out = "same" if side == tr["flipper"] else "other"
                        times[(d["table"],) + key].append(t - tr["at"])
                        break
                res[d["table"]][key][out] += 1
    return res, times


def existing():
    """The rows in PlayLabReturns.swift now: {table: {flipper: {shot: (other, drain, n)}}}."""
    out = {}
    table = fl = None
    for line in open(OUT):
        if m := re.match(r'        "([^"]+)": \[', line):
            table = m.group(1)
        elif m := re.match(r'            "([^"]+)": \[', line):
            fl = m.group(1)
        elif m := re.match(r'                "([^"]+)": PlayReturn\(other: ([\d.]+), drain: ([\d.]+), n: (\d+)\)', line):
            out.setdefault(table, {}).setdefault(fl, {})[m.group(1)] = (float(m.group(2)), float(m.group(3)), int(m.group(4)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--since", default="2026-11-23T11")
    ap.add_argument("--print", action="store_true", dest="only_print")
    ap.add_argument("--table", action="append", help="update only this table (its display name)")
    a = ap.parse_args()
    res, times = collect(a.since)
    rows = collections.defaultdict(dict)
    if a.table:
        rows.update((t, r) for t, r in existing().items() if t not in a.table)
    for table in sorted(res):
        if a.table and table not in a.table:
            continue
        print("==", table)
        for (fl, shot) in sorted(res[table]):
            c = res[table][(fl, shot)]
            n = c["same"] + c["other"] + c["drain"] + c["none"]
            if n < 8:
                continue
            other, drain = c["other"] / n, c["drain"] / n
            tm = times[(table, fl, shot)]
            print(f"  {fl:6}{shot:13} n {n:4}   other flipper {100 * other:3.0f}%   same {100 * c['same'] / n:3.0f}%   "
                  f"drain {100 * drain:3.0f}%   back in {statistics.median(tm) if tm else 0:.1f} s")
            rows[table].setdefault(fl, {})[shot] = (round(other, 2), round(drain, 2), n)
    if a.only_print:
        return
    L = ["// GENERATED by tools/playlab_returns.py — do not edit by hand; run the tool again.",
         f"// Reports since {a.since}. Per table, lower flipper and cradle shot: how often the ball next came down on the",
         "// OTHER flipper, how often it drained first, and how many aimed flips that is from.",
         "#if DEBUG", "import Foundation", "",
         "nonisolated struct PlayReturn {", "    let other: Double", "    let drain: Double", "    let n: Int", "}", "",
         "nonisolated enum PlayLabReturns {",
         "    static let tables: [String: [String: [String: PlayReturn]]] = ["]
    for table in sorted(rows):
        L.append(f'        "{table}": [')
        for fl in sorted(rows[table]):
            L.append(f'            "{fl}": [')
            for shot, (o, dr, n) in sorted(rows[table][fl].items()):
                L.append(f'                "{shot}": PlayReturn(other: {o}, drain: {dr}, n: {n}),')
            L.append("            ],")
        L.append("        ],")
    L += ["    ]", "}", "#endif", ""]
    open(OUT, "w").write("\n".join(L))
    print("wrote", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
