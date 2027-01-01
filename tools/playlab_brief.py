#!/usr/bin/env python3
"""The first minute of a Play Lab report: what really changed since the table's accepted run, and the moments worth watching.
tools/playlab_report.py opens with both; on their own:

    python3 tools/playlab_brief.py ShotLab/playlab-monsoon-….json          # changes and moments
    python3 tools/playlab_brief.py ShotLab/playlab-monsoon-….json --moments 40      # more moments
    python3 tools/playlab_brief.py ShotLab/playlab-monsoon-….json --base ShotLab/playlab-monsoon-….json   # another run to compare with
    python3 tools/playlab_brief.py ShotLab/playlab-monsoon-….json --accept  # from now on compare Monsoon with this run

A change is named only when the 99% interval of the difference (whole games resampled, each skill apart) leaves out zero: drains a
minute, time per ball and how many games reach the table's milestones first, then shots made. Score is left out: it swings
too much to judge a table by. 99% and not 95%, and stricter still for the shots, because some 30 things are compared at once:
at 95%, two halves of one and the same run "changed" in 4 of 10 tries (measured 2026-12-24; now 1 in 20, with two skills of 12 to 30 games).

Moments come from the ball positions the report keeps every 0.1 s, plus the watchdog's incidents.
"""
import argparse, collections, json, math, os, random, statistics, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lab_reports as LR  # noqa: E402
import lab_why as Y  # noqa: E402

ROOT = LR.ROOT
SKILLS = ("beginner", "intermediate", "advanced", "expert")
MIN_GAMES = 10          # per skill on both sides; below this a difference says nothing
LEVEL = 0.99
VERSION = 1


# ---------------------------------------------------------------- the summary: a report without its ball paths

def slim(d):
    """What the comparison needs of each game, about 1 KB."""
    games = []
    for i, g in enumerate(d.get("games", [])):
        games.append(dict(number=g.get("number") or i + 1, skill=g.get("skill"), score=g.get("score", 0),
                          seconds=g.get("seconds", 0), balls=g.get("ballsPlayed", 0), drains=len(g.get("drains", [])),
                          endedBy=g.get("endedBy"), objectives=g.get("objectives", {}), aims=g.get("aims", {}),
                          incidents=g.get("incidents", []), **{"pass": g.get("pass", "hz120")}))
    return dict(summary=VERSION, table=d.get("table", "?"), date=d.get("date", ""), build=d.get("build") or {},
                caps=d.get("capBySkill") or {}, maxGameSeconds=d.get("maxGameSeconds"), layout=d.get("layout"),
                objectives=d.get("objectives", []), games=games)


def write_summary(path, d=None, if_missing=False, found=None):
    """ShotLab/summaries/<report>.json. Returns its path."""
    path = LR.actual(path)
    folder = os.path.join(os.path.dirname(os.path.abspath(path)), LR.SUMMARIES)
    out = os.path.join(folder, os.path.basename(LR.stem(path)) + ".json")
    if if_missing and os.path.isfile(out):
        return out
    d = d or LR.load(path)
    s = slim(d)
    s["report"] = os.path.basename(LR.stem(path)) + ".json"
    s["moments"] = moments(d) if found is None else found
    os.makedirs(folder, exist_ok=True)
    with open(out, "w") as f:
        json.dump(s, f, separators=(",", ":"))
    return out


# ---------------------------------------------------------------- the accepted run

def accepted_path(table):
    slug = "".join(c for c in table.lower() if c.isalnum())
    return os.path.join(LR.ACCEPTED, "play-" + slug + ".json")


def baseline(table):
    """(summary, "10 December") of the run this table is compared with: the one saved with --accept, else the robot games of
    its last accepted health check. (None, why not) when there is none."""
    p = accepted_path(table)
    if os.path.isfile(p):
        return json.load(open(p)), None
    for f in sorted(os.listdir(LR.ACCEPTED)) if os.path.isdir(LR.ACCEPTED) else []:
        if not f.endswith(".json"):                      # ready/ holds the readiness references
            continue
        a = json.load(open(os.path.join(LR.ACCEPTED, f)))
        if a.get("table_name") != table or not (a.get("play") or {}).get("file"):
            continue
        name = LR.stem(a["play"]["file"])
        kept = os.path.join(LR.SHOTLAB, LR.SUMMARIES, name + ".json")
        full = LR.actual(os.path.join(LR.SHOTLAB, name + ".json"))
        if os.path.isfile(kept):
            return json.load(open(kept)), None
        if os.path.isfile(full):
            d = slim(LR.load(full))
            d["report"] = name + ".json"
            return d, None
        return None, f"the accepted run's report is gone ({name})"
    return None, "no accepted run yet (--accept makes this one it)"


