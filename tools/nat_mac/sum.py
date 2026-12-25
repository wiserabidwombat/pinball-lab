"""Sums up robot games."""
import sys, re, collections, statistics as st
for f in sys.argv[1:]:
    g = []; other = []
    for l in open(f):
        if l.startswith('GAME'):
            m = re.match(r'GAME skill (\d) score (\d+) time (\d+) recorded (\d+) pond (\d+) (.*)', l); c = {k: int(v) for k, v in (x.split('=') for x in m[6].strip().split(';') if x)}
            g.append((int(m[2]), int(m[3]), int(m[4]), int(m[5]), c))
        elif 'SKTexture' not in l: other.append(l.strip()[:420])
    if not g: print(f, 'no games', other[:5]); continue
    t = sum(x[1] for x in g); tot = collections.Counter()
    for x in g: tot.update(x[4])
    rec = [x[2] for x in g]; first = [next((i + 1 for i, v in enumerate(rec) if v >= n), None) for n in (3, 8, 14, 20)]; print(f"== {f} games {len(g)} score median {st.median(x[0] for x in g):,.0f} best {max(x[0] for x in g):,} ball {t/len(g)/3:.0f}s pond {sum(x[3] for x in g)/t:.0%} station levels 2-5 in game {first}")
    print('   per game: ' + '  '.join(f'{k} {v/len(g):.1f}' for k, v in sorted(tot.items())))
    for l in other: print('  ', l)
