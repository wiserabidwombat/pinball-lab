"""Kaiju Protocol: Claude Cut (Table 13) G1 v4: the Subway and Mecha ramps as clear polycarbonate, rendered in Blender
in the table's own light and lean (kc_render_parts.py's scene, lights and shadow catcher; the floor paintings under them
for reflections), from the game's own ramp geometry (KcUpperLayout.rampPath + KcRamp.heightAlong, rebuilt here):
start (190.5, 800) heading up, line 160, arc r 65 through 180°, line 300, arc r 140 through 0.28 rad, line 131 (the
Mecha ramp mirrored about x 284); half width 20 at the mouth to 18 after 40 pt; height up a quarter sine over 110 pt to
40, held to the apex (262), then straight down to 12 at the end.

Parts: a clear, lightly tinted floor (Subway cool blue-grey, Mecha warm amber), clear side walls 12 pt tall, chrome wire
rails along both wall tops and a lower pair inside, chrome mounting brackets (a strap under the floor and two posts
to the playfield) every 90 pt where the ramp is up, a steel entrance flap, and printed decals (the ramp's name in
Orbitron and chevrons) on the floor near the mouth.

Two images per ramp, same rect (printed as RECT lines, world pt), 3 px/pt:
  kc_ramp_<subway|mecha>.png      the ramp in the lean, partly transparent (the floor and towers show through)
  kc_ramp_<subway|mecha>_lo.png   its shadow on the playfield (a shadow catcher; the clear plastic casts a soft one)
Usage: Blender -b -P kc_render_ramps.py -- floor_lower.png floor_upper.png out_dir [samples] [orbitron.ttf]"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR_LO, FLOOR_UP, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1]), os.path.abspath(argv[2])
SAMPLES = int(argv[3]) if len(argv) > 3 else 64
FONT = os.path.abspath(argv[4]) if len(argv) > 4 else None
os.makedirs(OUT, exist_ok=True)
HERE = os.path.dirname(os.path.abspath(__file__))
K = 0.4040
PX = 3
CX = 284.0
LOWER_RECT = (-40.0, -75.0, 680.0, 875.0)
FLOOR = FLOOR_LO
src = open(os.path.join(HERE, 'kc_render_parts.py')).read()
exec(src[src.index('# ------------------------------------------------------------------ scene, materials'):
         src.index('# ------------------------------------------------------------------ flippers')])

TOP, RISE, END_H, APEX = 40.0, 110.0, 12.0, 262.0
WALL = 12.0


def ramp_path(mirrored):
    pts, hds, ds = [(190.5, 800.0)], [math.pi / 2], [0.0]
    if mirrored: pts = [(2 * CX - 190.5, 800.0)]
    s = -1 if mirrored else 1

    def line(L, step=2.0):
        n = max(1, int(math.ceil(L / step)))
        x0, y0 = pts[-1]; h = hds[-1]; s0 = ds[-1]
        for i in range(1, n + 1):
            d = L * i / n
            pts.append((x0 + d * math.cos(h), y0 + d * math.sin(h))); hds.append(h); ds.append(s0 + d)

    def arc(r, turn, step=2.0):
        n = max(2, int(math.ceil(abs(turn) * r / step)))
        sg = 1 if turn > 0 else -1
        x0, y0 = pts[-1]; h0 = hds[-1]; s0 = ds[-1]
        cx, cy = x0 - sg * r * math.sin(h0), y0 + sg * r * math.cos(h0)
        a0 = math.atan2(y0 - cy, x0 - cx)
        for i in range(1, n + 1):
            f = i / n; a = a0 + turn * f
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a))); hds.append(h0 + turn * f)
            ds.append(s0 + abs(turn) * r * f)
    line(160); arc(65, s * math.pi); line(300); arc(140, s * 0.28); line(131)
    return pts, hds, ds


def height(s, length):
    if s <= APEX:
        return TOP * math.sin(min(max(s, 0) / RISE, 1) * math.pi / 2)
    f = min((s - APEX) / max(length - APEX, 1), 1)
    return TOP + (END_H - TOP) * f


def half_width(s):
    return 20 + (18 - 20) * min(s / 40, 1)


def plastic(name, tint, alpha):
    m = principled(name, tint, rough=0.04, coat=1.0, spec=0.6)
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Alpha'].default_value = alpha
    return m


def ribbon(name, rows, mat):
    """rows: per sample, a list of 3D points across; quads join consecutive rows."""
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rows]
    for i in range(len(rows) - 1):
        for j in range(len(rows[i]) - 1):
            bm.faces.new((vs[i][j], vs[i][j + 1], vs[i + 1][j + 1], vs[i + 1][j]))
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(mat)
    for p in o.data.polygons: p.use_smooth = True
    return o


def tube(name, pts3, r, mat):
    cu = bpy.data.curves.new(name, 'CURVE'); cu.dimensions = '3D'
    cu.bevel_depth = r; cu.bevel_resolution = 3
    sp = cu.splines.new('POLY'); sp.points.add(len(pts3) - 1)
    for i, p in enumerate(pts3): sp.points[i].co = (*p, 1)
    o = bpy.data.objects.new(name, cu); bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def to_mesh_and_shear(sc, skip=('Plane', 'reflect', 'catch')):
    for o in list(sc.objects):
        if o.type in ('CURVE', 'FONT'):
            bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
            bpy.context.view_layer.objects.active = o; bpy.ops.object.convert(target='MESH')
    bpy.context.view_layer.update()
    for o in list(sc.objects):
        if o.type != 'MESH' or o.name.startswith(skip): continue
        mw = o.matrix_world.copy(); o.data.transform(mw); o.matrix_world.identity()
        for v in o.data.vertices: v.co.y += v.co.z * K


def build(name, mirrored, tint, label):
    pts, hds, ds = ramp_path(mirrored)
    L = ds[-1]
    M_FLOOR = plastic('floor', tint, 0.24)
    M_WALL = plastic('wall', tuple(0.5 + c * 0.5 for c in tint), 0.16)
    M_CHROME = principled('chrome', (0.85, 0.86, 0.9), metal=1.0, rough=0.12)
    M_STEEL = principled('steel', (0.45, 0.46, 0.5), metal=1.0, rough=0.3)
    M_DECAL = principled('decal', (0.92, 0.96, 1.0) if not mirrored else (1.0, 0.85, 0.5), rough=0.3)
    db = M_DECAL.node_tree.nodes['Principled BSDF']
    db.inputs['Emission Color'].default_value = db.inputs['Base Color'].default_value
    db.inputs['Emission Strength'].default_value = 0.4
    floor, wl, wr, rl, rr, il, ir = [], [], [], [], [], [], []
    for (x, y), h, s in zip(pts, hds, ds):
        z = height(s, L); w = half_width(s)
        nx, ny = -math.sin(h), math.cos(h)
        left, right = (x + w * nx, y + w * ny), (x - w * nx, y - w * ny)
        floor.append([(*left, z), (*right, z)])
        wl.append([(*left, z), (*left, z + WALL)]); wr.append([(*right, z), (*right, z + WALL)])
        rl.append((*left, z + WALL)); rr.append((*right, z + WALL))
        il.append((left[0] - 1.5 * nx, left[1] - 1.5 * ny, z + 6)); ir.append((right[0] + 1.5 * nx, right[1] + 1.5 * ny, z + 6))
    ribbon('floor', floor, M_FLOOR); ribbon('wallL', wl, M_WALL); ribbon('wallR', wr, M_WALL)
    for nm, p3, r in (('railL', rl, 1.1), ('railR', rr, 1.1), ('innerL', il, 0.7), ('innerR', ir, 0.7)):
        tube(nm, p3, r, M_CHROME)
    # brackets every 90 pt where the ramp is up: a strap under the floor and two posts to the playfield
    s_next = 70.0
    for (x, y), h, s in zip(pts, hds, ds):
        if s < s_next: continue
        s_next += 90.0
        z = height(s, L); w = half_width(s) + 1.5
        if z < 8: continue
        nx, ny = -math.sin(h), math.cos(h)
        a, b = (x + w * nx, y + w * ny), (x - w * nx, y - w * ny)
        tube('strap', [(*a, z - 1.2), (*b, z - 1.2)], 1.0, M_STEEL)
        for (px, py) in (a, b):
            tube('post', [(px, py, 0.0), (px, py, z - 1.2)], 1.2, M_CHROME)
            bpy.ops.mesh.primitive_cylinder_add(radius=2.6, depth=1.0, location=(px, py, 0.5), vertices=16)
            bpy.context.object.data.materials.append(M_STEEL)
    # the steel entrance flap on the playfield, in front of the mouth
    (x0, y0), h0 = pts[0], hds[0]
    w0 = half_width(0)
    flap = [[(x0 - w0, y0 - 10, 0.3), (x0 + w0, y0 - 10, 0.3)], [(x0 - w0, y0 + 2, 0.6), (x0 + w0, y0 + 2, 0.6)]]
    ribbon('flap', flap, M_STEEL)
    # decals: chevrons and the name on the floor, up the first straight
    for k in range(3):
        s = 22 + k * 10
        i = min(range(len(ds)), key=lambda j: abs(ds[j] - s)); (x, y) = pts[i]; z = height(s, L) + 0.15
        tri = [[(x - 8, y - 2, z), (x - 1.5, y + 3, z)], [(x + 8, y - 2, z), (x + 1.5, y + 3, z)]]
        ribbon('chev', [[(x - 9, y - 3, z), (x, y + 3, z), (x + 9, y - 3, z)],
                        [(x - 9, y - 0.6, z), (x, y + 5.4, z), (x + 9, y - 0.6, z)]], M_DECAL)
    s = 85
    i = min(range(len(ds)), key=lambda j: abs(ds[j] - s)); (x, y) = pts[i]; z = height(s, L) + 0.15
    bpy.ops.object.text_add(location=(x, y, z), rotation=(0, 0, math.pi / 2))
    t = bpy.context.object; t.data.body = label; t.data.size = 7.5; t.data.align_x = 'CENTER'; t.data.align_y = 'CENTER'
    if FONT: t.data.font = bpy.data.fonts.load(FONT)
    t.data.materials.append(M_DECAL)
    # rect: everything in the lean, plus room for the shadow (0.30 right / 0.22 down per pt of height) and margins
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    hs = [height(s_, L) for s_ in ds]
    x0r = min(xs) - 26; x1r = max(xs) + 26 + 16
    y0r = min(ys) - 26 - 12; y1r = max(y + h * K for y, h in zip(ys, hs)) + 26 + WALL * K
    return (math.floor(x0r), math.floor(y0r), math.ceil(x1r), math.ceil(y1r))


for name, mirrored, tint, label in (('subway', False, (0.55, 0.75, 0.95), 'SUBWAY'),
                                    ('mecha', True, (1.0, 0.72, 0.35), 'MECHA')):
    sc = reset(); lights(sc, 0, 0)
    rect = build(name, mirrored, tint, label)
    print('RECT', name, *rect)
    c = catcher('catch', rect[0] - 40, rect[1] - 40, rect[2] + 40, rect[3] + 40, 0.0)
    to_mesh_and_shear(sc)
    camera(sc, *rect)
    c.hide_render = True
    sc.render.filepath = os.path.join(OUT, f'kc_ramp_{name}.png'); bpy.ops.render.render(write_still=True)
    c.hide_render = False
    for o in sc.objects:
        if o.type == 'MESH' and not o.name.startswith(('Plane', 'reflect', 'catch')): o.visible_camera = False
    sc.render.filepath = os.path.join(OUT, f'kc_ramp_{name}_lo.png'); bpy.ops.render.render(write_still=True)
print('ramps done')
