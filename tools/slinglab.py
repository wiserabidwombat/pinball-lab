#!/usr/bin/env python3
"""Pinball Lab · the Sling Lab (macOS): what a table's slingshots do to the ball. One lab for every table.

    tools/slinglab.py quest                            # build, plan, throw, report (SKIP_BUILD=1 for the last build)
    tools/slinglab.py quest --cut 15,500,72,575        # a what-if: the walls and posts inside this box taken out
    tools/slinglab.py quest --games                    # the robot games: which sling was behind each drain, and the worst kicks thrown again
    tools/slinglab.py --read ShotLab/slings-….json     # report again, nothing thrown

How: the app writes the shapes of its fixed bodies and its resting flippers, this script finds the slings, lanes and
flippers in them (no table needs any code for it), plans the balls, and the app throws them one by one (START=sling) and
writes each path down step by step until the ball reaches a flipper (saveable), an outlane, the drain, or goes back up the
table. The kicks are read from the paths: next to a rubber, the ball's speed away from it jumps.

The balls (the same every run):
  drop      loose balls coming down between the lane guides from just above the slings, any direction, 0-600 pt/s
  flipper   balls bouncing up off a lowered flipper
  robots    how balls really came down past that height in the table's last robot games (left out if there are none)
  aimed     at points along each rubber, at several angles and speeds: only for the map of the rubber, not for the totals
The first 160 (100 drops, 60 flipper) are Cthulhu's October test, ball for ball.

Needs numpy. Environment: DEVICE, DERIVED, SKIP_BUILD. Writes ShotLab/slings-<table>-<stamp>.json, .md and .html.
"""
import argparse, collections, datetime, html, json, math, os, random, re, subprocess, sys, tempfile
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_reports  # noqa: E402
import playlab_brief as B  # noqa: E402
import shotlab_leaks as L  # noqa: E402

LAB = os.path.join(ROOT, "ShotLab")
np.seterr(all="ignore")        # numpy on this Mac warns about sums that are fine
STEP = 1 / 120
TIME = 6.0
SAVED = ("flipper", "upfield")
OUTLANES = ("outlaneLeft", "outlaneRight")
LOST = OUTLANES + ("drain",)
# Judged on the falling and off-a-flipper balls, which are the same on every table. The five finished tables (2026-12-28): 13 to
# 24 % of kicked balls lost, 2.0 to 2.8 kicks each.
MOST_LOST, MOST_KICKS, MOST_LEAN = 0.30, 3.2, 2.0
ENOUGH = 0.10                   # one outlane taking more than the other only matters if it takes this share of the kicked balls


class SplitMix:
    """The app's seeded random numbers (CthSlingLab.swift), so the October balls come out the same."""
    M = (1 << 64) - 1

    def __init__(self, seed):
        self.s = seed

    def uniform(self, lo, hi):
        self.s = (self.s + 0x9E3779B97F4A7C15) & self.M
        z = self.s
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & self.M
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & self.M
        return lo + (hi - lo) * ((z ^ (z >> 31)) >> 11) / (1 << 53)


# ---------------------------------------------------------------- the table

def read_flippers(lines):
    out = []
    for l in lines:
        m = re.search(r"flipper at ([-\d.]+) ([-\d.]+) turn ([-\d.]+) .*?shape kind\d+ ([-\d.]+),\S+ \S+ ([-\d.]+),\S+ ([-\d.]+),", l)
        if m:
            x, y, turn, r0, r1, long = map(float, m.groups())
            out.append(dict(pivot=[x, y], tip=[x + long * math.cos(turn), y + long * math.sin(turn)], r0=r0, r1=r1))
    return out


