#!/usr/bin/env python3
"""Shot Lab windows: for each pass (physics step) and flipper, the bands of flip delays that made each shot, and the
middle of each band — the numbers a Play Lab host puts in PlayRobotFlipper.shots (120 Hz) and shots60 (60 Hz).

    python3 tools/shotlab_windows.py ShotLab/shotlab-the-lamplight-2026-10-17T02-41-51Z.json [--shot fireplace]
    python3 tools/shotlab_windows.py ShotLab/shotlab-….json --map map.svg [--art table.png --art-rect -40 -75 680 1405]
    python3 tools/shotlab_windows.py --swift [--table chomp,neon] [--only cradle,inlane,pass,plunge] [--dry-run] [--replace]
                                             [--dir ShotLab] [--out GreyInvasionPinball/PlayLabWindows.swift] [--min-trials 3]

Plan 2 round 17, `--map`: a window map — per pass and flipper, one ray per trial from where the ball was at the flip
through its first 60 pt off the flipper, out to the table edge, coloured by outcome (needs a Shot Lab run made after
round 17: the trials carry `flipPoint` and `launch`).
"""
import collections
import lab_reports
import difflib
import glob
import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_OUT = os.path.join(ROOT, "GreyInvasionPinball", "PlayLabWindows.swift")
DEFAULT_DIR = os.path.join(ROOT, "ShotLab")
FLIPPER_ORDER = ["left", "right", "upper", "loft", "pier", "leftB", "rightB", "leftC", "rightC"]      # B, C: side pairs
SKIP_TAGS = ("-scatter-", "-hold-", "-holdfast-", "-drop-", "-odds")
TABLE_ALIASES = {
    "alive": "Alive",
    "chomp": "Chomp",
    "cthulhu": "Cthulhu Rising",
    "cthulhurising": "Cthulhu Rising",
    "grandtour": "Grand Tour",
    "greyinvasion": "Grey Invasion",
    "kaiju": "Kaiju",
    "kaijucut": "KaijuCut",
    "lamplight": "The Lamplight",
    "thelamplight": "The Lamplight",
    "monsoon": "Monsoon",
    "neon": "Neon",
    "quest": "Quest & Flipper",
    "questflipper": "Quest & Flipper",
}

MAP_COLORS = {"none": "#5c5c5c", "drain": "#d1403a", "launched": "#e0a63a", "cradled": "#7fd17f", "pass": "#c08cff"}
MAP_PALETTE = ["#4fc3f7", "#ffd54f", "#81c784", "#ff8a65", "#ba68c8", "#4db6ac", "#f06292", "#aed581", "#9575cd",
               "#ffb74d", "#64b5f6", "#e57373"]
TABLE_W, TABLE_H = 600, 1300


def ray_end(x0, y0, x1, y1, size=(TABLE_W, TABLE_H)):
    """The point where the line from (x0, y0) through (x1, y1) leaves the table (or (x1, y1) if it doesn't move)."""
    dx, dy = x1 - x0, y1 - y0
    if abs(dx) < 1e-6 and abs(dy) < 1e-6:
        return x1, y1
    ts = []
    for edge, d0, dd in ((0, x0, dx), (size[0], x0, dx), (0, y0, dy), (size[1], y0, dy)):
        if abs(dd) > 1e-9:
            t = (edge - d0) / dd
            if t > 0:
                ts.append(t)
    t = min(ts) if ts else 1
    return x0 + dx * t, y0 + dy * t


