"""Table Y: the How to Play pictures and the two card pictures, from Simulator captures of the table's own poses.
  python3 tools/ty_howto.py <captures dir> <out dir>
Captures: <pose>.jpg taken with `-tableY pose -tyPose <pose> -tyClean 1` on an iPhone 17 Pro Max (1320 x 2868)."""
import sys, math, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
SRC, OUT = sys.argv[1], sys.argv[2]
W, H = 1320, 2868
S = 593 / 440 / 3; X0 = 302.5 - 220 * 3 * S; Y0 = 46.                       # the scene's camera
def px(p): return ((p[0] - X0) / S, H - (p[1] - Y0) / S)
GOLD = (255, 214, 120)
FONT = '/System/Library/Fonts/Supplemental/AmericanTypewriter.ttc'
INDEX = next((i for i in range(8) if 'Bold' in ImageFont.truetype(FONT, 20, index=i).getname()[1]), 0)
def load(n): return Image.open(f'{SRC}/{n}.jpg').convert('RGB')
def path(im, pts, step=None):
    """A dashed line of light along the ball's way, with an arrow head and a step number."""
    q = [px(p) for p in pts]; glow = Image.new('L', im.size); core = Image.new('L', im.size)
    for lay, w in ((glow, 26), (core, 11)):
        d = ImageDraw.Draw(lay); run = 0
        for a, b in zip(q, q[1:]):
            L = math.dist(a, b); n = max(1, int(L / 4))
            for i in range(n):
                if (run + i * 4) % 62 < 38:
                    x, y = a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n; d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=255)
            run += L
        a, b = q[-2], q[-1]; t = math.atan2(b[1] - a[1], b[0] - a[0]); r = w * 2.6 + 14
        d.polygon([(b[0] + r * math.cos(t + k), b[1] + r * math.sin(t + k)) for k in (0, 2.5, -2.5)], fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(12)).point(lambda v: v * .6)
    im.paste(GOLD, (0, 0), glow); im.paste((255, 236, 180), (0, 0), core)
    if step: number(im, pts[0], step)
def number(im, p, n, col=GOLD, r=44):
    d = ImageDraw.Draw(im); x, y = px(p); f = ImageFont.truetype(FONT, int(r * 1.25), index=INDEX)
    d.ellipse((x - r, y - r, x + r, y + r), fill=col, outline=(30, 26, 34), width=6); d.text((x, y - 2), str(n), font=f, fill=(30, 26, 34), anchor='mm')
def ring(im, p, r):
    x, y = px(p); g = Image.new('L', im.size); d = ImageDraw.Draw(g); R = r / S
    d.ellipse((x - R, y - R, x + R, y + R), outline=255, width=13); im.paste(GOLD, (0, 0), g)
def save(im, n, box, w=900):
    (x0, y1), (x1, y0) = px((box[0], box[3])), px((box[2], box[1])); im = im.crop((int(max(0, x0)), int(max(0, y1)), int(min(W, x1)), int(min(H, y0))))
    im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).save(f'{OUT}/ty_howto_{n}.jpg', quality=84)
R_, L_ = (330, 196), (238, 196)
im = load('crew'); save(im, 'crew', (6, 330, 599, 1120))
im = load('first')
for n, p in ((1, (47, 706)), (2, (147, 700)), (3, (223, 790)), (4, (284, 700)), (5, (345, 790)), (6, (421, 700)), (7, (522, 706))): number(im, p, n, GOLD, 40)
save(im, 'map', (6, 100, 599, 1200), 800)
im = load('vault'); path(im, [R_, (287, 782)]); save(im, 'vault', (6, 440, 599, 930))
im = load('lock'); path(im, [L_, (506, 690)]); ring(im, (490, 650), 34); save(im, 'lock', (6, 440, 599, 930))
im = load('watchman'); ring(im, (223, 745), 40); save(im, 'watchman', (6, 440, 599, 930))
im = load('gears'); [ring(im, (x, y + 5), 44) for x, y in ((166, 1000), (284, 980), (402, 1000))]; save(im, 'gears', (6, 760, 599, 1190))
im = load('window'); path(im, [L_, (342, 775)]); save(im, 'window', (6, 440, 599, 930))
im = load('thirteen'); save(im, 'thirteen', (6, 440, 599, 1190))
# the home screen: the clock in the floor, and then the whole museum
im = load('vault').crop((60, 520, 1260, 520 + 2143)); im.resize((420, 750), Image.LANCZOS).save(f'{OUT}/ty_thumb.jpg', quality=88)
# until it has been played: a door
a = os.path.join(os.path.dirname(os.path.abspath(OUT)), '')
bg = Image.open(a + 'ty_museum.png').convert('RGB').crop((1500, 1500, 1920, 2250)).filter(ImageFilter.GaussianBlur(9)).point(lambda v: v * .55)
door = Image.open(a + 'ty_door.png').convert('RGBA').resize((330, 330), Image.LANCZOS)
sh = Image.new('L', (420, 750)); sh.paste(door.getchannel('A'), (45, 222)); bg.paste((0, 0, 0), (0, 0), sh.filter(ImageFilter.GaussianBlur(16)).point(lambda v: v * .8)); bg.paste(door, (45, 210), door)
bg.save(f'{OUT}/ty_thumb_closed.jpg', quality=88)
