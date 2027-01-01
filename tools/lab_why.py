#!/usr/bin/env python3
"""Pinball Lab · why a ball got stuck, in words: what it touches, how it slowed down, and whether anything was holding it.

    tools/lab_why.py ShotLab/playlab-neon-….json.gz      # every stuck ball of these robot games
    tools/lab_why.py ShotLab/shotlab-chomp-scatter-….json   # … of a Stuck Lab run (or a wall test's …-leak-….json)

The labs write a `stop` beside every stuck ball (GreyInvasionPinball/LabStop.swift): the parts it touches and in which direction, its
physics and its own state at that moment. Results from before 2026-12-29 have none; for those only the speed can be told.

The likely reasons (kind → what it means):
  jam      two or more balls hold each other
  pocket   parts on both sides of it: it can't roll out
  ledge    it lies on one part that is level there
  inside   it was pushed into a part and can't get out
  moving   a part that can move holds it
  flipper  it lies on a flipper
  ramp     it stopped on a ramp or wire
  held     a ride, a hole or a timer has it (nothing it touches does)
  lab      the same, but robots' balls never stay there: the lab, not the table
  unknown  nothing touches it and nothing seems to hold it
"""
import functools, glob, math, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_reports  # noqa: E402

KINDS = dict(jam="Balls jammed together", pocket="Pocket between parts", ledge="Resting on a ledge", inside="Pushed inside a part", moving="Held by a moving part",
             flipper="Lying on a flipper", ramp="Stopped on a ramp", held="Held by a ride or hole", lab="Lab mistake", unknown="Not clear")
HOLDING = re.compile(r"^(held|ride$|riding|lock|captur|scoop|hole|moonRelease)", re.I)
FOLDERS = dict([("Neon", "NeonLabyrinth"), ("Alive", "NeonLabyrinth"), ("Chomp", "Chomp"), ("Kaiju", "Kaiju"), ("KaijuCut", "KaijuCut"), ("Cthulhu Rising", "Cthulhu"), ("Monsoon", "Monsoon"),
                ("The Lamplight", "Lamplight"), ("Grand Tour", "Tour"), ("Quest & Flipper", "QuestFlipper"), ("Grey Invasion", "")])      # 9 to Alive uses Neon's parts
SAID = dict(gridTarget="grid target", kaijuCore="kaiju", hexShield="hex shield", launchGate="launch gate", plungeHook="plunge hook", orbitGate="orbit gate", rampWall="ramp wall", lowWireWall="wire",
            hookWireWall="wire", rideWall="ride's wall", captiveLip="captive ball's lip", slingshot="slingshot", sling="slingshot")


@functools.lru_cache(None)
def categories(table):
    """What each physics category is called in the table's own code: {4: "flipper", …}."""
    f = FOLDERS.get(table.split(" (")[0])
    out = {}
    if f is not None:
        for p in glob.glob(os.path.join(ROOT, "GreyInvasionPinball", f, "*PhysicsCategory.swift")):
            with open(p) as src:
                for name, bit in re.findall(r"static let (\w+)\s*:\s*UInt32\s*=\s*1 << (\d+)", src.read()):
                    out[1 << int(bit)] = SAID.get(name, name)
    return out


def part(t, table):
    """A touched part as a person would call it."""
    if t["part"] in ("ball", "flipper"):
        return t["part"]
    if "sling" in t["part"].lower():
        return "slingshot"
    words = categories(table).get(t["category"], "")
    if words and words != "wall":
        return words
    if t["part"] == "wall" or re.match(r"^floor\d*$", t["part"]):
        return "wall"
    return re.sub(r"(?<=[a-z])(?=[A-Z])", " ", re.sub(r"^(Chomp|Nl|Nta|Kaiju|Kc|Cth|Mon|Lmp|Tour|Qf|Mc)(?=[A-Z])", "", t["part"])).lower()


