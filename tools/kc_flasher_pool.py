"""Table 13 M3 v4: the flasher's light pool from Blender's raw render (tools/kc_render_flashers.py): brightness → alpha,
1 at the centre, the light's own falloff outward, eased to 0 over the sprite's last 15 % so it never ends in an edge.
White; the game tints it and draws it additively. Usage: python3 tools/kc_flasher_pool.py in_dir out_dir"""
import sys, os, math
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
im = Image.open(os.path.join(src, 'kc_flasher_pool_raw.png'))     # 16-bit grey, linear
w, h = im.size
px = im.load()
def lum(x, y):
    v = px[x, y]
    return (v[0] + v[1] + v[2]) / 3 if isinstance(v, tuple) else v
peak = max(lum(w // 2 + dx, h // 2 + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
a = Image.new('L', (w, h))
ap = a.load()
for y in range(h):
    for x in range(w):
        r = math.hypot(x + 0.5 - w / 2, y + 0.5 - h / 2) / (w / 2)
        edge = 1.0 if r < 0.85 else max(0.0, 1 - (r - 0.85) / 0.15)
        edge = edge * edge * (3 - 2 * edge)
        ap[x, y] = int(max(0, min(1, lum(x, y) / peak)) ** 0.85 * edge * 255)
img = Image.new('RGBA', (w, h), (255, 255, 255, 0)); img.putalpha(a)
img.save(os.path.join(out, 'kc_flasher_pool.png'))
print('pool', w, h, 'peak', peak, 'at r 0.5:', ap[int(w * 0.75), h // 2], 'r 0.25:', ap[int(w * 0.625), h // 2])
