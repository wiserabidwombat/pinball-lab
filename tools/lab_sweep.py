#!/usr/bin/env python3
"""Pinball Lab · Closed-Loop A/B & Parameter Sweep Engine (macOS, Simulator).

Builds the Debug simulator app once, then fans out `-override` variants across `--jobs N`
parallel headless Simulators on a paired RNG seed, ranks every variant, checks statistical
significance vs. baseline, and saves a reproducible summary JSON in ShotLab/.

Examples:
    # 1D grid sweep on Monsoon's Dust Devil push force (4 variants across 4 parallel Simulators):
    python3 tools/lab_sweep.py monsoon --param Mon.ragingPush=1200,1600,2000,2400 --jobs 4

    # 2D grid sweep (2 x 2 = 4 variants) with an explicit baseline included:
    python3 tools/lab_sweep.py neon --param Nl.coreInnerGap=95,110,125 --include-baseline --jobs 4

    # Paired A/B test on robot tuning or table switches:
    python3 tools/lab_sweep.py chomp --variant base="" --variant tight="Lab.tipLead=0.04" --variant loose="Lab.tipLead=0.07" --jobs 3

    # ShotLab window optimization for a specific shot:
    python3 tools/lab_sweep.py grandtour --mode windows --param Tour.flipUp=32,35,38 --target-shot rocket --jobs 3

    # Re-rank a saved sweep JSON without re-running Simulators:
    python3 tools/lab_sweep.py --reanalyze ShotLab/sweep-ab-monsoon-2026-12-07T23-00-00Z.json --metric ball_time
"""
import argparse
import concurrent.futures
import itertools
import json
import os
import queue
import statistics
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lab_health as H  # noqa: E402


# ---------------------------------------------------------------- variant construction

def merge_overrides(*parts):
    """Merge comma/semicolon override strings left-to-right (later keys win)."""
    merged = {}
    order = []
    for part in parts:
        if not part:
            continue
        for item in part.replace(";", ",").split(","):
            item = item.strip()
            if not item or "=" not in item:
                continue
            k, v = item.split("=", 1)
            k, v = k.strip(), v.strip()
            if not k:
                continue
            if k not in merged:
                order.append(k)
            merged[k] = v
    return ",".join(f"{k}={merged[k]}" for k in order)


def build_variants(params, explicit_variants, base_override, include_baseline):
    """Return list of dicts: [{"label": str, "override": str, "is_baseline": bool}]."""
    variants = []
    seen_overrides = set()

    def add(label, ov, is_baseline=False):
        norm = merge_overrides(base_override, ov)
        variants.append({"label": label, "override": norm, "is_baseline": is_baseline})
        seen_overrides.add(norm)

    if explicit_variants:
        for idx, spec in enumerate(explicit_variants):
            if "=" in spec:
                label, ov = spec.split("=", 1)
                label, ov = label.strip(), ov.strip()
            else:
                label, ov = f"v{idx + 1}", spec.strip()
            is_base = (ov == "" or label.lower() in ("base", "baseline", "control"))
            add(label or f"v{idx + 1}", ov, is_baseline=is_base)

    if params:
        axes = []
        for p in params:
            if "=" not in p:
                raise SystemExit(f"Invalid --param '{p}' (expected KEY=v1,v2,...)")
            k, raw_vals = p.split("=", 1)
            k = k.strip()
            vals = [v.strip() for v in raw_vals.split(",") if v.strip()]
            if not k or not vals:
                raise SystemExit(f"Invalid --param '{p}' (expected KEY=v1,v2,...)")
            axes.append((k, vals))

        if include_baseline:
            base_norm = merge_overrides(base_override)
            if base_norm not in seen_overrides:
                add("baseline", "", is_baseline=True)

        for combo in itertools.product(*[vals for _, vals in axes]):
            pairs = [f"{axes[i][0]}={combo[i]}" for i in range(len(axes))]
            short_parts = [f"{axes[i][0].split('.')[-1]}={combo[i]}" for i in range(len(axes))]
            label = " ".join(short_parts)
            add(label, ",".join(pairs), is_baseline=False)

    if not variants:
        raise SystemExit("Specify at least one --param KEY=v1,v2 or --variant LABEL=OVERRIDES")

    # If no variant was explicitly marked baseline, treat the first variant as the reference baseline.
    if not any(v["is_baseline"] for v in variants):
        variants[0]["is_baseline"] = True
    return variants


