#!/usr/bin/env python3
"""Ramps, loops and lifts: how fast a ball must go in, and how much speed real flips have to spare.

    python3 tools/shotlab_rides.py [rides results.json]        (default: the newest shotlab-*-rides-*.json)

Reads a ride test (`-shotlab-start rides`: balls rolled at every mouth at many speeds, angles and places) and every flip sweep of
the same table layout (cradle: from a held ball; inlane: from a rolling ball). Writes rides-<table>-<date>.md beside them.
For each ride: the slowest speed that makes it, how fast real flips go in, the timing window, where failures roll back to, where
the ball goes afterwards and how long the ride takes. Speeds are pt/s at the mouth.
"""
import collections, glob, json, os, statistics, sys

LAB = os.path.expanduser("~/Documents/GreyInvasionPinball/ShotLab")
FEW = 10                    # fewer flips than this at a mouth say little about its speed


def named(c, total, most=3):
    return ", ".join(f"{k} {100 * n / total:.0f}%" for k, n in c.most_common(most)) if total else "–"


def rides(path):
    """name → what the ride test found."""
    d, by = json.load(open(path)), collections.OrderedDict()
    for t in d["trials"]:
        if t.get("ride"):
            by.setdefault(t["ride"]["name"], []).append(t)
    out = collections.OrderedDict()
    for name, T in by.items():
        went = [t for t in T if t["ride"].get("enter") is not None]
        made = [t for t in went if t["outcome"] == "made"]
        back = [t for t in went if t["outcome"] == "back"]
        # the speed from which every 100 pt/s slice up gets over nine times in ten (None: its speed isn't what decides it)
        speeds = [(t["ride"]["enter"], t["outcome"] == "made") for t in went]
        safe = None
        for v in range(int(max((s for s, _ in speeds), default=0) // 25 * 25), 0, -25):
            here = [ok for s, ok in speeds if v <= s < v + 100]
            if here and sum(here) < 0.9 * len(here):
                break
            safe = v if here else safe
        if safe and safe > max(s for s, _ in speeds) - 300:
            safe = None
        time = [t["ride"]["out"] for t in made if t["ride"].get("out") is not None]
        out[name] = dict(balls=len(T), entered=len(went), made=len(made), back=len(back), stuck=sum(t["outcome"] == "inside" or t["ride"].get("to") == "stuck" for t in T),
                         slowest=min((t["ride"]["enter"] for t in made), default=None), safe=safe,
                         fastest_fail=max((t["ride"]["enter"] for t in back), default=None),
                         time=(min(time), statistics.median(time), max(time)) if time else None,
                         to=collections.Counter(t["ride"].get("to") or "?" for t in made), back_to=collections.Counter(t["ride"].get("to") or "?" for t in back))
    return d, out


def flips(d):
    """(ride) → every flip that went in, from all sweeps of the same table as it is now: (flipper, start, enter speed, made)."""
    slug = "".join(c if c.isalnum() else "-" for c in d["table"].lower())
    want, found, runs = (d.get("layout") or {}).get("hash"), collections.defaultdict(list), collections.Counter()
    rides, sweeps = {t["ride"]["name"] for t in d["trials"] if t.get("ride")}, []
    for kind in ("", "inlane-"):
        for path in glob.glob(f"{LAB}/shotlab-{slug}-{kind}2*.json"):
            s = json.load(open(path))
            if (s.get("layout") or {}).get("hash") != want or s.get("overrides") != d.get("overrides"):
                continue
            sweeps.append(s)
    # sweeps where only a ride ends a flip follow a ball past a target into a ride; use those alone when there are any
    only = [s for s in sweeps if set(s["majorEvents"]) <= rides]
    for s in only or sweeps:
        for f in {t["flipper"] for t in s["trials"]}:
            runs[(f, s["start"])] += 1
        for t in s["trials"]:
            r = t.get("ride")
            if r:
                clean = not [e for e in t["events"] if e not in rides]          # nothing knocked on the way
                found[r["name"]].append((t["flipper"], s["start"], r["enter"], clean, t["outcome"] == r["name"]))
    return found, runs, d.get("delayStep", 0.004) * 1000


def report(path):
    d, R = rides(path)
    F, runs, step = flips(d)
    total = sum(runs.values())
    L = [f"# {d['table']}: ramps, loops and lifts", "", f"{d['date'][:10]} · {len(d['trials']):,} balls rolled at the mouths · {total} flipper sweeps", "",
         "| Ride | Slowest that makes it | Safe speed (9 in 10) | Real flips go in at | To spare | Window, held ball | Window, rolling ball | Ride time |", "|---|---|---|---|---|---|---|---|"]
    notes, data = [], {}
    for name, r in R.items():
        hits = F.get(name, [])
        window = collections.Counter()
        for f, start, _, _, over in hits:
            window[(f, start)] += over
        windows = sorted(((n / runs[k] * step, k) for k, n in window.items()), reverse=True)
        speed = sorted(h[2] for h in hits)
        mid = speed[len(speed) // 2] if speed else None
        need = r["safe"]
        spare = (mid / need - 1) if mid and need else None
        t = r["time"]
        L.append(f"| {name} | {round(r['slowest']) if r['slowest'] else '–'} | {r['safe'] or 'aim decides'} | " + (f"{speed[0]:.0f}–{speed[-1]:.0f}, middle {mid:.0f}" if speed else "no flip got in")
                 + f" | {f'{spare:+.0%}' if spare is not None and len(speed) >= FEW else '(few flips)' if speed and need else '–'} | "
                 + " | ".join(next((f"{ms:.0f} ms, {k[0]}" for ms, k in windows if k[1] == start and ms >= 1), "none") for start in ("cradle", "inlane"))
                 + f" | {f'{t[1]:.1f} s ({t[0]:.1f}–{t[2]:.1f})' if t else '–'} |")
        notes += [f"## {name}", "", f"- In {r['entered']} of {r['balls']} balls; over {r['made']}, back {r['back']}." + (f" The fastest that failed went in at {r['fastest_fail']:.0f}." if r["fastest_fail"] else ""),
                  f"- After the ride: {named(r['to'], r['made'])}.", f"- After rolling back: {named(r['back_to'], r['back'])}."]
        if hits:
            slow = sum(v < need for v in speed) if need else 0
            notes.append(f"- Flips that went in: {len(hits)}, {sum(not h[3] for h in hits)} of them off something else first"
                         + (f"; {slow} slower than the safe speed." if need else ".") + f" Windows: "
                         + ", ".join(f"{k[0]} {'held' if k[1] == 'cradle' else 'rolling'} {ms:.0f} ms" for ms, k in windows) + ".")
        if r["stuck"]:
            notes.append(f"- **{r['stuck']} balls got stuck.**")
        notes.append("")
        data[name] = dict(r, to=dict(r["to"]), back_to=dict(r["back_to"]), flips=len(hits), enter=[speed[0], mid, speed[-1]] if speed else None, spare=spare,
                          windows=[dict(flipper=k[0], start=k[1], ms=round(ms, 1)) for ms, k in windows])
    L += ["", "A window is how long the button press can be off and the ball still gets over (about 20 ms or more is a fair shot). To spare: how much faster the middle flip is than the safe speed.", ""] + notes
    slug = "".join(c if c.isalnum() else "-" for c in d["table"].lower())
    stem = os.path.join(LAB, f"rides-{slug}-{d['date'].replace(':', '-')}")
    open(stem + ".md", "w").write("\n".join(L).rstrip() + "\n")
    json.dump(data, open(stem + ".json", "w"), indent=1)
    print("\n".join(L) + f"\nRIDES: {stem}.md")


if __name__ == "__main__":
    paths = sys.argv[1:] or sorted(glob.glob(f"{LAB}/shotlab-*-rides-*.json"), key=os.path.getmtime)[-1:]
    if not paths:
        sys.exit("no ride test yet (-shotlab-start rides)")
    for p in paths:
        report(p)
