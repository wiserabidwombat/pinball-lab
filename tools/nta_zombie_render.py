"""9 to Alive (T10 F1) zombie heads: six office zombies seen from above-front, flat cartoon with a dark outline
(nta_zombie_<n>.png, 120 x 120, transparent). NtaZombieArt puts one on every zombie the rooms draw.
Usage: python3 nta_zombie_render.py <out dir>"""
import sys, os, math, cairo
OUT = sys.argv[1]; S = 120
INK = (0.10, 0.08, 0.12)
def rgb(h): return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
SKINS = ["9cc43c", "8fb84a", "a8c860", "86b040", "b0c870", "94bc50"]
SHIRTS = ["f0f0f0", "c8dcf0", "f0e6c8", "e0e0e0", "d8c8f0", "f0d0d0"]
TIES = ["d62828", "f77f00", "003049", "6a4c93", "2a9d8f", "e9c46a"]
HAIR = ["bald", "combover", "bun", "spiky", "bob", "cap"]
def stroke(c, w=3.2): c.set_source_rgb(*INK); c.set_line_width(w); c.stroke()
for n in range(6):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S); c = cairo.Context(surf)
    c.translate(S / 2, S / 2); c.scale(S / 60, S / 60)          # draw in a 60-unit box, centre at 0
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    # shoulders and shirt with a tie
    c.move_to(-24, 30); c.curve_to(-24, 14, -14, 10, 0, 10); c.curve_to(14, 10, 24, 14, 24, 30); c.close_path()
    c.set_source_rgb(*rgb(SHIRTS[n])); c.fill_preserve(); stroke(c)
    c.move_to(0, 11); c.line_to(-4, 18); c.line_to(0, 29); c.line_to(4, 18); c.close_path()
    c.set_source_rgb(*rgb(TIES[n])); c.fill_preserve(); stroke(c, 2)
    # head
    c.save(); c.translate(0, -4); c.scale(1, 1.08); c.arc(0, 0, 17, 0, 2 * math.pi); c.restore()
    c.set_source_rgb(*rgb(SKINS[n])); c.fill_preserve(); stroke(c)
    # a darker patch and a stitch
    c.arc(-8 + n, 4, 4, 0, 2 * math.pi); c.set_source_rgba(0.3, 0.45, 0.1, .45); c.fill()
    c.move_to(7, -14); c.line_to(12, -6)
    for k in range(3): t = k / 2; x, y = 7 + 5 * t, -14 + 8 * t; c.move_to(x - 2, y + 1.5); c.line_to(x + 2, y - 1.5)
    stroke(c, 1.4)
    # hair
    hc = rgb(["000000", "5a3a20", "3a2a1a", "202020", "a05a20", "1a3a7a"][n])
    c.set_source_rgb(*hc)
    if HAIR[n] == "combover":
        c.move_to(-16, -10); c.curve_to(-8, -24, 10, -24, 16, -12); c.curve_to(6, -18, -6, -16, -16, -10); c.fill_preserve(); stroke(c, 2)
    elif HAIR[n] == "bun":
        c.arc(0, -22, 7, 0, 2 * math.pi); c.fill_preserve(); stroke(c, 2)
        c.move_to(-17, -6); c.curve_to(-14, -22, 14, -22, 17, -6); c.curve_to(8, -14, -8, -14, -17, -6); c.set_source_rgb(*hc); c.fill_preserve(); stroke(c, 2)
    elif HAIR[n] == "spiky":
        c.move_to(-16, -8)
        for k in range(7): x = -16 + k * 5.3; c.line_to(x + 2.6, -26 + (k % 2) * 4); c.line_to(x + 5.3, -12)
        c.close_path(); c.fill_preserve(); stroke(c, 2)
    elif HAIR[n] == "bob":
        c.move_to(-19, 6); c.curve_to(-22, -26, 22, -26, 19, 6); c.line_to(14, 2); c.curve_to(14, -14, -14, -14, -14, 2); c.close_path()
        c.fill_preserve(); stroke(c, 2)
    elif HAIR[n] == "cap":
        c.move_to(-17, -8); c.curve_to(-16, -26, 16, -26, 17, -8); c.close_path(); c.fill_preserve(); stroke(c, 2)
        c.move_to(-4, -9); c.line_to(18, -9); c.line_to(16, -5); c.line_to(-4, -6); c.close_path(); c.fill_preserve(); stroke(c, 2)
    # eyes: one big, one small, red pupils
    for x, r, p in ((-6, 5.2, 2.0), (6, 3.6, 1.5)):
        c.arc(x, -4, r, 0, 2 * math.pi); c.set_source_rgb(1, 1, 0.92); c.fill_preserve(); stroke(c, 1.8)
        c.arc(x + .8, -3.4, p, 0, 2 * math.pi); c.set_source_rgb(*rgb("c01818")); c.fill()
    # mouth: open, a couple of teeth
    c.move_to(-7, 6); c.curve_to(-4, 13, 5, 13, 8, 5); c.close_path(); c.set_source_rgb(*rgb("3a0e14")); c.fill_preserve(); stroke(c, 1.8)
    c.rectangle(-3, 6.5, 2.6, 2.6); c.rectangle(1.5, 6.2, 2.6, 2.4); c.set_source_rgb(1, 1, .9); c.fill()
    surf.write_to_png(os.path.join(OUT, f"nta_zombie_{n}.png"))
print("ok")
