#!/usr/bin/env python3
"""Pinball Lab · is this table ready? One command, one page that says READY or NOT READY and why (macOS, Simulator).

    tools/lab_ready.py monsoon                 # everything (about 30 min: 60 robot games a skill)
    tools/lab_ready.py monsoon --accept        # … and make this run the table's reference
    tools/lab_ready.py monsoon --only walls,stuck,windows,rules      # the quick part, about 3 min
    tools/lab_ready.py monsoon --play ShotLab/playlab-monsoon-….json.gz     # robot games that were already played
    tools/lab_ready.py --page ShotLab/ready-monsoon-….json          # write the page of a finished run again

The checks, and when each one fails:
  timings  the robots' shot timings were measured on another layout (tools/lab_refresh.py measures them again)
  stuck    a ball stays stuck at a spot the reference doesn't have
  walls    a ball leaves the table at a speed games reach: always. Balls that get through a wall and stay on: at a new spot, or
           clearly more than in the reference
  windows  a shot that the reference has can't be made from the cradle any more
  rules    a Rules Lab script fails, or fewer rules are fully tested and passing than in the reference. Only rules whose
           sheet says `asserted: full` count (docs/rules/<table>.md); the others are listed
  play     60 games a skill, seeded: a watchdog incident, or drains a minute or time per ball outside the reference's band
           (the 99 % interval of tools/playlab_brief.py). Other changes are named, and don't fail the table

The reference is tools/lab_accepted/ready/<table>.json. Without one, only what is wrong on any table can fail.
With --twice the robots play a second set from another seed. A ball stuck in either fails the table; drains outside the reference's band
in only one of the two are named and don't.
The clock closes long games (20 min for an expert), so those are shown apart, and where it closed a tenth of a skill's games or
more, the first TOEND games (4) are played again to the last ball.
Environment: ON_MAC=1 (no simulator: the app built for the Mac, tools/play_mac, some ten times faster), GAMES (60), TOEND (4; 0 = none), SEED (20261225), DEVICE, DERIVED, SKIP_BUILD, as the runners take them.
"""
import argparse, collections, html, json, math, os, re, statistics, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_health as H  # noqa: E402
import lab_reports as LR  # noqa: E402
import lab_why as Y  # noqa: E402
import playlab_brief as B  # noqa: E402
import rules_doc as RD  # noqa: E402

LAB = os.path.join(ROOT, "ShotLab")
REFERENCES = os.path.join(ROOT, "tools", "lab_accepted", "ready")
TO_END = 7200         # seconds of table time a "to the last ball" game may take
STEPS = ("timings", "stuck", "walls", "windows", "rules", "play", "slings")      # slings last: it throws the robots' balls again
TITLES = dict(timings="Robot shot timings", stuck="Stuck balls", walls="Walls", windows="Shots", rules="Rules", play="Robot games", slings="Slings")
SAME_SPOT = 30.0


