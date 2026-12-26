"""Kaiju Protocol: Claude Cut (Table 13) G1 v2: the three skyline towers as rendered toys, in the table's own light and
oblique lean (kc_render_parts.py's scene, light, shadow catcher and normal-map pass; the upper floor painting under
them for reflections), one sprite + normal map per HP state and the rise-again frames:

  kc_tower_<L|C|R>_3      intact: a glass-and-steel office tower with a stepped crown, rooftop beacon and antenna
  kc_tower_<L|C|R>_2      cracked: the crown sheared off, a corner smashed in, half its windows dark, embers
  kc_tower_<L|C|R>_1      broken: the top half gone, a jagged stump with bare girders and fires
  kc_tower_<L|C|R>_0      rubble: a low heap of slabs and girders across the footing, smouldering
  kc_tower_<L|C|R>_rise1…3  rebuilt by the tide / City Rebuild: the intact tower at 25 / 50 / 75 % of its height,
                          wrapped in scaffold (played rubble → rise1 → rise2 → rise3 → intact)

The physics stays the game's 60 × 40 rectangle (kc_upper.TOWERS); the model's footprint is that rectangle and it rises
44 pt (KcUpperTable.towerHeight), so its roof draws 44 × K up the table. Each tower differs a little (window tint,
crown). Original designs. Box per sprite: TOWER_BOX around the tower rect's bottom-left corner, 6 px/pt.
Usage: Blender -b -P kc_render_towers.py -- floor_upper.png out_dir [samples]"""
import bpy, bmesh, math, sys, os, random

argv = sys.argv[sys.argv.index('--') + 1:]
FLOOR, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SAMPLES = int(argv[2]) if len(argv) > 2 else 96
os.makedirs(OUT, exist_ok=True)
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kc_upper as U

K = 0.4040
PX = 6
LOWER_RECT = (-40.0, 740.0, 680.0, 600.0)     # here: the UPPER floor painting's rect (for the reflections)
TOWER_BOX = (-10.0, -12.0, 70.0, 62.0)        # x0, y0, x1, y1 relative to the tower rect's (minX, minY): KcUpperTable
H = 44.0
# kc_render_parts.py's helpers (reset, principled, lights, catcher, camera, normal_material, render_pair, smooth, link)
src = open(os.path.join(HERE, 'kc_render_parts.py')).read()
exec(src[src.index('# ------------------------------------------------------------------ scene, materials'):
         src.index('# ------------------------------------------------------------------ flippers')])