def window_map(d, out_path, art=None, rect=None):
    tw, th = (d.get("world") or (0, 0, TABLE_W, TABLE_H))[2:]
    X, Y, W, H = rect or (-40, -75, tw + 80, th + 105)
    trials = [t for t in d["trials"] if t.get("launch") and t.get("flipPoint") and t["outcome"] != "invalid"]
    if not trials:
        print("No trials with a launch line: this JSON is from before round 17 (run the Shot Lab again).")
        return False
    passes = [(lbl, lo, hi) for lbl, lo, hi in (("120 Hz", 0, 12), ("60 Hz", 12, 99))
              if any(lo <= t["physicsStepMs"] < hi for t in trials)]
    flippers = sorted({t["flipper"] for t in trials}, key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9)
    shots = sorted({t["outcome"] for t in trials} - set(MAP_COLORS))
    color = dict(MAP_COLORS)
    for i, s in enumerate(shots):
        color[s] = MAP_PALETTE[i % len(MAP_PALETTE)]
    gap, head = 50, 120
    vw, vh = len(flippers) * (W + gap), len(passes) * (H + head)
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 {vw} {vh}" '
           f'font-family="Helvetica, Arial" font-size="22" style="background:#000">']
    for r, (lbl, lo, hi) in enumerate(passes):
        for c, fl in enumerate(flippers):
            tt = sorted([t for t in trials if t["flipper"] == fl and lo <= t["physicsStepMs"] < hi], key=lambda t: t["plannedDelay"])
            if not tt:
                continue
            ox, oy = c * (W + gap), r * (H + head)
            sx = lambda x: x - X
            sy = lambda y: head + (Y + H - y)
            out.append(f'<g transform="translate({ox},{oy})">')
            out.append(f'<rect x="0" y="{head}" width="{W}" height="{H}" fill="#101010"/>')
            if art:
                out.append(f'<image xlink:href="{html.escape(art)}" x="0" y="{head}" width="{W}" height="{H}" opacity="0.7"/>')
            out.append(f'<rect x="{sx(0)}" y="{sy(th)}" width="{tw}" height="{th}" fill="none" stroke="#555" stroke-width="2"/>')
            n = collections.Counter(t["outcome"] for t in tt)
            out.append(f'<text x="8" y="30" fill="#ddd" font-size="26">{html.escape(d["table"])} · {lbl} · {fl} flipper · {len(tt)} trials</text>')
            lx, ly = 8, 62
            for o, k in n.most_common():
                label = f"{o} {k}"
                if lx + 18 + 13 * len(label) > W:
                    lx, ly = 8, ly + 28
                out.append(f'<rect x="{lx}" y="{ly - 16}" width="14" height="14" fill="{color.get(o, "#888")}"/>'
                           f'<text x="{lx + 18}" y="{ly - 3}" fill="#ccc">{html.escape(label)}</text>')
                lx += 30 + 13 * len(label)
            # misses first, so the made shots draw on top
            for t in sorted(tt, key=lambda t: t["outcome"] in ("none", "drain"))[::-1]:
                fx, fy = t["flipPoint"]
                lx1, ly1 = t["launch"][0], t["launch"][1]
                ex, ey = ray_end(fx, fy, lx1, ly1, (tw, th))
                o = t["outcome"]
                w = 1.5 if o in ("none",) else 2.5
                op = 0.35 if o in ("none",) else 0.8
                out.append(f'<line x1="{sx(fx):.1f}" y1="{sy(fy):.1f}" x2="{sx(ex):.1f}" y2="{sy(ey):.1f}" stroke="{color.get(o, "#888")}" '
                           f'stroke-width="{w}" stroke-opacity="{op}"><title>{fl} · delay {t["plannedDelay"]:.3f} s · '
                           f'{t.get("flipAlong", 0):.1f} pt along · {o}</title></line>')
            out.append("</g>")
    out.append("</svg>")
    open(out_path, "w").write("\n".join(out))
    print(f"wrote {out_path} ({len(trials)} rays)")
    return True


def bands(trials):
    """[(first delay, last delay, outcome, trials)] — consecutive planned delays with the same outcome."""
    by = collections.defaultdict(list)
    for t in trials:
        by[round(t["plannedDelay"], 3)].append(t["outcome"])
    out = []
    for delay, outcomes in sorted(by.items()):
        o = "/".join(sorted(set(outcomes)))
        if out and out[-1][2] == o:
            out[-1][1] = delay
            out[-1][3] += len(outcomes)
        else:
            out.append([delay, delay, o, len(outcomes)])
    # A single stray "none" inside a band (frame jitter) doesn't split it.
    merged = []
    for b in out:
        if len(merged) >= 2 and merged[-1][2] in ("none", "invalid") and merged[-1][3] <= 1 and merged[-2][2] == b[2]:
            merged.pop()
            merged[-1][1] = b[1]
            merged[-1][3] += b[3]
        else:
            merged.append(b)
    return merged


def refreshed(old, new, trials, table, sixty):
    """The aims a table already has, with this sweep's delays. A sweep only says a shot can be made from the lab's perfect
    cradle, not that a robot should go for it: on 2026-12-24 a refresh that took every window it found gave Monsoon's right
    and upper flippers the arroyo, made 15% of the time in games, and cost the expert more than half its median score.
    So: a listed shot takes the band nearest its old delay (within 20 ms, however short), else its widest one; a listed
    shot the sweep never made keeps its old delay, and says so; a shot that isn't listed is named, not added (--add-new)."""
    where = table + (" (60 Hz)" if sixty else "")
    out = {}
    for fl in sorted(set(old) | set(new)):
        tt = [t for t in trials if t["flipper"] == fl]
        if not tt or fl not in old:
            if fl in old:
                out[fl] = old[fl]                     # not swept this time
            else:
                print(f"  {where} {fl}: new, not added: " + ", ".join(f"{k} {v:.3f}" for k, v in new[fl]))
            continue
        made = collections.defaultdict(list)
        for a, b, o, n in bands(tt):
            made[o].append((n, (a + b) / 2))
        row = []
        for shot, was in old[fl]:
            near = [m for _, m in made.get(shot, []) if abs(m - was) <= 0.020]
            if near:
                row.append((shot, round(min(near, key=lambda m: abs(m - was)), 3)))
            elif made.get(shot):
                row.append((shot, round(max(made[shot])[1], 3)))
                print(f"  {where} {fl}: {shot} moved {was:.3f} → {row[-1][1]:.3f}")
            else:
                row.append((shot, was))
                print(f"  {where} {fl}: {shot} NOT MADE in this sweep, keeps its old {was:.3f} — look at it")
        extra = [f"{k} {v:.3f}" for k, v in new.get(fl, []) if k not in dict(old[fl])]
        if extra:
            print(f"  {where} {fl}: new, not added: " + ", ".join(extra))
        out[fl] = sorted(row, key=lambda kv: kv[1])
    return out


