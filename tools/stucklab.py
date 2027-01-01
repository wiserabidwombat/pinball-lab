#!/usr/bin/env python3
"""Pinball Lab · the Stuck Lab: one page that says where a ball can get stuck on a table, how, and how likely it is.

    tools/stucklab.py monsoon                        # every way of dropping, each stuck spot played back 200 times, the page
    tools/stucklab.py cthulhu --scenario cthulhuup   # with the table set up another way (moving parts: tools/shotlab_run.sh has the names)
    tools/stucklab.py --read ShotLab/stuck-….json    # the page again

What it drops, only where a ball can be (tools/shotlab_drops.py):
  calm     DROPS balls (300), up to 600 pt/s
  fast     as many, up to the fastest ball of the table's robot games
  three    a third as many times three balls together
and on a table with a ride test, what got stuck in the ramps and loops. A ball counts as stuck when it lies still for 4 s and one flip
of every flipper doesn't move it, and as going in circles when it keeps moving inside 60 pt for 6 s. A ball on the plunger is
waiting, and so is one stacked on a ball that waits.

Each spot's ball is then dropped again REPLAYS times (200), a little differently each time (± 5 pt, ± 3°, ± 10 % speed). Ending there one
time in ten or more: a trap. Less often: rare. Never again: luck. Whether the robots' balls come near it says if it matters in play.

Environment: DEVICE, DERIVED, SKIP_BUILD, SEED (12345), DROPS, REPLAYS. Writes ShotLab/stuck-<table>-<stamp>.html and .json.
"""
import argparse, collections, html, json, math, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_health as H  # noqa: E402
import lab_reports  # noqa: E402
import lab_why as Y  # noqa: E402
import shotlab_leaks as L  # noqa: E402
import shotlab_stuck as S  # noqa: E402

LAB = L.LAB
NEAR = 18.0
WAYS = collections.OrderedDict(calm="dropped gently", fast="dropped at game speed", three="three balls together", rides="in a ramp or loop")
VERDICT = dict(trap="Trap", rare="Rare", luck="Luck", circle="Goes in circles")


