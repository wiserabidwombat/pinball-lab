"""9 to Alive ROOF round 1 sketch: left, the grey-box layout with the flares' shot windows and the ladder's swing;
right, a look test in the table's flat-cartoon style (rooftop, helipad, helicopter, ladder, flares)."""
import math, sys
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Circle, FancyBboxPatch, Rectangle, Ellipse
import nl_kit as K, nta_room_roof as R
from nta_roof_fan import fly, LAUNCH_L, LAUNCH_R

def parts():
    P = K.kit_parts(R.EXITS); P.update(R.room_parts()); return P

def draw_parts(ax, P, col="#c9d1d9", lw=1.6, fill=None):
    for name, p in P.items():
        if p[0] == "poly":
            pts = p[1]
            if fill and pts[0] == pts[-1]:
                ax.add_patch(Polygon(pts, closed=True, fc=fill, ec=col, lw=lw))
            else:
                ax.plot([q[0] for q in pts], [q[1] for q in pts], color=col, lw=lw, solid_capstyle="round")
        else:
            ax.add_patch(Circle(p[1], p[2], fc=fill or "none", ec=col, lw=lw))
    for s in ("L", "R"):
        f = (lambda q: q) if s == "L" else K.M
        pv = K.PIVOT_L if s == "L" else K.PIVOT_R
        tip, poly = K.flipper_poly(pv, s)
        ax.add_patch(Circle(pv, K.FLIP_RP, fc='#e6edf3' if not fill else '#f2e8cf', ec='#30363d', lw=1)); ax.add_patch(Circle(tip, K.FLIP_RT, fc='#e6edf3' if not fill else '#f2e8cf', ec='#30363d', lw=1))
        ax.add_patch(Polygon(poly, closed=True, fc="#e6edf3" if not fill else "#f2e8cf", ec="#30363d", lw=1))

def panel_layout(ax):
    P = parts()
    ax.set_facecolor("#0d1117")
    draw_parts(ax, P)
    for f in R.flares():
        ax.plot([f[1][0], f[2][0]], [f[1][1], f[2][1]], color="#ff7b72", lw=5, solid_capstyle="round")
        ax.text(f[4][0] + f[3][0] * 26, f[4][1] + f[3][1] * 26, f[0], color="#ff7b72", fontsize=11, ha="center", va="center", weight="bold")
    # shot windows (curved paths), coloured by what they hit
    cols = {"flare H": "#ffa657", "flare E": "#d2a8ff", "flare L": "#79c0ff", "flare P": "#7ee787"}
    for o, lo, hi in ((LAUNCH_L, 60.0, 90.0), (LAUNCH_R, 90.0, 120.0)):
        a = lo
        while a <= hi:
            h, at, cross, path = fly(P, o, a)
            if h in cols or (cross and 165 < cross[0] < 425):
                c = cols.get(h, "#f0f6fc")
                n = next((i for i, q in enumerate(path) if h in cols and False), len(path))
                ax.plot([q[0] for q in path], [q[1] for q in path], color=c, lw=0.6, alpha=0.55)
            a += 1.0
    # ladder: pivot, swing arc, rungs at the ends and the middle
    ax.add_patch(Circle(R.LADDER_PIVOT, 6, fc="#e3b341", ec="none"))
    arc = [R.rung(t)[0] for t in [x * 0.5 for x in range(-50, 51)]]
    ax.plot([q[0] for q in arc], [q[1] for q in arc], color="#e3b341", lw=1, ls="--")
    for th in (-25, 0, 25):
        c, a, b = R.rung(th)
        ax.plot([R.LADDER_PIVOT[0], c[0]], [R.LADDER_PIVOT[1], c[1]], color="#e3b341", lw=0.8, alpha=0.6)
        ax.plot([a[0], b[0]], [a[1], b[1]], color="#e3b341", lw=4, solid_capstyle="round", alpha=1 if th == 0 else 0.5)
    ax.text(300, 800, "catch: up through the\nbottom rung (±34)", color="#e3b341", fontsize=7, ha="center", va="top")
    ax.text(420, 1010, "helicopter\n(top lane = closed bay)", color="#8b949e", fontsize=7, ha="center")
    ax.text(300, 120, "windows @1,600 pt/s: P L64–70.5°  L L76–80°  E R100–104°  H R109.5–116°\nladder zone: L80.5–90°, R90–99.5°  ·  untimed catch ≈27%",
            color="#c9d1d9", fontsize=7, ha="center")
    ax.set_title("ROOF round 1 · layout, shot fan, ladder swing ±25° / 2.6 s", color="white", fontsize=10)