def refreshed_inlanes(old, new, table, sixty):
    """The same for the inlane windows: listed shots take the new window, or keep the old one if the sweep has none."""
    where = table + (" (60 Hz)" if sixty else "") + " inlane"
    out = {}
    for fl in sorted(set(old) | set(new)):
        now, was = {w[0]: w for w in new.get(fl, [])}, {w[0]: w for w in old.get(fl, [])}
        kept = [k for k in was if k not in now]
        extra = [k for k in now if k not in was]
        if kept:
            print(f"  {where} {fl}: no window in this sweep, keeps the old one: " + ", ".join(kept))
        if extra:
            print(f"  {where} {fl}: new, not added: " + ", ".join(f"{k} {now[k][1]:g}–{now[k][2]:g}" for k in extra))
        if was:
            out[fl] = sorted((now.get(k, w) for k, w in was.items()), key=lambda w: w[1])
    return out


def best_delays(pass_trials, min_trials=1):
    """Per flipper: [(shot, mid_delay)] for the widest qualifying band of each made shot."""
    out = {}
    for fl in sorted({t["flipper"] for t in pass_trials},
                     key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9):
        tt = [t for t in pass_trials if t["flipper"] == fl]
        mids = collections.defaultdict(list)
        for a, b, o, n in bands(tt):
            if o in ("none", "invalid", "drain") or "/" in o or n < min_trials:
                continue
            mids[o].append((n, (a + b) / 2, b - a))
        if mids:
            best = {k: round(max(v)[1], 3) for k, v in mids.items()}
            out[fl] = sorted(best.items(), key=lambda kv: kv[1])
    return out


CROOK = 30.0
"""The robots never flip at a feed closer than this to the pivot, and leave out a window that starts below it (PlayLab.swift:
the crook lifts the ball weakly). A sweep can find a shot from 25 pt out, so the window is written from here on: without
that, 2026-12-24's refresh took both live ramp shots away from Grey Invasion's robots (expert median 25.5 → 5.4 million)."""


def best_inlanes(pass_trials, min_trials=1, old=None):
    """Per flipper: [(shot, lo, hi)] of flipAlong distances for the widest qualifying band of each made shot. A shot that already
    has a window (`old`) keeps to the band it is in while that band still works: Claude Cut's mecha ramp can be made in two
    bands with as many trials each, and which one a refresh picked was luck (2026-12-28)."""
    out = {}
    for fl in sorted({t["flipper"] for t in pass_trials},
                     key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9):
        tt = [t for t in pass_trials if t["flipper"] == fl]
        mids = collections.defaultdict(list)
        for a, b, o, n in bands(tt):
            if o in ("none", "invalid", "drain") or "/" in o or n < min_trials:
                continue
            mids[o].append((n, a, b))
        entries = []
        was = {w[0]: w for w in (old or {}).get(fl, [])}
        for o, cand in mids.items():
            found = []                           # (trials, lo, hi) of every band wide enough, the widest first
            for n, a, b in sorted(cand, reverse=True):
                alongs = [t["flipAlong"] for t in tt
                          if a <= round(t["plannedDelay"], 3) <= b and t["outcome"] == o and "flipAlong" in t]
                if alongs and round(max(alongs), 1) - max(round(min(alongs), 1), CROOK) >= 2:
                    found.append((n, max(round(min(alongs), 1), CROOK), round(max(alongs), 1)))
            same = [w for w in found if o in was and w[1] < was[o][2] and w[2] > was[o][1]]
            if same or found[:1]:
                entries.append((o, *(same or found)[0][1:]))
        if entries:
            out[fl] = sorted(entries, key=lambda x: x[1])
    return out


def best_pass(pass_trials, min_trials=1):
    """Per flipper: midpoint delay of the widest qualifying 'pass' band."""
    out = {}
    for fl in sorted({t["flipper"] for t in pass_trials},
                     key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9):
        tt = [t for t in pass_trials if t["flipper"] == fl]
        cands = []
        for a, b, o, n in bands(tt):
            if o == "pass" and n >= min_trials:
                cands.append((n, (a + b) / 2, b - a))
        if cands:
            out[fl] = round(max(cands)[1], 3)
    return out


