"""Table 13 M3 v2: each lit insert's pre-blurred bloom halo, drawn additively (tinted) by the game round the insert, so
its light bleeds onto the paint (no SKEffectNode). From the _on sprite's alpha: a tight bright core glow plus a wide
soft one, white, the brightness in the alpha. 3 px/pt, padded 22 pt each side.
Usage: python3 tools/kc_insert_halos.py in_dir out_dir"""
import sys, os
from PIL import Image, ImageFilter, ImageChops
src, out = sys.argv[1], sys.argv[2]
PX_IN, PX_OUT, PAD = 6, 3, 22
for name in ('kc_insert_arrow', 'kc_insert_round'):
    a = Image.open(os.path.join(src, name + '_on.png')).getchannel('A')
    w, h = a.size
    a = a.resize((w * PX_OUT // PX_IN, h * PX_OUT // PX_IN), Image.LANCZOS)
    p = PAD * PX_OUT
    canvas = Image.new('L', (a.width + 2 * p, a.height + 2 * p), 0)
    canvas.paste(a, (p, p))
    core = canvas.filter(ImageFilter.GaussianBlur(3 * PX_OUT)).point(lambda v: int(v * 0.85))
    wide = canvas.filter(ImageFilter.GaussianBlur(9 * PX_OUT)).point(lambda v: min(255, int(v * 1.25)))
    halo = ImageChops.add(core, wide)
    img = Image.new('RGBA', canvas.size, (255, 255, 255, 0)); img.putalpha(halo)
    img.save(os.path.join(out, name + '_halo.png'))
    print(name, img.size)
