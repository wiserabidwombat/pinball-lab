#!/usr/bin/env python3
"""Pinball Lab · one-command table health check (macOS, Simulator). Runs three quick labs on a table with fast-forward
and compares them with the table's last accepted results, then prints a pass / warn / fail list:

  0. the layout fingerprint (a few seconds)                       → timings measured on another layout = WARN, sweep again
  1. the stuck-ball finder (Shot Lab `scatter`, DROPS drops)      → any stuck spot that wasn't there before = FAIL
  2. the Shot Lab's cradle sweep (every flipper)                  → a shot that vanished = FAIL, one that moved = WARN
  3. a few Play Lab games per skill                               → a watchdog incident = FAIL, a changed drain rate = WARN

    tools/lab_health.py chomp                 # check against tools/lab_accepted/chomp.json
    tools/lab_health.py chomp --accept        # run, then save this run as the accepted results
    tools/lab_health.py chomp --only stuck,windows
    tools/lab_health.py chomp --only layout         # are the robots' shot timings still this table's?
    tools/lab_health.py chomp --refresh-stale       # sweep again first, only what the layout check finds stale
    tools/lab_health.py --compare A.json B.json    # compare two saved summaries, no run

Environment: FAST (default 8), DROPS (80), GAMES (2 per skill), DEVICE, DERIVED, SKIP_BUILD — as the runners take them.
Every run's summary is kept in ShotLab/health-<table>-<stamp>.json; the accepted one lives in tools/lab_accepted/
(in git, so it moves with the project). Exit code 1 if anything failed.
"""
import argparse, collections, concurrent.futures, glob, json, math, os, queue, re, statistics, subprocess, sys, threading, time
import lab_reports

PRINT_LOCK = threading.Lock()

# Neon's maze starts in one room (NL_ROOM, the Vault by default); these scripts play another one: script → room.
RULES_ROOMS = {"neon": {"bumper": "Bumper", "lock": "Lock", "stream": "Stream", "toll": "Toll", "word": "Word",
                        "bumperFull": "Bumper", "lockFull": "Lock", "ringFull": "PowerRing", "sentinelFull": "Sentinel",
                        "streamFull": "Stream", "tollFull": "Toll", "wellByItself": "GravityWell", "wellFull": "GravityWell",
                        "whackFull": "Whack", "whackPurge": "Whack", "wordFull": "Word", "wordShift": "Word"}}


def log(msg):
    with PRINT_LOCK:
        print(msg, flush=True)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_device  # noqa: E402
import lab_why as Y  # noqa: E402
import playlab_report as R  # noqa: E402
import rules_doc as RD  # noqa: E402
import shotlab_windows as W  # noqa: E402

ACCEPTED = os.path.join(ROOT, "tools", "lab_accepted")
SKILLS = ["beginner", "intermediate", "advanced", "expert"]
# The file-name slug of each runner name (others are their own slug): only this table's results are read, since other
# sessions may be running other tables' labs at the same time.
SLUGS = {"greyinvasion": "grey-invasion", "cthulhu": "cthulhu-rising", "lamplight": "the-lamplight",
         "grandtour": "grand-tour", "quest": "quest---flipper", "midnight": "midnight-coaster"}
ALL_TABLES = ("greyinvasion", "lamplight", "cthulhu", "monsoon", "grandtour", "chomp", "neon", "quest", "kaiju", "alive", "kaijucut")
RULES_TABLES = {"chomp", "quest", "monsoon", "lamplight", "cthulhu", "greyinvasion", "grandtour", "neon", "kaiju", "alive", "kaijucut"}
# Where a table holds a ball in play on purpose, longer than the robots' watch allows a ball to lie still: table → (file, the name of
# the spot in it). Chomp's flip-lock keeps one on the raised pier flipper for 20 s.
HOLDS = {"Chomp": ("Chomp/ChompTableScene.swift", "flipLockSpot")}


def held_on_purpose(table, incident):
    if incident["kind"] != "atRest" or table not in HOLDS:
        return False
    f, name = HOLDS[table]
    with open(os.path.join(ROOT, "GreyInvasionPinball", f)) as src:
        m = re.search(rf"static let {name} = CGPoint\(x: ([\d.]+), y: ([\d.]+)\)", src.read())
    return bool(m) and math.hypot(incident["x"] - float(m[1]), incident["y"] - float(m[2])) < 24


SHOTS_ONLY = {"orbit", "windowseat"}   # a Shot Lab, but no rules or robot games in the shared labs
MAC_TABLES = {"midnight"}      # run on the Mac without a simulator (tools/lab_mac): no rules or robot games yet
RULES_ONLY = set()             # tables with a Rules Lab and no Shot Lab or robots yet: the other steps are left out


# ---------------------------------------------------------------- running the labs

