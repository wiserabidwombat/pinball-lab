"""9 to Alive CUBICLE FARM round 1 sketch: left, the grey-box layout with the curved shot fan (1,600 pt/s) coloured by
what each shot hits; right, a look test in the table's flat-cartoon style (carpet tiles, cubicle walls, filing cabinets,
the fire alarm, the conga line in ties)."""
import math, sys
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Circle, FancyBboxPatch, Rectangle, Ellipse
import nl_kit as K, nta_room_cubicle as C
from nta_roof_fan import fly, LAUNCH_L, LAUNCH_R
from nta_render_roof_r1 import draw_parts

def parts(**kw):
    P = K.kit_parts(C.EXITS); P.update(C.room_parts(**kw)); return P

COLS = {"walls": "#ffa657", "stairs": "#7ee787", "cab": "#d2a8ff", "alarm": "#ff7b72"}

def panel_layout(ax):
    P = parts()
    ax.set_facecolor("#0d1117")
    draw_parts(ax, P)
    for w in C.cubicle_walls():
        ax.add_patch(Polygon(C.wall_block(w), closed=True, fc="#ffa657", ec="#ffa657"))
    _, tg = C.cabinets()
    for l, a, b, c, n in tg:
        ax.plot([a[0], b[0]], [a[1], b[1]], color=COLS["cab"], lw=5, solid_capstyle="round")
        ax.text(c[0] + n[0] * 24, c[1] + n[1] * 24, l, color=COLS["cab"], fontsize=11, ha="center", va="center", weight="bold")
    fa, fb, n, c = C.alarm()
    ax.plot([fa[0], fb[0]], [fa[1], fb[1]], color=COLS["alarm"], lw=5, solid_capstyle="round")
    ax.text(c[0] + n[0] * 30, c[1] + n[1] * 30, "ALARM", color=COLS["alarm"], fontsize=8, ha="center", va="center", weight="bold")
    # conga path and the line at one spot
    path = C.conga_path()
    ax.plot([q[0] for q in path], [q[1] for q in path], color="#8b949e", lw=1, ls="--")
    for i, z in enumerate(C.conga_positions(250)):
        ax.add_patch(Circle(z, C.CONGA_R, fc="#3fb950" if i == 0 else "#238636", ec="#7ee787", lw=1))
    ax.annotate("", xy=(425, 735), xytext=(395, 735), arrowprops=dict(arrowstyle="->", color="#8b949e"))
    # shots (walls DOWN so the stairs shots show)
    Q = parts(walls_up=False)
    for o, lo, hi in ((LAUNCH_L, 60.0, 90.0), (LAUNCH_R, 90.0, 120.0)):
        a = lo
        while a <= hi:
            h, at, _, path = fly(Q, o, a)
            col = COLS["alarm"] if h == "fire alarm" else COLS["cab"] if h == "filing cabinets" else None
            if col is None and any(abs(q[0] - K.CX) < 29 and 588 < q[1] < 600 for q in path[:200]): col = COLS["stairs"]
            if col:
                cut = next((i for i, q in enumerate(path) if q[1] > 640 and col == COLS["stairs"]), len(path))
                ax.plot([q[0] for q in path[:cut]], [q[1] for q in path[:cut]], color=col, lw=0.6, alpha=0.6)
            a += 1.0
    ax.text(300, 112, "windows @1,600 pt/s: ALARM L67–73.5°  ·  B·A·R R109.5–113.5 / 106–109 / 101–105.5°\n"
            "WALLS/STAIRS L83–90°, R90–97°  ·  left-flipper dead span 74–82.5° (wall)",
            color="#c9d1d9", fontsize=7, ha="center")
    ax.text(300, 800, "conga loop ↻ (5 zombies; dawdles across the front)", color="#8b949e", fontsize=7, ha="center")
    ax.set_title("CUBICLE FARM conga v2 · the line loops round the stairs", color="white", fontsize=10)