# ---------------------------------------------------------------- executing one variant

ANALYZE_LOCK = H.threading.Lock()


def extract_play_metrics(report_path):
    d = json.load(open(report_path))
    with ANALYZE_LOCK:
        ps = H.play_summary(d)
    sec_vals = [sk["seconds_per_ball"] for sk in ps["skills"].values() if sk.get("seconds_per_ball") is not None]
    score_vals = [sk["median_score"] for sk in ps["skills"].values() if sk.get("median_score") is not None]
    zero_aims = sum(1 for _, (tried, made) in ps.get("aims", {}).items() if tried >= 5 and made == 0)
    intent = ps.get("intent", {})
    total_intent = sum(intent.get(k, 0) for k in ("goal", "lit", "feeder", "ignored"))
    ignored_pct = round(100.0 * intent.get("ignored", 0) / total_intent, 1) if total_intent else 0.0
    return {
        "file": os.path.basename(report_path),
        "games": ps["games"],
        "drains_per_min": ps["drains_per_min"],
        "lo": ps["lo"],
        "hi": ps["hi"],
        "sec_per_ball": round(statistics.mean(sec_vals), 1) if sec_vals else 0.0,
        "median_score": round(statistics.mean(score_vals)) if score_vals else 0,
        "incidents": len(ps["incidents"]),
        "reached": len(ps["reached"]),
        "total_objectives": len(ps["objectives"]),
        "zero_aims": zero_aims,
        "ignored_pct": ignored_pct,
        "skills": ps["skills"],
    }


def extract_windows_metrics(result_path, target_shot=None):
    d = json.load(open(result_path))
    ws = H.windows_summary(d)
    shots_count = sum(len(v) for v in ws["shots"].values())
    total_trials = sum(info["trials"] for fl in ws["shots"].values() for info in fl.values())
    drains = sum(ws["drains"].values())
    target_trials = 0
    target_band = None
    if target_shot:
        for fl, smap in ws["shots"].items():
            if target_shot in smap:
                info = smap[target_shot]
                target_trials += info["trials"]
                if target_band is None or info["trials"] > target_band["trials"]:
                    target_band = {"flipper": fl, **info}
    return {
        "file": os.path.basename(result_path),
        "trials": ws["trials"],
        "shots_count": shots_count,
        "total_hit_trials": total_trials,
        "drains": drains,
        "target_shot": target_shot,
        "target_trials": target_trials,
        "target_band": target_band,
        "shots": ws["shots"],
    }


def extract_scatter_metrics(result_path):
    d = json.load(open(result_path))
    ss = H.stuck_summary(d)
    real_traps = sum(sp[2] for sp in ss["spots"] if H.far_of(sp) >= H.FAR)
    return {
        "file": os.path.basename(result_path),
        "drops": ss["drops"],
        "stuck": ss["stuck"],
        "real_traps": real_traps,
        "moving": ss["moving"],
        "freed": ss["freed"],
        "spots": ss["spots"],
    }


def run_variant(variant, table, args, base_env, device):
    t0 = time.time()
    env = dict(base_env)
    env["DEVICE"] = device
    env["SKIP_BUILD"] = "1"
    env["NO_OPEN"] = "1"
    if variant["override"]:
        env["OVERRIDE"] = variant["override"]
    else:
        env.pop("OVERRIDE", None)

    label = variant["label"]
    mode = args.mode
    out_record = {
        "label": label,
        "override": variant["override"],
        "is_baseline": variant["is_baseline"],
        "device": device,
        "mode": mode,
        "error": None,
        "metrics": None,
        "minutes": 0.0,
    }

    if mode == "play":
        skills_arg = "" if args.skills == "all" else args.skills
        cmd = ["tools/playlab_run.sh", table, str(args.games), args.hz]
        if skills_arg:
            cmd.append(skills_arg)
        out = H.run(cmd, env, prefix=label)
        reps = [l.split("▶ Report: ", 1)[1].strip() for l in out.splitlines() if l.startswith("▶ Report: ")]
        if reps and os.path.isfile(os.path.join(ROOT, reps[-1])):
            out_record["metrics"] = extract_play_metrics(os.path.join(ROOT, reps[-1]))
        else:
            out_record["error"] = "no Play Lab report"
    else:
        start = "" if mode == "windows" else mode
        cmd = ["tools/shotlab_run.sh", table, args.scenario or "", args.flippers or "", start]
        out = H.run(cmd, env, prefix=label)
        res = [l.split("▶ Results: ", 1)[1].strip() for l in out.splitlines() if l.startswith("▶ Results: ")]
        path = res[-1] if res else ""
        if path and not os.path.isabs(path):
            path = os.path.join(ROOT, path)
        if path and os.path.isfile(path):
            if mode == "scatter":
                out_record["metrics"] = extract_scatter_metrics(path)
            else:
                out_record["metrics"] = extract_windows_metrics(path, target_shot=args.target_shot)
        else:
            out_record["error"] = f"no Shot Lab ({mode}) results"

    out_record["minutes"] = round((time.time() - t0) / 60, 2)
    return out_record