def day(stamp):
    months = "January February March April May June July August September October November December".split()
    try:
        return f"{int(stamp[8:10])} {months[int(stamp[5:7]) - 1]}"
    except (ValueError, IndexError):
        return "?"


# ---------------------------------------------------------------- what changed

def t_reach(level, df):
    """How many standard errors an interval at `level` reaches with df degrees of freedom (Student's t, Hill's expansion)."""
    z = statistics.NormalDist().inv_cdf(0.5 + level / 2)
    return z + (z ** 3 + z) / (4 * df) + (5 * z ** 5 + 16 * z ** 3 + 3 * z) / (96 * df ** 2)


def resampled(a, b, fn, level=LEVEL, reps=800, seed=11):
    """(now − then, lo, hi) of fn, from resampling whole games on both sides."""
    rng = random.Random(seed)
    diffs = []
    for _ in range(reps):
        x, y = fn([a[int(rng.random() * len(a))] for _ in a]), fn([b[int(rng.random() * len(b))] for _ in b])
        if x is not None and y is not None:
            diffs.append(y - x)
    if len(diffs) < reps * 0.9:
        return None
    n = min(len(a), len(b))
    # Resampling n games spreads a mean by sqrt((n - 1) / n) too little, and few games need Student's wider reach.
    half = t_reach(level, n - 1) * statistics.stdev(diffs) * math.sqrt(n / (n - 1))
    d = fn(b) - fn(a)
    return d, d - half, d + half


def share_band(k, n, z=2.576):
    p, den = k / n, 1 + z * z / n
    mid, half = (p + z * z / (2 * n)) / den, z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / den
    return p, mid - half, mid + half


def share_change(k1, n1, k2, n2):
    """(now − then, lo, hi) for a share of games: Newcombe's interval, widened to touch zero when Fisher's exact test isn't as
    sure (Newcombe's calls 10 of 12 → 60 of 60 real, and that happens by luck in 1 of 40 runs)."""
    p1, l1, u1 = share_band(k1, n1)
    p2, l2, u2 = share_band(k2, n2)
    d = p2 - p1
    lo, hi = d - math.hypot(p2 - l2, u1 - p1), d + math.hypot(u2 - p2, p1 - l1)
    k, n = k1 + k2, n1 + n2
    ways = [math.comb(n1, i) * math.comb(n2, k - i) for i in range(max(0, k - n2), min(k, n1) + 1)]
    seen = math.comb(n1, k1) * math.comb(n2, k2)
    if sum(w for w in ways if w <= seen) > (1 - LEVEL) * math.comb(n, k):
        lo, hi = min(lo, 0.0), max(hi, 0.0)
    return d, lo, hi


def drain_rate(gs):
    m = sum(g["seconds"] for g in gs) / 60
    return sum(g["drains"] for g in gs) / m if m else None


def ball_time(gs):
    v = [g["seconds"] / g["balls"] for g in gs if g["balls"]]
    return statistics.median(v) if v else None


def by_ending(gs):
    """Games that ended by themselves, and games the clock closed: each group's size, median seconds, seconds a ball and score. A
    closed game's last ball and score are cut short, so the two aren't one kind of game."""
    out = {}
    for name, v in (("ended", [g for g in gs if g["endedBy"] != "time"]), ("closed", [g for g in gs if g["endedBy"] == "time"])):
        out[name] = dict(games=len(v), seconds=statistics.median(g["seconds"] for g in v) if v else None, ball=ball_time(v),
                         score=statistics.median(g["score"] for g in v) if v else None)
    return out


def made_share(shot):
    def f(gs):
        t = sum(g["aims"].get(shot, (0, 0))[0] for g in gs)
        return sum(g["aims"].get(shot, (0, 0))[1] for g in gs) / t if t else None
    return f


def cap(s, skill):
    """The cap a skill played under."""
    return (s.get("caps") or {}).get(skill) or s.get("maxGameSeconds")


