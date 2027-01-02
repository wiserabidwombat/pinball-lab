#!/usr/bin/env python3
"""Pinball Lab · how hard is each room or floor, for each kind of player? Robot games in one room (or floor) at a time.

    tools/playlab_rooms.py neon                      # 10 games a room and skill, then the page
    tools/playlab_rooms.py alive --games 30
    tools/playlab_rooms.py neon --rooms Whack,Word   # only these
    tools/playlab_rooms.py neon --into <folder>      # go on with a run that was stopped: rooms already played are kept
    tools/playlab_rooms.py neon --page <folder>      # only make the page again

Neon: every cell of the maze is the same room (NL_FILL). 9 to Alive: all six middle floors are the same (-ntaOrder) and the games start on
the fourth floor; the Lobby is played from a normal start and the Roof in a building of its own. Nothing in the table's files changes.
A filled maze still ends in its real Core; balls played there don't count for the room being measured.

A visit is from the ball coming into the room until it leaves. It is cleared when the ball leaves by an exit (the Core: the breach; the Roof:
the escape multiball). Otherwise the ball drained: it dropped a floor, was saved, or was lost. Visits still going when the game ended aren't counted.
Everything is from the robot players, so compare rooms and skills with each other; the numbers aren't a real player's chances.

The games run on the Mac through tools/playlab_mac.py, two at a time, and only while tools/lab_load.py sees room for them.
Environment: PLAY_MAC (build/play_mac_rooms), SKIP_BUILD=1, SEED (20270101), CAP (300 seconds a game).
"""
import argparse, collections, datetime, glob, html, json, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LAB = os.path.join(ROOT, "ShotLab")
SKILLS = ("beginner", "intermediate", "advanced", "expert")
NEON = ("Vault", "Switchyard", "GravityWell", "PowerRing", "Sentinel", "Lock", "Bumper", "Whack", "Word", "Toll", "Stream", "Core")
ALIVE = ("lobby", "cubicle", "server", "conference", "break", "copy", "hr", "mail", "cafeteria", "gym", "exec", "roof")
NAMES = dict(Vault="Data Vault", GravityWell="Gravity Well", PowerRing="Power Ring", Whack="Whack-a-Mole", Bumper="Bumper Cluster", Toll="Toll Gate",
             Stream="Data Stream", lobby="Lobby", cubicle="Cubicle Farm", server="Server Room", conference="Conference Room", copy="Copy Room", hr="HR",
             mail="Mailroom", cafeteria="Cafeteria", gym="Gym", exec="Executive Suite", roof="Roof", **{"break": "Break Room"})
TABLES = dict(neon=("Neon Labyrinth", "room", NEON), alive=("9 to Alive", "floor", ALIVE))
ARRIVALS = {"fromBelow", "fromAbove", "fromLeft", "fromRight"}
GOALS = dict(Core="coreBreach", roof="escape")           # no exit: this is what clears it
PIVOT_Y, OUTLANES = 200, (201, 399)                       # the shared cell's flippers (NlCellLayout): outside their pivots = an outlane
START = 3


def setup(table, room):
    """(environment, app arguments) that fill the table with one room."""
    more = ["-playlab-timeline", "1"]
    if table == "neon":
        return dict(NL_FILL=room), more
    if room == "roof":
        return {}, more + ["-ntaRoofOnly"]
    if room == "lobby":                                   # which floor lies above makes no difference: only floor 0 is read
        return {}, more + ["-ntaOrder", "cubicle"]
    return {}, more + ["-ntaOrder", ",".join([room] * 6), "-playlab-cell", str(START)]


def wanted_floor(table, room, floor):
    """Whether the ball is in the room that is being measured."""
    return table == "neon" or room == "roof" or (floor == 0 if room == "lobby" else 1 <= floor <= 6)


def why_lost(game, at):
    """Where the drain nearest `at` seconds went: "outlane", "middle", or None when none was recorded."""
    near = min(game["drains"], key=lambda d: abs(d["at"] - at), default=None)
    if near is None or abs(near["at"] - at) > 2.5:
        return None
    x = near["x"]
    path = near.get("path") or []
    for a, b in zip(path, path[1:]):                      # the last time it went down past the pivots
        if a[1] >= PIVOT_Y > b[1]:
            x = a[0] + (b[0] - a[0]) * (a[1] - PIVOT_Y) / (a[1] - b[1])
    return "middle" if OUTLANES[0] <= x <= OUTLANES[1] else "outlane"


