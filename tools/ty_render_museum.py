"""Table Y: the museum of clocks, in Blender (Cycles), seen from straight above. World points / 100 = Blender units; the
floor is the XY plane, +Z comes up out of it. Everything is sheared by the table's oblique (y += z * 0.25), as in the kit.
  blender -b -P tools/ty_render_museum.py -- <out dir> <px per pt> <samples> <passes: night,lit,over,parts>"""
import bpy, sys, os, math, random
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ty_layout as L
args = sys.argv[sys.argv.index('--') + 1:]
OUT, PX, SAMPLES, PASSES = args[0], float(args[1]), int(args[2]), args[3].split(',')
os.makedirs(OUT, exist_ok=True)
S = .01; OB = .25
random.seed(12)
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
def text(t, x, y, z, size, m, depth=2, font=None, spacing=1.0, rot=0.):
    c = bpy.data.curves.new('x', 'FONT'); c.body = t; c.size = size * S; c.extrude = depth * S / 2; c.align_x = 'CENTER'; c.align_y = 'CENTER'; c.space_character = spacing
    if font and os.path.exists(font): c.font = bpy.data.fonts.load(font)
    c.bevel_depth = .15 * S
    o = bpy.data.objects.new('x', c); o.location = (x * S, y * S, z * S); o.rotation_euler[2] = rot; coll(cur).objects.link(o); c.materials.append(m); return o
def quad(a, b, c, d, th, m):
    v = [tuple(q * S for q in p) for p in (a, b, c, d)] + [(p[0] * S, p[1] * S, (p[2] - th) * S) for p in (a, b, c, d)]
    me = bpy.data.meshes.new('q'); me.from_pydata(v, [], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]); me.update(); return add(me, 'q', m, .3)
PARTS = {}
def spot(name, w, h, px=4):
    x = 3000 + len(PARTS) * 260; PARTS[name] = (x - w / 2, -h / 2 + (3 if name == 'ty_watchman' else 0), w, h, px); return x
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

def tiles(name, a, b, size, rough, vein=.5, turn=45, wood=False):
    """Polished stone laid in squares on the slant, veined; or wooden blocks."""
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links; p = n['Principled BSDF']
    p.inputs['Roughness'].default_value = rough; p.inputs['Specular IOR Level'].default_value = .35
    tc = n.new('ShaderNodeTexCoord'); mp = n.new('ShaderNodeMapping'); mp.inputs['Rotation'].default_value[2] = math.radians(turn); mp.inputs['Location'].default_value = (.013, .021, .5); l.new(tc.outputs['Object'], mp.inputs[0])
    ck = n.new('ShaderNodeTexBrick'); ck.offset = .5 if wood else 0; ck.inputs['Scale'].default_value = 1; ck.inputs['Brick Width'].default_value = size * S * (3.4 if wood else 1); ck.inputs['Row Height'].default_value = size * S
    ck.inputs['Mortar Size'].default_value = .007 if wood else .008; ck.inputs['Mortar Smooth'].default_value = .2; ck.inputs['Color1'].default_value = (*a, 1); ck.inputs['Color2'].default_value = (*b, 1); ck.inputs['Mortar'].default_value = (*[q * .25 for q in a], 1)
    l.new(mp.outputs[0], ck.inputs['Vector']); out = ck.outputs['Color']
    if not wood:
        ch = n.new('ShaderNodeTexChecker'); ch.inputs['Scale'].default_value = 1 / (size * S); ch.inputs['Color1'].default_value = (*a, 1); ch.inputs['Color2'].default_value = (*b, 1); l.new(mp.outputs[0], ch.inputs['Vector'])
        jo = n.new('ShaderNodeMix'); jo.data_type = 'RGBA'; l.new(ck.outputs['Fac'], jo.inputs['Factor']); l.new(ch.outputs['Color'], jo.inputs['A']); jo.inputs['B'].default_value = (.20, .135, .05, 1); out = jo.outputs['Result']
    no = n.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = 1.3 if not wood else 14; no.inputs['Detail'].default_value = 9; no.inputs['Roughness'].default_value = .62; no.inputs['Distortion'].default_value = 1.1
    l.new(tc.outputs['Object'], no.inputs['Vector'])
    r = n.new('ShaderNodeValToRGB'); e = r.color_ramp.elements; e[0].position = .47; e[0].color = (0, 0, 0, 1); e[1].position = .53; e[1].color = (0, 0, 0, 1); q = e.new(.5); q.color = (vein, vein, vein, 1)
    l.new(no.outputs['Fac'], r.inputs['Fac'])
    mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'ADD'; mx.inputs['Factor'].default_value = 1; l.new(out, mx.inputs['A'])
    vc = n.new('ShaderNodeMix'); vc.data_type = 'RGBA'; vc.inputs['A'].default_value = (0, 0, 0, 1); vc.inputs['B'].default_value = (.10, .17, .14, 1) if not wood else (.02, .012, .005, 1); l.new(r.outputs['Color'], vc.inputs['Factor']); l.new(vc.outputs['Result'], mx.inputs['B'])
    big = n.new('ShaderNodeTexNoise'); big.inputs['Scale'].default_value = .8; big.inputs['Detail'].default_value = 5; l.new(tc.outputs['Object'], big.inputs['Vector'])
    rr = n.new('ShaderNodeMapRange'); rr.inputs['From Min'].default_value = .3; rr.inputs['From Max'].default_value = .7; rr.inputs['To Min'].default_value = .7; rr.inputs['To Max'].default_value = 1.25; l.new(big.outputs['Fac'], rr.inputs['Value'])
    mu = n.new('ShaderNodeVectorMath'); mu.operation = 'SCALE'; l.new(mx.outputs['Result'], mu.inputs[0]); l.new(rr.outputs[0], mu.inputs['Scale']); l.new(mu.outputs[0], p.inputs['Base Color'])
    return m
