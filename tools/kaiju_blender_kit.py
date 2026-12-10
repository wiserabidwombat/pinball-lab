"""Shared Blender Cycles PBR material library & multi-pass oblique renderer for Table 12 (Kaiju Protocol).

All Kaiju assets render at oblique shear K = 0.404 (y' = y + z * K) looking straight down (-Z)
so sprites never need perspective rotation in SpriteKit and pair 1:1 with tangent-space `_n.png` normal maps.
Compatible with both Blender 3.6 and Blender 4.x Principled BSDF input names.
"""
import math
import os
import bpy
import bmesh
import mathutils

K = 0.404  # Oblique shear factor matching KaijuTableLayout.oblique


def _set_input(bsdf, names, value):
    for n in (names if isinstance(names, (list, tuple)) else [names]):
        if n in bsdf.inputs:
            bsdf.inputs[n].default_value = value
            return bsdf.inputs[n]
    return None


def reset_scene(samples=64):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 8
    sc.cycles.glossy_bounces = 4
    sc.cycles.transmission_bounces = 6
    sc.cycles.transparent_max_bounces = 8
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'
    return sc


def principled(name, color, metal=0.0, rough=0.35, coat=0.0, coat_rough=0.05,
               spec=0.5, transmission=0.0, ior=1.49, alpha=1.0,
               emit_color=None, emit_strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    _set_input(b, 'Base Color', (*color, 1.0))
    _set_input(b, 'Metallic', metal)
    _set_input(b, 'Roughness', rough)
    _set_input(b, ('Coat Weight', 'Clearcoat'), coat)
    _set_input(b, ('Coat Roughness', 'Clearcoat Roughness'), coat_rough)
    _set_input(b, ('Specular IOR Level', 'Specular'), spec)
    _set_input(b, ('Transmission Weight', 'Transmission'), transmission)
    _set_input(b, 'IOR', ior)
    _set_input(b, 'Alpha', alpha)
    if emit_color is not None and emit_strength > 0.0:
        _set_input(b, ('Emission Color', 'Emission'), (*emit_color, 1.0))
        _set_input(b, 'Emission Strength', emit_strength)
    return m


def mat_chrome(name='chrome'):
    return principled(name, (0.90, 0.92, 0.95), metal=1.0, rough=0.14, coat=0.2, coat_rough=0.04)


def mat_brushed_steel(name='steel'):
    return principled(name, (0.68, 0.72, 0.78), metal=1.0, rough=0.30)


def mat_dark_steel(name='dark_steel'):
    return principled(name, (0.18, 0.21, 0.27), metal=0.92, rough=0.34, coat=0.25)


def mat_rubber(name='rubber', color=(0.04, 0.04, 0.05)):
    return principled(name, color, metal=0.0, rough=0.56, coat=0.12, coat_rough=0.25, spec=0.45)


def mat_painted_plastic(name='plastic', color=(0.14, 0.22, 0.36)):
    return principled(name, color, metal=0.0, rough=0.22, coat=0.92, coat_rough=0.06, spec=0.6)


def mat_smoked_acrylic(name='acrylic', tint=(0.18, 0.78, 0.94)):
    return principled(name, tint, metal=0.0, rough=0.06, coat=1.0, coat_rough=0.03,
                      transmission=0.78, ior=1.49, alpha=0.68)


def mat_translucent_dome(name='dome', color=(0.10, 0.76, 0.96), emit_color=(0.14, 0.92, 1.0), emit_strength=0.65):
    return principled(name, color, metal=0.0, rough=0.14, coat=1.0, coat_rough=0.03,
                      transmission=0.35, ior=1.52, emit_color=emit_color, emit_strength=emit_strength)


def mat_clearcoat_tarmac(name='tarmac', color=(0.045, 0.062, 0.105)):
    """High-gloss lacquered maple playfield finish with subtle procedural micro-variation."""
    m = principled(name, color, metal=0.0, rough=0.28, coat=1.0, coat_rough=0.045, spec=0.55)
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    noise = nt.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 0.06
    noise.inputs['Detail'].default_value = 4.0
    mr = nt.nodes.new('ShaderNodeMapRange')
    mr.inputs['From Min'].default_value = 0.3
    mr.inputs['From Max'].default_value = 0.7
    mr.inputs['To Min'].default_value = 0.20
    mr.inputs['To Max'].default_value = 0.34
    nt.links.new(tc.outputs['Object'], noise.inputs['Vector'])
    nt.links.new(noise.outputs['Fac'], mr.inputs['Value'])
    nt.links.new(mr.outputs['Result'], bsdf.inputs['Roughness'])
    return m


def mat_hazard_stripes(name, color_a, color_b, period=8.0):
    """Diagonal hazard stripes invariant under the oblique shear (un-shears y = y' - z*K)."""
    m = mat_painted_plastic(name, color_a)
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    unk = nt.nodes.new('ShaderNodeMath')
    unk.operation = 'MULTIPLY_ADD'
    unk.inputs[1].default_value = -K
    add = nt.nodes.new('ShaderNodeMath')
    add.operation = 'ADD'
    div = nt.nodes.new('ShaderNodeMath')
    div.operation = 'DIVIDE'
    div.inputs[1].default_value = period
    fr = nt.nodes.new('ShaderNodeMath')
    fr.operation = 'FRACT'
    gt = nt.nodes.new('ShaderNodeMath')
    gt.operation = 'GREATER_THAN'
    gt.inputs[1].default_value = 0.5
    mix = nt.nodes.new('ShaderNodeMix')
    mix.data_type = 'RGBA'
    mix.inputs[6].default_value = (*color_a, 1.0)
    mix.inputs[7].default_value = (*color_b, 1.0)
    L = nt.links.new
    L(tc.outputs['Object'], sep.inputs[0])
    L(sep.outputs[2], unk.inputs[0])
    L(sep.outputs[1], unk.inputs[2])
    L(sep.outputs[0], add.inputs[0])
    L(unk.outputs[0], add.inputs[1])
    L(add.outputs[0], div.inputs[0])
    L(div.outputs[0], fr.inputs[0])
    L(fr.outputs[0], gt.inputs[0])
    L(gt.outputs[0], mix.inputs[0])
    L(mix.outputs[2], bsdf.inputs['Base Color'])
    return m


def setup_studio_lights(sc, center=(0, 0), world_strength=0.60, floor_tint=(0.04, 0.06, 0.12)):
    """Arcade cabinet studio rig: overhead fluorescent softboxes + cyan/crimson accent bounce cards."""
    cx, cy = center
    sun = bpy.data.lights.new('key', 'SUN')
    sun.energy = 3.2
    sun.angle = math.radians(8)
    so = bpy.data.objects.new('key', sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(-36), math.radians(-26), 0)

    fill = bpy.data.lights.new('fill', 'SUN')
    fill.energy = 0.7
    fill.angle = math.radians(28)
    fo = bpy.data.objects.new('fill', fill)
    sc.collection.objects.link(fo)
    fo.rotation_euler = (math.radians(28), math.radians(24), 0)

    # Overhead studio softboxes + Kaiju neon accent reflection strips (invisible to camera, visible in chrome)
    cards = [
        (cx - 260, cy + 450, 520, 900, 2.8, (1.0, 0.99, 0.96)),   # main overhead window
        (cx + 420, cy + 120, 320, 700, 1.5, (0.72, 0.94, 1.0)),   # cyan harbor rim
        (cx - 420, cy - 180, 300, 620, 1.2, (1.0, 0.62, 0.56)),   # warm kaiju crimson rim
        (cx,       cy - 540, 900, 220, 1.3, (0.95, 0.97, 1.0)),   # lower apron bounce
    ]
    for i, (x, y, w, h, e, col) in enumerate(cards):
        bpy.ops.mesh.primitive_plane_add(size=1, location=(x, y, 720))
        p = bpy.context.object
        p.scale = (w, h, 1)
        em = bpy.data.materials.new(f'softbox_{i}')
        em.use_nodes = True
        nodes = em.node_tree.nodes
        nodes.clear()
        o_ = nodes.new('ShaderNodeOutputMaterial')
        e_ = nodes.new('ShaderNodeEmission')
        e_.inputs['Color'].default_value = (*col, 1.0)
        e_.inputs['Strength'].default_value = e
        em.node_tree.links.new(e_.outputs[0], o_.inputs[0])
        p.data.materials.append(em)
        p.visible_camera = False
        p.visible_shadow = False

    w = bpy.data.worlds.new('kaiju_world')
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = (0.02, 0.03, 0.07, 1.0)
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = world_strength

    # Reflection floor so chrome parts reflect dark harbor slate instead of void
    bpy.ops.mesh.primitive_plane_add(size=3600, location=(cx, cy, -32))
    fl = bpy.context.object
    fl.data.materials.append(principled('reflect_floor', floor_tint, rough=0.55))
    fl.visible_camera = False
    fl.visible_shadow = False


def set_ortho_camera(sc, x0, y0, x1, y1, px_per_pt):
    cam = bpy.data.cameras.new('cam')
    cam.type = 'ORTHO'
    w, h = x1 - x0, y1 - y0
    cam.ortho_scale = max(w, h)
    co = bpy.data.objects.new('cam', cam)
    sc.collection.objects.link(co)
    co.location = ((x0 + x1) / 2.0, (y0 + y1) / 2.0, 520.0)
    sc.camera = co
    sc.render.resolution_x = int(round(w * px_per_pt))
    sc.render.resolution_y = int(round(h * px_per_pt))


def normal_material():
    m = bpy.data.materials.new('kaiju_normals')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    mul = nt.nodes.new('ShaderNodeVectorMath')
    mul.operation = 'MULTIPLY_ADD'
    mul.inputs[1].default_value = (0.5, 0.5, 0.5)
    mul.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs['Normal'], mul.inputs[0])
    nt.links.new(mul.outputs[0], em.inputs['Color'])
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def render_to(sc, out_dir, filename):
    sc.render.filepath = os.path.join(out_dir, filename)
    bpy.ops.render.render(write_still=True)
    print(f'rendered {filename} ({sc.render.resolution_x}x{sc.render.resolution_y})')


