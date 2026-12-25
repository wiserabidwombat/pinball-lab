"""Window Seat: the whole machine, modelled and lit in Blender (Cycles). World points / 100 = Blender units, no shear: the
camera is a real one (ws_layout.project). Every lamp is its own light group and shines white; the game colours and mixes
them live. Used by ws_render.py."""
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ws_layout as L
from ws_table_sets import lampsets
S = .01
random.seed(16)
ART = None
# state the renderer can change: how far each flipper is raised (0..1), plunger pull, spinner angle, rings down, rubbers out
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
COL = {}
def coll(n):
    if n not in COL: c = bpy.data.collections.new(n); sc.collection.children.link(c); COL[n] = c
    return COL[n]
cur = ['table']
# ------------------------------------------------------------------ materials
def nodes(name):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; return m, t.nodes, t.links, t.nodes['Principled BSDF']
def mat(name, color, rough=.5, metal=0., bump=0., scale=30., var=0., coat=0., coat_rough=.05, spec=.5, sss=0., aniso=0.):
    m, n, l, b = nodes(name); I = b.inputs
    I['Base Color'].default_value = (*color, 1); I['Roughness'].default_value = rough; I['Metallic'].default_value = metal; I['Specular IOR Level'].default_value = spec
    I['Coat Weight'].default_value = coat; I['Coat Roughness'].default_value = coat_rough
    if sss: I['Subsurface Weight'].default_value = sss; I['Subsurface Radius'].default_value = (.05, .03, .02); I['Subsurface Scale'].default_value = 1
    if aniso: I['Anisotropic'].default_value = aniso
    if var or bump:
        tc = n.new('ShaderNodeTexCoord'); no = n.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = scale; no.inputs['Detail'].default_value = 6; l.new(tc.outputs['Object'], no.inputs['Vector'])
        if var:
            r = n.new('ShaderNodeMapRange'); r.inputs[1].default_value = .3; r.inputs[2].default_value = .7; r.inputs[3].default_value = max(0, rough - var); r.inputs[4].default_value = rough + var
            l.new(no.outputs[0], r.inputs[0]); l.new(r.outputs[0], I['Roughness'])
        if bump:
            bp = n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = .01; l.new(no.outputs[0], bp.inputs['Height']); l.new(bp.outputs[0], I['Normal'])
    return m
def image(n, l, path, coord=None, ext='EXTEND', cs='sRGB'):
    t = n.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(os.path.join(ART, path + '.png'), check_existing=True); t.image.colorspace_settings.name = cs; t.extension = ext; t.interpolation = 'Cubic'
    if coord is not None: l.new(coord, t.inputs[0])
    return t
def printed(name, path, rough=.4, coat=1., coat_rough=.04, trans=0.):
    m, n, l, b = nodes(name); uv = n.new('ShaderNodeUVMap'); t = image(n, l, path, uv.outputs[0]); l.new(t.outputs[0], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough; b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = coat_rough
    if trans:                                                    # a printed plastic: the bulb behind it glows through the ink
        tr = n.new('ShaderNodeBsdfTranslucent'); l.new(t.outputs[0], tr.inputs[0]); mx = n.new('ShaderNodeMixShader'); mx.inputs[0].default_value = trans
        l.new(b.outputs[0], mx.inputs[1]); l.new(tr.outputs[0], mx.inputs[2]); l.new(mx.outputs[0], n['Material Output'].inputs[0])
    return m
def acrylic(name, tint=(.97, .985, .98), refl=1.):
    """Clear sheet plastic as one thin surface: reflects by the angle, tints what is behind."""
    m, n, l, b = nodes(name); n.remove(b); fr = n.new('ShaderNodeFresnel'); fr.inputs[0].default_value = 1.5; tr = n.new('ShaderNodeBsdfTransparent'); tr.inputs[0].default_value = (*tint, 1)
    gl = n.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value = .03; mu = n.new('ShaderNodeMath'); mu.operation = 'MULTIPLY'; mu.inputs[1].default_value = 1.7 * refl; mu.use_clamp = True; l.new(fr.outputs[0], mu.inputs[0])
    lp = n.new('ShaderNodeLightPath'); inv = n.new('ShaderNodeMath'); inv.operation = 'SUBTRACT'; inv.inputs[0].default_value = 1; l.new(lp.outputs['Is Shadow Ray'], inv.inputs[1]); m2 = n.new('ShaderNodeMath'); m2.operation = 'MULTIPLY'; l.new(mu.outputs[0], m2.inputs[0]); l.new(inv.outputs[0], m2.inputs[1])
    mx = n.new('ShaderNodeMixShader'); l.new(m2.outputs[0], mx.inputs[0]); l.new(tr.outputs[0], mx.inputs[1]); l.new(gl.outputs[0], mx.inputs[2]); l.new(mx.outputs[0], n['Material Output'].inputs[0]); return m
def emit(name, e, color=(1, 1, 1)):
    m, n, l, b = nodes(name); b.inputs['Base Color'].default_value = (.8, .8, .8, 1); b.inputs['Emission Color'].default_value = (*color, 1); b.inputs['Emission Strength'].default_value = e; b.inputs['Roughness'].default_value = .3; return m
# ------------------------------------------------------------------ shapes
def add(me, m, bevel=0, seg=2, group=None, smooth=False):
    o = bpy.data.objects.new('o', me); coll(cur[0]).objects.link(o)
    if m is not None: me.materials.append(m)
    if smooth: me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    if bevel: b = o.modifiers.new('b', 'BEVEL'); b.width = bevel * S; b.segments = seg; b.limit_method = 'ANGLE'; b.angle_limit = math.radians(35); b.harden_normals = False
    if group: o.lightgroup = group
    return o
def mesh(v, f, recalc=True):
    me = bpy.data.meshes.new('m'); me.from_pydata([(a * S, b * S, c * S) for a, b, c in v], [], f); me.update()
    if recalc: bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    return me
def prism(poly, z0, z1, m, bevel=0, **k):
    n = len(poly); v = [(*p[:2], z0) for p in poly] + [(*p[:2], z1) for p in poly]
    return add(mesh(v, [tuple(range(n, 2 * n)), tuple(range(n))[::-1]] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]), m, bevel, **k)
def box(x0, y0, x1, y1, z0, z1, m, bevel=0, **k): return prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, m, bevel, **k)
def uvflat(o, x0, y0, x1, y1, fn=None):
    me = o.data; uv = me.uv_layers.new(name='UVMap')
    for lp in me.loops: q = me.vertices[lp.vertex_index].co / S; a, b = (q.x, q.y) if fn is None else fn(q); uv.data[lp.index].uv = ((a - x0) / (x1 - x0), (b - y0) / (y1 - y0))
def offset(pts, d):
    out = []
    def nrm(u, v): l = math.hypot(v[0] - u[0], v[1] - u[1]) or 1; return (-(v[1] - u[1]) / l, (v[0] - u[0]) / l)
    for i, p in enumerate(pts):
        if i == 0: n = nrm(p, pts[1]); k = 1
        elif i == len(pts) - 1: n = nrm(pts[-2], p); k = 1
        else: q, r = nrm(pts[i - 1], p), nrm(p, pts[i + 1]); n = (q[0] + r[0], q[1] + r[1]); l = math.hypot(*n) or 1; n = (n[0] / l, n[1] / l); k = 1 / max(.45, n[0] * q[0] + n[1] * q[1])
        out.append((p[0] + n[0] * d * k, p[1] + n[1] * d * k))
    return out
