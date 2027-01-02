#!/usr/bin/env python3
"""Pinball Lab · every table on one page (macOS). One row a table, one column a check, from the newest run of each check.

    tools/lab_grid.py                        # only make the page, from the runs there are (a second)
    tools/lab_grid.py --run quick            # first run the quick checks on every table (all but robot games, 2-4 min a table)
    ON_MAC=1 tools/lab_grid.py --run quick   # … on the Mac itself, without a simulator
    tools/lab_grid.py --run full monsoon     # … or everything, robot games twice from two seeds (15 min a table on the Mac), on the tables named

The page is ShotLab/readiness.html, always the same file. Under the grid it shows how each table's numbers moved from run to run. A check counts as old when the table's code has changed since it
ran. The judging is tools/lab_ready.py's, against each table's reference if it has one.
"""
import argparse, collections, datetime, glob, html, json, os, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_health as H  # noqa: E402
import lab_ready as R  # noqa: E402
import playlab_rooms as P  # noqa: E402

LAB = os.path.join(ROOT, "ShotLab")
APP = os.path.join(ROOT, "GreyInvasionPinball")
Row = collections.namedtuple("Row", "number title key folder")
TABLES = [Row(*t) for t in (
    (1, "Orbit Pinball", "orbit", "Orbit"), (2, "Grey Invasion", "greyinvasion", "TableScene.swift TableLayout.swift Slingshot.swift Ramp.swift Flipper.swift"),
    (3, "Cthulhu Rising", "cthulhu", "Cthulhu"), (4, "Monsoon", "monsoon", "Monsoon"), (5, "The Lamplight", "lamplight", "Lamplight"),
    (6, "Grand Tour", "grandtour", "Tour"), (7, "CHOMP!", "chomp", "Chomp"), (8, "Neon Labyrinth", "neon", "NeonLabyrinth"),
    (9, "Quest & Flipper", "quest", "QuestFlipper"), (10, "9 to Alive", "alive", "NineToAlive"), (11, "The Naturalist", "naturalist", "Naturalist"),
    (12, "Kaiju Protocol", "kaiju", "Kaiju"), (13, "Kaiju: Claude Cut", "kaijucut", "KaijuCut"), (14, "Table 14", "tablex", "TableX"),
    (15, "Table 15", "tabley", "TableY"), (16, "Window Seat", "windowseat", "WindowSeat"), (17, "Midnight Coaster", "midnight", "Midnight"))]
QUICK = tuple(s for s in R.STEPS if s != "play")


def can(key):
    """The checks there is a lab for on this table."""
    if key in H.RULES_ONLY:
        return ("rules",)
    if key in H.MAC_TABLES | H.SHOTS_ONLY:
        return ("stuck", "walls", "windows", "slings")
    return R.STEPS if key in H.ALL_TABLES else ()


def when(stamp):
    return datetime.datetime.strptime(stamp, "%Y-%m-%dT%H-%M-%SZ").replace(tzinfo=datetime.timezone.utc).timestamp()


def changed(row):
    """When the table's own code last changed: its last commit, or an uncommitted file's time."""
    paths = [os.path.join("GreyInvasionPinball", p) for p in row.folder.split()]
    git = lambda *a: subprocess.run(["git", *a, "--", *paths], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True).stdout
    last = float(git("log", "-1", "--format=%ct").strip() or 0)
    for l in git("status", "--porcelain", "-uall").splitlines():
        p = os.path.join(ROOT, l[3:].strip('"'))
        if p.endswith(".swift") and os.path.isfile(p):
            last = max(last, os.path.getmtime(p))
    return last


def newest(key):
    """One run put together from the newest result of each check, with each check's date and page."""
    now, dates, pages = dict(table=key, errors={}, steps=[]), {}, {}
    for f in sorted(glob.glob(os.path.join(LAB, f"ready-{key}-2*.json")), reverse=True):
        d = json.load(open(f))
        for s in d["steps"]:
            if s in dates or s not in can(key) or s not in d and s not in d["errors"]:
                continue
            dates[s], pages[s] = d["date"], os.path.basename(f)[:-5] + ".html"
            now["steps"].append(s)
            if s in d:
                now[s] = d[s]
            if s in d["errors"]:
                now["errors"][s] = d["errors"][s]
    return now, dates, pages