def render_normals(sc, out_dir, stem):
    sc.view_layers[0].material_override = normal_material()
    sc.cycles.samples = 16
    sc.cycles.use_denoising = False
    sc.view_settings.view_transform = 'Raw'
    render_to(sc, out_dir, stem + '_n.png')


def apply_oblique_shear(sc, rotation_z=0.0):
    """Converts camera-visible meshes and applies optional Z rotation + oblique shear (y' = y + z*K)."""
    bpy.ops.object.select_all(action='DESELECT')
    meshes = [o for o in sc.objects if o.type in ('MESH', 'CURVE') and o.visible_camera]
    if not meshes:
        return []
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.convert(target='MESH')
    rot = mathutils.Matrix.Rotation(rotation_z, 4, 'Z')
    shear = mathutils.Matrix.Identity(4)
    shear[1][2] = K
    xform = shear @ rot
    for o in meshes:
        o.data.transform(xform @ o.matrix_world)
        o.matrix_world = mathutils.Matrix.Identity(4)
        o.data.update()
        for p in o.data.polygons:
            p.use_smooth = True
    return meshes


def shear_frame_and_render(sc, out_dir, stem, px_per_pt=6, rotation_z=0.0, pad=2.0, normals=True):
    meshes = apply_oblique_shear(sc, rotation_z=rotation_z)
    xs, ys = [0.0], [0.0]
    for o in meshes:
        for v in o.data.vertices:
            xs.append(v.co.x)
            ys.append(v.co.y)
    hx = math.ceil(max(abs(min(xs)), abs(max(xs))) + pad)
    hy = math.ceil(max(abs(min(ys)), abs(max(ys))) + pad)
    set_ortho_camera(sc, -hx, -hy, hx, hy, px_per_pt)
    render_to(sc, out_dir, stem + '.png')
    if normals:
        render_normals(sc, out_dir, stem)
    print(f'BOX {stem}: {2 * hx} x {2 * hy} pt')
    return hx, hy


