"""Kaiju Protocol: Claude Cut (Table 13) M2 v1 (look development): the lower table rendered in Blender (Cycles).
The floor painting (kc_floor_lower.py) under a clear coat; a black metal-flake cabinet with chrome side rails; gunmetal
side walls with chrome caps and both knees; chrome wire lane guides on the angled feeds; chrome posts with white rubber
rings; the slingshots' white rubber bands under smoky-amber clear plastics with chrome screws; black-enamel aprons with
chrome lips. Light: a cool moonlit key from the upper left, a warm low fill from the city (right), soft boxes for chrome.
Oblique view (Tables 03-06): every vertex at height z moves y += z * K before an orthographic top-down render.
1 Blender unit = 1 world point. Geometry from kc_layout.py (the game's own, generated into KcLayout.swift).
Adapted from tools/tour_bake_lower.py (Grand Tour M5).
Usage: python3 kc_bake_lower.py -- floor.png out.png [scale] [samples]"""
import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kc_layout as L

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR, OUT = (os.path.abspath(a) for a in argv[:2])
SCALE = float(argv[2]) if len(argv) > 2 else 1.0
SAMPLES = int(argv[3]) if len(argv) > 3 else 64
LOWER_RECT = (-40.0, -75.0, 680.0, 875.0)     # must match kc_floor_lower.py and KcTableScene
PX_PER_PT = 3
X0, Y0, RW, RH = LOWER_RECT
K = 0.4040

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.render.resolution_x = int(RW * PX_PER_PT * SCALE)
sc.render.resolution_y = int(RH * PX_PER_PT * SCALE)
sc.render.film_transparent = False
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'


# ------------------------------------------------------------------ materials
def principled(name, color, metal=0.0, rough=0.4, coat=0.0, alpha=1.0, trans=0.0, image=None, spec=0.5,
               coat_rough=0.03, emit=None, emit_strength=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    b.inputs['Coat Weight'].default_value = coat
    b.inputs['Coat Roughness'].default_value = coat_rough
    b.inputs['Alpha'].default_value = alpha
    b.inputs['Transmission Weight'].default_value = trans
    b.inputs['Specular IOR Level'].default_value = spec
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1)
        b.inputs['Emission Strength'].default_value = emit_strength
    if alpha < 1.0:
        # bpy 5.3: the Principled Alpha input renders opaque here, so mix with a Transparent BSDF explicitly
        b.inputs['Alpha'].default_value = 1.0
        out = nt.nodes['Material Output']
        tr = nt.nodes.new('ShaderNodeBsdfTransparent')
        mix = nt.nodes.new('ShaderNodeMixShader')
        mix.inputs['Fac'].default_value = alpha
        nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(b.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs['Surface'])
    if image:
        tex = nt.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(image)
        tex.interpolation = 'Cubic'
        nt.links.new(tex.outputs['Color'], b.inputs['Base Color'])
    return m