def dedupe(p): return [q for i, q in enumerate(p) if i == 0 or math.dist(q, p[i - 1]) > .4]
def strip(pts, d0, d1, z0, z1, m, bevel=.5, **k):
    """A wall along a line, from d0 to d1 to its left."""
    pts = dedupe(pts); a, b = offset(pts, d0), offset(pts, d1); n = len(pts); v = []
    for q, z in ((a, z0), (b, z0), (b, z1), (a, z1)): v += [(x, y, z) for x, y in q]
    f = [(q * n + i, (q + 1) % 4 * n + i, (q + 1) % 4 * n + i + 1, q * n + i + 1) for i in range(n - 1) for q in range(4)] + [(0, 3 * n, 2 * n, n), (n - 1, 2 * n - 1, 3 * n - 1, 4 * n - 1)]
    return add(mesh(v, f), m, bevel, **k)
def tube(pts, r, m, cyc=False, res=5, group=None):
    c = bpy.data.curves.new('t', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = r * S; c.bevel_resolution = res; c.use_fill_caps = True; s = c.splines.new('POLY'); s.points.add(len(pts) - 1); s.use_cyclic_u = cyc
    for q, p in zip(s.points, pts): q.co = (p[0] * S, p[1] * S, p[2] * S, 1)
    s.use_smooth = True; o = bpy.data.objects.new('t', c); coll(cur[0]).objects.link(o); c.materials.append(m)
    if group: o.lightgroup = group
    return o
def lathe(x, y, prof, m, n=48, group=None, split=38):
    v, f = [], []
    for r, z in prof: v += [(x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n), z) for i in range(n)]
    for j in range(len(prof) - 1): f += [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for i in range(n)]
    f += [tuple(range(n)), tuple(range((len(prof) - 1) * n, len(prof) * n))]
    o = add(mesh(v, f), m, smooth=True, group=group); e = o.modifiers.new('e', 'EDGE_SPLIT'); e.split_angle = math.radians(split); return o
def sphere(x, y, z, r, m, sz=1., group=None, seg=24):
    me = bpy.data.meshes.new('s'); bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=r * S); bm.to_mesh(me); bm.free(); me.transform(Matrix.Translation((x * S, y * S, z * S)) @ Matrix.Diagonal((1, 1, sz, 1))); return add(me, m, smooth=True, group=group)
def text(t, m, size, depth, mw, font=None, align='CENTER', group=None, bevel=.15):
    c = bpy.data.curves.new('x', 'FONT'); c.body = t; c.size = size * S; c.extrude = depth * S / 2; c.align_x = align; c.align_y = 'CENTER'; c.bevel_depth = bevel * S
    if font: c.font = bpy.data.fonts.load(font, check_existing=True)
    o = bpy.data.objects.new('x', c); o.matrix_world = mw; coll(cur[0]).objects.link(o); c.materials.append(m)
    if group: o.lightgroup = group
    return o
def join_move(objs, mw):
    for o in objs: o.matrix_world = mw @ o.matrix_world
def light(kind, x, y, z, e, r, group, aim=None, size=None, spread=None, spot=None, blend=.4, color=(1, 1, 1)):
    d = bpy.data.lights.new('l', kind); d.energy = e; d.color = color
    if kind == 'POINT': d.shadow_soft_size = r * S
    if kind == 'SPOT': d.shadow_soft_size = r * S; d.spot_size = math.radians(spot); d.spot_blend = blend
    if kind == 'AREA': d.shape = 'RECTANGLE'; d.size, d.size_y = size[0] * S, size[1] * S; d.spread = math.radians(spread or 180)
    if kind == 'SUN': d.angle = math.radians(r)
    o = bpy.data.objects.new('l', d); coll(cur[0]).objects.link(o); o.lightgroup = group; mw = Matrix.Translation((x * S, y * S, z * S))
    if aim: mw = mw @ (Vector((x, y, z)) - Vector(aim)).to_track_quat('Z', 'Y').to_matrix().to_4x4()
    o.matrix_world = mw
    return o
def screw(x, y, z, r=3.2, nut=False):
    if nut: prism([(x + r * 1.25 * math.cos(k * math.pi / 3 + .3), y + r * 1.25 * math.sin(k * math.pi / 3 + .3)) for k in range(6)], z, z + 3, CHROME, .4); lathe(x, y, [(r * .55, z), (r * .55, z + 5), (r * .3, z + 5.6)], CHROME, 20)
    else: lathe(x, y, [(r, z), (r * .96, z + .8), (r * .6, z + 1.7), (.1, z + 2)], CHROME, 24); a = random.uniform(0, 3.14); box(0, 0, 0, 0, 0, 0, None) if False else None
def bulb(x, y, z, group, e=60, r=4.2):
    """A little wedge-base lamp: glass envelope that glows, on a black socket, and the light it throws."""
    lathe(x, y, [(3.6, 0), (3.6, z - r * .8), (2.4, z - r * .8)], BLACK, 20); sphere(x, y, z, r, emit('bulb', e / 9), 1.25, group, 16); light('POINT', x, y, z + r * 1.4 + .6, e / 5, 2, group)
def post(x, y, h=30, r=4, rubber=None, rz=17, cap=True):
    lathe(x, y, [(r * 1.5, 0), (r * 1.5, 2), (r * .8, 3), (r * .75, h - 5), (r * 1.1, h - 4), (r * 1.1, h - 1), (r * .7, h)], CHROME, 28)
    if rubber: torus(x, y, rz, r * 1.0 + 1.2, 2.6, rubber)
def torus(x, y, z, R, r, m, n=48, k=14, group=None):
    v = [(x + (R + r * math.cos(2 * math.pi * j / k)) * math.cos(2 * math.pi * i / n), y + (R + r * math.cos(2 * math.pi * j / k)) * math.sin(2 * math.pi * i / n), z + r * math.sin(2 * math.pi * j / k)) for i in range(n) for j in range(k)]
    return add(mesh(v, [(i * k + j, (i + 1) % n * k + j, (i + 1) % n * k + (j + 1) % k, i * k + (j + 1) % k) for i in range(n) for j in range(k)]), m, smooth=True, group=group)

