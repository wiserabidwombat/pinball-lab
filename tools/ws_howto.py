"""Window Seat: the How to Play pictures and the card picture, from the table's own poses.
  python3 tools/ws_howto.py <poses dir> <out dir>
Poses: <name>.jpg from tools/ws_mac (-tableWs pose), 1320 x 2868. Needs Pillow; run beside ws_layout.py, with ws_oswald.ttf in fonts/."""
import sys, math, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import ws_layout as L
SRC, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
W, H = 1320, 2868
FONT = os.environ.get('WS_FONT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'fonts/ws_oswald.ttf'))
def px(p): u, v = L.project(*p)[:2]; return (W / 2 + u * H, v * H)
GOLD = (255, 206, 110); INK = (24, 26, 34)
def load(n): return Image.open(f'{SRC}/{n}.jpg').convert('RGB').resize((W, H))
def path(im, pts):
    """A dashed line of light along the ball's way, with an arrow head."""
    q = [px(p) for p in pts]; glow = Image.new('L', im.size); core = Image.new('L', im.size)
    for lay, w in ((glow, 26), (core, 11)):
        d = ImageDraw.Draw(lay); run = 0
        for a, b in zip(q, q[1:]):
            n = max(1, int(math.dist(a, b) / 4))
            for i in range(n):
                if (run + i * 4) % 62 < 38: x, y = a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n; d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=255)
            run += math.dist(a, b)
        a, b = q[-2], q[-1]; t = math.atan2(b[1] - a[1], b[0] - a[0]); r = w * 2.6 + 14
        d.polygon([(b[0] + r * math.cos(t + k), b[1] + r * math.sin(t + k)) for k in (0, 2.5, -2.5)], fill=255)
    im.paste(GOLD, (0, 0), glow.filter(ImageFilter.BoxBlur(12)).point(lambda v: v * .6)); im.paste((255, 236, 180), (0, 0), core)
def number(im, p, n, r=42):
    d = ImageDraw.Draw(im); x, y = px(p); d.ellipse((x - r, y - r, x + r, y + r), fill=GOLD, outline=INK, width=6); d.text((x, y), str(n), font=ImageFont.truetype(FONT, int(r * 1.2)), fill=INK, anchor='mm')
def ring(im, p, rx, ry=None):
    x, y = px(p); g = Image.new('L', im.size); ImageDraw.Draw(g).ellipse((x - rx, y - (ry or rx), x + rx, y + (ry or rx)), outline=255, width=13)
    im.paste(GOLD, (0, 0), g.filter(ImageFilter.BoxBlur(10)).point(lambda v: v * .7)); im.paste((255, 236, 180), (0, 0), g)
def save(im, n, y0, y1, w=900):
    im = im.crop((0, y0, W, y1)); im.resize((w, round(im.height * w / W)), Image.LANCZOS).save(f'{OUT}/ws_howto_{n}.jpg', quality=84)
R_, L_ = (330, 200), (238, 200); TOP, MID = 180, 1900
if __name__ == '__main__':
    im = load('watch'); path(im, [R_, (150, 660)]); save(im, 'watch', TOP, MID)
    im = load('watch')
    for n, p in enumerate(((47, 690), (147, 640), (223, 735), (284, 735), (345, 735), (421, 640), (522, 690)), 1): number(im, p, n)
    for i in range(6): x, y, z = L.facade(L.WINX[L.WINAT[i][0]], L.WINT[L.WINAT[i][1]] + 8, 6); number(im, (x - 48, y, z), i + 1 if i < 3 else i + 2, 32)
    save(im, 'map', TOP, 2480)
    im = load('blind'); x, y, z = L.facade(L.WINX[L.WINAT[1][0]], L.WINT[L.WINAT[1][1]] + 40, 6); ring(im, (x, y, z), 165, 120); path(im, [L_, (345, 760)]); save(im, 'blind', TOP, MID)
    im = load('hide'); ring(im, (82, 602, 10), 90, 135); save(im, 'hide', TOP + 750, MID + 350)
    im = load('call'); path(im, [L_, (284, 770)]); save(im, 'call', TOP, MID)
    im = load('name'); path(im, [L_, (418, 660)]); save(im, 'name', TOP, MID)
    save(load('arrest'), 'arrest', TOP, 2830)
    im = load('visitor'); path(im, [L_, (345, 735)]); save(im, 'visitor', TOP, 2830)
    save(load('storm'), 'storm', TOP, MID)
    im = load('lanes'); ring(im, (284, 1080, 10), 190, 70); save(im, 'lanes', TOP + 560, MID)
    save(load('block'), 'block', TOP, 2830)
    im = load('watch').crop((60, 150, 1260, 150 + 2143)); im.resize((420, 750), Image.LANCZOS).save(f'{OUT}/ws_thumb.jpg', quality=88)
