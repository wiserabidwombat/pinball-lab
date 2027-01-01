#!/usr/bin/env python3
"""Pinball Lab · do the labs' answers hold in a device's frames, and on an iPad?

    tools/lab_speed.py monsoon kaiju …        # or all; --only stuck,windows,rules

The labs play a table in perfectly even steps of 1/120 s. A phone plays it frame by frame: 120 a second on the iPhone, 60 with two
steps each on the iPad, never quite even, and now and then one is dropped. So the quick checks (stuck balls, shots, rules) are run
five ways and compared with the first:

  lab     even steps, an iPhone's screen (440 × 956)
  tall    the same on an iPad's screen, upright (820 × 1180)   ┐ the same balls to the last step: anything else
  wide    the same on an iPad's screen, on its side            ┘ means the table plays by its screen
  iphone  uneven frames, 120 a second
  ipad    uneven frames, 60 a second, on an iPad's screen

Uneven frames send every ball another way, so a difference in stuck balls or shots counts only when a second run, with other
frames, shows it too, and none of four control runs does: there the frames are all but even (0.1% of their length), so only the
balls' luck is different. A rules script that fails is played ten times each way, and counts when it fails far more often than in
the control (less than 1 in 200 by chance): one that fails only now and then, about as often in the control, is a script that
hangs on where a ball bounces.
The frames are made up, so it all runs flat out and a busy Mac changes nothing; how smooth a real device is, it can't say.
Writes ShotLab/speed-<table>-<date>.json; the readiness grid shows it. The app is the Mac one (tools/play_mac), at most two at once.
"""
import argparse, collections, concurrent.futures, glob, json, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_health as H

LAB = os.path.join(ROOT, "ShotLab")
CHECKS = ("stuck", "windows", "rules")
PHONE, TALL, WIDE = "440x956", "820x1180", "1180x820"
WAYS = dict(lab=dict(SCREEN=PHONE), tall=dict(SCREEN=TALL), wide=dict(SCREEN=WIDE), iphone=dict(SCREEN=PHONE, FRAMES="120"), ipad=dict(SCREEN=TALL, FRAMES="60"))
CONTROL = dict(SCREEN=PHONE, FRAMES="120", FRAME_SPREAD="0.001")
TITLES = dict(tall="iPad screen, upright", wide="iPad screen, on its side", iphone="iPhone frames", ipad="iPad frames")


def lab(table, check, way, home, script="all", room=None, frames="1"):
    """One check, one way: {"said": what the app counted, and the check's summary or its error}."""
    env = dict(os.environ, ON_MAC="1", SKIP_BUILD="1", SEED="12345", FRAME_SEED=frames, LAB_HOME=home, RULES_TIMEOUT="7000", APP_SECONDS="7000", **(CONTROL if way == "control" else WAYS[way]))
    args = ["tools/shotlab_run.sh", table] + dict(stuck=["", "", "scatter"], windows=[], rules=["ruleslab"])[check]
    if check == "rules":
        env["RULES_SCRIPT"] = script
        if room:
            env.update(NL_ROOM=room)
    text = subprocess.run(args, cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True).stdout
    text = text.rsplit("▶ Retrying launch", 1)[-1]
    out = {}
    m = re.search(r"^LAB SPEED ([\d.]+) s played, (\d+) updates, longest ([\d.]+) ms, screen (\S+)", text, re.M)
    if m:
        out["said"] = dict(seconds=float(m[1]), updates=int(m[2]), longest=float(m[3]), screen=m[4])
    if check == "rules":
        out["scripts"] = {n.strip(): [int(p), int(f)] for n, p, f in re.findall(r"^RULES SCRIPT (.+?): pass (\d+) fail (\d+)", text, re.M)}
        out["failures"] = re.findall(r"^RULES FAIL (.+)$", text, re.M)
        out["lines"] = [re.sub(r"\s+", " ", l) for l in re.findall(r"^RULES (?:PASS|FAIL) .+$", text, re.M)]
        if not re.search(r"^RULES DONE ", text, re.M):
            out["error"] = "the scripts didn't finish"
        return out
    m = re.search(r"^▶ Results: (.+)$", text, re.M)
    if not m:
        return dict(out, error=(text.strip().splitlines() or ["nothing printed"])[-1][:200])
    with open(os.path.join(ROOT, m[1])) as f:
        d = json.load(f)
    out["file"] = os.path.basename(m[1])
    out["summary"] = (H.stuck_summary if check == "stuck" else H.windows_summary)(d)
    if check == "windows":
        out["tried"] = dict(collections.Counter(t.get("flipper", "?") for t in d["trials"]))
    out["trials"] = [[t.get("flipper"), t.get("plannedDelay"), t.get("outcome"), [round(v, 1) for v in (t.get("rest") or t.get("end") or [])[:2]]] for t in d["trials"]]
    return out