def bean(ax, c, tie="#d62828", face="#9bc53d", ink="#2b2233", s=1.0):
    ax.add_patch(Ellipse(c, 30 * s, 36 * s, fc=face, ec=ink, lw=2.5))
    ax.add_patch(Circle((c[0] - 5 * s, c[1] + 6 * s), 3.2 * s, fc="white", ec=ink, lw=1))
    ax.add_patch(Circle((c[0] + 5 * s, c[1] + 6 * s), 2.2 * s, fc="white", ec=ink, lw=1))
    ax.add_patch(Polygon([(c[0], c[1] - 1 * s), (c[0] - 3.5 * s, c[1] - 12 * s), (c[0], c[1] - 16 * s), (c[0] + 3.5 * s, c[1] - 12 * s)], closed=True, fc=tie, ec=ink, lw=1))
    ax.plot([c[0] - 7 * s, c[0] - 9 * s], [c[1] + 14 * s, c[1] + 4 * s], color="#1d4ed8", lw=1.2)   # lanyard

def panel_art(ax):
    P = parts()
    ink = "#2b2233"
    ow = K.outer_wall()
    ax.set_facecolor("#1a1d22")
    floor = Polygon(ow, closed=True, fc="#7d8fa3", ec=ink, lw=4)
    ax.add_patch(floor)
    from matplotlib.path import Path as MPath
    wp = MPath(ow)
    for x in range(20, 600, 40):                       # carpet tiles
        for y in range(40, 1080, 40):
            if (x // 40 + y // 40) % 2:
                ax.add_patch(Rectangle((x, y), 40, 40, fc="#73859a", ec="none", clip_path=floor))
    # background cubicles (drawn only, low on the art layer), fabric grey-blue partitions
    for (x, y) in ((170, 860), (430, 860), (170, 960), (430, 960)):
        ax.add_patch(FancyBboxPatch((x - 55, y - 35), 110, 70, boxstyle="round,pad=1", fc="#b8c4d0", ec=ink, lw=2))
        ax.add_patch(Rectangle((x - 30, y - 10), 26, 18, fc="#2b2233", ec=ink))     # monitor
    draw_parts(ax, P, col=ink, lw=3, fill="#c9b79c")
    for w in C.cubicle_walls():
        ax.add_patch(Polygon(C.wall_block(w), closed=True, fc="#e8d8b0", ec=ink, lw=2))
    _, tg = C.cabinets()
    for l, a, b, c, n in tg:
        ax.plot([a[0], b[0]], [a[1], b[1]], color="#9aa5b1", lw=8, solid_capstyle="butt")
        ax.add_patch(Circle((c[0] - n[0] * 16, c[1] - n[1] * 16), 11, fc="#ffd60a", ec=ink, lw=2))
        ax.text(c[0] - n[0] * 16, c[1] - n[1] * 16, l, color=ink, fontsize=9, ha="center", va="center", weight="bold")
    fa, fb, n, c = C.alarm()
    ax.plot([fa[0], fb[0]], [fa[1], fb[1]], color="#e63946", lw=9, solid_capstyle="round")
    ax.text(c[0] - n[0] * 28, c[1] - n[1] * 28, "PULL", color="white", fontsize=7, ha="center", va="center", weight="bold",
            bbox=dict(boxstyle="round,pad=0.2", fc="#e63946", ec=ink))
    for i, z in enumerate(C.conga_positions(250)):
        bean(ax, z, tie=("#d62828", "#f77f00", "#003049", "#6a4c93", "#2a9d8f")[i % 5])
    ax.text(300, 40, "flat cartoon, drawn in code · cubicle grey-blue for this floor", color="white", fontsize=8, ha="center")
    ax.set_title("CUBICLE FARM · look test (walls, cabinets, alarm, conga line)", color="white", fontsize=10)

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "nta_cubicle_r1.png"
    fig, axes = plt.subplots(1, 2, figsize=(13, 12.5), facecolor="#1a1d22")
    panel_layout(axes[0]); panel_art(axes[1])
    for ax in axes:
        ax.set_xlim(0, 600); ax.set_ylim(0, 1160); ax.set_aspect("equal"); ax.set_xticks([]); ax.set_yticks([])
    fig.suptitle("9 to Alive · the CUBICLE FARM · round 1 sketch (Neon's cell kit + the room)", color="white", fontsize=12)
    plt.tight_layout(rect=(0, 0, 1, 0.97))
    fig.savefig(out, dpi=90, facecolor=fig.get_facecolor()); print("wrote", out)
