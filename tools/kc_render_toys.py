"""Kaiju Protocol: Claude Cut (Table 13) G1 v5: the remaining toys rendered in Blender, each with a normal map (_n), in the
table's own light (kc_render_parts.py's scene, lights, shadow catcher and normal pass). Fixed toys are in the table's
oblique lean (y += z·K); the railgun barrel turns in the game, so like the flippers it is rendered straight down.

  kc_rail_base                 the railgun's swivel base at the pivot (66, 616): a gunmetal turret ring, cable, bolts
  kc_rail_barrel / _charged    the barrel along +x from the pivot (box (-12,-11)–(52,11)): coil rings, rails, a muzzle;
                               charged: its coils and conduit glow cyan
  kc_rail_flash                the muzzle flash (emission only, no normal map)
  kc_scoop                     the Evac lock scoop at (108.4, 796.5): a dark steel cup with a chrome lip and a pink ring
  kc_target_grid<0-2>[_lit]    the Power Grid standups, on their own segments (cyan faces; lit glows)
  kc_target_mecha<0-1>[_lit]   the Mecha standups (amber faces)
  kc_pop / kc_pop_lit          a Reactor pop (r 22): skirt, steel body ring, a translucent blue cap with a reactor
                               decal; lit: the cap flashes (shown for a moment on each hit)
  kc_spinner_<0-5>             the right-orbit spinner between (496, 830) and (548, 830) at 0, 30 … 150° round its axis
  kc_rollover                  a D-E-F lane's wire rollover (box around the lane's switch point)
  kc_hex                       the pop-up Hex-Shield post at (284, 132), r 8: a chrome post with a glowing hex cap
6 px/pt (shrunk to 3 px/pt afterwards). Usage: Blender -b -P kc_render_toys.py -- floor_upper.png out_dir [samples] [only]"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SAMPLES = int(argv[2]) if len(argv) > 2 else 64
ONLY = argv[3] if len(argv) > 3 else None
os.makedirs(OUT, exist_ok=True)
HERE = os.path.dirname(os.path.abspath(__file__))
K = 0.4040
PX = 6
LOWER_RECT = (-40.0, 740.0, 680.0, 600.0)
src = open(os.path.join(HERE, 'kc_render_parts.py')).read()
exec(src[src.index('# ------------------------------------------------------------------ scene, materials'):
         src.index('# ------------------------------------------------------------------ flippers')])

PIVOT = (66.0, 616.0)
BARREL_BOX = (-12.0, -11.0, 52.0, 11.0)
SCOOP = (108.42, 796.5)
GRID = [[(500.08, 562.0), (500.08, 588.0)], [(506.32, 599.0), (506.32, 625.0)], [(515.63, 636.0), (515.63, 662.0)]]
MECHA = [[(496.0, 770.0), (455.5, 780.0)], [(455.5, 780.0), (415.0, 790.0)]]
SPIN = ((496.0, 830.0), (548.0, 830.0))
HEX = (284.0, 132.0)


def emissive(name, col, strength, base=None):
    m = principled(name, base or col, rough=0.35, coat=0.6)
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Emission Color'].default_value = (*col, 1); b.inputs['Emission Strength'].default_value = strength
    return m


def cyl(c, r, z0, z1, mat, verts=32, rot=None):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=z1 - z0, location=(c[0], c[1], (z0 + z1) / 2), vertices=verts)
    o = bpy.context.object; o.data.materials.append(mat)
    if rot: o.rotation_euler = rot
    smooth(o)
    return o


def torus(c, R, r, z, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=(c[0], c[1], z), major_segments=48)
    o = bpy.context.object; o.data.materials.append(mat); o.scale = scale; smooth(o)
    return o


def boxc(c, size, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=c)
    o = bpy.context.object; o.scale = size; o.rotation_euler = rot; o.data.materials.append(mat)
    b = o.modifiers.new('b', 'BEVEL'); b.width = min(size) * 0.15; b.segments = 2
    return o


def tube(pts3, r, mat):
    cu = bpy.data.curves.new('t', 'CURVE'); cu.dimensions = '3D'; cu.bevel_depth = r; cu.bevel_resolution = 3
    sp = cu.splines.new('POLY'); sp.points.add(len(pts3) - 1)
    for i, p in enumerate(pts3): sp.points[i].co = (*p, 1)
    o = bpy.data.objects.new('t', cu); bpy.context.scene.collection.objects.link(o); o.data.materials.append(mat)
    return o


def finish(sc, lean=True):
    """Apply modifiers and transforms into the meshes, then (for fixed toys) shear for the lean."""
    for o in list(sc.objects):
        if o.type in ('CURVE', 'FONT') or (o.type == 'MESH' and o.modifiers):
            bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
            bpy.context.view_layer.objects.active = o; bpy.ops.object.convert(target='MESH')
    bpy.context.view_layer.update()
    for o in list(sc.objects):
        if o.type != 'MESH' or o.name.startswith(('Plane', 'reflect', 'shadow')): continue
        mw = o.matrix_world.copy(); o.data.transform(mw); o.matrix_world.identity()
        if lean:
            for v in o.data.vertices: v.co.y += v.co.z * K


def shoot(sc, name, box, lean=True, normals=True):
    x0, y0, x1, y1 = box
    c = catcher('shadow', x0 - 20, y0 - 20, x1 + 20, y1 + 20, 0)
    finish(sc, lean)
    camera(sc, x0, y0, x1, y1)
    if normals:
        render_pair(sc, name, [c])
    else:
        c.hide_render = True
        sc.render.filepath = os.path.join(OUT, name + '.png'); bpy.ops.render.render(write_still=True)


def want(n):
    return ONLY is None or n.startswith(ONLY)


def mats():
    return dict(
        chrome=principled('chrome', (0.92, 0.93, 0.95), metal=1.0, rough=0.08),
        steel=principled('steel', (0.40, 0.41, 0.45), metal=1.0, rough=0.3),
        gun=principled('gun', (0.10, 0.11, 0.13), metal=0.9, rough=0.35),
        black=principled('black', (0.02, 0.02, 0.025), rough=0.5),
        copper=principled('copper', (0.85, 0.45, 0.25), metal=1.0, rough=0.25),
    )


# ------------------------------------------------------------------ railgun
if want('rail'):
    px, py = PIVOT
    sc = reset(); lights(sc, px, py); M = mats()
    cyl((px, py), 13, 0, 3, M['gun'], 48); torus((px, py), 12, 1.2, 3, M['chrome'])
    cyl((px, py), 9, 3, 6, M['steel'], 48)
    for k in range(8):
        a = k * math.pi / 4
        cyl((px + 11 * math.cos(a), py + 11 * math.sin(a)), 0.9, 3, 4, M['chrome'], 8)
    tube([(px - 4, py - 13, 0.5), (px - 10, py - 18, 0.5), (px - 16, py - 20, 0.5)], 1.2, M['black'])
    shoot(sc, 'kc_rail_base', (px - 22, py - 22, px + 22, py + 24))
    for charged in (False, True):
        sc = reset(); lights(sc, px, py); M = mats()
        glow = emissive('glow', (0.3, 0.95, 1.0), 3.0 if charged else 0.0, base=(0.05, 0.25, 0.3))
        z = 10
        cyl((px, py), 7.5, 6, 12, M['gun'], 40)                                   # the swivel's head
        cyl((px, py), 3, 12, 13.2, M['chrome'], 24)
        rot = (0, math.pi / 2, 0)
        cyl((px + 20, py), 4.2, -20, 20, M['gun'], 32, rot=rot).location = (px + 20, py, z)
        for k in range(6):                                                         # coil rings
            o = torus((px + 6 + k * 6, py), 4.8, 1.1, z, M['copper'])
            o.rotation_euler = (0, math.pi / 2, 0)
        for sy in (-1, 1):                                                         # the rails either side
            o = boxc((px + 24, py + sy * 4.8, z + 1), (40, 1.4, 2.4), M['chrome'])
        boxc((px + 22, py, z + 4.6), (30, 1.4, 1.0), glow)                         # the conduit along the top
        o = cyl((px + 44, py), 5.2, -3, 3, M['steel'], 32, rot=rot); o.location = (px + 44, py, z)   # muzzle
        o = cyl((px + 46.5, py), 3.0, -1, 1, glow, 32, rot=rot); o.location = (px + 47.2, py, z)
        x0, y0, x1, y1 = BARREL_BOX
        shoot(sc, 'kc_rail_barrel' + ('_charged' if charged else ''), (px + x0, py + y0, px + x1, py + y1), lean=False)
    # the muzzle flash: a bright core with petals, emission only
    sc = reset(); lights(sc, px, py)
    fl = emissive('flash', (1.0, 0.9, 0.6), 20.0)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=4, location=(px + 52, py, 10)); bpy.context.object.data.materials.append(fl)
    fl2 = emissive('flash2', (0.4, 0.9, 1.0), 10.0)
    for k in range(6):
        a = k * math.pi / 3
        bpy.ops.mesh.primitive_cone_add(radius1=2.2, depth=12, location=(px + 52 + 5 * math.cos(a), py + 5 * math.sin(a), 10))
        o = bpy.context.object; o.rotation_euler = (0, math.pi / 2, a); o.data.materials.append(fl2)
    shoot(sc, 'kc_rail_flash', (px + 36, py - 16, px + 68, py + 16), lean=False, normals=False)

# ------------------------------------------------------------------ scoop
if want('scoop'):
    sx, sy = SCOOP
    sc = reset(); lights(sc, sx, sy); M = mats()
    pink = emissive('pink', (1.0, 0.3, 0.6), 1.0, base=(0.4, 0.06, 0.2))
    inner = principled('inner', (0.015, 0.012, 0.015), metal=0.5, rough=0.5)
    cyl((sx, sy), 12.5, -0.2, 0.15, inner, 48)                       # the hole: a dark cup
    torus((sx, sy), 13.5, 1.4, 0.8, M['chrome'])
    torus((sx, sy), 17, 0.9, 0.3, pink)
    for k in range(3):                                               # a kicker plate glint at the back
        boxc((sx, sy + 6 - k * 2.4, 0.2), (12 - k * 3, 1.2, 0.4), M['steel'])
    shoot(sc, 'kc_scoop', (sx - 24, sy - 24, sx + 24, sy + 26))

# ------------------------------------------------------------------ standup targets
def target(name, seg, face, lit):
    (ax, ay), (bx, by) = seg
    cx, cy = (ax + bx) / 2, (ay + by) / 2
    L = math.hypot(bx - ax, by - ay); ang = math.atan2(by - ay, bx - ax)
    sc = reset(); lights(sc, cx, cy); M = mats()
    face_m = emissive('face', face, 1.4 if lit else 0.1, base=tuple(c * (0.8 if lit else 0.35) for c in face))
    nx, ny = -math.sin(ang), math.cos(ang)
    boxc((cx, cy, 7), (L - 2, 3.2, 12), face_m, rot=(0, 0, ang))            # the face
    boxc((cx - nx * 2.4, cy - ny * 2.4, 6), (L - 6, 1.6, 10), M['black'], rot=(0, 0, ang))   # backing
    boxc((cx - nx * 4.5, cy - ny * 4.5, 3), (4, 4, 6), M['steel'], rot=(0, 0, ang))          # the switch housing
    stripe = emissive('stripe', (1, 1, 1), 1.5 if lit else 0.0, base=(0.9, 0.9, 0.9))
    boxc((cx + nx * 1.7, cy + ny * 1.7, 9.5), (L - 8, 0.4, 1.4), stripe, rot=(0, 0, ang))
    pad = 14
    xs, ys = [ax, bx], [ay, by]
    shoot(sc, name + ('_lit' if lit else ''), (min(xs) - pad, min(ys) - pad, max(xs) + pad, max(ys) + pad + 6))


if want('target'):
    for i, seg in enumerate(GRID):
        for lit in (False, True): target(f'kc_target_grid{i}', seg, (0.36, 0.95, 0.9), lit)
    for i, seg in enumerate(MECHA):
        for lit in (False, True): target(f'kc_target_mecha{i}', seg, (1.0, 0.70, 0.28), lit)

# ------------------------------------------------------------------ pops
if want('pop'):
    for lit in (False, True):
        c = (284.0, 1092.0)
        sc = reset(); lights(sc, *c); M = mats()
        skirt = principled('skirt', (0.85, 0.15, 0.1), rough=0.2, coat=1.0)
        skirt.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.85
        cap = principled('cap', (0.15, 0.4, 1.0), rough=0.12, coat=1.0)
        cb = cap.node_tree.nodes['Principled BSDF']
        cb.inputs['Transmission Weight'].default_value = 0.5
        cb.inputs['Emission Color'].default_value = (0.35, 0.7, 1.0, 1); cb.inputs['Emission Strength'].default_value = 1.6 if lit else 0.25
        decal = emissive('decal', (0.6, 0.9, 1.0), 2.0 if lit else 0.5, base=(0.8, 0.9, 1.0))
        cyl(c, 22, 0, 2, skirt, 64)                                 # the skirt (the physics radius)
        cyl(c, 16, 2, 9, M['steel'], 64); torus(c, 16, 1.2, 9, M['chrome'])
        cyl(c, 18, 9, 11, M['black'], 64)                           # the ring
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=(c[0], c[1], 12), segments=48, ring_count=24)
        o = bpy.context.object; o.scale = (17, 17, 7); o.data.materials.append(cap); smooth(o)
        torus((c[0], c[1]), 8, 0.7, 18.6, decal)
        for k in range(3):                                          # a reactor trefoil
            a = k * 2 * math.pi / 3 + math.pi / 2
            boxc((c[0] + 4 * math.cos(a), c[1] + 4 * math.sin(a), 18.8), (5, 2.6, 0.6), decal, rot=(0, 0, a))
        shoot(sc, 'kc_pop' + ('_lit' if lit else ''), (c[0] - 30, c[1] - 30, c[0] + 30, c[1] + 34))

# ------------------------------------------------------------------ spinner
if want('spin'):
    (ax, ay), (bx, by) = SPIN
    for k in range(6):
        sc = reset(); lights(sc, (ax + bx) / 2, ay); M = mats()
        plate = principled('plate', (0.84, 0.55, 1.0), metal=0.6, rough=0.25, coat=0.6)
        z = 12
        for x in (ax + 2, bx - 2):                                   # the wire bracket
            tube([(x, ay, 0), (x, ay, z + 4)], 1.0, M['chrome'])
        tube([(ax + 2, ay, z), (bx - 2, ay, z)], 0.8, M['chrome'])   # its axle
        o = boxc(((ax + bx) / 2, ay, z - 5.5), (bx - ax - 10, 1.2, 11), plate)
        o.location = ((ax + bx) / 2, ay, z - 5.5)
        # turn the plate round the axle (x axis through z)
        bpy.context.view_layer.update()
        e = bpy.data.objects.new('ax', None); sc.collection.objects.link(e); e.location = ((ax + bx) / 2, ay, z)
        bpy.context.view_layer.update()
        o.parent = e; o.matrix_parent_inverse = e.matrix_world.inverted()
        e.rotation_euler = (math.radians(k * 30), 0, 0)
        bpy.context.view_layer.update()
        mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
        shoot(sc, f'kc_spinner_{k}', (ax - 8, ay - 16, bx + 8, ay + 22))

# ------------------------------------------------------------------ rollover and hex
if want('roll'):
    c = (300.0, 1204.0)
    sc = reset(); lights(sc, *c); M = mats()
    tube([(c[0], c[1] - 8, 0), (c[0], c[1] - 6, 2.5), (c[0], c[1], 3.4), (c[0], c[1] + 6, 2.5), (c[0], c[1] + 8, 0)], 0.6, M['chrome'])
    boxc((c[0], c[1], 0.15), (3, 18, 0.3), M['black'])
    shoot(sc, 'kc_rollover', (c[0] - 10, c[1] - 14, c[0] + 10, c[1] + 16))
if want('hex'):
    c = HEX
    sc = reset(); lights(sc, *c); M = mats()
    glow = emissive('hexglow', (0.4, 1.0, 0.8), 1.3, base=(0.2, 0.6, 0.5))
    cyl(c, 8, 0, 10, M['chrome'], 48)
    cyl(c, 7.2, 10, 12.5, glow, 6)
    torus(c, 9.5, 0.8, 0.5, M['steel'])
    shoot(sc, 'kc_hex', (c[0] - 16, c[1] - 16, c[0] + 16, c[1] + 22))
if want('gate'):                                     # G1 v6: the shooter lane's one-way launch gate
    (ax, ay), (bx, by) = (548.0, 1030.0), (593.0, 1064.0)
    cx, cy = (ax + bx) / 2, (ay + by) / 2
    L = math.hypot(bx - ax, by - ay); ang = math.atan2(by - ay, bx - ax)
    sc = reset(); lights(sc, cx, cy); M = mats()
    tube([(ax, ay, 14), (bx, by, 14)], 1.0, M['chrome'])                       # the hinge rod
    for (px, py) in ((ax, ay), (bx, by)):
        tube([(px, py, 0), (px, py, 15)], 1.3, M['chrome'])                    # its brackets
    flap = principled('flap', (0.55, 0.56, 0.6), metal=1.0, rough=0.22)
    o = boxc((cx, cy, 8), (L - 5, 1.2, 11), flap, rot=(0, 0, ang))             # the steel flap hanging from the rod
    o.rotation_euler = (0, 0, ang)
    stripe = emissive('gstripe', (1.0, 0.6, 0.24), 0.6, base=(0.9, 0.5, 0.2))
    boxc((cx, cy, 3.2), (L - 8, 1.4, 1.2), stripe, rot=(0, 0, ang))           # an amber edge strip
    shoot(sc, 'kc_launch_gate', (ax - 10, ay - 10, bx + 10, by + 18))
print('toys done')
