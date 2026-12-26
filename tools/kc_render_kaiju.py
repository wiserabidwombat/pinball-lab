"""Kaiju Protocol: Claude Cut (Table 13) G1 v3: the three Kaiju's heads in the lair and Apex Rex's stomp foot, rendered
as toys in the table's own light and oblique lean (kc_render_parts.py's scene, light, shadow catcher and normal-map
pass; the upper floor painting under them for reflections). Original designs:

  Tidebreaker  (sea)       a broad, wet, deep-teal sea-serpent head; glassy fin fans with glowing edges down its sides,
                           cyan bioluminescent spots, barnacle clusters, pale needle teeth, cyan eyes
  Voltjaw      (electric)  an armoured head of faceted charcoal plates, a ridge of glowing yellow crystal spines, a
                           second pair on its cheeks, yellow-hot teeth and eyes
  Apex Rex     (reptile)   a long, heavy-browed reptile snout in rough olive-brown scales, two horns swept back, a row of
                           bony back plates, orange eyes, ivory teeth

Each head sits in a dark churned pool at the jaw (kc_upper.KAIJU, the catch post: r 24), facing the player, its mouth
on the catch. Per Kaiju (T, V, A), each with a normal map (_n):
  kc_kaiju_<X>_hidden    submerged: only its brow and eyes break the water, ripples (no fight; the next one waits)
  kc_kaiju_<X>_up        surfaced: head up, mouth open on the catch (the fight)
  kc_kaiju_<X>_hit       hit reaction: snout thrown back, mouth wide, eyes squeezed, a flash in its colour
  kc_kaiju_<X>_down      defeated: slumped sideways into the pool, eyes dark
  kc_kaiju_foot          Apex Rex's stomp foot (the pop-up post at kc_upper.STOMP, r 14): three clawed toes
Boxes: KAIJU_BOX around the jaw centre, FOOT_BOX around the foot centre, 6 px/pt (shrunk to 3 px/pt afterwards).
Usage: Blender -b -P kc_render_kaiju.py -- floor_upper.png out_dir [samples]"""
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
LOWER_RECT = (-40.0, 740.0, 680.0, 600.0)     # the UPPER floor painting (for reflections)
KAIJU_BOX = (-60.0, -34.0, 60.0, 54.0)
FOOT_BOX = (-22.0, -20.0, 22.0, 26.0)
src = open(os.path.join(HERE, 'kc_render_parts.py')).read()
exec(src[src.index('# ------------------------------------------------------------------ scene, materials'):
         src.index('# ------------------------------------------------------------------ flippers')])


def emissive(name, col, strength):
    m = principled(name, col, rough=0.4)
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Emission Color'].default_value = (*col, 1); b.inputs['Emission Strength'].default_value = strength
    return m


def skin(name, col, rough, coat, scale, bump, kind='NOISE', metal=0.0, flash=None):
    """A skin with a procedural bump (noise: wet hide; voronoi: scales); flash: an emission in the Kaiju's colour."""
    m = principled(name, col, metal=metal, rough=rough, coat=coat)
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    if kind == 'VORONOI':
        t = nt.nodes.new('ShaderNodeTexVoronoi'); t.feature = 'DISTANCE_TO_EDGE'
        t.inputs['Scale'].default_value = scale; out = t.outputs['Distance']
    else:
        t = nt.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = scale
        t.inputs['Detail'].default_value = 8; out = t.outputs['Fac']
    nt.links.new(tc.outputs['Object'], t.inputs['Vector'])
    bp = nt.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump
    nt.links.new(out, bp.inputs['Height']); nt.links.new(bp.outputs['Normal'], b.inputs['Normal'])
    # darker in the crevices
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].color = (col[0] * 0.35, col[1] * 0.35, col[2] * 0.35, 1)
    ramp.color_ramp.elements[1].color = (col[0] * 1.3, col[1] * 1.3, col[2] * 1.3, 1)
    if kind == 'VORONOI': ramp.color_ramp.elements[1].position = 0.25
    nt.links.new(out, ramp.inputs['Fac']); nt.links.new(ramp.outputs['Color'], b.inputs['Base Color'])
    if flash:
        b.inputs['Emission Color'].default_value = (*flash, 1); b.inputs['Emission Strength'].default_value = 0.3
    return m


def ell(name, c, r, mat, rot=(0, 0, 0), seg=40, ring=24, ico=False, smooth_=True):
    if ico:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1, location=c)
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=ring, radius=1, location=c)
    o = bpy.context.object; o.name = name; o.scale = r; o.rotation_euler = rot
    o.data.materials.append(mat)
    if smooth_:
        for p in o.data.polygons: p.use_smooth = True
    return o


