"""Table X: the How to Play pictures and the two card pictures, from Simulator captures of the table's own poses.
  python3 tools/tx_howto.py <captures dir> <out dir>
Captures: <pose>.jpg taken with `-tableX pose -txPose <pose> -txClean 1` on an iPhone 17 Pro Max (1320 x 2868)."""
import sys, math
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
    im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).save(f'{OUT}/tx_howto_{n}.jpg', quality=84)
R_, L_ = (330, 196), (238, 196)
im = load('take'); path(im, [R_, (243, 690)]); save(im, 'take', (6, 480, 599, 900))
im = load('start')
for n, p, c in ((1, (47, 700), 4), (2, (150, 640), 1), (3, (216, 730), 0), (4, (297, 760), 6), (5, (369, 790), 5), (6, (439, 690), 3), (7, (521, 700), 2)):
    number(im, p, n, [(255, 133, 71), (255, 194, 92), (255, 128, 158), (184, 148, 255), (255, 224, 102), (115, 237, 204), (219, 235, 255)][c], 40)
save(im, 'map', (6, 100, 599, 1200), 800)
im = load('cello'); ring(im, (190, 236), 42); save(im, 'cello', (6, 60, 599, 480))
im = load('jam'); path(im, [L_, (428, 670)], 1); save(im, 'jam', (6, 480, 599, 930))
im = load('roof'); [ring(im, (x, 1112), 22) for x in (231, 284, 337)]; save(im, 'roof', (6, 880, 599, 1200))
im = load('blackout'); path(im, [L_, (428, 660)]); save(im, 'blackout', (6, 440, 599, 900))
im = load('knock'); path(im, [R_, (299, 752)]); save(im, 'knock', (6, 560, 599, 930))
im = load('sunrise'); save(im, 'sunrise', (6, 480, 599, 1290))
# the home screen: a door, and then what was behind it
im = load('jam').crop((60, 560, 1260, 560 + 2143)); im.resize((420, 750), Image.LANCZOS).save(f'{OUT}/tx_thumb.jpg', quality=88)
x0, y0 = px((224, 452)); x1, y1 = px((344, 238)); d = load('start').crop((int(x0), int(y0), int(x1), int(y1))); h = d.height * 420 // d.width
d = d.resize((420, 750), Image.LANCZOS); d.save(f'{OUT}/tx_thumb_closed.jpg', quality=88)