class Table:
    def __init__(self, walls, flippers):
        self.w, self.flippers, self.r = walls, flippers, walls.radius
        faces = [sorted(((ax, ay), (bx, by)), key=lambda p: p[1]) for (ax, ay), (bx, by) in walls.faces]
        pairs, left = [], sorted(faces, key=lambda f: f[0][0])
        while left:
            f = left.pop(0)
            mates = [g for g in left if abs(g[0][1] - f[0][1]) < 60 and abs(g[1][1] - f[1][1]) < 60]
            if mates:
                g = min(mates, key=lambda g: g[0][0]); left.remove(g); pairs.append((f, g))
        if not pairs:
            sys.exit("No pair of slingshots found on this table")
        self.pairs = [dict(left=self.sling(f, 1), right=self.sling(g, -1)) for f, g in pairs]

    def post(self, near, away):
        """The round post past a rubber's end, on the rubber's line: the sling's real corner."""
        dx, dy = near[0] - away[0], near[1] - away[1]
        n = math.hypot(dx, dy)
        best = None
        for x, y, _ in self.w.circles:
            t = ((x - near[0]) * dx + (y - near[1]) * dy) / n
            off = abs((x - near[0]) * dy - (y - near[1]) * dx) / n
            if off < 2 and -1 <= t < 45 and (best is None or t < best[0]):
                best = (t, (x, y))
        return best[1] if best else (near[0] + dx * 0.068, near[1] + dy * 0.068)

    def lanes(self, x, y, way):
        """The gaps a ball fits in, going outwards from a sling at height y: [(near edge, far edge)] of the ball's centre."""
        out, run, step = [], None, 2.0
        lo, hi = self.w.gx[0], self.w.gx[-1]
        while lo < x < hi:
            if self.w.reachable(x, y):
                run = [run[0], x] if run else [x, x]
            elif run:
                out.append(run); run = None
            x -= way * step
        return out + ([run] if run else [])

    def sling(self, face, way):
        low, high = face
        tip, top = self.post(low, high), self.post(high, low)
        s = dict(tip=list(tip), top=list(top), rubber=[list(low), list(high)], way=way)
        dx, dy = top[0] - tip[0], top[1] - tip[1]
        n = math.hypot(dx, dy)
        s["normal"] = [way * abs(dy) / n, (dx if way < 0 else -dx) / n]
        # Down from near the top: the lowest height that still has both an inlane and an outlane beside the sling. Where the
        # first gap suddenly reaches further in, that is the room under the sling's slope: stop above it.
        found = alone = None
        for y in np.arange(top[1] - 20, tip[1] - 1, -4):
            x = tip[0] + dx * (y - tip[1]) / dy
            g = self.lanes(x - way * 2, y, way)
            if found and (not g or abs(g[0][0] - found[1][0][0]) > 8):
                break
            if len(g) >= 2:
                found = (float(y), g)
            elif len(g) == 1 and not found and not alone:
                alone = (float(y), g)
        if found:
            y, g = found
            s["laneY"], s["inlane"], s["outlane"] = y, sorted(g[0]), sorted(g[1])
            middle = (g[0][1] + g[1][0]) / 2
            walls = [(abs(a[0] - middle), a[0]) for a in self.w.seg.tolist() if abs(a[0] - a[2]) < 0.5 and min(a[1], a[3]) <= y + 40 and max(a[1], a[3]) >= y]
            s["guideX"] = min(walls)[1] if walls and min(walls)[0] < 10 else middle
        elif alone:
            # One lane between the sling and the side of the table, and it leads to the flipper: a table without outlanes (Orbit).
            y, g = alone
            edge = g[0][1] - way * self.r
            s.update(laneY=y, inlane=sorted(g[0]), outlane=[edge, edge], guideX=edge, noOutlane=True)
        return s


def plan(t, pair, slug, rng):
    """(the lines above the balls, the balls)"""
    l, r = pair["left"], pair["right"]
    if "outlane" not in l or "outlane" not in r:
        sys.exit("No inlane and outlane found beside the slings")
    top = max(l["top"][1], r["top"][1])
    mains = [f for f in t.flippers if f["pivot"][1] < min(l["tip"][1], r["tip"][1]) and l["outlane"][0] < f["pivot"][0] < r["outlane"][1]
             and l["tip"][1] - f["pivot"][1] < 250]
    if l.get("noOutlane") != r.get("noOutlane"):
        sys.exit("An outlane was found beside only one of the slings")
    if not mains:
        sys.exit("No flippers found under the slings")
    low = min(f["tip"][1] for f in mains)
    xs = (l["outlane"][0] - t.r - 5, r["outlane"][1] + t.r + 5)
    lines = [f"end outlaneLeft {xs[0]:.1f},{l['laneY'] - 60:.1f},{l['outlane'][1] + 1:.1f},{l['laneY']:.1f}",
             f"end outlaneRight {r['outlane'][0] - 1:.1f},{r['laneY'] - 60:.1f},{xs[1]:.1f},{r['laneY']:.1f}",
             f"end drain {xs[0]:.1f},{low - 400:.1f},{xs[1]:.1f},{low - 22:.1f}",
             f"end upfield {t.w.gx[0] - 100:.1f},{top + 170:.1f},{t.w.gx[-1] + 100:.1f},{t.w.gy[-1] + 200:.1f}", f"time {TIME}"]
    if l.get("noOutlane"):
        lines = lines[2:]
    for f in t.flippers:
        lines.append("flipper " + ",".join(f"{v:.2f}" for v in (*f["pivot"], *f["tip"], t.r + f["r0"] + 2, t.r + f["r1"] + 2)))
    balls = []

    def drop(q):
        x, a, v = q.uniform(l["guideX"] + 12, r["guideX"] - 12), math.radians(q.uniform(-150, -30)), q.uniform(0, 600)
        balls.append(dict(family="drop", x=x, y=top + 20, vx=v * math.cos(a), vy=v * math.sin(a)))

    fl, fr = min(mains, key=lambda f: f["pivot"][0]), max(mains, key=lambda f: f["pivot"][0])

    def bounce(q):
        left = q.uniform(0, 1) < 0.5
        f = fl if left else fr
        long = math.dist(f["pivot"], f["tip"])
        d = ((f["tip"][0] - f["pivot"][0]) / long, (f["tip"][1] - f["pivot"][1]) / long)
        out = (-d[1], d[0]) if left else (d[1], -d[0])               # up off the flipper
        along = q.uniform(20, 80) * long / 96
        off = t.r + f["r0"] - (f["r0"] - f["r1"]) * along / long + 2
        a, v = math.radians(q.uniform(20, 160)), q.uniform(250, 950)
        if not left:
            a = math.pi - a
        balls.append(dict(family="flipper", x=f["pivot"][0] + along * d[0] + off * out[0], y=f["pivot"][1] + along * d[1] + off * out[1],
                          vx=v * math.cos(a), vy=v * math.sin(a)))

    october = SplitMix(0x51170C70)
    for i in range(160):
        drop(october) if i < 100 else bounce(october)
    more = SplitMix(20261228)
    for i in range(1600):
        drop(more) if i < 1000 else bounce(more)
    came, source = approaches(slug, top + 20, l["guideX"], r["guideX"], xs)
    rng.shuffle(came)
    balls += [dict(family="robots", **c) for c in came[:800]]
    for side, s in pair.items():
        n = s["normal"]
        for along in np.linspace(0.05, 0.95, 10):
            px = s["tip"][0] + (s["top"][0] - s["tip"][0]) * along + n[0] * t.r
            py = s["tip"][1] + (s["top"][1] - s["tip"][1]) * along + n[1] * t.r
            for turn in (-60, -40, -20, 0, 20, 40, 60):
                a = math.radians(turn)
                d = (n[0] * math.cos(a) - n[1] * math.sin(a), n[0] * math.sin(a) + n[1] * math.cos(a))
                if any(t.w.clearance(px + d[0] * k, py + d[1] * k) < t.r - 0.5 for k in range(6, 51, 4)):
                    continue
                for v in (200, 400, 700):
                    balls.append(dict(family="aimed", aim=side, x=px + d[0] * 50, y=py + d[1] * 50, vx=-d[0] * v, vy=-d[1] * v))
    return lines, balls, source