def rules(table, way, home, frames):
    """Every script; Neon's room scripts again in the room they are about, as the readiness check runs them."""
    out = lab(table, "rules", way, home, frames=frames)
    for script, room in H.RULES_ROOMS.get(table, {}).items():
        more = lab(table, "rules", way, home, script, room, frames)
        out["scripts"].update(more["scripts"])
        for k in ("failures", "lines"):
            out[k] = [l for l in out[k] if f"[{script}]" not in l] + more[k]
    return out


def differs(check, now, ref):
    """{what: words} for a run in a device's frames beside the labs' own."""
    if now.get("error"):
        return {"error": now["error"]}
    out = {}
    if check == "rules":
        for s, (p, f) in ref["scripts"].items():
            got = now["scripts"].get(s)
            if got is None:
                out[s] = f"{s} didn't run"
            elif got[1] > f:
                first = next((l for l in now["failures"] if l.startswith(f"[{s}]")), "")
                out[s] = f"{s}: {got[1]} checks fail{', ' + str(f) + ' in the lab' if f else ''}: {first[:160]}"
            elif got[1] < f:
                out[s] = f"{s}: {got[1]} checks fail, {f} in the lab"
        return out
    a, b = now["summary"], ref["summary"]
    if check == "stuck":
        for s in a["spots"]:
            if not any(abs(s[0] - q[0]) < 25 and abs(s[1] - q[1]) < 25 for q in b["spots"]):
                out[f"at {round(s[0], -1)},{round(s[1], -1)}"] = f"stuck at ({s[0]}, {s[1]}): {s[2]} of {a['drops']}, none in the lab"
        n, m = a["drops"], b["drops"]
        mid = (a["stuck"] + b["stuck"]) / max(1, n + m)
        if abs(a["stuck"] / n - b["stuck"] / m) > 3 * (max(mid * (1 - mid), 0.002) * (1 / n + 1 / m)) ** 0.5:
            out["share"] = f"{a['stuck']} of {n} stuck, {b['stuck']} of {m} in the lab"
        return out
    for fl in sorted(set(a["shots"]) | set(b["shots"])):
        x, y = a["shots"].get(fl, {}), b["shots"].get(fl, {})
        for shot in sorted(set(x) | set(y)):
            i, j = x.get(shot, {}).get("trials", 0), y.get(shot, {}).get("trials", 0)
            # a sweep flips every 4 ms: 5 flips are 20 ms of timing. Fewer, or less than half the shot's flips, is the frames' own unevenness.
            if abs(i - j) >= 5 and abs(i - j) > 0.5 * max(i, j):
                out[f"{fl} {shot}"] = f"{shot} from the {fl} flipper: {i} of {now['tried'].get(fl, 0)} flips make it, {j} in the lab"
    return out


def same(check, now, ref):
    """{what: words} for the labs' own steps on another screen: every ball and every check must come out the same."""
    if now.get("error"):
        return {"error": now["error"]}
    a, b = (r["lines" if check == "rules" else "trials"] for r in (now, ref))
    if a == b:
        return {}
    n = sum(x != y for x, y in zip(a, b)) + abs(len(a) - len(b))
    return dict(differs(check, now, ref), other=f"{n} of {max(len(a), len(b))} {'checks' if check == 'rules' else 'balls'} come out differently")


def repeats(alike, here, there, a, b, tries=4):
    """Whether some try here comes out exactly like some try there: then what differed was not the screen."""
    a, b = [a], [b]
    for _ in range(tries):
        a.append(here())
        b.append(there())
        if any(not x.get("error") and not y.get("error") and alike(x, y) for x in a for y in b):
            return True
    return False


def by_chance(a, b, n):
    """How likely it is that a of n fail here and b of n there, or worse, if both fail equally often (Fisher's exact test)."""
    from math import factorial as f
    c = lambda x, y: f(x) // f(y) // f(x - y)
    return sum(c(n, i) * c(n, a + b - i) for i in range(a, min(n, a + b) + 1)) / c(2 * n, a + b)


def often(table, way, scripts, pool, home, n=10):
    """{script: how many of n plays fail} for these scripts, each in the room it is about."""
    rooms = {}
    for s in scripts:
        rooms.setdefault(H.RULES_ROOMS.get(table, {}).get(s), []).append(s)
    jobs = [pool.submit(lab, table, "rules", way, home, ",".join(ss), room, str(seed)) for room, ss in rooms.items() for seed in range(11, 11 + n)]
    fails = collections.Counter(s for j in jobs for s, (p, f) in j.result()["scripts"].items() if f)
    return {s: fails[s] for s in scripts}