FLOOR = tiles('floor', (.022, .125, .095), (.010, .032, .032), 44, .22)
PARQ = tiles('parquet', (.085, .036, .018), (.055, .023, .013), 24, .38, .6, 45, True)
MARBLE = mat('marble', (.60, .57, .50), .32, bump=.05, scale=20, var=.16)
MARBLE2 = mat('marble2', (.40, .385, .35), .4, bump=.05, scale=20, var=.2)
MAHOG = mat('mahogany', (.115, .032, .018), .30, bump=.06, scale=14, var=.35)
BRASS = mat('brass', (.82, .56, .21), .30, .9)
INLAY = mat('inlay', (.62, .42, .15), .42, .55)
STEEL = mat('steel', (.50, .55, .60), .32, .85, bump=.05, scale=60, var=.15)
GUN = mat('gunmetal', (.11, .135, .15), .36, .6, bump=.08, scale=50, var=.2)
IRON = mat('iron', (.03, .034, .04), .45, .5)
CREAM = mat('enamel', (.80, .74, .60), .22, var=.05)
INK = mat('ink', (.012, .012, .016), .4)
NAVY = mat('navy', (.012, .020, .040), .25)
DEEP = mat('deep', (.006, .016, .018), .30)
RED = mat('crimson', (.62, .018, .02), .3)
RUBBER = mat('rubber', (.50, .025, .03), .5)
VELVET = mat('velvet', (.05, .008, .03), .95, bump=.4, scale=60, spec=.1)
FACES = [CREAM, CREAM, CREAM, mat('verd', (.10, .30, .25), .3), NAVY, mat('rose', (.55, .36, .26), .3)]
CASES = [BRASS, BRASS, MAHOG, STEEL, IRON]
SERIF = '/System/Library/Fonts/Supplemental/Baskerville.ttc'
DIDOT = '/System/Library/Fonts/Supplemental/Didot.ttc'
def pol(x, y, r, deg): return (x + r * math.cos(math.radians(deg)), y + r * math.sin(math.radians(deg)))
def ringshape(x, y, r0, r1, z0, z1, m, n=72, bevel=.4):
    a = [pol(0, 0, r0, 360 * i / n) for i in range(n)]; b = [pol(0, 0, r1, 360 * i / n) for i in range(n)]
    v = [((x + p[0]) * S, (y + p[1]) * S, z * S) for q, z in ((a, z0), (b, z0), (b, z1), (a, z1)) for p in q]
    f = [(k * n + i, ((k + 1) % 4) * n + i, ((k + 1) % 4) * n + (i + 1) % n, k * n + (i + 1) % n) for k in range(4) for i in range(n)]
    me = bpy.data.meshes.new('ring'); me.from_pydata(v, [], f); me.update()
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    return add(me, 'ring', m, bevel)
def strip(x0, y0, x1, y1, w0, w1, z0, z1, m, bevel=0):
    d = math.hypot(x1 - x0, y1 - y0) or 1; nx, ny = -(y1 - y0) / d / 2, (x1 - x0) / d / 2
    return prism([(x0 + nx * w0, y0 + ny * w0), (x0 - nx * w0, y0 - ny * w0), (x1 - nx * w1, y1 - ny * w1), (x1 + nx * w1, y1 + ny * w1)], z0, z1, m, bevel)
