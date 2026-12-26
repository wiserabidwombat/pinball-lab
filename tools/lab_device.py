#!/usr/bin/env python3
"""Pinball Lab · the id of the Simulator with exactly this name; without one, an error that lists the closest names.

    tools/lab_device.py "iPhone 18 Pro Max"
"""
import difflib, json, subprocess, sys


def find(name):
    """(udid, None), or (None, what to tell the person)."""
    raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
    ids = {}
    for devices in json.loads(raw)["devices"].values():
        for d in devices:
            ids.setdefault(d["name"], d["udid"])
    if name in ids:
        return ids[name], None
    low = {n.lower(): n for n in ids}
    close = [n for n in ids if name.strip() and name.strip().lower() in n.lower()]
    close += [low[c] for c in difflib.get_close_matches(name.lower(), low, n=5, cutoff=0.5) if low[c] not in close]
    return None, (f"error: no simulator named '{name}'. "
                  + ("Closest: " + ", ".join(f"'{n}'" for n in close[:5]) if close else "There are: " + ", ".join(sorted(ids)))
                  + ". Set DEVICE to the exact name; nothing was run.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    udid, problem = find(sys.argv[1])
    if problem:
        print(problem, file=sys.stderr)
        sys.exit(1)
    print(udid)