def reason(whys):
    """The commonest reason for these stuck balls, in a few words."""
    known = collections.Counter(w["title"] for w in whys if w and w["kind"] != "unknown").most_common(1)
    return f": {known[0][0].lower()}" if known else ""


def short(step, now):
    d = now.get(step)
    if not d:
        return "gave nothing"
    if step == "timings":
        stale = [k for k in H.stale_kinds(d) if k != "feeds"]
        return "older layout" if stale else "up to date"
    if step == "stuck":
        return f"{d['stuck']} of {d['drops']} stuck" + reason([w for w in d.get("why", [])])
    if step == "walls":
        return f"{d['offTable']} off the table"
    if step == "windows":
        return f"{sum(len(v) for v in d['shots'].values())} shots"
    if step == "rules":
        s = d.get("sheet")
        return f"{d['fail']} failed" if d["fail"] or not d["done"] else f"{d['pass']} passed, {s['passing']} of {s['total']} rules in full" if s else f"{d['pass']} passed"
    if step == "play":
        found = [i for part in (d, d.get("second") or {}) for i in (part.get("health") or {}).get("incidents", [])]
        return f"{len(d['summary']['games']) + len(((d.get('second') or {}).get('summary') or {}).get('games', []))} games" + (f", {len(found)} stuck or lost" + reason([i.get("why") for i in found]) if found else "")
    k = [s for s in d["pairs"] if s["kicked"]]
    return "/".join(f"{100 * s['kickedLost'] / s['kicked']:.0f}%" for s in k) + " lost"


# What is followed over time: the check, its name, how it is read from a run, how it is written, and which way is worse (0: neither).
TRENDS = (
    ("stuck", "Stuck balls", lambda d: 100 * d["stuck"] / d["drops"] if d["drops"] else None, "{:.1f}%", 1),
    ("walls", "Off the table", lambda d: d["offTable"], "{:.0f}", 1),
    ("windows", "Shots that can be made", lambda d: sum(len(v) for v in d["shots"].values()), "{:.0f}", -1),
    ("rules", "Rule checks passed", lambda d: d["pass"], "{:.0f}", -1),
    ("play", "Drains a minute, all robots", lambda d: d["health"]["drains_per_min"], "{:.2f}", 0),
    ("play", "Watchdog incidents", lambda d: len(d["health"]["incidents"]), "{:.0f}", 1),
    ("slings", "Kicked balls lost", lambda d: 100 * sum(p["kickedLost"] for p in d["pairs"]) / max(1, sum(p["kicked"] for p in d["pairs"])), "{:.0f}%", 1))


def history(key, most=8):
    """[(name, [(day, value as text, value)], worse)]: each number's last different runs, oldest first."""
    out = {t[1]: [] for t in TRENDS}
    for f in sorted(glob.glob(os.path.join(LAB, f"ready-{key}-2*.json"))):
        with open(f) as src:
            d = json.load(src)
        for step, name, read, form, _ in TRENDS:
            if step in d.get("steps", ()) and d.get(step):
                try:
                    v = read(d[step])
                except (KeyError, TypeError):            # a run from before this was kept
                    continue
                if v is not None:
                    out[name].append((d["date"][:10], form.format(v), v))
    return [(name, out[name][-most:], worse) for _, name, _, _, worse in TRENDS if len(out[name]) > 1]


def spots_of(places):
    once = []
    for p in places:
        if apart([p], once):
            once.append(p)
    places = once
    return ", ".join(f"({round(x)}, {round(y)})" for x, y, *_ in places[:4]) + (f" and {len(places) - 4} more" if len(places) > 4 else "")


def apart(new, old, near=25):
    """The places in `new` that aren't in `old`."""
    return [p for p in new if not any(abs(p[0] - q[0]) < near and abs(p[1] - q[1]) < near for q in old)]