def run(table, checks, pool, home):
    t0 = time.time()
    out = dict(table=table, date=time.strftime("%Y-%m-%dT%H-%M-%SZ", time.gmtime()), checks=list(checks), runs={}, differences={}, luck={})
    with open(os.path.join(ROOT, os.environ.get("PLAY_MAC", "build/play_mac"), "build_id")) as f:
        out["build"] = f.read().strip()
    one = lambda check, way, frames="1": rules(table, way, home, frames) if check == "rules" else lab(table, check, way, home, frames=frames)
    jobs = {(c, w): pool.submit(one, c, w) for w in WAYS for c in checks}
    got = {k: j.result() for k, j in jobs.items()}
    again, often_too = {}, {}
    for c in checks:
        ref = got[c, "lab"]
        if ref.get("error"):
            out["differences"].setdefault("lab", {})[c] = {"error": ref["error"]}
            continue
        for w in WAYS:
            if w == "lab":
                continue
            found = (same if w in ("tall", "wide") else differs)(c, got[c, w], ref)
            if found and w in ("iphone", "ipad") and c == "rules" and "error" not in found:
                often_too.setdefault(w, {}).update(found)
            elif found and w in ("iphone", "ipad"):
                again[c, w] = (found, pool.submit(one, c, w, "2"))
            elif found and "error" not in found and repeats(lambda x, y: not same(c, x, y), lambda: one(c, w), lambda: one(c, "lab"), got[c, w], ref):
                out["luck"].setdefault(w, {})[c] = {k: f"{x}, but on another try nothing did: this check doesn't always repeat exactly, on any screen" for k, x in found.items()}
            elif found:
                out["differences"].setdefault(w, {})[c] = found
    again = {k: (found, differs(k[0], job.result(), got[k[0], "lab"])) for k, (found, job) in again.items()}
    chance = {}
    for c in {c for (c, w), (found, twice) in again.items() if set(found) & set(twice)}:
        controls = [j.result() for j in [pool.submit(one, c, "control", str(n)) for n in (1, 2, 3, 4)]]
        out.setdefault("control", {})[c] = [differs(c, r, got[c, "lab"]) for r in controls]
        chance[c] = {k for d in out["control"][c] for k in d if k != "error"}
    for (c, w), (found, twice) in again.items():
        twice = {k: v for k, v in twice.items() if k not in chance.get(c, ())}
        real, luck = {k: v for k, v in found.items() if k in twice}, {k: v for k, v in found.items() if k not in twice}
        if real:
            out["differences"].setdefault(w, {})[c] = real
        if luck:
            out["luck"].setdefault(w, {})[c] = luck
    if often_too:
        scripts = sorted({s for by in often_too.values() for s in by})
        even = often(table, "control", scripts, pool, home)
        for w, by in often_too.items():
            here = often(table, w, sorted(by), pool, home)
            for s, x in by.items():
                real = by_chance(here[s], even[s], 10) < 0.005
                out["differences" if real else "luck"].setdefault(w, {}).setdefault("rules", {})[s] = f"{x} · {here[s]} of 10 plays fail, {even[s]} of 10 in even frames"
    for (c, w), r in got.items():
        out["runs"].setdefault(w, {})[c] = {k: v for k, v in r.items() if k not in ("trials", "lines")}
    out["minutes"] = round((time.time() - t0) / 60, 1)
    path = os.path.join(LAB, f"speed-{table}-{out['date']}.json")
    with open(path, "w") as f:
        json.dump(out, f, indent=1)
    lines = [f"{table}: {'the same at every speed and on both screens' if not out['differences'] else 'DIFFERS'} · {out['minutes']} min · {os.path.relpath(path, ROOT)}"]
    for kind, word in (("differences", "every time"), ("luck", "luck")):
        for w, by in out[kind].items():
            lines += [f"  {TITLES.get(w, 'the lab itself')} · {c} · {x} ({word if w in ('iphone', 'ipad') else 'even steps'})" for c, d in by.items() for x in d.values()] if kind == "differences" else []
    print("\n".join(lines), flush=True)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("tables", nargs="+")
    ap.add_argument("--only", default=",".join(CHECKS))
    a = ap.parse_args()
    known = [t for t in H.ALL_TABLES if t not in H.MAC_TABLES] if a.tables == ["all"] else a.tables
    checks = [c for c in CHECKS if c in a.only.split(",")]
    home = os.path.join(ROOT, "build", "lab_speed")            # its results stay out of ShotLab/, where other tools read the newest
    os.makedirs(os.path.join(home, "Documents", "GreyInvasionPinball", "ShotLab"), exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        bad = [t for t in known if run(t, checks, pool, home)["differences"]]
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