def changes(now, then):
    """[dict(kind, skill, weight, then, now, …)] of the differences whose interval leaves out zero, and the notes a reader needs."""
    import playlab_report as R
    found, notes, compared, other_cap = [], [], 0, []
    tiers = R.TABLE_MILESTONES.get(now["table"])
    known = {o["name"]: o["text"] for o in now.get("objectives", [])}
    usable = []
    # Shots are many (30 or so) and mostly side facts: together they may raise one false alarm in 20 runs.
    shot_level = 1 - 0.05 / max(1, len({(g["skill"], s) for g in now["games"] if g["skill"] in ("advanced", "expert")
                                       for s in g["aims"] if not s.startswith(("pass@", "feed>"))}))
    for sk in SKILLS:
        a = [g for g in then["games"] if g["skill"] == sk and g["pass"] == "hz120"]
        b = [g for g in now["games"] if g["skill"] == sk and g["pass"] == "hz120"]
        if len(a) < MIN_GAMES or len(b) < MIN_GAMES:
            continue
        usable.append((sk, len(b), len(a)))
        same_cap = cap(now, sk) == cap(then, sk)
        if not same_cap:
            other_cap.append(sk)

        def add(kind, r, name="", **more):
            nonlocal compared
            if r is None:
                return
            compared += 1
            d, lo, hi = r
            if lo > 0 or hi < 0:
                found.append(dict(kind=kind, skill=sk, name=name, diff=d, lo=lo, hi=hi,
                                  weight=abs(d) / max((hi - lo) / 2, 1e-9), **more))

        add("drains", resampled(a, b, drain_rate), then=drain_rate(a), now=drain_rate(b))
        if same_cap:                 # a longer game lets a ball last longer and reach more
            add("ball", resampled(a, b, ball_time), then=ball_time(a), now=ball_time(b))
            if tiers:
                goals = [(m, names, False) for m, names in zip(R.MILESTONE_NAMES, tiers) if names]
            else:
                goals = [(o, [o], True) for o in known]
            for label, names, single in goals:
                if not any(n in known for n in names):
                    continue
                k = [sum(1 for g in gs if any(n in g["objectives"] for n in names)) for gs in (a, b)]
                add("goal", share_change(k[0], len(a), k[1], len(b)), name=label,
                    then=(k[0], len(a)), now=(k[1], len(b)), text=known.get(names[0], label) if single else None)
        if sk in ("advanced", "expert"):
            shots = {s for g in a + b for s in g["aims"] if not s.startswith(("pass@", "feed>"))}
            for s in sorted(shots):
                tried = [sum(g["aims"].get(s, (0, 0))[0] for g in gs) for gs in (a, b)]
                if min(tried) < 30:
                    continue
                f = made_share(s)
                if abs(f(b) - f(a)) >= 0.10:         # under 10 points no one would feel it
                    add("shot", resampled(a, b, f, shot_level), name=s, then=f(a), now=f(b), tried=tried)
                else:
                    compared += 1
    if other_cap:
        notes.append(f"Time per ball and milestones aren't compared for {words(other_cap)}: the games had another time limit then.")
    return found, notes, usable, compared


def words(xs):
    xs = list(xs)
    return xs[0] if len(xs) == 1 else ", ".join(xs[:-1]) + " and " + xs[-1]


GOAL_TEXT = {"hook": "start a first mode or multiball", "core": "get through the main loop", "miniWiz": "reach the mini-wizard",
             "finalWiz": "finish the final wizard"}


def per(items, fmt):
    return "; ".join(f"{c['skill']} {fmt(c['now'])}, was {fmt(c['then'])}" for c in items)


def sentences(found, limit=5):
    """One sentence per thing that changed (skills that changed the same way share it), the biggest first."""
    groups = collections.OrderedDict()
    for c in found:
        groups.setdefault((c["kind"], c["name"], c["diff"] > 0), []).append(c)
    rank = {"drains": 0, "ball": 0, "goal": 0, "shot": 1}
    out = []
    for (kind, name, up), items in sorted(groups.items(), key=lambda kv: (rank[kv[0][0]], -max(c["weight"] for c in kv[1]))):
        who = words(c["skill"] for c in items).capitalize()
        if kind == "drains":
            s = f"{who} robots lose the ball {'more' if up else 'less'} often: " + per(items, lambda v: f"{v:.2f} a minute")
        elif kind == "ball":
            s = f"A ball lasts {'longer' if up else 'less long'} for {who.lower()} robots: " + per(items, lambda v: f"{v:.0f} s")
        elif kind == "goal":
            what = items[0].get("text") or GOAL_TEXT.get(name, name)
            s = (f"{'More' if up else 'Fewer'} {who.lower()} games {GOAL_TEXT[name]}: " if name in GOAL_TEXT else
                 f"{who} games reach \"{what}\" {'more' if up else 'less'} often: ") + per(items, lambda v: f"{v[0]} of {v[1]}")
        else:
            s = f"{who} robots make {'more' if up else 'fewer'} of their {name} shots: " + per(items, lambda v: f"{100 * v:.0f}%")
        out.append(s + ".")
    return out[:limit], max(0, len(out) - limit)


