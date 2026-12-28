#!/usr/bin/env python3
"""Pinball Lab · a difficulty card for every shot of a table: easy, fair, hard or unfair, and why, with its path drawn.

    tools/shotlab_cards.py monsoon                      # two fine sweeps (held ball, rolling ball), then the page
    tools/shotlab_cards.py --read <sweep.json> [<inlane sweep.json>]     # the page again

The sweeps (FINE=6 tools/shotlab_run.sh): every flip time, one physics step (8.3 ms) apart, then six more tries wherever a shot
begins or ends, each from a start that varies a little. That gives the chance of the shot at every flip time. The
card says how often a player makes it who aims for the best moment and is off by the robots' own timing errors: intermediate
30 ms, advanced 10 ms, expert 4.5 ms (one standard deviation). The grade goes by the advanced player, the best flipper and the better of the two starts:
easy 85 % and up, fair 60 %, hard 30 %, unfair below that.

Environment: DEVICE, DERIVED, SKIP_BUILD, SEED (12345), FINE (6). Writes ShotLab/cards-<table>-<stamp>.html and .json.
"""
import argparse, collections, html, json, math, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
LAB = os.path.join(ROOT, "ShotLab")
STEP = 1 / 120
SIGMA = dict(intermediate=0.030, advanced=0.010, expert=0.0045)          # PlaySkill.timingSigma
GRADES = (("easy", 0.85), ("fair", 0.60), ("hard", 0.30), ("unfair", 0.0))
MISS = {"none", "drain", "invalid"}
START = dict(cradle="held", inlane="rolling")


def by_sight(d):
    """{id(trial): slot} for a rolling ball. A player watches where the ball is, not a clock: a faster feed is flipped sooner. So a
    try counts at the time when an average feed has the ball at the same place."""
    out = {}
    for fl in {t["flipper"] for t in d["trials"]}:
        mine = [t for t in d["trials"] if t["flipper"] == fl and t["outcome"] != "invalid" and t.get("flipPoint")]
        at = collections.defaultdict(list)
        for t in mine:
            at[slot_of(t)].append(t["flipPoint"][0])
        mean = {i: sum(v) / len(v) for i, v in at.items()}
        for t in mine:
            i = slot_of(t)
            out[id(t)] = min((k for k in mean if abs(k - i) <= 6), key=lambda k: abs(mean[k] - t["flipPoint"][0]))
    return out


def slot_of(t):
    return round(t["plannedDelay"] / STEP - 0.5)


def chances(d):
    """{(flipper, shot): dict(p=[(delay, chance, tries)], …)} of one sweep."""
    slots = collections.defaultdict(lambda: collections.defaultdict(collections.Counter))
    paths = collections.defaultdict(list)
    seen = by_sight(d) if d.get("start") == "inlane" else {}
    for t in d["trials"]:
        if t["outcome"] == "invalid":
            continue
        slots[t["flipper"]][seen.get(id(t), slot_of(t))][t["outcome"]] += 1
        if t.get("path"):
            paths[t["flipper"], t["outcome"]].append((t["plannedDelay"], t["path"]))
    out = {}
    for fl, by in slots.items():
        for shot in {o for c in by.values() for o in c} - MISS:
            p = {i: c[shot] / sum(c.values()) for i, c in by.items()}
            tries = {i: sum(c.values()) for i, c in by.items()}
            r = dict(window=1000 * STEP * sum(p.values()), p=[((i + 0.5) * STEP, p[i], tries[i]) for i in sorted(p) if p[i]])
            for name, s in SIGMA.items():
                w = [math.exp(-0.5 * (k * STEP / s) ** 2) for k in range(-40, 41)]
                total = sum(w)
                best = max(((sum(w[k + 40] * p.get(i + k, 0) for k in range(-40, 41)) / total, i) for i in p))
                r[name] = best[0]
                if name == "advanced":
                    r["at"] = (best[1] + 0.5) * STEP
            near = sorted(paths[fl, shot], key=lambda q: abs(q[0] - r["at"]))
            r["path"] = near[0][1] if near else None
            out[fl, shot] = r
    return out


def grade(chance):
    return next(g for g, least in GRADES if chance >= least)