DEFAULT_SKILL_PLUNGE = {
    "Grey Invasion": {"1": 0.65, "2": 0.63},
    "Monsoon": {"1": 0.65, "2": 0.63},
    "Cthulhu Rising": {"1": 0.65, "2": 0.63},
    "Chomp": {"skillShot": 0.08},
}


def best_plunge_bands(plunges):
    """From a list of PlayPlunge dicts, return {lane_or_skillShot_str: midpoint_power}."""
    by_power = collections.defaultdict(list)
    for pl in plunges:
        by_power[round(float(pl["power"]), 3)].append(pl)
    powers = sorted(by_power)
    if not powers:
        return {}
    out = {}
    lanes = sorted({pl["lane"] for pl in plunges if pl.get("lane", -1) >= 0})
    for lane in lanes:
        cands = []
        run = []
        for p in powers + [None]:
            pls = by_power[p] if p is not None else []
            hit = p is not None and sum(1 for pl in pls if pl.get("lane") == lane) * 2 >= len(pls)
            if hit:
                run.append(p)
            elif run:
                cands.append((len(run), (run[0] + run[-1]) / 2))
                run = []
        if cands:
            out[str(lane)] = round(max(cands)[1], 3)
    # Also check skillShot flag directly (e.g., Chomp where skillShot is a bumper hit rather than a top lane)
    cands = []
    run = []
    for p in powers + [None]:
        pls = by_power[p] if p is not None else []
        hit = p is not None and sum(1 for pl in pls if pl.get("skillShot")) * 2 >= len(pls)
        if hit:
            run.append(p)
        elif run:
            cands.append((len(run), (run[0] + run[-1]) / 2))
            run = []
    if cands:
        out["skillShot"] = round(max(cands)[1], 3)
    return out


def resolve_table_filter(raw):
    """Map comma-separated slugs or display names (e.g. 'chomp,lamplight') to canonical PlayLabWindows display names."""
    if not raw:
        return None
    out = set()
    for part in raw.split(","):
        s = part.strip()
        if not s:
            continue
        key = re.sub(r"[^a-z0-9]", "", s.lower())
        out.add(TABLE_ALIASES.get(key, s))
    return out or None


STATE_KEYS = ("shots", "shots60", "inlane", "inlane60", "passDelay", "passDelay60", "skillPlunge", "skillPlunge60",
              "measured", "feedPolicy")


def short_build(build):
    """The commit in a report's build id ("a066b7b · dirty: X.swift · main · …"), with a + when files weren't committed."""
    parts = [p.strip() for p in (build or "").split("·")]
    if not parts[0] or parts[0].startswith("unstamped"):
        return "?"
    return parts[0] + ("+" if len(parts) > 1 and parts[1].startswith("dirty") else "")


def parse_existing_swift(path):
    """Parse existing PlayLabWindows.swift into its dictionaries so scoped updates never clobber untouched tables/passes."""
    empty = {k: {} for k in STATE_KEYS}
    if not os.path.isfile(path):
        return empty
    text = open(path).read()

    def block_of(var_name):
        if re.search(rf"static let {var_name}:[^\n]*=\s*\[:\]", text):
            return ""
        m = re.search(rf"static let {var_name}:[^\n]*=\s*\[\n(.*?)\n    \]", text, re.S)
        return m.group(1) if m else ""

    for var_name in ("shots", "shots60"):
        blk = block_of(var_name)
        for tm in re.finditer(r'"([^"]+)": \[(.*?)\n        \],', blk, re.S):
            table, tbody = tm.group(1), tm.group(2)
            fls = {}
            for fm in re.finditer(r'"([^"]+)": \[([^\]]*)\]', tbody):
                fl, items = fm.group(1), fm.group(2)
                pairs = [(k, float(v)) for k, v in re.findall(r'\("([^"]+)",\s*([-0-9.]+)\)', items)]
                if pairs:
                    fls[fl] = pairs
            if fls:
                empty[var_name][table] = fls

    for var_name in ("inlane", "inlane60"):
        blk = block_of(var_name)
        for tm in re.finditer(r'"([^"]+)": \[(.*?)\n        \],', blk, re.S):
            table, tbody = tm.group(1), tm.group(2)
            fls = {}
            for fm in re.finditer(r'"([^"]+)": \[([^\]]*)\]', tbody):
                fl, items = fm.group(1), fm.group(2)
                triples = [(k, float(lo), float(hi))
                           for k, lo, hi in re.findall(r'\("([^"]+)",\s*([-0-9.]+),\s*([-0-9.]+)\)', items)]
                if triples:
                    fls[fl] = triples
            if fls:
                empty[var_name][table] = fls

    for var_name in ("passDelay", "passDelay60", "skillPlunge", "skillPlunge60"):
        blk = block_of(var_name)
        for tm in re.finditer(r'"([^"]+)": \[([^\]]*)\]', blk):
            table, items = tm.group(1), tm.group(2)
            kv = {k: float(v) for k, v in re.findall(r'"([^"]+)":\s*([-0-9.]+)', items)}
            if kv:
                empty[var_name][table] = kv

    # 2026-12-24: which layout each kind of timing was measured on, and the measured feed policy.
    for tm in re.finditer(r'"([^"]+)": \[(.*?)\n        \],', block_of("measured"), re.S):
        for kind, layout, commit, date in re.findall(r'"([^"]+)": \("([^"]*)", "([^"]*)", "([^"]*)"\)', tm.group(2)):
            empty["measured"].setdefault(tm.group(1), {})[kind] = dict(layout=layout, commit=commit, date=date)
    for tm in re.finditer(r'"([^"]+)": \[(.*?)\n        \],', block_of("feedPolicy"), re.S):
        for fl, items in re.findall(r'"([^"]+)": \[([^\]]*)\]', tm.group(2)):
            empty["feedPolicy"].setdefault(tm.group(1), {})[fl] = {k: float(v) for k, v in re.findall(r'"([^"]+)":\s*([0-9.]+)', items)}

    return empty


