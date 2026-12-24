"""Kaiju Protocol: Claude Cut (Table 13) M2 v2: after kc_render_parts.py, fade each colour sprite's alpha to 0 over its
last 3 pt (18 px at 6 px/pt) on every side, so the soft baked shadows never stop in a hard line at the box's edge.
SpriteKit textures are premultiplied, so the colour is scaled with the alpha. Normal maps (_n) are left alone.
Usage: python3 kc_parts_feather.py dir"""
import sys, glob, os
import numpy as np
from PIL import Image

M = 18
for path in sorted(glob.glob(os.path.join(sys.argv[1], 'kc_*.png'))):
    if path.endswith('_n.png'): continue
    a = np.asarray(Image.open(path).convert('RGBA')).astype(np.float32)
    h, w = a.shape[:2]
    ry = np.minimum(np.arange(h), np.arange(h)[::-1]); rx = np.minimum(np.arange(w), np.arange(w)[::-1])
    ramp = np.minimum.outer(np.clip(ry / M, 0, 1), np.clip(rx / M, 0, 1))
    ramp = ramp * ramp * (3 - 2 * ramp)
    a[..., 3] *= ramp
    Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8)).save(path)
    print('feathered', os.path.basename(path), w, h)