ROMAN = ['XII', 'I', 'II', 'III', 'IIII', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI']
def clock(x, y, z, r, h, m, face=None, case=None, numerals=None):
    """A clock on its back: h and m are the time it thinks it is."""
    face = face or random.choice(FACES); case = case or random.choice(CASES); dark = face in (NAVY, FACES[3]); ink = BRASS if dark else INK
    lathe(x, y, z, [(r * 1.0, 0), (r * 1.0, r * .10 + 2), (r * .95, r * .17 + 3), (r * .88, r * .17 + 3), (r * .82, r * .08 + 2), (.1, r * .08 + 2)], case, 'z', 56)
    f = z + r * .08 + 2; cyl(x, y, f, f + .5, r * .82, face, n=56, bevel=0)
    for k in range(12):
        t = 90 - k * 30
        if numerals or r > 30 and numerals is None: q = pol(x, y, r * .66, t); text(ROMAN[k], q[0], q[1], f + .7, r * .19, ink, .3, SERIF, rot=math.radians(t - 90))
        a, b = pol(x, y, r * (.76 if r > 30 else .62), t), pol(x, y, r * .79, t); strip(*a, *b, r * .035, r * .035, f + .4, f + .9, ink)
    if r > 24: ringshape(x, y, r * .80, r * .815, f + .4, f + .9, ink, bevel=0)
    for deg, ln, w in ((90 - (h % 12 + m / 60) * 30, .42, .085), (90 - m * 6, .66, .06)):
        a, b = pol(x, y, r * .12, deg + 180), pol(x, y, r * ln, deg); strip(*a, *b, r * w, r * w * .4, f + 1, f + 1.8, ink)
    cyl(x, y, f + 1, f + 2.8, r * .06, BRASS, n=16, bevel=0)
def gearshape(x, y, r, teeth, z0, z1, m, hub=None, spokes=5, turn=0., bevel=.5):
    p = []
    for i in range(teeth):
        for f, q in ((0, .84), (.22, .84), (.32, 1), (.60, 1), (.70, .84)): p.append(pol(x, y, r * q, turn + 360 * (i + f) / teeth))
    if r < 9: prism(p, z0, z1, m, bevel * .5)
    else:                                                                            # rim, spokes, hub
        n = len(p); inner = [pol(x, y, r * .62, turn + 360 * i / n) for i in range(n)]
        v = [(a * S, b * S, z * S) for q, z in ((inner, z0), (p, z0), (p, z1), (inner, z1)) for a, b in q]
        f = [(k * n + i, ((k + 1) % 4) * n + i, ((k + 1) % 4) * n + (i + 1) % n, k * n + (i + 1) % n) for k in range(4) for i in range(n)]
        me = bpy.data.meshes.new('gear'); me.from_pydata(v, [], f); me.update()
        import bmesh
        bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); add(me, 'gear', m, bevel)
        for k in range(spokes): q = pol(x, y, r * .66, turn + 360 * k / spokes); strip(x, y, *q, r * .17, r * .12, z0 + (z1 - z0) * .2, z1 - (z1 - z0) * .15, m, bevel)
        cyl(x, y, z0, z1 + 1, r * .24, m, n=28, bevel=.6)
    if hub: ball(x, y, z1 + 1, max(1.6, r * .13), hub)
RUBY = mat('ruby', (.65, .01, .04), .12, spec=.8)
def mir(p): return L.mir(p)

# ---------- the floor
box(-420, -40, 1020, 1380, -24, -6, PARQ)
inside = [p for p in L.outer if p[1] >= 229][:-2]
prism([(20, -20)] + [(20, 230), (20, 960)] + [p for p in L.outer if p[1] > 960] + [(593, 960), (593, -20)], -14, 0, FLOOR)
cx, cy = L.DIAL
for r0, r1, z, m in ((121, 123, .25, INLAY), (112, 116, .6, BRASS), (90.5, 112, .3, DEEP), (89.5, 91, .5, BRASS), (78, 89.5, .3, NAVY), (77, 78.5, .5, BRASS), (57, 77, .4, CREAM), (55.5, 57, .55, BRASS)): ringshape(cx, cy, r0, r1, -.5, z, m, 120, 0)
cyl(cx, cy, -.5, .3, 55.8, NAVY, n=90, bevel=0)
for k in range(24): q0, q1 = pol(cx, cy, 14, k * 15), pol(cx, cy, 50 if k % 2 == 0 else 34, k * 15); strip(*q0, *q1, 3.2 if k % 2 == 0 else 2, .4, .2, .5, INLAY)
for k in range(12):
    t = 90 - k * 30; q = pol(cx, cy, 67, t); text(ROMAN[k], q[0], q[1], .5, 16, INK, .2, SERIF, rot=math.radians(t - 90))
for k in range(60): q0, q1 = pol(cx, cy, 57.5, k * 6), pol(cx, cy, 59.5, k * 6); strip(*q0, *q1, .8, .8, .3, .6, INK)
# brass lines from the clock to every room
AIM = [(78, 646, 119), (156, 640, 104), (223, 728, 92), (284, 742, 90), (345, 728, 88), (412, 640, 76), (490, 646, 61)]
for x, y, a in AIM:
    d = math.hypot(x - cx, y - cy); u = ((x - cx) / d, (y - cy) / d)
    if d - 34 > 126: strip(cx + u[0] * 124, cy + u[1] * 124, x - u[0] * 36, y - u[1] * 36, 1.6, 1.6, -.1, .25, INLAY)
    ringshape(x, y, 20.5, 22, -.1, .3, INLAY, 48, 0); cyl(x, y, -.1, .2, 20.5, DEEP, n=48, bevel=0)
# a long carpet between the flippers and the clock
def inlay(pts, w=1.5, z=.25, m=INLAY):
    for a, b in zip(pts, pts[1:]): strip(*a, *b, w, w, -.1, z, m)