def panel_art(ax):
    P = parts()
    ax.set_facecolor("#ffb36b")  # dusk sky behind
    # rooftop: grey tar with gravel dots, inside the outer wall
    ow = K.outer_wall()
    ax.add_patch(Polygon(ow, closed=True, fc="#6e6a75", ec="#2b2233", lw=4))
    import random
    from matplotlib.path import Path as MPath
    wallpath = MPath(ow)
    random.seed(3)
    for _ in range(500):
        x, y = random.uniform(30, 570), random.uniform(40, 1030)
        if wallpath.contains_point((x, y)): ax.add_patch(Circle((x, y), random.uniform(0.8, 1.8), fc="#5b5862", ec="none"))
    # helipad
    ax.add_patch(Circle((300, 740), 120, fc="#4a4752", ec="#f2e8cf", lw=4))
    ax.text(300, 740, "H", color="#f2e8cf", fontsize=60, ha="center", va="center", weight="bold", alpha=0.9)
    # AC units / vents (drawn only)
    for (x, y) in ((70, 560), (530, 560)):
        ax.add_patch(FancyBboxPatch((x - 25, y - 18), 50, 36, boxstyle="round,pad=2", fc="#a5a1ab", ec="#2b2233", lw=2.5))
    draw_parts(ax, P, col="#2b2233", lw=3, fill="#8b8794")
    for f in R.flares():
        ax.plot([f[1][0], f[2][0]], [f[1][1], f[2][1]], color="#ff3b30", lw=7, solid_capstyle="round")
        ax.add_patch(Circle((f[4][0] - f[3][0] * 22, f[4][1] - f[3][1] * 22), 13, fc="#ffd60a", ec="#2b2233", lw=2.5))
        ax.text(f[4][0] - f[3][0] * 22, f[4][1] - f[3][1] * 22, f[0], color="#2b2233", fontsize=10, ha="center", va="center", weight="bold")
    # ladder (mid-swing) and helicopter
    c, a, b = R.rung(12)
    px, py = R.LADDER_PIVOT
    for off in (-14, 14):
        ax.plot([px + off * 0.6, a[0] + 6 if off < 0 else b[0] - 6], [py, a[1] if off < 0 else b[1]], color="#7a4e2d", lw=3)
    for k in range(1, 6):
        t = k / 6
        l = (px - 8 + (a[0] + 6 - px + 8) * t, py + (a[1] - py) * t)
        r = (px + 8 + (b[0] - 6 - px - 8) * t, py + (b[1] - py) * t)
        ax.plot([l[0], r[0]], [l[1], r[1]], color="#7a4e2d", lw=2.5)
    ax.plot([a[0], b[0]], [a[1], b[1]], color="#ffd60a", lw=6, solid_capstyle="round")
    ax.add_patch(Ellipse((300, 1085), 150, 58, fc="#2f6fb5", ec="#2b2233", lw=3))
    ax.add_patch(Ellipse((330, 1092), 52, 34, fc="#bfe3ff", ec="#2b2233", lw=2.5))
    ax.plot([200, 400], [1125, 1125], color="#2b2233", lw=4)
    ax.plot([300, 300], [1112, 1125], color="#2b2233", lw=4)
    ax.plot([225, 180], [1085, 1100], color="#2f6fb5", lw=10, solid_capstyle="round")
    # a zombie hand at the stairwell door (bottom left of the roof)
    ax.text(300, 40, "flat cartoon, drawn in code · dusk palette for the Roof", color="#2b2233", fontsize=8, ha="center")
    ax.set_title("ROOF · look test (helipad, flares, ladder, chopper)", color="white", fontsize=10)

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "nta_roof_r1.png"
    fig, axes = plt.subplots(1, 2, figsize=(13, 12.5), facecolor="#1a1d22")
    panel_layout(axes[0]); panel_art(axes[1])
    for ax in axes:
        ax.set_xlim(0, 600); ax.set_ylim(0, 1160); ax.set_aspect("equal"); ax.set_xticks([]); ax.set_yticks([])
    fig.suptitle("9 to Alive · the ROOF · round 1 sketch (Neon's cell kit + the Roof room)", color="white", fontsize=12)
    plt.tight_layout(rect=(0, 0, 1, 0.97))
    fig.savefig(out, dpi=90, facecolor=fig.get_facecolor()); print("wrote", out)
