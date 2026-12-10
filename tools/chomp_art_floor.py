#!/usr/bin/env python3
"""CHOMP! M7 v2: the beach-postcard floor (look-development test on the table).

    python3 tools/chomp_art_floor.py <fonts dir> <out.png> [scale]

Draws the whole world (600 x 1360 pt, y up) at `scale` px/pt (default 3) with pycairo, text with PIL:
- inside the outer wall: sand at the flippers, a foam line, surf teal mid-table, deep water at the top (wavy edges),
  a light halftone, boardwalk planks under the left loop and the harpoon lane, a striped beach towel;
- outside it: cream postcard border; the BEACH OPEN! billboard above the top edge, CHOMP! on the apron.
Physics parts (walls, plastics, lamps, toys) are drawn by the scene on top.
"""
import math
import sys

import cairo
from PIL import Image, ImageDraw, ImageFont

import chomp_layout as L

W, H = 600, 1360
SAND, FOAM, SURF, DEEP = (0xF2, 0xD9, 0xA6), (0xFF, 0xF9, 0xEC), (0x2E, 0x9C, 0x9A), (0x1F, 0x5E, 0x7A)
SHALLOW = (0x7C, 0xC7, 0xB8)
INK, CORAL, SUN, CREAM, WOOD = (0x22, 0x34, 0x4A), (0xE8, 0x64, 0x4B), (0xF6, 0xB9, 0x3B), (0xFB, 0xF3, 0xE1), (0xC9, 0x8E, 0x5A)


# ChompTableLayout.shotLampSpots (centre) — keep in step with the Swift table.
SHOT_LAMPS = {"leftLoop": (108, 835), "waveRamp": (174, 905), "centerRamp": (262, 955), "boat": (350, 962),
              "reel": (466, 952), "rightRamp": (526, 905), "harpoonGate": (86, 790), "fishPhone": (128, 618)}
SHARK_BACKS = [[(143.8, 816.9), (164.7, 823.9), (151, 870), (143, 863)],
               [(403, 935), (425, 935), (426, 978), (395, 978)],
               [(483, 935), (505, 935), (505, 983), (500, 983)]]
BEACH_SHOTS = {"leftLoop", "waveRamp", "centerRamp", "reel", "rightRamp"}


def rgb(c, a=1.0):
    return (c[0] / 255, c[1] / 255, c[2] / 255, a)


def wave(y0, amp=8, period=80, phase=0.0):
    return [(x, y0 + amp * math.sin((x + phase) / period * 2 * math.pi)) for x in range(-10, W + 11, 4)]


