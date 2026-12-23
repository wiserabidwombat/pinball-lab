"""Table X: the building, in Blender (Cycles). World points / 100 = Blender units; the wall is the XY plane, +Z comes out of it.
Everything is sheared by the table's oblique (y += z * 0.25), so raised parts lean up the screen like the ball does.
  blender -b -P tools/tx_render_house.py -- <out dir> <px per pt> <samples> <passes: night,dawn,front,over,light0..light6,parts>"""
import bpy, sys, os, math, random
import mathutils
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tx_layout as L
args = sys.argv[sys.argv.index('--') + 1:]
OUT, PX, SAMPLES, PASSES = args[0], float(args[1]), int(args[2]), args[3].split(',')
os.makedirs(OUT, exist_ok=True)
S = .01; OB = .25
random.seed(5)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
COL = {}
def coll(n):
    if n not in COL:
        c = bpy.data.collections.new(n); sc.collection.children.link(c); COL[n] = c
    return COL[n]
cur = 'house'

# ---------- materials
def mat(name, color, rough=.7, metal=0., bump=0., scale=30., var=.0, emit=None, spec=.4):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links
    b = n['Principled BSDF']; b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    b.inputs['Specular IOR Level'].default_value = spec
    if emit: b.inputs['Emission Color'].default_value = (*color, 1); b.inputs['Emission Strength'].default_value = emit
    b.inputs['Base Color'].default_value = (*color, 1)
    if var or bump:
        tc = n.new('ShaderNodeTexCoord'); no = n.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = scale; no.inputs['Detail'].default_value = 8
        l.new(tc.outputs['Object'], no.inputs['Vector'])
        if var:
            mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; r = n.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position = .35; r.color_ramp.elements[1].position = .65
            no2 = n.new('ShaderNodeTexNoise'); no2.inputs['Scale'].default_value = scale * .12; no2.inputs['Detail'].default_value = 6
            l.new(tc.outputs['Object'], no2.inputs['Vector']); l.new(no2.outputs['Fac'], r.inputs['Fac']); l.new(r.outputs['Color'], mx.inputs['Factor'])
            mx.inputs['A'].default_value = (*[c * (1 - var) for c in color], 1); mx.inputs['B'].default_value = (*[min(1, c * (1 + var)) for c in color], 1)
            l.new(mx.outputs['Result'], b.inputs['Base Color'])
            if emit: l.new(mx.outputs['Result'], b.inputs['Emission Color'])
        if bump:
            bp = n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = .02
            l.new(no.outputs['Fac'], bp.inputs['Height']); l.new(bp.outputs['Normal'], b.inputs['Normal'])
    return m
def bricks(name, c1, c2, mortar, w=.26, h=.088, gap=.012, bump=.6, rough=.85, sq=1., off=.5, sign=False, soot=.45):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links; b = n['Principled BSDF']
    b.inputs['Roughness'].default_value = rough; b.inputs['Specular IOR Level'].default_value = .25
    tc = n.new('ShaderNodeTexCoord')
    wob = n.new('ShaderNodeTexNoise'); wob.inputs['Scale'].default_value = 9; vm = n.new('ShaderNodeVectorMath'); vm.operation = 'MULTIPLY_ADD'
    vm.inputs[1].default_value = (.012, .008, 0); l.new(tc.outputs['Object'], wob.inputs['Vector']); l.new(wob.outputs['Color'], vm.inputs[0]); l.new(tc.outputs['Object'], vm.inputs[2])
    br = n.new('ShaderNodeTexBrick'); br.offset = off; br.inputs['Scale'].default_value = 1; br.inputs['Brick Width'].default_value = w; br.inputs['Row Height'].default_value = h
    br.inputs['Mortar Size'].default_value = gap; br.inputs['Mortar Smooth'].default_value = .4; br.inputs['Bias'].default_value = 0
    br.inputs['Color1'].default_value = (*c1, 1); br.inputs['Color2'].default_value = (*c2, 1); br.inputs['Mortar'].default_value = (*mortar, 1)
    l.new(vm.outputs[0], br.inputs['Vector'])
    big = n.new('ShaderNodeTexNoise'); big.inputs['Scale'].default_value = .55; big.inputs['Detail'].default_value = 7; big.inputs['Roughness'].default_value = .65
    l.new(tc.outputs['Object'], big.inputs['Vector'])
    rr = n.new('ShaderNodeValToRGB'); rr.color_ramp.elements[0].position = .32; rr.color_ramp.elements[1].position = .68
    rr.color_ramp.elements[0].color = (1 - soot, 1 - soot, 1 - soot * .9, 1); rr.color_ramp.elements[1].color = (1.12, 1.06, 1, 1)
    l.new(big.outputs['Fac'], rr.inputs['Fac'])
    mu = n.new('ShaderNodeMix'); mu.data_type = 'RGBA'; mu.blend_type = 'MULTIPLY'; mu.inputs['Factor'].default_value = 1
    l.new(br.outputs['Color'], mu.inputs['A']); l.new(rr.outputs['Color'], mu.inputs['B']); l.new(mu.outputs['Result'], b.inputs['Base Color'])
    fine = n.new('ShaderNodeTexNoise'); fine.inputs['Scale'].default_value = 45; fine.inputs['Detail'].default_value = 6; l.new(tc.outputs['Object'], fine.inputs['Vector'])
    ad = n.new('ShaderNodeMath'); ad.operation = 'MULTIPLY_ADD'; ad.inputs[1].default_value = -1.0; l.new(br.outputs['Fac'], ad.inputs[0])
    fm = n.new('ShaderNodeMath'); fm.operation = 'MULTIPLY'; fm.inputs[1].default_value = .55; l.new(fine.outputs['Fac'], fm.inputs[0]); l.new(fm.outputs[0], ad.inputs[2])
    bp = n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = .03; l.new(ad.outputs[0], bp.inputs['Height']); l.new(bp.outputs['Normal'], b.inputs['Normal'])
    return m
