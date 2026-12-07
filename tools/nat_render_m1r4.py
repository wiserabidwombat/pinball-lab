"""The Naturalist M1 round 4 render: the Pond Deck + the Growing Field Station.
Panel 1 = the whole table (floor in grey/green, the deck as translucent water over it, the ramp and the waterfall wire),
with pymunk tracks of the floor shots' main windows. Panel 2 = the deck alone, its shots from its own flippers.
Panel 3 = the station's three levels and the numbers. Writes ../out/nat_deck_m1r4.png / .jpg."""
import math, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly, Circle as MCirc, Rectangle
from PIL import Image
import nat_layout as K
import nat_deck as N
import nat_deck_sim as S
import nat_deck_checks as C

OUT = os.path.join(os.path.dirname(__file__), "..", "out")
BG = "#101418"
FLOOR_COL = "#7f9a86"
WATER = "#3d8fb8"
SHOT_COL = {"Left orbit": "#ffd166", "Culvert": "#ef476f", "Field station": "#06d6a0", "Boardwalk ramp": "#8ecae6",
            "Right orbit": "#f78c6b", "Reed Bed": "#06d6a0", "Heron bank": "#ffd166", "Lily pop 1": "#ef476f"}


def tracks_for(L, speed=2000):
    F = {}
    for fl in ("left", "right"):
        row, a = [], 40.0
        while a <= 135.0:
            row.append((round(a, 2), S.shoot(L, fl, a, speed)[0])); a += 0.5
        F[fl] = row
    out = []
    for fl, row in F.items():
        for shot in L.shots:
            if fl not in L.flippers[shot]:
                continue
            w = S.main_window(row, shot)
            if w:
                a = (w[0] + w[1]) / 2
                out.append((shot, fl, w, S.shoot(L, fl, a, speed, follow=shot in ("Left orbit", "Right orbit", "Culvert"))[1]))
    return out


def draw_floor(ax, dim=False):
    a = 0.45 if dim else 1.0
    for nm, part in N.floor_parts().items():
        if part[0] == "poly":
            if nm.startswith("sling"):
                ax.add_patch(MPoly(part[1], closed=True, fc="#2a2118", ec="#ff9a3c", lw=1.0, alpha=a, zorder=2))
            elif nm in ("station", "left divider", "right divider"):
                ax.add_patch(MPoly(part[1], closed=True, fc="#33463a", ec=FLOOR_COL, lw=1.4, alpha=a, zorder=2))
            else:
                ax.plot(*zip(*part[1]), color=FLOOR_COL, lw=1.5, alpha=a, zorder=2)
        else:
            isp = nm.startswith("pop")
            ax.add_patch(MCirc(part[1], part[2], fc="#f08a7e" if isp else "#9aa3ab", ec="white" if isp else "none",
                               lw=0.8, alpha=a, zorder=2))
    for piv, side in ((K.PIVOT_L, "L"), (K.PIVOT_R, "R")):
        ax.add_patch(MPoly(K.flipper_poly(piv, side)[1], closed=True, fc="#e8e8e8", alpha=a, zorder=3))
    ax.add_patch(MCirc(N.JAR_HOLE, 15, fc="#05080a", ec="#ffb27a", lw=1.4, alpha=a, zorder=3))
    ax.plot([N.ORBIT_R_X + 3, N.WALL_R - 3], [900, 900], color="#ffe066", lw=3, alpha=a, zorder=3)   # spinner
    for sh in (N.SHELF_L, N.SHELF_R):
        ax.plot(*zip(*sh), color="#ffe066", lw=3.5, alpha=0.35 * a, ls=(0, (3, 2)), zorder=3)


def draw_deck(ax, alpha=1.0, water=0.28):
    D = N.deck_parts(mode_parts=False)
    # the water surface (the deck's plan)
    plan = [N.DAPRON_L[1], N.DAPRON_L[0], N.DGUIDE_END_L, N.DFEED_TOP_L] + N.deck_top_arc(40) + \
        [N.DM(N.DFEED_TOP_L), N.DM(N.DGUIDE_END_L), N.DM(N.DAPRON_L[0]), N.DM(N.DAPRON_L[1])]
    ax.add_patch(MPoly(plan, closed=True, fc=WATER, ec="none", alpha=water, zorder=6))
    for nm, part in D.items():
        if part[0] == "poly":
            if nm.startswith("heron") and "backboard" not in nm:
                ax.plot(*zip(*part[1]), color="#fff3c4", lw=4, solid_capstyle="butt", alpha=alpha, zorder=8)
            else:
                ax.plot(*zip(*part[1]), color="#9fd3ea", lw=1.8, alpha=alpha, zorder=7)
        else:
            isp = nm.startswith("lily")
            ax.add_patch(MCirc(part[1], part[2], fc="#7ccf8a" if isp else "#cfe8f3", ec="white" if isp else "none",
                               lw=0.8, alpha=alpha, zorder=8))
    for piv, side in ((N.DPIVOT_L, "L"), (N.DPIVOT_R, "R")):
        ax.add_patch(MPoly(K.flipper_poly(piv, side)[1], closed=True, fc="#e8f6ff", alpha=alpha, zorder=8))
    ax.add_patch(MCirc(N.REED_HOLE, 15, fc="#05080a", ec="#9fd3ea", lw=1.2, alpha=alpha, zorder=8))
    ax.add_patch(MCirc(N.DOCK, 15, fc="#05080a", ec="#e0b84c", lw=1.2, alpha=alpha, zorder=8))
    ax.plot(*zip(*N.SWIM), color="#c8ff7a", lw=1, ls=(0, (3, 3)), alpha=alpha, zorder=8)
    ax.add_patch(MCirc(N.SWIM[5], N.CREATURE_R, fc="#c8ff7a", alpha=0.8 * alpha, zorder=8))