def share(a, n, b, m):
    """Whether two shares differ by more than luck (3 standard errors)."""
    mid = (a + b) / max(1, n + m)
    return n and m and abs(a / n - b / m) > 3 * (max(mid * (1 - mid), 0.002) * (1 / n + 1 / m)) ** 0.5


def against(step, now, was):
    """What one check found this time and not the time before: [("worse" | "better" | "changed", text)]. Luck is left out."""
    out = []
    add = lambda word, text: out.append((word, text))
    if step == "timings":
        if now["hash"] != was["hash"]:
            add("changed", "the layout is another one")
        a, b = set(H.stale_kinds(now)) - {"feeds"}, set(H.stale_kinds(was)) - {"feeds"}
        if a - b:
            add("worse", f"timings now from an older layout: {', '.join(sorted(a - b))}")
        if b - a:
            add("better", f"timings measured again: {', '.join(sorted(b - a))}")
    elif step == "stuck":
        a, b = apart(now["spots"], was["spots"]), apart(was["spots"], now["spots"])
        if a:
            add("worse", f"stuck at {spots_of(a)}, not before")
        if b:
            add("better", f"nothing stuck at {spots_of(b)} any more")
        if not a and not b and share(now["stuck"], now["drops"], was["stuck"], was["drops"]):
            add("worse" if now["stuck"] / now["drops"] > was["stuck"] / was["drops"] else "better", f"{was['stuck']} of {was['drops']} stuck before, {now['stuck']} of {now['drops']} now")
    elif step == "walls":
        if now["offTable"] != was["offTable"]:
            add("worse" if now["offTable"] > was["offTable"] else "better", f"{was['offTable']} balls off the table before, {now['offTable']} now")
        real = lambda d, n: [g["at"] for g in d["leakSpots"] if g["inGameSpeed"] >= n]
        a, b = apart(real(now, 3), real(was, 1)), apart(real(was, 3), real(now, 1))
        if a:
            add("worse", f"balls get through at {spots_of(a)}, not before")
        if b:
            add("better", f"nothing gets through at {spots_of(b)} any more")
        a, b = ([g["at"] for g in d["stuckSpots"]] for d in (now, was))
        if apart(a, b):
            add("worse", f"fast balls stuck at {spots_of(apart(a, b))}, not before")
        if apart(b, a):
            add("better", f"no fast ball stuck at {spots_of(apart(b, a))} any more")
    elif step == "windows":
        a, b = ({(f, s) for f, shots in d["shots"].items() for s, v in shots.items() if v["trials"] >= 2} for d in (now, was))
        a1, b1 = ({(f, s) for f, shots in d["shots"].items() for s in shots} for d in (now, was))
        if b - a1:
            add("worse", "can't be made any more: " + ", ".join(f"{s} ({f})" for f, s in sorted(b - a1)))
        if a - b1:
            add("better", "can be made now: " + ", ".join(f"{s} ({f})" for f, s in sorted(a - b1)))
    elif step == "rules":
        if (now["fail"], now["done"]) != (was["fail"], was["done"]):
            add("worse" if now["fail"] > was["fail"] or was["done"] and not now["done"] else "better", f"{was['fail']} failed before, {now['fail']} now" + ("" if now["done"] else ", and the run didn't finish"))
        if now["pass"] != was["pass"]:
            add("worse" if now["pass"] < was["pass"] else "better", f"{was['pass']} checks passed before, {now['pass']} now")
        a, b = ((d.get("sheet") or {}).get("passing") for d in (now, was))
        if a is not None and b is not None and a != b:
            add("worse" if a < b else "better", f"{b} rules fully tested before, {a} now")
    elif step == "play":
        a, b = now["health"], was["health"]
        if a["drains_per_min"] and (a["lo"] > b["hi"] or a["hi"] < b["lo"]):
            add("changed", f"{b['drains_per_min']:.2f} drains a minute before, {a['drains_per_min']:.2f} now")
        a, b = ([(i["x"], i["y"]) for part in (d, d.get("second") or {}) for i in (part.get("health") or {}).get("incidents", [])] for d in (now, was))
        if apart(a, b):
            add("worse", f"balls stuck or lost at {spots_of(apart(a, b))}, not before")
        if apart(b, a):
            add("better", f"no ball stuck or lost at {spots_of(apart(b, a))} this time")
    elif step == "slings" and len(now["pairs"]) == len(was["pairs"]):
        for i, (a, b) in enumerate(zip(now["pairs"], was["pairs"])):
            if share(a["kickedLost"], a["kicked"], b["kickedLost"], b["kicked"]):
                x, y = 100 * a["kickedLost"] / a["kicked"], 100 * b["kickedLost"] / b["kicked"]
                add("worse" if x > y else "better", (f"slings {i + 1}: " if len(now["pairs"]) > 1 else "") + f"{y:.0f}% of kicked balls lost before, {x:.0f}% now")
    return out