BRICK = bricks('brick', (.20, .070, .055), (.31, .115, .075), (.17, .145, .13))
BAY = bricks('bay', (.38, .19, .105), (.50, .27, .15), (.24, .19, .15), w=.24, h=.08)
FAR = bricks('far', (.085, .075, .10), (.12, .10, .125), (.06, .06, .08))
SLATE = bricks('slate', (.085, .115, .165), (.15, .185, .245), (.03, .04, .06), w=.19, h=.135, gap=.007, bump=.9, rough=.5, soot=.3)
STONEB = bricks('stoneblock', (.34, .31, .27), (.42, .385, .33), (.13, .12, .11), w=.56, h=.30, gap=.018, bump=.7, soot=.4)
STONE = mat('stone', (.52, .47, .39), .75, bump=.35, scale=40, var=.22)
COPPER = mat('copper', (.13, .40, .345), .5, .25, bump=.25, scale=25, var=.35)
COPPERB = mat('copperbright', (.75, .36, .16), .33, .9, bump=.1, scale=20, var=.3)
STEEL = mat('steel', (.56, .60, .66), .38, .8, bump=.12, scale=60, var=.2)
IRON = mat('iron', (.045, .05, .065), .45, .6, bump=.2, scale=50)
BRASS = mat('brass', (.80, .56, .22), .28, 1.)
WOOD = mat('wood', (.16, .075, .035), .5, bump=.3, scale=18, var=.4)
GREEN = mat('doorgreen', (.035, .13, .115), .35, bump=.08, scale=30, var=.15)
FRAME = mat('frame', (.62, .60, .53), .5, bump=.1, scale=40, var=.1)
RED = mat('canvasred', (.50, .055, .05), .8, bump=.3, scale=80, var=.15)
CREAM = mat('canvascream', (.68, .60, .46), .8, bump=.3, scale=80, var=.12)
DARK = mat('dark', (.008, .009, .014), .9)
GLASS = mat('glass', (.012, .02, .045), .12, 0, spec=.9)
LEAF = [mat(f'leaf{i}', c, .55, var=.2) for i, c in enumerate([(.035, .13, .04), (.06, .17, .045), (.025, .095, .05)])]
FLOWER = mat('flower', (.65, .06, .08), .6)
POT = mat('pot', (.48, .19, .09), .8, bump=.25, scale=35, var=.25)
LAMPG = mat('lampglass', (1, .70, .36), emit=9)
BULB = mat('bulb', (1, .74, .42), emit=5)
RUBBER = mat('rubber', (.55, .04, .04), .55)

# ---------- shapes
def add(me, name, m, bevel=0, seg=2):
    o = bpy.data.objects.new(name, me); coll(cur).objects.link(o)
    if m is not None: me.materials.append(m)
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel * S; b.segments = seg; b.limit_method = 'ANGLE'; b.angle_limit = math.radians(35)
        o.data.polygons.foreach_set('use_smooth', [False] * len(o.data.polygons))
    return o
def area(p): return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1])) / 2
def prism(poly, z0, z1, m, bevel=0, name='p'):
    poly = [tuple(p[:2]) for p in poly]
    if area(poly) < 0: poly = poly[::-1]
    n = len(poly)
    v = [(x * S, y * S, z0 * S) for x, y in poly] + [(x * S, y * S, z1 * S) for x, y in poly]
    f = [tuple(range(n, 2 * n)), tuple(range(n))[::-1]] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    me = bpy.data.meshes.new(name); me.from_pydata(v, [], f); me.update()
    return add(me, name, m, bevel)
def box(x0, y0, x1, y1, z0, z1, m, bevel=0): return prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, m, bevel)
def offset(pts, d):
    out = []
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]; b = pts[min(len(pts) - 1, i + 1)]
        n1 = None
        def nrm(u, v):
            l = math.hypot(v[0] - u[0], v[1] - u[1]) or 1; return (-(v[1] - u[1]) / l, (v[0] - u[0]) / l)
        if i == 0: n = nrm(p, b); k = 1
        elif i == len(pts) - 1: n = nrm(a, p); k = 1
        else:
            q, r = nrm(a, p), nrm(p, b); n = (q[0] + r[0], q[1] + r[1]); l = math.hypot(*n) or 1; n = (n[0] / l, n[1] / l); k = 1 / max(.45, n[0] * q[0] + n[1] * q[1])
        out.append((p[0] + n[0] * d * k, p[1] + n[1] * d * k))
    return out
def wall(pts, d0, d1, z0, z1, m, bevel=1.2):
    """A wall along a line, from d0 to d1 to its left."""
    a, b = offset(pts, d0), offset(pts, d1); n = len(pts)
    v = []
    for q, z in ((a, z0), (b, z0), (b, z1), (a, z1)): v += [(x * S, y * S, z * S) for x, y in q]
    f = []
    for i in range(n - 1):
        for k in range(4): j = (k + 1) % 4; f.append((k * n + i, j * n + i, j * n + i + 1, k * n + i + 1))
    f += [(0, 3 * n, 2 * n, n), (n - 1, 2 * n - 1, 3 * n - 1, 4 * n - 1)]
    me = bpy.data.meshes.new('wall'); me.from_pydata(v, [], f); me.update()
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    return add(me, 'wall', m, bevel)
def tube(pts3, r, m, res=5):
    c = bpy.data.curves.new('t', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = r * S; c.bevel_resolution = res; c.use_fill_caps = True
    s = c.splines.new('POLY'); s.points.add(len(pts3) - 1)
    for q, p in zip(s.points, pts3): q.co = (p[0] * S, p[1] * S, p[2] * S, 1)
    s.use_smooth = True
    o = bpy.data.objects.new('t', c); coll(cur).objects.link(o); c.materials.append(m); return o
def cyl(x, y, z0, z1, r, m, r2=None, n=28, bevel=.8):
    r2 = r if r2 is None else r2
    v = [((x + r * math.cos(2 * math.pi * i / n)) * S, (y + r * math.sin(2 * math.pi * i / n)) * S, z0 * S) for i in range(n)]
    v += [((x + r2 * math.cos(2 * math.pi * i / n)) * S, (y + r2 * math.sin(2 * math.pi * i / n)) * S, z1 * S) for i in range(n)]
    f = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    me = bpy.data.meshes.new('c'); me.from_pydata(v, [], f); me.update()
    return add(me, 'c', m, bevel)
def ball(x, y, z, r, m):
    import bmesh
    me = bpy.data.meshes.new('s'); bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=r * S); bm.to_mesh(me); bm.free()
    me.transform(Matrix.Translation((x * S, y * S, z * S))); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); return add(me, 's', m)