def box(name, x0, y0, z0, x1, y1, z1, mat):
    me = bpy.data.meshes.new(name)                    # origin at its centre, so a rotation turns it in place
    hx, hy, hz = (x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2
    vs = [(sx * hx, sy * hy, sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    me.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
    me.update()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    o.location = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    bpy.context.view_layer.update()
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.data.materials.append(mat)
    return o


def cyl(name, x, y, r, z0, z1, mat, verts=12):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=z1 - z0, location=(x, y, (z0 + z1) / 2), vertices=verts)
    o = bpy.context.object; o.name = name; o.data.materials.append(mat)
    return o


def windows_material(name, tint, lit_frac, seed):
    """Curtain wall: dark glass with a grid of windows (Brick texture in object space), some lit warm or cool."""
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*tint, 1)
    b.inputs['Metallic'].default_value = 0.5
    b.inputs['Roughness'].default_value = 0.18
    b.inputs['Coat Weight'].default_value = 0.4
    tc = nt.nodes.new('ShaderNodeTexCoord')
    br = nt.nodes.new('ShaderNodeTexBrick')
    br.inputs['Scale'].default_value = 1.0
    br.inputs['Brick Width'].default_value = 2.4; br.inputs['Row Height'].default_value = 3.4
    br.inputs['Mortar Size'].default_value = 0.55; br.offset = 0.0
    br.inputs['Color1'].default_value = (1, 1, 1, 1); br.inputs['Color2'].default_value = (0.0, 0.0, 0.0, 1)
    br.inputs['Mortar'].default_value = (0, 0, 0, 1)
    sep = nt.nodes.new('ShaderNodeSeparateXYZ'); nt.links.new(tc.outputs['Object'], sep.inputs[0])
    xy = nt.nodes.new('ShaderNodeMath'); xy.operation = 'ADD'
    unl = nt.nodes.new('ShaderNodeMath'); unl.operation = 'MULTIPLY_ADD'; unl.inputs[1].default_value = -K   # y − z·K: undo the lean
    nt.links.new(sep.outputs[2], unl.inputs[0]); nt.links.new(sep.outputs[1], unl.inputs[2])
    nt.links.new(sep.outputs[0], xy.inputs[0]); nt.links.new(unl.outputs[0], xy.inputs[1])
    zz = nt.nodes.new('ShaderNodeMath'); zz.operation = 'SUBTRACT'; zz.inputs[1].default_value = 0.0
    nt.links.new(sep.outputs[2], zz.inputs[0])
    comb = nt.nodes.new('ShaderNodeCombineXYZ')
    nt.links.new(xy.outputs[0], comb.inputs[0]); nt.links.new(zz.outputs[0], comb.inputs[1])
    nt.links.new(comb.outputs[0], br.inputs['Vector'])
    geo = nt.nodes.new('ShaderNodeNewGeometry'); gz = nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(geo.outputs['Normal'], gz.inputs[0])
    roof = nt.nodes.new('ShaderNodeMath'); roof.operation = 'GREATER_THAN'; roof.inputs[1].default_value = 0.6
    nt.links.new(gz.outputs[2], roof.inputs[0])
    wall = nt.nodes.new('ShaderNodeMath'); wall.operation = 'SUBTRACT'; wall.inputs[0].default_value = 1.0
    nt.links.new(roof.outputs[0], wall.inputs[1])
    mixc = nt.nodes.new('ShaderNodeMix'); mixc.data_type = 'RGBA'
    nt.links.new(roof.outputs[0], mixc.inputs['Factor'])
    mixc.inputs[6].default_value = (*tint, 1); mixc.inputs[7].default_value = (0.022, 0.024, 0.03, 1)
    nt.links.new(mixc.outputs[2], b.inputs['Base Color'])
    rr = nt.nodes.new('ShaderNodeMath'); rr.operation = 'MULTIPLY_ADD'; rr.inputs[1].default_value = 0.7; rr.inputs[2].default_value = 0.18
    nt.links.new(roof.outputs[0], rr.inputs[0]); nt.links.new(rr.outputs[0], b.inputs['Roughness'])
    # which windows are lit: the brick's per-brick random value (Color1/Color2 mix) thresholded
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 1 - lit_frac - 0.01
    ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
    ramp.color_ramp.elements[1].position = 1 - lit_frac
    ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(br.outputs['Color'], ramp.inputs['Fac'])
    mort = nt.nodes.new('ShaderNodeMath'); mort.operation = 'SUBTRACT'
    mort.inputs[0].default_value = 1.0
    nt.links.new(br.outputs['Fac'], mort.inputs[1])           # 1 inside a window, 0 on the frame
    lit = nt.nodes.new('ShaderNodeMath'); lit.operation = 'MULTIPLY'
    nt.links.new(ramp.outputs['Color'], lit.inputs[0]); nt.links.new(mort.outputs[0], lit.inputs[1])
    warm = (1.0, 0.66, 0.32) if seed % 2 == 0 else (0.55, 0.78, 1.0)
    b.inputs['Emission Color'].default_value = (*warm, 1)
    st = nt.nodes.new('ShaderNodeMath'); st.operation = 'MULTIPLY'; st.inputs[1].default_value = 1.6
    nt.links.new(lit.outputs[0], st.inputs[0])
    st2 = nt.nodes.new('ShaderNodeMath'); st2.operation = 'MULTIPLY'
    nt.links.new(st.outputs[0], st2.inputs[0]); nt.links.new(wall.outputs[0], st2.inputs[1])
    nt.links.new(st2.outputs[0], b.inputs['Emission Strength'])
    return m


def make_mats():
    global M_STEEL, M_CONC, M_CONC2, M_ROOF, M_TRIM, M_PAD, M_DARK, M_GIRDER, M_BEACON, M_FIRE, M_SCAFF
    M_STEEL = principled('steel', (0.55, 0.57, 0.6), metal=1.0, rough=0.35)
    M_CONC = principled('concrete', (0.16, 0.155, 0.15), rough=0.85, spec=0.2)
    M_CONC2 = principled('concrete2', (0.24, 0.22, 0.20), rough=0.8, spec=0.2)
    M_ROOF = principled('roofgear', (0.10, 0.105, 0.11), metal=0.6, rough=0.45)
    M_TRIM = principled('trim', (0.2, 0.9, 1.0), rough=0.4); M_TRIM.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value = (0.25, 0.85, 1.0, 1)
    M_TRIM.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = 3.0
    M_PAD = principled('pad', (0.06, 0.06, 0.065), rough=0.9, spec=0.1)
    M_DARK = principled('char', (0.05, 0.045, 0.04), rough=0.9, spec=0.1)
    M_GIRDER = principled('girder', (0.32, 0.18, 0.10), metal=0.8, rough=0.55)
    M_BEACON = principled('beacon', (1, 0.1, 0.05), rough=0.4); M_BEACON.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value = (1, 0.12, 0.05, 1)
    M_BEACON.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = 6.0
    M_FIRE = principled('fire', (1, 0.4, 0.1), rough=0.6); M_FIRE.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value = (1, 0.42, 0.08, 1)
    M_FIRE.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = 9.0
    M_SCAFF = principled('scaffold', (0.85, 0.65, 0.15), metal=0.6, rough=0.4)


TINTS = {'L': (0.10, 0.16, 0.26), 'C': (0.08, 0.12, 0.20), 'R': (0.14, 0.15, 0.22)}


def shear_all(sc):
    for o in list(sc.objects):
        if o.type not in ('MESH', 'CURVE'): continue
        if o.type == 'CURVE':
            bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
            bpy.context.view_layer.objects.active = o; bpy.ops.object.convert(target='MESH')
    for o in list(sc.objects):
        if o.type != 'MESH' or o.name.startswith('Plane') or o.name in ('reflectfloor',) or o.name.startswith('catch'):
            continue
        mw = o.matrix_world.copy(); o.data.transform(mw); o.matrix_world.identity()
        for v in o.data.vertices: v.co.y += v.co.z * K


def tower(name, rect, stage, rise=None, seed=0):
    """stage 3/2/1/0, or rise = 0.25/0.5/0.75 (the intact tower scaled in height, scaffolded)."""
    rng = random.Random(seed * 31 + stage)
    x0, y0, x1, y1 = rect
    lit = {3: 0.55, 2: 0.28, 1: 0.12, 0: 0.0}[stage] if rise is None else 0.15
    win = windows_material(f'win{name}{stage}', TINTS[name], lit, seed)
    objs = []
    if stage == 0 and rise is None:                      # rubble: slabs and girders across the footing
        objs.append(box('pad', x0 - 1, y0 - 1, 0, x1 + 1, y1 + 1, 1.2, M_PAD))
        for i in range(48):
            w, d_, h = rng.uniform(4, 13), rng.uniform(3, 9), rng.uniform(1.2, 3.5)
            cx, cy = rng.gauss((x0 + x1) / 2, 13), rng.gauss((y0 + y1) / 2, 8)
            cx, cy = min(max(cx, x0 + 4), x1 - 4), min(max(cy, y0 + 4), y1 - 4)
            dc = 1 - min(1, (((cx - (x0 + x1) / 2) / 30) ** 2 + ((cy - (y0 + y1) / 2) / 20) ** 2) ** 0.5)
            z = 0.5 + dc * rng.uniform(2, 8)
            o = box(f'slab{i}', cx - w / 2, cy - d_ / 2, z, cx + w / 2, cy + d_ / 2, z + h,
                    rng.choice([M_CONC, M_CONC2, M_CONC2, win, M_DARK, M_STEEL]))
            o.rotation_euler = (rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0, 3.1))
            objs.append(o)
        for i in range(4):
            o = box(f'girder{i}', -9, -0.8, -0.8, 9, 0.8, 0.8, M_GIRDER)
            o.location = (rng.uniform(x0 + 8, x1 - 8), rng.uniform(y0 + 8, y1 - 8), 4)
            o.rotation_euler = (rng.uniform(-0.6, 0.6), rng.uniform(-0.3, 0.3), rng.uniform(0, 3.1))
            objs.append(o)
        for i in range(3):
            bpy.ops.mesh.primitive_uv_sphere_add(radius=rng.uniform(1.2, 2.0),
                                                 location=(rng.uniform(x0 + 6, x1 - 6), rng.uniform(y0 + 6, y1 - 6), 4))
            o = bpy.context.object; o.data.materials.append(M_FIRE); objs.append(o)
        return objs
    top = H if stage >= 2 or rise is not None else H * 0.55
    if rise is not None: top = H * rise
    # the curtain-wall shaft with a steel base band
    objs.append(box('base', x0, y0, 0, x1, y1, 3.0, M_STEEL))
    shaft = box('shaft', x0 + 1, y0 + 1, 3.0, x1 - 1, y1 - 1, top, win)
    objs.append(shaft)
    # steel mullions on the front face every 10 pt, and corner columns
    for i, x in enumerate([x0 + 1 + k * 9.6 for k in range(7)]):
        objs.append(box(f'mul{i}', x - 0.5, y0 + 0.6, 3.0, x + 0.5, y0 + 1.3, top, M_STEEL))
    for cx, cy in ((x0 + 1, y0 + 1), (x1 - 1, y0 + 1), (x0 + 1, y1 - 1), (x1 - 1, y1 - 1)):
        objs.append(cyl('col', cx, cy, 1.2, 3.0, top, M_STEEL, verts=8))
    if stage == 3 and rise is None:                   # crown, beacon and antenna (varies per tower)
        inset = {'L': 6, 'C': 9, 'R': 4}[name]
        objs.append(box('crown', x0 + inset, y0 + inset * 0.6, top, x1 - inset, y1 - inset * 0.6, top + 4, M_ROOF))
        for (a0, b0, a1, b1) in ((x0 + 1, y0 + 1, x1 - 1, y0 + 1.8), (x0 + 1, y1 - 1.8, x1 - 1, y1 - 1),
                                 (x0 + 1, y0 + 1, x0 + 1.8, y1 - 1), (x1 - 1.8, y0 + 1, x1 - 1, y1 - 1)):
            objs.append(box('trim', a0, b0, top, a1, b1, top + 0.6, M_TRIM))
        objs.append(box('crown2', x0 + inset + 6, y0 + inset * 0.6 + 4, top + 4, x1 - inset - 6, y1 - inset * 0.6 - 4,
                        top + 7, win))
        objs.append(cyl('antenna', (x0 + x1) / 2 + {'L': -8, 'C': 0, 'R': 10}[name], (y0 + y1) / 2, 0.6, top + 7,
                        top + 16, M_STEEL, verts=6))
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.1, location=((x0 + x1) / 2 + {'L': -8, 'C': 0, 'R': 10}[name],
                                                                   (y0 + y1) / 2, top + 16.5))
        o = bpy.context.object; o.data.materials.append(M_BEACON); objs.append(o)
        for j in range(4):
            px, py = rng.uniform(x0 + 4, x0 + inset), rng.uniform(y0 + 5, y1 - 8)
            objs.append(box(f'hvac{j}', px - 1.6, py - 1.6, top, px + 1.6, py + 1.6, top + 2.2, M_ROOF))
        objs.append(cyl('tank', x1 - 4, y1 - 5, 2.2, top, top + 4, M_CONC2, verts=16))
    elif stage == 2:                                  # crown sheared: a smashed corner, roof debris, embers
        cut = box('cut', x1 - 30, y0 - 6, top - 22, x1 + 8, y1 + 6, top + 10, M_DARK)
        cut.rotation_euler = (0.15, -0.55, 0.25)
        mod = shaft.modifiers.new('cut', 'BOOLEAN'); mod.object = cut; mod.operation = 'DIFFERENCE'; mod.material_mode = 'TRANSFER'
        bpy.context.view_layer.objects.active = shaft; bpy.ops.object.modifier_apply(modifier='cut')
        bpy.data.objects.remove(cut)
        objs.append(box('roofslab', x0 + 6, y0 + 8, top, x0 + 30, y1 - 6, top + 2, M_CONC))
        for i in range(3):
            o = box(f'chunk{i}', -2.5, -2, -1.5, 2.5, 2, 1.5, M_CONC)
            o.location = (rng.uniform(x0 + 5, x1 - 10), rng.uniform(y0 + 5, y1 - 5), top + 2.5)
            o.rotation_euler = (rng.random(), rng.random(), rng.random()); objs.append(o)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.6, location=(x1 - 12, y0 + 6, top - 8))
        o = bpy.context.object; o.data.materials.append(M_FIRE); objs.append(o)
        objs.append(cyl('stub', (x0 + x1) / 2, (y0 + y1) / 2, 0.6, top, top + 5, M_STEEL, verts=6))
    elif stage == 1:                                  # the stump: a jagged top, bare girders, fires
        for j in range(3):
            cx = x0 + 10 + j * 20
            c2 = box(f'cutj{j}', cx - 14, y0 - 10, top - rng.uniform(0, 7), cx + 14, y1 + 10, top + 40, M_DARK)
            c2.rotation_euler = (rng.uniform(-0.3, 0.3), rng.uniform(-0.5, 0.5), 0)
            m2 = shaft.modifiers.new(f'c{j}', 'BOOLEAN'); m2.object = c2; m2.operation = 'DIFFERENCE'; m2.material_mode = 'TRANSFER'
            bpy.context.view_layer.objects.active = shaft; bpy.ops.object.modifier_apply(modifier=f'c{j}')
            bpy.data.objects.remove(c2)
        cut = box('cut', x0 - 10, y0 - 10, top + 2, x1 + 10, y1 + 10, top + 40, M_DARK)
        mod = shaft.modifiers.new('cut', 'BOOLEAN'); mod.object = cut; mod.operation = 'DIFFERENCE'; mod.material_mode = 'TRANSFER'
        bpy.context.view_layer.objects.active = shaft; bpy.ops.object.modifier_apply(modifier='cut')
        bpy.data.objects.remove(cut)
        for i in range(6):
            gx = x0 + 4 + i * (x1 - x0 - 8) / 5
            objs.append(box(f'gird{i}', gx - 0.7, y0 + 2, top - 6, gx + 0.7, y0 + 3.4, top + rng.uniform(2, 9), M_GIRDER))
        for i in range(3):
            bpy.ops.mesh.primitive_uv_sphere_add(radius=rng.uniform(1.4, 2.2),
                                                 location=(rng.uniform(x0 + 6, x1 - 6), rng.uniform(y0 + 6, y1 - 6), top - 3))
            o = bpy.context.object; o.data.materials.append(M_FIRE); objs.append(o)
        objs.append(box('heap', x0 - 3, y0 - 4, 0, x1 + 3, y0 + 3, 3.5, M_CONC))
    if rise is not None:                              # scaffold around the rising shaft
        for k in range(int(top // 6) + 1):
            z = 3 + k * 6
            for (a, b) in (((x0 - 2, y0 - 2), (x1 + 2, y0 - 2)), ((x1 + 2, y0 - 2), (x1 + 2, y1 + 2)),
                           ((x1 + 2, y1 + 2), (x0 - 2, y1 + 2)), ((x0 - 2, y1 + 2), (x0 - 2, y0 - 2))):
                objs.append(box('sc', min(a[0], b[0]) - 0.35, min(a[1], b[1]) - 0.35, z - 0.35,
                                max(a[0], b[0]) + 0.35, max(a[1], b[1]) + 0.35, z + 0.35, M_SCAFF))
        for (cx, cy) in ((x0 - 2, y0 - 2), (x1 + 2, y0 - 2), (x0 - 2, y1 + 2), (x1 + 2, y1 + 2),
                         ((x0 + x1) / 2, y0 - 2)):
            objs.append(cyl('pole', cx, cy, 0.4, 0, top + 4, M_SCAFF, verts=6))
        objs.append(cyl('crane', x1 - 6, y1 - 6, 0.7, top, top + 14, M_SCAFF, verts=6))
        objs.append(box('jib', x1 - 26, y1 - 6.6, top + 13, x1 - 2, y1 - 5.4, top + 14, M_SCAFF))
    return objs


names = ['L', 'C', 'R']
for i, n in enumerate(names):
    rect = U.TOWERS[[k for k in U.TOWERS][i]]
    x0, y0 = rect[0], rect[1]
    for stage, rise, label in [(3, None, '3'), (2, None, '2'), (1, None, '1'), (0, None, '0'),
                               (3, 0.25, 'rise1'), (3, 0.5, 'rise2'), (3, 0.75, 'rise3')]:
        sc = reset()
        make_mats()
        lights(sc, 0, 0)
        tower(n, rect, stage, rise, seed=i)
        bx = (x0 + TOWER_BOX[0], y0 + TOWER_BOX[1], x0 + TOWER_BOX[2], y0 + TOWER_BOX[3])
        c = catcher('catch', bx[0] - 20, bx[1] - 20, bx[2] + 20, bx[3] + 20, 0.0)
        for o in sc.objects:
            if o.type == 'MESH' and not o.name.startswith(('Plane', 'reflect', 'catch')):
                smooth(o) if o.name.startswith(('col', 'antenna', 'pole', 'crane')) else None
        shear_all(sc)
        camera(sc, *bx)
        render_pair(sc, f'kc_tower_{n}_{label}', catchers=(c,))
print('towers done')