def since_last(key):
    """{check: (the day of the run before, against(…))}: each check's newest run beside the one before it."""
    two = {}
    for f in sorted(glob.glob(os.path.join(LAB, f"ready-{key}-2*.json")), reverse=True):
        if all(len(two.get(s, ())) == 2 for s in can(key)):
            break
        with open(f) as src:
            d = json.load(src)
        for s in can(key):
            if d.get(s) and len(two.setdefault(s, [])) < 2:
                two[s].append((d["date"][:10], d[s]))
    out = {}
    for s, runs in two.items():
        if len(runs) == 2:
            try:
                out[s] = (runs[1][0], against(s, runs[0][1], runs[1][1]))
            except (KeyError, TypeError, ZeroDivisionError):      # the run before is from when less was kept
                continue
    return out


SPEEDS = (("tall", "iPad screen, upright"), ("wide", "iPad screen, on its side"), ("iphone", "iPhone frames"), ("ipad", "iPad frames"))
SPEED_CHECKS = dict(stuck="stuck balls", windows="shots", rules="rules")


def at_speed(row):
    """The newest tools/lab_speed.py run of a table: {way: (state, words, [what differs], [what differed once])}, its day and whether the table changed since."""
    files = sorted(glob.glob(os.path.join(LAB, f"speed-{row.key}-2*.json")))
    if not files:
        return None
    with open(files[-1]) as f:
        d = json.load(f)
    broken = [f"the lab's own {SPEED_CHECKS[c]} run gave nothing: {x['error']}" for c, x in d["differences"].get("lab", {}).items()]
    ways = {}
    for w, _ in SPEEDS:
        real, luck = ([f"{SPEED_CHECKS[c]}: {x}" for c, by in d[k].get(w, {}).items() for x in by.values()] for k in ("differences", "luck"))
        ways[w] = ("LOOK" if real and w in ("iphone", "ipad") and set(d["differences"][w]) == {"windows"} else "FAIL" if real else "missing" if broken else "PASS", f"{len(real)} differ{'s' if len(real) == 1 else ''}" if real else "nothing to compare with" if broken else "the same", real + broken * (w == "tall"), luck)
    return dict(ways=ways, date=d["date"][:10], old=when(d["date"]) < changed(row))


def turned(points, worse):
    """What the newest run says against the one before: "" (the same, or a share within 3 points), "better", "worse" or "changed"."""
    a, b = points[-2], points[-1]
    return "" if a[1] == b[1] or a[1].endswith("%") and abs(b[2] - a[2]) < 3 else "changed" if not worse else "worse" if (b[2] - a[2]) * worse > 0 else "better"


def line(points):
    """A small line of the values, the newest marked."""
    v = [p[2] for p in points]
    lo, hi = min(v), max(v)
    xy = [(4 + 92 * i / (len(v) - 1), 20 - 16 * ((x - lo) / (hi - lo) if hi > lo else 0.5)) for i, x in enumerate(v)]
    return ("<svg class='trend' viewBox='0 0 100 24' aria-hidden='true'><polyline points='" + " ".join(f"{x:.1f},{y:.1f}" for x, y in xy)
            + f"'/><circle cx='{xy[-1][0]:.1f}' cy='{xy[-1][1]:.1f}' r='3'/></svg>")