def text(t, x, y, z, size, m, depth=2, font=None, spacing=1.0):
    c = bpy.data.curves.new('x', 'FONT'); c.body = t; c.size = size * S; c.extrude = depth * S / 2; c.align_x = 'CENTER'; c.align_y = 'CENTER'; c.space_character = spacing
    if font and os.path.exists(font): c.font = bpy.data.fonts.load(font)
    c.bevel_depth = .15 * S
    o = bpy.data.objects.new('x', c); o.location = (x * S, y * S, z * S); coll(cur).objects.link(o); c.materials.append(m); return o
SERIF = '/System/Library/Fonts/Supplemental/Baskerville.ttc'
SLAB = '/System/Library/Fonts/Supplemental/Rockwell.ttc'

# ---------- the wall
CXX = L.CX
def ellipse(cx, cy, a, b, t0, t1, n): return L.ell(cx, cy, a, b, t0, t1, n)
gable = [(14, 960)] + ellipse(L.ARCH_CX, 960, L.ARCH_A + 6, L.ARCH_B + 6, 180, 0, 72) + [(599, 960)]
prism([(14, 845), (599, 845)] + gable[::-1], -20, -.4, SLATE)                       # the round slate gable
box(14, 235, 599, 850, -24, -.2, BRICK)                                              # brick floors
box(14, 30, 599, 240, -24, -.1, STONEB)                                              # the stone base
def punch(x0, y0, x1, y1, m=GLASS, deep=9):
    """A dark opening on the wall's surface: a recess painted as a thin inset (the wall itself isn't cut)."""
    box(x0, y0, x1, y1, -.2, .15, m)
# string courses
box(76, 484, 492, 491, 0, 2.6, STONE, .8); box(76, 474, 492, 482, 0, 1.6, STONE, .6)
box(73, 640, 495, 645, 0, 2, STONE, .7)
# ghost sign on the bricks
def ghostmat():
    m = bpy.data.materials.new('ghost'); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links
    b = n['Principled BSDF']; b.inputs['Base Color'].default_value = (.62, .55, .42, 1); b.inputs['Roughness'].default_value = .9
    tc = n.new('ShaderNodeTexCoord'); no = n.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = 7; no.inputs['Detail'].default_value = 9; no.inputs['Roughness'].default_value = .75
    r = n.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position = .40; r.color_ramp.elements[1].position = .66; r.color_ramp.elements[1].color = (.5, .5, .5, 1)
    l.new(tc.outputs['Object'], no.inputs['Vector']); l.new(no.outputs['Fac'], r.inputs['Fac']); l.new(r.outputs['Color'], b.inputs['Alpha']); return m
GHOST = ghostmat()
text('SLEEPWELL', 287, 690, .5, 38, GHOST, 0, SLAB, 1.05)
text('MATTRESSES', 287, 662, .5, 17, GHOST, 0, SLAB, 1.5)

# windows: opening, sash bars (front layer), sill, lintel
WIN = [(83, 505, 90, 108), (120, 752, 60, 88), (395, 505, 90, 108), (418, 768, 64, 92), (239, 505, 90, 108), (239, 1010, 90, 60), (262, 800, 68, 50)]
BLOCK = 26.
def window(i):
    global cur
    x, y, w, h = WIN[i]; z = BLOCK if i in (1, 3, 6) else 0
    low = z == 0                                                                       # the ball rolls over these: keep them flat
    cur = 'house'
    box(x, y, x + w, y + h, z - .1, z + .2, GLASS)
    t = 1.6 if low else 5
    box(x - 7, y + h, x + w + 7, y + h + (9 if i != 5 else 6), z, z + t, STONE, .8)                                   # lintel
    if i not in (5, 6): prism([(x + w / 2 - 6, y + h - 1), (x + w / 2 + 6, y + h - 1), (x + w / 2 + 8, y + h + 12), (x + w / 2 - 8, y + h + 12)], z, z + t + 1.2, STONE, .8)
    box(x - 9, y - 8, x + w + 9, y, z, z + (2.4 if low else 9), STONE, .8)                                              # sill
    cur = 'front'
    fz = z + (1.2 if low else 3.5)
    for a in ((x - 3, y, x + 2.5, y + h), (x + w - 2.5, y, x + w + 3, y + h), (x, y + h - 3, x + w, y + h + 2), (x, y - 1, x + w, y + 3)): box(*a, z, fz, FRAME, .5)
    if i != 6:
        box(x, y + h * .52 - 1.6, x + w, y + h * .52 + 1.6, z, fz + .4, FRAME, .5)
        box(x + w / 2 - 1.1, y + h * .52, x + w / 2 + 1.1, y + h, z, fz, FRAME, .4)
    if i in (0, 2, 4):                                                                 # window boxes with geraniums, low
        cur = 'front'
        for k in range(46):
            px = x + 6 + random.random() * (w - 12); py = y + 1 + random.random() * 9
            leaf(px, py, 1 + random.random() * 2, 3.2, random.choice(LEAF))
        for k in range(9): ball(x + 9 + random.random() * (w - 18), y + 5 + random.random() * 7, 3, 1.7, FLOWER)
    cur = 'house'
def leaf(x, y, z, r, m):
    a = random.random() * 6.28; pts = [(1, 0, 0), (.3, .55, .15), (-.7, .35, 0), (-1, 0, -.1), (-.7, -.35, 0), (.3, -.55, .15)]
    tx, ty = random.uniform(-.5, .5), random.uniform(-.5, .5)
    v = [((x + r * (p[0] * math.cos(a) - p[1] * math.sin(a))) * S, (y + r * (p[0] * math.sin(a) + p[1] * math.cos(a))) * S, (z + r * (p[2] + p[0] * tx + p[1] * ty)) * S) for p in pts]
    me = bpy.data.meshes.new('l'); me.from_pydata(v, [], [tuple(range(6))]); me.update(); return add(me, 'l', m)