def approaches(slug, y, x0, x1, xs):
    """Where and how balls came down past height y in the newest robot games."""
    for p in lab_reports.find(os.path.join(LAB, f"playlab-{slug}-*.json"))[::-1]:
        if lab_reports.is_sweep(p):
            continue
        d = lab_reports.load(p)
        if len(d.get("games", [])) < 20:
            continue
        out = []
        for g in d["games"]:
            for tr in B.follow([(t, b, [q for q in balls if q[2] in ("0", "")]) for t, b, balls in B.frames(g)])[0]:
                for a, b in zip(tr, tr[1:]):
                    dt = b[0] - a[0]
                    if 0.02 < dt < 0.2 and a[2] > y >= b[2] and math.dist(a[1:3], b[1:3]) / dt < 3000:
                        k = (a[2] - y) / (a[2] - b[2])
                        x = a[1] + (b[1] - a[1]) * k
                        if xs[0] + 5 < x < xs[1] - 5:
                            out.append(dict(x=x, y=y, vx=(b[1] - a[1]) / dt, vy=(b[2] - a[2]) / dt))
        if out:
            return out, os.path.basename(p)
    return [], None


# ---------------------------------------------------------------- reading the paths

def kicks_of(path, pair, r):
    """[(side, along 0 tip … 1 top, seconds, speed off the rubber, direction in degrees above the horizontal)]"""
    p = np.array(path, float)
    if len(p) < 5:
        return []
    v = np.diff(p, axis=0) / STEP
    out = []
    for side, s in pair.items():
        a, b, n = np.array(s["rubber"][0]), np.array(s["rubber"][1]), np.array(s["normal"])
        d = b - a
        along = np.clip(((p - a) @ d) / (d @ d), 0, 1)
        away = np.hypot(*(p - a - along[:, None] * d).T)
        vn = v @ n
        for i in range(1, len(v) - 1):
            # p[i] is where it was at the kick, give or take a step.
            reach = r + 4 + np.hypot(*v[i - 1]) * STEP
            if away[i] < reach and vn[i + 1] > 300 and vn[i + 1] - vn[i - 1] > 250 and vn[i - 1] < 150:
                if out and out[-1][0] == side and i * STEP - out[-1][2] < 0.06:
                    continue
                w = v[i + 1]
                t, f = np.array(s["tip"]), np.array(s["top"]) - np.array(s["tip"])
                out.append((side, round(float(((p[i] - t) @ f) / (f @ f)), 3), round(i * STEP, 3), round(float(vn[i + 1])),
                            round(math.degrees(math.atan2(w[1], abs(w[0]) if w[0] * s["way"] >= 0 else -abs(w[0]))))))
    return sorted(out, key=lambda k: k[2])


def thrown_back(path, pair, r):
    """(outcome, step) where a table's outlane saver threw a ball back, or None. On its way down an outlane nothing passive can send a
    ball back up faster than it came, and the slings don't reach there: only a kickback, a net or a flap does. Below the lane's mouth
    nothing passive turns it round at all, so there a slow lift back up counts too."""
    l, rt = pair["left"], pair["right"]
    top = max(l["top"][1], rt["top"][1])
    p = np.array(path, float)
    if len(p) < 5 or l.get("noOutlane"):
        return None
    v = np.diff(p, axis=0) / STEP
    for i in range(1, len(v) - 1):
        x, y = p[i]
        side = "outlaneLeft" if x < l["guideX"] else "outlaneRight" if x > rt["guideX"] else None
        # Two steps: the one at the kick can hold part of each, or a jump to the saver's own spot.
        if side and y < top + 40 and v[i - 1][1] < -30 and v[i + 1][1] > 300 and (y < top - 45 or np.hypot(*v[i + 1]) > np.hypot(*v[i - 1]) + 250):
            return side, i
    return None


