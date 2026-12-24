"""Kaiju Protocol: Claude Cut (Table 13) M2 v2: the flippers and the plunger, rendered in Blender (Cycles) in the lower
table's own light (kc_bake_lower.py: a cool moonlit key from the upper left, a warm sodium fill from the city on the
right, the same soft boxes), each with its baked soft shadow (a shadow catcher) and a normal map (_n) for the live-light
rounds (n/2 + 1/2, linear, SpriteKit's convention: x right, y up the screen, z toward the viewer; Grand Tour's method).

Flippers (kc_flipper_left / _right): an ivory clear-coated plastic bat with a tall amber rubber ring whose outer edge is
the physics outline (pivot r 12, tip r 6, length 80), a chrome pivot cap with a hex nut. They rotate in the game, so they
are rendered straight down (no oblique lean, like Grand Tour's). The chrome reflects the table's own floor painting.
Box: KcTableLayout.flipperArtBox (x -22…102, y -24…20 around the pivot, mirrored in x for the right flipper), 6 px/pt.

Plunger (in the lane x 548–593; the 24 × 50 physics block's centre rests at (570.5, 95), pulled down up to 60), in the
table's oblique lean (y += z × K) since it only slides:
  kc_plunger_tip   black rubber tip + chrome collar (moves with the block)     box KcTableLayout.plungerTipArtBox
  kc_plunger_rod   the polished chrome rod (moves with the block)              box KcTableLayout.plungerRodArtBox
  kc_plunger_housing  the chrome shooter housing on the lane plate (fixed)     box KcTableLayout.plungerHousingArtBox
  kc_plunger_spring_0…6  the spring between housing and collar at pull 0, 10 … 60 pt (fixed; frame chosen by the pull)
                                                                               box KcTableLayout.plungerSpringArtBox
Boxes are relative to the plunger block's REST centre, so the fixed sprites sit at plungerRestPosition and the moving
ones ride on the block.

Then tools/kc_parts_feather.py fades each sprite's alpha over its last 3 pt, so a baked shadow never ends in a hard
line at the sprite's edge. Usage: Blender -b -P kc_render_parts.py -- floor.png out_dir [samples]
                                   python3 kc_parts_feather.py out_dir
"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SAMPLES = int(argv[2]) if len(argv) > 2 else 128
os.makedirs(OUT, exist_ok=True)
K = 0.4040                                   # the table's oblique lean (kc_bake_lower.py)
PX = 6                                       # px per pt for part sprites
LOWER_RECT = (-40.0, -75.0, 680.0, 875.0)    # where the floor painting lies in the world

# flippers (KcLayout)
FLIP_LEN, FLIP_R0, FLIP_R1 = 80.0, 12.0, 6.0
PIVOT_L, PIVOT_R = (185.0, 200.0), (383.0, 200.0)
FLIP_BOX = (-22.0, -24.0, 102.0, 20.0)       # x0, y0, x1, y1 around the pivot (left flipper)

# plunger
PL_REST = (570.5, 95.0)                      # the physics block's centre at rest (KcTableLayout.plungerRestPosition)
AXIS_Z = 18.0                                # the assembly's axis height over the playfield
PLATE_Z = 10.0                               # the lane plate's top (kc_bake_lower.py laneFloor), below y 60
TIP_TOP, TIP_LEN, TIP_R = 120.0, 14.0, 10.5  # world y of the tip's face at rest
COLLAR_LEN, COLLAR_R = 4.0, 7.0
ROD_R, ROD_BOTTOM = 2.6, -10.0               # the rod runs from the collar down into the housing
HOUSING_Y0, HOUSING_Y1 = -75.0, -8.0         # the housing on the lane plate
SPRING_R, SPRING_WIRE, SPRING_TURNS = 5.6, 0.85, 16
PULLS = [0, 10, 20, 30, 40, 50, 60]
TIP_BOX = (-22.0, -16.0, 22.0, 38.0)          # relative to PL_REST (x0, y0, x1, y1), with the lean
ROD_BOX = (-10.0, -112.0, 10.0, 20.0)
HOUSING_BOX = (-22.0, -178.0, 22.0, -84.0)
SPRING_BOX = (-22.0, -112.0, 22.0, 18.0)


# ------------------------------------------------------------------ scene, materials, light (kc_bake_lower.py)
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'
    sc.render.image_settings.color_mode = 'RGBA'
    return sc


def principled(name, color, metal=0.0, rough=0.4, coat=0.0, coat_rough=0.03, spec=0.5, sss=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    b.inputs['Coat Weight'].default_value = coat
    b.inputs['Coat Roughness'].default_value = coat_rough
    b.inputs['Specular IOR Level'].default_value = spec
    if sss:
        b.inputs['Subsurface Weight'].default_value = sss
        b.inputs['Subsurface Radius'].default_value = (1.0, 0.8, 0.6)
        b.inputs['Subsurface Scale'].default_value = 1.5
    return m


def lights(sc, cx, cy):
    sun = bpy.data.lights.new('key', 'SUN'); sun.energy = 3.0; sun.angle = math.radians(10)
    sun.color = (0.90, 0.94, 1.0)
    so = bpy.data.objects.new('key', sun); sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(-38), math.radians(-28), 0)
    fill = bpy.data.lights.new('fill', 'SUN'); fill.energy = 0.55; fill.angle = math.radians(35)
    fill.color = (1.0, 0.70, 0.40)
    fo = bpy.data.objects.new('fill', fill); sc.collection.objects.link(fo)
    fo.rotation_euler = (math.radians(40), math.radians(30), 0)
    for i, (x, y, w, h, e, col) in enumerate([(-200, 900, 500, 900, 2.6, (0.90, 0.94, 1.0)),
                                               (800, 300, 300, 600, 1.0, (1.0, 0.80, 0.55)),
                                               (284, -400, 900, 200, 1.0, (1.0, 0.95, 0.9))]):
        bpy.ops.mesh.primitive_plane_add(size=1, location=(x, y, 700))
        p = bpy.context.object; p.scale = (w, h, 1)
        em = bpy.data.materials.new(f'box{i}'); em.use_nodes = True
        nodes = em.node_tree.nodes; nodes.clear()
        o_ = nodes.new('ShaderNodeOutputMaterial'); e_ = nodes.new('ShaderNodeEmission')
        e_.inputs['Strength'].default_value = e; e_.inputs['Color'].default_value = (*col, 1)
        em.node_tree.links.new(e_.outputs[0], o_.inputs[0])
        p.data.materials.append(em); p.visible_camera = False; p.visible_shadow = False
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = (0.02, 0.025, 0.05, 1)
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.6
    # the table's own floor painting under everything, for the chrome to reflect; the camera doesn't see it
    x0, y0, rw, rh = LOWER_RECT
    me = bpy.data.meshes.new('reflectfloor')
    me.from_pydata([(x0, y0, -0.5), (x0 + rw, y0, -0.5), (x0 + rw, y0 + rh, -0.5), (x0, y0 + rh, -0.5)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name='UV')
    for li, (u, v) in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]): uv.data[li].uv = (u, v)
    m = principled('reflectfloor', (1, 1, 1), rough=0.35, coat=0.45)
    tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = bpy.data.images.load(FLOOR)
    m.node_tree.links.new(tex.outputs['Color'], m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    me.materials.append(m)
    fl = bpy.data.objects.new('reflectfloor', me); sc.collection.objects.link(fl)
    fl.visible_camera = False; fl.visible_shadow = False


def catcher(name, x0, y0, x1, y1, z):
    """A shadow catcher: the part's shadow lands in the sprite's alpha, nothing else of it shows."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [], [(0, 1, 2, 3)])
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    o.is_shadow_catcher = True
    return o


