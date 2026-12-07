"""The Naturalist M1 round 3 render: the adaptive table. Panel 1 = the POND, panel 2 = the CAVE (frame in grey, the
location's own parts in its colour, slot labels S1-S7, pymunk tracks of each shot's main window), panel 3 = the change
(four frames: pond, parts sinking, cave rising, cave) and the numbers. Writes ../out/nat_world_m1r3.png / .jpg."""
import math, os
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly, Circle as MCirc, FancyBboxPatch
from PIL import Image
import nat_layout as K
import nat_world as W
import nat_world_sim as S
import nat_world_checks as C

OUT = os.path.join(os.path.dirname(__file__), "..", "out")
BG = "#101418"
FRAME_COL = "#5b6b63"
LOC_COL = {"pond": "#4aa3c7", "cave": "#a08fd0"}
SHOT_COL = ["#ffd166", "#ef476f", "#06d6a0", "#8ecae6", "#f78c6b", "#c3aed6"]


def draw_location(ax, loc, alpha=1.0, tracks=None, labels=True, sink=0.0, title=True):
    """sink 0 = standing, 1 = gone (parts shrink towards their centre and fade)."""
    ax.set_xlim(-10, 650); ax.set_ylim(0, 1360); ax.set_aspect("equal"); ax.axis("off")
    ax.set_facecolor(BG)
    col = LOC_COL[loc.NAME]
    # frame
    for nm, part in W.frame_parts().items():
        if part[0] == "poly":
            if nm.startswith("sling"):
                ax.add_patch(MPoly(part[1], closed=True, fc="#2a2118", ec="#ff9a3c", lw=1.0, zorder=2))
            else:
                ax.plot(*zip(*part[1]), color=FRAME_COL, lw=1.5, zorder=2)
        else:
            ax.add_patch(MCirc(part[1], part[2], fc="#9aa3ab", ec="none", zorder=2))
    for piv, side in ((K.PIVOT_L, "L"), (K.PIVOT_R, "R")):
        tip, poly = K.flipper_poly(piv, side)
        ax.add_patch(MPoly(poly, closed=True, fc="#e8e8e8", zorder=3))
    ax.add_patch(MCirc(W.JAR_HOLE, 15, fc="#05080a", ec="#ffb27a", lw=1.4, zorder=3))
    # the location's parts (sinking: scaled about the island's centre, faded)
    a = alpha * (1 - sink)
    if a > 0.02:
        cen = (300.0, 960.0)
        sc = 1 - 0.25 * sink

        def T(p):
            return (cen[0] + (p[0] - cen[0]) * sc, cen[1] + (p[1] - cen[1]) * sc) if sink else p
        for nm, part in loc.parts(mode_parts=False).items():
            if part[0] == "poly":
                pts = [T(p) for p in part[1]]
                if nm == "island":
                    ax.add_patch(MPoly(pts, closed=True, fc=col, alpha=0.18 * a, ec=col, lw=1.4, zorder=4))
                    ax.add_patch(MPoly(pts, closed=True, fc="none", ec=col, lw=1.4, alpha=a, zorder=4))
                elif nm.startswith("crystal"):
                    ax.plot(*zip(*pts), color="#e6f2ff", lw=4, alpha=a, solid_capstyle="butt", zorder=5)
                else:
                    ax.plot(*zip(*pts), color=col, lw=1.6, alpha=a, zorder=4)
            else:
                c = T(part[1])
                isb = nm.startswith(("bumper", "stalagmite"))
                ax.add_patch(MCirc(c, part[2] * sc, fc=("#f08a7e" if loc is W.Pond else "#b9a37a") if isb else col,
                                   ec="white" if isb else "none", lw=0.8, alpha=a, zorder=5))
        if loc is W.Pond:
            ax.add_patch(MCirc(T(K.REED_HOLE), 15 * sc, fc="#05080a", ec=col, lw=1.2, alpha=a, zorder=5))
            for p in K.LILY_PADS:
                ax.add_patch(MCirc(T(p), K.CREATURE_R * sc, fc="none", ec=col, ls=(0, (2, 2)), lw=1, alpha=a, zorder=5))
            sky = K.sky_path()
            lr, rr = sky.rails(K.RAMP_CHANNEL_HALF)
            k = max(i for i, s in enumerate(sky.dist) if s <= K.SKY_PLASTIC_LEN)
            ax.add_patch(MPoly([T(p) for p in lr[:k + 1] + rr[:k + 1][::-1]], fc="#e0b84c", alpha=0.25 * a,
                               ec="#e0b84c", lw=0.8, zorder=6))
            for rail in sky.rails(9):
                ax.plot(*zip(*[T(p) for p in rail[k:]]), color="#c9d2da", lw=0.8, alpha=a, zorder=6)
            ax.plot([K.GROVE_INNER_X + 3, K.WALL_R - 3], [K.GROVE_SPINNER_Y] * 2, color="#ffe066", lw=3, alpha=a, zorder=6)
        else:
            ax.add_patch(MCirc(T(W.Cave.BURROW_HOLE), 15 * sc, fc="#05080a", ec=col, lw=1.2, alpha=a, zorder=5))
            ax.add_patch(MPoly([T((18, 880)), T((74, 880)), T((74, 1150)), T((18, 1150))], fc="black", alpha=0.35 * a,
                               ec=col, lw=0.8, ls=(0, (4, 2)), zorder=6))
            ax.add_patch(MCirc(T(W.Cave.GRUB), K.CREATURE_R * sc, fc="#c8ff7a", ec="none", alpha=0.7 * a, zorder=6))
            ax.plot(*zip(*[T(p) for p in W.Cave.BAT_ARC]), color=col, lw=1, ls=(0, (2, 2)), alpha=a, zorder=6)
    if tracks:
        for i, (fl, shot, ang, pts) in enumerate(tracks):
            ax.plot(*zip(*pts), color=SHOT_COL[list(loc.SHOTS).index(shot) % 6], lw=1.0,
                    ls="-" if fl == "left" else (0, (5, 2)), zorder=8)
    if labels:
        slots = ({"S1": (60, 660), "S2": (40, 900), "S3": (192, 1015), "S4": (300, 1080), "S5": (432, 960), "S6": (550, 960),
                  "S7": (420, 1250)})
        for s, p in slots.items():
            ax.add_patch(FancyBboxPatch((p[0] - 15, p[1] - 10), 30, 20, boxstyle="round,pad=2", fc="white", ec=BG, zorder=10))
            ax.text(p[0], p[1], s, ha="center", va="center", fontsize=6.5, fontweight="bold", color=BG, zorder=11)
    if title:
        ax.text(300, 1352, loc.TITLE, color=col, ha="center", va="top", fontsize=11, fontweight="bold", zorder=12)


