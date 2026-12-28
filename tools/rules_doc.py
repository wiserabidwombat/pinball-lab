#!/usr/bin/env python3
"""
Pinball Lab · Standardized Rulesheet & RulesLab Coverage Auditor.

Parses all docs/rules/<slug>.md files, cross-checks every `covers:` script tag against
the actual `rulesScripts` defined in each table's Swift scene file AND against the
latest ShotLab/health-<slug>-*.json RulesLab results.

Usage:
    python3 tools/rules_doc.py                 # coverage matrix of every table
    python3 tools/rules_doc.py --table chomp   # detailed rule-by-rule view for one table
    python3 tools/rules_doc.py --untested      # list every untested Rule ID across all tables
    python3 tools/rules_doc.py --unasserted    # list every rule whose script doesn't fully assert it

A rule line may end with an optional `asserted: full` (or `asserted: partial`) tag after its `covers:` tag, set by the
2026-12 rules audit (gi-starter/RULES-AUDIT.md) when the covering script really asserts every clause of the rule
(values, caps, resets, timers, negative cases). "Full" counts those; "Full✓" counts the ones whose scripts also pass
in the latest health run, so a full assertion that fails (a table finding) doesn't count as covered.
    python3 tools/rules_doc.py --claims        # messages and amounts in the rulesheets that the code doesn't have, or that no script looks at
    python3 tools/rules_doc.py --played        # rules whose messages robots reached by playing, and those nobody ever saw
    python3 tools/rules_doc.py --check         # exit 1 on broken script refs, dup IDs, or missing sections
    python3 tools/rules_doc.py --sync          # update coverage table in docs/rules/README.md
"""
import argparse
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RULES_DIR = os.path.join(ROOT, "docs", "rules")
SHOTLAB_DIR = os.path.join(ROOT, "ShotLab")

REQUIRED_SECTIONS = [
    "## Overview",
    "## Canonical Shots & Switches",
    "## Skill Shots",
    "## Core Progression & Modes",
    "## Multiballs",
    "## Wizard Mode",
    "## Saves, Extras & Specials",
    "## Bonus, Multipliers & Tilt",
]

RULE_RE = re.compile(
    r"^\s*-\s+\*\*\[([A-Z]{2,3}-[A-Z]{2,4}-\d{2})\]\*\*\s+\*([^*]+)\*\s+—\s+(.*?)\s+`covers:\s*([^`]+)`"
    r"(?:\s+`asserted:\s*(full|partial)`)?\s*$"
)


def parse_frontmatter(text):
    m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
    if not m:
        return {}
    meta = {}
    for line in m.group(1).splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            meta[k.strip()] = v.strip()
    return meta


def extract_swift_scripts(scene_rel_path):
    """Extract all script keys defined in `static let rulesScripts` of a Swift scene."""
    full = os.path.join(ROOT, scene_rel_path)
    if not os.path.isfile(full):
        return None
    with open(full, encoding="utf-8") as f:
        src = f.read()
    idx = src.find("static let rulesScripts")
    if idx < 0:
        return set()
    # Grab the closure body up to the closing `}()`.
    end = src.find("}()", idx)
    block = src[idx : end + 3] if end > idx else src[idx : idx + 6000]
    keys = set()
    # Matches both dictionary literal `"name": [` and subscript `s["name"] =`.
    for m in re.finditer(r's\["([A-Za-z0-9_]+)"\]\s*=', block):
        keys.add(m.group(1))
    for m in re.finditer(r'^\s*"([A-Za-z0-9_]+)"\s*:\s*', block, re.M):
        keys.add(m.group(1))
    return keys


def latest_health_rules(slug):
    """Return (date, rules_dict) from the newest ShotLab/health-<slug>-*.json containing `rules`."""
    files = sorted(glob.glob(os.path.join(SHOTLAB_DIR, f"health-{slug}-*.json")), reverse=True)
    for path in files:
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data.get("rules"), dict):
                return data.get("date", ""), data["rules"]
        except Exception:
            continue
    return None, None