# ---------------------------------------------------------------- moments

KINDS = collections.OrderedDict([
    ("offTable", "ball off the table"), ("stuck", "stuck ball"), ("speed", "impossible jump"), ("loop", "ball going round in a loop"),
    ("rattle", "ball rattling in one spot"), ("hold", "flipper holding a ball for a long time"), ("stall", "nothing happening")])


def frames(g):
    """[(t, buttons, [(x, y, upper)])] of a game's replay."""
    out = []
    for f in (g.get("replay") or "").split(";"):
        v = f.split(",")
        if len(v) >= 2:
            out.append((float(v[0]), int(v[1]), [(int(v[i]), int(v[i + 1]), v[i + 2]) for i in range(2, len(v) - 2, 3)]))
    return out


def table_edges(all_frames):
    """(left, right, top) a ball in play stays inside: where nearly all of the run's positions are, and some room."""
    xs, ys = [], []
    for fr in all_frames:
        for _, _, balls in fr[::5]:
            for x, y, _ in balls:
                xs.append(x); ys.append(y)
    if not xs:
        return None
    xs.sort(); ys.sort()
    q = lambda v, p: v[min(len(v) - 1, int(p * len(v)))]
    return q(xs, 0.002) - 40, q(xs, 0.998) + 40, q(ys, 0.998) + 60


FASTEST = 4000         # pt/s: no flip or kick comes near it (Grand Tour's hardest reach 3,500)


def line_up(old, new, reach):
    """[(i, j)]: which ball of the frame before is which now. The table lists its balls in the same order every time, so the
    pairs may not cross; as many as possible that are within reach, and then the least movement. (Pairing each with the
    nearest one mixed up balls that passed each other in multiball.)"""
    n, m = len(old), len(new)
    best = [[(0, 0.0, None)] * (m + 1) for _ in range(n + 1)]       # (pairs × -1, movement, how)
    for i in range(1, n + 1):
        best[i][0] = (0, 0.0, "old")
    for j in range(1, m + 1):
        best[0][j] = (0, 0.0, "new")
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            a, b = best[i - 1][j], best[i][j - 1]
            opts = [(a[0], a[1], "old"), (b[0], b[1], "new")]
            d = math.hypot(old[i - 1][0] - new[j - 1][0], old[i - 1][1] - new[j - 1][1])
            if d <= reach:
                c = best[i - 1][j - 1]
                opts.append((c[0] - 1, c[1] + d, "both"))
            best[i][j] = min(opts, key=lambda o: o[:2])
    out, i, j = [], n, m
    while i and j:
        how = best[i][j][2]
        if how == "both":
            out.append((i - 1, j - 1)); i -= 1; j -= 1
        elif how == "old":
            i -= 1
        else:
            j -= 1
    return out


def follow(fr):
    """The balls one by one: ([track], [jump]). A track is [(t, x, y, buttons)]. When in one step one ball is gone and another
    is somewhere out of its reach, that is a jump: (t, from, to, pt/s)."""
    live, done, jumps = [], [], []
    last_t = None
    for t, btn, balls in fr:
        dt = max(0.05, t - last_t) if last_t is not None else 0.1
        last_t = t
        if len(live) == 1 == len(balls) and abs(live[0][-1][1] - balls[0][0]) + abs(live[0][-1][2] - balls[0][1]) <= FASTEST * dt:
            live[0].append((t, balls[0][0], balls[0][1], btn))      # nearly every frame
            continue
        was = [tr[-1][1:3] for tr in live]
        pairs = line_up(was, balls, FASTEST * dt)
        came = {j: i for i, j in pairs}
        lost = [i for i in range(len(live)) if i not in came.values()]
        new = [j for j in range(len(balls)) if j not in came]
        if len(lost) == 1 == len(new):
            a, b = was[lost[0]], balls[new[0]][:2]
            jumps.append((t, a, b, math.hypot(a[0] - b[0], a[1] - b[1]) / dt))
        done += [live[i] for i in lost]
        live = [(live[came[j]] if j in came else []) for j in range(len(balls))]
        for tr, (x, y, _) in zip(live, balls):
            tr.append((t, x, y, btn))
    return done + live, jumps