inlay([(284, 262), (204, 330), (204, 420), (284, 444), (364, 420), (364, 330), (284, 262)]); inlay([(284, 276), (214, 335), (214, 413), (284, 434), (354, 413), (354, 335), (284, 276)], .7)
text('TEMPUS FUGIT', 284, 392, .2, 15, INLAY, .2, SERIF, 1.25); text('ET REDIT', 284, 371, .2, 12, INLAY, .2, SERIF, 1.4)
gearshape(284, 322, 20, 16, -.1, .3, INLAY, spokes=6, bevel=0); gearshape(254, 343, 12, 10, -.1, .3, INLAY, bevel=0); gearshape(314, 343, 12, 10, -.1, .3, INLAY, bevel=0)
inlay([(48, 262), (48, 500)], 1.2); inlay([(520, 262), (520, 500)], 1.2); inlay([(104, 262), (104, 470)], 1.2); inlay([(464, 262), (464, 470)], 1.2)
def badge(x, y): cyl(x, y, -.1, .25, 19, DEEP, n=48, bevel=0); ringshape(x, y, 18.5, 20.5, -.1, .4, BRASS, 48, 0)
badge(46.5, 790)                                                                    # the sundial
for k in range(9): q0, q1 = pol(46.5, 782, 7, k * 22.5), pol(46.5, 782, 15 if k % 2 == 0 else 12, k * 22.5); strip(*q0, *q1, 1.6, .6, .2, .5, BRASS)
prism([(42, 781), (51, 781), (46.5, 793)], .2, .6, BRASS)
badge(223, 812)                                                                     # the cuckoo
prism([(213, 812), (223, 823), (233, 812), (230, 810), (230, 801), (216, 801), (216, 810)], .2, .5, BRASS); cyl(223, 807, .5, .7, 3.4, DEEP, n=20, bevel=0)
badge(345, 812)                                                                     # the hourglass
prism([(336, 823), (354, 823), (346, 812), (354, 801), (336, 801), (344, 812)], .2, .5, BRASS)

# ---------- walls: pale marble with a brass rail let into the top
def partition(pts, side, th=8, h=26):
    wall(pts, 0, th * side, 0, h, MARBLE, 1.3); wall(pts, (th / 2 - 1.1) * side, (th / 2 + 1.1) * side, h - 1, h + 1.2, BRASS, .4)
o = L.outer; k0 = next(i for i, p in enumerate(o) if p == (20, 230)); arch = o[k0:-2] + [(593, 240)]
upper = [p for p in arch if p[1] >= 755]
partition(upper, 1, 11, 28); wall(upper, 11, 17, -6, 20, MAHOG, 1)
for s in (1, -1):
    b = L.bulge(20, 1) if s > 0 else [mir(p) for p in L.bulge(20, 1)]; e = 20 if s > 0 else 548
    prism([(e, 512)] + b + [(e, 764)] + ([(3, 764), (3, 228), (20, 228)] if s > 0 else []), 0, 25, MAHOG, 1.4)
    partition([(e, 228)] + b + [(e, 764)], s, 6, 27)
partition([(548, 930), (548, 764)], -1, 4, 27); partition([(548, 228), (548, 60)], -1, 4, 27)
for g, s in ((L.leftOrbitInner, -1), (L.rightOrbitInner, 1)): partition(g, s, 8, 29)
for g, s in ((L.guideL, 1), (L.guideR, -1)): partition(g, s, 7, 21)
for g, s in ((L.railL, 1), (L.railR, -1)): wall(g, 0, 6 * s, 0, 21, MARBLE, 1.2)
def post(p, r, h): cyl(p[0], p[1], 0, h, r, BRASS); ball(p[0], p[1], h + r * .25, r * .8, BRASS)
for p in (L.guideL[0], L.guideR[0], L.railL[1], L.railR[1]): post(p, 5.5, 24)
for p in (L.leftOrbitInner[0], L.rightOrbitInner[0], L.leftOrbitInner[-1], L.rightOrbitInner[-1]): post(p, 5, 29)
for p in L.lanePosts: post(p, 4.8, 28)
# the blocks the ramps climb over
for g in (0, 1):
    f = mir if g else (lambda p: p); s = -1 if g else 1
    prism([f(p) for p in [(73, 735), L.rl0, L.rl1, L.rr1, L.rr0, (196, 745), (196, 872), (140, 896), (73, 930)]], 0, 24, MAHOG, 1)
    wall([f(p) for p in L.alleyL], 0, 6 * s, 0, 27, MARBLE, 1); wall([f(p) for p in L.alleyL], 2.2 * s, 3.8 * s, 26, 28, BRASS, .4)
    wall([f(p) for p in L.blockL], 0, 5 * s, 0, 25, MARBLE, 1)
    post(f(L.alleyL[0]), 4, 26)
strip(182, 868, 182, 772, 2.2, 2.2, 25, 27, BRASS, .4); lathe(182, 768, 25, [(11, 0), (11, 1.5), (8, 4), (3, 5), (.1, 5)], BRASS, 'z', 40); cyl(182, 868, 25, 30, 3, BRASS)      # a pendulum
strip(386, 760, 386, 862, 1.6, 1.2, 25, 27, STEEL, .3); prism([(379, 806), (393, 806), (390.5, 822), (381.5, 822)], 26, 30, BRASS, .8); cyl(386, 760, 25, 30, 4, BRASS)                  # a metronome's arm
clock(107, 855, 24, 24, 4, 18, CREAM, BRASS); clock(461, 855, 24, 24, 9, 41, CREAM, BRASS)
clock(98, 786, 24, 13, 1, 52, NAVY, STEEL); clock(470, 786, 24, 13, 7, 7, FACES[3], BRASS)