def generate_swift(shotlab_dir, out_path, min_trials=3, tables_filter=None, only_steps=None, replace=False, dry_run=False,
                   feed_policy=None, feed_reports=None, add_new=False):
    """feed_policy: {table: {flipper: {skill: cradle share}}} from tools/playlab_feeds.py --policy --write (None = no clear
    winner, no entry); it changes those skills' rows and nothing else (pass only_steps=["none"]). feed_reports: {table: report}."""
    steps = set(only_steps) if only_steps else {"cradle", "inlane", "pass", "plunge"}
    old_text = open(out_path).read() if os.path.isfile(out_path) else ""

    if replace:
        state = {k: {} for k in STATE_KEYS}
    else:
        state = parse_existing_swift(out_path)

    shots_120, shots_60 = state["shots"], state["shots60"]
    inlane_120, inlane_60 = state["inlane"], state["inlane60"]
    pass_120, pass_60 = state["passDelay"], state["passDelay60"]
    plunge_120, plunge_60 = state["skillPlunge"], state["skillPlunge60"]
    measured, feeds = state["measured"], state["feedPolicy"]
    for table, by_flipper in (feed_policy or {}).items():
        for fl, by_skill in by_flipper.items():
            row = feeds.setdefault(table, {}).setdefault(fl, {})
            for skill, share in by_skill.items():
                row.pop(skill, None)
                if share is not None:
                    row[skill] = share

    def note(table, kind, d):
        """Whatever `kind` of timing this report just gave the table, it was measured on the report's layout."""
        layout = d.get("layout")
        layout = layout.get("hash") if isinstance(layout, dict) else layout
        build = d.get("build")
        build = build.get("id") if isinstance(build, dict) else build
        if layout:
            measured.setdefault(table, {})[kind] = dict(layout=layout, commit=short_build(build), date=str(d.get("date", ""))[:10])
        else:
            measured.get(table, {}).pop(kind, None)      # a report from before the fingerprint: nothing to vouch for it

    for table, d in (feed_reports or {}).items():
        note(table, "feeds", d)

    latest = {}  # (table, start) -> (date, path, data)
    for path in sorted(glob.glob(os.path.join(shotlab_dir, "shotlab-*.json"))):
        name = os.path.basename(path)
        if any(tag in name for tag in SKIP_TAGS):
            continue
        try:
            with open(path) as f:
                d = json.load(f)
        except Exception:
            continue
        table = d.get("table", "")
        if not table or " (" in table or d.get("overrides") or not d.get("trials"):
            continue
        if tables_filter and table not in tables_filter:
            continue
        start = d.get("start", "cradle")
        if start not in ("cradle", "inlane", "pass") or start not in steps:
            continue
        key = (table, start)
        stamp = str(d.get("date", ""))
        if key not in latest or stamp >= latest[key][0]:
            latest[key] = (stamp, path, d)

    # Also scan playlab-*.json for plunge sweeps
    latest_plunge = {}  # table -> (date, data)
    if "plunge" in steps:
        for path in lab_reports.find(os.path.join(shotlab_dir, "playlab-*.json")):
            try:
                d = lab_reports.load(path)
            except Exception:
                continue
            table = d.get("table", "")
            if not table or " (" in table or (d.get("build") or {}).get("overrides"):
                continue
            if tables_filter and table not in tables_filter:
                continue
            games = d.get("games", [])
            if not any(g.get("plunges") for g in games):
                continue
            stamp = str(d.get("date", ""))
            if table not in latest_plunge or stamp >= latest_plunge[table][0]:
                latest_plunge[table] = (stamp, d)

    updated_tables = set()
    for table in sorted({k[0] for k in latest}):
        if "cradle" in steps and (table, "cradle") in latest:
            trials = latest[(table, "cradle")][2]["trials"]
            p120 = [t for t in trials if 0 <= t["physicsStepMs"] < 12]
            p60 = [t for t in trials if 12 <= t["physicsStepMs"] < 99]
            if p120:
                d120 = best_delays(p120, min_trials=min_trials)
                if shots_120.get(table) and not add_new:
                    d120 = refreshed(shots_120[table], d120, p120, table, False)
                if d120:
                    shots_120[table] = d120
                    note(table, "cradle", latest[(table, "cradle")][2])
                    updated_tables.add(table)
            if p60:
                d60 = best_delays(p60, min_trials=min_trials)
                if shots_60.get(table) and not add_new:
                    d60 = refreshed(shots_60[table], d60, p60, table, True)
                if d60:
                    shots_60[table] = d60
                    updated_tables.add(table)
        if "inlane" in steps and (table, "inlane") in latest:
            trials = latest[(table, "inlane")][2]["trials"]
            p120 = [t for t in trials if 0 <= t["physicsStepMs"] < 12]
            p60 = [t for t in trials if 12 <= t["physicsStepMs"] < 99]
            if p120:
                i120 = best_inlanes(p120, min_trials=min_trials, old=None if add_new else inlane_120.get(table))
                if inlane_120.get(table) and not add_new:
                    i120 = refreshed_inlanes(inlane_120[table], i120, table, False)
                if i120:
                    inlane_120[table] = i120
                    note(table, "inlane", latest[(table, "inlane")][2])
                    updated_tables.add(table)
            if p60:
                i60 = best_inlanes(p60, min_trials=min_trials, old=None if add_new else inlane_60.get(table))
                if inlane_60.get(table) and not add_new:
                    i60 = refreshed_inlanes(inlane_60[table], i60, table, True)
                if i60:
                    inlane_60[table] = i60
                    updated_tables.add(table)
        if "pass" in steps and (table, "pass") in latest:
            trials = latest[(table, "pass")][2]["trials"]
            p120 = [t for t in trials if 0 <= t["physicsStepMs"] < 12]
            p60 = [t for t in trials if 12 <= t["physicsStepMs"] < 99]
            if p120:
                ps120 = best_pass(p120, min_trials=min_trials)
                if ps120:
                    pass_120[table] = ps120
                    note(table, "pass", latest[(table, "pass")][2])
                    updated_tables.add(table)
            if p60:
                ps60 = best_pass(p60, min_trials=min_trials)
                if ps60:
                    pass_60[table] = ps60
                    updated_tables.add(table)

    if "plunge" in steps:
        for table, (_, d) in latest_plunge.items():
            pls120 = [pl for g in d.get("games", []) if g.get("pass", "hz120") == "hz120" for pl in g.get("plunges", [])]
            pls60 = [pl for g in d.get("games", []) if g.get("pass") == "hz60" for pl in g.get("plunges", [])]
            b120 = best_plunge_bands(pls120)
            b60 = best_plunge_bands(pls60)
            if b120:
                plunge_120[table] = b120
                note(table, "plunge", d)
                updated_tables.add(table)
            if b60:
                plunge_60[table] = b60
                updated_tables.add(table)

        for table, defaults in DEFAULT_SKILL_PLUNGE.items():
            if tables_filter and table not in tables_filter:
                continue
            if table not in plunge_120:
                plunge_120[table] = dict(defaults)

    def emit_shots(lines, var_name, data):
        if not data:
            lines.append(f"    static let {var_name}: [String: [String: [(name: String, delay: Double)]]] = [:]")
            return
        lines.append(f"    static let {var_name}: [String: [String: [(name: String, delay: Double)]]] = [")
        for table in sorted(data):
            lines.append(f'        "{table}": [')
            for fl in sorted(data[table], key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9):
                pairs = ", ".join(f'("{k}", {v:.3f})' for k, v in data[table][fl])
                lines.append(f'            "{fl}": [{pairs}],')
            lines.append("        ],")
        lines.append("    ]")

    def emit_inlanes(lines, var_name, data):
        if not data:
            lines.append(f"    static let {var_name}: [String: [String: [(name: String, lo: CGFloat, hi: CGFloat)]]] = [:]")
            return
        lines.append(f"    static let {var_name}: [String: [String: [(name: String, lo: CGFloat, hi: CGFloat)]]] = [")
        for table in sorted(data):
            lines.append(f'        "{table}": [')
            for fl in sorted(data[table], key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9):
                triples = ", ".join(f'("{k}", {lo:g}, {hi:g})' for k, lo, hi in data[table][fl])
                lines.append(f'            "{fl}": [{triples}],')
            lines.append("        ],")
        lines.append("    ]")

    def emit_passes(lines, var_name, data):
        if not data:
            lines.append(f"    static let {var_name}: [String: [String: Double]] = [:]")
            return
        lines.append(f"    static let {var_name}: [String: [String: Double]] = [")
        for table in sorted(data):
            pairs = ", ".join(f'"{fl}": {data[table][fl]:.3f}'
                              for fl in sorted(data[table], key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9))
            lines.append(f'        "{table}": [{pairs}],')
        lines.append("    ]")

    def emit_plunges(lines, var_name, data):
        if not data:
            lines.append(f"    static let {var_name}: [String: [String: CGFloat]] = [:]")
            return
        lines.append(f"    static let {var_name}: [String: [String: CGFloat]] = [")
        for table in sorted(data):
            pairs = ", ".join(f'"{k}": {v:g}' for k, v in sorted(data[table].items()))
            lines.append(f'        "{table}": [{pairs}],')
        lines.append("    ]")

    def emit_measured(lines):
        lines.append("    /// Per table and kind of sweep: the layout it was measured on (LabLayout), the commit (+ = with uncommitted")
        lines.append("    /// changes) and the day. tools/lab_health.py compares the layout with the table's own and says when to sweep again.")
        rows = {t: v for t, v in measured.items() if v}
        if not rows:
            lines.append("    static let measured: [String: [String: (layout: String, commit: String, date: String)]] = [:]")
            return
        lines.append("    static let measured: [String: [String: (layout: String, commit: String, date: String)]] = [")
        for table in sorted(rows):
            lines.append(f'        "{table}": [')
            for kind in ("cradle", "inlane", "pass", "plunge", "feeds"):
                if kind in rows[table]:
                    m = rows[table][kind]
                    lines.append(f'            "{kind}": ("{m["layout"]}", "{m["commit"]}", "{m["date"]}"),')
            lines.append("        ],")
        lines.append("    ]")

    def emit_feeds(lines):
        lines.append("    /// `Lab.feedMeasured=1`: the share of inlane feeds seen coming that each skill cradles (1) or flips at (0), where")
        lines.append("    /// tools/playlab_feeds.py --policy measured a clear winner.")
        rows = {t: {fl: s for fl, s in v.items() if s} for t, v in feeds.items()}
        rows = {t: v for t, v in rows.items() if v}
        if not rows:
            lines.append("    static let feedPolicy: [String: [String: [String: Double]]] = [:]")
            return
        lines.append("    static let feedPolicy: [String: [String: [String: Double]]] = [")
        for table in sorted(rows):
            lines.append(f'        "{table}": [')
            for fl in sorted(rows[table]):
                pairs = ", ".join(f'"{s}": {v:g}' for s, v in sorted(rows[table][fl].items()))
                lines.append(f'            "{fl}": [{pairs}],')
            lines.append("        ],")
        lines.append("    ]")

    lines = [
        "// GENERATED by tools/shotlab_windows.py --swift — do not edit by hand; run the tool again.",
        "// Per table and flipper: 120 Hz / 60 Hz cradle shot delays (seconds), inlane flipAlong ranges (points),",
        "// post-pass delays (seconds), and skill-plunge powers.",
        "#if DEBUG",
        "import Foundation",
        "import CoreGraphics",
        "",
        "nonisolated enum PlayLabWindows {",
    ]
    emit_shots(lines, "shots", shots_120)
    lines.append("")
    emit_shots(lines, "shots60", shots_60)
    lines.append("")
    emit_inlanes(lines, "inlane", inlane_120)
    lines.append("")
    emit_inlanes(lines, "inlane60", inlane_60)
    lines.append("")
    emit_passes(lines, "passDelay", pass_120)
    lines.append("")
    emit_passes(lines, "passDelay60", pass_60)
    lines.append("")
    emit_plunges(lines, "skillPlunge", plunge_120)
    lines.append("")
    emit_plunges(lines, "skillPlunge60", plunge_60)
    lines.append("")
    emit_measured(lines)
    lines.append("")
    emit_feeds(lines)
    lines += [
        "",
        "    static func shots(table: String, flipper: String, sixty: Bool) -> [(name: String, delay: Double)] {",
        "        let primary = (sixty ? shots60[table]?[flipper] : nil) ?? []",
        "        return primary.isEmpty ? (shots[table]?[flipper] ?? []) : primary",
        "    }",
        "",
        "    static func inlane(table: String, flipper: String, sixty: Bool) -> [(name: String, lo: CGFloat, hi: CGFloat)] {",
        "        (sixty ? inlane60[table]?[flipper] : inlane[table]?[flipper]) ?? []",
        "    }",
        "",
        "    static func passDelay(table: String, flipper: String, sixty: Bool) -> Double? {",
        "        if sixty, let d = passDelay60[table]?[flipper] { return d }",
        "        return passDelay[table]?[flipper]",
        "    }",
        "",
        "    static func skillPlunge(table: String, lane: String, sixty: Bool) -> CGFloat? {",
        "        if sixty, let p = skillPlunge60[table]?[lane] { return p }",
        "        return skillPlunge[table]?[lane]",
        "    }",
        "",
        "    static func skillPlunge(table: String, lane: Int?, sixty: Bool) -> CGFloat? {",
        "        guard let lane else { return nil }",
        "        return skillPlunge(table: table, lane: String(lane), sixty: sixty)",
        "    }",
        "}",
        "#endif",
        "",
    ]
    new_text = "\n".join(lines)
    rel = os.path.relpath(out_path, ROOT)
    if new_text == old_text:
        print(f"no changes to {rel}")
        return
    diff_lines = list(difflib.unified_diff(
        old_text.splitlines(keepends=True),
        new_text.splitlines(keepends=True),
        fromfile=f"a/{rel}",
        tofile=f"b/{rel}",
        n=2,
    ))
    if dry_run:
        sys.stdout.writelines(diff_lines)
        print(f"[dry-run] {rel} NOT modified ({len(updated_tables)} table(s) matched)")
        return
    with open(out_path, "w") as f:
        f.write(new_text)
    added = sum(1 for l in diff_lines if l.startswith("+") and not l.startswith("+++"))
    removed = sum(1 for l in diff_lines if l.startswith("-") and not l.startswith("---"))
    scope = ", ".join(sorted(tables_filter)) if tables_filter else "all tables"
    print(f"wrote {rel} (scope: {scope}; +{added}/-{removed} lines)")


