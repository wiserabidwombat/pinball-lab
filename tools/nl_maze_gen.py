#!/usr/bin/env python3
"""Neon Labyrinth (Table 08) maze generator, M7 round 1: the Python twin of NlMazeGen.swift.

Same seeded RNG (SplitMix64) and the same steps as the Swift, so a seed gives the same maze in both.

Grid: W x H cells, index = row * W + col, row 0 at the bottom. Exits: left 0, top 1, right 2.
Moves the player can choose: up through an open top passage, sideways through an open side passage.
A drain drops the ball one row (a setback, not a move); on the bottom row it costs a ball.

Steps:
 1. A random spanning tree (depth-first carve from A1): every cell reachable, one way between any two.
 2. The Core: the top-row cell farthest (in climb/side moves) from A1 that can be reached by climb/side moves only.
    No such cell: carve again with the next numbers.
 3. The route: the shortest climb/side path A1 -> Core. Off the route = dead ends.
 4. Rooms. A Data Vault's uplink always takes its first open exit in the order top, right, left, skipping the side the
    ball came in by. So a Vault only goes where that rule sends the ball the right way from every way in:
      on the route: wayOn(arrival) == the route's exit for every arrival that isn't from that exit;
      off the route: a cell with one open exit (its uplink sends the ball back).
    Anywhere a Vault fits, it's a Vault with probability vaultChance; everywhere else a Switchyard (the player picks
    the heading). Core at the finish.
"""
import sys

MASK = (1 << 64) - 1


class SplitMix64:
    def __init__(self, seed):
        self.s = seed & MASK

    def next(self):
        self.s = (self.s + 0x9E3779B97F4A7C15) & MASK
        z = self.s
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
        return z ^ (z >> 31)

    def below(self, n):
        return self.next() % n


LEFT, TOP, RIGHT = 0, 1, 2
VAULT_CHANCE_PERCENT = 60
RING_CHANCE_PERCENT = 50     # T8 M8 v2: where a Corridor goes, a Power Ring this often, else a Data Vault
WELL_CHANCE_PERCENT = 50     # T8 M8 v1: where no Vault goes, a Gravity Well this often, else a Switchyard


def generate(seed, W=3, H=3):
    rng = SplitMix64(seed)
    n = W * H
    for attempt in range(64):
        # 1. depth-first carve
        horiz = set()   # (c) : passage between c and c+1
        vert = set()    # (c) : passage between c and c+W
        seen = {0}
        stack = [0]
        while stack:
            c = stack[-1]
            col, row = c % W, c // W
            nb = []
            if col > 0 and c - 1 not in seen: nb.append(c - 1)
            if row + 1 < H and c + W not in seen: nb.append(c + W)
            if col + 1 < W and c + 1 not in seen: nb.append(c + 1)
            if row > 0 and c - W not in seen: nb.append(c - W)
            if not nb:
                stack.pop()
                continue
            d = nb[rng.below(len(nb))]
            if d == c - 1: horiz.add(d)
            elif d == c + 1: horiz.add(c)
            elif d == c + W: vert.add(c)
            else: vert.add(d)
            seen.add(d)
            stack.append(d)

        def opens(c):
            col = c % W
            o = set()
            if col > 0 and (c - 1) in horiz: o.add(LEFT)
            if col + 1 < W and c in horiz: o.add(RIGHT)
            if c in vert and c + W < n: o.add(TOP)
            return o

        def moves(c):
            col = c % W
            out = []
            for e in (LEFT, TOP, RIGHT):          # NlExit.allCases order
                if e not in opens(c): continue
                out.append((e, {LEFT: c - 1, TOP: c + W, RIGHT: c + 1}[e]))
            return out

        # 2. distances from A1 by climb/side moves
        dist = {0: 0}
        q = [0]
        while q:
            c = q.pop(0)
            for _, d in moves(c):
                if d not in dist:
                    dist[d] = dist[c] + 1
                    q.append(d)
        tops = [c for c in range((H - 1) * W, n) if c in dist]
        if not tops:
            continue
        best = max(dist[c] for c in tops)
        cands = [c for c in tops if dist[c] == best]
        finish = cands[rng.below(len(cands))]

        # 3. the route (as NlTableScene.computeRoutes: BFS back from the Core, first move in exit order)
        into = {}
        for c in range(n):
            for _, d in moves(c):
                into.setdefault(d, []).append(c)
        back = {finish: 0}
        q = [finish]
        while q:
            j = q.pop(0)
            for i in into.get(j, []):
                if i not in back:
                    back[i] = back[j] + 1
                    q.append(i)
        goal = {}
        for c in range(n):
            if c in back and back[c] > 0:
                goal[c] = next(e for e, d in moves(c) if back.get(d) == back[c] - 1)
        route = [0]
        c = 0
        while c != finish:
            e = goal[c]
            c = {LEFT: c - 1, TOP: c + W, RIGHT: c + 1}[e]
            route.append(c)

        # 4. rooms
        def way_on(c, came):
            o = [e for e in (TOP, RIGHT, LEFT) if e in opens(c)]
            for e in o:
                if e != came: return e
            return o[0] if o else None

        rooms = []
        for c in range(n):
            if c == finish:
                rooms.append('C'); continue
            o = opens(c)
            if c in route:
                need = goal[c]
                arrivals = [None] + [s for s in (LEFT, RIGHT) if s in o and s != need]
                fits = all(way_on(c, a) == need for a in arrivals)
            else:
                fits = len(o) <= 1
            vault = fits and rng.below(100) < VAULT_CHANCE_PERCENT
            if vault:
                rooms.append('R' if rng.below(100) < RING_CHANCE_PERCENT else 'V')
            else:
                rooms.append('W' if rng.below(100) < WELL_CHANCE_PERCENT else 'S')
        return dict(seed=seed, W=W, H=H, horiz=horiz, vert=vert, finish=finish, route=route, rooms=rooms,
                    goal=goal, attempt=attempt, opens={c: opens(c) for c in range(n)})
    raise RuntimeError('no maze for seed %d' % seed)


def check(m):
    """Plays the maze by the rules: from A1, at each route cell a Vault's uplink must take the route's exit."""
    W, n = m['W'], m['W'] * m['H']
    c, came, steps = 0, None, 0
    while c != m['finish'] and steps < 50:
        o = m['opens'][c]
        if m['rooms'][c] in 'VR':      # T8 M8 v2: a Power Ring takes the same way on as a Vault
            ordered = [e for e in (TOP, RIGHT, LEFT) if e in o]
            e = next((x for x in ordered if x != came), ordered[0] if ordered else None)
        else:
            e = m['goal'][c]
        if e is None: return False
        c = {LEFT: c - 1, TOP: c + W, RIGHT: c + 1}[e]
        came = {LEFT: RIGHT, RIGHT: LEFT, TOP: None}[e]   # arrival side in the next cell (from below = None)
        steps += 1
    return c == m['finish']


if __name__ == '__main__':
    import collections
    N = int(sys.argv[1]) if len(sys.argv) > 1 else 2000
    W = int(sys.argv[2]) if len(sys.argv) > 2 else 3
    stats = collections.Counter()
    lens = collections.Counter()
    vaults = collections.Counter()
    for s in range(1, N + 1):
        m = generate(s, W, W)
        stats['ok' if check(m) else 'FAIL'] += 1
        lens[len(m['route'])] += 1
        vaults[m['rooms'].count('V')] += 1
        stats['retries'] += m['attempt']
    print(dict(stats))
    print('route length (cells):', sorted(lens.items()))
    print('vaults per maze:', sorted(vaults.items()))