# MARK: - Geometry Helpers

def cyl(r, z0, z1, mat, verts=64, bevel=0.0, loc=(0, 0), name='cyl'):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=z1 - z0,
                                        location=(loc[0], loc[1], (z0 + z1) / 2.0), vertices=verts)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    if bevel > 0:
        b = o.modifiers.new('b', 'BEVEL')
        b.width = bevel
        b.segments = 3
    return o


def prism(name, pts, z0, z1, mat, bevel=0.0):
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, z0)) for x, y in pts]
    face = bm.faces.new(vs)
    if face.normal.z < 0:
        face.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in [e for e in ext['geom'] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z = z1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if bevel > 0:
        b = o.modifiers.new('b', 'BEVEL')
        b.width = bevel
        b.segments = 4
        b.limit_method = 'ANGLE'
    for p in me.polygons:
        p.use_smooth = True
    return o


def box(name, x0, x1, y0, y1, z0, z1, mat, bevel=0.0):
    return prism(name, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, mat, bevel)


def tube_path(name, pts_3d, radius, mat, cyclic=False, bevel_res=5):
    cu = bpy.data.curves.new(name, 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = radius
    cu.bevel_resolution = bevel_res
    sp = cu.splines.new('POLY')
    sp.points.add(len(pts_3d) - 1)
    for i, (x, y, z) in enumerate(pts_3d):
        sp.points[i].co = (x, y, z, 1.0)
    sp.use_cyclic_u = cyclic
    cu.materials.append(mat)
    o = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(o)
    return o


def capsule_outline(length, r0, r1, n=28, direction=1):
    """Tapered flipper outline, pivot at (0, 0), pointing +x (1) or -x (-1)."""
    d = length
    a = math.asin((r0 - r1) / d)
    pts = []
    for i in range(n + 1):
        t = math.pi / 2 + a + (math.pi - 2 * a) * i / n
        pts.append((r0 * math.cos(t), r0 * math.sin(t)))
    for i in range(n + 1):
        t = -math.pi / 2 + a + (math.pi - 2 * a) * i / n
        pts.append((d + r1 * math.cos(t), r1 * math.sin(t)))
    pts = [(x * direction, y) for x, y in pts]
    if direction < 0:
        pts.reverse()
    return pts