def camera(sc, x0, y0, x1, y1):
    cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.clip_end = 5000
    w, h = x1 - x0, y1 - y0
    cam.ortho_scale = max(w, h)
    co = bpy.data.objects.new('cam', cam); sc.collection.objects.link(co)
    co.location = ((x0 + x1) / 2, (y0 + y1) / 2, 1500)
    sc.camera = co
    sc.render.resolution_x = int(round(w * PX)); sc.render.resolution_y = int(round(h * PX))


def normal_material():
    m = bpy.data.materials.new('normals'); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); em = nt.nodes.new('ShaderNodeEmission')
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    mul = nt.nodes.new('ShaderNodeVectorMath'); mul.operation = 'MULTIPLY_ADD'
    mul.inputs[1].default_value = (0.5, 0.5, 0.5); mul.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs['Normal'], mul.inputs[0]); nt.links.new(mul.outputs[0], em.inputs['Color'])
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def render_pair(sc, name, catchers=()):
    """The colour sprite, then its normal map (same geometry and camera; catchers hidden; linear)."""
    sc.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    for c in catchers: c.hide_render = True
    vl = sc.view_layers[0]
    vl.material_override = normal_material()
    samples, den = sc.cycles.samples, sc.cycles.use_denoising
    sc.cycles.samples = 16; sc.cycles.use_denoising = False
    sc.view_settings.view_transform = 'Raw'      # a flat face must read (128, 128, 255), not sRGB-curved
    sc.render.filepath = os.path.join(OUT, name + '_n.png')
    bpy.ops.render.render(write_still=True)
    vl.material_override = None
    sc.cycles.samples, sc.cycles.use_denoising = samples, den
    sc.view_settings.view_transform = 'Standard'
    for c in catchers: c.hide_render = False
    print('rendered', name, sc.render.resolution_x, sc.render.resolution_y)


