#!/usr/bin/env python3
"""CHOMP! M8 v1: Kevin peeking up through the rowboat (the bash toy's sprite), flat postcard style, drawn from code.

    python3 tools/chomp_art_kevin.py <out.png> [scale]

76 x 92 pt at `scale` px/pt (default 3), transparent. Front view: Kevin's grey head, cream belly, huge grin with one
chipped tooth, sunglasses pushed up on his head, the gold "#1 SHARK" fin sticker on the top fin. Ours, no film shapes.
"""
import math
import sys

import cairo

W, H = 76, 92
INK = (0x22 / 255, 0x34 / 255, 0x4A / 255)
KEVIN = (0x8F / 255, 0xA7 / 255, 0xB8 / 255)
KEVIN_DARK = (0x6E / 255, 0x87 / 255, 0x9A / 255)
CREAM = (0xFB / 255, 0xF3 / 255, 0xE1 / 255)
CORAL = (0xE8 / 255, 0x64 / 255, 0x4B / 255)
SUN = (0xF6 / 255, 0xB9 / 255, 0x3B / 255)
GUM = (0xF2 / 255, 0x8F / 255, 0xA6 / 255)


def main():
    out = sys.argv[1]
    S = float(sys.argv[2]) if len(sys.argv) > 2 else 3.0
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(W * S), int(H * S))
    c = cairo.Context(surf)
    c.scale(S, S)                      # y down here; the sprite is upright
    c.set_line_join(cairo.LINE_JOIN_ROUND)

    def fill_stroke(col, lw=2.2):
        c.set_source_rgb(*col); c.fill_preserve()
        c.set_source_rgb(*INK); c.set_line_width(lw); c.stroke()

    # top fin with the sticker
    c.move_to(30, 22); c.curve_to(32, 10, 40, 3, 48, 2); c.curve_to(46, 10, 46, 17, 47, 22); c.close_path()
    fill_stroke(KEVIN)
    c.arc(41, 14, 3.2, 0, 2 * math.pi); fill_stroke(SUN, 1.0)
    # head: a big rounded dome down to the waterline
    c.move_to(6, 92); c.curve_to(2, 52, 14, 18, 38, 18); c.curve_to(62, 18, 74, 52, 70, 92); c.close_path()
    fill_stroke(KEVIN)
    # belly
    c.move_to(14, 92); c.curve_to(14, 72, 24, 62, 38, 62); c.curve_to(52, 62, 62, 72, 62, 92); c.close_path()
    c.set_source_rgb(*CREAM); c.fill()
    # gills
    c.set_source_rgb(*KEVIN_DARK); c.set_line_width(1.6); c.set_line_cap(cairo.LINE_CAP_ROUND)
    for k in range(3):
        c.move_to(10 + k * 3.5, 60 + k * 2); c.curve_to(12 + k * 3.5, 64 + k * 2, 12 + k * 3.5, 68 + k * 2, 10 + k * 3.5, 72 + k * 2); c.stroke()
        c.move_to(66 - k * 3.5, 60 + k * 2); c.curve_to(64 - k * 3.5, 64 + k * 2, 64 - k * 3.5, 68 + k * 2, 66 - k * 3.5, 72 + k * 2); c.stroke()
    # the grin: a wide smile, gums and a row of teeth (one chipped)
    c.move_to(15, 52); c.curve_to(22, 72, 54, 72, 61, 52); c.curve_to(50, 58, 26, 58, 15, 52); c.close_path()
    fill_stroke(GUM, 1.8)
    for i in range(7):
        x = 20 + i * 6
        y = 55.2 + 0.9 * abs(i - 3) * -0.6
        c.move_to(x - 2.6, y); c.line_to(x + 2.6, y)
        tip = y + (2.0 if i == 4 else 5.0)          # the chipped one
        c.line_to(x, tip); c.close_path()
        c.set_source_rgb(*CREAM); c.fill_preserve()
        c.set_source_rgb(*INK); c.set_line_width(0.9); c.stroke()
    # eyes: friendly, looking at the player, with a sparkle
    for ex in (27, 49):
        c.arc(ex, 40, 5.0, 0, 2 * math.pi); fill_stroke(CREAM, 1.6)
        c.arc(ex + 0.8, 41, 2.6, 0, 2 * math.pi); c.set_source_rgb(*INK); c.fill()
        c.arc(ex + 1.8, 39.8, 0.9, 0, 2 * math.pi); c.set_source_rgb(1, 1, 1); c.fill()
    # sunglasses pushed up on his head
    for gx in (26, 50):
        c.save(); c.translate(gx, 27); c.scale(1.0, 0.7)
        c.arc(0, 0, 7, 0, 2 * math.pi); c.restore()
        fill_stroke(CORAL, 1.8)
    c.move_to(33, 27); c.line_to(43, 27); c.set_source_rgb(*INK); c.set_line_width(2); c.stroke()
    surf.write_to_png(out)
    print(out, surf.get_width(), surf.get_height())


if __name__ == "__main__":
    main()