# the two bays (solid blocks), with cornices along their roofs
BL = [(73, 735), L.rl0, L.rl1, L.rr1, L.rr0, (184, 744), (184, 760), (258, 782), (262, 784), (262, 792), (330, 792), (334, 796), (334, 852), (300, 862), (240, 882), (73, 930)]
BR = [(404, 868), (404, 700), (410, 692), (410, 740), (468, 740), (468, 692), (495, 735), (495, 925)]
prism(BL, 0, BLOCK, BAY, 1.0); prism(BR, 0, BLOCK, BAY, 1.0)
wall([(334, 852), (300, 862), (240, 882), (73, 930)], 0, 9, 0, BLOCK + 5, STONE, 1); wall([(334, 852), (300, 862), (240, 882), (73, 930)], 9, 13, 0, BLOCK + 2.5, STONE, .8)
wall([(495, 925), (404, 868)], 0, 9, 0, BLOCK + 5, STONE, 1); wall([(495, 925), (404, 868)], 9, 13, 0, BLOCK + 2.5, STONE, .8)
wall([(73, 735), L.rl0], -5, 0, 0, BLOCK + 2, STONE, .8)
wall([(410, 692), (404, 700)], 0, 5, 0, BLOCK + 2, STONE, .8) if False else None
wall([(468, 692), (495, 735)], 0, 5, 0, BLOCK + 2, STONE, .8)
# the dumbwaiter hatch
box(410, 692, 468, 742, .1, .5, DARK); wall([(410, 694), (410, 740), (468, 740), (468, 694)], 0, 4.5, 2, BLOCK + 3, WOOD, .8)
for k in (-1, 1): tube([(439 + k * 9, 742, 9), (439 + k * 9, 712, 9)], .8, BRASS, 2)
# where the cans stand
prism([(184, 744), (184, 760), (258, 782), (262, 776)], .1, .4, DARK)
# Gale's sill is his shutter's track
box(264, 788, 330, 792.5, 4, BLOCK - 2, STONE, 1)

# the outer wall: stone coping; sides are solid piers where the cabinet bulges in
o = L.outer; top = [p for p in o if p[1] >= 229 and p[0] < 593.5]
k0 = next(i for i, p in enumerate(o) if p == (20, 230)); arch = o[k0:-2] + [(593, 240)]
wall(arch, 0, 11, 0, 27, COPPER, 1.6); wall(arch, 11, 15, 0, 21, STONE, 1.0)
prism([(20, 515)] + [p for p in L.bulge(20, 1)] + [(20, 760)], 0, 26, STONEB, 1.6)
rb = L.bulge(548, -1)
prism([(548, 515)] + rb + [(548, 760)], 0, 26, STONEB, 1.6)
wall([(548, 930), (548, 60)], -3.5, 2.5, 0, 26, COPPER, 1.2)
# inner loops and guides
wall(L.leftOrbitInner, -9, 0, 0, 26, COPPER, 1.4) if False else wall(L.leftOrbitInner, 1, -8, 0, 30, COPPER, 1.4)
wall(L.rightOrbitInner, -1, 8, 0, 30, COPPER, 1.4)
for g, s in ((L.guideL, 1), (L.guideR, -1)): wall(g, 0, 7 * s, 0, 20, COPPER, 1.6)
for g, s in ((L.railL, 1), (L.railR, -1)): wall(g, 0, 6 * s, 0, 20, COPPER, 1.2)
for p in (L.guideL[0], L.guideR[0], L.railL[1], L.railR[1]): cyl(p[0], p[1], 0, 24, 6, BRASS)
for p in (L.leftOrbitInner[0], L.rightOrbitInner[0], L.leftOrbitInner[-1], L.rightOrbitInner[-1], (404, 700), (334, 852), (404, 868)): cyl(p[0], p[1], 0, 29, 5, BRASS)
for p in L.lanePosts: cyl(p[0], p[1], 0, 26, 5, BRASS); ball(p[0], p[1], 29, 5, BRASS)
# stone base either side of the drain
prism([(20, 230), (239, 100), (239, -10), (-6, -10), (-6, 238)], 0, 22, STONEB, 1.5)
prism([(548, 230), (329, 100), (329, -10), (620, -10), (620, 60), (548, 60)], 0, 22, STONEB, 1.5)
wall([(20, 230), (239, 100), (239, 20)], 0, -7, 0, 25, STONE, 1.2); wall([(548, 230), (329, 100), (329, 20)], 0, 7, 0, 25, STONE, 1.2)
box(236, -12, 332, 100, -10, -6, DARK)
for k in range(6): box(239, 24 + k * 11, 329, 28 + k * 11, -4, -1, IRON, .6)
def cellar(x, y):
    box(x, y, x + 52, y + 26, 21.8, 22.3, GLASS); box(x - 4, y + 26, x + 56, y + 32, 22, 26, STONE, .8); box(x - 4, y - 5, x + 56, y, 22, 26, STONE, .8)
    for i in range(5): tube([(x + 6 + i * 10, y, 25), (x + 6 + i * 10, y + 26, 25)], 1.1, IRON, 2)
cellar(58, 78); cellar(420, 78)

# the front door
dx0, dx1 = 252, 316
box(dx0 - 9, 262, dx1 + 9, 446, 0, 1.6, STONE, .8)
box(dx0, 262, dx1, 398, 1.4, 2, GREEN, .4)
for (a, b, c, d) in ((dx0 + 6, 272, 281, 318), (287, 272, dx1 - 6, 318), (dx0 + 6, 326, 281, 392), (287, 326, dx1 - 6, 392)): box(a, b, c, d, 1.8, 3, GREEN, .7)
box(283.2, 264, 284.8, 398, 1.9, 2.3, DARK)
prism([(dx0, 402)] + ellipse(284, 402, 32, 34, 180, 0, 20)[1:-1][::1] + [(dx1, 402)], 1.4, 2, mat('fan', (1, .62, .28), emit=1.1), 0)
for a in (30, 60, 90, 120, 150): tube([(284, 402, 2.4), (284 + 32 * math.cos(math.radians(a)), 402 + 34 * math.sin(math.radians(a)), 2.4)], .8, FRAME, 2)
wall(ellipse(284, 402, 32, 34, 180, 0, 24), 0, 5, 1, 3.4, STONE, .7); box(dx0 - 3, 398, dx1 + 3, 402.5, 1, 3.4, STONE, .6)
for s in (-1, 1): ball(284 + s * 5, 330, 3.4, 2, BRASS)
box(272, 318, 296, 324, 2.6, 3.2, BRASS, .4)
text('14', 284, 413, 3, 13, DARK, .5, SERIF)
for k in range(3): box(dx0 - 12 - k * 7, 252 - k * 9, dx1 + 12 + k * 7, 261 - k * 9, 0, 1.2 + (2 - k) * .5, STONE, .6)
box(206, 452, 362, 472, 0, 2.2, STONE, .7); text('THE NOCTURNE', 284, 462, 2.6, 14.5, IRON, .8, SERIF, 1.25)
# shop windows between door and awnings
for x0 in (200, 330):
    box(x0, 300, x0 + 38, 440, 0, 1.2, WOOD, .5); box(x0 + 4, 306, x0 + 34, 434, 1, 1.5, GLASS)
    for yy in (348, 392): box(x0 + 4, yy, x0 + 34, yy + 2.4, 1.2, 2, WOOD, .3)