def run(cmd, env, prefix=""):
    """Runs a runner script, echoing its lines; returns its output. Exits immediately if xcodebuild fails."""
    tag = f"[{prefix}] " if prefix else ""
    log(f"  {tag}$ " + " ".join(cmd))
    p = subprocess.Popen(cmd, cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    out = []
    for line in p.stdout:
        out.append(line)
        if line.startswith(("▶", "RULES ")) or "Build failed" in line or "error:" in line:
            log(f"    {tag}" + line.rstrip())
    rc = p.wait()
    text = "".join(out)
    if rc != 0 and "Build failed" in text:
        print("  ABORTING: build failed (refusing to continue with a stale binary)", flush=True)
        sys.exit(1)
    return text


def newest(pattern, since, want=lambda d: True):
    """The newest file matching `pattern` written after `since` whose JSON passes `want`."""
    files = [f for f in lab_reports.find(os.path.join(ROOT, "ShotLab", pattern)) if os.path.getmtime(f) >= since]
    for f in sorted(files, key=os.path.getmtime, reverse=True):
        try:
            d = lab_reports.load(f)
        except Exception:
            continue
        if want(d):
            return f, d
    return None, None


# ---------------------------------------------------------------- summaries

_PLUNGER_REST = {}


def plunger_rest(table):
    """Where this table's ball waits on the plunger: the first replay frame of a Play Lab game (the newest report
    under 60 MB for the table). None if there is no report to read it from."""
    if table in _PLUNGER_REST:
        return _PLUNGER_REST[table]
    slug = "".join(c if c.isalnum() else "-" for c in (table or "").split(" (")[0].lower())
    spot = None
    files = [f for f in lab_reports.find(os.path.join(ROOT, "ShotLab", f"playlab-{slug}-*.json"))
             if not lab_reports.is_sweep(f) and os.path.getsize(f) < (7e6 if f.endswith(".gz") else 60e6)]
    for f in sorted(files, key=os.path.getmtime, reverse=True)[:6]:
        try:
            for g in lab_reports.load(f).get("games", []):
                v = (g.get("replay") or "").split(";")[0].split(",")
                if len(v) >= 4:
                    spot = (float(v[2]), float(v[3]))
                    break
        except Exception:
            continue
        if spot:
            break
    _PLUNGER_REST[table] = spot
    return spot


def waiting(rests, plunger, r=9, near=25):
    """Which of the balls lying still wait in the shooter lane: the one on the plunger, and every ball stacked on one that waits
    (touching it, higher up, still in the lane). Their places in `rests`."""
    if not plunger:
        return set()
    out = {i for i, p in enumerate(rests) if math.dist(p[:2], plunger) < near}
    grew = bool(out)
    while grew:
        more = {i for i, p in enumerate(rests) if i not in out and abs(p[0] - plunger[0]) < 2 * r
                and any(p[1] > rests[j][1] and math.dist(p[:2], rests[j][:2]) < 2 * r + 4 for j in out)}
        out |= more
        grew = bool(more)
    return out


def stuck_summary(d):
    trials = d.get("trials", [])
    out = collections.Counter(t.get("outcome", "?") for t in trials)
    spots = []
    # 2026-12-08: a ball that rolls back into the shooter lane and sits on the plunger is waiting to be plunged, not
    # stuck (it was 8–9 of 80 drops on five tables, accepted as "stuck" at the same spot on each). Counted apart.
    plunger = d.get("plunger") or plunger_rest(d.get("table"))
    shooter, stops = 0, collections.defaultdict(list)
    for t in trials:
        if t.get("outcome") == "stuck" and t.get("rest"):
            x, y = t["rest"][:2]
            if plunger and abs(x - plunger[0]) < 15 and abs(y - plunger[1]) < 15:
                shooter += 1
                continue
            # How far the ball travelled from its drop: a ball that stuck a few points from where it was dropped was
            # most likely dropped inside a part; one that came from far away found a real trap.
            far = round(math.hypot(x - t["drop"][0], y - t["drop"][1])) if len(t.get("drop", [])) >= 2 else 999
            for s in spots:
                if abs(s[0] - x) < 15 and abs(s[1] - y) < 15:
                    s[2] += 1
                    s[3] = max(s[3], far)
                    break
            else:
                s = [round(x), round(y), 1, far]
                spots.append(s)
            stops[s[0], s[1]] += [(k, None) for k in t.get("stops") or [t.get("stop")]]
    return dict(drops=len(trials), stuck=out.get("stuck", 0) - shooter, shooter_lane=shooter, moving=out.get("moving", 0),
                freed=sum(1 for t in trials if t.get("flipFreed")), spots=sorted(spots, key=lambda s: -s[2]),
                why=[dict(Y.spot(v, d.get("table", "")), at=list(k)) for k, v in stops.items()])


def windows_summary(d):
    by = collections.defaultdict(list)
    for t in d.get("trials", []):
        o = t.get("outcome")
        if o and o not in ("none", "drain"):
            by[(t.get("flipper", "?"), o)].append(t.get("actualDelay", t.get("plannedDelay", 0)))
    res = collections.defaultdict(dict)
    for (fl, shot), ds in by.items():
        res[fl][shot] = dict(trials=len(ds), mid=round(statistics.median(ds), 3), lo=round(min(ds), 3), hi=round(max(ds), 3))
    drains = collections.Counter(t.get("flipper", "?") for t in d.get("trials", []) if t.get("outcome") == "drain")
    out = dict(trials=len(d.get("trials", [])), shots=res, drains=dict(drains))
    if d.get("cradles"):
        out["cradles"] = d["cradles"]
    return out


def play_summary(d):
    R.SKILLS[:] = list(SKILLS)
    a = R.analyze(d)
    games = [g for g in d["games"] if g["skill"] in SKILLS]
    rate, lo, hi = R.rate_band(games)
    skills = {}
    balls = {r["skill"]: r for r in a["ball_rows"]}
    for r in a["drain_rows"]:
        k = r["skill"]
        gs = [g for g in games if g["skill"] == k]
        skills[k] = dict(games=len(gs), drains_per_min=round(r["per_min"], 2), lo=round(r["per_min_lo"], 2),
                         hi=round(r["per_min_hi"], 2), seconds_per_ball=round(balls[k]["median"]) if k in balls else None,
                         verdict=balls[k]["verdict"] if k in balls else "", median_score=statistics.median(g["score"] for g in gs))
    aim_games = [g for g in games if g["skill"] in ("advanced", "expert")]
    reached = sorted({n for g in aim_games for n in g.get("objectives", {})})
    objectives = [o["name"] for o in a["objectives"]] or a["names"]
    aims = {}
    intent = collections.Counter()
    for g in aim_games:
        for k, v in g.get("aims", {}).items():
            if k.startswith(("pass@", "feed>")):
                continue
            cur = aims.setdefault(k, [0, 0])
            cur[0] += v[0]; cur[1] += v[1]
        for k, v in g.get("intent", {}).items():
            intent[k] += v
    unreached = [o for o in objectives if o not in reached] if len(aim_games) >= 2 else []
    whys = {id(i): w for _, i, w in Y.explain_games(d)}
    return dict(games=len(games), drains_per_min=round(rate, 2), lo=round(lo, 2), hi=round(hi, 2), skills=skills,
                incidents=[dict(kind=i["kind"], x=round(i["x"]), y=round(i["y"]), skill=s, why=whys.get(id(i))) for _, s, i in a["incidents"] if not held_on_purpose(d["table"], i)],
                objectives=objectives, reached=reached, unreached=unreached, aims=aims, intent=dict(intent), flags=a["flags"])


# ---------------------------------------------------------------- the layout fingerprint

def display_name(table):
    """The name the generated timings use for a runner name (greyinvasion → Grey Invasion)."""
    return next(iter(W.resolve_table_filter(table)))


def layout_summary(table, layout):
    """This table's layout beside the ones its shot timings were measured on (PlayLabWindows.measured)."""
    state = W.parse_existing_swift(W.DEFAULT_OUT)
    name = display_name(table)
    # The kinds of timing this table has, whether or not anything vouches for them. A plunge power is hand-set until a
    # sweep has written it, so it only counts once it's measured.
    kinds = [k for k, key in (("cradle", "shots"), ("inlane", "inlane"), ("pass", "passDelay")) if name in state[key]]
    measured = state["measured"].get(name, {})
    kinds += [k for k in measured if k not in kinds]
    out = dict(hash=layout["hash"], bodies=len(layout["bodies"]), kinds={k: measured.get(k) for k in kinds})
    old = {m["layout"] for m in measured.values()} - {layout["hash"]}
    for f in sorted(glob.glob(os.path.join(ROOT, "ShotLab", f"shotlab-{SLUGS.get(table, table)}-*.json")), reverse=True):
        if not old:
            break
        try:
            then = json.load(open(f)).get("layout") or {}
        except Exception:
            continue
        if then.get("hash") in old:      # the sweep itself is still here: say what is different
            a, b = collections.Counter(then["bodies"]), collections.Counter(layout["bodies"])
            out.setdefault("changes", {})[then["hash"]] = [sum((a - b).values()), sum((b - a).values())]
            old.discard(then["hash"])
    return out


def stale_kinds(l):
    return [k for k, m in l["kinds"].items() if m and m["layout"] != l["hash"]]


def layout_checks(table, l):
    out = []
    stale, unknown = stale_kinds(l), [k for k, m in l["kinds"].items() if not m]
    for k in stale:
        m = l["kinds"][k]
        gone, new = l.get("changes", {}).get(m["layout"], (None, None))
        out.append(("WARN", f"{k} timings stale: measured on layout {m['layout']} ({m['commit']}, {m['date']}), the table is now "
                    f"{l['hash']}" + (f" ({gone} bodies gone, {new} new)" if gone is not None else "")))
    if stale:
        out.append(("WARN", f"sweep again: tools/lab_refresh.py {table} --only {','.join(stale)}  (or this check with --refresh-stale)"))
    if unknown:
        out.append(("NOTE", f"{', '.join(unknown)} timings carry no layout (measured before 2026-12-24): one sweep gives them one"))
    fresh = [k for k in l["kinds"] if k not in stale and k not in unknown]
    if fresh:
        out.append(("OK", f"{', '.join(fresh)} timings were measured on this layout ({l['hash']}, {l['bodies']} bodies)"))
    if not l["kinds"]:
        out.append(("NOTE", "no shot timings for this table yet"))
    return out


# ---------------------------------------------------------------- the comparison

FAR = 100   # pt: a stuck ball that travelled at least this far from its drop found a real trap


def far_of(sp):
    return sp[3] if len(sp) > 3 else 999


def spot_text(sp):
    return f"({sp[0]}, {sp[1]}) ×{sp[2]}" + (f" from up to {sp[3]} pt away" if len(sp) > 3 and sp[3] != 999 else "")


def compare(now, old):
    """[(level, text)] — level FAIL / WARN / OK / NOTE. `old` may be None (nothing accepted yet)."""
    out = []
    s, so = now.get("stuck"), (old or {}).get("stuck")
    if s:
        if so is None:
            out.append(("WARN" if s["stuck"] else "OK", f"stuck balls: {s['stuck']} of {s['drops']} drops"
                        + (" at " + ", ".join(spot_text(sp) for sp in s["spots"][:6]) if s["spots"] else "")
                        + " (nothing accepted yet: look at each spot once — the plunger's rest is not a trap)"))
        else:
            new = [sp for sp in s["spots"] if not any(abs(sp[0] - o[0]) < 20 and abs(sp[1] - o[1]) < 20 for o in so["spots"])]
            real = [sp for sp in new if far_of(sp) >= FAR]
            near = [sp for sp in new if far_of(sp) < FAR]
            if real:
                out.append(("FAIL", "new stuck spot(s) reached from a distance: " + ", ".join(spot_text(sp) for sp in real)))
            if near:
                out.append(("WARN", "new stuck spot(s) right where the ball was dropped (probably dropped inside a part): "
                            + ", ".join(spot_text(sp) for sp in near)))
            if new:
                pass
            elif s["stuck"] > so["stuck"] + 2:
                out.append(("WARN", f"more stuck balls at the known spots: {so['stuck']} → {s['stuck']} of {s['drops']}"))
            else:
                out.append(("OK", f"stuck balls: {s['stuck']} of {s['drops']} (accepted {so['stuck']} of {so['drops']}), no new spot"))
        if s.get("shooter_lane"):
            out.append(("NOTE", f"{s['shooter_lane']} drop(s) came to rest on the plunger (waiting to be plunged, not counted as stuck)"))
    for label, key in (("shot", "windows"), ("inlane", "inlane"), ("pass", "pass")):
        w, wo = now.get(key), (old or {}).get(key)
        if w:
            n_shots = sum(len(v) for v in w["shots"].values())
            if wo is None:
                out.append(("NOTE", f"{label} windows: {n_shots} from {len(w['shots'])} flippers (nothing accepted to compare with)"))
            else:
                bad = False
                for fl in sorted(set(w["shots"]) | set(wo["shots"])):
                    a, b = w["shots"].get(fl, {}), wo["shots"].get(fl, {})
                    for shot in sorted(set(a) | set(b)):
                        x, y = a.get(shot), b.get(shot)
                        if y and not x and y["trials"] >= 3:
                            out.append(("FAIL", f"{label} gone: {shot} from the {fl} flipper (was {y['trials']} flips, {y['lo']}–{y['hi']} s)")); bad = True
                        elif x and not y and x["trials"] >= 3:
                            out.append(("NOTE", f"new {label}: {shot} from the {fl} flipper ({x['trials']} flips, {x['lo']}–{x['hi']} s)"))
                        elif x and y:
                            if abs(x["trials"] - y["trials"]) >= 3 and abs(x["trials"] - y["trials"]) > 0.4 * y["trials"]:
                                out.append(("WARN", f"{label} {shot} from the {fl} flipper: window {y['trials']} → {x['trials']} flips")); bad = True
                            elif (x["lo"] > y["hi"] + 0.01 or x["hi"] < y["lo"] - 0.01) and min(x["trials"], y["trials"]) >= 3:
                                out.append(("WARN", f"{label} {shot} from the {fl} flipper: window moved {y['lo']}–{y['hi']} → {x['lo']}–{x['hi']} s")); bad = True
                if not bad:
                    out.append(("OK", f"{label} windows: {n_shots}, none gone or moved"))
    p, po = now.get("play"), (old or {}).get("play")
    if p:
        if p["incidents"]:
            out.append(("FAIL", f"{len(p['incidents'])} watchdog incident(s): " + ", ".join(
                f"{i['kind']} at ({i['x']}, {i['y']})" for i in p["incidents"][:5])))
        else:
            out.append(("OK", f"no watchdog incidents in {p['games']} robot games"))
        if po:
            if p["lo"] > po["hi"] or p["hi"] < po["lo"]:
                out.append(("WARN", f"drain rate changed: {po['drains_per_min']} ({po['lo']}–{po['hi']}) → "
                                    f"{p['drains_per_min']} ({p['lo']}–{p['hi']}) per minute"))
            else:
                out.append(("OK", f"drain rate {p['drains_per_min']} per minute (accepted {po['drains_per_min']}, bands overlap)"))
            lost = sorted(set(po["reached"]) - set(p["reached"]))
            if lost:
                out.append(("WARN", "objectives the advanced/expert robots reached before but not now: " + ", ".join(lost)))
        else:
            out.append(("NOTE", f"drain rate {p['drains_per_min']} ({p['lo']}–{p['hi']}) per minute (nothing accepted to compare with)"))
        for k in SKILLS:
            if k in p["skills"] and p["skills"][k]["seconds_per_ball"] is not None:
                sk = p["skills"][k]
                out.append(("NOTE", f"{k}: {sk['seconds_per_ball']} s a ball — {sk['verdict']}"))
        for shot, (tried, made) in sorted(p.get("aims", {}).items()):
            if tried >= 5 and made == 0:
                out.append(("WARN", f"0%-hit aim: {shot} (0/{tried} in advanced/expert)"))
        unreached = p.get("unreached", [])
        if unreached:
            shown = ", ".join(unreached[:8]) + ("…" if len(unreached) > 8 else "")
            out.append(("NOTE", f"{len(unreached)} objective(s) not reached by advanced/expert: {shown}"))
        intent = p.get("intent", {})
        total_intent = sum(intent.get(k, 0) for k in ("goal", "lit", "feeder", "ignored"))
        if total_intent >= 15:
            ignored = intent.get("ignored", 0)
            pct = ignored / total_intent
            if pct > 0.25:
                out.append(("WARN", f"high ignored-lit rate: {100 * pct:.0f}% ({ignored}/{total_intent} aimed flips)"))
            else:
                out.append(("OK", f"intent: {intent.get('goal', 0)} goal, {intent.get('lit', 0)} lit, "
                                  f"{intent.get('feeder', 0)} feeder, {ignored} ignored"))
    r = now.get("rules")
    if r:
        n_scripts = len(r.get("scripts", {})) or (1 if r.get("done") else 0)
        script_note = f" across {n_scripts} scripts" if n_scripts > 1 else ""
        if r.get("fail", 0) > 0 or not r.get("done"):
            details = "; ".join(r.get("failures", [])[:4])
            msg = f"rules lab: {r.get('pass', 0)} passed, {r.get('fail', 0)} failed{script_note}"
            if details:
                msg += f" ({details})"
            out.append(("FAIL", msg))
        else:
            out.append(("OK", f"rules lab: {r.get('pass', 0)} passed, 0 failed{script_note}"))
    rd, rdo = now.get("rules_doc"), (old or {}).get("rules_doc")
    if rd:
        drift = []
        if rd.get("broken_refs"):
            drift.append("broken covers: " + ", ".join(rd["broken_refs"][:4]))
        if rd.get("dup_ids"):
            drift.append("duplicate IDs: " + ", ".join(rd["dup_ids"][:4]))
        if rd.get("missing_sections"):
            drift.append("missing sections: " + ", ".join(rd["missing_sections"][:4]))
        if drift:
            out.append(("FAIL", "rulesheet drift: " + "; ".join(drift)))
        else:
            cov_msg = f"rulesheet coverage: {rd['passing']}/{rd['total']} rules live-passing ({rd['pct']:.0f}%)"
            if rd["passing"] < rd["covered"]:
                out.append(("WARN", f"{cov_msg} ({rd['covered'] - rd['passing']} covered rule(s) not passing)"))
            elif rdo and rd["passing"] < rdo.get("passing", 0):
                out.append(("WARN", f"{cov_msg} (dropped from {rdo['passing']}/{rdo['total']})"))
            else:
                out.append(("OK", cov_msg))
    return out


def show(table, checks, summary_path=None):
    order = {"FAIL": 0, "WARN": 1, "OK": 2, "NOTE": 3}
    fails = sum(1 for lv, _ in checks if lv == "FAIL")
    warns = sum(1 for lv, _ in checks if lv == "WARN")
    print(f"\n== Health check · {table} · " + ("FAILED" if fails else "passed with warnings" if warns else "PASSED")
          + f" ({fails} failed, {warns} warnings)")
    for lv, text in sorted(checks, key=lambda c: order[c[0]]):
        print(f"  {lv:4}  {text}")
    if summary_path:
        print(f"  summary: {os.path.relpath(summary_path, ROOT)}")
    return 1 if fails else 0


# ---------------------------------------------------------------- main

def run_table(table, steps, args, env, games, prefix=""):
    env = dict(env)
    t_start = time.time()
    summary = dict(table=table, date=time.strftime("%Y-%m-%dT%H-%M-%SZ", time.gmtime()), fast=env["FAST"], seed=env["SEED"])
    name = None
    slug = SLUGS.get(table, table)
    if table in MAC_TABLES:
        steps = set(steps) - {"play", "rules", "layout"}
    if table in RULES_ONLY:
        steps = steps & {"rules"}
        if not steps:
            raise SystemExit(f"{table} has a Rules Lab only: --only rules")
    run_rules = "rules" in steps and table in RULES_TABLES
    active_steps = [k for k in ("layout", "stuck", "windows", "inlane", "pass", "play") if k in steps] + (["rules"] if run_rules else [])
    total_steps = len(active_steps)
    step_idx = 0
    tag = f"[{prefix}] " if prefix else ""
    if "layout" in steps:
        step_idx += 1
        log(f"{tag}▶ {step_idx}/{total_steps} the layout fingerprint")

        def layout_now():
            out = run(["tools/shotlab_run.sh", table, "", "", "layout"], env, prefix=prefix)
            env["SKIP_BUILD"] = "1"
            code = [l.split()[2] for l in out.splitlines() if l.startswith("LAYOUT HASH ")]
            bodies = [l.strip()[len("LAYOUT BODY "):] for l in out.splitlines() if l.startswith("LAYOUT BODY ")]
            return layout_summary(table, dict(hash=code[-1], bodies=bodies)) if code and code[-1] != "none" else None

        l = layout_now()
        if l and args.refresh_stale and stale_kinds(l):
            log(f"{tag}▶ stale: {', '.join(stale_kinds(l))} — sweeping again")
            rc = subprocess.call([sys.executable, "tools/lab_refresh.py", table, "--only", ",".join(stale_kinds(l))], cwd=ROOT, env=env)
            if rc != 0:
                sys.exit(rc)
            env.pop("SKIP_BUILD", None)      # the new timings are compiled into the robots
            l = layout_now()
        if l:
            summary["layout"] = l
        else:
            summary["layout_error"] = "the app printed no layout"
    if "stuck" in steps:
        step_idx += 1
        log(f"{tag}▶ {step_idx}/{total_steps} the stuck-ball finder")
        t0 = time.time()
        run(["tools/shotlab_run.sh", table, "", "", "scatter"], env, prefix=prefix)
        env["SKIP_BUILD"] = "1"
        f, d = newest(f"shotlab-{slug}-scatter-*.json", t0)
        if d:
            summary["stuck"] = stuck_summary(d); summary["stuck"]["file"] = os.path.basename(f); name = d.get("table")
        else:
            summary["stuck_error"] = "no scatter result"
    if "windows" in steps:
        step_idx += 1
        log(f"{tag}▶ {step_idx}/{total_steps} the shot windows")
        t0 = time.time()
        run(["tools/shotlab_run.sh", table], env, prefix=prefix)
        env["SKIP_BUILD"] = "1"
        f, d = newest(f"shotlab-{slug}-2*.json", t0, lambda d: d.get("start", "cradle") == "cradle")
        if d:
            summary["windows"] = windows_summary(d); summary["windows"]["file"] = os.path.basename(f); name = name or d.get("table")
        else:
            summary["windows_error"] = "no Shot Lab result"
    if "inlane" in steps:
        step_idx += 1
        log(f"{tag}▶ {step_idx}/{total_steps} the inlane windows")
        t0 = time.time()
        run(["tools/shotlab_run.sh", table, "", "", "inlane"], env, prefix=prefix)
        env["SKIP_BUILD"] = "1"
        f, d = newest(f"shotlab-{slug}-inlane-*.json", t0, lambda d: d.get("start") == "inlane")
        if d:
            summary["inlane"] = windows_summary(d); summary["inlane"]["file"] = os.path.basename(f); name = name or d.get("table")
        else:
            summary["inlane_error"] = "no inlane Shot Lab result"
    if "pass" in steps:
        step_idx += 1
        log(f"{tag}▶ {step_idx}/{total_steps} the post-pass windows")
        t0 = time.time()
        run(["tools/shotlab_run.sh", table, "", "", "pass"], env, prefix=prefix)
        env["SKIP_BUILD"] = "1"
        f, d = newest(f"shotlab-{slug}-pass-*.json", t0, lambda d: d.get("start") == "pass")
        if d:
            summary["pass"] = windows_summary(d); summary["pass"]["file"] = os.path.basename(f); name = name or d.get("table")
        else:
            summary["pass_error"] = "no pass Shot Lab result"
    if "play" in steps:
        step_idx += 1
        log(f"{tag}▶ {step_idx}/{total_steps} robot games (seed {env['SEED']})")
        t0 = time.time()
        out = run(["tools/playlab_run.sh", table, games, "120"], env, prefix=prefix)
        env["SKIP_BUILD"] = "1"
        rep = [l.split("▶ Report: ", 1)[1].strip() for l in out.splitlines() if l.startswith("▶ Report: ")]
        if rep and os.path.isfile(os.path.join(ROOT, rep[-1])):
            d = lab_reports.load(os.path.join(ROOT, rep[-1]))
            summary["play"] = play_summary(d); summary["play"]["file"] = os.path.basename(rep[-1]); name = name or d.get("table")
        else:
            summary["play_error"] = "no Play Lab report"
    if run_rules:
        step_idx += 1
        rules_env = dict(env)
        rules_env.setdefault("RULES_SCRIPT", getattr(args, "rules_script", None) or "all")
        log(f"{tag}▶ {step_idx}/{total_steps} rules lab ({rules_env['RULES_SCRIPT']})")
        out = run(["tools/shotlab_run.sh", table, "ruleslab"], rules_env, prefix=prefix)
        env["SKIP_BUILD"] = "1"
        out = out.rsplit("▶ Retrying launch", 1)[-1]        # a first try that broke off printed its lines too
        if rules_env["RULES_SCRIPT"] == "all":
            for script, room in RULES_ROOMS.get(table, {}).items():     # these again, in the room they are about
                more = run(["tools/shotlab_run.sh", table, "ruleslab"], dict(rules_env, RULES_SCRIPT=script, SKIP_BUILD="1", NL_ROOM=room, SIMCTL_CHILD_NL_ROOM=room), prefix=prefix)
                keep = [l for l in out.splitlines() if f"[{script}]" not in l and not l.startswith(f"RULES SCRIPT {script}:")]
                again = more.rsplit("▶ Retrying launch", 1)[-1].splitlines()
                # A script played alone prints no "RULES SCRIPT" line, only its "RULES DONE": it counts as one.
                again += [re.sub(r" \(\d+ scripts?\)$", "", l.strip()).replace("RULES DONE", "RULES SCRIPT", 1) for l in again if l.startswith(f"RULES DONE {script}:")]
                out = "\n".join(keep + again)
        passes = sum(1 for l in out.splitlines() if l.startswith("RULES PASS "))
        fails = [l[len("RULES FAIL "):].strip() for l in out.splitlines() if l.startswith("RULES FAIL ")]
        scripts = {}
        for l in out.splitlines():
            if l.startswith("RULES SCRIPT "):
                body = l[len("RULES SCRIPT "):]
                if ": pass " in body and " fail " in body:
                    sn, rest = body.split(": pass ", 1)
                    sp, sf = rest.split(" fail ", 1)
                    scripts[sn.strip()] = {"pass": int(sp.strip()), "fail": int(sf.strip())}
        done = any(l.startswith("RULES DONE ") for l in out.splitlines())
        summary["rules"] = {"script": rules_env["RULES_SCRIPT"], "pass": passes, "fail": len(fails),
                            "done": done, "scripts": scripts, "failures": fails,
                            "fast": rules_env["FAST"], "headless": rules_env.get("HEADLESS", "0") == "1"}
        if passes + len(fails) == 0 and not any(l.startswith("RULES TIMEOUT ") for l in out.splitlines()):
            # Nothing was checked: a failure, and no result (the coverage table keeps the last real one).
            del summary["rules"]
            said = [l.strip() for l in out.splitlines() if l.strip()]
            summary["rules_error"] = "no script ran" + (f"; the last line was: {said[-1][:200]}" if said else "")
        if active_steps == ["rules"]:
            summary["fast"] = rules_env["FAST"]             # the speed that was played, not the other steps' default
        late = [l[len("RULES TIMEOUT "):].strip() for l in out.splitlines() if l.startswith("RULES TIMEOUT ")]
        if late:                         # tools/lab_watch.py ended it
            said = [l[len("RULES LAST "):].rstrip() for l in out.splitlines() if l.startswith("RULES LAST ")]
            summary["rules"].update(status="TIMEOUT", done=False, timeout=late[-1], last_lines=said)
            summary["rules"]["failures"] = [f"TIMEOUT: {late[-1]}" + (f"; last: {said[-1]}" if said else "")] + fails
        md_path = RD.rulesheet(table)
        if "rules" in summary and os.path.isfile(md_path):
            a = RD.audit_file(md_path)
            passing = 0
            for rule in a["rules"]:
                if not rule["covers"]:
                    continue
                known = [scripts[s] for s in rule["covers"] if s in scripts]
                if known and all(k.get("fail", 0) == 0 for k in known):
                    passing += 1
            summary["rules_doc"] = {
                "total": a["total"],
                "covered": a["covered"],
                "passing": passing,
                "untested": a["untested"],
                "pct": round(100.0 * passing / a["total"], 1) if a["total"] else 0.0,
                "broken_refs": [f"{rid}:{','.join(miss)}" for rid, miss in a["broken_refs"]],
                "dup_ids": a["dup_ids"],
                "missing_sections": a["missing_sections"],
            }
    summary["table_name"] = name
    summary["minutes"] = round((time.time() - t_start) / 60, 1)
    path = os.path.join(ROOT, "ShotLab", f"health-{table}-{summary['date']}.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    json.dump(summary, open(path, "w"), indent=1)
    acc_path = os.path.join(ACCEPTED, table + ".json")
    old = json.load(open(acc_path)) if os.path.isfile(acc_path) else None
    checks = (layout_checks(table, summary["layout"]) if "layout" in summary else []) + compare(summary, old)
    for k in ("layout_error", "stuck_error", "windows_error", "inlane_error", "pass_error", "play_error", "rules_error"):
        if k in summary:
            checks.append(("FAIL", f"{k.split('_')[0]} step produced nothing: {summary[k]}"))
    rc = show(name or table, checks, path)
    print(f"  took {summary['minutes']} min" + ("" if old else " · no accepted results yet: rerun with --accept to save these"))
    if args.accept and any(k in summary for k in ("layout_error", "stuck_error", "windows_error", "inlane_error", "pass_error", "play_error", "rules_error")):
        print("  NOT accepted: a step produced nothing (an incomplete reference would hide later problems)")
    elif args.accept:
        os.makedirs(ACCEPTED, exist_ok=True)
        json.dump(summary, open(acc_path, "w"), indent=1)
        print(f"  accepted → {os.path.relpath(acc_path, ROOT)}")
    return rc, name or table, checks, summary["minutes"]


def sim_devices():
    raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
    d = json.loads(raw)
    return {x["name"]: x["udid"] for devs in d["devices"].values() for x in devs}


def provision_simulators(base_device, count):
    devs = sim_devices()
    if base_device not in devs:
        raise SystemExit(f"No simulator named '{base_device}' (set DEVICE=...)")
    base_udid = devs[base_device]
    pool = [base_device]
    for k in range(2, count + 1):
        name = f"{base_device} · lab {k}"
        if name not in devs:
            log(f"▶ Cloning '{base_device}' → '{name}' (once; reused by future --jobs runs)")
            rc = subprocess.call(["xcrun", "simctl", "clone", base_udid, name], stdout=subprocess.DEVNULL)
            if rc != 0:
                log(f"▶ Clone failed; capping parallel jobs at {len(pool)}")
                break
        pool.append(name)
    return pool, base_udid


def build_once(base_udid, env):
    derived = env.get("DERIVED", "build/playlab")
    os.makedirs(os.path.join(ROOT, derived), exist_ok=True)
    log_path = os.path.join(ROOT, derived, "build.log")
    log("▶ Building once (Debug, simulator) for parallel workers…")
    cmd = ["xcodebuild", "-project", "GreyInvasionPinball.xcodeproj", "-scheme", "GreyInvasionPinball",
           "-configuration", "Debug", "-sdk", "iphonesimulator", "-destination", f"id={base_udid}",
           "-derivedDataPath", derived,
           "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "CODE_SIGN_IDENTITY=", "build"]
    build_id = subprocess.check_output(["tools/lab_build_id.sh", "describe"], cwd=ROOT, text=True).strip()
    with open(log_path, "w") as lf:
        rc = subprocess.call(cmd, cwd=ROOT, stdout=lf, stderr=subprocess.STDOUT)
    if rc != 0:
        log(f"Build failed (full log: {derived}/build.log)")
        sys.exit(1)
    apps = glob.glob(os.path.join(ROOT, derived, "Build/Products/*iphonesimulator*/*.app"))
    if not apps:
        log(f"No .app built under {derived}")
        sys.exit(1)
    subprocess.check_call(["tools/lab_build_id.sh", "write", apps[0], build_id], cwd=ROOT)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("table", nargs="?")
    ap.add_argument("--all", action="store_true", help="run health checks on all 8 tables")
    ap.add_argument("--accept", action="store_true", help="save this run as the table's accepted results")
    ap.add_argument("--only", default="layout,stuck,windows,play,rules", help="which steps: layout,stuck,windows,inlane,pass,play,rules")
    ap.add_argument("--all-windows", action="store_true", help="include inlane and pass sweeps in addition to default steps")
    ap.add_argument("--refresh", action="store_true", help="run lab_refresh.py first to refresh sweeps and generated Swift tables")
    ap.add_argument("--refresh-stale", action="store_true", help="when the layout step finds stale timings, sweep those again before the rest (one table at a time)")
    ap.add_argument("--jobs", "-j", type=int, default=int(os.environ.get("JOBS", "1")),
                    help="parallel Simulator workers for multi-table runs (auto-clones DEVICE as needed)")
    ap.add_argument("--gui", action="store_true", help="render Metal frames (FAST=N) instead of zero-render HEADLESS=1")
    ap.add_argument("--rules-script", default="all", help="RulesLab script(s) to run (default: all)")
    ap.add_argument("--sync-rules", action="store_true", help="refresh docs/rules/README.md coverage table after rules run")
    ap.add_argument("--compare", nargs=2, metavar=("NOW", "ACCEPTED"), help="compare two saved summaries; no run")
    args = ap.parse_args()
    if args.compare:
        now, old = (json.load(open(f)) for f in args.compare)
        sys.exit(show(now.get("table", "?"), compare(now, old)))
    if args.all or args.table == "all":
        tables = list(ALL_TABLES)
    elif args.table:
        tables = [t.strip() for t in args.table.split(",") if t.strip()]
    else:
        ap.error("table (greyinvasion, cthulhu, monsoon, lamplight, grandtour, chomp, neon, quest, or --all)")
    steps = set(args.only.split(","))
    if args.all_windows:
        steps |= {"inlane", "pass"}
    env = dict(os.environ)
    env.setdefault("FAST", "8")
    env.setdefault("SEED", "12345")
    if "HEADLESS" not in env:
        env["HEADLESS"] = "0" if args.gui else "1"
    problem = lab_device.find(env.get("DEVICE", "iPhone 18 Pro Max"))[1]
    if problem and not set(tables) <= MAC_TABLES:
        sys.exit(problem)
    drops, games = env.get("DROPS", "80"), env.get("GAMES", "2")
    env["DROPS"] = drops
    if args.refresh:
        log("▶ Refreshing calibrations via tools/lab_refresh.py")
        refresh_arg = "--all" if len(tables) > 1 else tables[0]
        rc = subprocess.call([sys.executable, "tools/lab_refresh.py", refresh_arg], cwd=ROOT, env=env)
        if rc != 0:
            sys.exit(rc)
        # 2026-12-24: build again. The new timings are compiled into the robots; until now the games after a refresh were
        # still played with the old ones.
        env.pop("SKIP_BUILD", None)
    jobs = 1 if args.refresh_stale else max(1, min(args.jobs, len(tables)))
    t_batch = time.time()
    results = []
    if jobs > 1:
        base_device = env.get("DEVICE", "iPhone 18 Pro Max")
        pool, base_udid = provision_simulators(base_device, jobs)
        if not env.get("SKIP_BUILD"):
            build_once(base_udid, env)
            env["SKIP_BUILD"] = "1"
        dev_q = queue.Queue()
        for d in pool:
            dev_q.put(d)
        log(f"▶ Running {len(tables)} tables across {len(pool)} parallel Simulators (HEADLESS={env['HEADLESS']})…")
        def worker(table):
            dev = dev_q.get()
            try:
                w_env = dict(env)
                w_env["DEVICE"] = dev
                log(f"\n=== [{table}] starting on '{dev}' ===")
                return table, run_table(table, steps, args, w_env, games, prefix=table)
            finally:
                dev_q.put(dev)
        by_table = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(pool)) as ex:
            for table, res in ex.map(worker, tables):
                by_table[table] = res
        results = [by_table[t] for t in tables]
    else:
        for idx, table in enumerate(tables, 1):
            if len(tables) > 1:
                log(f"\n=== [{idx}/{len(tables)}] Health check · {table} ===")
            results.append(run_table(table, steps, args, env, games))
    if len(results) > 1:
        wall = round((time.time() - t_batch) / 60, 1)
        print(f"\n== Batch health summary (wall {wall} min) ==")
        for rc, label, checks, mins in results:
            fails = sum(1 for lv, _ in checks if lv == "FAIL")
            warns = sum(1 for lv, _ in checks if lv == "WARN")
            status = "FAILED" if fails else "WARN" if warns else "PASSED"
            print(f"  {label:20} {status:6}  ({fails} failed, {warns} warnings, {mins} min)")
    if (args.sync_rules or args.accept) and "rules" in steps:
        RD.sync_readme(RD.load_all())
    sys.exit(1 if any(r[0] != 0 for r in results) else 0)


if __name__ == "__main__":
    main()