def drains_of(d, pairs, r):
    """[dict(skill, game, at, side, along, way, ball)]: the drains of robot games that a sling's kick led to. The paths have 30 points
    a second, so the kick is where the ball next to a rubber turned round and left it fast."""
    out, total = [], 0
    for g in d["games"]:
        for dr in g["drains"]:
            p = np.array([q[:2] for q in dr.get("path") or []], float)
            total += 1
            if len(p) < 8:
                continue
            p = p[-150:]                                                    # the last five seconds
            v = np.diff(p, axis=0) * 30
            last = None
            for k, pair in enumerate(pairs):
                for side, s in pair.items():
                    a, b, n = np.array(s["rubber"][0]), np.array(s["rubber"][1]), np.array(s["normal"])
                    f = b - a
                    along = np.clip(((p - a) @ f) / (f @ f), 0, 1)
                    away = np.hypot(*(p - a - along[:, None] * f).T)
                    vn = v @ n
                    for i in range(1, len(v)):
                        if away[i] < r + 6 + abs(vn[i - 1]) / 60 + abs(vn[i]) / 60 and vn[i] > 300 and vn[i] - vn[i - 1] > 250 and vn[i - 1] < 150 \
                                and (last is None or i > last[0]):
                            last = (i, k, side, float(along[i]))
            if not last:
                continue
            i, k, side, along = last
            pair = pairs[k]
            way = "drain"
            for q0, q1 in zip(p[i:], p[i + 1:]):
                y = pair["left"].get("laneY")
                if y and q0[1] > y >= q1[1]:
                    way = "outlaneLeft" if q1[0] < pair["left"]["guideX"] else "outlaneRight" if q1[0] > pair["right"]["guideX"] else "drain"
            j = max(0, i - 3)
            out.append(dict(skill=g["skill"], game=g["number"], at=dr["at"], pair=k, side=side, along=round(along, 2), way=way,
                            ball=dict(x=p[j][0], y=p[j][1], vx=v[j][0], vy=v[j][1])))
    return out, total


def games_words(rows, total):
    """What the robot games say, in lines."""
    names = dict(outlaneLeft="the left outlane", outlaneRight="the right outlane", drain="the middle")
    out = [f"{len(rows)} of {total} drains ({pct(len(rows), total)}) came after a sling's kick in the ball's last five seconds."]
    for (k, side), c in sorted(collections.Counter((x["pair"], x["side"]) for x in rows).items()):
        ways = collections.Counter(x["way"] for x in rows if (x["pair"], x["side"]) == (k, side))
        out.append(f"{side.capitalize()} sling{f' of pair {k + 1}' if k else ''}: {c}. " + ", ".join(f"{n} down {names[w]}" for w, n in ways.most_common()) + ".")
    return out


def newest_games(slug):
    for p in lab_reports.find(os.path.join(LAB, f"playlab-{slug}-*.json"))[::-1]:
        if not lab_reports.is_sweep(p):
            d = lab_reports.load(p)
            if len(d.get("games", [])) >= 20:
                return d, os.path.basename(p)
    return None, None