# the vault: a strongroom of its own
VB = [(250, 800), (254, 800), (254, 826), (314, 826), (314, 800), (318, 800), (318, 874), (284, 894), (250, 874)]
prism(VB, 0, 28, GUN, 1.2); prism([(256, 832), (312, 832), (312, 871), (284, 887), (256, 871)], 27, 30, STEEL, 1)
for x, y in ((260, 836), (308, 836), (308, 868), (260, 868), (284, 881)): ball(x, y, 30, 1.8, BRASS)
box(254, 798, 314, 826, -.1, .2, VELVET); clock(284, 854, 30, 15, 12, 0, CREAM, BRASS)
for x in (252, 316): post((x, 802), 3, 29)

# gears: the plates they turn on
for p, r in L.bumpers: cyl(p[0], p[1], 0, 1, 35, DEEP, n=56, bevel=0); ringshape(p[0], p[1], 32, 35, 0, 1.6, BRASS, 64, .3); cyl(p[0], p[1], 0, 5, 9, IRON)
# lanes over the gears
for x in L.laneX: ringshape(x, 1112, 9, 10.5, -.1, .3, INLAY, 40, 0)
for k in range(9): q0, q1 = pol(306, 960, 176, 40 + k * 12.5), pol(306, 960, 0, 40 + k * 12.5)

# slings: cases of works under a red cord
for t in (L.slingL, L.slingR):
    (x0, y0), (x1, y1), (x2, y2) = t; g = 1 if x2 > x1 else -1
    prism(t, 0, 15, MAHOG, 1); prism([(x0 + g * 2.5, y0 - 26), (x1 + g * 2.5, y1 + 3), (x2 - g * 9, y2 + 8)], 14.8, 15.6, VELVET)
    gearshape(x1 + g * 18, 313, 14, 16, 16, 19, BRASS, RUBY, 5, 8); gearshape(x1 + g * 12, 342, 10, 12, 16, 18.5, STEEL, RUBY, 4, 3); gearshape(x1 + g * 9, 366, 7.5, 9, 16, 19, BRASS, RUBY); gearshape(x1 + g * 38, 299, 8, 10, 17, 20, STEEL, RUBY); gearshape(x1 + g * 6, 384, 4.5, 8, 16, 18, BRASS)
    for p, r in (((x0, y0), 7), ((x2, y2), 6), ((x1, y1), 5.5)): post(p, r, 22)
    tube([(x0, y0, 12), (x2, y2, 12)], 3.6, RUBBER, 4)

# either side of the way out
for g in (0, 1):
    f = mir if g else (lambda p: p); s = -1 if g else 1
    e = [f((20, 230)), f((239, 100)), f((239, -30))] + ([(620, -30), (620, 40), (548, 40)] if g else [(-6, -30), (-6, 238)])
    prism(e, 0, 23, MAHOG, 1.4); partition([f((20, 230)), f((239, 100)), f((239, 0))], -s, 8, 26)
    post(f((239, 100)), 5, 26)
clock(78, 108, 23, 52, 10, 9, CREAM, BRASS); clock(170, 74, 23, 32, 2, 37, FACES[3], BRASS); clock(212, 40, 23, 15, 6, 12, CREAM, STEEL); clock(34, 38, 23, 22, 8, 26, NAVY, BRASS); clock(118, 36, 23, 14, 11, 3, CREAM, MAHOG); clock(40, 190, 23, 17, 5, 50, FACES[5], BRASS)
clock(484, 100, 23, 46, 3, 44, NAVY, BRASS); clock(396, 78, 23, 33, 7, 21, CREAM, BRASS); clock(355, 40, 23, 15, 12, 33, FACES[5], BRASS); clock(446, 38, 23, 15, 1, 15, CREAM, STEEL); clock(520, 178, 23, 17, 9, 28, CREAM, BRASS); clock(430, 140, 23, 11, 4, 4, FACES[3], STEEL)
box(236, -40, 332, 100, -12, -8, INK)
for k in range(5): box(239, 8 + k * 15, 329, 12 + k * 15, -8 - k * 0, -5, GUN, .6)
clock(39, 640, 25, 17, 2, 6, CREAM, BRASS); clock(529, 640, 25, 17, 10, 52, CREAM, BRASS); clock(34, 592, 25, 12, 8, 14, NAVY, STEEL); clock(534, 592, 25, 12, 4, 37, FACES[3], BRASS); clock(32, 686, 25, 10, 6, 31, FACES[5], BRASS); clock(536, 686, 25, 10, 1, 24, NAVY, BRASS)
for y in (300, 360, 420, 480): clock(-14, y, 0, 15, y % 11, y * 7 % 60, None, None) if False else None
# the plunger's shaft
box(552, 40, 593, 960, -.2, .3, DEEP)
for k in range(13): box(577 if k % 3 else 570, 160 + k * 26, 590, 161.6 + k * 26, .2, .8, BRASS)
wall([(593, 60), (593, 960)], 0, -5, -6, 26, MARBLE, 1); wall([(593, 60), (593, 960)], -1.6, -3.2, 25, 27.2, BRASS, .4)
wall([(20, 228), (20, 515)], 0, 6, 0, 27, MARBLE, 1) if False else None