def cone(name, c, r, h, mat, rot=(0, 0, 0), verts=12):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=0, depth=h, location=c)
    o = bpy.context.object; o.name = name; o.rotation_euler = rot; o.data.materials.append(mat)
    for p in o.data.polygons: p.use_smooth = True
    return o


def parent_to(objs, piv):
    bpy.context.view_layer.update()
    for o in objs:
        o.parent = piv
        o.matrix_parent_inverse = piv.matrix_world.inverted()


def empty(name, loc, rot=(0, 0, 0)):
    e = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(e)
    e.location = loc; e.rotation_euler = rot
    bpy.context.view_layer.update()
    return e


def bake_transforms(sc):
    """Apply every parent/modifier into the meshes, then shear (y += z·K) for the table's lean."""
    bpy.context.view_layer.update()
    for o in list(sc.objects):
        if o.type != 'MESH' or o.name.startswith(('Plane', 'reflect', 'catch')): continue
        mw = o.matrix_world.copy()
        o.parent = None
        o.data.transform(mw); o.matrix_world.identity()
        for v in o.data.vertices: v.co.y += v.co.z * K


# ------------------------------------------------------------------ the three heads
KAIJU = {
    'T': dict(skin=(0.025, 0.11, 0.14), rough=0.22, coat=0.7, bumpk='NOISE', bscale=0.35, bump=0.35,
              eye=(0.3, 0.95, 1.0), teeth=(0.85, 0.9, 0.85), flash=(0.2, 0.65, 1.0), snout=20, metal=0.0),
    'V': dict(skin=(0.045, 0.045, 0.055), rough=0.35, coat=0.3, bumpk='VORONOI', bscale=0.12, bump=0.25,
              eye=(1.0, 0.9, 0.2), teeth=(1.0, 0.85, 0.3), flash=(1.0, 0.9, 0.2), snout=18, metal=0.45),
    'A': dict(skin=(0.11, 0.095, 0.045), rough=0.6, coat=0.1, bumpk='VORONOI', bscale=0.55, bump=0.6,
              eye=(1.0, 0.45, 0.08), teeth=(0.9, 0.85, 0.7), flash=(1.0, 0.3, 0.1), snout=25, metal=0.0),
}
STATES = {   # z offset, pitch (+ = snout up), roll, jaw open (deg), eye strength, flash
    'hidden': (-17.0, -4.0, 0.0, 0.0, 3.0, False),
    'up':     (0.0, 16.0, 0.0, 34.0, 3.0, False),
    'hit':    (3.0, 32.0, -10.0, 52.0, 1.2, True),
    'down':   (-7.0, -16.0, 28.0, 8.0, 0.0, False),
}


