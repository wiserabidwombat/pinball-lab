"""Kaiju Protocol: Claude Cut (Table 13) M3 v2: the playfield inserts, rendered in Blender (Cycles) in the table's own
light (kc_render_parts.py's key, fill and soft boxes, and the floor painting for the clear coat to reflect).

Inserts are flat and flush with the playfield, so they are rendered straight down with no oblique lean, and the game
can turn them to point at their shot. Each is clear-coated, frosted white plastic with a faceted (diamond-cut)
underside and a thin dark seam where it meets the wood; the game tints it with the mode's colour:
  kc_insert_arrow_off / _on    the shot arrow, 24 × 36 pt, pointing up (+y), centred
  kc_insert_round_off / _on    a round insert, 14 pt across (the tower HP lamps; the shot pips use it smaller)
Lit sprites (_on) glow from underneath: hot in the middle, falling off toward the edge, with the coat's reflections on
top. tools/kc_insert_halos.py then makes each _on sprite's pre-blurred bloom halo (_halo), which the game draws
additively, tinted, so the light also bleeds onto the paint around the insert (no SKEffectNode).

Usage: Blender -b -P tools/kc_render_inserts.py -- floor.png out_dir [samples]
"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SAMPLES = int(argv[2]) if len(argv) > 2 else 96
os.makedirs(OUT, exist_ok=True)
PX = 6                                       # px per pt
LOWER_RECT = (-40.0, -75.0, 680.0, 875.0)
CENTRE = (284.0, 640.0)                      # where the inserts are rendered (the middle of the shot fan)

ARROW = [(0, 18), (12, 3), (5, 3), (5, -18), (-5, -18), (-5, 3), (-12, 3)]
ROUND_R = 7.0
ARROW_BOX = (-14.0, -20.0, 14.0, 20.0)
ROUND_BOX = (-8.5, -8.5, 8.5, 8.5)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'
    sc.render.image_settings.color_mode = 'RGBA'
    return sc


def lights(sc):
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
    x0, y0, rw, rh = LOWER_RECT
    me = bpy.data.meshes.new('reflectfloor')
    me.from_pydata([(x0, y0, -3), (x0 + rw, y0, -3), (x0 + rw, y0 + rh, -3), (x0, y0 + rh, -3)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name='UV')
    for li, (u, v) in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]): uv.data[li].uv = (u, v)
    m = bpy.data.materials.new('reflectfloor'); m.use_nodes = True
    tex = m.node_tree.nodes.new('ShaderNodeTexImage'); tex.image = bpy.data.images.load(FLOOR)
    m.node_tree.links.new(tex.outputs['Color'], m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    me.materials.append(m)
    fl = bpy.data.objects.new('reflectfloor', me); sc.collection.objects.link(fl)
    fl.visible_camera = False; fl.visible_shadow = False


def camera(sc, box):
    x0, y0, x1, y1 = box
    cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.clip_end = 5000
    w, h = x1 - x0, y1 - y0
    cam.ortho_scale = max(w, h)
    co = bpy.data.objects.new('cam', cam); sc.collection.objects.link(co)
    co.location = (CENTRE[0] + (x0 + x1) / 2, CENTRE[1] + (y0 + y1) / 2, 1500)
    sc.camera = co
    sc.render.resolution_x = int(round(w * PX)); sc.render.resolution_y = int(round(h * PX))


def insert_material(lit, radius):
    """Frosted white plastic under a clear coat, a diamond-cut bump; lit = it glows from below, hot in the middle."""
    m = bpy.data.materials.new('insert_on' if lit else 'insert_off'); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (0.38, 0.38, 0.39, 1) if lit else (0.16, 0.16, 0.17, 1)
    b.inputs['Roughness'].default_value = 0.35
    b.inputs['Coat Weight'].default_value = 1.0
    b.inputs['Coat Roughness'].default_value = 0.04
    b.inputs['Specular IOR Level'].default_value = 0.5
    # diamond facets: a Voronoi (Manhattan) cell pattern as a bump under the coat
    tc = nt.nodes.new('ShaderNodeTexCoord')
    vor = nt.nodes.new('ShaderNodeTexVoronoi'); vor.distance = 'MANHATTAN'; vor.feature = 'F1'
    vor.inputs['Scale'].default_value = 0.5
    vor.inputs['Randomness'].default_value = 0.0      # a regular grid: Manhattan F1 makes square pyramids, the diamond cut
    nt.links.new(tc.outputs['Object'], vor.inputs['Vector'])
    bump = nt.nodes.new('ShaderNodeBump'); bump.inputs['Strength'].default_value = 0.3
    bump.inputs['Distance'].default_value = 0.6
    nt.links.new(vor.outputs['Distance'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], b.inputs['Normal'])
    if lit:
        # hot in the middle, falling off toward the edge (a spherical gradient over the insert's own size)
        mp = nt.nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = (1 / radius, 1 / radius, 1 / radius)
        nt.links.new(tc.outputs['Object'], mp.inputs['Vector'])
        grad = nt.nodes.new('ShaderNodeTexGradient'); grad.gradient_type = 'SPHERICAL'
        nt.links.new(mp.outputs['Vector'], grad.inputs['Vector'])
        ramp = nt.nodes.new('ShaderNodeMapRange')
        ramp.inputs['From Min'].default_value = 0.0; ramp.inputs['From Max'].default_value = 1.0
        ramp.inputs['To Min'].default_value = 0.12; ramp.inputs['To Max'].default_value = 0.75
        nt.links.new(grad.outputs['Fac'], ramp.inputs['Value'])
        b.inputs['Emission Color'].default_value = (1, 1, 1, 1)
        nt.links.new(ramp.outputs['Result'], b.inputs['Emission Strength'])
    return m


def seam_material():
    m = bpy.data.materials.new('seam'); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (0.02, 0.02, 0.025, 1)
    b.inputs['Roughness'].default_value = 0.3
    b.inputs['Coat Weight'].default_value = 1.0
    return m


def slab(name, pts, mat, z0=-1.0, z1=0.0, round_corners=1.6):
    bm = bmesh.new()
    if round_corners: pts = fillet(pts, round_corners)
    vs = [bm.verts.new((CENTRE[0] + x, CENTRE[1] + y, z0)) for x, y in pts]
    face = bm.faces.new(vs)
    if face.normal.z < 0: face.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in [e for e in ext['geom'] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z = z1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    o.location = (0, 0, 0)
    # the object's origin at the insert's centre, so the material's Object coordinates are centred
    o.data.transform(__import__('mathutils').Matrix.Translation((-CENTRE[0], -CENTRE[1], 0)))
    o.location = (CENTRE[0], CENTRE[1], 0)
    return o


def fillet(pts, r, segs=6):
    """Round every corner of the outline with an arc of radius r (convex and concave corners alike)."""
    out = []; n = len(pts)
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        u0 = (p0[0] - p1[0], p0[1] - p1[1]); L0 = math.hypot(*u0); u0 = (u0[0] / L0, u0[1] / L0)
        u1 = (p2[0] - p1[0], p2[1] - p1[1]); L1 = math.hypot(*u1); u1 = (u1[0] / L1, u1[1] / L1)
        half = math.acos(max(-1, min(1, u0[0] * u1[0] + u0[1] * u1[1]))) / 2
        t = min(r / math.tan(half), L0 * 0.45, L1 * 0.45)
        rr = t * math.tan(half)
        a = (p1[0] + u0[0] * t, p1[1] + u0[1] * t); b = (p1[0] + u1[0] * t, p1[1] + u1[1] * t)
        bis = (u0[0] + u1[0], u0[1] + u1[1]); Lb = math.hypot(*bis); bis = (bis[0] / Lb, bis[1] / Lb)
        c = (p1[0] + bis[0] * rr / math.sin(half), p1[1] + bis[1] * rr / math.sin(half))
        a0 = math.atan2(a[1] - c[1], a[0] - c[0]); a1 = math.atan2(b[1] - c[1], b[0] - c[0])
        d = a1 - a0
        while d > math.pi: d -= 2 * math.pi
        while d < -math.pi: d += 2 * math.pi
        for k in range(segs + 1):
            ang = a0 + d * k / segs
            out.append((c[0] + rr * math.cos(ang), c[1] + rr * math.sin(ang)))
    return out


def grow(pts, d):
    """The outline pushed out by d (the seam ring around the insert)."""
    n = len(pts); out = []
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        def nrm(a, b):
            dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy)
            return (dy / L, -dx / L)
        n0, n1 = nrm(p0, p1), nrm(p1, p2)
        bx, by = n0[0] + n1[0], n0[1] + n1[1]; L = math.hypot(bx, by)
        cosh = (bx * n0[0] + by * n0[1]) / L
        out.append((p1[0] + bx / L * d / cosh, p1[1] + by / L * d / cosh))
    return out


def circle(r, n=48):
    return [(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def render(name, pts, box, lit, radius, round_corners):
    sc = reset(); lights(sc); camera(sc, box)
    # clockwise outlines get flipped by the face normal check; the seam is the outline grown by 0.8 pt, just below
    area = sum(pts[i - 1][0] * pts[i][1] - pts[i][0] * pts[i - 1][1] for i in range(len(pts)))
    ccw = pts if area > 0 else list(reversed(pts))
    slab(name + '_seam', grow(ccw, 0.8), seam_material(), z0=-1.2, z1=-0.05, round_corners=round_corners + 0.8)
    slab(name, ccw, insert_material(lit, radius), round_corners=round_corners)
    sc.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', name, sc.render.resolution_x, sc.render.resolution_y)


for lit in (False, True):
    sfx = '_on' if lit else '_off'
    render('kc_insert_arrow' + sfx, ARROW, ARROW_BOX, lit, 20.0, 1.6)
    render('kc_insert_round' + sfx, circle(ROUND_R), ROUND_BOX, lit, ROUND_R * 1.1, 0)