def draw_raised(ax, alpha=1.0):
    rp = N.ramp_path()
    lr, rr = rp.rails(N.RAMP_HALF)
    ax.add_patch(MPoly(lr + rr[::-1], fc="#e0b84c", alpha=0.22 * alpha, ec="#e0b84c", lw=0.9, zorder=9))
    wf = N.waterfall_path()
    for rail in wf.rails(9):
        ax.plot(*zip(*rail), color="#c9d2da", lw=0.9, alpha=alpha, zorder=9)


def frame_ax(ax, xlim=(-10, 650), ylim=(0, 1360)):
    ax.set_xlim(*xlim); ax.set_ylim(*ylim); ax.set_aspect("equal"); ax.axis("off"); ax.set_facecolor(BG)


def lbl(ax, xy, text, col="white", size=7.5, ha="center", z=12):
    ax.text(*xy, text, color=col, fontsize=size, ha=ha, va="center", zorder=z,
            bbox=dict(boxstyle="round,pad=0.2", fc=BG, ec="none", alpha=0.75))


def station_level(ax, level, x0):
    """A sketch of the station's footprint at each level (art only: the walls never move)."""
    st = [(x - 300 + x0, y) for x, y in N.station()]
    ax.add_patch(MPoly(st, closed=True, fc="#33463a", ec=FLOOR_COL, lw=1.2, zorder=2))
    ax.add_patch(MCirc((x0, N.JAR_HOLE[1]), 15, fc="#05080a", ec="#ffb27a", lw=1.2, zorder=3))
    cx = x0
    if level >= 1:   # the tent
        ax.add_patch(MPoly([(cx - 70, 1010), (cx, 1080), (cx + 70, 1010)], fc="#d9c9a3", ec="#8a7a55", lw=1, zorder=4))
    if level >= 2:   # the cabin + shelves
        ax.add_patch(Rectangle((cx - 80, 1010), 160, 55, fc="#9c6b3f", ec="#5a3a20", lw=1, zorder=5))
        ax.add_patch(MPoly([(cx - 90, 1065), (cx, 1110), (cx + 90, 1065)], fc="#6b4428", ec="#3a2414", zorder=5))
        for sh in (N.SHELF_L, N.SHELF_R):
            ax.plot([p[0] - 300 + x0 for p in sh], [p[1] for p in sh], color="#ffe066", lw=4, zorder=5)
    if level >= 3:   # the watchtower + lock
        ax.add_patch(Rectangle((cx + 30, 1065), 34, 120, fc="#8a5a34", ec="#3a2414", lw=1, zorder=6))
        ax.add_patch(MPoly([(cx + 22, 1185), (cx + 47, 1215), (cx + 72, 1185)], fc="#6b4428", zorder=6))
        ax.plot([cx + 47, cx + 47], [1215, 1250], color="#ccc", lw=1, zorder=6)
        ax.add_patch(MPoly([(cx + 47, 1250), (cx + 70, 1240), (cx + 47, 1230)], fc="#ef476f", zorder=6))
        ax.add_patch(MCirc((cx, N.JAR_HOLE[1]), 19, fc="none", ec="#ef476f", lw=2, zorder=6))


