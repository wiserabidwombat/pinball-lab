#!/usr/bin/env python3
"""Pinball Lab · the wall-leak test (macOS, Simulator): fast balls fired at every wall of a table, from both sides, at many
angles and speeds. It finds the places where a ball goes through a wall, and where one gets wedged.

    tools/shotlab_leaks.py monsoon                       # build, plan, fire, report (SKIP_BUILD=1 for the last build)
    tools/shotlab_leaks.py monsoon --near 430,1240,60    # only walls within 60 pt of a spot
    tools/shotlab_leaks.py monsoon --override Mon.walls=0   # what it looks like without a fix
    tools/shotlab_leaks.py --read ShotLab/shotlab-monsoon-leak-….json     # report again, nothing fired

How: the app writes the shapes of all its fixed bodies (START=walls), this script finds the part of the table a ball can
reach (flood fill from the middle, with the ball's radius kept clear of the walls), aims at a point every SPACING pt of
every wall from the reachable side(s), and the app fires the shots one by one (START=leak) and writes down each path, step
by step. A leak = the ball's centre crossed a wall line while the floor's walls apply to it, and is on the far side three
steps later. A ball that dips in and is pushed back is fine.

Speeds: half, three quarters and all of the fastest ball seen in the table's last robot games, and the table's speed limit.
A leak only at the limit is listed apart: no game has shown a ball that fast.

Needs numpy. Environment: DEVICE, DERIVED, SKIP_BUILD, SEED (12345). Writes ShotLab/leaks-<table>-<stamp>.json, .md and .svg.
"""
import argparse, collections, datetime, glob, json, math, os, random, re, subprocess, sys, tempfile
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_health  # noqa: E402
import lab_reports  # noqa: E402
import lab_why as Y  # noqa: E402
import playlab_brief as B  # noqa: E402

LAB = os.path.join(ROOT, "ShotLab")
WALL = 2                     # PhysicsCategory.wall on every table
SLING = 64
SLING_ON = {"Kaiju": 8}       # tables whose slings are another category (KaijuPhysicsCategory.sling)
RADIUS = 9.0                 # the ball, unless the table says (walls file, "ball")
SPACING = 26.0
ANGLES = (0, 25, -25, 50, -50, 70, -70)          # from straight at the wall
GRID = 4.0
STEP = 1 / 120
FALLBACK_LIMIT = 2460.0
# table → the folder of its layout file, for its speed limit
LAYOUTS = {"orbit": "Orbit/OrbitTableLayout.swift", "greyinvasion": "TableLayout.swift", "cthulhu": "Cthulhu/CthTableLayout.swift", "monsoon": "Monsoon/MonTableLayout.swift",
           "lamplight": "Lamplight/LmpTableLayout.swift", "grandtour": "Tour/TourTableLayout.swift", "chomp": "Chomp/ChompTableLayout.swift",
           "neon": "NeonLabyrinth/NlTableLayout.swift", "quest": "QuestFlipper/QfTableLayout.swift", "kaiju": "Kaiju/KaijuTableLayout.swift",
           "kaijucut": "KaijuCut/KcTableLayout.swift",
           "windowseat": "WindowSeat/WsTableLayout.swift", "midnight": "Midnight/McTune.swift"}


def slug_of(name):
    return "".join(c if c.isalnum() else "-" for c in name.split(" (")[0].lower())


# ---------------------------------------------------------------- the walls