def main():
    fonts, out = sys.argv[1], sys.argv[2]
    S = float(sys.argv[3]) if len(sys.argv) > 3 else 3.0
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(W * S), int(H * S))
    c = cairo.Context(surf)
    c.scale(S, -S)
    c.translate(0, -H)                       # world coordinates, y up

    def poly(pts):
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        c.close_path()

    def band(top_wave, color):
        c.move_to(-10, -10)
        for p in top_wave:
            c.line_to(*p)
        c.line_to(W + 10, -10)
        c.close_path()
        c.set_source_rgba(*rgb(color))
        c.fill()

    # postcard border
    c.set_source_rgba(*rgb(CREAM)); c.paint()

    # the play area
    # the real playfield's rectangle (the scene's walls and plastics are drawn on top of it)
    c.save()
    c.rectangle(L.leftWallX, 40, 598 - L.leftWallX, L.topEdgeY - 40); c.clip()
    c.set_source_rgba(*rgb(DEEP)); c.paint()
    band(wave(760, 10, 120), SURF)
    band(wave(470, 7, 90, 30), SHALLOW)
    band(wave(440, 7, 90, 30), FOAM)
    band(wave(425, 7, 90, 30), SAND)
    # halftone: darker dots, per band
    for y in range(0, H, 9):
        for x in range(0, W, 9):
            xx = x + (4.5 if (y // 9) % 2 else 0)
            col = (0.55, 0.42, 0.22, 0.18) if y < 425 else (0.05, 0.25, 0.30, 0.16) if y < 760 else (0.0, 0.12, 0.2, 0.22)
            c.set_source_rgba(*col)
            c.arc(xx, y, 1.3, 0, 2 * math.pi); c.fill()
    # surf foam streaks in the deep water
    c.set_source_rgba(1, 1, 1, 0.18); c.set_line_width(4); c.set_line_cap(cairo.LINE_CAP_ROUND)
    for y0 in (830, 900, 1010, 1120, 1210):
        pts = wave(y0, 5, 60, y0)
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        c.stroke()
    # boardwalk planks: the left loop channel and the harpoon lane
    for (x0, x1, y0, y1) in ((70, 160, 880, 1240), (16, 64, 560, 1180)):
        c.set_source_rgba(*rgb(WOOD)); c.rectangle(x0, y0, x1 - x0, y1 - y0); c.fill()
        c.set_source_rgba(*rgb(INK, 0.55)); c.set_line_width(1.6)
        for y in range(int(y0), int(y1), 14):
            c.move_to(x0, y); c.line_to(x1, y); c.stroke()
    # a striped beach towel in the open sand between the slings (art only)
    c.save(); c.translate(284, 330); c.rotate(math.radians(-8))
    for i, col in enumerate((CORAL, CREAM, CORAL, CREAM, CORAL, CREAM, CORAL)):
        c.set_source_rgba(*rgb(col)); c.rectangle(-70 + i * 20, -26, 20, 52); c.fill()
    c.set_source_rgba(*rgb(INK)); c.set_line_width(2); c.rectangle(-70, -26, 140, 52); c.stroke()
    c.restore()
    # M7 v5: the rowboat around the boat housing (x 305-395, y 1000-1170; the captive slot is drawn by the game)
    c.move_to(300, 996)
    c.curve_to(298, 1080, 306, 1150, 350, 1196)
    c.curve_to(394, 1150, 402, 1080, 400, 996)
    c.close_path()
    c.set_source_rgba(*rgb(CREAM)); c.fill_preserve()
    c.set_source_rgba(*rgb(INK)); c.set_line_width(3); c.stroke()
    c.save()
    c.move_to(300, 996); c.curve_to(298, 1080, 306, 1150, 350, 1196); c.curve_to(394, 1150, 402, 1080, 400, 996); c.close_path(); c.clip()
    c.set_source_rgba(*rgb(CORAL))
    c.rectangle(290, 1000, 120, 10); c.fill()
    c.move_to(290, 1150); c.line_to(410, 1150); c.line_to(410, 1162); c.line_to(290, 1162); c.fill()
    c.restore()
    for y in (1070, 1115):                      # thwarts (seats)
        c.set_source_rgba(*rgb(WOOD)); c.rectangle(312, y, 76, 12); c.fill_preserve()
        c.set_source_rgba(*rgb(INK)); c.set_line_width(1.6); c.stroke()

    # M7 v6: lifeguard towers painted on the shark targets' backings (ChompTableLayout.sharkBacks — keep in step)
    for back in SHARK_BACKS:
        c.save(); poly(back); c.clip()
        xs = [p[0] for p in back]
        x = min(xs) - 10
        k = 0
        while x < max(xs) + 10:
            c.set_source_rgba(*rgb(CORAL if k % 2 == 0 else CREAM)); c.rectangle(x, 800, 5, 200); c.fill()
            x += 5; k += 1
        c.restore()
        poly(back); c.set_source_rgba(*rgb(INK)); c.set_line_width(1.6); c.stroke()
        top = max(back, key=lambda p: p[1])
        c.set_source_rgba(*rgb(INK)); c.set_line_width(1.4)
        c.move_to(top[0], top[1]); c.line_to(top[0], top[1] + 14); c.stroke()
        c.set_source_rgba(*rgb(SUN)); c.move_to(top[0], top[1] + 14); c.line_to(top[0] + 9, top[1] + 11); c.line_to(top[0], top[1] + 8)
        c.close_path(); c.fill()

    # M7 v3: the shot-lamp inserts (mirror of ChompTableLayout.shotLampSpots; tourist dots as in addShotLamps)
    for name, (x, y) in SHOT_LAMPS.items():
        c.set_source_rgba(*rgb(CREAM)); c.arc(x + 1, y, 15, 0, 2 * math.pi); c.fill_preserve()
        c.set_source_rgba(*rgb(INK)); c.set_line_width(2); c.stroke()
        if name in BEACH_SHOTS:
            c.set_source_rgba(*rgb(CREAM))
            c.new_sub_path(); c.arc(x - 11, y - 20, 8, math.pi / 2, 3 * math.pi / 2); c.arc(x + 11, y - 20, 8, -math.pi / 2, math.pi / 2)
            c.close_path(); c.fill_preserve()
            c.set_source_rgba(*rgb(INK)); c.set_line_width(1.6); c.stroke()
    c.restore()

    # the playfield's frame
    c.set_source_rgba(*rgb(INK)); c.set_line_width(4)
    c.rectangle(L.leftWallX, 40, 598 - L.leftWallX, L.topEdgeY - 40); c.stroke()
    # top edge of the real playfield (y 1305) and the billboard above it
    c.set_source_rgba(*rgb(INK)); c.set_line_width(3)
    c.move_to(L.leftWallX, L.topEdgeY); c.line_to(598, L.topEdgeY); c.stroke()
    c.set_source_rgba(*rgb(FOAM)); c.rectangle(170, 1312, 260, 42); c.fill()
    c.set_source_rgba(*rgb(INK)); c.set_line_width(3); c.rectangle(170, 1312, 260, 42); c.stroke()

    surf.flush()
    img = Image.frombuffer("RGBA", (surf.get_width(), surf.get_height()), surf.get_data(), "raw", "BGRA", 0, 1).convert("RGB")
    d = ImageDraw.Draw(img)
    disp = lambda px: ImageFont.truetype(f"{fonts}/Shrikhand-Regular.ttf", int(px * S))
    def text_font(px):
        f = ImageFont.truetype(f"{fonts}/Nunito.ttf", int(px * S))
        try:
            f.set_variation_by_name("Black")
        except Exception:
            pass
        return f

    def wy(y):
        return (H - y) * S

    d.text((300 * S, wy(1333)), "BEACH OPEN!", font=disp(26), fill=CORAL, anchor="mm")
    f = disp(46)
    d.text((300 * S + 3 * S, wy(46) + 3 * S), "CHOMP!", font=f, fill=INK, anchor="mm")
    d.text((300 * S, wy(46)), "CHOMP!", font=f, fill=CORAL, anchor="mm")
    d.text((300 * S, wy(14)), "PINBALL LAB · TABLE 07", font=text_font(10), fill=DEEP, anchor="mm")
    # M7 v8: the two shacks' signs on the floor behind the ramps (between the wave ramp's arch and the top arch)
    def sign(x, y, w, h, fill):
        d.rounded_rectangle(((x - w / 2) * S, wy(y + h / 2), (x + w / 2) * S, wy(y - h / 2)), radius=4 * S, fill=fill,
                            outline=INK, width=int(2 * S))
    # Snack Shack: a cream sign with a striped awning edge
    sign(312, 1249, 150, 24, CREAM)
    for i in range(10):
        x0 = 237 + i * 15
        d.rectangle((x0 * S, wy(1261), (x0 + 15) * S, wy(1257)), fill=CORAL if i % 2 == 0 else SUN)
    d.text((312 * S + 1.5 * S, wy(1247) + 1.5 * S), "SNACK SHACK", font=disp(14), fill=INK, anchor="mm")
    d.text((312 * S, wy(1247)), "SNACK SHACK", font=disp(14), fill=CORAL, anchor="mm")
    # Salty's Bait, Tackle & Therapy: inside the right ramp's hook
    sign(484, 1245, 72, 30, SHALLOW)
    d.text((484 * S, wy(1252)), "SALTY'S", font=disp(11), fill=INK, anchor="mm")
    d.text((484 * S, wy(1241)), "BAIT \u00b7 TACKLE", font=text_font(7), fill=INK, anchor="mm")
    d.text((484 * S, wy(1234)), "& THERAPY", font=text_font(7), fill=INK, anchor="mm")
    img.save(out, optimize=True)
    print(out, img.size)


if __name__ == "__main__":
    main()