def smooth(o):
    if o.type == 'MESH':
        for p in o.data.polygons: p.use_smooth = True


def link(o):
    bpy.context.scene.collection.objects.link(o)
    return o


def prism(name, pts, z0, z1, mat, bevel=0.0, segs=4):
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, z0)) for x, y in pts]
    face = bm.faces.new(vs)
    if face.normal.z < 0: face.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in [e for e in ext['geom'] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z = z1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    me.materials.append(mat)
    o = link(bpy.data.objects.new(name, me))
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = segs; b.limit_method = 'ANGLE'
    smooth(o)
    return o


def curve(name, pts, r, mat, cyclic=False, res=4):
    cu = bpy.data.curves.new(name, 'CURVE'); cu.dimensions = '3D'
    cu.bevel_depth = r; cu.bevel_resolution = res; cu.use_fill_caps = True
    sp = cu.splines.new('POLY'); sp.points.add(len(pts) - 1)
    for i, (x, y, z) in enumerate(pts): sp.points[i].co = (x, y, z, 1)
    sp.use_cyclic_u = cyclic
    cu.materials.append(mat)
    return link(bpy.data.objects.new(name, cu))


def cyl_y(name, x, y_lo, y_hi, z, r, mat, verts=48, bevel=0.0):
    """A cylinder lying along the lane (axis along y)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=y_hi - y_lo, location=(x, (y_lo + y_hi) / 2, z),
                                        rotation=(math.pi / 2, 0, 0), vertices=verts)
    o = bpy.context.object; o.name = name; o.data.materials.append(mat)
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 4
    smooth(o)
    return o


def shear_all(sc):
    """The table's oblique lean: every vertex at height z moves y += z * K (after the modifiers are applied)."""
    bpy.ops.object.select_all(action='DESELECT')
    parts = [o for o in sc.objects if o.type in ('CURVE', 'MESH') and o.visible_camera and not o.is_shadow_catcher]
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    names = [o.name for o in parts]
    bpy.ops.object.convert(target='MESH')
    for name in names:
        o = sc.objects[name]
        mw = o.matrix_world.copy()
        o.data.transform(mw); o.matrix_world.identity()
        for v in o.data.vertices:
            v.co.y += v.co.z * K
        smooth(o)


def capsule_outline(length, r0, r1, n=32):
    """The flipper's outline round the pivot (origin), pointing +x, counter-clockwise."""
    d = length; a = math.asin((r0 - r1) / d)
    pts = []
    for i in range(n + 1):
        t = math.pi / 2 + a + (math.pi - 2 * a) * i / n
        pts.append((r0 * math.cos(t), r0 * math.sin(t)))
    for i in range(n + 1):
        t = -math.pi / 2 + a + (math.pi - 2 * a) * i / n
        pts.append((d + r1 * math.cos(t), r1 * math.sin(t)))
    return pts


# ------------------------------------------------------------------ flippers
for side, direction, pivot in (('left', 1, PIVOT_L), ('right', -1, PIVOT_R)):
    sc = reset(); lights(sc, *pivot)
    ivory = principled('ivory', (0.92, 0.90, 0.85), rough=0.18, coat=1.0, coat_rough=0.02, sss=0.08)
    rubber = principled('rubber', (0.95, 0.48, 0.05), rough=0.48, spec=0.35)          # the table's amber
    chrome = principled('chrome', (0.92, 0.93, 0.95), metal=1.0, rough=0.10)
    steel = principled('steel', (0.55, 0.56, 0.60), metal=1.0, rough=0.28)
    px, py = pivot

    def P(pts, z=None):
        out = [(px + x * direction, py + y) for x, y in pts]
        if direction < 0: out.reverse()
        return out if z is None else [(x, y, z) for x, y in out]

    # the bat: a body inside the rubber, a raised spine along the top, the rubber band round it
    prism('body', P(capsule_outline(FLIP_LEN, FLIP_R0 - 3.4, FLIP_R1 - 3.0)), 0, 16, ivory, bevel=2.0)
    prism('spine', P(capsule_outline(FLIP_LEN - 10, FLIP_R0 - 6.0, FLIP_R1 - 4.6)), 16, 17.5, ivory, bevel=0.7)
    ring = curve('rubber', P(capsule_outline(FLIP_LEN, FLIP_R0 - 2.3, FLIP_R1 - 2.3), 8.0 / 3), 2.3, rubber,
                 cyclic=True)
    ring.scale = (1, 1, 3)                                    # a tall band (z 1…15), its outer edge on the physics outline
    # the pivot: a chrome cap with a hex nut and the shaft's end
    bpy.ops.mesh.primitive_cylinder_add(radius=6.2, depth=2.6, location=(px, py, 18.6), vertices=64)
    cap = bpy.context.object; cap.data.materials.append(chrome); smooth(cap)
    b = cap.modifiers.new('b', 'BEVEL'); b.width = 1.0; b.segments = 4
    bpy.ops.mesh.primitive_cylinder_add(radius=3.6, depth=2.2, location=(px, py, 20.9), vertices=6)
    nut = bpy.context.object; nut.data.materials.append(steel)
    b = nut.modifiers.new('b', 'BEVEL'); b.width = 0.4; b.segments = 2
    bpy.ops.mesh.primitive_cylinder_add(radius=1.6, depth=1.0, location=(px, py, 22.3), vertices=32)
    bpy.context.object.data.materials.append(chrome); smooth(bpy.context.object)
    x0, y0, x1, y1 = FLIP_BOX
    if direction < 0: x0, x1 = -x1, -x0
    c = catcher('shadow', px + x0 - 20, py + y0 - 20, px + x1 + 20, py + y1 + 20, 0)
    camera(sc, px + x0, py + y0, px + x1, py + y1)
    render_pair(sc, f'kc_flipper_{side}', [c])


# ------------------------------------------------------------------ plunger
def plunger_scene():
    sc = reset(); lights(sc, *PL_REST)
    mats = dict(
        rubber=principled('tiprubber', (0.035, 0.035, 0.04), rough=0.42, spec=0.45),
        chrome=principled('chrome', (0.92, 0.93, 0.95), metal=1.0, rough=0.06),
        chromesoft=principled('chromesoft', (0.80, 0.82, 0.86), metal=1.0, rough=0.2),
        spring=principled('spring', (0.70, 0.71, 0.74), metal=1.0, rough=0.24),
        dark=principled('dark', (0.05, 0.05, 0.06), metal=0.6, rough=0.35),
    )
    return sc, mats


def plunger_catchers(x0, y0, x1, y1):
    """The lane plate (z 10) below y 60 and the playfield (z 0) above, as two catchers."""
    return [catcher('plate', x0, y0, x1, 60, PLATE_Z), catcher('field', x0, 60, x1, y1, 0)]


def plunger_camera(sc, box):
    cx, cy = PL_REST
    camera(sc, cx + box[0], cy + box[1], cx + box[2], cy + box[3])


X = PL_REST[0]
COLLAR_LO = TIP_TOP - TIP_LEN - COLLAR_LEN                   # 102: the spring's top end at rest

# the tip: a black rubber cap (rounded face) on a chrome collar
sc, M = plunger_scene()
cyl_y('tip', X, TIP_TOP - TIP_LEN, TIP_TOP, AXIS_Z, TIP_R, M['rubber'], bevel=3.2)
cyl_y('collar', X, COLLAR_LO, TIP_TOP - TIP_LEN, AXIS_Z, COLLAR_R, M['chrome'], bevel=0.8)
bpy.ops.mesh.primitive_torus_add(location=(X, TIP_TOP - TIP_LEN + 0.6, AXIS_Z), rotation=(math.pi / 2, 0, 0),
                                 major_radius=TIP_R - 1.6, minor_radius=1.0, major_segments=48, minor_segments=12)
bpy.context.object.data.materials.append(M['chrome']); smooth(bpy.context.object)       # the cap's chrome ferrule
shear_all(sc)
cs = plunger_catchers(X - 30, PL_REST[1] - 40, X + 30, PL_REST[1] + 60)
plunger_camera(sc, TIP_BOX)
render_pair(sc, 'kc_plunger_tip', cs)

# the rod
sc, M = plunger_scene()
cyl_y('rod', X, ROD_BOTTOM, COLLAR_LO + 0.5, AXIS_Z, ROD_R, M['chrome'], verts=32)
shear_all(sc)
cs = plunger_catchers(X - 30, -80, X + 30, 130)
plunger_camera(sc, ROD_BOX)
render_pair(sc, 'kc_plunger_rod', cs)

# the housing: a chrome bracket on the lane plate with a bushing where the rod enters, two cap screws, a dark gasket
sc, M = plunger_scene()
hx0, hx1 = X - 13, X + 13
prism('base', [(hx0, HOUSING_Y0), (hx1, HOUSING_Y0), (hx1, HOUSING_Y1 - 8), (hx0, HOUSING_Y1 - 8)],
      PLATE_Z, PLATE_Z + 4, M['chromesoft'], bevel=1.0)
prism('block', [(X - 9.5, HOUSING_Y0), (X + 9.5, HOUSING_Y0), (X + 9.5, HOUSING_Y1 - 4), (X - 9.5, HOUSING_Y1 - 4)],
      PLATE_Z + 4, AXIS_Z + 8.5, M['chromesoft'], bevel=2.2)
cyl_y('bushing', X, HOUSING_Y1 - 6, HOUSING_Y1, AXIS_Z, 7.4, M['chrome'], bevel=1.2)
cyl_y('bore', X, HOUSING_Y1 - 1, HOUSING_Y1 + 0.2, AXIS_Z, 3.4, M['dark'], verts=32)
for sx, sy in ((hx0 + 1.8, HOUSING_Y0 + 10), (hx1 - 1.8, HOUSING_Y0 + 10), (hx0 + 1.8, HOUSING_Y1 - 14),
               (hx1 - 1.8, HOUSING_Y1 - 14)):
    bpy.ops.mesh.primitive_cylinder_add(radius=1.6, depth=1.4, location=(sx, sy, PLATE_Z + 4.7), vertices=6)
    o = bpy.context.object; o.data.materials.append(M['chrome'])
shear_all(sc)
cs = plunger_catchers(X - 40, -110, X + 40, 40)
plunger_camera(sc, HOUSING_BOX)
render_pair(sc, 'kc_plunger_housing', cs)

# the spring, one frame per 10 pt of pull: from the bushing's face to the collar, closer coils as it compresses
for i, pull in enumerate(PULLS):
    sc, M = plunger_scene()
    y_lo, y_hi = HOUSING_Y1 + 0.3, COLLAR_LO - pull - 0.3
    n = SPRING_TURNS * 32
    pts = []
    for k in range(n + 1):
        t = k / 32 * 2 * math.pi
        y = y_lo + (y_hi - y_lo) * k / n
        pts.append((X + SPRING_R * math.cos(t), y, AXIS_Z + SPRING_R * math.sin(t)))
    curve('spring', pts, SPRING_WIRE, M['spring'], res=3)
    shear_all(sc)
    cs = plunger_catchers(X - 30, -40, X + 30, 130)
    plunger_camera(sc, SPRING_BOX)
    render_pair(sc, f'kc_plunger_spring_{i}', cs)

print('all parts done')