def build():
    rows = []
    for row in TABLES:
        checks = can(row.key)
        now, dates, pages = newest(row.key)
        last = changed(row)
        ref = R.reference(row.key)
        judged = R.judge(now, ref)
        cells = collections.OrderedDict()
        for s in R.STEPS:
            c = [x for x in judged if x[0] == s]
            if s not in dates:
                cells[s] = dict(state="none" if s not in checks else "missing", text="no lab yet" if s not in checks else "not run", notes=[])
                continue
            state = "FAIL" if any(x[1] == "FAIL" for x in c) else "LOOK" if any(x[1] == "WARN" for x in c) else "PASS" if any(x[1] == "PASS" for x in c) else "SEEN"
            cells[s] = dict(state=state, text=short(s, now), old=when(dates[s]) < last, date=dates[s][:10], page=pages[s], notes=[(x[1], x[2]) for x in c])
        for s, (day, found) in since_last(row.key).items():
            if "date" in cells[s]:
                cells[s].update(before=day, found=found)
        got = [c for c in cells.values() if "date" in c]
        fails = [R.TITLES[s] for s, c in cells.items() if c["state"] == "FAIL"]
        missing = [s for s in checks if cells[s]["state"] == "missing"]
        old = any(c.get("old") for c in got)
        if not checks:
            word, level = "No labs yet", "none"
        elif fails:
            word, level = "Not ready", "FAIL"
        elif not got:
            word, level = "Not checked", "missing"
        elif missing or old:
            word, level = "Run it again" if old else "Checks missing", "missing"
        elif set(checks) != set(R.STEPS):
            word, level = "Clean so far", "SEEN"
        elif ref:
            word, level = "Ready", "PASS"
        else:
            word, level = "No reference yet", "SEEN"
        rows.append(dict(row=row, cells=cells, word=word, level=level, history=history(row.key), speed=at_speed(row)))
    return rows


MARK = dict(PASS="✓", FAIL="✕", LOOK="!", SEEN="·", missing="–", none="")