# ---------------------------------------------------------------- ranking & reporting

def rank_key(rec, mode, metric, target_shot=None):
    m = rec.get("metrics")
    if not m or rec.get("error"):
        return (1, 1e9, 1e9, 1e9)
    if mode == "play":
        if metric == "drains":
            return (0, m["drains_per_min"], m["incidents"], -m["sec_per_ball"])
        if metric == "ball_time":
            return (0, -m["sec_per_ball"], m["incidents"], m["drains_per_min"])
        if metric == "score":
            return (0, -m["median_score"], m["incidents"], m["drains_per_min"])
        if metric == "objectives":
            return (0, -m["reached"], m["incidents"], m["drains_per_min"])
        if metric == "incidents":
            return (0, m["incidents"], m["drains_per_min"], -m["reached"])
        # auto: zero incidents first, then lowest drains/min, then most objectives reached
        return (0, m["incidents"], m["drains_per_min"], -m["reached"], -m["sec_per_ball"])
    if mode == "scatter":
        return (0, m["stuck"], m["real_traps"], m["moving"])
    # windows / inlane / pass
    if target_shot:
        t_trials = m.get("target_trials", 0)
        if not t_trials and m.get("shots"):
            t_trials = sum(smap[target_shot]["trials"] for smap in m["shots"].values() if target_shot in smap)
        return (0, -t_trials, -m["shots_count"], -m["total_hit_trials"])
    if metric == "trials":
        return (0, -m["total_hit_trials"], -m["shots_count"], m["drains"])
    return (0, -m["shots_count"], -m["total_hit_trials"], m["drains"])