def head(sc, kind, state):
    p = KAIJU[kind]
    dz, pitch, roll, jaw, eye_s, flash = STATES[state]
    rng = random.Random(ord(kind))
    jx, jy = U.KAIJU
    M = skin('skin' + kind, p['skin'], p['rough'], p['coat'], p['bscale'], p['bump'], p['bumpk'], p['metal'],
             p['flash'] if flash else None)
    M_MOUTH = emissive('mouth', (0.35, 0.03, 0.04), 0.4 if state != 'down' else 0.0)
    M_TEETH = principled('teeth', p['teeth'], rough=0.3, coat=0.4)
    M_NOSE = principled('nose', (0.01, 0.01, 0.01), rough=0.5)
    if kind == 'V' and state != 'down':
        M_TEETH = emissive('teethV', p['teeth'], 2.0)
    M_EYE = emissive('eye', p['eye'], eye_s) if eye_s > 0 else principled('deadeye', (0.12, 0.12, 0.1), rough=0.2, coat=1)
    # the pool: a dark, glossy, churned water ellipse with a lighter rim of foam
    M_WATER = principled('water', (0.004, 0.02, 0.03), rough=0.06, coat=1.0, spec=0.8)
    nt = M_WATER.node_tree; b = nt.nodes['Principled BSDF']
    tn = nt.nodes.new('ShaderNodeTexNoise'); tn.inputs['Scale'].default_value = 0.25
    bp = nt.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = 0.25
    nt.links.new(tn.outputs['Fac'], bp.inputs['Height']); nt.links.new(bp.outputs['Normal'], b.inputs['Normal'])
    # G1 v4 (the glossy rim read as a plate): the pool fades out to its edge, so it soaks into the lair's ground
    tco = nt.nodes.new('ShaderNodeTexCoord'); gr = nt.nodes.new('ShaderNodeTexGradient'); gr.gradient_type = 'SPHERICAL'
    nt.links.new(tco.outputs['Object'], gr.inputs['Vector'])
    ra = nt.nodes.new('ShaderNodeValToRGB')
    ra.color_ramp.elements[0].position = 0.0; ra.color_ramp.elements[0].color = (0, 0, 0, 1)
    ra.color_ramp.elements[1].position = 0.45; ra.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(gr.outputs['Fac'], ra.inputs['Fac']); nt.links.new(ra.outputs['Color'], b.inputs['Alpha'])
    b.inputs['Coat Weight'].default_value = 0.35
    pool = ell('pool', (jx, jy + 10, 0.0), (40, 30, 0.6), M_WATER, seg=64, ring=16)
    M_FOAM = principled('foam', (0.07, 0.10, 0.11), rough=0.5)
    if state in ('hidden', 'down', 'hit'):
        for i, rr in enumerate((0.45, 0.62) if state != 'hit' else (0.5, 0.66, 0.8)):
            bpy.ops.mesh.primitive_torus_add(major_radius=1, minor_radius=0.015, location=(jx, jy + 6, 0.65))
            t = bpy.context.object; t.scale = (40 * rr, 30 * rr, 4); t.data.materials.append(M_FOAM)

    # pivot at the back of the skull, low: pitch and roll turn the whole head
    piv = empty('piv', (jx, jy + 22, 4 + dz))
    parts = []
    L = p['snout']
    parts.append(ell('neck', (jx, jy + 30, -6 + dz), (22, 16, 12), M))
    parts.append(ell('skull', (jx, jy + 14, 11 + dz), (24, 22, 13), M, ico=(kind == 'V'), smooth_=(kind != 'V')))
    up_snout = ell('snout', (jx, jy - L * 0.45, 11 + dz), (14, L, 7.5), M, ico=(kind == 'V'), smooth_=(kind != 'V'))
    parts.append(up_snout)
    # the lower jaw hinges open at the back of the snout
    hinge = empty('hinge', (jx, jy + 6, 6 + dz))
    low = ell('jaw', (jx, jy - L * 0.4, 4 + dz), (12.5, L * 0.92, 4.2), M, ico=(kind == 'V'), smooth_=(kind != 'V'))
    mouth = ell('mouth', (jx, jy - L * 0.35, 7 + dz), (11, L * 0.85, 3.5), M_MOUTH)
    lowteeth = []
    for i in range(9):
        a = math.radians(-70 + i * 17.5)
        x, y = jx + math.sin(a) * 10.5, jy - L * 0.35 - math.cos(a) * L * 0.75
        lowteeth.append(cone('lt', (x, y, 8 + dz), 1.1, 4.5, M_TEETH, rot=(0, 0, 0), verts=8))
    parent_to([low, mouth] + lowteeth, hinge)
    hinge.rotation_euler = (math.radians(jaw), 0, 0)
    for i in range(11):                      # the upper teeth hang down along the snout's rim
        a = math.radians(-75 + i * 15)
        x, y = jx + math.sin(a) * 12, jy - L * 0.45 - math.cos(a) * L * 0.85
        parts.append(cone('ut', (x, y, 4.5 + dz), 1.2, 5.5, M_TEETH, rot=(math.pi, 0, 0), verts=8))
    for sx in (-1, 1):                       # eyes under a brow
        parts.append(ell('eye', (jx + sx * 13, jy - 1, 18 + dz), (3.4, 3.0, 2.8), M_EYE))
        parts.append(ell('pupil', (jx + sx * 13, jy - 1.4, 20.6 + dz), (0.65, 2.0, 0.5), M_NOSE))
        parts.append(ell('brow', (jx + sx * 12.5, jy + 5, 20 + dz), (6, 3, 2.2), M, rot=(0, sx * 0.3, sx * 0.25)))
        parts.append(ell('nostril', (jx + sx * 4, jy - L * 1.2, 17.5 + dz), (1.3, 1.0, 0.8), M_NOSE))

    if kind == 'T':                          # fin fans with glowing edges, bioluminescent spots, barnacles
        M_FIN = principled('fin', (0.05, 0.35, 0.45), rough=0.15, coat=0.8)
        fb = M_FIN.node_tree.nodes['Principled BSDF']
        fb.inputs['Transmission Weight'].default_value = 0.6
        fb.inputs['Emission Color'].default_value = (0.1, 0.7, 0.9, 1); fb.inputs['Emission Strength'].default_value = 0.6
        M_SPOT = emissive('spot', (0.3, 0.95, 1.0), 2.5)
        M_BARN = skin('barn', (0.35, 0.33, 0.28), 0.8, 0.0, 1.5, 0.6, 'VORONOI')
        for sx in (-1, 1):
            for k in range(4):
                parts.append(ell('fin', (jx + sx * (26 + k * 2), jy + 4 + k * 8, 10 + dz - k), (9, 2.2, 0.7), M_FIN,
                                 rot=(0, sx * 0.35, sx * (0.5 + k * 0.25))))
                parts.append(ell('finedge', (jx + sx * (33 + k * 2), jy + 4 + k * 8 + sx * 0, 10 + dz - k),
                                 (1.2, 1.2, 1.2), M_SPOT))
        for k in range(16):
            parts.append(ell('spot', (jx + rng.uniform(-16, 16), jy + rng.uniform(-L * 0.9, 26),
                                      14 + dz + rng.uniform(-1, 2)), (0.9, 0.9, 0.9), M_SPOT))
        for k in range(5):
            parts.append(ell('barn', (jx + rng.uniform(-18, 18), jy + rng.uniform(10, 30), 17 + dz),
                             (2.2, 2.2, 1.4), M_BARN))
    elif kind == 'V':                        # crystal spines down the ridge and on the cheeks
        M_CRY = emissive('crystal', (1.0, 0.8, 0.15), 2.2)
        for k in range(5):
            h = 12 - k * 1.4
            parts.append(cone('spine', (jx, jy + 4 + k * 8, 22 + dz - k * 1.2), 2.6, h, M_CRY,
                              rot=(math.radians(-28), 0, 0), verts=5))
        for sx in (-1, 1):
            for k in range(2):
                parts.append(cone('cheek', (jx + sx * (19 + k * 3), jy + 2 + k * 9, 14 + dz), 2.0, 9, M_CRY,
                                  rot=(math.radians(-20), sx * math.radians(55), 0), verts=5))
            parts.append(ell('plate', (jx + sx * 16, jy + 12, 16 + dz), (9, 11, 4), M, rot=(0, sx * 0.4, 0),
                             ico=True, smooth_=False))
    else:                                    # Apex Rex: horns swept back, bony back plates
        M_HORN = principled('horn', (0.55, 0.48, 0.36), rough=0.35, coat=0.3)
        for sx in (-1, 1):
            parts.append(cone('horn', (jx + sx * 16, jy + 24, 22 + dz), 3.6, 20, M_HORN,
                              rot=(math.radians(-60), sx * math.radians(30), 0)))
            parts.append(ell('cheekbone', (jx + sx * 17, jy + 4, 11 + dz), (6, 9, 5), M))
        for k in range(4):
            parts.append(cone('plate', (jx, jy + 26 + k * 7, 14 + dz - k * 2.5), 3.5, 8 - k, M_HORN,
                              rot=(math.radians(-20), 0, 0), verts=4))
    parts.append(hinge)
    parent_to(parts, piv)
    piv.rotation_euler = (math.radians(-pitch), math.radians(roll), 0)
    return [pool]


