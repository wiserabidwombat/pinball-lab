"""Kaiju Protocol: Claude Cut (Table 13) M3 v4: the flasher domes and the light they throw, rendered in Blender (Cycles)
in the table's own light (kc_render_inserts.py's key, fill, soft boxes and the floor for the dome to reflect).

  kc_flasher_off / _on   a frosted plastic flasher dome, 22 pt across on a chrome ring, seen from above in the table's
                         oblique lean (y += z × K); the game tints it. _on glows from inside, hottest at the top.
  kc_flasher_pool        the pool of light one flasher throws on the playfield: a white floor lit only by a small, hot
                         point light 70 pt up, rendered linear (Raw) and turned into a soft alpha by
                         tools/kc_flasher_pool.py. The game draws it additively, tinted, scaled to each flasher's reach
                         (pre-blurred by the light's own size; no SKEffectNode).

Usage: Blender -b -P tools/kc_render_flashers.py -- floor.png out_dir [samples]
"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SAMPLES = int(argv[2]) if len(argv) > 2 else 96
os.makedirs(OUT, exist_ok=True)
K = 0.4040
PX = 6
LOWER_RECT = (-40.0, -75.0, 680.0, 875.0)
C = (284.0, 640.0)
DOME_R, RING_R, DOME_Z = 9.0, 11.0, 4.0
DOME_BOX = (-14.0, -13.0, 14.0, 22.0)          # the lean lifts the dome's top up the screen
POOL_HALF = 200.0                              # the pool sprite covers ±200 pt round the flasher
POOL_PX = 256
POOL_HEIGHT = 70.0


def reset(samples=SAMPLES):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'
    sc.render.image_settings.color_mode = 'RGBA'
    return sc


def emission_plane(name, loc, scale, strength, col):
    bpy.ops.mesh.primitive_plane_add(size=1, location=loc)
    p = bpy.context.object; p.scale = scale
    em = bpy.data.materials.new(name); em.use_nodes = True
    nodes = em.node_tree.nodes; nodes.clear()
    o_ = nodes.new('ShaderNodeOutputMaterial'); e_ = nodes.new('ShaderNodeEmission')
    e_.inputs['Strength'].default_value = strength; e_.inputs['Color'].default_value = (*col, 1)
    em.node_tree.links.new(e_.outputs[0], o_.inputs[0])
    p.data.materials.append(em); p.visible_camera = False; p.visible_shadow = False


def table_light(sc):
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
        emission_plane(f'box{i}', (x, y, 700), (w, h, 1), e, col)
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


def camera(sc, box, px=PX):
    """An orthographic camera straight down (the lean is put into the geometry: lean_all)."""
    x0, y0, x1, y1 = box
    cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.clip_end = 5000
    w, h = x1 - x0, y1 - y0
    cam.ortho_scale = max(w, h)
    co = bpy.data.objects.new('cam', cam); sc.collection.objects.link(co)
    co.location = (C[0] + (x0 + x1) / 2, C[1] + (y0 + y1) / 2, 1500)
    sc.camera = co
    sc.render.resolution_x = int(round(w * px)); sc.render.resolution_y = int(round(h * px))


def lean_all():
    """The table's oblique lean on every mesh: y += z × K (what the bake does to the whole table)."""
    for o in bpy.context.scene.objects:
        if o.type != 'MESH' or o.name.startswith('box') or o.name == 'reflectfloor':
            continue
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            v.co.y += w.z * K


def dome_material(lit):
    m = bpy.data.materials.new('dome_on' if lit else 'dome_off'); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (0.55, 0.55, 0.56, 1) if lit else (0.22, 0.22, 0.23, 1)
    b.inputs['Roughness'].default_value = 0.25
    b.inputs['Coat Weight'].default_value = 1.0
    b.inputs['Coat Roughness'].default_value = 0.03
    b.inputs['Transmission Weight'].default_value = 0.0 if lit else 0.3
    if lit:
        # hottest at the top of the dome (object z), falling toward the ring
        geo = nt.nodes.new('ShaderNodeNewGeometry')
        sep = nt.nodes.new('ShaderNodeSeparateXYZ')
        nt.links.new(geo.outputs['Normal'], sep.inputs[0])
        mr = nt.nodes.new('ShaderNodeMapRange')
        mr.inputs['From Min'].default_value = 0.0; mr.inputs['From Max'].default_value = 1.0
        mr.inputs['To Min'].default_value = 0.25; mr.inputs['To Max'].default_value = 0.9
        nt.links.new(sep.outputs['Z'], mr.inputs['Value'])
        b.inputs['Emission Color'].default_value = (1, 1, 1, 1)
        nt.links.new(mr.outputs['Result'], b.inputs['Emission Strength'])
    return m


def chrome():
    m = bpy.data.materials.new('chrome'); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (0.9, 0.9, 0.92, 1)
    b.inputs['Metallic'].default_value = 1.0
    b.inputs['Roughness'].default_value = 0.12
    return m


def render_dome(lit):
    sc = reset(); table_light(sc); camera(sc, DOME_BOX)
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=RING_R, depth=DOME_Z, location=(C[0], C[1], DOME_Z / 2))
    ring = bpy.context.object; ring.data.materials.append(chrome())
    bv = ring.modifiers.new('b', 'BEVEL'); bv.width = 0.8; bv.segments = 3
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=DOME_R, location=(C[0], C[1], DOME_Z))
    dome = bpy.context.object
    bm = bmesh.new(); bm.from_mesh(dome.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.01], context='VERTS')
    bm.to_mesh(dome.data); bm.free()
    dome.data.materials.append(dome_material(lit))
    for o in (ring, dome):
        for p in o.data.polygons: p.use_smooth = True
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.convert(target='MESH')
    lean_all()
    name = 'kc_flasher_on' if lit else 'kc_flasher_off'
    sc.render.filepath = os.path.join(OUT, name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', name, sc.render.resolution_x, sc.render.resolution_y)


def render_pool():
    """A matte white floor lit only by a hot little sphere light POOL_HEIGHT up: its brightness is the pool."""
    sc = reset(64)
    sc.view_settings.view_transform = 'Raw'
    sc.render.film_transparent = False
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.0
    camera(sc, (-POOL_HALF, -POOL_HALF, POOL_HALF, POOL_HALF), px=POOL_PX / (2 * POOL_HALF))
    bpy.ops.mesh.primitive_plane_add(size=2 * POOL_HALF + 40, location=(C[0], C[1], 0))
    fl = bpy.context.object
    m = bpy.data.materials.new('white'); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (1, 1, 1, 1); b.inputs['Roughness'].default_value = 1.0
    b.inputs['Specular IOR Level'].default_value = 0.0
    fl.data.materials.append(m)
    lt = bpy.data.lights.new('flash', 'POINT'); lt.energy = 2.0e4; lt.shadow_soft_size = 12.0
    lo = bpy.data.objects.new('flash', lt); sc.collection.objects.link(lo)
    lo.location = (C[0], C[1], POOL_HEIGHT)
    sc.render.image_settings.color_mode = 'BW'
    sc.render.image_settings.color_depth = '16'
    sc.render.filepath = os.path.join(OUT, 'kc_flasher_pool_raw.png')
    bpy.ops.render.render(write_still=True)
    print('rendered pool', sc.render.resolution_x, sc.render.resolution_y)


import os as _os
if _os.environ.get('KC_POOL_ONLY') != '1':
    render_dome(False)
    render_dome(True)
render_pool()
