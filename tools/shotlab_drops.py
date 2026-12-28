#!/usr/bin/env python3
"""Pinball Lab · where the stuck-ball finder drops its balls: only where a ball can be.

    tools/shotlab_drops.py ShotLab/walls-<layout>.json 80 --seed 12345 --out drops.txt     # tools/shotlab_run.sh … scatter does this
    tools/shotlab_drops.py ShotLab/walls-<layout>.json 80 --map drops.svg                  # and a picture of it

A ball can be wherever one rolls to from the middle of the table without passing through a wall (tools/shotlab_leaks.py's flood
fill, with the ball's own radius), and wherever the robots' balls have been in the last games (rooms that only a ramp or a
kicker reaches). Left out: inside walls and posts, outside the table, under the flippers, and the plunger lane, where a ball only
waits for the player. One line a drop: x,y,vx,vy, any direction, 0-600 pt/s.
"""
import argparse, json, math, os, random, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import numpy as np  # noqa: E402
import lab_health as H  # noqa: E402
import shotlab_leaks as L  # noqa: E402
import shotlab_stuck as S  # noqa: E402


def cells(walls, bottom=60.0):
    """(cells a ball can be in, how many of them only the games showed)."""
    X, Y = np.meshgrid(walls.gx, walls.gy, indexing="ij")
    free = np.stack([walls.clearance(X[i], Y[i]) for i in range(len(walls.gx))]) >= walls.radius
    ok, played = walls.seen & free, np.zeros_like(free)
    grid, _ = S.replay_grid(L.LAB, L.slug_of(walls.table), 2)
    for (gx, gy), n in grid.items():
        if n >= 2:
            i, j = int(round((gx * 5 + 2.5 - walls.gx[0]) / L.GRID)), int(round((gy * 5 + 2.5 - walls.gy[0]) / L.GRID))
            if 0 <= i < ok.shape[0] and 0 <= j < ok.shape[1]:
                played[i, j] = True
    lane = walls.plunger or H.plunger_rest(walls.table)
    allowed = free & (Y > walls.drain + bottom)
    if lane:
        # The lane: straight up from the plunger as far as walls stand on both sides of it (short gaps and bends don't end it).
        wide, top = 2.2 * walls.radius, lane[1]
        for y in np.arange(lane[1], walls.gy[-1], L.GRID):
            if all(walls.clearance(lane[0] + s * wide * 0.5, y) < walls.radius for s in (-1, 1)):
                top = y
            elif y - top > 160:
                break
        allowed &= ~((np.abs(X - lane[0]) < wide) & (Y < top + walls.radius))
    more = played & ~ok & allowed
    return (ok | more) & allowed, int(more.sum())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("walls")
    ap.add_argument("drops", type=int)
    ap.add_argument("--seed", type=int, default=12345)
    ap.add_argument("--fastest", type=float, default=600, help="top speed (default 600; stucklab.py drops some as fast as games get)")
    ap.add_argument("--balls", type=int, default=1, help="this many balls together, close to each other")
    ap.add_argument("--out")
    ap.add_argument("--map")
    a = ap.parse_args()
    data = json.load(open(a.walls))
    walls, rng = L.Walls(data), random.Random(a.seed)
    if walls.open:
        sys.exit("DROPS: the outer wall has a gap, so there is no inside to fill")
    can, extra = cells(walls)
    spots = list(zip(*np.nonzero(can)))
    x, y, w, h = data.get("world") or (0, 0, 600, 1300)
    n = round(a.drops * w * h / 780_000)
    lines, at = [], []
    while len(lines) < n * a.balls:
        i, j = spots[rng.randrange(len(spots))]
        px, py = float(walls.gx[i]) + rng.uniform(-2, 2), float(walls.gy[j]) + rng.uniform(-2, 2)
        mine = [(px, py)]
        for _ in range(400 * (a.balls - 1)):
            if len(mine) == a.balls:
                break
            r, turn = rng.uniform(2.2, 8) * walls.radius, rng.uniform(0, 2 * math.pi)
            q = (px + r * math.cos(turn), py + r * math.sin(turn))
            i, j = int(round((q[0] - walls.gx[0]) / L.GRID)), int(round((q[1] - walls.gy[0]) / L.GRID))
            if 0 <= i < can.shape[0] and 0 <= j < can.shape[1] and can[i, j] and all(math.dist(q, o) > 2.2 * walls.radius for o in mine):
                mine.append(q)
        if len(mine) < a.balls:
            continue
        for x0, y0 in mine:
            turn, v = rng.uniform(0, 2 * math.pi), rng.uniform(0, a.fastest)
            lines.append(f"{x0:.1f},{y0:.1f},{v * math.cos(turn):.1f},{v * math.sin(turn):.1f}")
        at += mine
    if a.out:
        open(a.out, "w").write("\n".join(lines) + "\n")
    # What dropping anywhere wasted: the old way's area, less this one's.
    whole = (w - 30) * (h - 75)
    print(f"DROPS: {n} {'balls' if a.balls == 1 else f'times {a.balls} balls'} over the {100 * len(spots) * L.GRID ** 2 / whole:.0f}% of the area where a ball can be"
          + (f" ({100 * extra / len(spots):.0f}% of that is known only from robot games)" if extra else ""))
    if a.map:
        top = walls.gy[-1]
        out = [f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='{walls.gx[0]:.0f} {-top:.0f} {walls.gx[-1] - walls.gx[0]:.0f} {top - walls.gy[0]:.0f}' width='500' style='background:#111'>"]
        out += [f"<rect x='{walls.gx[i] - 2:.0f}' y='{-walls.gy[j] - 2:.0f}' width='4' height='4' fill='#1d4d6e'/>" for i, j in spots]
        out += [f"<polyline points='{' '.join(f'{p:.0f},{-q:.0f}' for p, q in c)}' fill='none' stroke='#9bd' stroke-width='2'/>" for c, _ in walls.chains]
        out += [f"<circle cx='{p}' cy='{-q}' r='{r}' fill='#567'/>" for p, q, r in walls.circles]
        out += [f"<circle cx='{p:.0f}' cy='{-q:.0f}' r='5' fill='#ffb020'/>" for p, q in at]
        open(a.map, "w").write("\n".join(out) + "</svg>")


if __name__ == "__main__":
    main()