def foot(sc):
    fx, fy = U.STOMP
    M = skin('footskin', (0.11, 0.095, 0.045), 0.6, 0.1, 0.9, 0.6, 'VORONOI')
    M_CLAW = principled('claw', (0.03, 0.025, 0.02), rough=0.15, coat=0.8)
    M_CRACK = principled('cracked', (0.03, 0.03, 0.03), rough=0.9)
    ell('crater', (fx, fy, 0.0), (18, 17, 0.4), M_CRACK, seg=32, ring=8)
    ell('pad', (fx, fy + 3, 4), (11, 10, 5), M)
    ell('ankle', (fx, fy + 8, 9), (8, 7, 6), M)
    for i, a in enumerate((-32, 0, 32)):
        r = math.radians(a)
        x, y = fx + math.sin(r) * 8, fy - math.cos(r) * 8
        ell('toe', (x, y, 3.5), (3.6, 7, 3.2), M, rot=(0, 0, -r))
        cx, cy = fx + math.sin(r) * 15.5, fy - math.cos(r) * 15.5
        cone('claw', (cx, cy, 2.5), 1.8, 6, M_CLAW, rot=(math.radians(-80), 0, -r), verts=10)


def frame(sc, box, center, name, catchers=()):
    bx = (center[0] + box[0], center[1] + box[1], center[0] + box[2], center[1] + box[3])
    c = catcher('catch', bx[0] - 20, bx[1] - 20, bx[2] + 20, bx[3] + 20, 0.0)
    bake_transforms(sc)
    camera(sc, *bx)
    render_pair(sc, name, catchers=(c,))


only = argv[3] if len(argv) > 3 else None
for kind in 'TVA':
    for state in STATES:
        if only and only != f'{kind}_{state}': continue
        sc = reset(); lights(sc, 0, 0)
        head(sc, kind, state)
        frame(sc, KAIJU_BOX, U.KAIJU, f'kc_kaiju_{kind}_{state}')
if not only or only == 'foot':
    sc = reset(); lights(sc, 0, 0)
    foot(sc)
    frame(sc, FOOT_BOX, U.STOMP, 'kc_kaiju_foot')
print('kaiju done')