def side(degrees):
    return ("right", "upper right", "above", "upper left", "left", "lower left", "below", "lower right")[int(((degrees + 22.5) % 360) // 45)]


def firm(stop):
    """The touches that count, one for each part and side: the closest first."""
    out = []
    for t in sorted(stop.get("touches") or [], key=lambda t: t["gap"]):
        if t["gap"] < 1.6 and not any(u["part"] == t["part"] and u["category"] == t["category"] and abs((u["toward"] - t["toward"] + 180) % 360 - 180) < 40 for u in out):
            out.append(t)
    return out


def kind(stop, longest=None):
    """The likely reason. `longest`: the longest any robot's ball stayed there and then went on, in seconds (None: not known)."""
    if not stop:
        return "unknown"
    state = [s for s in stop.get("state", []) if HOLDING.match(s)]
    touches = firm(stop)
    if not stop["body"] or not stop["gravity"] or not stop["walls"] or not stop["moves"] or state:
        return "lab" if longest is not None and 0 < longest < 4 else "held"
    if any(t["gap"] < -3 and t["part"] != "ball" for t in touches):
        return "inside"
    if any(t["part"] == "ball" for t in touches):
        return "jam"
    if any(t["part"] == "flipper" for t in touches):
        return "flipper"
    if any(t["moves"] for t in touches):
        return "moving"
    if "activeRamp" in stop.get("state", []):
        return "ramp"
    if not touches:
        return "unknown"
    # Straight down is 270. Parts on both sides of that hold it like a cup; one just below it, like a shelf.
    off = [(t["toward"] - 270 + 180) % 360 - 180 for t in touches]
    if any(12 < o < 180 for o in off) and any(-180 < o < -12 for o in off):
        return "pocket"
    return "ledge" if any(abs(o) <= 25 for o in off) else "unknown"


def slowed(way):
    """How it came to rest, from its speed every tenth of a second (the last value is where it lay still)."""
    if not way:
        return ""
    way = list(way[-30:])
    while len(way) > 1 and way[-1] < 15:
        way.pop()
    top = max(way[-10:])
    if top < 40:
        return "It was hardly moving before that"
    since = len(way) - 1 - max(i for i, v in enumerate(way) if v >= 0.5 * top)
    return f"It came at about {round(top, -1 if top < 1000 else -2):,.0f} pt/s and " + ("stopped dead" if since <= 1 else f"slowed down over {(since + 1) / 10:.1f} s")


def words(stop, table, way=None, longest=None):
    """dict(kind, title, text, touching, way): one stuck ball, explained."""
    k = kind(stop, longest)
    way = way or (stop or {}).get("way") or []
    names = []
    for t in firm(stop or {}):
        name = part(t, table)
        s = f"{'an' if name[0] in 'aeio' else 'a'} {name} ({side(t['toward'])}{', ' + format(-t['gap'], '.0f') + ' pt deep' if t['gap'] < -3 else ''})"
        if s not in names:
            names.append(s)
    text = []
    if stop:
        text.append("Touching " + (", ".join(names[:-1]) + " and " + names[-1] if len(names) > 1 else names[0]) if names else "Touching nothing")
    text.append(slowed(way))
    if stop:
        state = [s for s in stop.get("state", []) if HOLDING.match(s)]
        off = [w for w, on in (("it has no body", not stop["body"]), ("gravity is off", stop["body"] and not stop["gravity"]), ("walls don't stop it", stop["body"] and not stop["walls"]),
                               ("it is pinned", stop["body"] and not stop["moves"])) if on]
        if off or state:
            text.append("Held by the table: " + ", ".join(off + [f"`{s}` is set" for s in state]))
        else:
            text.append("No ride, hole or timer holds it")
        if k == "lab":
            text.append(f"Robots' balls leave here within {longest:.1f} s, so the lab is at fault, not the table")
    else:
        text.append("From before the labs recorded what a ball touches")
    return dict(kind=k, title=KINDS[k], text=". ".join(t for t in text if t) + ".", touching=names, way=way[-30:])


def positions(game):
    """[(seconds, [(x, y), …])] of a game's replay."""
    for f in (game.get("replay") or "").split(";"):
        v = f.split(",")
        try:
            yield float(v[0]), [(float(v[j]), float(v[j + 1])) for j in range(2, len(v) - 2, 3)]
        except (ValueError, IndexError):
            continue


def way_in(game, incident):
    """The ball's speed every tenth of a second up to where an incident says it lay still, from the replay."""
    at, back = (incident["x"], incident["y"]), []
    frames = [f for f in positions(game) if f[0] <= incident["time"] + 0.5]
    last = None
    for t, balls in reversed(frames):
        near = min(balls, key=lambda b: math.dist(b, at if last is None else last[1]), default=None)
        if last is None:
            if near and math.dist(near, at) < 6:
                last = (t, near)
            continue
        if near is None or last[0] - t > 0.35 or math.dist(near, last[1]) > 420:
            break
        back.append(math.dist(near, last[1]) / max(last[0] - t, 0.05))
        last = (t, near)
        if len(back) > 150 and max(back) > 100 or len(back) > 400:
            break
    # Leave out the time it lay still.
    lay = next((i for i, v in enumerate(back) if v > 30), len(back))
    return [round(v) for v in reversed(back[lay:lay + 30])]


def longest_stay(report, at, near=15.0):
    """The longest any robot's ball stayed within `near` of a place and then went on (stuck balls the watchdog took away don't count)."""
    best = 0.0
    for g in report["games"]:
        since, last = None, None
        bad = [i["time"] for i in g.get("incidents", []) if math.dist((i["x"], i["y"]), at) < near]
        for t, balls in positions(g):
            if any(math.dist(b, at) < near for b in balls):
                since, last = since if since is not None else t, t
            elif since is not None:
                if not any(since - 1 <= b <= last + 12 for b in bad):
                    best = max(best, last - since)
                since = None
    return round(best, 1)


def explain_games(report):
    """[(game, incident, words)] of a Play Lab report's stuck balls."""
    out = []
    for g in report["games"]:
        for i in g.get("incidents", []):
            if i["kind"] in ("stuck", "atRest", "heldTooLong"):
                out.append((g, i, words(i.get("stop"), report["table"], way_in(g, i))))
    return out


def explain_trial(trial, table, longest=None):
    """[words] of a Shot Lab trial's stuck balls."""
    if trial.get("stops"):
        return [words(s, table, None, longest) for s in trial["stops"]]
    way = None
    if trial.get("trace"):                       # the wall test keeps every step
        p = [tuple(map(float, q.split(",")[:2])) for q in trial["trace"].split(";") if q]
        way = [round(math.dist(a, b) * 10) for a, b in zip(p[::12], p[12::12])]
    return [words(trial.get("stop"), table, way or None, longest)]


def spot(stops, table, longest=None):
    """The words for several balls stuck at one place: the reason most of them share. `stops`: [(stop, way)]."""
    said = [words(s, table, w, longest) for s, w in stops]
    return max(said, key=lambda w: (w["kind"] != "unknown", sum(x["kind"] == w["kind"] for x in said))) if said else None


def short(w):
    """The reason in a few words for the middle of a line, or nothing."""
    return f": {w['title'][0].lower() + w['title'][1:]}" if w and w["kind"] != "unknown" else ""


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    d = lab_reports.load(sys.argv[1])
    if "games" in d:
        for g, i, w in explain_games(d):
            print(f"Game {g['number']} ({g['skill']}), {i['time']:.0f} s, ({i['x']:.0f}, {i['y']:.0f}): {w['title']}. {w['text']}")
        return
    for n, t in enumerate(d["trials"], 1):
        if t["outcome"] in ("stuck", "circling"):
            for at, w in zip(t.get("rests") or [t["rest"]], explain_trial(t, d["table"])):
                print(f"Drop {n} at ({at[0]:.0f}, {at[1]:.0f}): {w['title']}. {w['text']}")


if __name__ == "__main__":
    main()