def main():
    argv = sys.argv[1:]
    def flag(name):
        if name not in argv:
            return False
        argv.remove(name)
        return True
    def opt(name, n=1):
        if name not in argv:
            return None
        i = argv.index(name)
        vals = argv[i + 1:i + 1 + n]
        del argv[i:i + 1 + n]
        return vals if n > 1 else vals[0]
    swift = flag("--swift")
    dry_run = flag("--dry-run")
    replace = flag("--replace")
    add_new = flag("--add-new")
    swift_dir = opt("--dir") or DEFAULT_DIR
    swift_out = opt("--out") or DEFAULT_OUT
    tables_filter = resolve_table_filter(opt("--table"))
    only_steps_raw = opt("--only")
    only_steps = [s.strip() for s in only_steps_raw.split(",") if s.strip()] if only_steps_raw else None
    min_trials = int(opt("--min-trials") or 3)
    only = opt("--shot")
    map_out = opt("--map")
    art = opt("--art")
    rect = opt("--art-rect", 4)
    if swift:
        generate_swift(swift_dir, swift_out, min_trials=min_trials, tables_filter=tables_filter,
                       only_steps=only_steps, replace=replace, dry_run=dry_run, add_new=add_new)
        return
    args = [a for a in argv if not a.startswith("--")]
    d = json.load(open(args[0]))
    if d.get("overrides"):          # plan 2 round 18: a what-if run
        print("OVERRIDES " + ", ".join(f"{k}={v:g}" for k, v in sorted(d["overrides"].items())))
    if map_out:
        window_map(d, map_out, art, tuple(float(v) for v in rect) if rect else None)
        return
    trials = d["trials"]
    start = d.get("start", "cradle")       # round 15: cradle | inlane | drop (delays count from the release for the moving starts)
    print(f"{d['table']} · {d['date']} · {len(trials)} trials · step {d['delayStep'] * 1000:.0f} ms · {d['fps']} fps · start: {start}")
    for label, lo, hi in (("120 Hz", 0, 12), ("60 Hz", 12, 99)):
        pass_trials = [t for t in trials if lo <= t["physicsStepMs"] < hi]
        if not pass_trials:
            continue
        print(f"\n== {label} pass ({min(t['physicsStepMs'] for t in pass_trials):.1f}–{max(t['physicsStepMs'] for t in pass_trials):.1f} ms steps)")
        for fl in sorted({t["flipper"] for t in pass_trials}, key=lambda f: FLIPPER_ORDER.index(f) if f in FLIPPER_ORDER else 9):
            tt = [t for t in pass_trials if t["flipper"] == fl]
            if not tt:
                continue
            print(f"  {fl}:")
            mids = collections.defaultdict(list)
            for a, b, o, n in bands(tt):
                if o in ("none", "invalid") or (only and o != only):
                    continue
                print(f"    {a:.3f}–{b:.3f}  {o:14} ({n} trials)")
                if "/" not in o and o != "drain":
                    mids[o].append((n, (a + b) / 2, b - a))
            if mids:
                best = {k: max(v)[1] for k, v in mids.items()}   # the widest band's middle
                print("    → delays: " + ", ".join(f'("{k}", {v:.3f})' for k, v in sorted(best.items(), key=lambda kv: kv[1])))


if __name__ == "__main__":
    main()