def lab(table, start, env, scenario="", **more):
    p = subprocess.run(["tools/shotlab_run.sh", table, scenario, "", start], cwd=ROOT, env=dict(env, **{k: str(v) for k, v in more.items()}),
                       stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    env["SKIP_BUILD"] = "1"
    m = re.findall(r"^SHOT LAB: (?:walls )?saved (?:.* )?to (.+)$", p.stdout, re.M)
    if not m or not os.path.isfile(m[-1]):
        sys.exit(f"STUCK LAB: no result from {start}: " + (p.stdout.strip().splitlines() or ["nothing printed"])[-1][:200])
    return m[-1]


def found(d, way, plunger, r):
    """The stuck and circling balls of one run: [dict(at, way, drop, touching, path, events, circle)]."""
    out, waiting = [], 0
    for t in d["trials"]:
        if t["outcome"] not in ("stuck", "circling"):
            continue
        rests = t.get("rests") or [t["rest"]]
        lane = H.waiting(rests, plunger, r)
        waiting += len(lane)
        for n, at in enumerate(rests):
            if n in lane:
                continue
            out.append(dict(at=at[:2], way=way, drop=t.get("drops") or [t["drop"]], touching=t.get("touching") or [], path=t.get("path"),
                            events=t["events"][-4:], circle=t["outcome"] == "circling", stop=(t.get("stops") or [t.get("stop")] * 9)[n]))
    return out, waiting


def entry_speed(path):
    """How fast the ball came: its top speed in the last seconds before it lay still (4 steps between points)."""
    q = [tuple(map(int, p.split(","))) for p in (path or "").split(";") if p]
    v = [math.dist(a, b) * 30 for a, b in zip(q, q[1:])]
    return round(max(v)) if v else None


# Parts that move or come and go: the table's own Shot Lab set-ups that put them there → what the page calls them.
SETUPS = {"lamplight": dict(booksdown="the bookshelf down", catmantel="the cat on the mantel", catkettle="the cat by the kettle"),
          "cthulhu": dict(cthulhuup="Cthulhu risen", sigilsdown="the sigils down", ritual="the ritual"),
          "monsoon": dict(devilraging="the dust devil raging"), "greyinvasion": dict(bankdown="the fighter bank down"), "neon": dict(breached="the blocks down"), "kaijucut": dict(towersdown="the towers down")}


ONE_BALL = {"orbit"}           # tables that never have two balls: nothing to drop together


def study(table, scenario, env):
    drops, replays = int(env.get("DROPS", "300")), int(env.get("REPLAYS", "200"))
    walls = json.load(open(lab(table, "walls", env, scenario)))
    w = L.Walls(walls)
    slug = L.slug_of(walls["table"])
    plunger = w.plunger or H.plunger_rest(walls["table"])
    top, _ = L.fastest_in_play(slug)
    top = min(top or 0.9 * L.limit_of(table), L.limit_of(table))
    items, runs = [], {}
    for way, more in [x for x in (("calm", dict(DROPS=drops, FASTEST=600)), ("fast", dict(DROPS=drops, FASTEST=round(top))), ("three", dict(DROPS=drops // 3, FASTEST=round(top), BALLS=3))) if x[0] != "three" or table not in ONE_BALL]:
        f = lab(table, "scatter", env, scenario, **more)
        d = json.load(open(f))
        got, waiting = found(d, way, plunger, w.radius)
        items += got
        runs[way] = dict(file=os.path.basename(f), tries=len(d["trials"]), stuck=len(got), waiting=waiting, moving=sum(t["outcome"] == "moving" for t in d["trials"]))
        print(f"  {WAYS[way]}: {len(d['trials'])} tries, {len(got)} stuck", flush=True)
    for setup, words in ({} if scenario else SETUPS.get(table, {})).items():
        WAYS[setup] = "with " + words
        f = lab(table, "scatter", env, setup, DROPS=drops, FASTEST=round(top))
        d = json.load(open(f))
        got, waiting = found(d, setup, plunger, w.radius)
        items += got
        runs[setup] = dict(file=os.path.basename(f), tries=len(d["trials"]), stuck=len(got), waiting=waiting, moving=sum(t["outcome"] == "moving" for t in d["trials"]))
        print(f"  {WAYS[setup]}: {len(d['trials'])} tries, {len(got)} stuck", flush=True)
    if table in H.MAC_TABLES:
        d = json.load(open(lab(table, "rides", env, scenario)))
        got = [dict(at=t["rest"][:2], way="rides", drop=[t["drop"]] if t.get("drop") else [], touching=[], path=None, events=t["events"][-4:], circle=False)
               for t in d["trials"] if (t.get("ride") or {}).get("to") == "stuck" and t.get("rest")]
        items += got
        runs["rides"] = dict(tries=len(d["trials"]), stuck=len(got), waiting=0, moving=0)
        print(f"  {WAYS['rides']}: {len(d['trials'])} tries, {len(got)} stuck", flush=True)

    spots = []
    for it in items:
        s = next((s for s in spots if math.dist(s["at"], it["at"]) < NEAR), None)
        if s is None:
            spots.append(dict(at=it["at"], items=[it]))
        else:
            s["items"].append(it)
    grid, used = S.replay_grid(LAB, slug, 4)
    robots = [lab_reports.load(os.path.join(LAB, f)) for f in used]
    for s in sorted(spots, key=lambda s: -len(s["items"])):
        s["played"] = S.seen(grid, *s["at"]) if used else None
        s["count"], s["ways"] = len(s["items"]), dict(collections.Counter(i["way"] for i in s["items"]))
        s["circle"] = all(i["circle"] for i in s["items"])
        s["touching"] = [k for k, _ in collections.Counter(k for i in s["items"] for k in i["touching"]).most_common(4)]
        s["speed"] = next((v for v in (entry_speed(i["path"]) for i in s["items"]) if v), None)
        s["why"] = Y.spot([(i.get("stop"), None) for i in s["items"]], walls["table"], max((Y.longest_stay(d, s["at"]) for d in robots), default=None))
        s["path"] = next((i["path"] for i in s["items"] if i["path"]), None)
        one = next((i for i in s["items"] if len(i["drop"]) == 1 and i["way"] != "rides"), None)
        if one:
            d = json.load(open(lab(table, "scatter", env, one["way"] if one["way"] in SETUPS.get(table, {}) else scenario, PATHS=",".join(map(str, one["drop"][0])), DROPS=replays)))
            here = [t for t in d["trials"] if t["outcome"] in ("stuck", "circling") and t.get("rest") and math.dist(t["rest"][:2], s["at"]) < NEAR]
            s["again"], s["replays"] = len(here), len(d["trials"])
            share = len(here) / max(1, len(d["trials"]))
            s["verdict"] = "luck" if not here else "circle" if s["circle"] else "trap" if share >= 0.1 else "rare"
        else:
            s["again"], s["replays"] = None, 0
            s["verdict"] = "trap" if s["count"] > 1 else "rare"
        s["items"] = s["items"][:6]
        print(f"  ({s['at'][0]:.0f}, {s['at'][1]:.0f}): {s['count']} stuck; " + (f"{s['again']} of {s['replays']} replays end there" if s["replays"] else "not replayed") + f": {s['verdict']}{Y.short(s['why'])}", flush=True)
    return dict(table=table, name=walls["table"], scenario=scenario, date=time.strftime("%Y-%m-%dT%H-%M-%SZ", time.gmtime()), layout=walls["layout"], top=round(top),
                runs=runs, spots=sorted(spots, key=lambda s: ("trap", "circle", "rare", "luck").index(s["verdict"])), games=len(used), walls=os.path.basename(f"walls-{walls['layout']}.json"))


def page(r, path):
    WAYS.update({k: "with " + v for k, v in SETUPS.get(r["table"], {}).items()})
    e = html.escape
    w = json.load(open(os.path.join(LAB, r["walls"])))
    x, y, wd, h = w.get("world") or (0, 0, 600, 1300)
    n = collections.Counter(s["verdict"] for s in r["spots"])
    lead = (f"{n['trap']} trap{'s' if n['trap'] != 1 else ''}" if n["trap"] else "No traps") + "".join(f", {n[k]} {t}" for k, t in (("circle", "going in circles"), ("rare", "rare"), ("luck", "by luck")) if n[k])
    k = wd / 600
    svg = [f"<svg viewBox='{x} {-y - h} {wd} {h}' role='img' aria-label='Map of the stuck spots'>"]
    for s in w["shapes"]:
        if s["category"] == L.WALL:
            p = s["points"]
            svg.append(f"<circle cx='{p[0][0]:.0f}' cy='{-p[0][1]:.0f}' r='{s.get('radius') or 0:.0f}' class='w'/>" if s["kind"] == 1 else f"<polyline points='{' '.join(f'{a:.0f},{-b:.0f}' for a, b in p)}' class='w'/>")
    for i, s in enumerate(r["spots"], 1):
        if s["path"]:
            svg.append(f"<polyline points='{' '.join(f'{a},{-int(b)}' for a, b in (q.split(',') for q in s['path'].split(';')))}' class='p'/>")
        cx, cy = s["at"][0], -s["at"][1]
        svg.append(f"<circle cx='{cx:.0f}' cy='{cy:.0f}' r='{17 * k:.0f}' class='{s['verdict']}'/><text x='{cx:.0f}' y='{cy + 8 * k:.0f}' font-size='{23 * k:.0f}'>{i}</text>")
    rows = []
    for i, s in enumerate(r["spots"], 1):
        play = "No robot games to compare with" if s["played"] is None else f"Robots' balls come here ({s['played']} frames)" if s["played"] else "No robot's ball came near it"
        rows.append(f"<li><b class='{s['verdict']}'>{i}. {VERDICT[s['verdict']]}</b> at ({s['at'][0]:.0f}, {s['at'][1]:.0f}): {s['count']} ball{'s' if s['count'] != 1 else ''} ({', '.join(f'{v} {WAYS[w]}' for w, v in s['ways'].items())}). "
                    + (f"Dropped again, {s['again']} of {s['replays']} ended there. " if s["replays"] else "") + (f"<b>{e(s['why']['title'])}.</b> {e(s['why']['text'])} " if s.get("why") else (f"It lay against: {e(', '.join(s['touching']))}. " if s["touching"] else "")
                    + (f"It came at up to {s['speed']} pt/s. " if s["speed"] else "")) + play + ".</li>")
    tries = "".join(f"<tr><td>{WAYS[w].capitalize()}<td>{v['tries']}<td>{v['stuck']}<td>{v['waiting']}<td>{v['moving']}</tr>" for w, v in r["runs"].items())
    open(path, "w").write(f"""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{e(r['name'])}: where balls get stuck</title><style>
:root{{color-scheme:light dark;--bg:#fff;--fg:#1c1c1e;--soft:#66666c;--line:#dedee2;--wall:#aeb2bc;--trap:#c62828;--circle:#8e3fb5;--rare:#b26a00;--luck:#5f6672;--path:#1f6fd1}}
@media(prefers-color-scheme:dark){{:root{{--bg:#151517;--fg:#ececef;--soft:#a0a0a8;--line:#333338;--wall:#555a66;--trap:#ff6b60;--circle:#cf8df0;--rare:#ffb347;--luck:#9aa1ad;--path:#6db0ff}}}}
body{{font:16px/1.5 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);max-width:1000px;margin:0 auto;padding:24px 16px 60px}}h1{{margin:0;font-size:26px}}.soft{{color:var(--soft);font-size:14px}}
main{{display:flex;flex-wrap:wrap;gap:24px;margin-top:16px}}main>svg{{width:380px;max-width:100%}}section{{flex:1 1 380px}}.w{{fill:none;stroke:var(--wall);stroke-width:{4 * k:.0f}}}.p{{fill:none;stroke:var(--path);stroke-width:{4 * k:.0f};opacity:.7}}
circle.trap{{fill:var(--trap)}}circle.circle{{fill:var(--circle)}}circle.rare{{fill:var(--rare)}}circle.luck{{fill:var(--luck)}}text{{fill:var(--bg);text-anchor:middle;font-weight:700}}b.trap{{color:var(--trap)}}b.circle{{color:var(--circle)}}b.rare{{color:var(--rare)}}b.luck{{color:var(--luck)}}
ul{{list-style:none;padding:0}}li{{margin:10px 0}}table{{border-collapse:collapse;width:100%}}td,th{{text-align:left;border-top:1px solid var(--line);padding:6px 10px 6px 0;font-size:14px}}</style>
<h1>{e(r['name'])}: {lead}</h1><p class="soft">{r['date'][:10]}{' · set up as ' + e(r['scenario']) if r['scenario'] else ''} · layout {r['layout']} · fast means up to {r['top']} pt/s</p><main>{''.join(svg)}</svg><section>
<ul>{''.join(rows) or '<li>No ball got stuck anywhere.</li>'}</ul><table><tr><th>Drops<th>Tries<th>Stuck<th>Waiting in the shooter lane<th>Still moving at the end</tr>{tries}</table>
<p class="soft">A trap catches one in ten or more of nearly the same balls, a rare spot fewer, and luck means none of them. Blue lines are the last three seconds of the ball.</p></section></main></html>
""")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table", nargs="?")
    ap.add_argument("--scenario", default="")
    ap.add_argument("--read")
    a = ap.parse_args()
    if a.read:
        r = json.load(open(a.read))
        page(r, a.read[:-5] + ".html")
        print("STUCK LAB: " + a.read[:-5] + ".html")
        return
    if not a.table:
        ap.error("which table?")
    r = study(a.table, a.scenario, dict(os.environ, HEADLESS="1", FAST="8", SEED=os.environ.get("SEED", "12345")))
    stem = os.path.join(LAB, f"stuck-{L.slug_of(r['name'])}-{r['date']}")
    json.dump(r, open(stem + ".json", "w"), separators=(",", ":"))
    page(r, stem + ".html")
    n = collections.Counter(s["verdict"] for s in r["spots"])
    print(f"{r['name']}: " + (", ".join(f"{v} {VERDICT[k].lower()}" for k, v in n.items()) or "no ball got stuck"))
    print("STUCK LAB: " + stem + ".html")


if __name__ == "__main__":
    main()
