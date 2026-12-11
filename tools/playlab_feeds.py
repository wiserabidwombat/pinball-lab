#!/usr/bin/env python3
"""Pinball Lab · where a skill's drains come from, by how it plays the ball off the lower flippers (2026-12-11, the
Lamplight cradle-drain study). Reads Play Lab reports (their 0.1 s replays) for one skill and prints, per report:

  - drains per minute, seconds per ball, and the share of ball time spent in the loft / upper / lower playfield;
  - drains per minute of non-loft time (is the lower playfield itself more dangerous, or is the ball just there more?);
  - every launch off a lower flipper with one ball in play, split by flipper and by CRADLE (the ball sat still on a
    held flipper within the 1 s before) vs MOVING (a live or blind flip on a rolling ball, mostly inlane feeds), and
    where the ball went in the next 5 s: the loft, the upper playfield and back down, or drained;
  - the robot's feed decisions per flipper (feedSights: raise = cradle, live = aimed live flip, blind = mid-face flip).

    python3 tools/playlab_feeds.py base=ShotLab/playlab-the-lamplight-A.json cradle1=ShotLab/playlab-the-lamplight-B.json
    python3 tools/playlab_feeds.py ShotLab/playlab-....json --skill advanced --loft-y 880 --drain-y 150

The loft / drain heights default to The Lamplight's (loft above y 880, drained below y 150).
"""
import argparse, collections, json, math


def frames(replay):
    out = []
    for fr in (replay or "").split(";"):
        q = fr.split(",")
        if len(q) < 5:
            continue
        out.append((float(q[0]), int(q[1]), [(float(q[i]), float(q[i + 1])) for i in range(2, len(q) - 2, 3)]))
    return out


def launches(fr, loft_y, drain_y, mid_x):
    """Yields (side, kind, outcome) for each launch off a lower flipper with one ball in play."""
    k = 10
    while k < len(fr) - 2:
        balls, nxt = fr[k][2], fr[k + 1][2]
        if len(balls) != 1 or len(nxt) != 1:
            k += 1
            continue
        (x, y), (_, y2) = balls[0], nxt[0]
        if not (y < 300 and 150 < x < 420 and y2 - y > 40):
            k += 1
            continue
        hist = [fr[j][2][0] if len(fr[j][2]) == 1 else None for j in range(k - 10, k)]
        still = any(all(hist[i] is not None and hist[i + m] is not None
                        and math.hypot(hist[i + m][0] - hist[i][0], hist[i + m][1] - hist[i][1]) < 2
                        for m in range(1, 4)) for i in range(len(hist) - 3))
        out = "low"
        for j in range(k + 1, min(len(fr), k + 51)):
            bb = fr[j][2]
            if len(bb) != 1:
                out = "multi"
                break
            if bb[0][1] < drain_y:
                out = "drain"
                break
            if bb[0][1] > loft_y:
                out = "loft"
                break
        if out == "low" and any(len(fr[j][2]) == 1 and fr[j][2][0][1] > 400 for j in range(k + 1, min(len(fr), k + 51))):
            out = "upper"
        yield ("L" if x < mid_x else "R", "cradle" if still else "moving", out)
        k += 8


def study(label, path, a):
    d = json.load(open(path))
    games = [g for g in d["games"] if g["skill"] == a.skill]
    if not games:
        print(f"== {label}: no {a.skill} games")
        return
    secs = sum(g["seconds"] for g in games)
    balls = sum(g["ballsPlayed"] for g in games)
    drains = sum(len(g["drains"]) for g in games)
    region = collections.Counter()
    res = collections.defaultdict(collections.Counter)
    feeds = collections.Counter()
    for g in games:
        fr = frames(g.get("replay"))
        for _, _, bb in fr:
            if bb:
                y = max(b[1] for b in bb)
                region["loft" if y > a.loft_y else "upper" if y > 400 else "lower"] += 1
        for side, kind, out in launches(fr, a.loft_y, a.drain_y, a.mid_x):
            res[(side, kind)][out] += 1
        for s in g.get("feedSights", []):
            feeds[("L" if s[5] == 0 else "R", {0: "raise", 1: "hot", 2: "live", 3: "blind"}[int(s[2])])] += 1
    tot = sum(region.values()) or 1
    nonloft_min = (region["upper"] + region["lower"]) * 0.1 / 60
    print(f"== {label}: {len(games)} {a.skill} games · overrides {d['build'].get('overrides')}")
    print(f"   drains {drains / (secs / 60):.2f}/min · {secs / max(balls, 1):.0f} s/ball · ball time loft "
          f"{100 * region['loft'] / tot:.0f}% / upper {100 * region['upper'] / tot:.0f}% / lower "
          f"{100 * region['lower'] / tot:.0f}% · drains per non-loft minute {drains / max(nonloft_min, 1e-9):.2f}")
    for key in sorted(res):
        c = res[key]
        n = sum(c.values())
        print(f"   {key[0]} {key[1]:6} launches {n:5}   loft {100 * c['loft'] / n:4.0f}%   upper→down "
              f"{100 * c['upper'] / n:4.0f}%   drained ≤5 s {100 * c['drain'] / n:4.1f}%")
    print("   feed decisions:", ", ".join(f"{s} {k} {v}" for (s, k), v in sorted(feeds.items())))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("reports", nargs="+", help="[label=]path to a playlab-*.json")
    p.add_argument("--skill", default="expert")
    p.add_argument("--loft-y", type=float, default=880)
    p.add_argument("--drain-y", type=float, default=150)
    p.add_argument("--mid-x", type=float, default=284, help="x splitting the left and right flipper (centre post)")
    a = p.parse_args()
    for r in a.reports:
        label, _, path = r.rpartition("=")
        study(label or path.rsplit("/", 1)[-1], path, a)


if __name__ == "__main__":
    main()