def page(rows):
    e = html.escape
    day = lambda d: datetime.date.fromisoformat(d).strftime("%-d %b")
    n = collections.Counter(r["level"] for r in rows)
    made = datetime.datetime.now().strftime("%-d %B %Y, %H:%M")
    out = ["""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Pinball Lab: are the tables ready?</title><style>
:root{color-scheme:light dark;--bg:#fff;--ink:#1c1c1e;--dim:#66666c;--line:#dededf;--ok:#1b7f3b;--okb:#e6f4ea;--bad:#b3261e;--badb:#fce8e6;--look:#8a5a00;--lookb:#fdf1d6;--seenb:#f1f1f3}
@media(prefers-color-scheme:dark){:root{--bg:#151517;--ink:#ececef;--dim:#a0a0a8;--line:#333338;--ok:#7ddc97;--okb:#17301f;--bad:#ff8a80;--badb:#3d1b19;--look:#e3b341;--lookb:#352a10;--seenb:#232327}}
body{font:15px/1.4 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--ink);max-width:1240px;margin:0 auto;padding:24px 16px 60px}h1{margin:0 0 4px;font-size:26px}h2{font-size:18px;margin:32px 0 8px}
.dim{color:var(--dim);font-size:14px}.wide{overflow-x:auto;margin-top:16px}table{border-collapse:separate;border-spacing:3px;width:100%;min-width:980px}th{text-align:left;font-size:13px;color:var(--dim);font-weight:600;padding:4px 8px}
td{padding:7px 8px;border-radius:5px;vertical-align:top;font-size:14px}td.t{font-weight:600;white-space:nowrap}td small{display:block;color:var(--dim);font-size:12px}td a{color:inherit;text-decoration:none}td a:hover{text-decoration:underline}
.PASS{background:var(--okb)}.FAIL{background:var(--badb)}.LOOK{background:var(--lookb)}.SEEN{background:var(--seenb)}.missing,.none{color:var(--dim)}.missing{box-shadow:inset 0 0 0 1px var(--line)}
b.PASS{color:var(--ok);background:none}b.FAIL{color:var(--bad);background:none}b.LOOK{color:var(--look);background:none}b.SEEN{background:none}.old{outline:2px dashed var(--look);outline-offset:-2px}
.trend{width:100px;height:24px;display:block}.trend polyline{fill:none;stroke:var(--dim);stroke-width:1.5}.trend circle{fill:var(--ink)}table.h{min-width:0;width:auto;margin:6px 0}
details{border-top:1px solid var(--line);padding:8px 0}summary{cursor:pointer;font-weight:600}ul{margin:6px 0 10px;padding-left:22px}li{margin:3px 0}.key span{display:inline-block;padding:2px 9px;border-radius:5px;margin:0 6px 4px 0;font-size:13px}</style>""",
           f"<h1>Are the tables ready?</h1><p class='dim'>{made}. The newest run of each check. Tap a cell for that run's page.</p>",
           "<p class='key'><span class='PASS'>✓ fine</span><span class='LOOK'>! worth a look</span><span class='FAIL'>✕ fails</span><span class='SEEN'>· measured, nothing to compare with</span>"
           "<span class='missing'>– not run</span><span class='old'>table changed since</span></p>",
           "<div class='wide'><table><tr><th>Table<th>Now" + "".join(f"<th>{R.TITLES[s]}" for s in R.STEPS) + "</tr>"]
    for r in rows:
        t = r["row"]
        out.append(f"<tr><td class='t'>{t.number} · {e(t.title)}<td class='{r['level']}'>{r['word']}")
        for s, c in r["cells"].items():
            body = f"{MARK[c['state']]} {e(c['text'])}" + (f"<small>{day(c['date'])}{', table changed since' if c['old'] else ''}</small>" if "date" in c else "")
            words = [w for w, _ in c.get("found", ())]
            if words:
                w = "worse" if "worse" in words else "better" if "better" in words else "changed"
                body += f"<small><b class='{dict(worse='FAIL', better='PASS', changed='LOOK')[w]}'>{dict(worse='▼ worse', better='▲ better', changed='◆ changed')[w]}</b> than the run before</small>".replace("changed</b> than", "changed</b> since")
            if "page" in c:
                body = f"<a href='{c['page']}'>{body}</a>"
            out.append(f"<td class='{c['state']}{' old' if c.get('old') else ''}'>{body}")
        out.append("</tr>")
    out.append("</table></div><h2>What changed since the run before</h2><p class='dim'>Each check's newest run beside the one before it. Shares that differ only by luck are left out, but one ball at a new place can still be luck.</p>")
    quiet, alone = [], []
    for r in rows:
        name = f"{r['row'].number} · {e(r['row'].title)}"
        found = [(s, c["before"], w, x) for s, c in r["cells"].items() for w, x in c.get("found", ())]
        if found:
            found.sort(key=lambda f: ("worse", "changed", "better").index(f[2]))
            out.append(f"<details open><summary>{name}</summary><ul>" + "".join(f"<li><b class='{dict(worse='FAIL', better='PASS', changed='LOOK')[w]}'>{w.capitalize()}</b> · {R.TITLES[s]}: {e(x)} <span class='dim'>(before: {day(d)})</span></li>" for s, d, w, x in found) + "</ul></details>")
        elif any("before" in c for c in r["cells"].values()):
            quiet.append(name)
        elif any("date" in c for c in r["cells"].values()):
            alone.append(name)
    if quiet:
        out.append(f"<p>Nothing changed: {', '.join(quiet)}.</p>")
    if alone:
        out.append(f"<p>Only one run so far: {', '.join(alone)}.</p>")
    out.append("<h2>What each table needs</h2>")
    for r in rows:
        notes = [(s, lv, x) for s, c in r["cells"].items() for lv, x in c["notes"] if lv in ("FAIL", "WARN")]
        rest = [(s, lv, x) for s, c in r["cells"].items() for lv, x in c["notes"] if lv not in ("FAIL", "WARN")]
        if not notes and not rest:
            continue
        li = lambda s, lv, x: f"<li>{'<b class=FAIL>Fails:</b> ' if lv == 'FAIL' else '<b class=LOOK>Look:</b> ' if lv == 'WARN' else ''}{R.TITLES[s]}: {e(x)}</li>"
        out.append(f"<details{' open' if any(lv == 'FAIL' for _, lv, _ in notes) else ''}><summary>{r['row'].number} · {e(r['row'].title)}: {r['word'].lower()}</summary><ul>"
                   + "".join(li(*x) for x in notes) + "</ul>" + (f"<details><summary class='dim'>Everything else that was found</summary><ul>{''.join(li(*x) for x in rest)}</ul></details>" if rest else "") + "</details>")
    fast = [r for r in rows if r["speed"]]
    if fast:
        out.append("<h2>In a device's frames, and on an iPad</h2><p class='dim'>The labs play in even steps. Here stuck balls, shots and rules were played again on an iPad's screen, and in uneven frames with some dropped, as on a device, "
                   "and set beside the lab's own answers. In uneven frames, only what comes back in more runs, and not in control runs with even frames, counts. It says nothing about how smooth a real device is, or whether something is cut off at the screen's edge.</p>"
                   "<div class='wide'><table><tr><th>Table" + "".join(f"<th>{t}" for _, t in SPEEDS) + "</tr>")
        for r in fast:
            v = r["speed"]
            out.append(f"<tr><td class='t'>{r['row'].number} · {e(r['row'].title)}<small>{day(v['date'])}{', table changed since' if v['old'] else ''}</small>"
                       + "".join(f"<td class='{v['ways'][w][0]}{' old' if v['old'] else ''}'>{MARK[v['ways'][w][0]]} {e(v['ways'][w][1])}" for w, _ in SPEEDS) + "</tr>")
        out.append("</table></div>")
        for r in fast:
            real = [(t, x) for w, t in SPEEDS for x in r["speed"]["ways"][w][2]]
            luck = [(t, x) for w, t in SPEEDS for x in r["speed"]["ways"][w][3]]
            if real or luck:
                li = lambda found: "".join(f"<li>{t} · {e(x)}</li>" for t, x in found)
                out.append(f"<details{' open' if real else ''}><summary>{r['row'].number} · {e(r['row'].title)}</summary>" + (f"<ul>{li(real)}</ul>" if real else "")
                           + (f"<p class='dim'>Luck: not seen again, or about as often in even frames:</p><ul class='dim'>{li(luck)}</ul>" if luck else "") + "</details>")
    out.append("<h2>How the numbers have moved</h2><p class='dim'>Each check's last runs, oldest first. A different setting or more balls can move a number a little.</p>")
    for r in rows:
        if not r["history"]:
            continue
        moved = [(name, turned(p, w)) for name, p, w in r["history"]]
        worse = [name.lower() for name, t in moved if t == "worse"]
        out.append(f"<details{' open' if worse else ''}><summary>{r['row'].number} · {e(r['row'].title)}: "
                   + (f"<b class='LOOK'>worse than the run before: {e(', '.join(worse))}</b>" if worse else "nothing worse than the run before") + "</summary><div class='wide'><table class='h'>")
        for (name, p, w), (_, t) in zip(r["history"], moved):
            out.append(f"<tr><td>{e(name)}<td>{line(p)}<td>{' → '.join(e(x[1]) for x in p)}<td class='dim'>{day(p[0][0])} to {day(p[-1][0])}<td>" + (f"<b class='{dict(worse='LOOK', better='PASS').get(t, 'SEEN')}'>{t}</b>" if t else "the same"))
        out.append("</table></div></details>")
    hard = [(r, P.newest(r["row"].key)) for r in rows if r["row"].key in P.TABLES]
    if any(d for _, d in hard):
        out.append("<h2>How hard each room or floor is</h2><p class='dim'>How often the robots cleared it once their ball came in, hardest first (tools/playlab_rooms.py). Tap a name for the whole page.</p>")
    for r, d in hard:
        if not d:
            continue
        folder, run = d
        share = lambda c: c["cleared"] / c["visits"] if c["visits"] else 0
        order = sorted(run["rooms"], key=lambda k: sum(share(c) for c in run["rooms"][k].values()))
        old = when(run["date"]) < changed(r["row"])
        out.append(f"<details open><summary><a href='{folder}/index.html'>{r['row'].number} · {e(r['row'].title)}</a> <span class='dim'>{day(run['date'][:10])}{', table changed since' if old else ''}</span></summary><div class='wide'><table class='h'><tr><th>"
                   + "".join(f"<th>{s.capitalize()}" for s in P.SKILLS) + "</tr>")
        for k in order:
            out.append(f"<tr><td class='t'>{e(P.NAMES.get(k, k))}" + "".join(
                f"<td class='{'missing' if c['visits'] < 5 else 'FAIL' if share(c) < 0.2 else 'LOOK' if share(c) < 0.5 else 'PASS'}'>{100 * share(c):.0f}%<small>{c['cleared']} of {c['visits']}</small>"
                for c in (run["rooms"][k][s] for s in P.SKILLS)) + "</tr>")
        out.append("</table></div></details>")
    path = os.path.join(LAB, "readiness.html")
    open(path + ".new", "w").write("".join(out) + "</html>\n")
    os.replace(path + ".new", path)
    print(f"{'Table':24}{'Now':18}" + "".join(f"{R.TITLES[s][:16]:18}" for s in R.STEPS))
    for r in rows:
        print(f"{str(r['row'].number) + ' ' + r['row'].title:24}{r['word']:18}" + "".join(f"{MARK[c['state']] + ' ' + c['text'] + ('*' if c.get('old') else ''):18}" for c in r["cells"].values()))
    for r in rows:
        for s, c in r["cells"].items():
            for w, x in c.get("found", ()):
                print(f"{r['row'].title}: {w}: {R.TITLES[s].lower()}: {x}")
    for r in fast:
        for w, t in SPEEDS:
            for x in r["speed"]["ways"][w][2]:
                print(f"{r['row'].title}: differs: {t}: {x}")
    print("* the table has changed since\nREADINESS PAGE: " + path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("tables", nargs="*")
    ap.add_argument("--run", choices=("quick", "full"), help="run the checks first")
    a = ap.parse_args()
    wrong = [t for t in a.tables if t not in {r.key for r in TABLES}]
    if wrong:
        ap.error("no such table: " + ", ".join(wrong))
    if a.run:
        env = dict(os.environ)
        for row in TABLES:
            steps = [s for s in can(row.key) if a.run == "full" or s in QUICK]
            if not steps or a.tables and row.key not in a.tables:
                continue
            t0 = time.time()
            print(f"▶ {row.title}", flush=True)
            p = subprocess.run([sys.executable, "tools/lab_ready.py", row.key, "--only", ",".join(steps)] + (["--twice"] if a.run == "full" else []), cwd=ROOT, env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            said = [l for l in p.stdout.splitlines() if l.startswith("# ")]
            print(f"  {said[0][2:] if said else 'gave no page: ' + (p.stdout.strip().splitlines() or ['nothing printed'])[-1][:160]} ({(time.time() - t0) / 60:.1f} min)", flush=True)
            if row.key not in H.MAC_TABLES:
                env["SKIP_BUILD"] = "1"          # one build for every table in the simulator
            page_now = build()
            sys.stdout.flush()
            with open(os.devnull, "w") as quiet:
                was, sys.stdout = sys.stdout, quiet
                try:
                    page(page_now)               # the page fills up as the tables finish
                finally:
                    sys.stdout = was
    page(build())


if __name__ == "__main__":
    main()