# ---------- the galleries either side, for wide screens
done = []
def free(x, y, r):
    if any(math.hypot(x - a, y - b) < r + c + 12 for a, b, c in done): return False
    if -30 - r < x < 626 + r and y < 1000 + 0 * r: return not (x + r > -22 and x - r < 620)
    dx, dy = (x - 306.5) / (L.ARCH_A + 26 + r), (y - 960) / (L.ARCH_B + 26 + r)
    return dx * dx + dy * dy > 1 and not (y > 1130 and 20 < x < 590)
for r in [74, 66, 60, 56, 52] * 2 + [44, 40, 36, 32] * 8 + [26, 22, 18, 15] * 16:
    for _ in range(60):
        x, y = random.uniform(-400 + r, 1000 - r), random.uniform(r - 20, 1350 - r)
        if free(x, y, r):
            done.append((x, y, r))
            if r > 30: lathe(x, y, -6, [(r * 1.16, 0), (r * 1.16, 3), (r * 1.1, 6), (r * 1.04, 6)], MAHOG, 'z', 48)
            clock(x, y, 0 if r > 30 else -6, r, random.randrange(12), random.randrange(60)); break

# ---------- the ramps: brass wires (their own layer: balls run under them)
cur = 'ramp'
pts, apex = L.ramp(); END = pts[-1][3]
def height(s): return 40 * math.sin(min(max(s, 0) / 120, 1) * math.pi / 2) if s <= apex else 40 + (12 - 40) * min((s - apex) / (END - apex), 1)
def half(s): return 31 + (20 - 31) * min(s / 70, 1)
def at(s):
    for a, b in zip(pts, pts[1:]):
        if b[3] >= s:
            t = (s - a[3]) / max(1e-6, b[3] - a[3]); return a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    return pts[-1][:3]
def rng(a, b, st):
    n = max(1, round((b - a) / st)); return [a + (b - a) * i / n for i in range(n + 1)]
for g in (0, 1):
    WIRE, RUNG = (BRASS, MARBLE2) if g == 0 else (BRASS, MARBLE2)
    def side(s, w, dz=0):
        x, y, h = at(s); p = (x - w * math.sin(h), y + w * math.cos(h)); p = mir(p) if g else p; return (p[0], p[1], height(s) + dz)
    cur = 'ramp'
    quad(side(0, 31, .5), side(0, -31, .5), side(20, -half(20), 0), side(20, half(20), 0), 1.2, BRASS)
    for s in rng(20, apex + 12, 9): quad(side(s, half(s)), side(s, -half(s)), side(s + 6.6, -half(s)), side(s + 6.6, half(s)), 1.4, MARBLE2)       # marble stairs
    for w in (1, -1):
        ss = rng(0, apex + 16, 6); tube([side(s, w * (half(s) + 1), 0) for s in ss], 1.7, WIRE, 3); tube([side(s, w * (half(s) + 2), 13) for s in ss], 1.6, WIRE, 3)
        for s in rng(8, apex + 14, 15): tube([side(s, w * (half(s) + 1), 0), side(s, w * (half(s) + 2), 13)], .9, WIRE, 2)
        ww = rng(apex + 8, END - 2, 6); tube([side(s, w * 11, 0) for s in ww], 1.3, WIRE, 3); tube([side(s, w * 17, 9) for s in ww], 1.1, WIRE, 3)
    for s in rng(apex + 24, END - 6, 24): tube([side(s, 17, 9), side(s, 14.5, 3), side(s, 11, -1), side(s, 0, -2.4), side(s, -11, -1), side(s, -14.5, 3), side(s, -17, 9)], .85, STEEL, 2)
    cur = 'house'
    for s in (apex + 20, apex + 150, END - 60): a = side(s, 0); tube([(a[0], a[1], 0), (a[0], a[1], a[2] - 2)], 1.6, IRON, 3)