def audit_file(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    meta = parse_frontmatter(text)
    slug = meta.get("slug") or os.path.splitext(os.path.basename(path))[0]
    table = meta.get("table", slug)
    scene = meta.get("scene", "")

    missing_sections = [s for s in REQUIRED_SECTIONS if s not in text]
    swift_scripts = extract_swift_scripts(scene) if scene else None
    health_date, health_rules = latest_health_rules(slug)
    script_results = (health_rules or {}).get("scripts") or {}

    rules = []
    seen_ids = set()
    dup_ids = []
    broken_refs = []

    for lineno, line in enumerate(text.splitlines(), 1):
        m = RULE_RE.match(line)
        if not m:
            continue
        rid, name, desc, covers_raw, asserted = m.groups()
        if rid in seen_ids:
            dup_ids.append(rid)
        seen_ids.add(rid)
        covers = [c.strip() for c in covers_raw.split(",") if c.strip()]
        is_untested = covers == ["untested"] or not covers
        status = "UNTESTED"
        if not is_untested:
            missing = [s for s in covers if swift_scripts is not None and s not in swift_scripts]
            if missing:
                broken_refs.append((rid, missing))
                status = "BROKEN"
            else:
                # Check live health results if available.
                known = [script_results[s] for s in covers if s in script_results]
                if known:
                    if any(k.get("fail", 0) > 0 for k in known):
                        status = "FAIL"
                    else:
                        status = "PASS"
                else:
                    status = "LINKED"
        rules.append(
            {
                "id": rid,
                "name": name,
                "desc": desc,
                "covers": [] if is_untested else covers,
                "status": status,
                "asserted": asserted or "",
                "line": lineno,
            }
        )

    covered = sum(1 for r in rules if r["covers"])
    passing = sum(1 for r in rules if r["status"] == "PASS")
    untested = sum(1 for r in rules if r["status"] == "UNTESTED")
    pct = (100.0 * covered / len(rules)) if rules else 0.0
    full = sum(1 for r in rules if r["asserted"] == "full")
    full_pass = sum(1 for r in rules if r["asserted"] == "full" and r["status"] == "PASS")

    return {
        "file": os.path.relpath(path, ROOT),
        "slug": slug,
        "table": table,
        "prefix": meta.get("prefix", ""),
        "scene": scene,
        "swift_scripts": sorted(swift_scripts) if swift_scripts is not None else None,
        "health_date": health_date,
        "health_rules": health_rules,
        "missing_sections": missing_sections,
        "dup_ids": dup_ids,
        "broken_refs": broken_refs,
        "rules": rules,
        "total": len(rules),
        "covered": covered,
        "passing": passing,
        "untested": untested,
        "pct": pct,
        "full": full,
        "full_pass": full_pass,
        "full_pct": (100.0 * full_pass / len(rules)) if rules else 0.0,
    }


def script_bodies(src):
    """{script: its own lines} of `static let rulesScripts`."""
    idx = src.find("static let rulesScripts")
    if idx < 0:
        return {}
    block = src[idx:src.find("}()", idx)] if src.find("}()", idx) > idx else src[idx:]
    at = [(m.start(), m.group(1) or m.group(2)) for m in re.finditer(r's\["([A-Za-z0-9_]+)"\]\s*=|^\s*"([A-Za-z0-9_]+)"\s*:\s*', block, re.M)]
    out = {}
    for (a, name), (b, _) in zip(at, at[1:] + [(len(block), "")]):
        out[name] = out.get(name, "") + block[a:b]
    return out


def claims_of(rule):
    """The things a rule says that code can be searched for: the messages it quotes and its amounts from 1,000 up."""
    texts = [t for t in re.findall(r"`([^`]+)`", rule["desc"]) if re.search(r"[A-Z]{3}", t) and t == t.upper()]
    plain = re.sub(r"`[^`]*`", " ", rule["desc"])
    return texts, sorted({int(n.replace(",", "")) for n in re.findall(r"(?<![\d.,])\d{1,3}(?:,\d{3})+(?![\d])", plain)})


def has_text(text, src):
    """Every worded part of a message is in the source; numbers, names filled in and dots are left out."""
    parts = [p.strip(" ·:!?.,+-—()") for p in re.split(r"[\d…×]+|\\\\\([^)]*\)|<[^>]*>|\.\.\.", text)]
    return all(p in src for p in parts if len(re.findall(r"[A-Z]", p)) >= 3)


def has_amount(n, src):
    return bool(re.search(rf"(?<![\d_]){n:_}(?![\d_])|(?<![\d_]){n}(?![\d_])", src))


def claims(audit):
    """(what the code doesn't have, what no script of the rule looks at): [(rule id, name, [claims])] each."""
    folder = os.path.dirname(os.path.join(ROOT, audit["scene"]))
    files = glob.glob(os.path.join(folder, "**" if os.path.basename(folder) != "GreyInvasionPinball" else "", "*.swift"), recursive=True)
    texts = {}
    for f in files:
        with open(f, encoding="utf-8") as src:
            texts[f] = src.read()
    everything = "\n".join(texts.values())
    bodies = script_bodies(texts.get(os.path.join(ROOT, audit["scene"]), ""))
    # The game's own code: what only a script or a comment says doesn't count.
    game = re.sub(r"//[^\n]*", "", everything)
    for b in bodies.values():
        game = game.replace(re.sub(r"//[^\n]*", "", b), "")
    game, asked = game.upper(), {k: re.sub(r"//[^\n]*", "", b).upper() for k, b in bodies.items()}
    gone, unseen = [], []
    for r in audit["rules"]:
        said, amounts = claims_of(r)
        looked = "\n".join(asked.get(s, "") for s in r["covers"])
        no_code = [t for t in said if not has_text(t, game)] + [f"{n:,}" for n in amounts if not has_amount(n, game)]
        if no_code:
            gone.append((r["id"], r["name"], no_code))
        no_script = [t for t in said if t not in no_code and not has_text(t, looked)] + [f"{n:,}" for n in amounts if f"{n:,}" not in no_code and not has_amount(n, looked)]
        if no_script:
            unseen.append((r["id"], r["name"], no_script))
    return gone, unseen


def print_claims(audits):
    for a in audits:
        gone, unseen = claims(a)
        print(f"\n{a['table']}: {len(gone)} rules say something the table's code doesn't have, {len(unseen)} say something no script of theirs looks at")
        for head, rows in (("Not in the code (the sheet may be out of date, or the amount is worked out)", gone), ("In the code, but no script looks", unseen)):
            if rows:
                print(f"  {head}:")
                for rid, name, what in rows:
                    print(f"    {rid:<11} {name}: " + ", ".join(what))


def newest_games(table):
    """The newest robot games of 100 or more on this table, or None."""
    import lab_reports as LR
    name = "".join(c if c.isalnum() else "-" for c in table.lower())
    for f in LR.find(os.path.join(SHOTLAB_DIR, "playlab-*.json"))[::-1]:
        if not os.path.basename(f).startswith(("playlab-" + name + "-2", "playlab-the-" + name + "-2")) or LR.is_sweep(f):
            continue
        d = LR.load(f)
        if len(d.get("games", [])) >= 100 and not (d.get("build") or {}).get("overrides"):
            return dict(d, file=os.path.basename(f))
    return None


def as_banner(text):
    """How the robots' report writes a message: its first part, every number a #."""
    return re.sub(r"\d+", "#", re.split(r" · |:|…", text)[0]).strip(" !.").upper()


def print_played(audits):
    """A rule a script proves can still be one nobody ever gets to: which rules' messages came up while robots played."""
    names = {"9 to Alive": "alive", "Kaiju Protocol: Claude Cut": "kaijucut", "Kaiju Protocol": "kaiju", "Neon Labyrinth": "neon"}
    for a in audits:
        d = newest_games(names.get(a["table"], a["table"]))
        if not d:
            print(f"\n{a['table']}: no robot games to look at")
            continue
        with open(os.path.join(ROOT, a["scene"]), encoding="utf-8") as f:
            bodies = script_bodies(f.read())
        # Only messages on screen count: what a script waits for can also be a switch's name, in small letters.
        waits = {k: {m for m in re.findall(r'\.expect\("([^"\\\\]+)"', b) if m == m.upper() and len(re.findall("[A-Z]", m)) >= 3} for k, b in bodies.items()}
        seen = [(g["skill"], {b.upper().strip(" !.") for b in g.get("banners") or {}}) for g in d["games"]]
        rows, silent = [], []
        for r in a["rules"]:
            said = {as_banner(t) for t in claims_of(r)[0]} | {as_banner(t) for s in r["covers"] for t in waits.get(s, ())}
            said = {t for t in said if len(re.findall("[A-Z]", t)) >= 3}
            if not said:
                silent.append(r["id"])
                continue
            came = {t: sum(any(b.startswith(t) for b in shown) for _, shown in seen) for t in said}
            rows.append((sum(1 for n in came.values() if n) / len(came), r["id"], r["name"], came))
        never = [x for x in rows if not x[0]]
        print(f"\n{a['table']}: {len(rows) - len(never)} of {len(rows)} rules came up while robots played {len(seen)} games ({d['file']})"
              + (f". No message to go by: {', '.join(silent)}" if silent else ""))
        for share, rid, name, came in sorted(rows, key=lambda x: x[:2]):
            missing = sorted(t for t, n in came.items() if not n)
            if not share:
                print(f"    {rid:<11} NEVER: {name} ({', '.join(missing[:4])}{' …' if len(missing) > 4 else ''})")
            elif missing:
                print(f"    {rid:<11} partly: {name}. Never seen: {', '.join(missing[:5])}{' …' if len(missing) > 5 else ''}")


def rulesheet(slug):
    """The path of a table's rulesheet: <slug>.md, or the file whose header names the slug (kaiju-claude-cut.md)."""
    own = os.path.join(RULES_DIR, f"{slug}.md")
    if os.path.isfile(own):
        return own
    for p in sorted(glob.glob(os.path.join(RULES_DIR, "*.md"))):
        with open(p, encoding="utf-8") as f:
            if parse_frontmatter(f.read()).get("slug") == slug:
                return p
    return own


def load_all(table_filter=None):
    paths = sorted(glob.glob(os.path.join(RULES_DIR, "*.md")))
    audits = []
    for p in paths:
        with open(p, encoding="utf-8") as f:
            if not parse_frontmatter(f.read()).get("slug"):
                continue                      # the README, the audit, lab notes: no rulesheet header
        a = audit_file(p)
        if table_filter and a["slug"] != table_filter:
            continue
        audits.append(a)
    return audits


def format_markdown_table(audits):
    lines = [
        "## Live Coverage Summary",
        "",
        "| Table | Rules | Covered | Live Pass | Untested | Coverage | Swift Scripts |",
        "| :--- | ---: | ---: | ---: | ---: | ---: | :--- |",
    ]
    tot_r = tot_c = tot_p = tot_u = 0
    for a in audits:
        tot_r += a["total"]
        tot_c += a["covered"]
        tot_p += a["passing"]
        tot_u += a["untested"]
        scripts = ", ".join(f"`{s}`" for s in (a["swift_scripts"] or []))
        lines.append(
            f"| [{a['table']}]({os.path.basename(a['file'])}) | {a['total']} | {a['covered']} | {a['passing']} | "
            f"{a['untested']} | {a['pct']:.0f}% | {scripts} |"
        )
    tot_pct = (100.0 * tot_c / tot_r) if tot_r else 0.0
    lines.append(f"| **Total** | **{tot_r}** | **{tot_c}** | **{tot_p}** | **{tot_u}** | **{tot_pct:.0f}%** | |")
    return "\n".join(lines)


def sync_readme(audits):
    readme = os.path.join(RULES_DIR, "README.md")
    with open(readme, encoding="utf-8") as f:
        text = f.read()
    table_md = format_markdown_table(audits)
    new_block = f"<!-- COVERAGE_START -->\n{table_md}\n<!-- COVERAGE_END -->"
    updated = re.sub(r"<!-- COVERAGE_START -->.*?<!-- COVERAGE_END -->", new_block, text, flags=re.S)
    with open(readme, "w", encoding="utf-8") as f:
        f.write(updated)
    print(f"Updated {os.path.relpath(readme, ROOT)}")


def main():
    ap = argparse.ArgumentParser(description="Audit standardized Pinball Lab rulesheets against RulesLab.")
    ap.add_argument("--table", help="filter to one table slug (e.g. chomp, quest)")
    ap.add_argument("--untested", action="store_true", help="list every untested Rule ID")
    ap.add_argument("--unasserted", action="store_true", help="list every rule not tagged `asserted: full`")
    ap.add_argument("--claims", action="store_true", help="what the sheets say that the code doesn't have, or that no script looks at")
    ap.add_argument("--played", action="store_true", help="which rules' messages came up in the newest robot games")
    ap.add_argument("--check", action="store_true", help="exit 1 if any broken refs, dup IDs, or missing sections")
    ap.add_argument("--sync", action="store_true", help="update docs/rules/README.md coverage table")
    args = ap.parse_args()

    audits = load_all(args.table)
    if not audits:
        print(f"No rulesheets found in {RULES_DIR}" + (f" matching --table {args.table}" if args.table else ""))
        sys.exit(1)

    if args.claims:
        print_claims(audits)
        return

    if args.played:
        print_played(audits)
        return

    if args.sync:
        sync_readme(load_all())

    # Print terminal matrix
    print(f"{'Table':<18} {'Rules':>5} {'Cov':>4} {'Pass':>5} {'Gap':>4} {'Cov%':>6} {'Full':>5} {'Full✓':>6} {'Full%':>6}  Scripts")
    print("-" * 100)
    tot_r = tot_c = tot_p = tot_u = tot_f = tot_fp = 0
    errors = []
    for a in audits:
        tot_r += a["total"]
        tot_c += a["covered"]
        tot_p += a["passing"]
        tot_u += a["untested"]
        tot_f += a["full"]
        tot_fp += a["full_pass"]
        scripts = ",".join(a["swift_scripts"] or [])
        print(
            f"{a['table']:<18} {a['total']:>5} {a['covered']:>4} {a['passing']:>5} "
            f"{a['untested']:>4} {a['pct']:>5.0f}% {a['full']:>5} {a['full_pass']:>6} {a['full_pct']:>5.0f}%  {scripts}"
        )
        for sec in a["missing_sections"]:
            errors.append(f"{a['slug']}: missing section '{sec}'")
        for dup in a["dup_ids"]:
            errors.append(f"{a['slug']}: duplicate Rule ID {dup}")
        for rid, missing in a["broken_refs"]:
            errors.append(f"{a['slug']}: {rid} references missing Swift script(s): {', '.join(missing)}")
    print("-" * 100)
    tot_pct = (100.0 * tot_c / tot_r) if tot_r else 0.0
    tot_fpct = (100.0 * tot_fp / tot_r) if tot_r else 0.0
    print(f"{'TOTAL':<18} {tot_r:>5} {tot_c:>4} {tot_p:>5} {tot_u:>4} {tot_pct:>5.0f}% {tot_f:>5} {tot_fp:>6} {tot_fpct:>5.0f}%")

    if args.table:
        print("")
        for a in audits:
            for r in a["rules"]:
                cov = ",".join(r["covers"]) if r["covers"] else "untested"
                full = r["asserted"] or "-"
                print(f"  [{r['status']:<8}] [{full:<7}] {r['id']:<11} {r['name']} ({cov})")

    if args.untested:
        print("\nUntested rules:")
        for a in audits:
            gaps = [r for r in a["rules"] if r["status"] == "UNTESTED"]
            if not gaps:
                continue
            print(f"\n  {a['table']} ({len(gaps)}/{a['total']} untested):")
            for r in gaps:
                print(f"    {r['id']:<11} {r['name']}")

    if args.unasserted:
        print("\nRules not fully asserted (no `asserted: full`, or its script fails):")
        for a in audits:
            gaps = [r for r in a["rules"] if not (r["asserted"] == "full" and r["status"] == "PASS")]
            if not gaps:
                continue
            print(f"\n  {a['table']} ({len(gaps)}/{a['total']}):")
            for r in gaps:
                print(f"    {r['id']:<11} [{r['status']:<8}] [{r['asserted'] or '-':<7}] {r['name']}")

    if errors:
        print("\nAudit errors:")
        for e in errors:
            print(f"  ERROR: {e}")
        if args.check:
            sys.exit(1)
    elif args.check:
        print("\nOK: all rulesheets follow standard format and every covers: tag resolves to a real Swift script.")


if __name__ == "__main__":
    main()
