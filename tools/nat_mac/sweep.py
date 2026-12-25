"""Reads a robot sweep: which stretch of the flipper sends the ball where. python3 sweep.py sw.txt [swd.txt]"""
import sys
for f in sys.argv[1:]:
    rows = [l.split() for l in open(f) if l.startswith('SWEEP')]; print('==', f, len(rows), [l.strip()[:300] for l in open(f) if not l.startswith('SWEEP')][:4])
    run = None
    for r in rows + [[0, 'end', 0, 0, 0, 0]]:
        if run and (run[0], run[1]) == (r[1], r[3]): run[3] = float(r[2]); run[4] += 1; run[6] = float(r[5]); run[7] = max(run[7], int(r[4])); continue
        if run: print(f"{run[0]} {run[1]:9} x {run[2]:5.1f}-{run[3]:5.1f} n{run[4]:3} heading {run[5]:.0f}-{run[6]:.0f} peak {run[7]}")
        run = [r[1], r[3], float(r[2]), float(r[2]), 1, float(r[5]), float(r[5]), int(r[4])]