def tracks_for(loc):
    F = S.fan(loc, speeds=(1600,))
    out = []
    for fl in ("left", "right"):
        row = F[(fl, 1600)]
        for shot in loc.SHOTS:
            if fl not in loc.FLIPPERS[shot]:
                continue
            w = S.main_window(row, shot)
            if w:
                tr = []
                S.shoot(loc, fl, (w[0] + w[1]) / 2, 1600, track=tr)
                out.append((fl, shot, (w[0] + w[1]) / 2, tr))
    return out, F


def legend(ax, loc, y0):
    lines = {"pond": ["S1 Reed Bed scoop (pocket) · R 121-125°", "S2 closed: the pond bank",
                      "S3 lily-pad lane → basin (frog's pads) · L 93-96° / R 103-106°",
                      "S4 specimen jar = catch + trail (both) · L 84-88° / R 92-96°",
                      "S5 boardwalk ramp + wire to left inlane · L 72-76° / R 81-86°",
                      "S6 reed spinner lane → back · L 62-68° / R 70-76°", "S7 three lily-pad pops"],
             "cave": ["S1 rock knee (Neon's deep knee)", "S2 tunnel orbit · R 115-119° (+ L 106-110°)",
                      "S3 the burrow: kick-out hole · L 93-97° / R 103-106°",
                      "S4 specimen jar = catch + trail (both)",
                      "S5 crystal bank, 3 standups facing L · L 72-78° (≈2° each) / R 80-85°",
                      "S6 chimney: orbit's way down; shots up turn into the chamber · L 61-68° / R 69-76°",
                      "S7 the chamber: 2 stalagmite pops + the glow grub (dark: lit by the ball)"]}[loc.NAME]
    for i, t in enumerate(lines):
        ax.text(110, y0 - i * 15, t, color="#c9d2da", fontsize=5.9, zorder=12)


def panel(path, loc):
    fig = plt.figure(figsize=(6.6, 13.6), dpi=100)
    ax = fig.add_axes([0, 0, 1, 1]); fig.patch.set_facecolor(BG)
    tr, F = tracks_for(loc)
    draw_location(ax, loc, tracks=tr)
    legend(ax, loc, 760)
    ax.text(300, 640, "tracks: pymunk, centre of each main window at 1,600 pt/s (solid = left flipper, dashed = right)",
            color="#7f8a93", fontsize=5.5, ha="center")
    fig.savefig(path, facecolor=BG); plt.close(fig)