# awnings are the slings
def awning(t):
    (x0, y0), (x1, y1), (x2, y2) = t; g = 1 if x2 > x1 else -1
    prism([(x0, y0), (x1, y1), (x2, y2)], 0, 14, WOOD, 1)
    n = 9
    for k in range(n):                                                                 # stripes run from the wall side to the kicking face
        def edge(u): return (x0 + (x2 - x0) * u, y0 + (y2 - y0) * u)
        def back(u): return (x0 + (x1 - x0) * min(1, u * 1.25), y0 + (y1 - y0) * min(1, u * 1.25)) if u < .8 else (x1 + (x2 - x1) * (u - .8) / .2, y1 + (y2 - y1) * (u - .8) / .2)
        u0, u1 = k / n, (k + 1) / n
        prism([back(u0), edge(u0), edge(u1), back(u1)] if k else [back(u0), edge(u1), back(u1)], 13.5, 19 + .0 * k, RED if k % 2 == 0 else CREAM, .5)
    for p, r in (((x0, y0), 7), ((x2, y2), 6), ((x1, y1), 5.5)): cyl(p[0], p[1], 0, 24, r, BRASS)
    e = offset([(x0, y0), (x2, y2)], 0); tube([(x0, y0, 12), (x2, y2, 12)], 3.4, RUBBER, 4)
awning(L.slingL); awning(L.slingR)

# bracket lamps by the door and at the doorman's lane
def lamp(x, y, z=6):
    tube([(x, y - 16, z), (x, y - 5, z + 3)], 1.4, IRON, 3); cyl(x, y, z, z + 8, 5.5, LAMPG); cyl(x, y + 0, z + 8, z + 11, 7, IRON, 3)
    d = bpy.data.lights.new('lamp', 'POINT'); d.color = (1, .62, .30); d.energy = 2.2; d.shadow_soft_size = .06; d.specular_factor = .2
    o = bpy.data.objects.new('lamp', d); o.location = (x * S, y * S, (z + 26) * S); coll('nightlights').objects.link(o)
lamp(192, 462, 3); lamp(376, 462, 3)
lamp(-1, 330, 20); lamp(571, 1010, 6)
# the string of bulbs along the arch
fest = [p for p in L.outer if p[1] > 965]
wire = []
for i, p in enumerate(fest):
    cx, cy = 306, 960; d = math.hypot(p[0] - cx, p[1] - cy); q = (p[0] + (p[0] - cx) / d * 7, p[1] + (p[1] - cy) / d * 7)
    wire.append((q[0], q[1], 28))
    if i % 3 == 1: ball(q[0], q[1], 30, 3.2, BULB); cyl(q[0], q[1], 26, 28, 2, IRON)
tube(wire, .8, IRON, 2)
# slate gable: dormer cheeks round the attic window, a ridge of lead
wall([(229, 1006), (229, 1078), (284, 1092), (339, 1078), (339, 1006)], 0, 5, 0, 2.6, STONE, .7) if False else None
prism([(228, 1070), (340, 1070), (284, 1098)], 0, 2, STONE, .7)
# ivy on the left pier and round the lane
cur = 'house'
for k in range(1500):
    y = 505 + random.random() ** 1.3 * 420; hw = 44 if 520 < y < 700 else 10
    x = 20 - 9 + random.random() ** 1.5 * (hw if y < 760 else 6)
    lim = 20
    for (px, py), (qx, qy) in zip(L.bulge(20, 1), L.bulge(20, 1)[1:]):
        if py <= y <= qy: lim = max(20, px)
    if x > lim - 3: x = lim - 3 - random.random() * 6
    leaf(x, y, 27 + random.random() * 5, 3.6 + random.random() * 2, random.choice(LEAF))
for k in range(420):
    y = 520 + random.random() * 190; lim = 548
    for (px, py), (qx, qy) in zip(rb, rb[1:]):
        if min(py, qy) <= y <= max(py, qy): lim = min(548, px)
    x = lim + 5 + random.random() * max(3, 545 - lim - 5); leaf(x, y, 27 + random.random() * 5, 3.4 + random.random() * 2, random.choice(LEAF))
for i in range(7): window(i)
# shooter lane: a dark brick shaft with a brass scale
box(551, 60, 593, 930, 0, .4, FAR)
for k in range(9): box(578 if k % 2 else 573, 150 + k * 34, 589, 152 + k * 34, .4, 1, BRASS)

# neighbours' houses for wide screens, and the sky
for (x0, x1, y1, z) in ((-420, -48, 760, -70), (640, 1020, 880, -70), (-420, -210, 980, -140), (820, 1020, 1090, -140)):
    box(x0, -30, x1, y1, z - 20, z, FAR); box(x0 - 4, y1, x1 + 4, y1 + 12, z - 20, z + 8, STONE, 1)
    y = 90
    while y < y1 - 110:
        x = x0 + 40
        while x < x1 - 70:
            lit = random.random() < .10
            box(x, y, x + 46, y + 70, z, z + .5, mat('w', (1, .6, .25), emit=.35) if lit else GLASS); box(x - 4, y - 6, x + 50, y, z, z + 5, STONE, .6)
            box(x, y + 34, x + 46, y + 37, z, z + 1.5, FRAME); x += 92
        y += 128