def build(art, state=None):
    global ART, CHROME, STEEL, BLACK, RAILS, SLUNG
    ART = art; st = dict(left=0., right=0., plunger=0., spin=0., ring=0., sling=0.); st.update(state or {}); SLUNG = st['sling']
    CHROME = mat('chrome', (.93, .93, .94), .045, 1.); STEEL = mat('steel', (.74, .75, .77), .15, 1., aniso=.6); RAILS = mat('siderail', (.66, .67, .69), .24, 1., aniso=.7); BLACK = mat('black', (.012, .012, .014), .35, coat=.3)
    RAIL = mat('rail', (.010, .014, .020), .28, coat=1., coat_rough=.08, bump=.015, scale=5); WHITE = mat('whiteplastic', (.80, .77, .70), .28, coat=.5, sss=.25); CREAM = mat('cream', (.83, .72, .50), .22, coat=.8, sss=.2)
    RED = mat('redrubber', (.50, .018, .012), .48, spec=.4, bump=.04, scale=80); WRUB = mat('whiterubber', (.78, .75, .68), .55, spec=.35); REDP = mat('redplastic', (.55, .02, .012), .15, coat=1.); BRASS = mat('brass', (.86, .58, .22), .16, 1., var=.05)
    WOOD = mat('wood', (.20, .085, .035), .4, coat=.6, coat_rough=.15); 
    # ---- the playfield: a print under a deep polish, with fine swirls in it
    m, n, l, b = nodes('playfield'); uv = n.new('ShaderNodeUVMap'); t = image(n, l, 'ws_playfield', uv.outputs[0]); l.new(t.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .42; b.inputs['Coat Weight'].default_value = 1; b.inputs['Coat IOR'].default_value = 1.55
    tc = n.new('ShaderNodeTexCoord'); no = n.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = 3; no.inputs['Detail'].default_value = 9; l.new(tc.outputs['Object'], no.inputs['Vector']); r = n.new('ShaderNodeMapRange'); r.inputs[1].default_value = .35; r.inputs[2].default_value = .7; r.inputs[3].default_value = .025; r.inputs[4].default_value = .085; l.new(no.outputs[0], r.inputs[0]); l.new(r.outputs[0], b.inputs['Coat Roughness'])
    o = add(mesh([(0, 0, 0), (620, 0, 0), (620, 1200, 0), (0, 1200, 0)], [(0, 1, 2, 3)], False), m); uvflat(o, 0, 0, 620, 1200)
    lamps(); cabinet(RAIL, STEEL, WOOD); lower(RAIL, STEEL, WHITE, WRUB, RED, REDP); upper(RAIL, STEEL, WHITE, WRUB, RED, st); building(); movers(st, CREAM, RED, WHITE); ramps(); lights()

# ------------------------------------------------------------------ lamps in the playfield
def lamps():
    groups = lampsets()
    HUES = [(.98, .60, .10), (.95, .28, .38), (.42, .22, .80), (.26, .62, .20), (.12, .55, .72), (.88, .14, .08)]
    for name, (kind, x, y, a) in L.LAMPS.items():
        i = int(name[-1]) if name[-1].isdigit() else 0
        tint = {'arrow': ((.95, .85, .6) if i == 3 else HUES[(i if i < 3 else i - 1) % 6]), 'ring': (.95, .90, .80) if i != 3 else (.95, .5, .1), 'small': (.3, .75, .65) if name[:3] == 'shh' else (.95, .72, .2), 'round': (.95, .55, .1), 'star': (.95, .8, .3), 'step': (.85, .10, .07), 'bar': [(.95, .75, .2), (.95, .6, .12), (.95, .42, .08), (.9, .25, .06), (.85, .1, .05)][i % 5]}[kind]
        if name[:4] == 'kick': tint = (.3, .7, .3)
        if name == 'again': tint = (.9, .2, .1)
        if name[:4] == 'mult': tint = (.35, .6, .85)
        n = lambda r, k=40: [(x + r * math.cos(2 * math.pi * q / k), y + r * math.sin(2 * math.pi * q / k)) for q in range(k)]
        t = math.radians(a); turn = lambda p: [(x + u * math.cos(t) - v * math.sin(t), y + u * math.sin(t) + v * math.cos(t)) for u, v in p]
        polys = {'arrow': [turn([(0, 19), (15, -2), (7, -2), (7, -17), (-7, -17), (-7, -2), (-15, -2)])], 'ring': [n(12.5)], 'round': [n(13.2)], 'small': [n(9.4)], 'bar': [[(x - 12, y - 8), (x + 12, y - 8), (x + 12, y + 8), (x - 12, y + 8)]],
                 'star': [turn([((13 if k % 2 == 0 else 6) * math.sin(k * math.pi / 5), (13 if k % 2 == 0 else 6) * math.cos(k * math.pi / 5)) for k in range(10)])],
                 'step': [turn([(3.6 * 1.15 * math.cos(q) + (.6 if math.sin(q) > 0 else 0), 6.2 + 7.6 * math.sin(q)) for q in [2 * math.pi * k / 24 for k in range(24)]]), turn([(3.8 * math.cos(q), -7.0 + 3.6 * math.sin(q)) for q in [2 * math.pi * k / 20 for k in range(20)]])]}[kind]
        # the lens: coloured plastic with a facet pattern, and for some a black legend; the emission is the bulb behind it
        m, nn, l, b = nodes('lens_' + name); I = b.inputs; I['Roughness'].default_value = .18; I['Coat Weight'].default_value = 1; I['Coat Roughness'].default_value = .03
        tc = nn.new('ShaderNodeUVMap'); sep = nn.new('ShaderNodeSeparateXYZ'); l.new(tc.outputs[0], sep.inputs[0])
        def M(op, a_, b_=None):
            q = nn.new('ShaderNodeMath'); q.operation = op
            for k, w in enumerate((a_, b_)):
                if w is None: continue
                if isinstance(w, (int, float)): q.inputs[k].default_value = w
                else: l.new(w, q.inputs[k])
            return q.outputs[0]
        u, v = M('SUBTRACT', sep.outputs[0], .5), M('SUBTRACT', sep.outputs[1], .5); rr = M('SQRT', M('ADD', M('MULTIPLY', u, u), M('MULTIPLY', v, v))); ang = M('ARCTAN2', v, u)
        rays = M('ABSOLUTE', M('SINE', M('MULTIPLY', ang, 11))); hot = M('POWER', 2.718, M('MULTIPLY', M('MULTIPLY', rr, rr), -9)); glow = M('ADD', M('MULTIPLY', hot, M('ADD', .75, M('MULTIPLY', rays, .5))), .16)
        base = nn.new('ShaderNodeMix'); base.data_type = 'RGBA'; base.inputs['A'].default_value = (*[c * .30 for c in tint], 1); base.inputs['B'].default_value = (*[c * .62 for c in tint], 1); l.new(rays, base.inputs['Factor']); bc = base.outputs['Result']
        legend = 'ws_lens_' + name
        if os.path.exists(os.path.join(ART, legend + '.png')):
            t_ = image(nn, l, legend, tc.outputs[0]); inv = M('SUBTRACT', 1, t_.outputs[1]); glow = M('MULTIPLY', glow, inv); mx = nn.new('ShaderNodeMix'); mx.data_type = 'RGBA'; l.new(t_.outputs[1], mx.inputs['Factor']); l.new(bc, mx.inputs['A']); mx.inputs['B'].default_value = (.01, .01, .012, 1); bc = mx.outputs['Result']
        l.new(bc, I['Base Color']); I['Emission Color'].default_value = (1, 1, 1, 1); l.new(M('MULTIPLY', glow, 9), I['Emission Strength'])
        for p in polys: o = prism(p, -.5, .45, m, .25, group=groups[name]); uvflat(o, x - 14, y - 14, x + 14, y + 14)
        # what gets past the lens lights the lacquer round it
        light('POINT', x, y, 9, .5 if kind in ('small', 'step', 'bar') else .9, 5, groups[name])
# ------------------------------------------------------------------ the cabinet and the walls
def cabinet(RAIL, STEEL, WOOD):
    blade = mat('blade', (.010, .030, .040), .25, coat=1., coat_rough=.05)
    lw = [p for p in L.outer if p[0] < 306 and p[1] >= 229]; k = next(i for i, p in enumerate(L.outer) if p[1] > 1159.9)
    left = L.outer[2:k + 1]; rightA = L.outer[k:-1]
    prism([(0, 200)] + left + [(306.5, 1174), (0, 1174)], 0, 33, RAIL, 1.2)
    prism(rightA + [(620, 60), (620, 1174), (306.5, 1174)], 0, 33, RAIL, 1.2)
    strip(left, 0, 2.2, 0, 31, STEEL, .3); strip(rightA, 0, 2.2, 0, 31, STEEL, .3)
    rb = [p for p in L.right if 514 < p[1] < 761]; prism(rb + [(552, 515), (552, 760)], 0, 33, RAIL, 1.2); strip(rb, 0, 1.6, 0, 31, STEEL, .3)
    strip([(549.6, 930), (549.6, 232), (549.6, 60)], -1.6, 1.6, 0, 33, STEEL, .5); post(549, 931, 32, 3.2)
    for x in (-24, 620): box(x, -120, x + 24, 1420, -40, 128, WOOD, 2)
    for x, d in ((0, 1), (620, -1)): box(min(x, x + d * 1.5), -120, max(x, x + d * 1.5), 1330, 33, 128, blade, .3)
    for x in (-34, 612): box(x, -120, x + 42, 1420, 128, 133, RAILS, 2)
    # the apron, with its two cards
    ap = printed('apron', 'ws_apron', .35, 1.); o = prism([(0, 232), (20, 230), (239, 101), (329, 101), (546, 230), (546, -60), (0, -60)], 34, 37, ap, .8); uvflat(o, 0, 0, 620, 240)
    strip([(20, 230), (239, 101), (329, 101), (546, 230)], -2.5, 0, 0, 40, CHROME_(), .6)
    for nme, x, rot in (('ws_card1', 84, -30), ('ws_card2', 482, 30)):
        c = printed(nme, nme, .5, .6); o = box(-54, -26, 54, 26, 37.2, 37.9, c); uvflat(o, -54, -26, 54, 26); join_move([o], Matrix.Translation((x * S, 122 * S, 0)) @ Matrix.Rotation(math.radians(rot), 4, 'Z'))
        for dx in (-48, 48): t = math.radians(rot); screw(x + dx * math.cos(t), 122 + dx * math.sin(t), 38, 2.6)
    # the message glass in the apron
    x0, y0, x1, y1 = L.GLASS; box(x0 - 7, y0 - 6, x1 + 7, y1 + 6, 36.5, 39.5, RAIL, 1); glass = mat('msgglass', (.006, .005, .004), .06, coat=1., coat_rough=.02); box(x0, y0, x1, y1, 39.4, 39.9, glass, .1); tube([(x0 - 2, y0 - 2, 39.8), (x1 + 2, y0 - 2, 39.8), (x1 + 2, y1 + 2, 39.8), (x0 - 2, y1 + 2, 39.8)], 1.2, CHROME, True)
    light('AREA', (x0 + x1) / 2, (y0 + y1) / 2, 42, 7, 0, 'disp', ((x0 + x1) / 2, (y0 + y1) / 2, 100), (x1 - x0, y1 - y0))
    # shooter lane floor and ball trough lip
    box(551, 40, 593, 60, 0, 20, BLACK, 1)
    # painted night behind the building
    m, n, l, b = nodes('night'); tc = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(tc.outputs['Object'], sp.inputs[0]); r = n.new('ShaderNodeMapRange'); r.inputs[1].default_value = -2.4; r.inputs[2].default_value = 6.; l.new(sp.outputs[2], r.inputs[0]); rp = n.new('ShaderNodeValToRGB'); rp.color_ramp.elements[0].color = (.0, .0, .0, 1); rp.color_ramp.elements[1].color = (.008, .014, .035, 1); e_ = rp.color_ramp.elements.new(.52); e_.color = (.05, .10, .17, 1); l.new(r.outputs[0], rp.inputs[0]); l.new(rp.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .8
    box(-1600, 1372, 2200, 1380, -300, 1300, m)
    dark = mat('dark', (.006, .007, .010), .9); box(-900, -500, -34, 1800, -300, -260, dark); box(654, -500, 1500, 1800, -300, -260, dark)
def CHROME_(): return CHROME
def lower(RAIL, STEEL, WHITE, WRUB, RED, REDP):
    for g in (L.guideL, L.guideR): strip(g, -1.8, 1.8, 0, 25, STEEL, .7)
    for p in (L.guideL[0], L.guideR[0]): post(*p, 30, 3.4, RED, 15)
    for p in (L.railL[1], L.railR[1]): post(*p, 30, 3.2, RED, 15)
    for side, tri in (('L', L.slingL), ('R', L.slingR)):
        cx, cy = sum(p[0] for p in tri) / 3, sum(p[1] for p in tri) / 3
        for (x, y), r in zip(tri, (7, 5.5, 6)): lathe(x, y, [(r * .8, 0), (r * .8, 3), (r * .55, 4), (r * .55, 35)], CHROME, 28); torus(x, y, 16, r * .52, r * .48, WRUB)
        # the rubber band round the three posts
        hull = []
        for i in range(3):
            a, b_ = tri[i], tri[(i + 1) % 3]; r0, r1 = (7, 5.5, 6)[i] - 2.2, (7, 5.5, 6)[(i + 1) % 3] - 2.2; d = math.dist(a, b_); nx, ny = (b_[1] - a[1]) / d, -(b_[0] - a[0]) / d
            if (cx - a[0]) * nx + (cy - a[1]) * ny > 0: nx, ny = -nx, -ny
            hull += [(a[0] + nx * r0, a[1] + ny * r0, 16)] + [(a[0] + (b_[0] - a[0]) * f + nx * (r0 + 10 * SLUNG * math.sin(math.pi * f) ** .7), a[1] + (b_[1] - a[1]) * f + ny * (r0 + 10 * SLUNG * math.sin(math.pi * f) ** .7), 16) for f in ([q / 12 for q in range(1, 12)] if i == 2 and SLUNG else [])] + [(b_[0] + nx * r1, b_[1] + ny * r1, 16)]
        tube(hull, 2.3, WRUB, True)
        # the plastic: printed on the back, clear and polished at the edges, held up by nuts
        xs = [q[0] for q in tri]; ys = [q[1] for q in tri]; m_ = 16; pl = printed('sling' + side, 'ws_sling' + side, .3, 1., .03, .35)
        big = [(cx + (p[0] - cx) * 1.10, cy + (p[1] - cy) * 1.05) for p in tri]; o = prism(big, 35.5, 37.5, pl, .5); uvflat(o, min(xs) - m_, min(ys) - m_, max(xs) + m_, max(ys) + m_)
        for p in tri: screw(p[0] + (cx - p[0]) * .08, p[1] + (cy - p[1]) * .08, 37.5, 3.2, True)
        for fx, fy in ((.45, .20), (.2, .55), (.25, .25)): bulb(tri[1][0] + (tri[0][0] - tri[1][0]) * fy + (tri[2][0] - tri[1][0]) * fx, tri[1][1] + (tri[0][1] - tri[1][1]) * fy + (tri[2][1] - tri[1][1]) * fx, 20, 'gi')
    for x, y in ((10, 262), (10, 420), (10, 500), (610, 262), (610, 420)): pass
    for x, y in ((47, 262), (521, 262)): bulb(x + (-17 if x < 200 else 17), y + 6, 20, 'gi', 40)

# ------------------------------------------------------------------ above the ramps' mouths
def upper(RAIL, STEEL, WHITE, WRUB, RED, st):
    for w in (L.leftOrbitInner, L.rightOrbitInner, L.blockL, L.blockR, L.alleyL, L.alleyR): strip(w, -1.6, 1.6, 0, 27, STEEL, .6)
    for p in (L.leftOrbitInner[0], L.rightOrbitInner[0], L.blockL[1], L.blockR[1], L.alleyL[0], L.alleyR[0], L.leftOrbitInner[-1], L.rightOrbitInner[-1]): post(*p, 30, 3., RED, 14)
    for p in L.lanePosts: post(*p, 28, 3.2, WRUB, 14)
    for x in (*L.laneX, 103.5, 464.5): y = 1080 if 200 < x < 370 else 420; tube([(x, y - 17, -1), (x, y - 13, 3.4), (x, y, 5), (x, y + 13, 3.4), (x, y + 17, -1)], .75, CHROME)
    # clipped hedges and lamps on the two islands
    leaf = mat('leaf', (.035, .10, .030), .55, spec=.3)
    rnd = random.Random(4)
    for mirror in (False, True):
        for (x, y, r) in ((92, 905, 9), (112, 893, 8), (132, 882, 9), (168, 868, 9), (182, 850, 8), (184, 830, 8), (183, 808, 8), (184, 786, 9)):
            if mirror: x = 2 * L.CX - x
            me = bpy.data.meshes.new('h'); bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=4, radius=r * S)
            for q in bm.verts: q.co *= 1 + rnd.uniform(-.13, .13)
            bm.to_mesh(me); bm.free(); me.transform(Matrix.Translation((x * S, y * S, r * .8 * S))); add(me, leaf)
        for x, y in ((92, 860), (176, 890), (90, 765)): bulb(2 * L.CX - x if mirror else x, y, 18, 'gi2')
    for x, y in ((14, 1120), (60, 1150), (600, 1120), (552, 1150)): lathe(x, y, [(3, 33), (3, 40), (2, 41)], BLACK); sphere(x, y, 45, 4.5, emit('bulb', 8), 1.2, 'gi2', 16)
    for x, y in ((8, 640), (8, 700), (612, 330), (612, 480), (612, 640), (612, 800), (526, 590), (526, 650), (12, 860), (12, 980), (608, 960)): lathe(x, y, [(3, 33), (3, 38), (2, 39)], BLACK, 20); sphere(x, y, 42, 3.8, emit('bulb', 6), 1.2, 'gi2' if y > 700 else 'gi', 16); light('POINT', x, y, 52, 15, 3, 'gi2' if y > 700 else 'gi')
    # the telephone and the hole under it
    body = mat('bakelite', (.010, .010, .012), .10, coat=1., coat_rough=.02); ivory = mat('dialface', (.75, .70, .58), .35, coat=.6)
    strip(L.phone[2:7], -1.6, 1.6, 0, 27, STEEL, .6); strip([(254, 826), (314, 826)], -1, 1, 0, 26, BLACK, .4)
    for x in (252, 316): post(x, 802, 29, 3.2, RED, 14)
    prism([(249, 799), (319, 799), (319, 875), (284, 896), (249, 875)], 28, 31, body, .8)
    tube([(252, 797.5, 24), (252, 797.5, 33), (316, 797.5, 33), (316, 797.5, 24)], 1.5, CHROME)
    light('POINT', 284, 818, 15, 2.0, 5, 'ph')
    prev = cur[0]; before = set(coll(prev).objects)
    v = []; base = [(-31, -26), (31, -26), (31, 24), (-31, 24)]; top = [(-19, -6), (19, -6), (17, 17), (-17, 17)]
    o = add(mesh([(*p, 0) for p in base] + [(*p, 5) for p in base] + [(*p, 23) for p in top], [(3, 2, 1, 0)] + [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)] + [(4 + i, 4 + (i + 1) % 4, 8 + (i + 1) % 4, 8 + i) for i in range(4)] + [(8, 9, 10, 11)]), body, 3.5, 4)
    for x in (-15, 15): lathe(x, 8, [(4, 20), (4, 28), (2.6, 30)], body, 24)
    tube([(-30, 8, 31), (-20, 8, 34.5), (0, 8, 36), (20, 8, 34.5), (30, 8, 31)], 4.4, body)
    for x in (-32, 32): lathe(x, 8, [(6, 21), (9.6, 24), (9.6, 27), (6.5, 32), (3, 34)], body, 32)
    d = [lathe(0, 0, [(15.5, 0), (15.5, 1.6), (14.6, 2.2)], CHROME, 48), lathe(0, 0, [(13.8, 2), (13.8, 3.4), (13.2, 3.8)], ivory, 48), lathe(0, 0, [(5, 3.8), (5, 5), (4, 5.4)], CHROME, 32)]
    for k in range(10): a = math.radians(60 + k * 29); d.append(lathe(9.6 * math.cos(a), 9.6 * math.sin(a), [(2.05, 3.8), (2.05, 4.0)], BLACK, 20))
    d.append(tube([(11 * math.cos(-.6), 11 * math.sin(-.6), 4.4), (15 * math.cos(-.8), 15 * math.sin(-.8), 4.6)], .7, CHROME))
    slope = math.atan2(18, 20); join_move(d, Matrix.Translation((0, -15.4 * S, 14.6 * S)) @ Matrix.Rotation(slope * .97, 4, 'X'))
    join_move([q for q in coll(prev).objects if q not in before], Matrix.Translation((284 * S, 843 * S, 31 * S)) @ Matrix.Rotation(math.radians(5), 4, 'Z'))
    # pop bumpers
    for i, ((x, y), r) in enumerate(L.bumpers):
        g = 'b%d' % i; skirt = mat('skirt', (.80, .76, .66), .3, coat=.6)
        lathe(x, y, [(27, 1), (28.5, 5), (24, 8), (18, 9)], skirt); lathe(x, y, [(17, 0), (17, 38), (15, 39)], mat('bbody', (.70, .66, .56), .3, coat=.5, sss=.3))
        z = 25 - 10 * st['ring']; torus(x, y, z, 26.5, 2.0, CHROME, 64); [tube([(x + 21 * c, y + 21 * s, z + 14), (x + 21 * c, y + 21 * s, z), (x + 26 * c, y + 26 * s, z)], 1.1, CHROME) for c, s in ((1, 0), (-1, 0))]
        cap = printed('cap', 'ws_cap', .22, 1., .02, .55); prof = [(30, 41), (33.5, 42), (34, 45), (31, 49), (22, 52.5), (10, 54), (.1, 54.4)]; o = lathe(x, y, prof, cap, 64); uvflat(o, x - 40, y - 40, x + 40, y + 40)
        sphere(x, y, 34, 5, emit('bulbb', 22), 1., g, 16); light('POINT', x, y, 40.2, 1.5, 4, g); light('POINT', x, y, 24, 2.2, 14, g) if False else None
        for k in range(6): a = k * math.pi / 3; light('POINT', x + 22 * math.cos(a), y + 22 * math.sin(a), 37, .35, 3, g)
        screw(x + 14, y, 53, 2.2); screw(x - 14, y, 53, 2.2)
    # S, H, H
    import ws_layout
    for i, (a, b_) in enumerate(L.hide):
        mx, my = (a[0] + b_[0]) / 2, (a[1] + b_[1]) / 2; ang = math.atan2(b_[1] - a[1], b_[0] - a[0])
        face = mat('target', (.82, .74, .55), .25, coat=.8); ob = [box(-12.4, 0, 12.4, 3.2, 3, 27, face, .8), box(-4, 3.2, 4, 5, 0, 24, STEEL, .3)]
        ob += [text('SHH'[i], mat('ink', (.35, .02, .015), .3), 21, .5, Matrix.Translation((0, -.1 * S, 15 * S)) @ Matrix.Rotation(math.pi / 2, 4, 'X'), CAPS, bevel=0)]
        join_move(ob, Matrix.Translation((mx * S, my * S, 0)) @ Matrix.Rotation(ang, 4, 'Z'))
    # the flap at the top of the plunger lane
    (x0, y0), (x1, y1) = L.gate; tube([(x0, y0, 30), (x1, y1, 30)], 1.3, CHROME); [tube([(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, 30), (x0 + (x1 - x0) * f + 2, y0 + (y1 - y0) * f - 3, 6)], .9, CHROME) for f in (.35, .65)]
    # police lamps
    for x, g, c in ((26, 'fl', (.60, .012, .012)), (594, 'fr', (.02, .06, .60))):
        y = 1010 if x < 300 else 1060; y = 1090
        lathe(x if x < 300 else 604, y, [(15, 33), (15, 37), (13, 39)], CHROME); m, n, l, b = nodes('dome'); b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Transmission Weight'].default_value = .85; b.inputs['Roughness'].default_value = .08; b.inputs['Coat Weight'].default_value = 1
        xx = x if x < 300 else 604
        lathe(xx, y, [(12.5, 39), (12.8, 46), (11, 54), (6.5, 60), (.1, 62)], m, 48, split=60); sphere(xx, y, 47, 4, emit('fb', 260), 1.4, g, 16); light('POINT', xx, y, 66, 30, 6, g)