class Walls:
    def __init__(self, data):
        self.table, self.layout = data["table"], data["layout"]
        self.plunger = data.get("plunger")
        self.radius = data.get("ball") or RADIUS
        self.drains = [((a, b), (c, d)) for a, b, c, d in data.get("drains") or []]      # where a ball is lost; they close the outline
        self.chains = []                          # (points, closed) of every wall
        self.circles = []
        # A sling's kicking side isn't a wall, but it closes the sling: without it the inside looks like open table.
        self.faces = [tuple(map(tuple, q)) for s in data["shapes"] if s["category"] == SLING_ON.get(data["table"], SLING)
                      for q in zip(s["points"], s["points"][1:]) if q[0] != q[1]]
        for s in data["shapes"]:
            if s["category"] != WALL:
                continue
            p = [tuple(q) for q in s["points"]]
            if s["kind"] == 1:
                self.circles.append((*p[0], s.get("radius") or 0))
            elif len(p) >= 2:
                closed = s["kind"] in (2, 3, 6)
                if closed and p[0] != p[-1]:
                    p.append(p[0])
                self.chains.append((p, closed))
        rows = [(*a, *b, i) for i, (p, _) in enumerate(self.chains) for a, b in zip(p, p[1:]) if a != b]
        self.seg = np.array([r[:4] for r in rows], float)
        self.body = np.array([r[4] for r in rows], int)
        self.outer = max(range(len(self.chains)), key=lambda i: self._length(i))
        self._reach()

    def _length(self, i):
        p = self.chains[i][0]
        return sum(math.dist(a, b) for a, b in zip(p, p[1:]))

    def clearance(self, x, y):
        """Distance from points to the nearest wall."""
        x, y = np.asarray(x, float)[..., None], np.asarray(y, float)[..., None]
        ax, ay, bx, by = self.seg.T
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.hypot(x - ax - t * dx, y - ay - t * dy).min(-1)
        for cx, cy, r in self.circles:
            d = np.minimum(d, np.hypot(x[..., 0] - cx, y[..., 0] - cy) - r)
        return d

    def _reach(self):
        ends = self.chains[self.outer][0]         # the outer wall starts at the drain: below it is out of play
        lo, hi = min(ends[0][1], ends[-1][1]), self.seg[:, 1::2].max()
        if self.drains:
            lo = min(y for line in self.drains for _, y in line)
        self.drain = lo
        x0, x1 = self.seg[:, 0::2].min(), self.seg[:, 0::2].max()
        self.gx, self.gy = np.arange(x0 - 20, x1 + 20, GRID), np.arange(lo - 20 if self.drains else lo + 4, hi + 20, GRID)
        X, Y = np.meshgrid(self.gx, self.gy, indexing="ij")
        free = np.stack([self.clearance(X[i], Y[i]) for i in range(len(self.gx))]) >= self.radius
        for (ax, ay), (bx, by) in self.faces + self.drains:
            t = np.clip(((X - ax) * (bx - ax) + (Y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
            free &= np.hypot(X - ax - t * (bx - ax), Y - ay - t * (by - ay)) >= self.radius
        ci, cj = int(np.abs(self.gx - (x0 + x1) / 2).argmin()), int(np.abs(self.gy - (lo + 0.42 * (hi - lo))).argmin())
        seed = min(((i, j) for i, j in zip(*np.nonzero(free))), key=lambda c: (c[0] - ci) ** 2 + (c[1] - cj) ** 2)
        self.seen = seen = self._flood(free, [seed])
        edge = seen[0].any() or seen[-1].any() or seen[:, -1].any()
        self.open = bool(edge)                    # the flood got out: the outer wall has a gap wider than the ball

        if self.drains:
            # Its outline is made of several walls: outside is what can be reached from the grid's edges past thin walls.
            thin = np.stack([self.clearance(X[i], Y[i]) for i in range(len(self.gx))]) >= GRID * 0.75
            for (ax, ay), (bx, by) in self.drains:
                t = np.clip(((X - ax) * (bx - ax) + (Y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
                thin &= np.hypot(X - ax - t * (bx - ax), Y - ay - t * (by - ay)) >= GRID * 0.75
            n, m = thin.shape
            rim = [(i, j) for i in range(n) for j in (0, m - 1)] + [(i, j) for i in (0, n - 1) for j in range(m)]
            self.outside = self._flood(thin, [c for c in rim if thin[c]])
            self.open = bool((self.outside & seen).any())

    @staticmethod
    def _flood(free, todo):
        seen = np.zeros_like(free)
        for c in todo:
            seen[c] = True
        while todo:
            i, j = todo.pop()
            for a, b in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                if 0 <= a < free.shape[0] and 0 <= b < free.shape[1] and free[a, b] and not seen[a, b]:
                    seen[a, b] = True
                    todo.append((a, b))
        return seen

    def reachable(self, x, y):
        i, j = int(round((x - self.gx[0]) / GRID)), int(round((y - self.gy[0]) / GRID))
        return 0 <= i < self.seen.shape[0] and 0 <= j < self.seen.shape[1] and bool(self.seen[i, j])

    def inside(self, body, x, y):
        """Whether a point is inside a wall's outline (an open one is closed with a straight line)."""
        p, odd = self.chains[body][0], False
        for (ax, ay), (bx, by) in zip(p, p[1:] + p[:1]):
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                odd = not odd
        return odd

    def off_table(self, x, y):
        """Outside the outer wall, above the drain (the plunger lane's side counts as on the table)."""
        lo, hi = self.seg[:, 0::2].min(), self.seg[:, 0::2].max()
        if y <= self.drain:
            return False
        if x < lo or x > hi or y > self.gy[-1]:
            return True
        # Gone down a hole that isn't the main drain: lost, not off the table.
        if any(min(a[0], b[0]) <= x <= max(a[0], b[0]) and 0 <= min(a[1], b[1]) - y < 120 for a, b in self.drains):
            return False
        if self.drains:
            i, j = int(round((x - self.gx[0]) / GRID)), int(round((y - self.gy[0]) / GRID))
            return 0 <= i < self.outside.shape[0] and 0 <= j < self.outside.shape[1] and bool(self.outside[i, j])
        # The outer wall ends at the top of the plunger lane's inner wall: closing it there would cut the lane off.
        p = self.chains[self.outer][0]
        ends = (p[0], p[-1])
        if ends[1][1] - ends[0][1] > 200:
            floor = min(range(len(p) // 2, len(p)), key=lambda k: (p[k][1], -k))
            odd, q = False, p[:floor + 1]
            for (ax, ay), (bx, by) in zip(q, q[1:] + q[:1]):
                if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                    odd = not odd
            return not odd
        return not self.inside(self.outer, x, y)

    def crossings(self, p, q):
        """(where along p→q, wall) for every wall line crossed, nearest first."""
        dx, dy = q[0] - p[0], q[1] - p[1]
        ax, ay, bx, by = self.seg.T
        ex, ey = bx - ax, by - ay
        den = dx * ey - dy * ex
        ok = np.abs(den) > 1e-9
        den = np.where(ok, den, 1)
        t = ((ax - p[0]) * ey - (ay - p[1]) * ex) / den
        u = ((ax - p[0]) * dy - (ay - p[1]) * dx) / den
        hit = np.nonzero(ok & (t >= 0) & (t <= 1) & (u >= 0) & (u <= 1))[0]
        return sorted((float(t[k]), int(self.body[k])) for k in hit)


# ---------------------------------------------------------------- the plan

def limit_of(table):
    try:
        text = open(os.path.join(ROOT, "GreyInvasionPinball", LAYOUTS[table])).read()
        m = re.search(r"maxBallSpeed: CGFloat (?:= ([\d.]+)|\{[^}]*?, ([\d.]+)\))", text)
        return float(m.group(1) or m.group(2))
    except (KeyError, OSError, AttributeError):
        return FALLBACK_LIMIT


def fastest_in_play(slug):
    """The fastest floor ball of the newest robot games (99.99 % of the replay frames are slower), or None."""
    for p in lab_reports.find(os.path.join(LAB, f"playlab-{slug}-*.json"))[::-1]:
        if lab_reports.is_sweep(p):
            continue
        d = lab_reports.load(p)
        if len(d.get("games", [])) < 20:
            continue
        v = []
        for g in d["games"][::max(1, len(d["games"]) // 40)]:
            for tr in B.follow(B.frames(g))[0]:
                for a, b in zip(tr, tr[1:]):
                    dt, gone = b[0] - a[0], math.dist(a[1:3], b[1:3])
                    if 0.05 < dt < 0.2 and not a[3] and not b[3] and gone / dt < 4000:
                        v.append(gone / dt)
        if v:
            return float(np.quantile(v, 0.9999)), os.path.basename(p)
    return None, None


def plan(walls, speeds, near, rng):
    shots = []
    for b, (pts, _) in enumerate(walls.chains):
        total = walls._length(b)
        n = max(1, round(total / SPACING))
        for k in range(n):
            s, at = (k + 0.5) * total / n, 0.0
            for p, q in zip(pts, pts[1:]):
                L = math.dist(p, q)
                if L and at + L >= s:
                    break
                at += L
            f = (s - at) / L
            hx, hy = p[0] + f * (q[0] - p[0]), p[1] + f * (q[1] - p[1])
            if near and math.dist((hx, hy), near[:2]) > near[2]:
                continue
            nx, ny = -(q[1] - p[1]) / L, (q[0] - p[0]) / L
            for side in (1, -1):
                for angle in ANGLES:
                    a = math.radians(angle)
                    ux, uy = side * (nx * math.cos(a) - ny * math.sin(a)), side * (nx * math.sin(a) + ny * math.cos(a))
                    for v in speeds:
                        # Where in its step the ball meets the wall decides whether it goes through: a random part of one step more.
                        back = (walls.radius + 4) / math.cos(a) + 8 + rng.random() * v * STEP
                        x, y = hx + ux * back, hy + uy * back
                        if not walls.reachable(x, y) or walls.clearance(x, y) < walls.radius:
                            continue
                        if any(t < 0.97 for t, _ in walls.crossings((x, y), (hx, hy))):
                            continue
                        shots.append(dict(x=x, y=y, vx=-ux * v, vy=-uy * v, v=round(v), angle=angle, wall=b, hit=(round(hx), round(hy))))
    return shots


# ---------------------------------------------------------------- reading the paths

def read(walls, trials, shots, limit):
    leaks, stuck, outcomes = [], [], collections.Counter()
    for t, s in zip(trials, shots):
        outcomes[t["outcome"]] += 1
        path = [tuple(float(v) for v in q.split(",")) for q in (t.get("trace") or "").split(";") if q]
        found = None
        for i, (p, q) in enumerate(zip(path, path[1:])):
            if not (p[2] and q[2]) or math.dist(p[:2], q[:2]) > 80:
                continue
            for where, body in walls.crossings(p, q):
                if where < 1e-6:                  # it starts on the line: the step before brought it there, and was looked at then
                    continue
                after = path[min(i + 4, len(path) - 1)]
                at = [k for k, b in walls.crossings(p, after) if b == body]
                if walls.chains[body][1]:         # a solid: through it, or left inside; not a corner clipped
                    inside = walls.inside(body, *after[:2])
                    through = (inside and i + 4 < len(path)) or (len(at) >= 2 and (at[-1] - at[0]) * math.dist(p[:2], after[:2]) >= walls.radius)
                else:
                    through = len(at) % 2 == 1
                if through:
                    end = path[-1]
                    out = any(walls.off_table(*q[:2]) for q in path[i + 1:])
                    found = dict(at=[round((p[0] + q[0]) / 2), round((p[1] + q[1]) / 2)], wall=body, outer=body == walls.outer,
                                 off=out, end=[round(end[0]), round(end[1])], outcome=t["outcome"], speed=round(math.dist(p[:2], q[:2]) / STEP),
                                 fired=s["v"], angle=s["angle"], first=s["wall"] == body and i < 12, onlyAtLimit=s["v"] >= limit,
                                 shot=[round(s[k], 2) for k in ("x", "y", "vx", "vy")])
                    break
            if found:
                break
        if found:
            leaks.append(found)
        if t["outcome"] == "stuck" and t.get("rest"):
            stuck.append(dict(at=t["rest"], why=Y.explain_trial(t, walls.table)[0], shot=[round(s[k], 2) for k in ("x", "y", "vx", "vy")]))
    return leaks, stuck, outcomes


def spots(items, radius=25.0):
    groups = []
    for it in items:
        for g in groups:
            if math.dist(g["at"], it["at"]) < radius:
                g["items"].append(it)
                break
        else:
            groups.append(dict(at=it["at"], items=[it]))
    return sorted(groups, key=lambda g: -len(g["items"]))


def svg(walls, groups, stuck, path):
    x0, x1, y1 = walls.gx[0], walls.gx[-1], walls.gy[-1]
    y0 = walls.gy[0] - 40
    out = [f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='{x0:.0f} {-y1:.0f} {x1 - x0:.0f} {y1 - y0:.0f}' width='{(x1 - x0) * 0.75:.0f}' style='background:#111'>"]
    for i, (p, _) in enumerate(walls.chains):
        out.append(f"<polyline points='{' '.join(f'{a:.1f},{-b:.1f}' for a, b in p)}' fill='none' stroke='{'#9bd' if i == walls.outer else '#789'}' stroke-width='3'/>")
    for cx, cy, r in walls.circles:
        out.append(f"<circle cx='{cx}' cy='{-cy}' r='{r}' fill='#567'/>")
    for g in groups:
        bad = [i for i in g["items"] if not i["onlyAtLimit"]]
        color = "#ff1744" if bad else "#ffa726"
        for i in g["items"][:12]:
            x, y, vx, vy = i["shot"]
            out.append(f"<line x1='{x}' y1='{-y}' x2='{i['at'][0]}' y2='{-i['at'][1]}' stroke='{color}' stroke-opacity='0.5'/>")
        out.append(f"<circle cx='{g['at'][0]}' cy='{-g['at'][1]}' r='{8 + 2 * math.sqrt(len(g['items'])):.0f}' fill='{color}' fill-opacity='0.5'>"
                   f"<title>({g['at'][0]}, {g['at'][1]}) {len(g['items'])} balls</title></circle>")
    for g in stuck:
        out.append(f"<rect x='{g['at'][0] - 9}' y='{-g['at'][1] - 9}' width='18' height='18' fill='#ffee58'><title>stuck {len(g['items'])}</title></rect>")
    out.append("</svg>")
    open(path, "w").write("\n".join(out))


def report(walls, shots, trials, meta):
    leaks, stuck, outcomes = read(walls, trials, shots, meta["limit"])
    # A ball that rolled into the plunger lane waits there for the player: not stuck.
    spot = walls.plunger or lab_health.plunger_rest(walls.table)
    waiting = [i for i in stuck if spot and math.dist(i["at"], spot) < 25]
    stuck = [i for i in stuck if i not in waiting]
    groups, rests = spots(leaks), spots(stuck)
    real = [i for i in leaks if not i["onlyAtLimit"]]
    summary = dict(meta, table=walls.table, layout=walls.layout, shots=len(trials), planned=len(shots), outcomes=dict(outcomes),
                   leaks=len(real), offTable=sum(i["off"] for i in real), leaksAtLimit=len(leaks) - len(real),
                   offAtLimit=sum(i["off"] for i in leaks) - sum(i["off"] for i in real), stuck=len(stuck), onPlunger=len(waiting),
                   openOutline=walls.open,
                   leakSpots=[dict(at=g["at"], balls=len(g["items"]), off=sum(i["off"] for i in g["items"]),
                                   outer=any(i["outer"] for i in g["items"]), slowest=min(i["fired"] for i in g["items"]),
                                   inGameSpeed=sum(not i["onlyAtLimit"] for i in g["items"]), example=g["items"][0]["shot"]) for g in groups],
                   stuckSpots=[dict(at=g["at"], balls=len(g["items"]), why=max((i["why"] for i in g["items"]), key=lambda w: w["kind"] != "unknown"), example=g["items"][0]["shot"]) for g in rests])
    stem = os.path.join(LAB, f"leaks-{slug_of(walls.table)}-{datetime.datetime.now(datetime.timezone.utc):%Y-%m-%dT%H-%M-%SZ}")
    json.dump(summary, open(stem + ".json", "w"), indent=1)
    svg(walls, groups, rests, stem + ".svg")
    lines = [f"# Wall-leak test · {walls.table}", "",
             f"{len(trials)} balls at {len(walls.chains)} walls, speeds {', '.join(str(round(v)) for v in meta['speeds'])} pt/s "
             f"(fastest seen in games {round(meta['fastest'])}, limit {round(meta['limit'])}). Build {meta.get('build') or '?'}.", "",
             f"- **Through a wall at speeds games reach: {len(real)}** ({summary['offTable']} of them ended off the table)",
             f"- Only at the speed limit: {summary['leaksAtLimit']} ({summary['offAtLimit']} off the table)",
             f"- Stuck: {len(stuck)} (and {len(waiting)} came to rest on the plunger, which is fine)", f"- Outcomes: {', '.join(f'{k} {n}' for k, n in outcomes.most_common())}", ""]
    if groups:
        lines += ["| Spot | Balls | Off the table | Slowest | Try it again (PATHS) |", "|---|---|---|---|---|"]
        lines += [f"| {g['at'][0]}, {g['at'][1]}{' (outer wall)' if g['outer'] else ''} | {g['balls']} | {g['off']} | {g['slowest']} | `{','.join(map(str, g['example']))}` |" for g in summary["leakSpots"]]
    for g in summary["stuckSpots"]:
        lines.append(f"- Stuck at ({g['at'][0]}, {g['at'][1]}): {g['balls']}, e.g. `{','.join(map(str, g['example']))}`. {g['why']['title']}. {g['why']['text']}")
    open(stem + ".md", "w").write("\n".join(lines) + "\n")
    print("\n".join(lines))
    print(f"LEAKS: {stem}.json")
    return summary


# ---------------------------------------------------------------- running it

def lab(table, start, env, **extra):
    e = dict(env, HEADLESS="1", FAST="8", **extra)
    p = subprocess.run(["tools/shotlab_run.sh", table, "", "", start], cwd=ROOT, env=e, stdin=subprocess.DEVNULL,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    m = re.findall(r"^SHOT LAB: (?:walls saved to |saved .* to )(.*)$", p.stdout, re.M)
    if not m or p.returncode:
        sys.exit(p.stdout[-3000:] + f"\n{table}: the lab wrote nothing ({start})")
    return m[-1].strip()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table", nargs="?")
    ap.add_argument("--near", help="x,y,radius: only the walls around a spot")
    ap.add_argument("--override", help="as OVERRIDE of tools/shotlab_run.sh")
    ap.add_argument("--fastest", type=float, help="pt/s: the fastest ball in games, as an earlier run had it (kept unless games are now over 5 %% faster)")
    ap.add_argument("--speeds", help="pt/s, instead of the table's own")
    ap.add_argument("--read", metavar="RESULTS", help="read a finished run again")
    a = ap.parse_args()
    if a.read:
        d = lab_reports.load(a.read)
        saved = json.load(open(a.read.replace(".gz", "").replace(".json", ".plan.json")))
        walls = Walls(json.load(open(os.path.join(LAB, f"walls-{d['layout']['hash']}.json"))))
        report(walls, saved["shots"], d["trials"], saved["meta"])
        return
    if not a.table:
        ap.error("a table (greyinvasion, cthulhu, monsoon, lamplight, grandtour, …)")
    env = dict(os.environ)
    if a.override:
        env["OVERRIDE"] = a.override
    walls = Walls(json.load(open(lab(a.table, "walls", env))))
    env["SKIP_BUILD"] = "1"
    limit = limit_of(a.table)
    fastest, source = fastest_in_play(slug_of(walls.table))
    if a.fastest and (fastest or 0) <= a.fastest * 1.05:
        fastest, source = a.fastest, "an earlier run"
    fastest = min(fastest or limit * 0.8, limit)
    speeds = [float(v) for v in a.speeds.split(",")] if a.speeds else [fastest * 0.5, fastest * 0.75, fastest] + ([limit] if limit > fastest * 1.05 else [])
    if walls.open:
        print("Note: a ball can get out through a gap in the outer wall, or the flood fill went round it.")
    shots = plan(walls, speeds, tuple(float(v) for v in a.near.split(",")) if a.near else None, random.Random(int(env.get("SEED", "12345"))))
    if not shots:
        sys.exit("No shots to fire: no reachable wall there")
    with tempfile.NamedTemporaryFile("w", suffix=".txt", prefix="shots-", dir=LAB, delete=False) as f:
        f.write("\n".join(f"{s['x']:.2f},{s['y']:.2f},{s['vx']:.1f},{s['vy']:.1f}" for s in shots) + "\n")
    try:
        result = lab(a.table, "leak", env, SHOTS=f.name)
    finally:
        os.unlink(f.name)
    d = lab_reports.load(result)
    if d["layout"]["hash"] != walls.layout:
        sys.exit(f"The table's layout changed between the two launches ({walls.layout} → {d['layout']['hash']})")
    meta = dict(name=a.table, limit=limit, fastest=fastest, fastestFrom=source, speeds=speeds, override=a.override, near=a.near,
                build=d.get("build"), results=os.path.basename(result), seed=int(env.get("SEED", "12345")))
    json.dump(dict(meta=meta, shots=shots), open(result.replace(".json", ".plan.json"), "w"))
    if len(d["trials"]) != len(shots):
        print(f"WARNING: {len(d['trials'])} of {len(shots)} shots were fired")
    report(walls, shots, d["trials"], meta)


if __name__ == "__main__":
    main()