def sh(cmd, env):
    print("  $ " + " ".join(cmd), flush=True)
    p = subprocess.run(cmd, cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if "Build failed" in p.stdout:
        sys.exit(p.stdout[-2000:])
    if "error: no simulator named" in p.stdout:
        sys.exit(p.stdout[p.stdout.index("error: no simulator named"):].splitlines()[0])
    return p.stdout


def reference(table):
    path = os.path.join(REFERENCES, table + ".json")
    return json.load(open(path)) if os.path.isfile(path) else None


# ---------------------------------------------------------------- measuring

def fully_tested(table, scripts):
    """The rules whose sheet says every clause is asserted, and which of them pass in this run."""
    path = RD.rulesheet(table)
    if not os.path.isfile(path):
        return None
    full, passing, partly, failing = [], [], [], []
    for r in RD.audit_file(path)["rules"]:
        if r["asserted"] != "full":
            partly.append(r["id"])
            continue
        full.append(r["id"])
        ran = [scripts[s] for s in r["covers"] if s in scripts]
        ok = len(ran) == len(r["covers"]) and ran and all(s["fail"] == 0 and s["pass"] > 0 for s in ran)
        (passing if ok else failing).append(r["id"])
    return dict(total=len(full) + len(partly), full=len(full), passing=len(passing), failing=failing, partly=partly)


def robots(env, table, games, skills=""):
    """The command that plays them: on the Mac itself (ON_MAC=1), or in the simulator."""
    if env.get("ON_MAC"):
        return [sys.executable, "tools/playlab_mac.py", table, "--games", str(games)] + (["--skills", skills] if skills else [])
    return ["tools/playlab_run.sh", table, str(games), "120"] + ([skills] if skills else [])


def measure(table, steps, env, play=None, ref=None):
    out = dict(table=table, date=time.strftime("%Y-%m-%dT%H-%M-%SZ", time.gmtime()), errors={}, steps=[s for s in STEPS if s in steps])
    t0 = time.time()
    health = [k for s, k in (("timings", "layout"), ("stuck", "stuck"), ("windows", "windows"), ("rules", "rules")) if s in steps]
    if health:
        text = sh([sys.executable, "tools/lab_health.py", table, "--only", ",".join(health)], dict(env, SEED="12345"))
        env["SKIP_BUILD"] = "1"
        m = re.search(r"summary: (\S+)", text)
        h = json.load(open(os.path.join(ROOT, m.group(1)))) if m else {}
        out["name"] = h.get("table_name")
        for step, key in (("timings", "layout"), ("stuck", "stuck"), ("windows", "windows"), ("rules", "rules")):
            if step in steps:
                if h.get(key):
                    out[step] = h[key]
                else:
                    out["errors"][step] = h.get(key + "_error") or "the lab gave no result"
        if out.get("rules"):
            out["rules"]["sheet"] = fully_tested(table, out["rules"]["scripts"])
    if "walls" in steps:
        # The reference's top speed, so that both runs fire the same balls.
        same = ["--fastest", f"{ref['walls']['fastest']:.1f}"] if ref and ref.get("walls") else []
        text = sh([sys.executable, "tools/shotlab_leaks.py", table] + same, dict(env, SEED="12345"))
        env["SKIP_BUILD"] = "1"
        m = re.search(r"^LEAKS: (.+)$", text, re.M)
        if m:
            out["walls"] = json.load(open(m.group(1)))
            out["walls"]["file"] = os.path.basename(m.group(1))
            out["name"] = out.get("name") or out["walls"]["table"]
            if out["walls"]["shots"] != out["walls"]["planned"]:
                out["errors"]["walls"] = f"only {out['walls']['shots']} of {out['walls']['planned']} balls were fired"
        else:
            out["errors"]["walls"] = "the lab gave no result: " + (text.strip().splitlines() or ["nothing printed"])[-1][:200]
    if "play" in steps:
        games, played = int(env.get("GAMES", "60")), not play
        if not play:
            text = sh(robots(env, table, games),
                      dict(env, HEADLESS="1", FAST="8", SEED=env.get("SEED", "20261225"), COMPRESS="1", HTML="0"))
            m = re.findall(r"^▶ Report: (.+)$", text, re.M)
            play = m[-1].strip() if m else None
        if play:
            d = LR.load(play)
            s = B.slim(d)
            brief = B.brief(d, play)
            out["play"] = dict(summary=dict(s, report=os.path.basename(LR.stem(play)) + ".json"), games=games, file=os.path.basename(play),
                               brief={k: brief[k] for k in ("intro", "changes", "notes", "moments", "moments_head", "hidden")},
                               health=H.play_summary(d))
            out["name"] = out.get("name") or d["table"]
            out["build"] = B.build_name(s)
            out["play"]["endings"] = {k: B.by_ending([g for g in s["games"] if g["skill"] == k]) for k in B.SKILLS}
            if played and env.get("TWICE") == "1":
                # A second set of games from another seed: one seed can be lucky, and other games find other stuck balls.
                other = str(int(env.get("SEED", "20261225")) + 1)
                apart = os.path.join(LR.SHOTLAB, "second"); os.makedirs(apart, exist_ok=True)
                text = sh(robots(env, table, games), dict(env, SKIP_BUILD="1", SHOTLAB=apart, HEADLESS="1", FAST="8", SEED=other, COMPRESS="1", HTML="0"))
                m = re.findall(r"^▶ Report: (.+)$", text, re.M)
                if m:
                    d2 = LR.load(m[-1].strip())
                    out["play"]["second"] = dict(seed=other, file=os.path.basename(m[-1].strip()), summary=B.slim(d2), health=H.play_summary(d2))
                else:
                    out["errors"]["play"] = "the second set of games gave no report"
            few = int(env.get("TOEND", "4"))
            long = [k for k in B.SKILLS if out["play"]["endings"][k]["closed"]["games"] >= 0.1 * max(1, sum(g["skill"] == k for g in s["games"]))]
            if few and long and played:
                # The same first games again (same seed), this time to the last ball: what the clock hides.
                # Kept apart where the runner can: other tools read a table's newest report in ShotLab/ as its robot games.
                apart = os.path.join(LR.SHOTLAB, "toend"); os.makedirs(apart, exist_ok=True)
                text = sh(robots(env, table, few, ",".join(long)),
                          dict(env, SKIP_BUILD="1", SHOTLAB=apart, HEADLESS="1", FAST="8", SEED=env.get("SEED", "20261225"), COMPRESS="1", HTML="0", CAP=str(TO_END)))
                m = re.findall(r"^▶ Report: (.+)$", text, re.M)
                if m:
                    out["play"]["toEnd"] = dict(file=os.path.basename(m[-1].strip()), cap=TO_END, games=B.slim(LR.load(m[-1].strip()))["games"])
        else:
            out["errors"]["play"] = "no report"
    if "slings" in steps:
        text = sh([sys.executable, "tools/slinglab.py", table], env)
        env["SKIP_BUILD"] = "1"
        m = re.search(r"^SLINGS: (.+)$", text, re.M)
        if m:
            d = json.load(open(m.group(1)))
            out["slings"] = dict(file=os.path.basename(m.group(1)), pairs=list((d.get("summaries") or {}).values()))
            out["name"] = out.get("name") or d["meta"]["name"]
            if not out["slings"]["pairs"]:
                out["errors"]["slings"] = "no slings with an inlane and an outlane beside them"
        else:
            out["errors"]["slings"] = "the lab gave no result: " + (text.strip().splitlines() or ["nothing printed"])[-1][:200]
    out["minutes"] = round((time.time() - t0) / 60, 1)
    out["build"] = out.get("build") or (out.get("walls") or {}).get("build")
    return out


# ---------------------------------------------------------------- judging: [(step, PASS | FAIL | NOTE, text)]

def short_score(v):
    return f"{v / 1e9:.1f}B" if v >= 1e9 else f"{v / 1e6:.1f}M" if v >= 1e6 else f"{v / 1e3:.0f}K"


def near(spot, spots):
    return any(math.dist(spot[:2], s[:2]) < SAME_SPOT for s in spots)


def where(spots, n=5):
    return ", ".join(f"({round(x)}, {round(y)})" for x, y, *_ in spots[:n]) + (f" and {len(spots) - n} more" if len(spots) > n else "")


def reasons(items):
    """One line for each place a ball stuck and each reason, where it is known: [text]."""
    lines = collections.OrderedDict()
    for at, w in items:
        if w and (w["kind"] != "unknown" or w["touching"]):
            key = next((k for k in lines if k[2] == w["kind"] and math.dist(k[:2], at) < SAME_SPOT), (*at[:2], w["kind"]))
            lines.setdefault(key, []).append(w)
    return [f"({round(k[0])}, {round(k[1])}){f', {len(v)} times' if len(v) > 1 else ''}: {v[0]['title']}. {v[0]['text']}" for k, v in lines.items()]


def incidents(found):
    return ", ".join(f"{i['kind']} at ({i['x']}, {i['y']}){Y.short(i.get('why'))}" for i in found[:5])


def judge(now, ref):
    out, ref = [], ref or {}

    def add(step, ok, text):
        out.append((step, ok if isinstance(ok, str) else "NOTE" if ok is None else "PASS" if ok else "FAIL", text))

    for step, why in now["errors"].items():
        add(step, False, f"Not measured: {why}")

    if now.get("timings"):
        t = now["timings"]
        stale, unknown = H.stale_kinds(t), [k for k, m in t["kinds"].items() if not m]
        aimed = [k for k in stale if k != "feeds"]            # `feeds` only says whether to cradle or flip an inlane ball
        add("timings", not aimed, f"Measured on an older layout: {', '.join(aimed)}. Run `tools/lab_refresh.py {now['table']} --only {','.join(aimed)}`"
            if aimed else f"Measured on the table as it is now ({t['hash']})")
        if "feeds" in stale:
            add("timings", None, f"The choice between cradling and flipping an inlane ball is from an older layout: `tools/lab_refresh.py {now['table']} --only feeds`")
        if unknown:
            add("timings", None, f"{', '.join(unknown)}: no layout on record")
        if ref.get("timings") and ref["timings"]["hash"] != t["hash"]:
            add("timings", None, f"The layout has changed since the reference ({ref['timings']['hash']} → {t['hash']})")

    old_stuck = [s for s in (ref.get("stuck") or {}).get("spots", [])] + [g["at"] for g in (ref.get("walls") or {}).get("stuckSpots", [])]
    if now.get("stuck"):
        s = now["stuck"]
        # A ball that came to rest right where it was dropped was most likely dropped inside a part.
        spots = [p for p in s["spots"] if H.far_of(p) >= H.FAR]
        new = [p for p in spots if not near(p, old_stuck)]
        inside = [p for p in s["spots"] if H.far_of(p) < H.FAR and not near(p, old_stuck)]
        if inside:
            known = all(any(w["at"] == list(p[:2]) and w["kind"] not in ("unknown", "inside") for w in s.get("why", [])) for p in inside)
            add("stuck", None, f"Stuck close to where it was dropped{'' if known else ', so probably dropped inside a part'}: {where(inside)}")
        if ref.get("stuck"):
            add("stuck", not new, f"New stuck spots: {where(new)}" if new else f"{s['stuck']} of {s['drops']} dropped balls stuck, no new spot")
        else:
            add("stuck", None, f"{s['stuck']} of {s['drops']} dropped balls stuck" + (f" at {where(spots)}" if spots else ""))
        for line in reasons([(w["at"], w) for w in s.get("why", [])]):
            add("stuck", None, line)

    if now.get("walls"):
        w, wo = now["walls"], ref.get("walls")
        add("walls", w["offTable"] == 0, f"{w['offTable']} of {w['shots']} fast balls left the table, at "
            + where([g["at"] for g in w["leakSpots"] if g["off"] and g["inGameSpeed"]]) if w["offTable"]
            else f"No ball left the table ({w['shots']} fired, up to {w['fastest']:.0f} pt/s, the fastest seen in games)")
        inner = w["leaks"] - w["offTable"]
        if wo:
            was = wo["leaks"] - wo["offTable"]
            limit = was + max(3, math.ceil(2.6 * math.sqrt(max(was, 1))))
            old = [g["at"] for g in wo["leakSpots"]]
            # One ball more or less at a wall is luck; three at a wall where none got through before isn't.
            new = [g["at"] for g in w["leakSpots"] if g["inGameSpeed"] >= 3 and not near(g["at"], old)]
            bad = inner > limit or new
            add("walls", not bad, f"{inner} got through a wall but stayed on the table (reference {was}, limit {limit})" + (f", new at {where(new)}" if new else ""))
        elif inner:
            add("walls", None, f"{inner} got through a wall but stayed on the table: {where([g['at'] for g in w['leakSpots'] if g['inGameSpeed']])}")
        if w["offAtLimit"]:
            add("walls", None, f"{w['offAtLimit']} more left the table at the speed limit ({w['limit']:.0f} pt/s), which no game has reached")
        new = [g["at"] for g in w["stuckSpots"] if not near(g["at"], old_stuck)]
        if wo:
            add("stuck", not new, f"Fast balls stuck at new spots: {where(new)}" if new else f"{w['stuck']} fast balls stuck, no new spot")
        elif w["stuck"]:
            add("stuck", None, f"{w['stuck']} fast balls stuck: {where([g['at'] for g in w['stuckSpots']])}")
        for line in reasons([(g["at"], g.get("why")) for g in w["stuckSpots"]]):
            add("stuck", None, line)

    if now.get("windows"):
        shots = sum(len(v) for v in now["windows"]["shots"].values())
        for name, (x, y, _, _, _, crept) in sorted((now["windows"].get("cradles") or {}).items()):
            if crept > 1.5:              # ShotLab.cradleSlack
                add("windows", False, f"The {name} flipper's ball is still rolling when the sweep flips it: it rests {crept:.1f} pt further on, at ({x:.0f}, {y:.0f}). The sweep stopped there")
        if ref.get("windows"):
            found = H.compare(dict(windows=now["windows"]), dict(windows=ref["windows"]))
            gone = [t for lv, t in found if lv == "FAIL"]
            add("windows", not gone, "; ".join(gone) if gone else f"{shots} shots from a cradle, none gone")
            for lv, t in found:
                if lv in ("WARN", "NOTE") and not gone:
                    add("windows", None, t[0].upper() + t[1:])
        else:
            add("windows", shots > 0, f"{shots} shots can be made from a cradle")

    if now.get("rules"):
        r = now["rules"]
        ok = r["done"] and r["fail"] == 0
        add("rules", ok, f"{r['pass']} checks passed, {r['fail']} failed" + ("" if r["done"] else ", and the run didn't finish")
            + (": " + "; ".join(r["failures"][:3]) if r["failures"] else ""))
        s = r.get("sheet")
        if s:
            was = ((ref.get("rules") or {}).get("sheet") or {}).get("passing")
            add("rules", not s["failing"] and (was is None or s["passing"] >= was),
                f"{s['passing']} of {s['total']} rules are fully tested and pass" + (f" (reference {was})" if was is not None and was != s["passing"] else "")
                + (f". Failing or not run: {', '.join(s['failing'][:6])}" if s["failing"] else ""))
            if s["partly"]:
                add("rules", None, f"Not fully tested, so not counted: {', '.join(s['partly'][:10])}" + (" …" if len(s["partly"]) > 10 else ""))
        else:
            add("rules", None, "This table has no rulesheet")

    if now.get("slings"):
        was = (ref.get("slings") or {}).get("pairs", [])
        for i, s in enumerate(now["slings"]["pairs"]):
            pair = f"Slings {i + 1}: " if len(now["slings"]["pairs"]) > 1 else ""
            for level, text in s["verdict"]:
                add("slings", level, pair + text)
            if i < len(was) and was[i]["kicked"] and s["kicked"]:
                for what, count in (("lost", lambda x: x["kickedLost"]), ("lost down the left outlane", lambda x: x["kickedOutcomes"].get("outlaneLeft", 0)),
                                    ("lost down the right outlane", lambda x: x["kickedOutcomes"].get("outlaneRight", 0))):
                    n, m = s["kicked"], was[i]["kicked"]
                    a, b, mid = count(s) / n, count(was[i]) / m, (count(s) + count(was[i])) / (n + m)
                    worse = a - b > 3 * math.sqrt(max(mid * (1 - mid), 0.005) * (1 / n + 1 / m))
                    if worse or what == "lost":
                        add("slings", not worse, f"{pair}{100 * a:.0f}% of kicked balls {what}, {100 * b:.0f}% in the reference" + (": more than luck explains" if worse else ""))

    if now.get("play"):
        p = now["play"]
        games = p["summary"]["games"]
        n = collections.Counter(g["skill"] for g in games)
        short = [f"{k} {n[k]}" for k in B.SKILLS if n[k] < 0.95 * p["games"]]
        add("play", not short, f"Too few games: {', '.join(short)} of {p['games']}" if short else f"{len(games)} games, {p['games']} a skill")
        inc = p["health"]["incidents"]
        add("play", not inc, f"{len(inc)} watchdog incidents: " + incidents(inc) if inc
            else "No ball stuck, lost or off the table")
        second = p.get("second")
        if second:
            inc = second["health"]["incidents"]
            add("play", not inc, f"Second set of {len(second['summary']['games'])} games (seed {second['seed']}): " + (f"{len(inc)} watchdog incidents: "
                + incidents(inc) if inc else "no ball stuck, lost or off the table"))
            apart = [c for c in B.changes(second["summary"], p["summary"])[0] if c["kind"] in ("drains", "ball")]
            add("play", None, "The two sets differ by more than luck: " + " ".join(B.sentences(apart)[0]) if apart else "The two sets agree on drains and time per ball")
        for line in reasons([((i["x"], i["y"]), i.get("why")) for part in (p, second or {}) for i in (part.get("health") or {}).get("incidents", [])]):
            add("play", None, line)
        whole = (p.get("toEnd") or {}).get("games", [])
        for k in B.SKILLS:
            e = B.by_ending([g for g in games if g["skill"] == k])
            if not e["closed"]["games"]:
                continue
            a, b, n = e["ended"], e["closed"], e["ended"]["games"] + e["closed"]["games"]
            text = f"{k.capitalize()}: the clock closed {b['games']} of {n} games after {b['seconds'] / 60:.0f} min ({b['ball']:.0f} s a ball, score {short_score(b['score'])})"
            text += f"; the {a['games']} that ended by themselves took {a['seconds'] / 60:.0f} min ({a['ball']:.0f} s a ball, score {short_score(a['score'])})" if a["games"] else "; none ended by itself"
            mine = [g for g in whole if g["skill"] == k]
            if mine:
                still = sum(g["endedBy"] == "time" for g in mine)
                text += f". Played to the last ball, the first {len(mine)} took " + ", ".join(f"{g['seconds'] / 60:.0f}" for g in mine) + f" min, median score {short_score(statistics.median(g['score'] for g in mine))}"
                text += f" ({still} still going after {p['toEnd']['cap'] // 60} min)" if still else ""
            add("play", None, text)
        if ref.get("play"):
            found, _, usable, compared = B.changes(p["summary"], ref["play"]["summary"])
            outside = [c for c in found if c["kind"] in ("drains", "ball")]
            other = [c for c in found if c not in outside]
            if not usable:
                add("play", None, "Not compared with the reference: too few games in one of them")
            else:
                again = [c for c in B.changes(second["summary"], ref["play"]["summary"])[0] if c["kind"] in ("drains", "ball")] if second else outside
                if outside and not again:
                    add("play", "WARN", "Only in the first of the two sets: " + " ".join(B.sentences(outside)[0]))
                    outside = []
                add("play", not outside, " ".join(B.sentences(outside)[0]) if outside else "Drains and time per ball are within the reference's band for every skill")
                for line in B.sentences(other)[0]:
                    add("play", None, line)
        else:
            for k in B.SKILLS:
                s = p["health"]["skills"].get(k)
                if s:
                    add("play", None, f"{k.capitalize()}: {s['drains_per_min']:.2f} drains a minute ({s['lo']:.2f}–{s['hi']:.2f}), {s['seconds_per_ball']} s a ball")
    return out


# ---------------------------------------------------------------- the page

def verdict(now, checks, ref):
    fails = [c for c in checks if c[1] == "FAIL"]
    if fails:
        return "NOT READY"
    if now.get("accepted"):
        return "REFERENCE SET"
    missing = [TITLES[s] for s in STEPS if s not in now["steps"]]
    return "INCOMPLETE" if missing else "READY" if ref else "NO REFERENCE YET"


def page(now, checks, ref, stem):
    name, v = now.get("name") or now["table"], verdict(now, checks, ref)
    by = collections.OrderedDict((s, [c for c in checks if c[0] == s]) for s in STEPS)
    state = {s: "not run" if s not in now["steps"] and not c else "FAIL" if any(x[1] == "FAIL" for x in c) else "LOOK" if any(x[1] == "WARN" for x in c) else "PASS" if any(x[1] == "PASS" for x in c) else "measured"
             for s, c in by.items()}
    fails = [c for c in checks if c[1] == "FAIL"]
    lead = {"NOT READY": f"{len(fails)} thing{'s' if len(fails) != 1 else ''} to fix or accept.",
            "READY": "Every check passed." + (" Some are worth a look." if any(c[1] == "WARN" for c in checks) else ""), "REFERENCE SET": "Nothing is wrong, and later runs are compared with this one.", "INCOMPLETE": "Nothing failed, but not every check was run.",
            "NO REFERENCE YET": "Nothing is wrong by itself, but there is no reference to compare with (--accept makes this run it)."}[v]
    about = f"{now['date'][:10]} · build {now.get('build') or '?'} · reference " + ("this run" if now.get("accepted") else f"of {B.day(ref['date'])}" if ref else "none") + f" · took {now['minutes']:.0f} min"
    brief = (now.get("play") or {}).get("brief")
    md = [f"# {name}: {v}", "", lead, "", about, "", "| Check | Result | What was found |", "|---|---|---|"]
    for s, c in by.items():
        first = next((x for lv in ("FAIL", "WARN") for x in c if x[1] == lv), c[0] if c else None)
        md.append(f"| {TITLES[s]} | {'**FAIL**' if state[s] == 'FAIL' else state[s]} | {first[2].replace('|', '/') if first else ''} |")
    md.append("")
    for s, c in by.items():
        if c:
            md += [f"## {TITLES[s]}", ""] + [f"- {'**FAIL** ' if x[1] == 'FAIL' else '**LOOK** ' if x[1] == 'WARN' else 'Note: ' if x[1] == 'NOTE' else ''}{x[2]}" for x in c] + [""]
    if brief:
        md += ["## Moments to watch", "", brief["moments_head"] or "None found.", ""] + [f"- {t}\n  `{c}`" for t, c in brief["moments"]]
    open(stem + ".md", "w").write("\n".join(md).rstrip() + "\n")

    e = html.escape
    code = lambda t: re.sub(r"`([^`]+)`", r"<code>\1</code>", e(t))
    color = {"READY": "#1b7f3b", "NOT READY": "#b3261e"}.get(v, "#8a5a00")
    h = [f"""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(name)}: {v}</title><style>
:root{{color-scheme:light dark;--bg:#fff;--fg:#1c1c1e;--soft:#6b6b70;--line:#e2e2e6;--bad:#b3261e;--ok:#1b7f3b;--look:#8a5a00}}
@media(prefers-color-scheme:dark){{:root{{--bg:#151517;--fg:#ececef;--soft:#a0a0a8;--line:#333338;--bad:#ff8a80;--ok:#7ddc97;--look:#e3b341}}}}
body{{font:16px/1.5 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);max-width:820px;margin:0 auto;padding:24px 16px 60px}}
h1{{margin:0 0 4px}}h2{{margin:32px 0 6px;font-size:19px}}.v{{display:inline-block;background:{color};color:#fff;font-weight:700;padding:4px 14px;border-radius:6px;margin:6px 0}}
.soft{{color:var(--soft);font-size:14px}}table{{border-collapse:collapse;width:100%;margin-top:18px}}td,th{{text-align:left;vertical-align:top;padding:8px 10px 8px 0;border-top:1px solid var(--line)}}
.FAIL{{color:var(--bad);font-weight:700}}.PASS{{color:var(--ok);font-weight:600}}.LOOK{{color:var(--look);font-weight:700}}li{{margin:4px 0}}code{{font-size:13px;overflow-wrap:anywhere}}svg{{max-width:320px;height:auto;border-radius:8px}}
</style><h1>{e(name)}</h1><div class="v">{v}</div><p>{e(lead)}</p><p class="soft">{e(about)}</p><table><tr><th>Check<th>Result<th>What was found</tr>"""]
    for s, c in by.items():
        first = next((x for lv in ("FAIL", "WARN") for x in c if x[1] == lv), c[0] if c else None)
        h.append(f"<tr><td>{TITLES[s]}<td class='{state[s]}'>{state[s]}<td>{code(first[2]) if first else ''}</tr>")
    h.append("</table>")
    for s, c in by.items():
        if not c:
            continue
        h.append(f"<h2>{TITLES[s]}</h2><ul>" + "".join(f"<li>{'<span class=FAIL>FAIL</span> ' if x[1] == 'FAIL' else '<span class=LOOK>LOOK</span> ' if x[1] == 'WARN' else ''}{code(x[2])}</li>" for x in c) + "</ul>")
        picture = os.path.join(LAB, (now.get("walls") or {}).get("file", "").replace(".json", ".svg"))
        if s == "walls" and os.path.isfile(picture) and now["walls"]["leakSpots"]:
            h.append("<p class='soft'>Red: a ball got through at a speed games reach. Orange: only at the speed limit. Yellow: stuck.</p>" + open(picture).read())
    if brief:
        h.append(f"<h2>Moments to watch</h2><p class='soft'>{e(brief['moments_head'] or 'None found.')}</p><ul>"
                 + "".join(f"<li>{e(t)}<br><code>{e(c)}</code></li>" for t, c in brief["moments"]) + "</ul>")
    open(stem + ".html", "w").write("\n".join(h) + "</html>\n")
    print("\n" + "\n".join(md[:14 + len(STEPS) - 6]) + "\n")
    print(f"READY PAGE: {stem}.html")
    return v


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table", nargs="?")
    ap.add_argument("--only", help="some of: " + ",".join(STEPS))
    ap.add_argument("--play", metavar="REPORT", help="robot games already played, instead of new ones")
    ap.add_argument("--twice", action="store_true", help="a second set of robot games from another seed (also TWICE=1)")
    ap.add_argument("--accept", action="store_true", help="make this run the table's reference")
    ap.add_argument("--page", metavar="READY.json", help="judge and write the page of a finished run again")
    a = ap.parse_args()
    if a.page:
        now, stem = json.load(open(a.page)), os.path.splitext(a.page)[0]
    elif a.table:
        steps = [s for s in (a.only or ("stuck,walls,windows,slings" if a.table in H.MAC_TABLES | H.SHOTS_ONLY else ",".join(STEPS))).split(",") if s]
        if a.table in H.MAC_TABLES | H.SHOTS_ONLY:                      # no robots or rules to check on it yet
            steps = [s for s in steps if s not in ("timings", "rules", "play")]
        if set(steps) - set(STEPS):
            ap.error("no such check: " + ", ".join(sorted(set(steps) - set(STEPS))))
        if a.table in H.RULES_ONLY and set(steps) != {"rules"}:
            ap.error(f"{a.table} has a Rules Lab only: --only rules")
        if a.twice:
            os.environ["TWICE"] = "1"
        now = measure(a.table, steps, dict(os.environ), a.play, reference(a.table))
        stem = os.path.join(LAB, f"ready-{a.table}-{now['date']}")
        json.dump(now, open(stem + ".json", "w"), separators=(",", ":"))
    else:
        ap.error("a table (greyinvasion, cthulhu, monsoon, lamplight, grandtour, …)")
    path = os.path.join(REFERENCES, now["table"] + ".json")
    ref = reference(now["table"])
    if a.accept:
        if now["errors"] or set(now["steps"]) != set(STEPS):
            sys.exit("NOT accepted: a reference needs every check, " + (f"and these gave nothing: {', '.join(now['errors'])}" if now["errors"] else "this run left some out"))
        now["accepted"] = True
        keep = dict(now, play={k: now["play"][k] for k in ("summary", "games", "file", "health")})
        os.makedirs(REFERENCES, exist_ok=True)
        json.dump(keep, open(path, "w"), separators=(",", ":"))
        print(f"Accepted: the reference of {now['table']} is now this run ({os.path.relpath(path, ROOT)})")
    v = page(now, judge(now, ref), ref, stem)
    sys.exit(0 if v in ("READY", "REFERENCE SET", "NO REFERENCE YET", "INCOMPLETE") else 1)


if __name__ == "__main__":
    main()