CAPS = None

# ------------------------------------------------------------------ the building across the yard
def building():
    lean = Matrix.Translation((0, L.FAC_Y * S, L.FAC_Z * S)) @ Matrix.Rotation(-L.FAC_LEAN, 4, 'X')
    before = set(coll(cur[0]).objects); X0, X1, HH = L.FAC_X0, L.FAC_X1, L.FAC_H
    m, n, l, b = nodes('brick'); tc = n.new('ShaderNodeTexCoord'); mp = n.new('ShaderNodeMapping'); mp.inputs['Rotation'].default_value = (math.pi / 2, 0, 0); l.new(tc.outputs['Object'], mp.inputs[0]); br = n.new('ShaderNodeTexBrick'); l.new(mp.outputs[0], br.inputs[0])
    br.inputs['Scale'].default_value = 1; br.inputs['Brick Width'].default_value = .115; br.inputs['Row Height'].default_value = .042; br.inputs['Mortar Size'].default_value = .0045; br.inputs['Mortar Smooth'].default_value = .3; br.inputs['Color1'].default_value = (.20, .060, .035, 1); br.inputs['Color2'].default_value = (.12, .040, .028, 1); br.inputs['Mortar'].default_value = (.11, .09, .075, 1); br.inputs['Bias'].default_value = -.1
    ns = n.new('ShaderNodeTexNoise'); ns.inputs['Scale'].default_value = 1.6; ns.inputs['Detail'].default_value = 8; l.new(tc.outputs['Object'], ns.inputs['Vector']); mu = n.new('ShaderNodeMix'); mu.data_type = 'RGBA'; mu.blend_type = 'MULTIPLY'; mu.inputs['Factor'].default_value = .75; l.new(br.outputs[0], mu.inputs['A']); r = n.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position = .35; r.color_ramp.elements[0].color = (.35, .33, .33, 1); r.color_ramp.elements[1].position = .7; r.color_ramp.elements[1].color = (1.25, 1.15, 1.05, 1); l.new(ns.outputs[0], r.inputs[0]); l.new(r.outputs[0], mu.inputs['B']); l.new(mu.outputs['Result'], b.inputs['Base Color'])
    bp = n.new('ShaderNodeBump'); bp.invert = True; bp.inputs['Strength'].default_value = .8; bp.inputs['Distance'].default_value = .012; l.new(br.outputs[1], bp.inputs['Height']); l.new(bp.outputs[0], b.inputs['Normal']); b.inputs['Roughness'].default_value = .82; BR = m
    STONE = mat('stone', (.30, .27, .22), .7, bump=.25, scale=25); FRAME = mat('frame', (.55, .50, .40), .45, bump=.1, scale=40); IRON = mat('iron', (.012, .014, .016), .4, .4, spec=.5); INT = mat('room', (.35, .28, .2), .8)
    # wall with holes, in the plane y = 0 (front) .. 8 (back)
    xs = sorted({X0, X1} | {q for i in range(6) for q in (L.window(i)[0], L.window(i)[2])}); ts = sorted({0, HH} | {q for i in range(6) for q in (L.window(i)[1], L.window(i)[3])}); holes = [L.window(i) for i in range(6)]
    for a, b_ in zip(xs, xs[1:]):
        for c, d in zip(ts, ts[1:]):
            if any(abs(h[0] - a) < .1 and abs(h[1] - c) < .1 for h in holes): continue
            box(a, 0, b_, 9, c, d, BR)
    for i in range(6):
        x0, t0, x1, t1 = L.window(i); g = 'w%d' % i; w = (x1 - x0)
        box(x0 - 7, -5, x1 + 7, 6, t0 - 6, t0, STONE, .8); box(x0 - 5, -2.2, x1 + 5, 4, t1, t1 + 9, STONE, .7)                   # sill and lintel
        prism([((x0 + x1) / 2 - 6, -3.6), ((x0 + x1) / 2 + 6, -3.6), ((x0 + x1) / 2 + 4, 3), ((x0 + x1) / 2 - 4, 3)], t1 - .5, t1 + 11, STONE, .6)
        for a, b_, c, d in ((x0, x0 + 5, t0, t1), (x1 - 5, x1, t0, t1), (x0, x1, t0, t0 + 4), (x0, x1, t1 - 4, t1), ((x0 + x1) / 2 - 1.6, (x0 + x1) / 2 + 1.6, t0, t1), (x0, x1, (t0 + t1) / 2 + 9, (t0 + t1) / 2 + 12)): box(a, 3, b_, 8, c, d, FRAME, .5)
        # the drawn curtain: cloth with folds, lit from the room behind it
        m, n, l, b = nodes('curtain'); tc = n.new('ShaderNodeUVMap'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(tc.outputs[0], sp.inputs[0])
        def M(op, *w_):
            q = n.new('ShaderNodeMath'); q.operation = op
            for k, z in enumerate(w_):
                if isinstance(z, (int, float)): q.inputs[k].default_value = z
                else: l.new(z, q.inputs[k])
            return q.outputs[0]
        u, v = sp.outputs[0], sp.outputs[1]; du, dv = M('SUBTRACT', u, .5), M('SUBTRACT', v, .62); hot = M('POWER', 2.718, M('MULTIPLY', M('ADD', M('MULTIPLY', du, du), M('MULTIPLY', M('MULTIPLY', dv, dv), .8)), -3.2)); fold = M('ADD', .90, M('MULTIPLY', M('SINE', M('ADD', M('MULTIPLY', u, 62), M('MULTIPLY', M('SINE', M('MULTIPLY', u, 23)), 2.5))), .10))
        e = M('MULTIPLY', M('MULTIPLY', hot, fold), 3.2); b.inputs['Base Color'].default_value = (.45, .40, .33, 1); b.inputs['Roughness'].default_value = .9; b.inputs['Emission Color'].default_value = (1, 1, 1, 1); l.new(e, b.inputs['Emission Strength'])
        o = add(mesh([(x0, 8.5, t0), (x1, 8.5, t0), (x1, 8.5, t1), (x0, 8.5, t1)], [(0, 1, 2, 3)], False), m, group=g); uvflat(o, x0, t0, x1, t1, lambda q: (q.x, q.z))
        gl = acrylic('pane', (1, 1, 1), .8); add(mesh([(x0, 5.5, t0), (x1, 5.5, t0), (x1, 5.5, t1), (x0, 5.5, t1)], [(0, 1, 2, 3)], False), gl)
    # cornice, courses, pipe
    box(X0 - 8, -10, X1 + 8, 12, HH, HH + 7, STONE, 1.5); box(X0 - 4, -6, X1 + 4, 10, HH - 6, HH, STONE, 1); [box(x, -7, x + 6, 2, HH - 14, HH - 5, STONE, .7) for x in range(int(X0), int(X1), 22)]
    box(X0, -2, X1, 4, L.WINT[0] + L.WIN_H + 16, L.WINT[0] + L.WIN_H + 20, STONE, .6); box(X0, -4, X1, 4, 0, 12, STONE, 1)
    for x in (206, 397): tube([(x, -4, 0), (x, -4, HH - 8)], 2.4, IRON); [box(x - 4, -6, x + 4, 0, z, z + 3, IRON, .4) for z in (30, 110, 200)]
    # an iron balcony and its ladder, between the middle windows
    for z in (L.WINT[1] - 9,):
        x0, x1 = 226, 378; box(x0, -26, x1, 0, z, z + 1.6, IRON, .2); [tube([(x, -26, z), (x, -26, z + 24)], .8, IRON) for x in range(x0, x1 + 1, 8)]; tube([(x0, 0, z + 24), (x0, -26, z + 24), (x1, -26, z + 24), (x1, 0, z + 24)], 1.2, IRON)
        for x in (x0 + 8, x1 - 8): tube([(x, 0, z - 18), (x, -24, z)], 1.1, IRON)
    # flower boxes
    leaf = mat('leaf2', (.05, .13, .04), .6); petal = [mat('p%d' % k, c, .5) for k, c in enumerate(((.6, .05, .04), (.75, .45, .08), (.7, .6, .5)))]; rnd = random.Random(3)
    for i in (1, 5):
        x0, t0, x1, t1 = L.window(i); box(x0 + 8, -15, x1 - 8, -5, t0 - 9, t0 + 3, mat('box', (.10, .16, .13), .5), .8)
        for k in range(34): sphere(rnd.uniform(x0 + 10, x1 - 10), rnd.uniform(-14, -6), t0 + rnd.uniform(3, 9), rnd.uniform(2, 3.6), leaf if k % 3 else petal[k // 3 % 3], .9, seg=10)
    # up on the roof: a sign, a water tank, aerials
    neon = emit('neon', 30)
    # the score: eight number drums behind a steel front, where a hotel would put its name
    x0, z0, x1, z1 = L.REELS; hx0, hx1, hz0, hz1 = x0 - 14, x1 + 14, z0 - 13, z1 + 13; shell = mat('shell', (.020, .045, .055), .22, coat=1., coat_rough=.04); drum = mat('drum', (.86, .80, .66), .32, coat=.7, coat_rough=.12)
    pz = [hz0, z0, z1, hz1]; px = [hx0] + [q for k in range(L.NREEL) for q in L.reel(k)[::2]] + [hx1]
    for k in range(len(px) - 1):
        for j in range(3):
            if j == 1 and k % 2 == 1: continue
            box(px[k], 2, px[k + 1], 8, pz[j], pz[j + 1], shell)
    box(hx0, 40, hx1, 44, hz0, hz1, shell); box(hx0 - 3, 1, hx0, 44, hz0 - 3, hz1 + 3, shell, 1); box(hx1, 1, hx1 + 3, 44, hz0 - 3, hz1 + 3, shell, 1); box(hx0, 1, hx1, 44, hz1, hz1 + 3, shell, 1); box(hx0, 1, hx1, 44, hz0 - 3, hz0, shell, 1)
    for k in range(L.NREEL):
        a, _, b_, _ = L.reel(k); ob = lathe(0, 0, [(L.REEL_R, -18.4), (L.REEL_R, 18.4)], drum, 96); ob.matrix_world = Matrix.Translation(((a + b_) / 2 * S, (8 + 2 + L.REEL_R) * S, (z0 + z1) / 2 * S)) @ Matrix.Rotation(math.pi / 2, 4, 'Y')
        tube([(a, 1.6, z0), (b_, 1.6, z0), (b_, 1.6, z1), (a, 1.6, z1)], 1.2, CHROME, True)
        light('AREA', (a + b_) / 2, 3.5, z1 - 1, 2.2, 0, 'reel', ((a + b_) / 2, 22, (z0 + z1) / 2), (34, 5)); light('AREA', (a + b_) / 2, 3.5, z0 + 1, 1.3, 0, 'reel', ((a + b_) / 2, 22, (z0 + z1) / 2), (34, 5))
    tube([(hx0 + 3, -2, hz0 + 2), (hx1 - 3, -2, hz0 + 2), (hx1 - 3, -2, hz1 - 2), (hx0 + 3, -2, hz1 - 2)], 1.25, neon, True, group='sign')
    for x in (hx0 + 30, 306, hx1 - 30): light('POINT', x, -8, hz0 - 6, 4, 3, 'sign')
    for x in (hx0 + 12, hx1 - 12): box(x - 3, 10, x + 3, 40, HH + 7, hz0, IRON, .5)
    TANK = mat('tank', (.16, .10, .06), .7, bump=.3, scale=12)
    for q in (lathe(20, 26, [(26, HH + 32), (26, HH + 74), (29, HH + 75), (3, HH + 92)], TANK, 32),): pass
    for dx, dy in ((-18, -14), (18, -14), (-18, 14), (18, 14)): tube([(20 + dx, 26 + dy, HH), (20 + dx * .9, 26 + dy * .9, HH + 33)], 1.6, IRON)
    for z in (42, 56, 68): torus(20, 26, HH + z, 26, .7, IRON)
    box(572, 20, 612, 50, HH, HH + 40, BR, .8); box(568, 16, 616, 54, HH + 40, HH + 45, STONE, .8); [lathe(x, 35, [(6, HH + 45), (5, HH + 58), (6, HH + 59)], TANK, 20) for x in (582, 602)]
    join_move([q for q in coll(cur[0]).objects if q not in before], lean)
    # the wet yard between the building and the arch
    box(-10, 1160, 630, 1200, 0, 32, BLACK, 1)

# ------------------------------------------------------------------ what moves
def movers(st, CREAM, RED, WHITE):
    for side in ('left', 'right'):
        g = 1 if side == 'left' else -1; p = L.pivL if side == 'left' else L.pivR; before = set(coll(cur[0]).objects)
        def cap(r0, r1, grow=0):
            q = []
            for k in range(25): a = math.pi / 2 + math.pi * k / 24; q.append((r0 * math.cos(a), r0 * math.sin(a)))
            for k in range(25): a = -math.pi / 2 + math.pi * k / 24; q.append((80 + r1 * math.cos(a), r1 * math.sin(a)))
            return [(g * u, v) for u, v in q]
        prism(cap(9.6, 3.8), 4, 26, CREAM, 1.8, seg=4); 
        rb = cap(10.9, 4.9); tubeband(rb, 8, 20, 1.6, RED)
        lathe(0, 0, [(6.5, 26), (6.5, 28.6), (5.4, 29.4)], CHROME, 40); lathe(0, 0, [(2.6, 29.4), (2.6, 30.6)], BLACK, 24)
        prism([(g * a, b) for a, b in ((16, 2.4), (54, 1.5), (66, 0), (54, -1.5), (16, -2.4))], 25.6, 26.5, RED, .3)
        lathe(0, 0, [(4, 0), (4, 5)], CHROME, 24)
        ang = -g * L.FLIP_REST + g * L.FLIP_TRAVEL * st[side]
        join_move([q for q in coll(cur[0]).objects if q not in before], Matrix.Translation((p[0] * S, p[1] * S, 0)) @ Matrix.Rotation(ang, 4, 'Z'))
    # plunger
    x = 570.5; y = 120 - st['plunger'] * 60
    before = set(coll(cur[0]).objects)
    prof = [(7, 0), (9, -2), (9, -9), (4.5, -10), (4.5, -150)]; o = lathe(0, 0, prof, CHROME, 40); o2 = lathe(0, 0, [(7.5, .2), (6.5, 1.8), (.1, 2)], RED, 32)
    pts = [(8 * math.cos(t), 8 * math.sin(t), -12 - (t / 6.2832) * (6.4 - 5.0 * st['plunger'])) for t in [k * .35 for k in range(220)]]; tube([q for q in pts], 1.1, CHROME)
    join_move([q for q in coll(cur[0]).objects if q not in before], Matrix.Translation((x * S, y * S, 15 * S)) @ Matrix.Rotation(-math.pi / 2, 4, 'X'))
    # the spinner in the right loop: a street-door sign
    before = set(coll(cur[0]).objects); face = mat('spin', (.72, .05, .03), .2, coat=1.)
    ob = [box(-22, -.7, 22, .7, -13, 13, face, .4)]; ob += [text('SPIN', mat('spw', (.85, .78, .6), .3), 17, .3, Matrix.Translation((0, s * .95 * S, 0)) @ Matrix.Rotation(math.pi / 2 if s < 0 else -math.pi / 2, 4, 'X') @ (Matrix.Identity(4) if s < 0 else Matrix.Rotation(math.pi, 4, 'Z')), CAPS, bevel=0) for s in (-1, 1)]
    mw = Matrix.Translation((521.5 * S, 800 * S, 25 * S)); join_move(ob, mw @ Matrix.Rotation(st['spin'], 4, 'X')); tube([(496, 800, 0), (496, 800, 25), (547, 800, 25), (547, 800, 0)], 1.2, CHROME)
def tubeband(poly, z0, z1, th, m):
    n = len(poly); cx = sum(p[0] for p in poly) / n; v = []
    off = offset(poly + poly[:1], 0)[:n]; nr = []
    for i in range(n): a, b = poly[i - 1], poly[(i + 1) % n]; d = math.dist(a, b) or 1; nr.append(((b[1] - a[1]) / d, -(b[0] - a[0]) / d))
    s = 1 if sum(q[0] * w[0] + q[1] * w[1] for q, w in zip([(p[0] - cx, p[1]) for p in poly], nr)) > 0 else -1
    prof = [(-.8, z0), (.5, z0), (1, z0 + 1.2), (1, z1 - 1.2), (.5, z1), (-.8, z1)]
    for d, z in prof: v += [(p[0] + s * q[0] * d * th, p[1] + s * q[1] * d * th, z) for p, q in zip(poly, nr)]
    k = len(prof); return add(mesh(v, [(j * n + i, j * n + (i + 1) % n, (j + 1) % k * n + (i + 1) % n, (j + 1) % k * n + i) for j in range(k) for i in range(n)]), m, smooth=True)

# ------------------------------------------------------------------ the two ramps (a layer of their own: balls go under them)
def ramps():
    prev = cur[0]; cur[0] = 'over'
    P, ap = L.ramp(); LN = P[-1][3]; clear = acrylic('acrylic'); floor = acrylic('acrylicfloor', (.80, .93, .93), .8); WIRE = mat('wire', (.93, .93, .94), .07, 1.); edge = mat('edge', (.45, .75, .72), .15, coat=1., sss=.4)
    for mirror in (False, True):
        q = (lambda x, y, z: (2 * L.CX - x, y, z)) if mirror else (lambda x, y, z: (x, y, z))
        def at(i, w, z): x, y, h, d = P[i]; ww = L.rampWidth(d) * w; return q(x - ww * math.sin(h), y + ww * math.cos(h), L.rampHeight(d, ap, LN) + z)
        idx = [i for i in range(len(P)) if P[i][3] <= ap + 6]; n = len(idx)
        def sheet(a, b, m, th=None):
            v = [at(i, *a) for i in idx] + [at(i, *b) for i in idx]; return add(mesh(v, [(k, k + 1, n + k + 1, n + k) for k in range(n - 1)], False), m, smooth=True)
        sheet((1, .6), (-1, .6), floor)
        for s in (1, -1): sheet((s, 0), (s * 1.04, 30), clear); tube([at(i, s * 1.04, 30) for i in idx], 1.0, edge); tube([at(i, s, .6) for i in idx], .9, edge)
        # steel flap at the mouth
        f = [i for i in range(len(P)) if P[i][3] <= 24]; nf = len(f); v = [at(i, 1, .9) for i in f] + [at(i, -1, .9) for i in f]; add(mesh(v, [(k, k + 1, nf + k + 1, nf + k) for k in range(nf - 1)], False), RAILS)
        for w in (.55, -.55): a = at(2, w, 1.0); screw(a[0], a[1], a[2] + .4, 2.4)
        # chrome wire the rest of the way
        w = [i for i in range(len(P)) if P[i][3] >= ap - 4]
        for a, z in ((.52, -1.6), (-.52, -1.6), (.98, 15), (-.98, 15)): tube([at(i, a, z) for i in w], 1.45, WIRE)
        for i in w[2::6]:
            a = [at(i, x, z) for x, z in ((1.02, 16.5), (1.04, 8), (.9, 1), (.55, -3.4), (0, -4.4), (-.55, -3.4), (-.9, 1), (-1.04, 8), (-1.02, 16.5))]; tube(a, 1.05, WIRE)
        for i in (w[len(w) // 3], w[-14]): a = at(i, 1.05 if mirror is False else 1.05, 2); tube([a, (a[0] + (-8 if not mirror else 8), a[1], a[2] - 4), (a[0] + (-8 if not mirror else 8), a[1], 0)], 1.4, CHROME)
        for d in (92, 150):
            i = min(range(len(P)), key=lambda k: abs(P[k][3] - d)); a = at(i, -1.12, 0); lathe(a[0], a[1], [(2.4, 0), (2.4, a[2] + 4), (1.5, a[2] + 5)], CHROME, 20)
    cur[0] = prev

# ------------------------------------------------------------------ light
def lights():
    # the room: a dim blue window of night and two long soft lamps that the chrome can find
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes['Background']; bg.inputs[0].default_value = (.35, .55, 1, 1); bg.inputs[1].default_value = .10; w.lightgroup = 'amb'
    light('AREA', -500, 900, 1300, 260, 0, 'amb', (300, 600, 0), (300, 1100), color=(.62, .80, 1)); light('AREA', 1150, 300, 1100, 110, 0, 'amb', (300, 500, 0), (160, 900), color=(1, .80, .58)); light('AREA', 306, 1500, 1150, 90, 0, 'amb', (306, 700, 0), (900, 60), color=(.75, .87, 1))
    light('SPOT', 306, -260, 900, 2600, 40, 'desk', (306, 330, 0), spot=52, blend=.9)
    # window light falling into the yard
    aims = [(60, 760), (165, 560), (225, 720), (345, 720), (405, 560), (510, 760)]
    for i in range(6):
        x0, t0, x1, t1 = L.window(i); c = L.facade((x0 + x1) / 2, (t0 + t1) / 2, 14); light('SPOT', *c, 1500, 16, 'w%d' % i, (*aims[i], 0), spot=20, blend=.7)
        a = light('AREA', *c, 70, 0, 'w%d' % i, (c[0], 900, 0), (100, 60)); a.visible_camera = False
    # lightning, through a gap in the roofs
    light('SUN', -500, 1500, 900, 9, .4, 'lt', (300, 600, 0)); light('AREA', 306, 1500, 1500, 260, 0, 'lt', (306, 600, 0), (1200, 300))
GROUPS = ['amb', 'gi', 'gi2'] + ['w%d' % i for i in range(6)] + ['b0', 'b1', 'b2', 'fl', 'fr', 'lt', 'desk', 'ph', 'sign', 'reel', 'disp'] + ['L%d' % i for i in range(6)]
