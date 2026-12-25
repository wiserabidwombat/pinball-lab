"""Neon Labyrinth design sketches, round 3 (no Swift): WORD room, TOLL gate, DATA STREAM junction.
Usage: python3 nl_render_rooms_r3.py out.png   (run from tools/)"""
import math, sys
from PIL import Image, ImageDraw, ImageFont
import nl_kit as K, nl_render_neon as R
src = open("nl_render_rooms_r1.py").read().split("def vault(")[0]
g = {}; exec(compile(src, "r1", "exec"), g); kit = g["kit"]

def dashed(n, a, b, col=R.WHITE, k=10):
    for i in range(k):
        t0, t1 = i / k, (i + 0.5) / k
        n.line([(a[0]+(b[0]-a[0])*t0, a[1]+(b[1]-a[1])*t0), (a[0]+(b[0]-a[0])*t1, a[1]+(b[1]-a[1])*t1)], col, 0.6, core=1.4, halo=4)

def word(n):
    kit(n, lit=None)
    # four rollover lanes under the top portal spelling H-A-C-K; 3 lit
    xs = [195, 265, 335, 405]
    for i in range(5):
        x = 160 + i * 70
        n.line([(x, 820), (x, 900)], R.CYAN, 0.9)
        n.circle((x, 900), 5, R.CYAN, 0.9, core=1.2, halo=5)
    for i, (x, ch) in enumerate(zip(xs, "HACK")):
        lit = i != 2
        n.circle((x, 860), 16, R.MAGENTA if lit else R.CYAN, 1.0 if lit else 0.35, core=2, halo=10 if lit else 4, fill=0.35 if lit else None)
        n.text((x, 860), ch, 15, R.WHITE if lit else R.CYAN, 0.95 if lit else 0.5)
    n.text((300, 790), "FLIPPERS SHIFT THE LIT LETTERS", 9, R.CYAN, 0.6)
    dashed(n, (243, 214), (330, 815))
    n.text((300, 600), "WORD", 15, R.MAGENTA, 0.9)
    n.text((300, 470), "SPELL H-A-C-K IN THE LANES", 9, R.MAGENTA, 0.6)

def toll(n):
    kit(n, lit=None)
    # the toll booth: a scoop behind a gate at the centre, price shown over it
    C = (300, 760)
    n.line([(255, 700), (255, 790), (345, 790), (345, 700)], R.CYAN, 1.0)
    n.circle((300, 760), 18, R.MAGENTA, 1.0, core=2.5, halo=12, fill=0.3)
    n.line([(255, 700), (345, 700)], R.ORANGE, 1.0, core=3, halo=10)
    n.text((300, 830), "TOLL: 3 TOKENS", 13, R.ORANGE, 0.9)
    for i in range(5):                                   # tokens carried: one per sector breached
        n.circle((240 + i * 30, 880), 9, R.MAGENTA if i < 4 else R.CYAN, 0.9 if i < 4 else 0.3, core=1.4, halo=6, fill=0.5 if i < 4 else None)
    n.text((300, 910), "YOU HAVE 4", 9, R.MAGENTA, 0.6)
    # side targets that earn a token when you're short
    for x in (120, 480):
        n.line([(x - 22, 660), (x + 22, 680)] if x < 300 else [(x - 22, 680), (x + 22, 660)], R.WHITE, 1.0, core=3, halo=10)
    n.text((120, 630), "+1", 11, R.CYAN, 0.7); n.text((480, 630), "+1", 11, R.CYAN, 0.7)
    dashed(n, (243, 214), (300, 700))
    n.text((300, 600), "TOLL GATE", 15, R.ORANGE, 0.9)
    n.text((300, 470), "PAY TO PASS · OR EARN IT HERE", 9, R.ORANGE, 0.6)

def stream(n):
    kit(n, lit="right")
    # a data stream band across the upper table flowing toward the lit side exit
    for y in (800, 870):
        n.line([(40, y), (560, y)], R.CYAN, 0.7)
    for i in range(7):
        x = 90 + i * 70
        n.text((x, 835), "►", 16, R.MAGENTA, 0.35 + 0.09 * i)
    n.circle((230, 835), 15, R.WHITE, 1.0, core=2, halo=8, fill=0.6)
    # flow-switch targets either side of the centre
    for x, s in ((200, "◄"), (400, "►")):
        n.line([(x - 24, 680), (x + 24, 680)], R.WHITE, 1.0, core=3, halo=10)
        n.text((x, 655), s, 13, R.MAGENTA if s == "►" else R.CYAN, 0.8)
    # a ramp up into the stream
    R.rails(n, [(300, 560), (300, 790)], 26, R.CYAN, 0.9)
    dashed(n, (243, 214), (300, 560))
    n.text((300, 600), "DATA STREAM", 15, R.CYAN, 0.9)
    n.text((300, 470), "AIM THE FLOW · RAMP RIDES IT OUT", 9, R.CYAN, 0.6)

def panel(fn):
    n = R.Neon(); fn(n); return n.image()
caps = ["1  WORD (lanes)", "2  TOLL GATE (spend tokens)", "3  DATA STREAM (junction)"]
imgs = [panel(f) for f in (word, toll, stream)]
w, h = imgs[0].size; cap = 60
out = Image.new("RGB", (w * 3 + 40, h + cap), (0, 0, 4)); d = ImageDraw.Draw(out)
fnt = ImageFont.truetype(R.FONT, 30)
for i, im in enumerate(imgs):
    out.paste(im, (i * (w + 20), cap)); d.text((i * (w + 20) + 14, 14), caps[i], font=fnt, fill=(200, 240, 255))
out = out.resize((out.width // 2, out.height // 2), Image.LANCZOS)
out.save(sys.argv[1]); print(out.size)
