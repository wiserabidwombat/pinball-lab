#!/usr/bin/env python3
"""Did two Play Lab runs with the same seed play the same games? Compares each game's fingerprint (PlayGame.eventHash:
flips, plunges, nudges, shots, objectives, banners, drains and the final score with their times; stateHash: every ball's
exact position and speed on every step) and, for a game that differs, says when the balls first parted (from the replay
frames, 0.1 s apart).

  python3 tools/playlab_replay_check.py first.json second.json      # exit code 0 = every game replayed
"""
import collections, json, sys
import lab_reports


def parted(a, b):
    fa, fb = (a.get("replay") or "").split(";"), (b.get("replay") or "").split(";")
    for x, y in zip(fa, fb):
        if x != y:
            return x.split(",")[0] + " s"
    return "after the last shared frame" if len(fa) != len(fb) else "less than a point apart all game"


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    a, b = (lab_reports.load(p) for p in sys.argv[1:])
    if a["table"] != b["table"]:
        sys.exit(f"Different tables: {a['table']} and {b['table']}")
    sa, sb = a["build"].get("seed"), b["build"].get("seed")
    if sa != sb:
        print(f"WARNING: different seeds ({sa} and {sb})")
    ga, gb = a["games"], b["games"]
    if not ga or not all(g.get("eventHash") for g in ga + gb):
        sys.exit("No fingerprints: these runs are from a build before 2026-12-22")
    same, total, lines = collections.Counter(), collections.Counter(), []
    for i, (x, y) in enumerate(zip(ga, gb)):
        total[x["skill"]] += 1
        if x["eventHash"] == y["eventHash"] and x["stateHash"] == y["stateHash"]:
            same[x["skill"]] += 1
        else:
            what = "ball paths only" if x["eventHash"] == y["eventHash"] else "events"
            lines.append(f"  game {i + 1} {x['skill']}: {what} differ, balls part at {parted(x, y)}; "
                         f"score {x['score']:,} / {y['score']:,}, events {x['events']} / {y['events']}")
    n, t = sum(same.values()), max(len(ga), len(gb))
    print(f"{a['table']}: {n} of {t} games identical (" + ", ".join(f"{k} {same[k]}/{total[k]}" for k in total) + ")")
    if len(ga) != len(gb):
        print(f"  different number of games: {len(ga)} / {len(gb)}")
    print("\n".join(lines[:12]))
    sys.exit(0 if n == t else 1)


if __name__ == "__main__":
    main()
