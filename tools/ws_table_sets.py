"""Which light group each playfield lamp was rendered in."""
import math
import ws_layout as L
def lampsets(k=6):
    """Lamps shared out so that two in the same group are never near each other: each can then be cut out on its own."""
    names = sorted(L.LAMPS, key=lambda q: (L.LAMPS[q][2], L.LAMPS[q][1])); out = {}
    for n in names:
        x, y = L.LAMPS[n][1:3]; best = max(range(k), key=lambda g: (min([math.hypot(x - L.LAMPS[o][1], y - L.LAMPS[o][2]) for o in out if out[o] == 'L%d' % g] + [400]), -g)); out[n] = 'L%d' % best
    return out

