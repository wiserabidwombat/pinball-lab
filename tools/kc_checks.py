"""Gap checks + a render of the Claude Cut's floor (Table 13, M1). Usage: python3 tools/kc_checks.py [out.png]
Every pair of parts: the clear gap (edge to edge). Closed < 30 (no ball), passage >= 45 (1.5 balls), 30-45 = WEDGE.
Pairs that touch on purpose (a post on its own rail, a sling's posts) are skipped."""
import math, sys
import kc_layout as L


def seg_dist(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / max(dx * dx + dy * dy, 1e-9)))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))


def segs(part):
    kind = part[0]
    if kind == "poly":
        ps = part[1]
        return [(ps[i], ps[i + 1]) for i in range(len(ps) - 1)], 0.0
    return [(part[1], part[1])], part[2]


def seg_seg(a, b, c, d):
    return min(seg_dist(a, c, d), seg_dist(b, c, d), seg_dist(c, a, b), seg_dist(d, a, b))


def gap(p, q):
    sp, rp = segs(p)
    sq, rq = segs(q)
    return min(seg_seg(a, b, c, d) for a, b in sp for c, d in sq) - rp - rq


def same_family(a, b):
    """Parts that belong together (a post on its rail, a sling and its posts, the walls that meet at a corner)."""
    key = lambda n: n.replace("post rail", "post").replace(" top post", "").replace(" tip post", "").replace(" post", "")
    if key(a) == key(b):
        return True
    joined = {frozenset(["outer wall", "shooter lane wall"]), frozenset(["right wall", "shooter lane wall"]),
              frozenset(["right wall", "launch gate"]), frozenset(["outer wall", "launch gate"]),
              frozenset(["outer wall", "right wall"])}
    if frozenset([a, b]) in joined:
        return True
    for s in "LR":
        fam = {f"lane guide {s}", f"lane guide post {s}", f"outlane post {s}", f"outlane post rail {s}",
               f"guide bridge {s}"}
        if a in fam and b in fam:
            return True
        if {a, b} in ({f"lane guide {s}", f"flipper pivot {s}"}, {f"guide bridge {s}", f"flipper pivot {s}"}):
            return True
    return False


def run():
    P = L.floor_parts()
    names = list(P)
    rows = []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if same_family(a, b):
                continue
            g = gap(P[a], P[b])
            if g < 80:
                rows.append((g, a, b))
    rows.sort()
    bad = 0
    print("closest pairs (clear gap, pt):")
    for g, a, b in rows:
        tag = "closed" if g < L.CLOSED_MAX else ("WEDGE" if g < L.PASSAGE_MIN else "passage")
        if tag == "WEDGE":
            bad += 1
        print(f"  {g:6.1f}  {tag:7s}  {a} / {b}")

    # Named lanes (centre-line widths the ball needs)
    print("named passages:")
    checks = {
        "left outlane (wall -> guide post)": L.GUIDE_X - L.GUIDE_POST_R - L.WALL_L,
        "left inlane (guide -> sling side)": L.SLING_X - L.SLING_POST_TOP - (L.GUIDE_X),
        "shooter lane": L.SHOOT_OUT - L.SHOOT_IN,
        "flipper tips at rest (gap)": math.dist(L.TIP_L_REST, L.TIP_R_REST) - 2 * L.FLIP_RT,
        "drain chute": 2 * (L.CX - L.CHUTE_X),
        "knee -> outlane post (left)": gap(("poly", L.bulge("L")), ("circle", L.OUTLANE_POST_L, L.GUIDE_POST_R)),
    }
    for k, v in checks.items():
        print(f"  {v:6.1f}  {k}")
    # The raised flipper must clear the guide's end (the kit's 105 deg fix).
    raised = math.dist(L.GUIDE_END_L, L.PIVOT_L) - L.FLIP_RP
    print(f"  guide end -> pivot edge: {raised:.1f} pt (> 0 clears the raised flipper's root)")
    print(f"WEDGES: {bad}")
    return bad


def render(out):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Circle, Polygon
    P = L.floor_parts()
    fig, ax = plt.subplots(figsize=(6, 13), dpi=110)
    ax.set_facecolor("#0a0c14")
    ax.add_patch(Polygon(L.outer_wall(), closed=True, fc="#10131d", ec="none"))
    for name, part in P.items():
        col = "#ff9a3d" if ("sling" in name and "post" not in name) or "gate" in name else "#59f28c"
        if part[0] == "poly":
            xs, ys = zip(*part[1])
            ax.plot(xs, ys, color=col, lw=1.6)
        else:
            ax.add_patch(Circle(part[1], part[2], fc="#d9d9d9", ec=col, lw=0.8))
    for side, piv in (("L", L.PIVOT_L), ("R", L.PIVOT_R)):
        for raised, alpha in ((0.0, 0.9), (L.FLIP_TRAVEL, 0.35)):
            tip, poly = L.flipper_poly(piv, side, raised)
            ax.add_patch(Polygon(poly, closed=True, fc="#e8e8e8", alpha=alpha, ec="none"))
    for p in (L.INLANE_RELEASE_L, L.INLANE_RELEASE_R, L.SWEET_L, L.SWEET_R):
        ax.add_patch(Circle(p, L.BALL_R, fc="none", ec="#7fb2ff", lw=0.8, ls="--"))
    ax.add_patch(Circle(((L.SHOOT_IN + L.SHOOT_OUT) / 2, 140), L.BALL_R, fc="#c0c6d0", ec="none"))
    # the open band (sling tops -> shot line, 45-56 % from the flippers to the top) stays empty
    y0 = L.PIVOT_L[1] + 0.45 * (L.TOP_Y - L.PIVOT_L[1])
    y1 = L.PIVOT_L[1] + 0.56 * (L.TOP_Y - L.PIVOT_L[1])
    ax.axhspan(y0, y1, color="#ffd34d", alpha=0.08)
    ax.text(L.CX, (y0 + y1) / 2, "shot line (M3)", color="#ffd34d", ha="center", va="center", fontsize=8, alpha=0.7)
    ax.text(L.CX, 900, "upper table: M3\n(layout + shot fan, approved before Swift)", color="#8a93a6",
            ha="center", va="center", fontsize=8)
    ax.set_xlim(0, L.W); ax.set_ylim(0, L.H); ax.set_aspect("equal")
    ax.set_title("T13 Claude Cut · M1 floor (grey box)", color="white", fontsize=10)
    fig.patch.set_facecolor("#05060a")
    ax.tick_params(colors="#666", labelsize=6)
    fig.savefig(out, bbox_inches="tight", facecolor=fig.get_facecolor())


if __name__ == "__main__":
    bad = run()
    if len(sys.argv) > 1:
        render(sys.argv[1])
    sys.exit(1 if bad else 0)
