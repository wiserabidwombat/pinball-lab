"""Neon Labyrinth M7 r1: draws generated mazes (tools/nl_maze_gen.py) by seed. python3 tools/nl_render_mazes_r1.py 1 2 3"""
import sys
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, __import__('os').path.dirname(__file__))
import nl_maze_gen as G
LEFT, TOP, RIGHT = 0, 1, 2
seeds = [int(s) for s in sys.argv[1:]] or [1, 2, 3, 4, 5, 6]
cw, ch, gap, pad = 120, 160, 26, 40
W = H = 3
mw = W * cw + (W - 1) * gap; mh = H * ch + (H - 1) * gap
cols = 3
img = Image.new('RGB', (cols * (mw + 2 * pad), ((len(seeds) + cols - 1) // cols) * (mh + 2 * pad + 40)), (4, 4, 12))
d = ImageDraw.Draw(img)
try:
    f = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 18)
    fs = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 14)
except Exception:
    f = fs = ImageFont.load_default()
CY, OR, MG, WH = (0, 230, 255), (255, 140, 0), (255, 0, 200), (240, 240, 255)
name = {'V': 'VAULT', 'S': 'SWITCH', 'C': 'CORE'}
for k, s in enumerate(seeds):
    m = G.generate(s, W, H)
    ox = (k % cols) * (mw + 2 * pad) + pad
    oy = (k // cols) * (mh + 2 * pad + 40) + pad + 30
    d.text((ox, oy - 30), f"seed {s} · route {len(m['route'])} cells", fill=WH, font=f)
    def box(c):
        col, row = c % W, c // W
        x = ox + col * (cw + gap); y = oy + (H - 1 - row) * (ch + gap)
        return x, y
    for c in range(W * H):
        x, y = box(c)
        r = m['rooms'][c]
        onr = c in m['route']
        fill = (40, 0, 40) if r == 'C' else ((0, 30, 40) if onr else (20, 20, 28))
        d.rectangle([x, y, x + cw, y + ch], fill=fill, outline=(60, 60, 80))
        o = m['opens'][c]
        wall = 7
        # walls: left/right/top sides not open are orange; bottom is the drain (dashed)
        if LEFT not in o: d.line([x, y, x, y + ch], fill=OR, width=wall)
        if RIGHT not in o: d.line([x + cw, y, x + cw, y + ch], fill=OR, width=wall)
        if TOP not in o: d.line([x, y, x + cw, y], fill=OR, width=wall)
        col = MG if r == 'C' else (CY if r == 'S' else (120, 255, 120))
        d.text((x + 10, y + 10), name[r], fill=col, font=f)
        cn = "ABCD"[c % W] + str(c // W + 1)
        d.text((x + 10, y + ch - 24), cn, fill=(150, 150, 170), font=fs)
        if c == 0: d.text((x + cw - 50, y + ch - 24), 'START', fill=WH, font=fs)
        if not onr and r != 'C': d.text((x + 10, y + 36), 'dead end', fill=(255, 140, 0), font=fs)
    # passages between cells
    for c in range(W * H):
        x, y = box(c)
        if RIGHT in m['opens'][c]:
            d.rectangle([x + cw, y + ch / 2 - 18, x + cw + gap, y + ch / 2 + 18], fill=(0, 90, 110))
        if TOP in m['opens'][c]:
            d.rectangle([x + cw / 2 - 18, y - gap, x + cw / 2 + 18, y], fill=(0, 90, 110))
    # route line
    pts = []
    for c in m['route']:
        x, y = box(c); pts.append((x + cw / 2, y + ch / 2 + 15))
    d.line(pts, fill=CY, width=4)
    for p in pts: d.ellipse([p[0] - 6, p[1] - 6, p[0] + 6, p[1] + 6], fill=CY)
img.save('nl_mazes_r1.png')
print(img.size)