def panel_change(path, numbers):
    fig = plt.figure(figsize=(7.6, 13.6), dpi=100); fig.patch.set_facecolor("#f6f3ec")
    # four frames of the change, upper table only (y 470-1360)
    frames = [(W.Pond, 0.0, None, "1 · trail lit: the ball drops into the jar and is held"),
              (W.Pond, 0.6, None, "2 · the pond sinks; the journal page turns"),
              (W.Cave, 0.6, None, "3 · the cave rises (parts grow from the floor)"),
              (W.Cave, 0.0, None, "4 · the jar kicks out: you're in the cave")]
    for i, (loc, sink, _, cap) in enumerate(frames):
        ax = fig.add_axes([0.02 + (i % 2) * 0.49, 0.63 - (i // 2) * 0.27, 0.47, 0.26])
        draw_location(ax, loc, sink=sink, labels=False, title=False)
        ax.set_ylim(470, 1360)
        ax.add_patch(MCirc(W.JAR_HOLE, W.BALL_R, fc="#d8dde2", ec="white", zorder=12))
        if i in (1, 2):
            ax.add_patch(MPoly([(-10, 470), (650, 470), (650, 1360), (-10, 1360)], fc="#f1e7cf",
                               alpha=0.18 if i == 1 else 0.10, ec="none", zorder=11))
        fig.text(0.02 + (i % 2) * 0.49 + 0.235, 0.63 - (i // 2) * 0.27 - 0.008, cap, ha="center", va="top",
                 fontsize=7, color="#3b2b1c")
    fig.text(0.5, 0.985, "THE CHANGE (1.5-2 s, ball held in the jar; flippers, slings and the frame never move)",
             ha="center", va="top", fontsize=9, fontweight="bold", color="#3b2b1c")
    ax = fig.add_axes([0, 0, 1, 0.345]); ax.axis("off"); ax.set_xlim(0, 760); ax.set_ylim(0, 470)
    y = [455]

    def line(t, size=6.6, bold=False, col="#222"):
        ax.text(14, y[0], t, fontsize=size, fontweight="bold" if bold else "normal", color=col, va="top")
        y[0] -= size * 2.05
    for t, sz, b in numbers:
        line(t, sz, b)
    fig.savefig(path, facecolor=fig.get_facecolor()); plt.close(fig)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    nums = [("CHECKS (real scale: closed < 30, passages ≥ 45)", 8.5, True)]
    for loc in W.LOCATIONS:
        bad = [r for r in C.named(loc) if r[2] in ("WEDGE RISK", "TOO NARROW") and "island face" not in r[0]]
        pairs = [r for r in C.scan(loc, 45) if r[3] == "WEDGE RISK"]
        nums.append((f"{loc.TITLE}: named passages flagged {len(bad)}"
                     + (" (" + "; ".join(f'{n} {g:.0f}' for n, g, v in bad) + ")" if bad else "")
                     + f"; other pairs in the 30-45 band {len(pairs)}", 6.4, False))
    nums.append(("FOLLOW-ONS + STUCK (pymunk, every shot in its window at 1,600 + 2,000)", 8.5, True))
    for loc in W.LOCATIONS:
        F = S.fan(loc)
        fo = S.follow_all(loc, F)
        s, c, n, rows = S.stuck(loc)
        nums.append((f"{loc.TITLE}: stuck {s}/{n}", 6.6, True))
        for e, r in fo.items():
            if e == "Specimen jar":
                continue
            extra = f"round the top {r['round']}/{r['n']}" if e == "Tunnel orbit" else f"into the back {r['canopy']}/{r['n']}" \
                if e in ("Reed lane", "Chimney") else ""
            lands = ", ".join(f"{k} {v}" for k, v in sorted(r["lands"].items(), key=lambda kv: -kv[1]))
            nums.append((f"   {e}: {extra}{'; ' if extra else ''}comes down: {lands}", 6.0, False))
    nums += [("THE TRAIL AND THE BASE (rules later)", 8.5, True),
             ("Finish the location's goal → the jar lights as the TRAIL → shoot it: held, the table changes, kicked out.", 6.3, False),
             ("A stunned creature in the jar's line is caught first; the trail waits for the next shot.", 6.3, False),
             ("The BASE (5th location, later) uses the same slots: its parts grow with the journal (shelves, a lookout,", 6.3, False),
             ("a greenhouse...), so the station levels up as you collect.", 6.3, False)]
    paths = [os.path.join(OUT, f) for f in ("_w1.png", "_w2.png", "_w3.png")]
    panel(paths[0], W.Pond); panel(paths[1], W.Cave); panel_change(paths[2], nums)
    ims = [Image.open(p).convert("RGB") for p in paths]
    H = max(i.height for i in ims)
    ims = [i.resize((int(i.width * H / i.height), H)) for i in ims]
    sheet = Image.new("RGB", (sum(i.width for i in ims), H), (246, 243, 236))
    x = 0
    for i in ims:
        sheet.paste(i, (x, 0)); x += i.width
    sheet.save(os.path.join(OUT, "nat_world_m1r3.png")); sheet.save(os.path.join(OUT, "nat_world_m1r3.jpg"), quality=88)
    print("\n".join(t for t, *_ in nums))