def visits(game, table, room):
    """Every visit to the measured room: dict(seconds, end, why). end: cleared, dropped, saved, lost, rescued or unfinished."""
    floor, now, out, goal = 0, None, [], GOALS.get(room)
    across, core, moved = 0, None, True                                # Neon: the cell, counted from the start, and where the real Core turned out to be
    rescues = [i["time"] for i in game["incidents"]]

    def close(at, end):
        nonlocal now
        if now is None:
            return
        start, where = now
        now = None
        if wanted_floor(table, room, where[0]) and (goal or where != core):
            out.append(dict(seconds=at - start, end=end, why=why_lost(game, at) if end in ("dropped", "saved", "lost") else None))

    last = 0
    for line in game.get("timeline") or []:
        t, name = line.split(" ", 1)
        t = float(t)
        if name == "debugSkip":
            floor, now = START, None
        elif name in ARRIVALS:
            if now is not None:                           # it is back without having left: lost, or taken out by the watchdog
                # The drain was about a second (Neon: up to 3) before the new ball came in.
                hurt = [d["at"] for d in game["drains"] if now[0] <= d["at"] <= t + 0.5]
                if any(now[0] - 1 <= r <= t and t - r < 4 for r in rescues):
                    close(t, "rescued")
                else:
                    close(hurt[-1] if hurt else t, "lost")
            if table == "neon" and not moved:             # Neon's next ball always starts in the first cell
                floor = across = 0
            now, moved = (t, (floor, across)), False
        elif name == "core":                              # said after the move into it, before the ball is in
            core = (floor, across)
        elif name in ("cellLeft", "cellRight"):
            across, moved = across + (1 if name == "cellRight" else -1), True
        elif goal and name == goal:
            close(t, "cleared")
        elif name in ("exitLeft", "exitTop", "exitRight"):
            close(t, "cleared" if not goal else "unfinished")
        elif name == "floorUp":
            floor, moved = floor + 1, True
        elif name == "floorDown":
            close(t, "dropped")
            floor, moved = floor - 1, True
        elif name == "ballSave":
            close(t, "saved")
            moved = True                                  # back into the same cell
        elif name == "nextBuilding":
            floor, now = 0, None
        last = t
    if now is not None:
        close(game["seconds"], "lost" if game["endedBy"] == "gameOver" else "unfinished")
    return out