box(-420, -30, 1020, 26, -160, -60, mat('street', (.03, .033, .045), .18, bump=.25, scale=6))
def sky(name, stops, stars, moon):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links; n.clear()
    out = n.new('ShaderNodeOutputMaterial'); e = n.new('ShaderNodeEmission'); l.new(e.outputs[0], out.inputs[0])
    tc = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(tc.outputs['Object'], sp.inputs[0])
    mr = n.new('ShaderNodeMapRange'); mr.inputs['From Min'].default_value = 3; mr.inputs['From Max'].default_value = 13; l.new(sp.outputs['Y'], mr.inputs['Value'])
    no = n.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = .35; no.inputs['Detail'].default_value = 8; mp = n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1, 3.2, 1)
    l.new(tc.outputs['Object'], mp.inputs[0]); l.new(mp.outputs[0], no.inputs['Vector'])
    r = n.new('ShaderNodeValToRGB'); l.new(mr.outputs[0], r.inputs['Fac'])
    while len(r.color_ramp.elements) < len(stops): r.color_ramp.elements.new(.5)
    for q, (p, c) in zip(r.color_ramp.elements, stops): q.position = p; q.color = (*c, 1)
    cl = n.new('ShaderNodeValToRGB'); cl.color_ramp.elements[0].position = .45; cl.color_ramp.elements[1].position = .8; l.new(no.outputs['Fac'], cl.inputs['Fac'])
    mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'SCREEN'; mx.inputs['Factor'].default_value = moon; l.new(r.outputs[0], mx.inputs['A']); l.new(cl.outputs[0], mx.inputs['B'])
    l.new(mx.outputs['Result'], e.inputs['Color']); return m
SKYN = sky('skyn', [(0, (.030, .040, .085)), (.5, (.014, .024, .068)), (1, (.004, .009, .034))], True, .035)
SKYD = sky('skyd', [(0, (1.0, .42, .16)), (.45, (.95, .50, .34)), (.75, (.50, .47, .62)), (1, (.18, .33, .62))], False, .30)
cur = 'skyn'; box(-600, -100, 1200, 1500, -320, -300, SKYN)
STAR = [mat(f'star{i}', c, emit=e) for i, (c, e) in enumerate((((.8, .88, 1), 1.2), ((1, .9, .75), .8), ((.8, .9, 1), 3)))]
for k in range(420):
    x, y = random.uniform(-420, 1020), 760 + random.random() ** .7 * 640
    ball(x, y, -290, random.choice((.5, .6, .8, 1.1)), random.choice((STAR[0], STAR[1], STAR[1], STAR[2])))
ball(536, 1176 + 65, -260, 31, mat('moon', (.86, .82, .70), .9, emit=.95, var=.17, scale=62))
cur = 'skyd'; box(-600, -100, 1200, 1500, -320, -300, SKYD)

# the fire escape and the washing line (their own layer: balls run under them)
cur = 'ramp'
pts, apex = L.ramp()
END = pts[-1][3]
def height(s): return 40 * math.sin(min(max(s, 0) / 130, 1) * math.pi / 2) if s <= apex else 40 + (12 - 40) * min((s - apex) / (END - apex), 1)
def half(s): return 31 + (20 - 31) * min(s / 70, 1)
def at(s):
    for a, b in zip(pts, pts[1:]):
        if b[3] >= s:
            t = (s - a[3]) / max(1e-6, b[3] - a[3]); return a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    return pts[-1][:3]
def side(s, w, dz=0): x, y, h = at(s); return (x - w * math.sin(h), y + w * math.cos(h), height(s) + dz)
def rng(a, b, st):
    n = max(1, round((b - a) / st)); return [a + (b - a) * i / n for i in range(n + 1)]
def quad(a, b, c, d, th, m):
    v = [tuple(q * S for q in p) for p in (a, b, c, d)] + [(p[0] * S, p[1] * S, (p[2] - th) * S) for p in (a, b, c, d)]
    me = bpy.data.meshes.new('q'); me.from_pydata(v, [], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]); me.update(); return add(me, 'q', m, .3)
GAL = mat('galv', (.42, .47, .54), .42, .75, bump=.1, scale=40, var=.25)
quad(side(0, 31, .5), side(0, -31, .5), side(22, -half(22), 0), side(22, half(22), 0), 1.2, STEEL)
for s in rng(24, apex + 14, 6.4):
    quad(side(s, half(s)), side(s, -half(s)), side(s + 3.4, -half(s)), side(s + 3.4, half(s)), 1.4, GAL)
for w in (1, -1):
    ss = rng(0, apex + 16, 6)
    tube([side(s, w * (half(s) + 1), 0) for s in ss], 1.7, GAL, 3); tube([side(s, w * (half(s) + 2), 13) for s in ss], 1.5, GAL, 3)
    for s in rng(8, apex + 14, 17): tube([side(s, w * (half(s) + 1), 0), side(s, w * (half(s) + 2), 13)], .9, GAL, 2)
    ww = rng(apex + 8, END - 2, 6)
    tube([side(s, w * 11, 0) for s in ww], 1.25, STEEL, 3); tube([side(s, w * 17, 9) for s in ww], 1.0, STEEL, 3)
for s in rng(apex + 24, END - 6, 24): tube([side(s, 17, 9), side(s, 14.5, 3), side(s, 11, -1), side(s, 0, -2.4), side(s, -11, -1), side(s, -14.5, 3), side(s, -17, 9)], .85, STEEL, 2)
for (s, m) in ((apex + 14, GAL), (apex + 300, STEEL), (END - 70, STEEL)):
    x, y, _ = at(s); cur = 'house'; tube([(x, y, 0), (x, y, height(s) - 2)], 1.6, m, 3); cur = 'ramp'


# ---------- loose parts, built far to the right, each lit like the wall and shot on its own
cur = 'parts'
PARTS = {}
def spot(name, w, h, px=4):
    x = 3000 + len(PARTS) * 260; PARTS[name] = (x - w / 2, -h / 2, w, h, px); return x
