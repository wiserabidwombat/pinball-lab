#!/usr/bin/env python3
"""Play Lab reports on disk: read them compressed or not, and keep ShotLab/ small.

A report is up to 150 MB of JSON. Compressed (playlab-….json.gz, the same bytes) it takes about a tenth of that, and every tool
here reads both. Its page (.html) and tracks picture (.svg) are drawn from it, so they needn't be kept:
    python3 tools/playlab_report.py ShotLab/playlab-….json.gz --html --open

    python3 tools/lab_reports.py prune                 # what could go, and the space it would free. Changes nothing
    python3 tools/lab_reports.py prune --apply         # do it
    python3 tools/lab_reports.py prune --only slim     # just what costs nothing: compress, and drop pages that can be redrawn
    python3 tools/lab_reports.py compress REPORT…      # these reports now

`prune` never touches: the newest --keep (3) runs of each table with --min-games (12) games or more, accepted runs, the newest sweep, reports named in the
docs, tools or code (by their time, 14-55-58Z), screenshots of a report that stays, anything written in the last 24 hours, and
everything from 8 to 11 December 2026 (--old-too for those; ask Aaron first). A pruned report leaves its summary behind
(ShotLab/summaries/, about 25 KB): scores, drains, goals and moments, without the ball paths.
"""
import argparse, collections, glob, gzip, json, os, re, shutil, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTLAB = os.path.join(ROOT, "ShotLab")
ACCEPTED = os.path.join(ROOT, "tools", "lab_accepted")
SUMMARIES = "summaries"
STAMP = re.compile(r"(\d{4}-\d\d-\d\d)T(\d\d-\d\d-\d\d)Z")
OLD_DAYS = ("2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11")


def actual(path):
    """`path`, or its compressed (or uncompressed) twin when that is the one on disk."""
    if not os.path.exists(path):
        other = path[:-3] if path.endswith(".gz") else path + ".gz"
        if os.path.exists(other):
            return other
    return path


def load(path):
    """A report (or any JSON file), compressed or not, by either name."""
    path = actual(path)
    with (gzip.open(path, "rt", encoding="utf-8") if path.endswith(".gz") else open(path, encoding="utf-8")) as f:
        return json.load(f)


def stem(path):
    """ShotLab/playlab-x.json.gz → ShotLab/playlab-x"""
    return re.sub(r"\.json(\.gz)?$", "", path)


def find(pattern):
    """glob for reports, compressed ones included: find("…/playlab-monsoon-*.json"). One path per report, by name."""
    got = {stem(p): p for p in glob.glob(pattern + ".gz")}
    got.update({stem(p): p for p in glob.glob(pattern)})
    return [got[k] for k in sorted(got)]


def is_sweep(path):
    return stem(path).endswith("-sweep")


def compress(path):
    """playlab-x.json → playlab-x.json.gz: the same bytes, the same time stamp. The original goes only once the copy reads
    back identical. Returns the new path."""
    if path.endswith(".gz"):
        return path
    out, tmp = path + ".gz", path + ".gz.part"
    st = os.stat(path)
    with open(path, "rb") as f:
        raw = f.read()
    with gzip.open(tmp, "wb", compresslevel=6) as f:
        f.write(raw)
    with gzip.open(tmp, "rb") as f:
        same = f.read() == raw
    now = os.stat(path)
    if not same or (now.st_mtime_ns, now.st_size) != (st.st_mtime_ns, st.st_size):
        os.remove(tmp)
        raise OSError(f"{path} wasn't compressed: " + ("it is still being written" if same else "the copy differs"))
    os.utime(tmp, ns=(st.st_atime_ns, st.st_mtime_ns))
    os.replace(tmp, out)
    os.remove(path)
    return out


# ---------------------------------------------------------------- prune

def size(path):
    if os.path.isdir(path) and not os.path.islink(path):
        return sum(os.path.getsize(os.path.join(a, f)) for a, _, fs in os.walk(path) for f in fs)
    return os.path.getsize(path) if os.path.exists(path) else 0