def loops(tr):
    """[(from, to, seconds a round, rounds, (x, y))]: the ball flies the same way round again and again, within 25 pt."""
    out, n, i = [], len(tr), 0
    seen = collections.defaultdict(list)
    NEAR, busy = 25, -1
    for k in range(0, n, 2):
        t, x, y, _ = tr[k]
        cell = (x // NEAR, y // NEAR)
        if k > busy:
            for p in sorted({p for cx in (-1, 0, 1) for cy in (-1, 0, 1) for p in seen[(cell[0] + cx, cell[1] + cy)]}, reverse=True):
                lag = k - p
                if lag < 6:
                    continue
                if lag > 100:
                    break
                if k - 3 * lag < 0:
                    continue
                if all(abs(tr[k - m][1] - tr[k - m - lag][1]) <= NEAR and abs(tr[k - m][2] - tr[k - m - lag][2]) <= NEAR
                       for m in range(0, 2 * lag, 2)):
                    round_ = tr[k - lag:k + 1]
                    w = max(q[1] for q in round_) - min(q[1] for q in round_)
                    h = max(q[2] for q in round_) - min(q[2] for q in round_)
                    if math.hypot(w, h) < 90:           # that small it is a rattle or a cradle
                        continue
                    e = k
                    while e + 1 < n and abs(tr[e + 1][1] - tr[e + 1 - lag][1]) <= NEAR and abs(tr[e + 1][2] - tr[e + 1 - lag][2]) <= NEAR:
                        e += 1
                    s = k - 3 * lag
                    out.append((tr[s][0], tr[e][0], lag / 10, (e - s) / lag, (round(statistics.mean(q[1] for q in round_)),
                                                                             round(statistics.mean(q[2] for q in round_)))))
                    busy = e
                    break
        seen[cell].append(k)
    return out


def boxed(tr, box, least):
    """[(i, j)]: the longest stretches of at least `least` seconds in which the ball stays inside a box of that size."""
    out, i, n = [], 0, len(tr)
    while i < n:
        x0 = x1 = tr[i][1]; y0 = y1 = tr[i][2]
        j = i
        while j + 1 < n:
            x, y = tr[j + 1][1], tr[j + 1][2]
            if max(x1, x) - min(x0, x) > box or max(y1, y) - min(y0, y) > box:
                break
            x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, y), max(y1, y)
            j += 1
        if tr[j][0] - tr[i][0] >= least:
            out.append((i, j))
            i = j + 1
        else:
            # Skip to the first point that is outside the box around the new end: anything before it can't do better by much.
            i += max(1, (j - i) // 4)
    return out


def moments(d):
    """[dict(kind, game, skill, at, seconds, x, y, text)], every one found, worst kind first and longest first."""
    games = d.get("games", [])
    all_fr = [frames(g) for g in games]
    edges = table_edges(all_fr)
    flippers = [f for f in d.get("flippers", []) if "pivot" in f]
    plunger = next((fr[0][2][0][:2] for fr in all_fr if fr and fr[0][2]), None)
    found, jumps, rests = [], [], collections.defaultdict(set)

    for gi, (g, fr) in enumerate(zip(games, all_fr)):
        num, mine = g.get("number") or gi + 1, []

        def add(kind, at, secs, x, y, text):
            mine.append(dict(kind=kind, game=num, skill=g.get("skill", "?"), at=round(at, 1), seconds=round(secs, 1), x=x, y=y, text=text))

        for inc in g.get("incidents", []):
            kind = "offTable" if inc["kind"] == "offTable" else "stuck"
            add(kind, inc.get("time", 0), 0, round(inc["x"]), round(inc["y"]),
                {"offTable": "the table's watchdog put it back", "atRest": "lay still for 10 s or more"}.get(inc["kind"], "freed by the table's watchdog")
                + (Y.short(Y.words(inc["stop"], "")) if inc.get("stop") else ""))
        if not fr:
            found += mine
            continue
        tracks, js = follow(fr)
        for t, a, b, v in js:
            jumps.append((gi, num, g.get("skill", "?"), t, a, b, v))
        for tr in tracks:
            # Off the table: three frames running outside the edges (a drain leaves at the bottom, inside them).
            k = 0
            while k < len(tr):
                if tr[k][1] < edges[0] or tr[k][1] > edges[1] or tr[k][2] > edges[2]:
                    e = k
                    while e + 1 < len(tr) and (tr[e + 1][1] < edges[0] or tr[e + 1][1] > edges[1] or tr[e + 1][2] > edges[2]):
                        e += 1
                    if e - k >= 2:
                        # Where it was a moment before: that's where it went through.
                        w = tr[max(0, k - 1)]
                        side = "left" if tr[k][1] < edges[0] else "right" if tr[k][1] > edges[1] else "top"
                        add("offTable", tr[k][0], tr[e][0] - tr[k][0], w[1], w[2], f"went through the {side} side and never came back" if e == len(tr) - 1
                            else f"left over the {side} and came back")
                    k = e + 1
                else:
                    k += 1
            for s, e, every, n, at in loops(tr):
                if e - s >= 6:
                    add("loop", s, e - s, at[0], at[1], f"the same way round {n:.0f} times, {every:.1f} s each")
            for i, j in boxed(tr, 70, 4):
                part = tr[i:j + 1]
                secs = part[-1][0] - part[0][0]
                x, y = round(statistics.median(q[1] for q in part)), round(statistics.median(q[2] for q in part))
                if plunger and abs(x - plunger[0]) < 25 and abs(y - plunger[1]) < 60:
                    continue
                run = sum(math.hypot(q[1] - p[1], q[2] - p[2]) for p, q in zip(part, part[1:]))
                held = sum(1 for q in part if q[3]) / len(part)
                near = any(math.hypot(x - f["pivot"][0], y - f["pivot"][1]) < f["length"] + 30 for f in flippers)
                if run / secs > 120 and not near:
                    add("rattle", part[0][0], secs, x, y, f"{run / secs:.0f} pt/s without leaving a 70 pt box")
                elif near and held > 0.8 and secs >= 8:
                    add("hold", part[0][0], secs, x, y, "on a raised flipper")
                elif run / secs < 5 and secs >= 10:
                    rests[(round(x / 15), round(y / 15))].add(gi)
        # Nothing happening: for 25 s no ball leaves its own 120 pt box.
        quiet = [(k, tr[i][0], tr[j][0], tr[i][1], tr[i][2]) for k, tr in enumerate(tracks) for i, j in boxed(tr, 120, 25)]
        for k, s, e, x, y in quiet:
            if plunger and abs(x - plunger[0]) < 25 and abs(y - plunger[1]) < 60:
                continue
            others = [o for o, tr in enumerate(tracks) if o != k and tr[0][0] < e - 2 and tr[-1][0] > s + 2]
            if all(any(q[0] == o and q[1] <= max(s, tracks[o][0][0]) + 3 and q[2] >= min(e, tracks[o][-1][0]) - 3 for q in quiet) for o in others):
                add("stall", s, e - s, x, y, "no ball leaves its corner")
        found += mine

    # A jump is the table's own when it does the same one again (a scoop to its exit, a drain to the plunger).
    def same(a, b):
        return math.hypot(a[4][0] - b[4][0], a[4][1] - b[4][1]) < 60 and math.hypot(a[5][0] - b[5][0], a[5][1] - b[5][1]) < 60
    for j in jumps:
        # Not a jump: one ball drained in the same step in which another one is served or let out of a hole.
        served = plunger and abs(j[5][0] - plunger[0]) < 25
        drained = any(abs(dr.get("at", -9) - j[3]) <= 1.5 for dr in games[j[0]].get("drains", []))
        if served or drained or j[6] <= FASTEST or sum(1 for o in jumps if same(j, o)) >= 3:
            continue
        found.append(dict(kind="speed", game=j[1], skill=j[2], at=round(j[3], 1), seconds=0, x=j[4][0], y=j[4][1],
                          text=f"to ({j[5][0]}, {j[5][1]}) in one step, {j[6]:,.0f} pt/s"))

    order = list(KINDS)
    # The same seconds under two names: keep the worse one.
    found.sort(key=lambda m: (order.index(m["kind"]), -m["seconds"]))
    out = []
    for m in found:
        end = m["at"] + max(m["seconds"], 1)
        if not any(o["game"] == m["game"] and o["kind"] != "speed" and o["at"] - 2 <= end and m["at"] - 2 <= o["at"] + max(o["seconds"], 1)
                   and math.hypot(o["x"] - m["x"], o["y"] - m["y"]) < 150 for o in out):
            out.append(m)
    return out


def grouped(ms):
    """The moments of one kind at one place (40 pt) together, so a list isn't one pocket ten times over."""
    out = []
    for m in ms:
        for g in out:
            if g[0]["kind"] == m["kind"] and math.hypot(g[0]["x"] - m["x"], g[0]["y"] - m["y"]) < 40:
                g.append(m)
                break
        else:
            out.append([m])
    order = list(KINDS)
    return sorted(out, key=lambda g: (order.index(g[0]["kind"]), -len(g), -g[0]["seconds"]))


def command(m, report, replayable):
    start = max(0, int(m["at"]) - 5)
    if replayable:
        return f"python3 tools/lab_replay_game.py {report} {m['game']} --show --from {start}"
    return f"python3 tools/lab_replay.py {report} --game {m['game']} --at {m['at'] + min(m['seconds'], 5) + 1:.0f} --window 8 --html"


# ---------------------------------------------------------------- the text

def build_name(s):
    return ((s.get("build") or {}).get("id") or "?").split(" · ")[0]


def brief(d, path, base=None, limit=5, show=8, watch=True):
    """dict(title, intro, changes, notes, moments): everything the report opens with, as text."""
    now = d if d.get("summary") else slim(d)
    why = None
    if base is None:
        base, why = baseline(now["table"])
    intro, lines, notes = [], [], []
    over = (now["build"].get("overrides") or {})
    if over:
        intro.append("A what-if run, not the table as it is: " + ", ".join(f"{k}={v:g}" for k, v in sorted(over.items())) + ".")
    if base is None:
        intro.append(f"Nothing to compare with: {why}.")
    elif LR.stem(os.path.basename(base.get("report", ""))) == LR.stem(os.path.basename(path)):
        intro.append("This is the accepted run itself.")
    else:
        found, notes, usable, compared = changes(now, base)
        if not usable:
            intro.append(f"Not compared with the accepted run of {day(base['date'])}: that takes {MIN_GAMES} games of a skill in both.")
        else:
            counts = {(n, m) for _, n, m in usable}
            games = f"{words(sk for sk, _, _ in usable)}, {usable[0][1]} games against {usable[0][2]}" \
                    + (" each" if len(usable) > 1 else "") if len(counts) == 1 else \
                "games: " + ", ".join(f"{sk} {n} against {m}" for sk, n, m in usable)
            intro.append(f"Compared with the accepted run of {day(base['date'])} ({games}):")
            lines, more = sentences(found, limit)
            if not lines:
                lines = [f"No real change in any of the {compared} things compared (drains, time per ball, milestones, shots made)."]
            if more:
                notes.insert(0, f"{more} smaller change{'s' if more > 1 else ''} not shown.")
            if build_name(now) != build_name(base):
                notes.append(f"Table and robots may both have changed in between (build {build_name(base)} → {build_name(now)}).")
            few = min(m for _, _, m in usable)
            if few < 24:
                notes.append(f"The accepted run has only {few} games a skill, so smaller changes can't be told from luck.")
    ms = [] if not watch else d["moments"] if d.get("summary") and "moments" in d else moments(d)
    replayable = bool(d.get("games")) and bool(d["games"][0].get("ownLaunch")) and bool(now["build"].get("arguments"))
    rel = os.path.relpath(os.path.abspath(path), ROOT) if os.path.abspath(path).startswith(ROOT) else \
        os.path.join("ShotLab", os.path.basename(path))
    rows = []
    groups = grouped(ms)
    for g in groups[:show]:
        m = g[0]
        others = sorted({o["game"] for o in g} - {m["game"]})
        text = f"{KINDS[m['kind']].capitalize()} at ({m['x']}, {m['y']}), game {m['game']} ({m['skill']}), {m['at']:.0f} s in" \
               + (f", for {m['seconds']:.0f} s" if m["seconds"] >= 2 else "") + f": {m['text']}."
        if len(g) > 1:
            text += f" {len(g)} times" + (f" in all, also in game{'s' if len(others) > 1 else ''} {', '.join(map(str, others[:6]))}"
                                          + (" …" if len(others) > 6 else "") if others else " in that game") + "."
        rows.append((text, command(m, rel, replayable)))
    count = collections.Counter(m["kind"] for m in ms)
    head = ", ".join(f"{count[k]} × {KINDS[k]}" for k in KINDS if count[k]) if ms else ""
    return dict(intro=intro, changes=lines, notes=notes, moments=rows, moments_head=head, hidden=max(0, len(groups) - show),
                all_moments=ms, slings=slings(d) if watch else [])


def slings(d):
    """Which sling was behind the drains, in lines (tools/slinglab.py). Nothing where the table's walls were never written down."""
    walls = os.path.join(ROOT, "ShotLab", f"walls-{d.get('layout')}.json")
    if not d.get("games") or not os.path.isfile(walls):
        return []
    try:
        import slinglab as SL
        with open(walls) as f:
            w = SL.L.Walls(json.load(f))
        t = SL.Table(w, [])
        return SL.games_words(*SL.drains_of(d, t.pairs, t.r)) + ["Whether a flipper could have saved them: tools/slinglab.py <table> --games"]
    except (SystemExit, Exception) as ex:                # a table with no slings, or numpy missing
        return [] if isinstance(ex, SystemExit) else [f"(not counted: {type(ex).__name__}: {ex})"]


def changes_text(d, path):
    """The changes of one table as lines for a page about several."""
    try:
        b = brief(d, path, limit=3, watch=False)
    except Exception as ex:
        return [f"{d.get('table', '?')}: no comparison ({type(ex).__name__}: {ex})"]
    return [f"{d['table']}: {s}" for s in (b["changes"] or [" ".join(b["intro"])])]


def print_brief(b, path):
    print("WHAT CHANGED")
    for s in b["intro"]:
        print("  " + s)
    for i, s in enumerate(b["changes"], 1):
        print(f"  {i}. {s}" if len(b["changes"]) > 1 else f"  {s}")
    for s in b["notes"]:
        print(f"  ({s})")
    if b["slings"]:
        print("\nSLINGS AND DRAINS")
        for s in b["slings"]:
            print("  " + s)
    print("\nMOMENTS TO WATCH" + (f" ({b['moments_head']})" if b["moments_head"] else ""))
    if not b["moments"]:
        print("  None: no loops, rattles, stuck balls, stalls, long holds, balls off the table or impossible jumps.")
    for text, cmd in b["moments"]:
        print(f"  • {text}\n      {cmd}")
    if b["hidden"]:
        print(f"  … and {b['hidden']} more places: python3 tools/playlab_brief.py {os.path.relpath(path)} --moments 50")


def html_brief(b):
    import html
    e = html.escape
    h = ["<h2>What changed</h2><div class='panel'>" + "".join(f"<p>{e(s)}</p>" for s in b["intro"])]
    if b["changes"]:
        h.append("<ol>" + "".join(f"<li>{e(s)}</li>" for s in b["changes"]) + "</ol>")
    h.append("".join(f"<div class='small'>{e(s)}</div>" for s in b["notes"]) + "</div>")
    if b["slings"]:
        h.append("<h2>Slings and drains</h2><div class='panel'>" + "".join(f"<p>{e(s)}</p>" for s in b["slings"]) + "</div>")
    h.append(f"<h2>Moments to watch</h2><div class='panel'><div class='small'>{e(b['moments_head'] or 'none found')}</div>")
    if b["moments"]:
        h.append("<ul>" + "".join(f"<li>{e(t)}<br><code class='small'>{e(c)}</code></li>" for t, c in b["moments"]) + "</ul>")
    h.append("</div>")
    return "".join(h)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("report")
    ap.add_argument("--base", help="compare with this report (or summary) instead of the accepted run")
    ap.add_argument("--moments", type=int, default=8, metavar="N", help="places to list (default 8)")
    ap.add_argument("--accept", action="store_true", help="make this the run later ones are compared with")
    a = ap.parse_args()
    d = LR.load(a.report)
    base = None
    if a.base:
        base = LR.load(a.base)
        base = base if base.get("summary") else dict(slim(base), report=os.path.basename(a.base))
    print_brief(brief(d, a.report, base, show=a.moments), a.report)
    if a.accept:
        if (d.get("build") or {}).get("overrides"):
            sys.exit("Not accepted: a what-if run isn't the table as it is")
        few = collections.Counter(g.get("skill") for g in d["games"])
        if min(few.values()) < MIN_GAMES:
            sys.exit(f"Not accepted: it needs {MIN_GAMES} games of each skill, this has {dict(few)}")
        s = d if d.get("summary") else slim(d)
        s = dict(s, report=os.path.basename(LR.stem(a.report)) + ".json")
        s.pop("moments", None)
        out = accepted_path(d["table"])
        with open(out, "w") as f:
            json.dump(s, f, separators=(",", ":"))
        print(f"\nAccepted: {d['table']} is now compared with this run ({os.path.relpath(out, ROOT)})")


if __name__ == "__main__":
    main()