# ---------- loose parts, built far to the right, each lit like the floor and shot on its own
cur = 'parts'
if 'parts' in PASSES:
    x = spot('ty_hand', 24, 160); py = -30                                          # the pivot is 50 up from the bottom
    prism([(x - 4.2, py + 8), (x + 4.2, py + 8), (x + 2.6, py + 70), (x, py + 106), (x - 2.6, py + 70)], 5, 8, RED, .7); ringshape(x, py + 58, 4, 8.5, 5, 8, RED, 40, .5); cyl(x, py, 3, 9, 9.5, RED); cyl(x, py, 9, 12, 6, BRASS); cyl(x, py, 12, 13, 2, IRON)
    prism([(x - 3, py - 6), (x + 3, py - 6), (x + 2, py - 28), (x - 2, py - 28)], 5, 8, RED, .5); ringshape(x, py - 35, 4.5, 9, 5, 8, RED, 40, .6)
    x = spot('ty_door', 68, 68, 5)
    lathe(x, 0, 0, [(32, 0), (32, 5), (30, 8), (25, 8), (24, 6), (.1, 6)], STEEL, 'z', 72); ringshape(x, 0, 25.5, 28.5, 7.5, 9, BRASS, 72, .3)
    for k in range(12): q = pol(x, 0, 27, k * 30); ball(q[0], q[1], 9, 1.9, STEEL)
    for k in range(3): q = pol(x, 0, 19, 90 + k * 120); strip(x, 0, *q, 3.4, 2.4, 9, 13, BRASS, .7); ball(q[0], q[1], 12, 3.4, BRASS)
    ringshape(x, 0, 11.5, 14, 9.6, 14, BRASS, 60, .6); cyl(x, 0, 6, 15, 5.5, BRASS); cyl(x, 0, 15, 16, 2.4, RUBY)
    x = spot('ty_star', 40, 40, 6)
    ICE = [mat(f'ice{i}', c, .1, spec=.9, emit=e) for i, (c, e) in enumerate((((.45, .80, 1), .8), ((.75, .94, 1), 1.0), ((.25, .60, .95), .7), ((.9, .98, 1), 1.2)))]
    for k in range(16):
        a0, a1 = 90 + k * 22.5, 90 + (k + 1) * 22.5; r0, r1 = (17, 9.5) if k % 2 == 0 else (9.5, 17)
        p, q = pol(x, 0, r0, a0), pol(x, 0, r1, a1); me = bpy.data.meshes.new('s'); me.from_pydata([(x * S, 0, 12 * S), (p[0] * S, p[1] * S, 2 * S), (q[0] * S, q[1] * S, 2 * S)], [], [(0, 1, 2)]); me.update(); add(me, 's', ICE[k % 4])
    x = spot('ty_watchman', 56, 56, 6)                                                # from above, walking up the page
    COAT, SKIN = mat('coat', (.035, .055, .13), .8, bump=.2, scale=60, var=.2), mat('skin', (.55, .32, .22), .6)
    o_ = lathe(x, -3, 0, [(8, 0), (9, 6), (8, 11), (4, 13), (.1, 13)], COAT, 'z', 40)
    for v in o_.data.vertices: v.co.x = x * S + (v.co.x - x * S) * 1.75
    for k in (-1, 1): ball(x + k * 12, -2, 10, 5, COAT); ball(x + k * 14, -2, 14.4, 1.4, BRASS)
    tube([(x + 13, -1, 9), (x + 15, 8, 10), (x + 11, 14, 11)], 3.4, COAT, 5); ball(x + 10.5, 15.5, 11, 2.6, SKIN); tube([(x - 13, -1, 9), (x - 14.5, 5, 8), (x - 13, 10, 8)], 3.4, COAT, 5); ball(x - 13, 11.5, 8, 2.4, SKIN)
    LAMP = mat('lantern', (1, .72, .34), emit=5); cyl(x + 10, 20, 6, 13, 3.6, LAMP, bevel=0); cyl(x + 10, 20, 13, 14.5, 4.4, BRASS); ringshape(x + 10, 20, 3.4, 4.6, 5, 7, BRASS, 30, .2)
    cyl(x, 0, 12, 19, 7.4, COAT); prism([pol(x, 1, 10.5, t) for t in range(20, 161, 10)] + [(x - 7, 1), (x + 7, 1)], 14, 15.4, IRON, .4); ringshape(x, 0, 7.2, 8, 14.5, 16, BRASS, 40, .1); ball(x, 7.4, 17, 1.6, BRASS)
    x = spot('ty_gear', 66, 66, 5)
    gearshape(x, 0, 31, 18, 6, 17, BRASS, None, 6, 0, .9); ringshape(x, 0, 21.5, 24, 16.5, 18.5, STEEL, 60, .4); cyl(x, 0, 6, 21, 9, STEEL); ball(x, 0, 20, 6, RUBY)
    x = spot('ty_wheel', 48, 48, 5)
    WET = mat('wet', (.16, .36, .42), .25, var=.2, scale=20)
    ringshape(x, 0, 17.5, 20, 5, 9, BRASS, 60, .4); ringshape(x, 0, 6, 7.5, 5, 9, BRASS, 40, .4)
    for k in range(10): a, b = pol(x, 0, 6, k * 36), pol(x, 0, 22.5, k * 36); strip(*a, *b, 1.4, 3.6, 5, 11, WET, .4)
    cyl(x, 0, 4, 13, 3.6, BRASS)
    x = spot('ty_plunger', 34, 70)
    lathe(x, 0, 8, [(4, 14), (9, 15), (10, 18), (10, 22), (8, 25), (.1, 25)], RUBBER)
    lathe(x, 0, 8, [(3, -35), (3, 14)], STEEL)
    tube([(x + 7.5 * math.cos(t * .5), -33 + t * .62, 8 + 7.5 * math.sin(t * .5)) for t in range(76)], 1.2, BRASS, 3)
    for side_, g in (('left', 1), ('right', -1)):
        x = spot(f'ty_flipper_{side_}', 132, 36); px_ = x - 48 * g                          # the pivot
        def cap(r0, r1):
            a = math.degrees(math.asin((r0 - r1) / 80)); q = [(r0 * math.cos(math.radians(t)), r0 * math.sin(math.radians(t))) for t in rng(90 - a, 270 + a, 9)] + [(80 + r1 * math.cos(math.radians(t)), r1 * math.sin(math.radians(t))) for t in rng(-90 + a, 90 - a, 12)]
            return [(px_ + g * u, v) for u, v in q]
        prism(cap(10.2, 4.2), -2, 13, CREAM, 1.6); prism(cap(12, 6), 1, 8, RUBBER, 1.6)
        prism([(px_ + g * a, b) for a, b in ((14, 2.8), (52, 1.6), (70, 0), (52, -1.6), (14, -2.8))], 12.8, 13.8, INK, .2); ringshape(px_ + g * 44, 0, 1.6, 3.6, 12.8, 13.8, INK, 30, 0)
        cyl(px_, 0, 12, 16, 7, BRASS); cyl(px_, 0, 16, 17, 2.6, RUBY)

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
def pt(x, y, z, color, e, r, c, spec=.5):
    d = bpy.data.lights.new('p', 'POINT'); d.color = color; d.energy = e; d.shadow_soft_size = r; d.specular_factor = spec; o = bpy.data.objects.new('p', d); o.location = (x * S, (y + z * OB) * S, z * S); coll(c).objects.link(o)
