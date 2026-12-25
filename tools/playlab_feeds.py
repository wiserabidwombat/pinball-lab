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

2026-12-24, --policy: cradle the feed or flip at it, measured. Reads runs in which the robots tossed a coin for every
feed they saw coming (`tools/lab_refresh.py <table> --only feeds` makes one), so the feeds they cradled and the feeds they
flipped at are otherwise alike, and compares how often the ball drained in the next --within seconds. Counted by the coin,
not by what became of it (a cradle that didn't work counts as a cradle), one ball in play only. A side wins when the 95%
interval of the difference (whole games resampled) leaves zero out and the same side is still ahead 10 s later (holding a
ball only puts its next danger off: on Cthulhu's right flipper the expert's cradles were ahead after 8 s and behind after 15);
otherwise the flipper keeps what it plays now.
--write puts the winners into PlayLabWindows.feedPolicy (played with `Lab.feedMeasured=1`).
It measures drains only. Before a pick becomes the default, play whole games with and without it: on Grey Invasion cradling
the left feeds cut the expert's drains by 22%, but it cleared wave 2 in 23 of 60 games instead of 49 and scored less than half.

    python3 tools/playlab_feeds.py --policy ShotLab/playlab-monsoon-A.json ShotLab/playlab-monsoon-B.json --write

The loft / drain heights default to The Lamplight's (loft above y 880, drained below y 150).
"""
import argparse, collections, json, math, random
import lab_reports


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
    d = lab_reports.load(path)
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


COIN = {"Lab.feedPolicy": 0, "Lab.feedCradleExpert": 0.55, "Lab.feedCradleAdvanced": 0.6, "Lab.feedCradleIntermediate": 1}
"""The coin toss: with each skill's own catch chance (0.95, 0.85, 0.4), about half the feeds seen coming are cradled."""


def feed_outcomes(report, within):
    """{(flipper, skill): [per game: [(cradled, drained within `within` s), …]]}"""
    out = collections.defaultdict(list)
    names = [f["name"] for f in report["flippers"]]
    for g in report["games"]:
        rows = collections.defaultdict(list)
        balls = {round(t, 1): len(bb) for t, _, bb in frames(g.get("replay"))}
        for s in g.get("feedSights", []):
            if len(s) < 8 or s[3] != 1 or s[7] != 1 or balls.get(round(s[6], 1)) != 1:
                continue
            drained = any(s[6] < d["at"] <= s[6] + within for d in g["drains"])
            if not drained and s[6] + within > g["seconds"]:
                continue                                  # the game was over before we could tell
            rows[names[int(s[5])]].append((s[4] == 1, drained))
        for fl in rows:
            out[(fl, g["skill"])].append(rows[fl])
    return out


def compare_arms(games, reps=2000):
    """(feeds cradled, share drained, feeds flipped, share drained, difference, low, high)"""
    def tally(gs):
        n, k = [0, 0], [0, 0]
        for g in gs:
            for cradled, drained in g:
                n[cradled] += 1
                k[cradled] += drained
        return n, k
    n, k = tally(games)
    if min(n) == 0:
        return None
    rng = random.Random(1)
    sums = [tally([g]) for g in games]
    diffs = []
    for _ in range(reps):
        a = [0, 0, 0, 0]
        for _ in sums:
            nn, kk = sums[rng.randrange(len(sums))]
            a[0] += nn[0]; a[1] += nn[1]; a[2] += kk[0]; a[3] += kk[1]
        if a[0] and a[1]:
            diffs.append(a[3] / a[1] - a[2] / a[0])
    diffs.sort()
    return (n[1], k[1] / n[1], n[0], k[0] / n[0], k[1] / n[1] - k[0] / n[0],
            diffs[int(0.025 * len(diffs))], diffs[int(0.975 * len(diffs)) - 1])


def policy(paths, a):
    by_table = collections.defaultdict(lambda: collections.defaultdict(list))
    later = collections.defaultdict(lambda: collections.defaultdict(list))
    last = {}
    for path in paths:
        d = lab_reports.load(path)
        over = d["build"].get("overrides") or {}
        if any(over.get(k) != v for k, v in COIN.items()):
            print(f"{path}: not a coin-toss run (overrides {over}) — skipped")
            continue
        for key, games in feed_outcomes(d, a.within).items():
            by_table[d["table"]][key] += games
        for key, games in feed_outcomes(d, a.within + 10).items():
            later[d["table"]][key] += games
        if d["table"] in last and last[d["table"]].get("layout") != d.get("layout"):
            raise SystemExit(f"{d['table']}: the reports were played on different layouts")
        last[d["table"]] = d
    picks = {}
    for table, cells in sorted(by_table.items()):
        print(f"\n== {table}: share of feeds that drained within {a.within:g} s, cradled against flipped at")
        for (fl, skill), games in sorted(cells.items()):
            r = compare_arms(games)
            if r is None:
                continue
            nc, dc, nf, df, diff, lo, hi = r
            pick = 1 if hi < 0 else 0 if lo > 0 else None
            then = compare_arms(later[table][(fl, skill)], reps=1) or [0] * 7
            if min(nc, nf) < a.min_feeds or then[4] * diff <= 0:
                pick = None
            picks.setdefault(table, {}).setdefault(fl, {})[skill] = pick
            print(f"  {fl:6} {skill:13} cradled {100 * dc:5.1f}% of {nc:5}   flipped {100 * df:5.1f}% of {nf:5}   "
                  f"difference {100 * diff:+5.1f} ({100 * lo:+.1f} to {100 * hi:+.1f}), {100 * then[4]:+.1f} after {a.within + 10:g} s → "
                  + {1: "CRADLE", 0: "FLIP", None: "no clear winner"}[pick])
    if a.write and picks:
        import shotlab_windows as W
        W.generate_swift(W.DEFAULT_DIR, W.DEFAULT_OUT, only_steps=["none"], feed_policy=picks, feed_reports=last)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("reports", nargs="+", help="[label=]path to a playlab-*.json")
    p.add_argument("--skill", default="expert")
    p.add_argument("--loft-y", type=float, default=880)
    p.add_argument("--drain-y", type=float, default=150)
    p.add_argument("--mid-x", type=float, default=284, help="x splitting the left and right flipper (centre post)")
    p.add_argument("--policy", action="store_true", help="cradle or flip, per flipper and skill, from coin-toss runs")
    p.add_argument("--within", type=float, default=15, help="--policy: seconds after the feed is seen")
    p.add_argument("--min-feeds", type=int, default=40, help="--policy: fewer feeds than this on either side = no pick")
    p.add_argument("--write", action="store_true", help="--policy: write the winners into PlayLabWindows.swift")
    a = p.parse_args()
    if a.policy:
        return policy(a.reports, a)
    for r in a.reports:
        label, _, path = r.rpartition("=")
        study(label or path.rsplit("/", 1)[-1], path, a)


if __name__ == "__main__":
    main()