def cards(sweeps):
    rows = {}
    for start, d in sweeps.items():
        for key, r in chances(d).items():
            rows.setdefault(key, {})[start] = r
    out = []
    for (fl, shot), by in rows.items():
        best = max(by, key=lambda s: by[s]["advanced"])
        out.append(dict(flipper=fl, shot=shot, best=best, grade=grade(by[best]["advanced"]), starts=by))
    # One card a shot, for the flipper that makes it best; other flippers that reach it are named on it.
    chance = lambda c: c["starts"][c["best"]]["advanced"]
    mine = collections.OrderedDict()
    for c in sorted(out, key=lambda c: -chance(c)):
        if c["shot"] in mine:
            mine[c["shot"]]["others"].append(dict(flipper=c["flipper"], advanced=chance(c)))
        else:
            mine[c["shot"]] = dict(c, others=[])
    return list(mine.values())


def picture(c, walls, world):
    x, y, w, h = world
    f = lambda v: f"{v:.0f}"
    out = [f"<svg viewBox='{f(x)} {f(-y - h)} {f(w)} {f(h)}' role='img' aria-label='Path of the shot'>"]
    for s in (walls or {}).get("shapes", []):
        if s["category"] != 2:
            continue
        p = s["points"]
        if s["kind"] == 1:
            out.append(f"<circle cx='{f(p[0][0])}' cy='{f(-p[0][1])}' r='{f(s.get('radius') or 0)}' class='w'/>")
        elif len(p) > 1:
            out.append(f"<polyline points='{' '.join(f(a) + ',' + f(-b) for a, b in p)}' class='w'/>")
    for start, r in c["starts"].items():
        if r["path"]:
            q = [tuple(map(int, v.split(","))) for v in r["path"].split(";")]
            out.append(f"<polyline points='{' '.join(f'{a},{-b}' for a, b in q)}' class='{start}'/><circle cx='{q[-1][0]}' cy='{-q[-1][1]}' r='{w / 45:.0f}' class='{start} end'/>")
    return "".join(out) + "</svg>"


def strip(r):
    lo, hi = r["p"][0][0] - 0.03, r["p"][-1][0] + 0.03
    hi = max(hi, lo + 0.15)
    k = 200 / (hi - lo)
    bars = "".join(f"<rect x='{(t - STEP / 2 - lo) * k:.1f}' y='{30 - 28 * p:.1f}' width='{STEP * k:.1f}' height='{28 * p:.1f}'><title>{1000 * t:.0f} ms: {100 * p:.0f}% of {n}</title></rect>" for t, p, n in r["p"])
    return f"<svg class='strip' viewBox='0 0 200 31'>{bars}<line x1='0' x2='200' y1='30.5' y2='30.5'/></svg>"


def page(sweeps, out, walls, stem):
    d = next(iter(sweeps.values()))
    e = html.escape
    n = collections.Counter(c["grade"] for c in out)
    pct = lambda v: f"{100 * v:.0f}%"
    h = [f"""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{e(d['table'])}: how hard is each shot?</title><style>
:root{{color-scheme:light dark;--bg:#fff;--fg:#1c1c1e;--soft:#66666c;--line:#dedee2;--wall:#b9bcc4;--held:#1f6fd1;--roll:#c25a00;--easy:#1b7f3b;--fair:#1f6fd1;--hard:#8a5a00;--unfair:#b3261e}}
@media(prefers-color-scheme:dark){{:root{{--bg:#151517;--fg:#ececef;--soft:#a0a0a8;--line:#333338;--wall:#4a4d57;--held:#6db0ff;--roll:#ffa14d;--easy:#7ddc97;--fair:#6db0ff;--hard:#e3b341;--unfair:#ff8a80}}}}
body{{font:15px/1.45 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);max-width:1180px;margin:0 auto;padding:24px 16px 60px}}h1{{margin:0;font-size:26px}}.soft{{color:var(--soft);font-size:14px}}
main{{display:grid;grid-template-columns:repeat(auto-fill,minmax(330px,1fr));gap:14px;margin-top:18px}}article{{border:1px solid var(--line);border-radius:8px;padding:12px;display:grid;grid-template-columns:112px 1fr;gap:12px}}
article>svg{{width:112px}}h2{{font-size:17px;margin:0}}.g{{font-weight:700}}.easy .g{{color:var(--easy)}}.fair .g{{color:var(--fair)}}.hard .g{{color:var(--hard)}}.unfair .g{{color:var(--unfair)}}
.w{{fill:none;stroke:var(--wall);stroke-width:5}}polyline.cradle,polyline.inlane{{fill:none;stroke-width:9;stroke-linejoin:round}}.cradle{{stroke:var(--held)}}.inlane{{stroke:var(--roll)}}.end.cradle{{fill:var(--held)}}.end.inlane{{fill:var(--roll)}}
.s{{margin-top:8px}}.s b.c{{color:var(--held);stroke:none}}.s b.i{{color:var(--roll)}}.strip{{display:block;width:100%;height:30px;fill:var(--held)}}.i .strip{{fill:var(--roll)}}.strip line{{stroke:var(--line)}}</style>
<h1>{e(d['table'])}: how hard is each shot?</h1><p class="soft">{d['date'][:10]} · build {e((d.get('build') or '?').split(' ')[0])} · {', '.join(f'{n[g]} {g}' for g, _ in GRADES if n[g])}</p>
<p>The percentages say how often a player makes the shot when they go for it at the best moment. The grade goes by the advanced player, the flipper that makes it best and the better start. Blue is a held ball, orange one that rolls in from the inlane. The bars show the chance at each flip time.</p><main>"""]
    world = d.get("world") or (0, 0, 600, 1300)
    for c in out:
        h.append(f"<article class='{c['grade']}'>{picture(c, walls, world)}<div><h2>{e(c['shot'])}</h2><div>{e(c['flipper'])} flipper · <span class='g'>{c['grade']}</span></div>")
        for start in sweeps:
            r = c["starts"].get(start)
            if r:
                h.append(f"<div class='s {start[0]}'><b class='{start[0]}'>{START[start].capitalize()} ball</b>: advanced {pct(r['advanced'])}<div class='soft'>intermediate {pct(r['intermediate'])}, expert {pct(r['expert'])} · best at {1000 * r['at']:.0f} ms · window {r['window']:.0f} ms</div>{strip(r)}</div>")
            elif any(c["flipper"] == t["flipper"] for t in sweeps[start]["trials"]):
                h.append(f"<div class='s soft'>{START[start].capitalize()} ball: never made</div>")
        also = [f"{o['flipper']} {pct(o['advanced'])}" for o in c["others"]]
        h.append((f"<div class='s soft'>Other flippers: {e(', '.join(also))}</div>" if also else "") + "</div></article>")
    open(stem + ".html", "w").write("".join(h) + "</main></html>\n")