def flake(name, base, rough=0.32):
    """Metal-flake paint: a dark metallic base with fine noise in the roughness and a clear coat."""
    m = principled(name, base, metal=0.25, rough=rough, coat=0.12, coat_rough=0.3, spec=0.15)
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    nz = nt.nodes.new('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value = 900; nz.inputs['Detail'].default_value = 1
    mr = nt.nodes.new('ShaderNodeMapRange')
    mr.inputs['To Min'].default_value = rough * 0.6; mr.inputs['To Max'].default_value = rough * 1.4
    nt.links.new(nz.outputs['Fac'], mr.inputs['Value']); nt.links.new(mr.outputs['Result'], b.inputs['Roughness'])
    return m


def rock(name, a, b_, scale=0.25):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    nz = nt.nodes.new('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value = scale; nz.inputs['Detail'].default_value = 8
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].color = (*a, 1); ramp.color_ramp.elements[1].color = (*b_, 1)
    nt.links.new(nz.outputs['Fac'], ramp.inputs['Fac']); nt.links.new(ramp.outputs['Color'], b.inputs['Base Color'])
    bump = nt.nodes.new('ShaderNodeBump'); bump.inputs['Strength'].default_value = 0.6
    nt.links.new(nz.outputs['Fac'], bump.inputs['Height']); nt.links.new(bump.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Roughness'].default_value = 0.85
    return m


M_FLOOR = principled('floor', (1, 1, 1), rough=0.35, coat=0.45, coat_rough=0.04, spec=0.25, image=FLOOR)
M_CHROME = principled('chrome', (0.92, 0.93, 0.95), metal=1.0, rough=0.08)
M_CHROME_SOFT = principled('chromesoft', (0.80, 0.82, 0.86), metal=1.0, rough=0.22)
M_RUBBER = principled('rubber', (0.94, 0.94, 0.92), rough=0.55, spec=0.3)          # white rubbers
M_CAB = flake('cab', (0.012, 0.012, 0.016), rough=0.42)                              # black metal-flake cabinet
M_SIDE = flake('side', (0.020, 0.021, 0.026), rough=0.5)                             # gunmetal side walls
M_PLASTIC = principled('plastic', (0.16, 0.09, 0.03), rough=0.05, coat=0.6, coat_rough=0.02, alpha=0.30, trans=0.0)
M_BLACK = principled('black', (0.01, 0.01, 0.015), rough=0.6)
M_STEEL = principled('steel', (0.72, 0.72, 0.74), metal=1.0, rough=0.3)


# ------------------------------------------------------------------ geometry helpers (Tables 03-05)
SMOOTH = set()


def link(obj):
    sc.collection.objects.link(obj)
    return obj


def planar_uv(me):
    uv = me.uv_layers.new(name='UV')
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = ((v.x - X0) / RW, (v.y - Y0) / RH)


def prism(name, pts, z0, z1, mat, uv=False):
    bm = bmesh.new()
    bottom = [bm.verts.new((x, y, z0)) for x, y in pts]
    face = bm.faces.new(bottom)
    if face.normal.z < 0: face.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in [e for e in ext['geom'] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z = z1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    if uv: planar_uv(me)
    me.materials.append(mat)
    return link(bpy.data.objects.new(name, me))


def tube(name, pts, z, r, mat, closed=False):
    cu = bpy.data.curves.new(name, 'CURVE'); cu.dimensions = '3D'
    cu.bevel_depth = r; cu.bevel_resolution = 3; cu.use_fill_caps = True
    sp = cu.splines.new('POLY'); sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        x, y = p[0], p[1]; zz = p[2] if len(p) > 2 else z
        sp.points[i].co = (x, y, zz, 1)
    sp.use_cyclic_u = closed
    cu.materials.append(mat)
    SMOOTH.add(name)
    return link(bpy.data.objects.new(name, cu))


def cylinder(name, x, y, r, z0, z1, mat, verts=32):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=z1 - z0, location=(x, y, (z0 + z1) / 2), vertices=verts)
    o = bpy.context.object; o.name = name; o.data.materials.append(mat); SMOOTH.add(o.name)
    bev = o.modifiers.new('b', 'BEVEL'); bev.width = min(r * 0.25, 1.2); bev.segments = 3
    return o


def torus(name, x, y, z, major, minor, mat):
    bpy.ops.mesh.primitive_torus_add(location=(x, y, z), major_radius=major, minor_radius=minor,
                                     major_segments=40, minor_segments=12)
    o = bpy.context.object; o.name = name; o.data.materials.append(mat); SMOOTH.add(o.name)
    return o


def wall_strip(name, pts, thick, z1, mat):
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        dx, dy = b[0] - a[0], b[1] - a[1]; ln = math.hypot(dx, dy)
        if ln < 0.01: continue
        nx, ny = -dy / ln * thick / 2, dx / ln * thick / 2
        quad = [(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny), (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)]
        prism(f'{name}{i}', quad, 0, z1, mat)


def post(name, x, y, ring_r, h=20):
    """Chrome post with a domed cap and a white rubber ring whose outer edge is ring_r."""
    cylinder(name, x, y, min(3.2, ring_r - 2.3), 0, h, M_CHROME)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=4.4, location=(x, y, h), segments=24, ring_count=12)
    cap = bpy.context.object; cap.scale = (1, 1, 0.55); cap.data.materials.append(M_CHROME); SMOOTH.add(cap.name)
    torus(name + 'ring', x, y, 7, ring_r - 2.0, 2.0, M_RUBBER)


def offset_loop(pts, d):
    n = len(pts); out = []
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        def nrm(a, b):
            dx, dy = b[0] - a[0], b[1] - a[1]; ln = math.hypot(dx, dy)
            return (dy / ln, -dx / ln)
        n1, n2 = nrm(p0, p1), nrm(p1, p2)
        bx, by = n1[0] + n2[0], n1[1] + n2[1]; bl = math.hypot(bx, by)
        bx, by = bx / bl, by / bl
        cosh = bx * n1[0] + by * n1[1]
        m = d / max(cosh, 0.6)                 # miter limit: a sharp corner doesn't spike past its post
        out.append((p1[0] + bx * m, p1[1] + by * m))
    return out


def ccw(pts):
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
    return pts if area > 0 else list(reversed(pts))


# ------------------------------------------------------------------ the table
TOP = Y0 + RH + 60
prism('floor', [(X0, Y0), (X0 + RW, Y0), (X0 + RW, TOP), (X0, TOP)], -2, 0, M_FLOOR, uv=True)

# aprons (3 pt plates, printed: the floor texture) with a chrome lip along each slope
left_apron = [(12, Y0), (L.CHUTE_X, Y0), (L.CHUTE_X, L.CHUTE_BOTTOM), L.APRON_END, L.SLOPE_TOP, (12, L.SLOPE_TOP[1])]
right_apron = [L.M((L.CHUTE_X, Y0)), (L.SHOOT_IN, Y0), (L.SHOOT_IN, L.SLOPE_TOP[1]), L.M(L.SLOPE_TOP),
               L.M(L.APRON_END), L.M((L.CHUTE_X, L.CHUTE_BOTTOM))]
prism('apronL', ccw(left_apron), 0, 3, M_FLOOR, uv=True)
prism('apronR', ccw(right_apron), 0, 3, M_FLOOR, uv=True)
tube('lipL', [L.SLOPE_TOP, L.APRON_END, (L.CHUTE_X, L.CHUTE_BOTTOM)], 4.5, 2.2, M_CHROME)
tube('lipR', [L.M(L.SLOPE_TOP), L.M(L.APRON_END), L.M((L.CHUTE_X, L.CHUTE_BOTTOM))], 4.5, 2.2, M_CHROME)

# cabinet: black metal-flake side boards with a chrome rail on each inner edge
CAB_H = 34
CAB_R = L.SHOOT_OUT + 8                       # 601: outside the shooter lane's outer wall
prism('cabL', [(X0, Y0), (12, Y0), (12, TOP), (X0, TOP)], 0, CAB_H, M_CAB)
prism('cabR', [(CAB_R, Y0), (X0 + RW, Y0), (X0 + RW, TOP), (CAB_R, TOP)], 0, CAB_H, M_CAB)
tube('railL', [(10, Y0 - 12), (10, TOP)], CAB_H + 1.5, 3.2, M_CHROME)
tube('railR', [(CAB_R - 2, Y0 - 12), (CAB_R - 2, TOP)], CAB_H + 1.5, 3.2, M_CHROME)

# the left side wall: x 12 to the playfield wall, with the knee (a solid gunmetal block), chrome cap on the inner edge
left_inner = [L.SLOPE_TOP, (L.WALL_L, L.BULGE[0])] + L.bulge("L")[1:-1] + [(L.WALL_L, L.BULGE[1]), (L.WALL_L, TOP)]
prism('sideL', ccw([(12, L.SLOPE_TOP[1])] + left_inner + [(12, TOP)]), 0, 18, M_SIDE)
tube('sideLtop', [(x - 2, y) for x, y in left_inner], 18.5, 2.0, M_CHROME_SOFT)
# the right knee (between the playfield and the shooter lane wall)
right_knee = list(reversed(L.bulge("R")))
prism('kneeR', ccw(right_knee), 0, 18, M_SIDE)
tube('kneeRtop', [(x + 2, y) for x, y in right_knee], 18.5, 2.0, M_CHROME_SOFT)
# the shooter lane's inner wall (x 548, 4 thick) and outer side wall (x 593 to the cabinet)
lane = [(L.SHOOT_IN, L.SHOOT_FLOOR_Y), (L.SHOOT_IN, TOP)]
wall_strip('lanewall', [(x + 2, y) for x, y in lane], 4, 16, M_SIDE)
tube('lanewallTop', [(x + 2, y) for x, y in lane], 16.5, 2.0, M_CHROME_SOFT)
prism('sideR', [(L.SHOOT_OUT, Y0), (CAB_R, Y0), (CAB_R, TOP), (L.SHOOT_OUT, TOP)], 0, 18, M_SIDE)
tube('sideRtop', [(L.SHOOT_OUT + 2, Y0), (L.SHOOT_OUT + 2, TOP)], 18.5, 2.0, M_CHROME_SOFT)
prism('laneFloor', [(L.SHOOT_IN + 4, Y0), (L.SHOOT_OUT, Y0), (L.SHOOT_OUT, L.SHOOT_FLOOR_Y),
                    (L.SHOOT_IN + 4, L.SHOOT_FLOOR_Y)], 0, 10, M_STEEL)

# chrome wire lane guides (the angled feeds) and outlane post rails, both sides
for side, f in (('L', lambda p: p), ('R', L.M)):
    guide = [f(p) for p in L.lane_guide_path()]
    rail = [f((L.GUIDE_X, L.GUIDE_TOP_Y)), f(L.OUTLANE_POST_L)]
    for name, pts in (('guide' + side, guide), ('postRail' + side, rail)):
        tube(name, pts, 9, 2.0, M_CHROME)
        tube(name + 'low', pts, 3, 1.5, M_CHROME)
    post('guideTop' + side, *f((L.GUIDE_X, L.GUIDE_TOP_Y)), L.GUIDE_POST_R, h=18)
    post('outlanePost' + side, *f(L.OUTLANE_POST_L), L.GUIDE_POST_R, h=18)
    cylinder('guideEnd' + side, *f(L.GUIDE_END_L), 2.6, 0, 12, M_CHROME)
    cylinder('guideBend' + side, *f(L.GUIDE_BEND_L), 2.6, 0, 12, M_CHROME)

# slingshots: rubber-ringed posts, the white band, a smoky-amber clear plastic held by chrome screws
for side, f in (('L', lambda p: p), ('R', L.M)):
    top, corner, tip = f(L.SLING_TOP_L), f(L.SLING_CORNER_L), f(L.SLING_TIP_L)
    post('slingTop' + side, *top, L.SLING_POST_TOP)
    post('slingTip' + side, *tip, L.SLING_POST_TIP)
    post('slingCorner' + side, *corner, L.SLING_POST_CORNER)
    tri = ccw([top, corner, tip])
    tube('band' + side, offset_loop(tri, 3.5), 7, 2.4, M_RUBBER, closed=True)
    prism('plastic' + side, offset_loop(tri, 5), 21, 23, M_PLASTIC)
    tube('plasticRim' + side, offset_loop(tri, 4.2), 23.2, 0.9, M_CHROME, closed=True)
    for i, (px, py) in enumerate((top, tip, corner)):
        cylinder(f'screw{side}{i}', px, py, 2.6, 23, 24.8, M_CHROME)

# ------------------------------------------------------------------ oblique shear: y += z * K
bpy.ops.object.select_all(action='DESELECT')
for o in list(sc.objects):
    if o.type in ('CURVE', 'MESH'):
        o.select_set(True)
bpy.context.view_layer.objects.active = next(o for o in sc.objects if o.type == 'MESH')
bpy.ops.object.convert(target='MESH')
for o in sc.objects:
    if o.type != 'MESH': continue
    mw = o.matrix_world.copy()
    o.data.transform(mw); o.matrix_world.identity()
    for v in o.data.vertices:
        v.co.y += v.co.z * K
for o in sc.objects:
    if o.type == 'MESH' and o.name in SMOOTH:
        for p in o.data.polygons: p.use_smooth = True

# ------------------------------------------------------------------ light: moonlight + the city's warm glow
sun = bpy.data.lights.new('key', 'SUN'); sun.energy = 3.0; sun.angle = math.radians(10)
sun.color = (0.90, 0.94, 1.0)
so = link(bpy.data.objects.new('key', sun))
so.rotation_euler = (math.radians(-38), math.radians(-28), 0)          # from the top left, falling down-right
fill = bpy.data.lights.new('fill', 'SUN'); fill.energy = 0.55; fill.angle = math.radians(35)
fill.color = (1.0, 0.70, 0.40)                                          # the city's sodium glow, low from the right
fo = link(bpy.data.objects.new('fill', fill)); fo.rotation_euler = (math.radians(40), math.radians(30), 0)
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

cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.ortho_scale = max(RW, RH)
cam.clip_end = 5000
co = link(bpy.data.objects.new('cam', cam))
co.location = (X0 + RW / 2, Y0 + RH / 2, 1500); co.rotation_euler = (0, 0, 0)
sc.camera = co

sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print('rendered', OUT, sc.render.resolution_x, sc.render.resolution_y)