def measure(games, table, room):
    out = {}
    for skill in SKILLS:
        some = [g for g in games if g["skill"] == skill]
        v = [x for g in some for x in visits(g, table, room)]
        ends = collections.Counter(x["end"] for x in v)
        drained = [x for x in v if x["end"] in ("dropped", "saved", "lost")]
        done, cleared = len(drained) + ends["cleared"], [x["seconds"] for x in v if x["end"] == "cleared"]
        why = collections.Counter(x["why"] for x in drained)
        out[skill] = dict(games=len(some), visits=done, cleared=ends["cleared"], dropped=ends["dropped"], saved=ends["saved"], lost=ends["lost"],
                          unfinished=ends["unfinished"], ballsLost=ends["lost"] / len(some) if some else 0,
                          secondsToClear=sorted(cleared)[len(cleared) // 2] if cleared else None,
                          minutes=sum(x["seconds"] for x in v) / 60, outlane=why["outlane"], middle=why["middle"], unknown=why[None],
                          stuck=sum(1 for g in some for i in g["incidents"] if i["kind"] == "stuck"), offTable=sum(1 for g in some for i in g["incidents"] if i["kind"] != "stuck"),
                          tilts=sum(g["tilts"] for g in some))
    return out


def wilson(k, n):
    if not n:
        return 0, 1
    z, p = 1.96, k / n
    mid, half = p + z * z / (2 * n), z * (p * (1 - p) / n + z * z / (4 * n * n)) ** 0.5
    return max(0, (mid - half) / (1 + z * z / n)), min(1, (mid + half) / (1 + z * z / n))


def shade(k, n):
    if n < 5:
        return "few"
    return ("h1", "h2", "h3", "h4", "h5")[min(4, int(5 * k / n))]


def notes(room, by):
    """What stands out, in plain words."""
    out = []
    total = collections.Counter()
    for c in by.values():
        for k in ("visits", "cleared", "outlane", "middle", "stuck", "offTable"):
            total[k] += c[k]
    lo, hi = by["beginner"], by["expert"]
    if lo["visits"] >= 5 and hi["visits"] >= 5:
        a, b = wilson(lo["cleared"], lo["visits"]), wilson(hi["cleared"], hi["visits"])
        if a[0] <= b[1] and b[0] <= a[1]:
            out.append("experts don't clear it clearly more often than beginners")
    d = total["outlane"] + total["middle"]
    if d >= 10 and max(total["outlane"], total["middle"]) >= 0.75 * d:
        out.append(f"{100 * max(total['outlane'], total['middle']) / d:.0f}% of drains go {'down the outlanes' if total['outlane'] > total['middle'] else 'between the flippers'}")
    if total["stuck"]:
        out.append(f"{total['stuck']} stuck ball{'s' * (total['stuck'] > 1)}")
    if total["offTable"]:
        out.append(f"{total['offTable']} off the table")
    slow = [s for s in SKILLS if by[s]["secondsToClear"] and by[s]["secondsToClear"] > 90]
    if slow:
        out.append("over 90 seconds to clear for " + ", ".join(slow))
    return out


STYLE = """:root{color-scheme:light dark;--bg:#fff;--ink:#1c1c1e;--dim:#66666c;--line:#dededf;--h1:#f4b9b2;--h2:#f8d9b4;--h3:#f6eeb5;--h4:#d3ebc0;--h5:#a9dbb5}
@media(prefers-color-scheme:dark){:root{--bg:#151517;--ink:#ececef;--dim:#b4b4bc;--line:#333338;--h1:#6b2a25;--h2:#69451c;--h3:#5a5218;--h4:#35541f;--h5:#1d5a33}}
body{font:15px/1.45 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--ink);max-width:1120px;margin:0 auto;padding:24px 16px 60px}h1{margin:0 0 4px;font-size:26px}h2{font-size:18px;margin:32px 0 8px}
p{max-width:75ch}.dim,small{color:var(--dim);font-size:13px}.wide{overflow-x:auto}table{border-collapse:separate;border-spacing:3px;width:100%;min-width:760px}th{text-align:left;font-size:13px;color:var(--dim);padding:4px 8px}
td{padding:7px 9px;border-radius:5px;vertical-align:top;font-variant-numeric:tabular-nums}td.t{font-weight:600}td b{font-size:18px}td small{display:block;color:inherit;opacity:.85}
.h1{background:var(--h1)}.h2{background:var(--h2)}.h3{background:var(--h3)}.h4{background:var(--h4)}.h5{background:var(--h5)}.few{box-shadow:inset 0 0 0 1px var(--line);color:var(--dim)}
.key span{display:inline-block;padding:2px 9px;border-radius:5px;margin:0 6px 4px 0;font-size:13px}"""


def page(folder):
    d = json.load(open(os.path.join(folder, "rooms.json")))
    title, kind, order = TABLES[d["table"]]
    e, rooms = html.escape, d["rooms"]
    share = lambda c: c["cleared"] / c["visits"] if c["visits"] else 0
    mean = lambda by: sum(share(by[s]) for s in SKILLS) / 4
    names = sorted((r for r in order if r in rooms), key=lambda r: mean(rooms[r]))
    n = max(c["games"] for by in rooms.values() for c in by.values())
    day = datetime.datetime.strptime(d["date"], "%Y-%m-%dT%H-%M-%SZ").replace(tzinfo=datetime.timezone.utc).astimezone().strftime("%-d %B %Y")
    out = [f"<!doctype html><html lang='en'><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'><title>{e(title)}: how hard is each {kind}?</title><style>{STYLE}</style>",
           f"<h1>{e(title)}: how hard is each {kind}?</h1><p class='dim'>{day} · {n} robot games for each {kind} and skill · {e(re.sub(r'dirty: [^ ]+', 'with uncommitted changes', d['build']))}</p>",
           f"<p>The big number is how often the robot cleared the {kind} once its ball came in. Hardest first. Under it: the middle time a clear took, and balls lost a game.</p>",
           "<p class='key'>" + "".join(f"<span class='{c}'>{t}</span>" for c, t in (("h1", "under 20%"), ("h2", "20–39%"), ("h3", "40–59%"), ("h4", "60–79%"), ("h5", "80% or more"), ("few", "under 5 visits"))) + "</p>",
           f"<div class='wide'><table><tr><th>{kind.capitalize()}" + "".join(f"<th>{s.capitalize()}" for s in SKILLS) + "<th>What stands out</tr>"]
    for r in names:
        by = rooms[r]
        out.append(f"<tr><td class='t'>{e(NAMES.get(r, r))}")
        for s in SKILLS:
            c = by[s]
            lo, hi = wilson(c["cleared"], c["visits"])
            big = f"<b>{100 * share(c):.0f}%</b>" if c["visits"] else "<b>–</b>"
            took = f"{c['secondsToClear']:.0f} s to clear" if c["secondsToClear"] is not None else "never cleared"
            out.append(f"<td class='{shade(c['cleared'], c['visits'])}'>{big}<small>{took} · {c['ballsLost']:.1f} lost</small><small>{c['cleared']} of {c['visits']} visits ({100 * lo:.0f}–{100 * hi:.0f}%)</small>")
        out.append(f"<td>{e('; '.join(notes(r, by))) or '<span class=dim>nothing</span>'}</tr>")
    out.append("</table></div><h2>How balls were lost, and stuck balls</h2><p class='dim'>Every drain counts here: a dropped floor, a saved ball or a lost one.</p>"
               f"<div class='wide'><table><tr><th>{kind.capitalize()}<th>Drains<th>Outlanes<th>Between the flippers<th>Not recorded<th>Dropped a floor<th>Saved<th>Lost<th>Stuck<th>Not finished</tr>")
    for r in names:
        t = collections.Counter()
        for c in rooms[r].values():
            t.update({k: c[k] for k in ("outlane", "middle", "unknown", "dropped", "saved", "lost", "stuck", "unfinished")})
        drains = t["dropped"] + t["saved"] + t["lost"]
        pc = lambda k: f"{100 * t[k] / drains:.0f}%" if drains else "–"
        out.append(f"<tr><td class='t'>{e(NAMES.get(r, r))}<td>{drains}<td>{pc('outlane')}<td>{pc('middle')}<td>{pc('unknown')}<td>{t['dropped']}<td>{t['saved']}<td>{t['lost']}<td>{t['stuck']}<td>{t['unfinished']}</tr>")
    how = ("Every cell of the maze was the same room, so a ball that left one came straight into the next." if d["table"] == "neon" else
           "All six middle floors were the same and games started on the fourth floor with the horde in the basement. The Lobby was played from a normal start, the Roof in a building of its own.")
    out.append(f"</table></div><h2>How to read this</h2><ul><li>{how}</li><li>Cleared means the ball left by an exit. {'The Core has none: there it is the breach.' if d['table'] == 'neon' else 'The Roof has none: there it is starting the escape.'}</li>"
               f"<li>The range in brackets is how far luck alone could move the number. With {n} games a cell it is wide, and visits in one game aren't independent, so the real range is wider still.</li>"
               + ("<li>Balls lost a game counts only the ones lost on that floor. A ball that drops from a middle floor and is lost lower down isn't in it.</li>" if d["table"] == "alive" else "") +
               f"<li>Games stop after {d['cap']} seconds. Visits still going then are left out, which makes a slow {kind} look a little easier than it is.</li>"
               "<li>These are robots. They show which rooms are harder than others and whether skill pays, not a real player's chances.</li></ul></html>")
    path = os.path.join(folder, "index.html")
    open(path, "w").write("".join(out))
    return path, names


def newest(table):
    """The newest finished difficulty run of a table, for the readiness page: (folder name, rooms.json) or None."""
    for f in sorted(glob.glob(os.path.join(LAB, f"rooms-{table}-2*", "rooms.json")), reverse=True):
        with open(f) as src:
            d = json.load(src)
        if set(d["rooms"]) == set(TABLES[table][2]):
            return os.path.basename(os.path.dirname(f)), d


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table", choices=TABLES)
    ap.add_argument("--games", type=int, default=10, help="a room and skill")
    ap.add_argument("--rooms", default="")
    ap.add_argument("--into", default="")
    ap.add_argument("--page", default="", help="make this run's page again, from its games")
    a = ap.parse_args()
    _, kind, order = TABLES[a.table]
    rooms = a.rooms.split(",") if a.rooms else list(order)
    if set(rooms) - set(order):
        ap.error(f"no such {kind}: {', '.join(sorted(set(rooms) - set(order)))} (there are {', '.join(order)})")
    folder = os.path.abspath(a.page or a.into or os.path.join(LAB, f"rooms-{a.table}-{time.strftime('%Y-%m-%dT%H-%M-%SZ', time.gmtime())}"))
    os.makedirs(folder, exist_ok=True)
    env = dict(os.environ, SEED=os.environ.get("SEED") or "20270101", CAP=os.environ.get("CAP") or "300", PLAY_MAC=os.environ.get("PLAY_MAC") or os.path.join(ROOT, "build/play_mac_rooms"))
    env.pop("NL_FILL", None)
    stopped = None
    for r in rooms if not a.page else ():
        sub = os.path.join(folder, r)
        if glob.glob(os.path.join(sub, "playlab-*.json")):
            continue
        os.makedirs(sub, exist_ok=True)
        more, args = setup(a.table, r)
        t0 = time.time()
        p = subprocess.run([sys.executable, "tools/playlab_mac.py", a.table, "--games", str(a.games)], cwd=ROOT, env=dict(env, SHOTLAB=sub, EXTRA_ARGS=" ".join(args), **more),
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        said = [l for l in p.stdout.splitlines() if l.strip()] or ["nothing printed"]
        print(f"▶ {NAMES.get(r, r)}: " + (next((l[2:] for l in said if "of play in" in l), said[-1])) + f" ({(time.time() - t0) / 60:.1f} min)", flush=True)
        if p.returncode:
            stopped = said[-1]
            break
        env["SKIP_BUILD"] = "1"
    found, build, cap, n = {}, "", env["CAP"], 0
    for r in order:
        for f in sorted(glob.glob(os.path.join(folder, r, "playlab-*.json")))[-1:]:
            d = json.load(open(f))
            if not any(g.get("timeline") for g in d["games"]):
                sys.exit(f"▶ {f} has no timelines: was the app built from a PlayLab.swift without them?")
            found[r], build = measure(d["games"], a.table, r), d["build"]["id"]
    if not found:
        sys.exit("▶ Nothing was played: " + (stopped or "no games in " + folder))
    old = os.path.join(folder, "rooms.json")
    date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H-%M-%SZ")
    if a.page and os.path.isfile(old):
        was = json.load(open(old))
        cap, date, env["SEED"] = was["cap"], was["date"], was["seed"]
    json.dump(dict(table=a.table, date=date, build=build, cap=cap, seed=env["SEED"], rooms=found), open(old, "w"), indent=1)
    path, names = page(folder)
    print(f"\n{kind.capitalize():18}" + "".join(f"{s:>20}" for s in SKILLS))
    for r in names:
        print(f"{NAMES.get(r, r):18}" + "".join(f"{(100 * c['cleared'] / c['visits'] if c['visits'] else 0):>9.0f}% of {c['visits']:<6}" for c in (found[r][s] for s in SKILLS)) + "  " + "; ".join(notes(r, found[r])))
    print(f"ROOMS PAGE: {path}")
    if stopped:
        sys.exit(f"▶ Stopped: {stopped}\n▶ Go on with: tools/playlab_rooms.py {a.table} --games {a.games} --into {os.path.relpath(folder, ROOT)}")


if __name__ == "__main__":
    main()