def replay_worst(a, t, slug, env, walls):
    """The commonest losing kicks of the robot games, each thrown again with small differences: lost for sure, or could a flipper
    save it (it reaches one first)?"""
    d, source = newest_games(slug)
    if not d:
        sys.exit(f"No robot games of {walls.table} yet: tools/lab_ready.py {a.table} --only play")
    rows, total = drains_of(d, t.pairs, t.r)
    print("\n".join([f"{walls.table}: {source}"] + games_words(rows, total)))
    groups = collections.defaultdict(list)
    for x in rows:
        groups[(x["pair"], x["side"], min(4, int(x["along"] * 5)), x["way"])].append(x)
    worst = sorted(groups.items(), key=lambda kv: -len(kv[1]))[:6]
    rng, out = random.Random(7), []
    parts = ["next to the flipper end", "lower", "middle", "upper", "next to the top"]
    for k in sorted({key[0] for key, _ in worst}):
        pair = t.pairs[k]
        lines, _, _ = plan(t, pair, slug, random.Random(7))
        balls, owner = [], []
        for n, (key, xs) in enumerate(worst):
            if key[0] != k:
                continue
            for x in rng.sample(xs, min(20, len(xs))):
                for _ in range(max(10, 200 // min(20, len(xs)))):
                    turn, speed = math.radians(rng.gauss(0, 2)), rng.gauss(1, 0.03)
                    b = x["ball"]
                    balls.append(dict(family="games", x=b["x"] + rng.gauss(0, 1), y=b["y"] + rng.gauss(0, 1),
                                      vx=(b["vx"] * math.cos(turn) - b["vy"] * math.sin(turn)) * speed, vy=(b["vx"] * math.sin(turn) + b["vy"] * math.cos(turn)) * speed))
                    owner.append(n)
        got = throw(a.table, lines, balls, env)
        done = gather(got["trials"], balls, pair, t.r)
        for n, (key, xs) in enumerate(worst):
            mine = [y for y, o in zip(done, owner) if o == n and y["kicks"]]
            if key[0] == k and mine:
                lost = sum(y["outcome"] in LOST for y in mine)
                same = sum(y["outcome"] == key[3] for y in mine)
                out.append(dict(pair=k, side=key[1], part=parts[key[2]], way=key[3], drains=len(xs), thrown=len(mine), lost=lost, same=same,
                                example=dict(game=xs[0]["game"], skill=xs[0]["skill"], at=xs[0]["at"])))
    names = dict(outlaneLeft="left outlane", outlaneRight="right outlane", drain="middle")
    print("\nThe commonest losing kicks, thrown again with small differences (flippers down):")
    for w in sorted(out, key=lambda w: -w["drains"]):
        share = w["lost"] / w["thrown"]
        print(f"  {w['side']} sling, {w['part']}, then the {names[w['way']]}: {w['drains']} drains in the games; thrown again, {pct(w['lost'], w['thrown'])} of {w['thrown']} lost"
              f": {'lost whatever the player does' if share >= 0.5 else 'a flipper can often save it' if share >= 0.2 else 'a flipper can nearly always save it'}. For example game {w['example']['game']} ({w['example']['skill']}) at {w['example']['at']} s")
    path = os.path.join(LAB, f"slinggames-{slug}-{datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H-%M-%SZ')}.json")
    with open(path, "w") as f:
        json.dump(dict(table=walls.table, games=source, layout=walls.layout, drains=total, afterKick=len(rows), words=games_words(rows, total), worst=out), f)
    print(f"SLING GAMES: {path}")


def throw(table, lines, balls, env):
    """The app throws the balls: its report (and the file it wrote is removed: every path step by step is big)."""
    with tempfile.NamedTemporaryFile("w", suffix=".txt", prefix="slings-", dir=LAB, delete=False) as f:
        f.write("\n".join(lines + [f"{b['x']:.4f},{b['y']:.4f},{b['vx']:.3f},{b['vy']:.3f}" for b in balls]) + "\n")
    try:
        text = run(table, "sling", env, SHOTS=f.name)
    finally:
        os.unlink(f.name)
    m = re.findall(r"^SHOT LAB: saved .* to (.*)$", text, re.M)
    if not m:
        sys.exit(text[-2000:] + f"\n{table}: the lab wrote nothing (sling)")
    d = lab_reports.load(m[-1].strip())
    d["said"] = text
    os.unlink(m[-1].strip())
    return d


def gather(trials, balls, pair, r):
    out = []
    for t, b in zip(trials, balls):
        path = [tuple(float(v) for v in q.split(",")[:2]) for q in (t.get("trace") or "").split(";") if q]
        # A table's outlane saver that was left on: the ball was lost there, and its path ends there.
        saved = thrown_back([(b["x"], b["y"])] + path, pair, r)
        if saved:
            t = dict(t, outcome=saved[0], seconds=saved[1] * STEP)
            path = path[:saved[1]]
        k = kicks_of([(b["x"], b["y"])] + path, pair, r)
        out.append(dict(family=b["family"], outcome=t["outcome"], saver=bool(saved), seconds=t["seconds"], kicks=k, start=[round(b[c], 1) for c in ("x", "y", "vx", "vy")],
                        path=[[round(x), round(y)] for x, y in path[::4]] if k and t["outcome"] in LOST + ("timeout",) else None,
                        rest=[round(v) for v in path[-1]] if path and t["outcome"] == "timeout" else None,
                        still=t["outcome"] == "timeout" and max(math.dist(p, path[-1]) for p in path[-120:]) < 10
                        and max(math.dist(p, path[-1]) for p in path[-30:]) < 1))       # not one creeping down an inlane
    return out


def summary(rows):
    n = len(rows)
    c = collections.Counter(x["outcome"] for x in rows)
    kicked = [x for x in rows if x["kicks"]]
    kc = collections.Counter(x["outcome"] for x in kicked)
    lost = sum(kc[o] for o in LOST)
    outs = [x for x in kicked if x["outcome"] in OUTLANES]
    cross = [x for x in outs if x["kicks"][-1][0] != ("left" if x["outcome"] == "outlaneLeft" else "right")]
    return dict(balls=n, saver=sum(bool(x.get("saver")) for x in rows), outcomes=dict(c), lost=sum(c[o] for o in LOST), kicked=len(kicked), kickedOutcomes=dict(kc), kickedLost=lost,
                kicks=round(sum(len(x["kicks"]) for x in kicked) / max(1, len(kicked)), 2), most=max([len(x["kicks"]) for x in kicked] or [0]),
                pingpong=sum(any(a[0] != b[0] for a, b in zip(x["kicks"], x["kicks"][1:])) for x in kicked),
                outlaneAfterKick=len(outs), crossTable=len(cross), stops=[x["rest"] for x in rows if x["still"]], late=sum(x["outcome"] == "timeout" for x in rows),
                bySling={s: dict(last=sum(x["kicks"][-1][0] == s for x in kicked), lost=sum(x["kicks"][-1][0] == s and x["outcome"] in LOST for x in kicked),
                                 across=sum(x["kicks"][-1][0] == s for x in cross)) for s in ("left", "right")})


def rubber(rows):
    """By where on the rubber: kicks, speed, direction, and how often that kick was the last before a loss."""
    out = {}
    for s in ("left", "right"):
        bins = [dict(kicks=0, speed=[], angle=[], last=0, lost=0) for _ in range(5)]
        for x in rows:
            for i, k in enumerate(x["kicks"]):
                if k[0] != s:
                    continue
                b = bins[min(4, max(0, int(k[1] * 5)))]
                b["kicks"] += 1; b["speed"].append(k[3]); b["angle"].append(k[4])
                if i == len(x["kicks"]) - 1:
                    b["last"] += 1; b["lost"] += x["outcome"] in LOST
        for b in bins:
            b["speed"] = round(float(np.median(b["speed"]))) if b["speed"] else None
            a = b.pop("angle")
            b["angle"] = [round(float(np.quantile(a, q))) for q in (0.1, 0.5, 0.9)] if a else None
        out[s] = bins
    return out


def verdict(s, outlanes=True):
    """[(level, words)] against the starting limits"""
    k, out = max(1, s["kicked"]), []
    share = s["kickedLost"] / k
    l, r = (s["kickedOutcomes"].get(o, 0) for o in OUTLANES)
    out.append(("PASS" if share <= MOST_LOST else "WARN", f"{100 * share:.0f}% of kicked balls lost (limit {100 * MOST_LOST:.0f}%)"))
    out.append(("PASS" if not s["stops"] else "FAIL", f"{len(s['stops'])} ball{'s' if len(s['stops']) != 1 else ''} came to a stop near the slings" + (f", at {', '.join(str(tuple(p)) for p in s['stops'][:4])}" if s["stops"] else "")))
    out.append(("PASS" if s["kicks"] <= MOST_KICKS else "WARN", f"{s['kicks']:.1f} kicks for each kicked ball (limit {MOST_KICKS:.1f})"))
    big, small = max(l, r), min(l, r)
    lean = big > MOST_LEAN * max(small, 1) and big > ENOUGH * k and big - small > 3 * math.sqrt(big + small)
    if not outlanes:
        out.append(("NOTE", "this table has no outlanes: a ball is lost only down the middle"))
        return out
    out.append(("WARN" if lean else "PASS", f"after a kick, {l} went down the left outlane and {r} down the right" + (f" (one side over {MOST_LEAN:.0f} times the other)" if lean else "")))
    if s.get("saver"):
        out.append(("NOTE", f"the table's outlane saver was on and threw {s['saver']} balls back: they count as lost there. The table's Shot Lab reset should switch it off"))
    return out


# ---------------------------------------------------------------- the page

def picture(t, pair, rows):
    l, r = pair["left"], pair["right"]
    x0, x1 = l["outlane"][0] - 30, r["outlane"][1] + 30
    y0, y1 = min(f["tip"][1] for f in t.flippers if x0 < f["pivot"][0] < x1 and f["pivot"][1] < l["tip"][1]) - 60, l["top"][1] + 190
    s = [f"<svg viewBox='{x0:.0f} {-y1:.0f} {x1 - x0:.0f} {y1 - y0:.0f}' role='img' aria-label='The lower table with the paths of lost balls'>"]
    for p, _ in t.w.chains:
        s.append(f"<polyline class='wall' points='{' '.join(f'{a:.1f},{-b:.1f}' for a, b in p)}'/>")
    for x, y, rad in t.w.circles:
        s.append(f"<circle class='post' cx='{x:.1f}' cy='{-y:.1f}' r='{rad:.1f}'/>")
    lost = [x for x in rows if x["path"] and x["kicks"] and x["outcome"] in LOST and x["family"] != "aimed"]
    for x in lost[::max(1, len(lost) // 70)]:
        after = x["path"][max(0, int(x["kicks"][-1][2] / STEP / 4)):]
        s.append(f"<polyline class='{x['kicks'][-1][0]}' points='{' '.join(f'{a},{-b}' for a, b in after)}'/>")
    for f in t.flippers:
        s.append(f"<line class='flip' x1='{f['pivot'][0]:.0f}' y1='{-f['pivot'][1]:.0f}' x2='{f['tip'][0]:.0f}' y2='{-f['tip'][1]:.0f}'/>")
    for side, g in pair.items():
        (ax, ay), (bx, by) = g["rubber"]
        s.append(f"<line class='rubber {side}' x1='{ax:.1f}' y1='{-ay:.1f}' x2='{bx:.1f}' y2='{-by:.1f}'/>")
    return "".join(s) + "</svg>"


def pct(a, b):
    return f"{100 * a / b:.0f}%" if b else "–"


def report(t, result, path):
    meta, out = result["meta"], []
    real = path[:-5]
    parts = []
    for i, (pair, rows) in enumerate(zip(t.pairs, result["pairs"])):
        if rows is None:
            continue
        s = dict(summary([x for x in rows if x["family"] in ("drop", "flipper")]), stops=[x["rest"] for x in rows if x["still"]])
        result.setdefault("summaries", {})[str(i)] = dict(s, verdict=verdict(s, not pair["left"].get("noOutlane")))
        parts.append((i, pair, rows, s))
    title = f"Sling Lab · {meta['name']}" + (f" · what-if: walls out at {meta['cut']}" if meta.get("cut") else "")
    out += [f"# {title}", "", f"{meta['date']} · build {meta.get('build')} · robots' balls from {meta.get('robots') or 'none (no robot games)'}", ""]
    page = [f"<h1>{html.escape(title)}</h1><p class='dim'>{html.escape(out[2])}</p>"]
    for i, pair, rows, s in parts:
        v = verdict(s, not pair["left"].get("noOutlane"))
        head = f"Slings at y {pair['left']['tip'][1]:.0f}" if len(parts) > 1 else "Result"
        out += [f"## {head}", ""] + [f"- **{a}** {b}" for a, b in v] + [""]
        page.append(f"<h2>{head}</h2><ul class='v'>" + "".join(f"<li><b class='{a}'>{a}</b> {html.escape(b)}</li>" for a, b in v) + "</ul>")
        page.append("<div class='two'><figure>" + picture(t, pair, rows) + "<figcaption>Balls lost after a kick, from the last kick on. "
                    "<b class='left'>Blue</b>: last kicked by the left sling. <b class='right'>Orange</b>: by the right one.</figcaption></figure><div>")
        table = [("Balls", "Thrown", "Kicked", "Kicked balls lost", "Left outlane", "Right outlane", "Middle", "Kicks each")]
        groups = [("October's 160", [x for x in rows if x["family"] in ("drop", "flipper")][:160])]
        groups += [(name, [x for x in rows if x["family"] == f]) for f, name in (("drop", "Falling"), ("flipper", "Off a flipper"), ("robots", "As in robot games"))]
        groups.append(("All", [x for x in rows if x["family"] != "aimed"]))
        for name, g in groups:
            if g:
                q = summary(g); k = q["kicked"]; o = q["kickedOutcomes"]
                table.append((name, q["balls"], k, pct(q["kickedLost"], k), pct(o.get("outlaneLeft", 0), k), pct(o.get("outlaneRight", 0), k), pct(o.get("drain", 0), k), f"{q['kicks']:.1f}"))
        facts = [f"{pct(s['lost'], s['balls'])} of the falling and off-a-flipper balls were lost, kicked or not. The results above and the lines below are for these balls, which every table gets.",
                 f"{s['crossTable']} of {s['outlaneAfterKick']} outlane losses after a kick crossed the table: from the left sling {s['bySling']['left']['across']}, from the right {s['bySling']['right']['across']}.",
                 f"{pct(s['pingpong'], s['kicked'])} of kicked balls bounced between the two slings. Most kicks on one ball: {s['most']}."]
        if s["late"] > len(s["stops"]):
            facts.append(f"{s['late'] - len(s['stops'])} balls were still bouncing or rolling after {TIME:.0f} s.")
        out += ["| " + " | ".join(map(str, table[0])) + " |", "|" + "---|" * len(table[0])] + ["| " + " | ".join(map(str, r)) + " |" for r in table[1:]] + [""] + [f"- {f}" for f in facts] + [""]
        page.append("<table><tr>" + "".join(f"<th>{c}</th>" for c in table[0]) + "</tr>" + "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in table[1:]) + "</table>")
        page.append("<ul>" + "".join(f"<li>{f}</li>" for f in facts) + "</ul>")
        for side, bins in rubber(rows).items():
            head = ("Part of the rubber", "Kicks", "Speed off it", "Direction (middle, 8 in 10)", "Lost after it")
            lines = [(["next to the flipper end", "lower", "middle", "upper", "next to the top"][k], b["kicks"], b["speed"] or "–",
                      f"{b['angle'][1]}° ({b['angle'][0]} to {b['angle'][2]})" if b["angle"] else "–", pct(b["lost"], b["last"])) for k, b in enumerate(bins)]
            name = f"{side.capitalize()} sling, by where the ball hit"
            out += [f"### {name}", "", "| " + " | ".join(head) + " |", "|" + "---|" * 5] + ["| " + " | ".join(map(str, r)) + " |" for r in lines] + [""]
            page.append(f"<h3>{name}</h3><table><tr>" + "".join(f"<th>{c}</th>" for c in head) + "</tr>" + "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in lines) + "</table>")
        page.append("</div></div>")
    note = "Direction is above the horizontal, towards the other side. The flippers stay down, so a ball that reaches one counts as saved."
    out += [note]
    css = """:root{color-scheme:light dark;--bg:#fff;--ink:#1c1c1e;--dim:#6b6b70;--line:#d6d6db;--l:#1769c2;--r:#c2570c;--ok:#1a7f37;--warn:#9a6700;--bad:#c62828}
@media(prefers-color-scheme:dark){:root{--bg:#161618;--ink:#ececf0;--dim:#9a9aa2;--line:#3a3a40;--l:#6db3ff;--r:#ff9d57;--ok:#5fd07f;--warn:#e3b341;--bad:#ff7b72}}
body{font:16px/1.45 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--ink);max-width:1180px;margin:0 auto;padding:16px}h1{font-size:24px}h3{margin:20px 0 4px;font-size:16px}
.dim,figcaption{color:var(--dim);font-size:14px;overflow-wrap:anywhere}.two{display:grid;grid-template-columns:minmax(260px,400px) 1fr;gap:24px}@media(max-width:800px){.two{grid-template-columns:1fr}}.two>div{overflow-x:auto}
figure{margin:0}svg{width:100%;height:auto}.wall{fill:none;stroke:var(--dim);stroke-width:2.5}.post{fill:var(--dim)}.flip{stroke:var(--ink);stroke-width:12;stroke-linecap:round}polyline.left,polyline.right{fill:none;stroke-width:1.4;opacity:.45}
polyline.left,line.left{stroke:var(--l)}polyline.right,line.right{stroke:var(--r)}.rubber{stroke-width:7}b.left{color:var(--l)}b.right{color:var(--r)}
table{border-collapse:collapse;font-size:14px;font-variant-numeric:tabular-nums}td,th{padding:4px 10px 4px 0;border-bottom:1px solid var(--line);text-align:left;vertical-align:bottom}.v{list-style:none;padding:0}.PASS{color:var(--ok)}.WARN{color:var(--warn)}.FAIL{color:var(--bad)}"""
    open(real + ".html", "w").write(f"<!doctype html><html lang='en'><meta charset='utf-8'><meta name='viewport' content='width=device-width'><title>{html.escape(title)}</title><style>{css}</style><body>"
                                    + "".join(page) + f"<p class='dim'>{note}</p></body></html>")
    open(real + ".md", "w").write("\n".join(out) + "\n")
    json.dump(result, open(path, "w"))
    print("\n".join(out))
    print(f"SLINGS: {path}")


# ---------------------------------------------------------------- running

def run(table, start, env, **extra):
    p = subprocess.run(["tools/shotlab_run.sh", table, "", "", start], cwd=ROOT, env=dict(env, HEADLESS="1", FAST="8", **extra),
                       stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    return p.stdout


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table", nargs="?")
    ap.add_argument("--cut", help="x0,y0,x1,y1: take out the walls and posts that lie inside this box")
    ap.add_argument("--read", metavar="RESULTS", help="report a finished run again")
    ap.add_argument("--games", action="store_true", help="the newest robot games: the sling behind each drain, and the worst kicks thrown again")
    ap.add_argument("--geometry", action="store_true", help="only print the slings and lanes it finds")
    a = ap.parse_args()
    if a.read:
        res = lab_reports.load(a.read)
        t = Table(L.Walls(json.load(open(os.path.join(LAB, f"walls-{res['meta']['layout']}.json")))), res["flippers"])
        res.pop("summaries", None)
        return report(t, res, a.read)
    if not a.table:
        ap.error("a table (cthulhu, quest, monsoon, lamplight, …)")
    env = dict(os.environ)
    text = run(a.table, "walls", env)
    m = re.findall(r"^SHOT LAB: walls saved to (.*)$", text, re.M)
    if not m:
        sys.exit(text[-2000:] + f"\n{a.table}: the lab wrote no walls")
    env["SKIP_BUILD"] = "1"
    walls = L.Walls(json.load(open(m[-1].strip())))
    t = Table(walls, read_flippers(run(a.table, "layout", env).splitlines()))
    if a.geometry:
        print(json.dumps(dict(radius=t.r, flippers=t.flippers, pairs=t.pairs), indent=1))
        return
    slug = L.slug_of(walls.table)
    if a.games:
        return replay_worst(a, t, slug, env, walls)
    pairs, build, robots = [], None, None
    for pair in t.pairs:
        if "outlane" not in pair["left"] or "outlane" not in pair["right"]:
            print(f"The slings at y {pair['left']['tip'][1]:.0f} have no inlane and outlane beside them: left out")
            pairs.append(None)
            continue
        lines, balls, source = plan(t, pair, slug, random.Random(7))
        robots = robots or source
        if a.cut:
            lines.append(f"cut {a.cut}")
        d = throw(a.table, lines, balls, env)
        if a.cut:
            out = sum(map(int, re.findall(r"^SHOT LAB: took out (\d+) walls", d["said"], re.M)))
            if not out:
                sys.exit(f"No wall or post lies inside {a.cut}")
            print(f"Took out {out} walls and posts")
        if len(d["trials"]) != len(balls):
            print(f"WARNING: {len(d['trials'])} of {len(balls)} balls were thrown")
        build = d.get("build")
        pairs.append(gather(d["trials"], balls, pair, t.r))
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H-%M-%SZ")
    meta = dict(table=a.table, name=walls.table, date=stamp, build=build, layout=walls.layout, cut=a.cut, robots=robots)
    report(t, dict(meta=meta, flippers=t.flippers, pairs=pairs), os.path.join(LAB, f"slings-{slug}-{'whatif-' if a.cut else ''}{stamp}.json"))


if __name__ == "__main__":
    main()