def lathe(x, y, z, prof, m, axis='y', n=40, bevel=0):
    v, f = [], []
    for r, a in prof:
        for i in range(n):
            t = 2 * math.pi * i / n; c, q = r * math.cos(t), r * math.sin(t)
            v.append(((x + c) * S, (y + (a if axis == 'y' else q)) * S, (z + (q if axis == 'y' else a)) * S))
    k = len(prof)
    for j in range(k - 1):
        for i in range(n): f.append((j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
    f += [tuple(range(n)), tuple(range((k - 1) * n, k * n))]
    me = bpy.data.meshes.new('lathe'); me.from_pydata(v, [], f); me.update()
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    o = add(me, 'lathe', m); e = o.modifiers.new('e', 'EDGE_SPLIT'); e.split_angle = math.radians(38); return o
if 'parts' in PASSES:
    TIN = mat('tin', (.50, .54, .58), .42, .75, bump=.25, scale=30, var=.3)
    x = spot('tx_can', 40, 46)
    rib = []
    for k in range(9): rib += [(11 + k * .22, -19 + k * 3), (11.9 + k * .22, -18 + k * 3), (11.9 + k * .22, -17.2 + k * 3), (11.1 + k * .22, -16.4 + k * 3)]
    lathe(x, 0, 0, rib, TIN); lathe(x, 0, 0, [(14.6, 9), (15, 10), (15, 12), (13, 14.5), (7, 16.5), (.1, 17)], TIN)
    tube([(x - 5, 15.8, 3), (x - 4, 20, 3), (x + 4, 20, 3), (x + 5, 15.8, 3)], 1.1, STEEL, 3)
    for k in (-1, 1): tube([(x + k * 12, 3, 5), (x + k * 15.5, 1, 5), (x + k * 15.5, -4, 5), (x + k * 12, -5, 5)], .9, STEEL, 3)
    x = spot('tx_chimney', 72, 72)
    lathe(x, 0, 0, [(26, 0), (26, 4), (23.5, 6), (22, 20), (25, 23), (25.5, 28), (24, 30), (17.5, 30), (16, 27), (16, 12)], POT, 'z')
    cyl(x, 0, 10, 13, 16.5, mat('ember', (1, .30, .06), emit=.55), bevel=0)
    x = spot('tx_fan', 56, 56)
    for r in (23, 16, 9): tube([(x + r * math.cos(t * math.pi / 24), r * math.sin(t * math.pi / 24), 8) for t in range(49)], .9 if r < 23 else 1.5, BRASS, 3)
    for k in range(4):
        a = k * math.pi / 2; bl = [(x + rr * math.cos(a + q), rr * math.sin(a + q)) for rr, q in ((4, -.4), (14, -.32), (21, -.1), (21.5, .30), (15, .42), (4, .4))]
        prism(bl, 2, 4, COPPERB, .6)
    cyl(x, 0, 2, 11, 5, BRASS)
    for side_ in (0, 1):
        x = spot(f'tx_shutter_{side_}', 34, 50); SH_G = mat(f'shut{side_}', (.05, .17, .15), .5, bump=.2, scale=40, var=.2)
        for a in ((-17, -25, -13.5, 25), (13.5, -25, 17, 25), (-14, 21, 14, 25), (-14, -25, 14, -21), (-14, -2, 14, 1.5)): box(x + a[0], a[1], x + a[2], a[3], 0, 5, SH_G, .7)
        for k in range(15):
            yy = -20 + k * 2.75
            if abs(yy) > 2.6: quad((x - 14, yy, 3.6), (x + 14, yy, 3.6), (x + 14, yy + 2.9, .8), (x - 14, yy + 2.9, .8), .6, SH_G)
        box(x - 14, -22, x + 14, 22, -.6, -.2, DARK); ball(x + (14 if side_ == 0 else -14), -4, 5.5, 1.5, BRASS)
    def cloth(name, c): return mat(name, c, .9, bump=.5, scale=9, var=.10, spec=.1)
    W, B_, Y, R_, G_, P_ = [cloth('cl%d' % i, c) for i, c in enumerate(((.78, .77, .74), (.24, .36, .55), (.72, .52, .20), (.60, .16, .14), (.34, .50, .40), (.62, .42, .52)))]
    def wash(i, polys):
        x = spot(f'tx_wash_{i}', 44, 44)
        for poly, m, z in polys:
            o = prism([(x + a, b) for a, b in poly], z, z + 1.6, m, .5)
            sub = o.modifiers.new('s', 'SUBSURF'); sub.subdivision_type = 'SIMPLE'; sub.levels = 0; sub.render_levels = 0
        for a in (-9, 9): box(x + a - 1, 15, x + a + 1, 21, 1.5, 3.6, WOOD, .4)
    shirt = [(-10, 19), (-4, 19), (0, 16), (4, 19), (10, 19), (19, 8), (14, 3), (10.5, 7), (11, -19), (-11, -19), (-10.5, 7), (-14, 3), (-19, 8)]
    wash(0, [(shirt, W, 0), ([(-.5, 16), (.5, 16), (.5, -19), (-.5, -19)], B_, 1.4)])
    wash(1, [([(-13, 19), (13, 19), (13.6, -20), (-13.2, -19)], B_, 0)] + [([(-13, k), (13, k), (13, k - 3), (-13, k - 3)], W, .6) for k in (-6, -12)])
    wash(2, [([(-11, 19), (-3, 19), (-3, -4), (2, -9), (0, -14), (-5, -14), (-11, -7)], R_, 0), ([(3, 19), (11, 19), (11, -4), (16, -9), (14, -14), (9, -14), (3, -7)], R_, .4), ([(-11, 19), (-3, 19), (-3, 14), (-11, 14)], W, 1), ([(3, 19), (11, 19), (11, 14), (3, 14)], W, 1.4)])
    wash(3, [([(-10, 19), (10, 19), (11, 4), (12.5, -20), (3.5, -20), (0, 1), (-3.5, -20), (-12.5, -20), (-11, 4)], Y, 0)])
    wash(4, [([(-8, 19), (-4, 19), (-2.5, 12), (2.5, 12), (4, 19), (8, 19), (8, 6), (16, -19), (-16, -19), (-8, 6)], G_, 0), ([(-8, 7), (8, 7), (8, 4.5), (-8, 4.5)], W, .8)])
    wash(5, [([(-14, 19), (14, 19), (14.3, -9), (-14.5, -8)], P_, 0)] + [([(-13.5 + a, 19), (-12 + a, 19), (-12 + a, -8), (-13.5 + a, -8)], W, .7) for a in range(2, 27, 5)])
    x = spot('tx_plunger', 34, 70)
    cyl(x, 0, 0, 0, 0, BRASS) if False else None
    lathe(x, 0, 8, [(4, 14), (9, 15), (10, 18), (10, 22), (8, 25), (.1, 25)], RUBBER)
    lathe(x, 0, 8, [(3, -35), (3, 14)], STEEL)
    tube([(x + 7.5 * math.cos(t * .5), -33 + t * .62, 8 + 7.5 * math.sin(t * .5)) for t in range(76)], 1.2, BRASS, 3)
    for side_, g in (('left', 1), ('right', -1)):
        x = spot(f'tx_flipper_{side_}', 132, 36); px_ = x - 48 * g                          # the pivot
        def cap(r0, r1): 
            a = math.degrees(math.asin((r0 - r1) / 80)); q = [(r0 * math.cos(math.radians(t)), r0 * math.sin(math.radians(t))) for t in rng(90 - a, 270 + a, 9)] + [(80 + r1 * math.cos(math.radians(t)), r1 * math.sin(math.radians(t))) for t in rng(-90 + a, 90 - a, 12)]
            return [(px_ + g * u, v) for u, v in q]
        IV = mat('ivory' + side_, (.80, .72, .55), .32, bump=.04, scale=30, var=.06)
        prism(cap(10.2, 4.2), -2, 13, IV, 1.6); prism(cap(12, 6), 1, 8, RUBBER, 1.6)
        prism([(px_ + g * a, b) for a, b in ((14, 3.0), (66, .9), (66, -.9), (14, -3.0))], 12.8, 13.6, BRASS, .3)
        cyl(px_, 0, 12, 16, 7, BRASS); cyl(px_, 0, 16, 17, 2.6, IRON)

# ---------- bake every object into sheared meshes
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
SH = Matrix(((1, 0, 0, 0), (0, 1, OB, 0), (0, 0, 1, 0), (0, 0, 0, 1)))
for c in list(COL.values()):
    for ob in list(c.objects):
        if ob.type not in ('MESH', 'CURVE', 'FONT'): continue
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg); me.transform(SH @ ob.matrix_world)
        n = bpy.data.objects.new(ob.name, me); c.objects.link(n); bpy.data.objects.remove(ob)

# ---------- lights
def sun(name, frm, color, e, angle, c):
    d = bpy.data.lights.new(name, 'SUN'); d.color = color; d.energy = e; d.angle = math.radians(angle); o = bpy.data.objects.new(name, d)
    o.rotation_euler = Vector(frm).to_track_quat('Z', 'Y').to_euler(); coll(c).objects.link(o)
sun('moon', (-.75, .95, .75), (.55, .70, 1), 2.1, 2.5, 'nightlights')
sun('fill', (.9, .2, 1.2), (.42, .5, .95), .38, 40, 'nightlights')
sun('sun', (1.0, .75, .62), (1, .66, .36), 5.2, 2, 'dawnlights')
sun('fill2', (-.6, .8, 1.0), (.62, .70, 1), 1.3, 50, 'dawnlights')
def pt(x, y, z, color, e, r, c):
    d = bpy.data.lights.new('p', 'POINT'); d.color = color; d.energy = e; d.shadow_soft_size = r; d.specular_factor = 0 if c.startswith('light') else .6; o = bpy.data.objects.new('p', d); o.location = (x * S, (y + z * OB) * S, z * S); coll(c).objects.link(o)
pt(284, 150, 120, (1, .66, .36), 9.0, .25, 'nightlights')                              # the street lamp behind you
COLORS = [(1, .42, .16), (1, .66, .24), (1, .36, .48), (.60, .42, 1), (1, .80, .26), (.28, .90, .70), (.78, .88, 1)]
for i, (x, y, w, h) in enumerate(WIN):
    z = BLOCK if i in (1, 3, 6) else 0
    pt(x + w / 2, y + h * .5, z + 40, COLORS[i], 13, .22, f'light{i}')
    pt(x + w / 2, y - 10, z + 24, COLORS[i], 2.6, .15, f'light{i}')
sun('pm', (-.75, .95, .85), (.72, .80, 1), 2.3, 4, 'partlights'); sun('pw', (.7, -.7, .8), (1, .66, .36), 1.6, 12, 'partlights')
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; BG = w.node_tree.nodes['Background']

# ---------- render
sc.render.engine = 'CYCLES'; cy = sc.cycles; cy.samples = SAMPLES; cy.use_denoising = True; cy.max_bounces = 5; cy.diffuse_bounces = 3; cy.sample_clamp_indirect = 4
try:
    p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
    for d in p.devices: d.use = True
    cy.device = 'GPU'
except Exception as e: print('GPU', e)
sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co; cam.clip_end = 100
def show(names):
    for lc in bpy.context.view_layer.layer_collection.children: lc.exclude = lc.name not in names
GLOW = [(m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'], m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value) for m in bpy.data.materials if m.node_tree and 'Principled BSDF' in m.node_tree.nodes]
def glow(on):
    q = GLASS.node_tree.nodes['Principled BSDF']; q.inputs['Roughness'].default_value = .12 if on else 1; q.inputs['Specular IOR Level'].default_value = .9 if on else 0
    for q, v in GLOW: q.default_value = v if on else 0
def shoot(name, rect, vis, bg, transparent=False, px=PX, exposure=0.):
    x0, y0, ww, hh = rect; show(vis)
    co.location = ((x0 + ww / 2) * S, (y0 + hh / 2) * S, 20); cam.ortho_scale = max(ww, hh) * S
    sc.render.resolution_x = round(ww * px); sc.render.resolution_y = round(hh * px); sc.render.resolution_percentage = 100
    sc.render.film_transparent = transparent; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA' if transparent else 'RGB'
    BG.inputs[0].default_value = (*bg[0], 1); BG.inputs[1].default_value = bg[1]; sc.view_settings.exposure = exposure
    sc.render.filepath = f'{OUT}/{name}.png'; bpy.ops.render.render(write_still=True); print('RENDERED', name, flush=True)
ART = (-400, -10, 1400, 1360); MAIN = (0, 0, 600, 1300)
NB = ((.16, .22, .48), .42); DB = ((.62, .62, .85), .55)
if 'night' in PASSES: shoot('tx_night', ART, ['house', 'front', 'ramp', 'skyn', 'nightlights'], NB)
if 'dawn' in PASSES: shoot('tx_dawn', ART, ['house', 'front', 'ramp', 'skyd', 'dawnlights'], DB)
if 'front' in PASSES: shoot('tx_front', MAIN, ['front', 'nightlights'], NB, True)
if 'over' in PASSES: shoot('tx_over', MAIN, ['ramp', 'nightlights'], (NB[0], 1.0), True)
glow(False)
for i, (x, y, ww, h) in enumerate(WIN):
    if f'light{i}' in PASSES: shoot(f'tx_light_{i}', (x + ww / 2 - 210, y + h / 2 - 210, 420, 420), ['house', 'front', 'ramp', f'light{i}'], ((0, 0, 0), 0), px=min(PX, 1.4))
glow(True)
if 'parts' in PASSES:
    sc.view_settings.exposure = 0
    for n, (x, y, ww, hh, px) in PARTS.items(): shoot(n, (x, y, ww, hh), ['parts', 'partlights'], ((.40, .48, .75), .75), True, px, .15)