def mb(n):
    return f"{n / 1e9:.1f} GB" if n >= 1e9 else f"{n / 1e6:.0f} MB"


def named_in_project():
    """The times (14-55-58) of the reports that the docs, tools, code and accepted runs name."""
    out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.md", "*.py", "*.sh",
                          "*.swift", "*.json", "*.txt"], cwd=ROOT, capture_output=True, text=True).stdout.split("\0")
    times = set()
    for rel in out:
        p = os.path.join(ROOT, rel)
        if not rel or rel.startswith(("ShotLab", "build/")) or not os.path.isfile(p) or os.path.getsize(p) > 20e6:
            continue
        text = open(p, encoding="utf-8", errors="ignore").read()
        times |= set(re.findall(r"(?<![\d-])(\d\d-\d\d-\d\d)Z", text)) | set(re.findall(r"\dT(\d\d-\d\d-\d\d)", text))
    return times


def plan(folder, keep, min_games, old_too, now=None):
    """(rows, kept): what to do with each report. A row is (report, action, files to delete, bytes freed)."""
    now = now or time.time()
    # Fields read from many big files: remembered beside the summaries, by size and time.
    cache_path = os.path.join(folder, SUMMARIES, "index.json")
    cache = json.load(open(cache_path)) if os.path.isfile(cache_path) else {}
    named = named_in_project()
    # Runs merged into one: the merged report's page shows their screenshots.
    reports, why = find(os.path.join(folder, "playlab-*.json")), {}
    info = {}
    for p in reports:
        st = os.stat(p)
        key = f"{st.st_size} {st.st_mtime_ns}"
        name = os.path.basename(stem(p))
        if cache.get(name, [None])[0] != key:
            try:
                d = load(p)
                cache[name] = [key, d.get("table", "?"), len(d.get("games", [])), d.get("mergedFrom", []),
                               bool((d.get("build") or {}).get("overrides"))]
            except Exception:
                cache[name] = [key, "?", 0, [], False]
        info[p] = cache[name]
    if os.path.isdir(os.path.dirname(cache_path)):
        json.dump(cache, open(cache_path, "w"))
    # The newest sweep is what `BASELINE=latest` compares with.
    sweeps = [f for f in glob.glob(os.path.join(folder, "sweep-*.json")) if not os.path.basename(f).startswith("sweep-ab-")]
    if sweeps:
        in_sweep = {stem(n) for n in json.load(open(max(sweeps, key=os.path.getmtime))).get("reports", [])}
        why.update({p: "in the newest sweep" for p in reports if os.path.basename(stem(p)) in in_sweep})
    by_table = collections.defaultdict(list)
    for p in reports:
        if info[p][2] >= min_games and not info[p][4]:       # a what-if run isn't the table as it is
            by_table[info[p][1]].append(p)
    for ps in by_table.values():
        for p in sorted(ps, key=os.path.getmtime)[-keep:]:
            why[p] = "newest"
    for p in reports:
        m = STAMP.search(p)
        if m and m.group(2) in named:
            why[p] = "named in the docs or accepted"
        if now - os.path.getmtime(p) < 86400:
            why[p] = "last 24 hours"
    for p in list(why):
        for part in info[p][3]:
            for q in reports:
                if stem(q) == os.path.join(folder, stem(part)):
                    why.setdefault(q, "part of a kept report")
    rows, untouched = [], []
    for p in reports:
        m = STAMP.search(p)
        if (m and m.group(1) in OLD_DAYS and not old_too) or now - os.path.getmtime(p) < 7200:
            untouched.append(p)
            continue
        s = stem(p)
        drawn = [f for f in (s + ".html", s + "-tracks.svg") if os.path.isfile(f)]
        if p in why:
            packed = 0 if p.endswith(".gz") else round(size(p) * 0.87)        # measured: 0.86–0.90 of a report
            rows.append((p, "slim", why[p], drawn, packed + sum(map(size, drawn))))
        else:
            gone = [p] + drawn + ([s] if os.path.isdir(s) else [])
            rows.append((p, "delete", "", gone, sum(map(size, gone))))
    return rows, untouched


