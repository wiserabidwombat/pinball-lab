"""T10 Floors round 1: a sketch of the Server room, Conference room and Executive suite (grey box, with shot rays)."""
import math, sys
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
import nl_kit as K
from nta_roof_fan import fly, LAUNCH_L, LAUNCH_R
import nta_room_server as SV, nta_room_conference as CF, nta_room_exec as EX, nta_room_roof as ROOF, nta_room_lobby as LOB

def draw(ax, P, title, rays, notes):
    for k, v in P.items():
        if v[0] == "poly":
            xs, ys = zip(*v[1]); col = "#333" if k.startswith(("outer", "lane", "sling", "outlane", "top lane", "flipper")) else "#c0392b"
            ax.plot(xs, ys, color=col, lw=1.6)
        else:
            ax.add_patch(plt.Circle(v[1], v[2], color="#333", fill=False, lw=1.3))
    for s, f in (("L", K.PIVOT_L), ("R", K.PIVOT_R)):
        _, poly = K.flipper_poly(f, s); xs, ys = zip(*(poly + poly[:1])); ax.plot(xs, ys, color="#2c3e50", lw=2)
    for side, ang, col in rays:
        _, _, _, path = fly(P, LAUNCH_L if side == "L" else LAUNCH_R, ang)
        xs, ys = zip(*path[:400]); ax.plot(xs, ys, "--", color=col, lw=1.2)
    for (x, y), t in notes: ax.text(x, y, t, fontsize=8, ha="center", color="#111", bbox=dict(fc="white", ec="none", alpha=0.8))
    ax.set_title(title, fontsize=11); ax.set_aspect("equal"); ax.set_xlim(0, 600); ax.set_ylim(0, 1060); ax.axis("off")

fig, axs = plt.subplots(1, 3, figsize=(15, 9))
P = K.kit_parts(SV.EXITS); P.update(SV.room_parts())
lk = SV.lock(); a, b, n = lk[1], lk[2], lk[3]
la, lb = (a[0] + n[0] * 22, a[1] + n[1] * 22), (b[0] + n[0] * 22, b[1] + n[1] * 22)
draw(axs[0], P, "SERVER ROOM", [("R", 113, "#e67e22"), ("L", 72, "#2980b9"), ("L", 86, "#27ae60")],
     [((150, 650), "DOOR LOCK x3\n(right flipper)"), ((470, 980), "B·A·R server racks\n(left flipper)"), ((300, 700), "stairs:\nlocked door")])
axs[0].plot([la[0], lb[0]], [la[1], lb[1]], color="red", lw=3); axs[0].text(160, 760, "laser 1.5s on/off", color="red", fontsize=8)
P = K.kit_parts(CF.EXITS); P.update(CF.room_parts())
for s in CF.seats(): axs[1].add_patch(plt.Circle(s, 9, color="#7cb342"))
draw(axs[1], P, "CONFERENCE ROOM", [("L", 70, "#e67e22"), ("R", 107, "#2980b9")],
     [((470, 640), "PROJECTOR x3\n(left flipper)"), ((120, 900), "B·A·R cabinets\n(right flipper)"), ((300, 540), "the meeting\n(blocks stairs)")])
P = K.kit_parts(EX.EXITS); P.update(EX.room_parts())
draw(axs[2], P, "EXECUTIVE SUITE", [("R", 113, "#e67e22"), ("R", 102, "#e67e22"), ("L", 78, "#2980b9"), ("L", 67, "#2980b9")],
     [((95, 640), "1"), ((130, 870), "2"), ((470, 870), "3"), ((505, 640), "4"), ((300, 760), "SAFE\ncombo e.g. 2-4-1\nwrong = start over")])
plt.tight_layout(); plt.savefig(sys.argv[1], dpi=80)