def main():
    os.makedirs(OUT, exist_ok=True)
    floor = tracks_for(S.Layer("floor"))
    deck = tracks_for(S.Layer("deck"))
    fig = plt.figure(figsize=(21, 15), facecolor=BG)
    # ---- panel 1: the whole table
    ax = fig.add_axes([0.0, 0.03, 0.34, 0.92]); frame_ax(ax)
    draw_floor(ax)
    for shot, fl, w, path in floor:
        ax.plot(*zip(*path), color=SHOT_COL[shot], lw=1.1, alpha=0.75, zorder=4)
    draw_deck(ax, alpha=0.8, water=0.30)
    draw_raised(ax)
    for nm, xy in (("LEFT\nORBIT", (46, 740)), ("CULVERT", (180, 790)), ("FIELD\nSTATION", (300, 840)),
                   ("BOARDWALK\nRAMP", (432, 765)), ("RIGHT\nORBIT", (552, 780))):
        lbl(ax, xy, nm, size=7)
    lbl(ax, (225, 1290), "THE POND DECK (raised)", "#9fd3ea", 8)
    lbl(ax, (520, 1040), "pops under\nthe water →", "#f08a7e", 7)
    lbl(ax, (150, 690), "waterfall wire\n→ left inlane", "#c9d2da", 7)
    lbl(ax, (470, 1170), "dock", "#e0b84c", 7)
    ax.set_title("1  The whole table: floor + deck (water)", color="white", fontsize=12, loc="left")
    # ---- panel 2: the deck alone
    ax = fig.add_axes([0.33, 0.30, 0.34, 0.65]); frame_ax(ax, (20, 430), (960, 1340))
    draw_floor(ax, dim=True)
    draw_deck(ax, water=0.45)
    for shot, fl, w, path in deck:
        ax.plot(*zip(*path), color=SHOT_COL[shot], lw=1.3, alpha=0.85, zorder=10)
    lbl(ax, (110, 1265), "REED BED\n(catch · L)", "#06d6a0", 8)
    lbl(ax, (345, 1300), "HERON BANK (L + R)", "#ffd166", 8)
    lbl(ax, (225, 1305), "lily pop", "#ef476f", 8)
    lbl(ax, (225, 1150), "creature swims (mode)", "#c8ff7a", 8)
    lbl(ax, (225, 985), "SPILLWAY → waterfall", "#c9d2da", 8)
    lbl(ax, (395, 1100), "dock →\nright flipper", "#e0b84c", 8)
    ax.set_title("2  The Pond Deck: its own flippers (both buttons fire both pairs)", color="white", fontsize=12, loc="left")
    # ---- panel 3a: station levels
    ax = fig.add_axes([0.33, 0.03, 0.34, 0.27]); frame_ax(ax, (60, 1000), (690, 1280))
    for i, (x0, (name, what)) in enumerate(zip((190, 530, 870), N.STATION_LEVELS)):
        station_level(ax, i + 1, x0)
        ax.text(x0, 1265, name, color="white", fontsize=10, ha="center", weight="bold")
        import textwrap
        ax.text(x0, 770, "\n".join(textwrap.wrap(what, 30)), color="#cfd8dc", fontsize=8, ha="center", va="top")
    ax.set_title("3  The Field Station grows (same walls, new art + rules)", color="white", fontsize=12, loc="left")
    # ---- panel 3b: the numbers
    ax = fig.add_axes([0.68, 0.03, 0.31, 0.92]); ax.axis("off"); ax.set_facecolor(BG)
    lines = ["ROUND 4 NUMBERS (pymunk, real scale)", ""]
    lines.append("FLOOR shot windows @ 2000 pt/s (deg wide)")
    for shot, fl, w, _ in floor:
        lines.append(f"   {shot:15s} {fl:5s}  {w[0]:.1f}-{w[1]:.1f}  ({w[1] - w[0] + 0.5:.1f})")
    sf = C.straight_fan()
    for fl in ("left", "right"):
        lines.append(f"   aim {fl}: " + "  ".join(f"{a:.0f}" for a in sorted(sf[("floor", fl)].values(), reverse=True)))
    lines += ["", "DECK shot windows @ 2000 pt/s"]
    for shot, fl, w, _ in deck:
        lines.append(f"   {shot:15s} {fl:5s}  {w[0]:.1f}-{w[1]:.1f}  ({w[1] - w[0] + 0.5:.1f})")
    lines += ["", "STUCK (1,000 random drops, 8 s)", "   floor 0 / 1000     deck 0 / 1000", "",
              "RAMP -> DECK", "   drop straight onto the feed: 405-550 pt/s",
              "   at the deck flipper, fast ramps down the middle",
              "   -> the DOCK holds it, then rolls it down the feed:"]
    for v, r in S.dock_release((0, 80, 160)).items():
        lines.append(f"      release {v:3d} -> {r}")
    lines += ["   (CHOMP catches: 91-98 % under 300 pt/s)", "", "GAPS (every named passage)"]
    bad = [(l, n, g, v) for l, n, g, v in C.named() if v in ("WEDGE RISK", "TOO NARROW")]
    other = [r for layer in ("floor", "deck") for r in C.scan(layer) if r[3] in ("WEDGE RISK", "TOO NARROW")]
    lines.append(f"   wedge / too narrow: {len(bad) + len(other)}")
    for l, n, g, v in C.named():
        if n.startswith(("drain", "spillway", "culvert: mouth", "ramp: mouth", "Reed Bed: mouth", "left orbit: post",
                         "right orbit: post", "station scoop")):
            lines.append(f"   {l:5s} {n[:40]:40s} {g:5.1f}")
    ax.text(0.0, 1.0, "\n".join(lines), color="#dfe6ea", fontsize=9.2, family="monospace", va="top",
            transform=ax.transAxes)
    png = os.path.join(OUT, "nat_deck_m1r4.png")
    fig.savefig(png, dpi=80, facecolor=BG)
    Image.open(png).convert("RGB").save(png.replace(".png", ".jpg"), quality=88)
    print(png)


if __name__ == "__main__":
    main()