def print_report(data, metric="auto", target_shot=None):
    table = data["table"]
    mode = data["mode"]
    target_shot = target_shot or data.get("target_shot")
    results = data["results"]
    ranked = sorted(results, key=lambda r: rank_key(r, mode, metric, target_shot))
    base = next((r for r in results if r.get("is_baseline") and r.get("metrics")), None)
    bm = base["metrics"] if base else None

    wall = data.get("wall_minutes", 0)
    print(f"\n== Sweep results · {table} ({mode}, metric={metric}"
          + (f", target={target_shot}" if target_shot else "")
          + f", wall {wall} min) ==")

    if mode == "play":
        hdr = f"  {'#':>2}  {'Variant':22} {'Drains/m (band)':19} {'Δ vs base':11} {'Sec/B':>6} {'Inc':>3} {'Obj':>5} {'Score':>9}  {'Sig':6} {'Min':>4}"
        print(hdr)
        print("  " + "-" * (len(hdr) - 2))
        for idx, r in enumerate(ranked, 1):
            tag = "*" if r.get("is_baseline") else " "
            m = r.get("metrics")
            if not m:
                print(f"  {idx:>2}{tag} {r['label']:22} ERROR: {r.get('error')}")
                continue
            band = f"{m['drains_per_min']:.2f} ({m['lo']:.2f}–{m['hi']:.2f})"
            delta_s, sig = "—", ""
            if bm and r is not base:
                d_val = m["drains_per_min"] - bm["drains_per_min"]
                delta_s = f"{d_val:+.2f}/m"
                if m["hi"] < bm["lo"] or m["lo"] > bm["hi"]:
                    sig = "★ SIG"
                else:
                    sig = "~ ovlp"
            elif r is base:
                delta_s = "base"
            obj = f"{m['reached']}/{m['total_objectives']}"
            print(f"  {idx:>2}{tag} {r['label']:22} {band:19} {delta_s:11} {m['sec_per_ball']:>6.1f} "
                  f"{m['incidents']:>3} {obj:>5} {m['median_score']:>9,}  {sig:6} {r['minutes']:>4.1f}")
    elif mode == "scatter":
        hdr = f"  {'#':>2}  {'Variant':22} {'Stuck':>7} {'Traps':>6} {'Moving':>6} {'Freed':>5} {'Δ stuck':>8} {'Min':>4}"
        print(hdr)
        print("  " + "-" * (len(hdr) - 2))
        for idx, r in enumerate(ranked, 1):
            tag = "*" if r.get("is_baseline") else " "
            m = r.get("metrics")
            if not m:
                print(f"  {idx:>2}{tag} {r['label']:22} ERROR: {r.get('error')}")
                continue
            stuck_s = f"{m['stuck']}/{m['drops']}"
            delta_s = "base" if r is base else (f"{m['stuck'] - bm['stuck']:+d}" if bm else "—")
            print(f"  {idx:>2}{tag} {r['label']:22} {stuck_s:>7} {m['real_traps']:>6} {m['moving']:>6} "
                  f"{m['freed']:>5} {delta_s:>8} {r['minutes']:>4.1f}")
    else:
        tcol = f"Target ({target_shot})" if target_shot else "Hit trials"
        hdr = f"  {'#':>2}  {'Variant':22} {'Shots':>5} {tcol:>18} {'Drains':>6} {'Min':>4}"
        print(hdr)
        print("  " + "-" * (len(hdr) - 2))
        for idx, r in enumerate(ranked, 1):
            tag = "*" if r.get("is_baseline") else " "
            m = r.get("metrics")
            if not m:
                print(f"  {idx:>2}{tag} {r['label']:22} ERROR: {r.get('error')}")
                continue
            if target_shot:
                t_trials = sum(smap[target_shot]["trials"] for smap in m.get("shots", {}).values() if target_shot in smap)
                mid_s = f"{t_trials} trials"
            else:
                mid_s = f"{m['total_hit_trials']} trials"
            print(f"  {idx:>2}{tag} {r['label']:22} {m['shots_count']:>5} {mid_s:>18} {m['drains']:>6} {r['minutes']:>4.1f}")

    winner = next((r for r in ranked if r.get("metrics") and not r.get("error")), None)
    if winner:
        ov = winner["override"] or "(defaults — no override)"
        print(f"\n  Winner: {winner['label']}  →  OVERRIDE=\"{winner['override']}\"" if winner["override"]
              else f"\n  Winner: {winner['label']}  →  {ov}")


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser(description="Pinball Lab · Closed-Loop A/B & Parameter Sweep Engine")
    ap.add_argument("table", nargs="?", help="table slug (e.g. monsoon, chomp, neon, lamplight, grandtour, quest)")
    ap.add_argument("--mode", default="play", choices=("play", "windows", "inlane", "pass", "scatter"),
                    help="lab mode to sweep (default: play)")
    ap.add_argument("--param", action="append", default=[],
                    help="parameter grid axis KEY=v1,v2,... (repeatable for Cartesian product)")
    ap.add_argument("--variant", action="append", default=[],
                    help="explicit named variant LABEL=K1=V1,K2=V2 (repeatable; empty RHS = baseline)")
    ap.add_argument("--base", default="", help="base overrides merged under every variant")
    ap.add_argument("--include-baseline", action="store_true",
                    help="include a baseline variant (no --param overrides) when sweeping --param")
    ap.add_argument("--jobs", "-j", type=int, default=int(os.environ.get("JOBS", "1")),
                    help="parallel Simulator workers (auto-clones DEVICE as needed)")
    ap.add_argument("--games", type=int, default=2, help="PlayLab games per skill (default: 2)")
    ap.add_argument("--skills", default="advanced,expert",
                    help="PlayLab skills CSV or 'all' (default: advanced,expert)")
    ap.add_argument("--hz", default="120", choices=("120", "60", "both"), help="physics pass (default: 120)")
    ap.add_argument("--seed", default=os.environ.get("SEED", "12345"), help="paired RNG seed (default: 12345)")
    ap.add_argument("--cap", type=int, default=None, help="optional PlayLab game time cap in seconds")
    ap.add_argument("--drops", type=int, default=80, help="scatter drops per variant (default: 80)")
    ap.add_argument("--flippers", default="", help="ShotLab flipper filter CSV (e.g. left,right)")
    ap.add_argument("--scenario", default="", help="ShotLab scenario (e.g. devilraging, booksdown)")
    ap.add_argument("--target-shot", default="", help="optimize a specific shot's window width in windows/inlane mode")
    ap.add_argument("--metric", default="auto",
                    choices=("auto", "drains", "ball_time", "score", "objectives", "incidents", "shots", "trials", "stuck"),
                    help="ranking metric (default: auto)")
    ap.add_argument("--gui", action="store_true", help="render Metal frames instead of HEADLESS=1")
    ap.add_argument("--skip-build", action="store_true", help="reuse the existing simulator build")
    ap.add_argument("--dry-run", action="store_true", help="print variant matrix without running Simulators")
    ap.add_argument("--reanalyze", metavar="JSON", help="re-rank a previously saved ShotLab/sweep-ab-*.json")
    args = ap.parse_args()

    if args.reanalyze:
        data = json.load(open(args.reanalyze))
        print_report(data, metric=args.metric, target_shot=args.target_shot or None)
        return

    if not args.table:
        ap.error("table is required (or use --reanalyze <sweep.json>)")

    variants = build_variants(args.param, args.variant, args.base, args.include_baseline)
    print(f"▶ Sweep plan · {args.table} · mode={args.mode} · {len(variants)} variant(s) · seed={args.seed} · jobs={args.jobs}")
    for idx, v in enumerate(variants, 1):
        base_tag = " [baseline]" if v["is_baseline"] else ""
        print(f"  {idx}. {v['label']:22}  OVERRIDE=\"{v['override']}\"{base_tag}")

    if args.dry_run:
        return

    env = dict(os.environ)
    env.setdefault("FAST", "8")
    env["SEED"] = str(args.seed)
    env["DROPS"] = str(args.drops)
    if args.cap:
        env["CAP"] = str(args.cap)
    if "HEADLESS" not in env:
        env["HEADLESS"] = "0" if args.gui else "1"
    if args.hz and args.mode != "play":
        env["HZ"] = args.hz

    jobs = max(1, min(args.jobs, len(variants)))
    base_device = env.get("DEVICE", "iPhone 18 Pro Max")
    pool, base_udid = H.provision_simulators(base_device, jobs)
    if not args.skip_build and not env.get("SKIP_BUILD"):
        H.build_once(base_udid, env)
    env["SKIP_BUILD"] = "1"

    dev_q = queue.Queue()
    for d in pool:
        dev_q.put(d)

    t_batch = time.time()
    H.log(f"▶ Dispatching {len(variants)} variant(s) across {len(pool)} Simulator(s) (HEADLESS={env['HEADLESS']})…")

    def worker(variant):
        dev = dev_q.get()
        try:
            H.log(f"\n=== [{variant['label']}] on '{dev}' (OVERRIDE=\"{variant['override']}\") ===")
            return run_variant(variant, args.table, args, env, dev)
        finally:
            dev_q.put(dev)

    if len(pool) > 1:
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(pool)) as ex:
            results = list(ex.map(worker, variants))
    else:
        results = [worker(v) for v in variants]

    wall_min = round((time.time() - t_batch) / 60, 2)
    stamp = time.strftime("%Y-%m-%dT%H-%M-%SZ", time.gmtime())
    payload = {
        "table": args.table,
        "date": stamp,
        "mode": args.mode,
        "seed": args.seed,
        "games": args.games if args.mode == "play" else None,
        "skills": args.skills if args.mode == "play" else None,
        "hz": args.hz,
        "target_shot": args.target_shot or None,
        "wall_minutes": wall_min,
        "results": results,
    }
    out_path = os.path.join(ROOT, "ShotLab", f"sweep-ab-{args.table}-{stamp}.json")
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w") as f:
        json.dump(payload, f, indent=1)

    print_report(payload, metric=args.metric, target_shot=args.target_shot or None)
    print(f"  saved: {os.path.relpath(out_path, ROOT)}")
    sys.exit(1 if all(r.get("error") for r in results) else 0)


if __name__ == "__main__":
    main()