def sweep(table, start, env):
    p = subprocess.run(["tools/shotlab_run.sh", table, "", "", start], cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    env["SKIP_BUILD"] = "1"
    m = re.findall(r"^SHOT LAB: (?:walls )?saved (?:.* )?to (.+)$", p.stdout, re.M)
    if not m or not os.path.isfile(m[-1]):
        sys.exit("CARDS: the lab gave no result: " + (p.stdout.strip().splitlines() or ["nothing printed"])[-1][:200])
    return m[-1]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("table", nargs="?")
    ap.add_argument("--read", nargs="+")
    a = ap.parse_args()
    if not a.table and not a.read:
        ap.error("which table?")
    files = a.read
    if not files:
        env = dict(os.environ, HEADLESS="1", FAST="8", FINE=os.environ.get("FINE", "6"), SEED=os.environ.get("SEED", "12345"))
        sweep(a.table, "walls", env)
        files = [sweep(a.table, s, env) for s in ("cradle", "inlane")]
    sweeps = {}
    for f in files:
        d = json.load(open(f))
        if any(t["outcome"] != "invalid" for t in d["trials"]):
            sweeps[d.get("start", "cradle")] = d
    if not sweeps:
        sys.exit("CARDS: no tries in these sweeps")
    d = next(iter(sweeps.values()))
    w = os.path.join(LAB, f"walls-{(d.get('layout') or {}).get('hash')}.json")
    out = cards(sweeps)
    slug = "".join(c if c.isalnum() else "-" for c in d["table"].split(" (")[0].lower())
    stem = os.path.join(LAB, f"cards-{slug}-{time.strftime('%Y-%m-%dT%H-%M-%SZ', time.gmtime())}")
    page(sweeps, out, json.load(open(w)) if os.path.isfile(w) else None, stem)
    json.dump(dict(table=d["table"], files=[os.path.basename(f) for f in files], cards=out), open(stem + ".json", "w"), separators=(",", ":"))
    for c in out:
        r = c["starts"]
        print(f"  {c['grade']:7}{c['flipper']:8}{c['shot']:16}" + "  ".join(f"{START[s]} {100 * r[s]['advanced']:3.0f}% ({r[s]['window']:3.0f} ms)" for s in r)
              + ("   also " + ", ".join(f"{o['flipper']} {100 * o['advanced']:.0f}%" for o in c["others"]) if c["others"] else ""))
    print(f"CARDS: {stem}.html")


if __name__ == "__main__":
    main()