def prune(a):
    folder = os.path.abspath(a.folder)
    rows, untouched = plan(folder, a.keep, a.min_games, a.old_too)
    slim, gone = [r for r in rows if r[1] == "slim"], [r for r in rows if r[1] == "delete"]
    if a.only == "slim":
        # Everything that isn't protected by its age, compressed; nothing is lost.
        slim = [(p, "slim", w, [f for f in fs if f.endswith((".html", "-tracks.svg"))],
                 (0 if p.endswith(".gz") else round(size(p) * 0.87))
                 + sum(size(f) for f in fs if f.endswith((".html", "-tracks.svg")))) for p, _, w, fs, _ in rows]
        gone = []
    if a.list:
        for p, act, w, fs, n in sorted(slim + gone, key=lambda r: -r[4]):
            print(f"  {act:6} {mb(n):>7}  {os.path.basename(p)}" + (f"  (kept: {w})" if act == "slim" and w else ""))
    total = size(folder)
    print(f"{os.path.basename(folder)}/ holds {mb(total)} in {len(rows) + len(untouched)} Play Lab reports and what goes with them.")
    print(f"  Compress {sum(not r[0].endswith('.gz') for r in slim)} reports and drop their pages (redrawn when wanted): "
          f"frees about {mb(sum(r[4] for r in slim))}. Nothing is lost.")
    if a.only != "slim":
        print(f"  Delete {len(gone)} older reports nothing refers to, with their pages and screenshots: frees {mb(sum(r[4] for r in gone))}."
              " Their summaries stay.")
    old = [p for p in untouched if (STAMP.search(p) or [None, ""])[1] in OLD_DAYS]
    old_bytes = sum(size(f) for p in old for f in (p, stem(p) + ".html", stem(p) + "-tracks.svg", stem(p)))
    if old:
        print(f"  Left alone: {len(old)} reports from 8–11 December ({mb(old_bytes)}; --old-too includes them).")
    if len(untouched) > len(old):
        print(f"  Left alone: {len(untouched) - len(old)} written in the last two hours.")
    freed = sum(r[4] for r in slim + gone)
    print(f"  In all: {mb(freed)} of {mb(total)}, leaving about {mb(total - freed)}.")
    if not a.apply:
        print("Nothing was changed. --list shows every report, --apply does it.")
        return
    import playlab_brief
    failed = 0
    for p, act, _, files, _ in slim + gone:
        try:
            playlab_brief.write_summary(p, if_missing=True)      # before anything goes
            if act == "slim":
                compress(p)
        except Exception as ex:
            print(f"  skipped {os.path.basename(p)}: {ex}")
            failed += 1
            continue
        for f in files:
            shutil.rmtree(f) if os.path.isdir(f) else os.remove(f)
    print(f"Done: {mb(total)} → {mb(size(folder))}" + (f", {failed} skipped" if failed else ""))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="do", required=True)
    c = sub.add_parser("compress")
    c.add_argument("reports", nargs="+")
    p = sub.add_parser("prune")
    p.add_argument("--apply", action="store_true", help="really do it (without this nothing changes)")
    p.add_argument("--only", choices=("slim",), help="compress and drop redrawable pages only; delete no report")
    p.add_argument("--keep", type=int, default=3, help="runs to keep per table (default 3)")
    p.add_argument("--min-games", type=int, default=12, help="a run counts for --keep from this many games (default 12)")
    p.add_argument("--old-too", action="store_true", help="also the reports of 8–11 December 2026")
    p.add_argument("--list", action="store_true", help="name every report")
    p.add_argument("--folder", default=SHOTLAB)
    a = ap.parse_args()
    if a.do == "compress":
        for r in a.reports:
            print(compress(actual(r)))
    else:
        prune(a)


if __name__ == "__main__":
    main()