# night: the moon comes in through tall windows and lies across the floor
MOON = Vector((-.62, .50, .80)).normalized()
sun('moon', MOON, (.62, .82, 1), 4.8, .11, 'nightlights'); sun('fill', (.5, .4, 1.2), (.30, .52, .62), .50, 60, 'nightlights')
for x, y, z, e in ((110, 210, 110, 3.2), (470, 210, 110, 3.2), (284, 330, 150, 2.6), (166, 1010, 120, 2.6), (402, 1010, 120, 2.6), (284, 850, 100, 1.8), (110, 800, 110, 2.0), (458, 800, 110, 2.0)): pt(x, y, z, (1, .70, .38), e, .2, 'nightlights')
cur = 'gobo'                                                                      # the wall with the windows in it, above the camera
def gobo():
    Z = 2600.; ox, oy = MOON.x / MOON.z * Z, MOON.y / MOON.z * Z; ang = math.radians(-28)
    def P(u, v): return ((306 + u * math.cos(ang) - v * math.sin(ang) + ox), (600 + u * math.sin(ang) + v * math.cos(ang) + oy))
    def slab(u0, v0, u1, v1):
        me = bpy.data.meshes.new('g'); me.from_pydata([(p[0] * S, p[1] * S, Z * S) for p in (P(u0, v0), P(u1, v0), P(u1, v1), P(u0, v1))], [], [(0, 1, 2, 3)]); me.update(); add(me, 'g', INK)
    VT, VB_ = 430, -430; slab(-1800, VT, 1800, 1800); slab(-1800, -1800, 1800, VB_)
    W_, G = 104, 150; us = [k * (W_ + G) - W_ / 2 + 20 for k in range(-4, 5)]; prev = -1800
    for u in us:
        slab(prev, VB_, u, VT); prev = u + W_; slab(u + W_ / 2 - 3, VB_, u + W_ / 2 + 3, VT)
        for v in range(VB_, VT, 86): slab(u, v - 3, u + W_, v + 3)
    slab(prev, VB_, 1800, VT)
gobo()
# lit: every lamp in the house
sun('sunl', (-.5, .7, 1.1), (1, .84, .62), 1.5, 25, 'daylights')
for x, y, z, e in ((284, 565, 330, 60), (100, 300, 200, 13), (470, 300, 200, 13), (46, 700, 130, 5), (522, 700, 130, 5), (166, 1030, 170, 12), (402, 1030, 170, 12), (284, 880, 170, 9), (110, 90, 160, 8), (450, 90, 160, 8), (284, 1130, 150, 7), (-220, 300, 330, 45), (-220, 950, 330, 45), (820, 300, 330, 45), (820, 950, 330, 45)): pt(x, y, z, (1, .74, .44), e, .35, 'daylights')
sun('pm', (-.6, .8, .95), (.86, .93, 1), 2.6, 5, 'partlights'); sun('pw', (.7, -.7, .8), (1, .72, .42), 1.7, 14, 'partlights')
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
    for q, v in GLOW: q.default_value = v if on else 0
def shoot(name, rect, vis, bg, transparent=False, px=PX, exposure=0.):
    x0, y0, ww, hh = rect; show(vis)
    co.location = ((x0 + ww / 2) * S, (y0 + hh / 2) * S, 20); cam.ortho_scale = max(ww, hh) * S
    sc.render.resolution_x = round(ww * px); sc.render.resolution_y = round(hh * px); sc.render.resolution_percentage = 100
    sc.render.film_transparent = transparent; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA' if transparent else 'RGB'
    BG.inputs[0].default_value = (*bg[0], 1); BG.inputs[1].default_value = bg[1]; sc.view_settings.exposure = exposure
    sc.render.filepath = f'{OUT}/{name}.png'; bpy.ops.render.render(write_still=True); print('RENDERED', name, flush=True)
ART = (-400, -10, 1400, 1360); MAIN = (0, 0, 600, 1300)
NB = ((.16, .30, .36), .30); DB = ((1, .80, .55), .42); PB = ((.62, .62, .66), .75)
if 'night' in PASSES: shoot('ty_museum', ART, ['house', 'ramp', 'gobo', 'nightlights'], NB)
if 'lit' in PASSES: shoot('ty_museum_lit', ART, ['house', 'ramp', 'daylights'], DB)
if 'over' in PASSES: shoot('ty_over', MAIN, ['ramp', 'partlights'], (PB[0], .5), True, exposure=-.55)
if 'parts' in PASSES:
    for n, (x, y, ww, hh, px) in PARTS.items(): shoot(n, (x, y, ww, hh), ['parts', 'partlights'], PB, True, px, .1)
