"""Table 12 (Kaiju Protocol) Phase 1: Batch-renders all mechanical hardware sprites + normal maps in Cycles.

Outputs into <out_dir>:
  - kaiju_ball.png (+ _n.png)
  - kaiju_flipper_l.png, kaiju_flipper_r.png (+ _n.png)
  - kaiju_bumper.png (+ _n.png)
  - kaiju_sling_l.png, kaiju_sling_r.png (+ _n.png)
  - kaiju_standup.png, kaiju_standup_lit.png, kaiju_standup_n.png
  - kaiju_hexshield_down.png, kaiju_hexshield_up.png, kaiju_hexshield_n.png
  - kaiju_ramp_subway.png, kaiju_ramp_subway_lo.png
  - kaiju_ramp_mecha.png, kaiju_ramp_mecha_lo.png
  - kaiju_plunger.png (+ _n.png)

Usage:
  blender -b --python tools/kaiju_render_hardware.py -- GreyInvasionPinball/Kaiju [samples] [only]
"""
import math
import os
import sys
import bpy
import bmesh
import mathutils

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kaiju_blender_kit as kit

argv = sys.argv[sys.argv.index('--') + 1:]
OUT = os.path.abspath(argv[0])
SAMPLES = int(argv[1]) if len(argv) > 1 else 64
ONLY = argv[2] if len(argv) > 2 else ''
PX = 6
RAMP_PX = 3
os.makedirs(OUT, exist_ok=True)


# 1. Chrome Steel Pinball
def render_ball():
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, world_strength=1.55, floor_tint=(0.14, 0.18, 0.28))
    steel = kit.principled('ball_steel', (0.93, 0.95, 0.98), metal=1.0, rough=0.14, coat=0.6, coat_rough=0.04)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=15.0, location=(0, 0, 15.0), segments=96, ring_count=48)
    ball = bpy.context.object
    ball.data.materials.append(steel)
    for p in ball.data.polygons:
        p.use_smooth = True
    kit.set_ortho_camera(sc, -17, -17, 17, 17, PX)
    kit.render_to(sc, OUT, 'kaiju_ball.png')
    kit.render_normals(sc, OUT, 'kaiju_ball')


# 2. Tactical Flippers (Left & Right, 80 pt length, pivot at origin, box -18..94 x -18..18)
def render_flipper(side):
    direction = 1 if side == 'l' else -1
    name = f'kaiju_flipper_{side}'
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc)

    bat_mat = kit.mat_painted_plastic('flip_bat', (0.96, 0.78, 0.12))
    rubber_mat = kit.mat_rubber('flip_rubber', (0.04, 0.04, 0.05))
    chrome = kit.mat_chrome('flip_chrome')
    crimson = kit.mat_painted_plastic('flip_hub', (0.85, 0.14, 0.16))

    # Inner polymer bat
    bat_pts = kit.capsule_outline(80.0, 9.5, 4.2, n=28, direction=direction)
    kit.prism('bat', bat_pts, 1.5, 16.0, bat_mat, bevel=1.1)

    # Outer silicone rubber ring
    rub_pts = kit.capsule_outline(80.0, 12.0, 6.0, n=32, direction=direction)
    kit.tube_path('rubber_band', [(x, y, 8.5) for x, y in rub_pts], 2.4, rubber_mat, cyclic=True)

    # Pivot hub & machined screw
    kit.cyl(6.2, 15.5, 17.6, crimson, bevel=0.5, name='hub')
    kit.cyl(2.8, 17.2, 18.6, chrome, bevel=0.3, name='screw')

    # Frame exact asymmetric pivot box matching KaijuFlipper anchor (18/112 or 94/112)
    kit.apply_oblique_shear(sc)
    if side == 'l':
        kit.set_ortho_camera(sc, -18, -18, 94, 18, PX)
    else:
        kit.set_ortho_camera(sc, -94, -18, 18, 18, PX)
    kit.render_to(sc, OUT, name + '.png')
    kit.render_normals(sc, OUT, name)


# 3. Reactor Pop Bumper (translucent cyan dome + chrome skirt + hazard ring)
def render_bumper():
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc)

    black = kit.mat_rubber('bmp_base', (0.03, 0.03, 0.04))
    chrome = kit.mat_chrome('bmp_chrome')
    body_mat = kit.mat_dark_steel('bmp_body')
    dome_mat = kit.mat_translucent_dome('bmp_dome', (0.08, 0.78, 0.96), (0.14, 0.95, 1.0), 0.72)
    ring_mat = kit.mat_painted_plastic('bmp_ring', (0.98, 0.84, 0.14))

    kit.cyl(26.0, 0.0, 2.2, black, bevel=0.6, name='base')
    bpy.ops.mesh.primitive_torus_add(major_radius=23.8, minor_radius=1.4, location=(0, 0, 4.4),
                                     major_segments=96, minor_segments=16)
    bpy.context.object.data.materials.append(chrome)
    kit.cyl(20.0, 2.0, 15.0, body_mat, bevel=0.8, name='body')
    kit.cyl(22.2, 13.6, 15.6, chrome, bevel=0.5, name='rim')

    # Translucent glowing reactor dome
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=(0, 0, 14.8), segments=96, ring_count=48)
    cap = bpy.context.object
    cap.scale = (21.6, 21.6, 7.6)
    cap.data.materials.append(dome_mat)
    bpy.context.view_layer.objects.active = cap
    bpy.ops.object.transform_apply(scale=True)

    # Raised yellow reactor hazard ring + chrome center nut
    bpy.ops.mesh.primitive_torus_add(major_radius=12.6, minor_radius=1.35, location=(0, 0, 20.4),
                                     major_segments=72, minor_segments=14)
    bpy.context.object.data.materials.append(ring_mat)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=2.6, location=(0, 0, 22.0), segments=32, ring_count=16)
    bpy.context.object.data.materials.append(chrome)

    kit.shear_frame_and_render(sc, OUT, 'kaiju_bumper', px_per_pt=PX)


# 4. Slingshot Assemblies (Left & Right: chrome posts + rubber band + raised hazard polycarbonate plastic)
def render_sling(side):
    is_left = (side == 'l')
    name = f'kaiju_sling_{side}'
    top = (124.0, 425.0)
    corner = (124.0, 355.0)
    tip = (160.0, 320.0)
    if not is_left:
        top = (568.0 - top[0], top[1])
        corner = (568.0 - corner[0], corner[1])
        tip = (568.0 - tip[0], tip[1])

    cx = (min(top[0], corner[0], tip[0]) + max(top[0], corner[0], tip[0])) / 2.0
    cy = (min(top[1], corner[1], tip[1]) + max(top[1], corner[1], tip[1])) / 2.0
    pts = [(p[0] - cx, p[1] - cy) for p in (top, corner, tip)]

    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc)

    chrome = kit.mat_chrome('sl_chrome')
    rubber = kit.mat_rubber('sl_rubber', (0.05, 0.05, 0.06))
    plastic = kit.mat_hazard_stripes('sl_plastic', (0.10, 0.18, 0.30), (0.98, 0.80, 0.14), period=11.0)
    trim = kit.mat_painted_plastic('sl_trim', (0.92, 0.20, 0.22))

    # Rubber band wrapping the 3 corner posts
    kit.tube_path('sling_rubber', [(x, y, 9.0) for x, y in pts], 3.2, rubber, cyclic=True)

    # 3 chrome corner posts + top hex nuts
    for i, ((px, py), r) in enumerate(zip(pts, (7.0, 5.5, 6.0))):
        kit.cyl(r, 0.0, 17.5, chrome, bevel=0.5, loc=(px, py), name=f'post_{i}')
        kit.cyl(r * 0.55, 20.2, 22.6, chrome, verts=6, bevel=0.3, loc=(px, py), name=f'nut_{i}')

    # Raised beveled slingshot plastic plate (z = 17..20.5)
    kit.prism('sling_plate', pts, 17.0, 20.4, plastic, bevel=0.8)
    kit.tube_path('sling_edge', [(x, y, 20.5) for x, y in pts], 1.1, trim, cyclic=True)

    kit.shear_frame_and_render(sc, OUT, name, px_per_pt=PX, pad=3.0)


# 5. Power Grid Standup Target (Unlit Crimson + Lit Electric Cyan + Shared Normal Map)
def render_standup():
    for lit in (False, True):
        sc = kit.reset_scene(SAMPLES)
        kit.setup_studio_lights(sc)
        steel = kit.mat_brushed_steel('st_steel')
        chrome = kit.mat_chrome('st_chrome')
        face_mat = (
            kit.mat_translucent_dome('st_lit', (0.12, 0.94, 1.0), (0.20, 0.98, 1.0), 1.2)
            if lit else
            kit.mat_painted_plastic('st_unlit', (0.86, 0.18, 0.22))
        )
        # Mounting bracket + leaf spring + beveled target face (26 x 8 pt)
        kit.box('bracket', -12.0, 12.0, -5.0, 1.0, 0.0, 4.0, steel, bevel=0.4)
        kit.box('target_face', -13.0, 13.0, -4.0, 4.0, 3.0, 22.0, face_mat, bevel=1.0)
        kit.cyl(2.2, 12.0, 16.0, chrome, bevel=0.3, loc=(0, 3.2), name='rivet')

        stem = 'kaiju_standup_lit' if lit else 'kaiju_standup'
        kit.shear_frame_and_render(sc, OUT, stem, px_per_pt=PX, normals=(not lit))


# 6. Pop-Up Hex-Shield Center Post (Down & Up + Shared Normal Map)
def render_hexshield():
    for raised in (False, True):
        sc = kit.reset_scene(SAMPLES)
        kit.setup_studio_lights(sc)
        steel = kit.mat_dark_steel('hs_bezel')
        chrome = kit.mat_chrome('hs_chrome')
        hex_mat = (
            kit.mat_translucent_dome('hs_up', (0.12, 0.94, 1.0), (0.20, 0.98, 1.0), 1.35)
            if raised else
            kit.mat_dark_steel('hs_down')
        )
        kit.cyl(12.2, 0.0, 2.2, steel, verts=6, bevel=0.5, name='bezel')
        kit.cyl(11.0, 1.8, 3.0, chrome, verts=6, bevel=0.3, name='trim')
        z_top = 18.0 if raised else 3.8
        kit.cyl(9.6, 2.0, z_top, hex_mat, verts=6, bevel=0.8, name='hex_post')

        stem = 'kaiju_hexshield_up' if raised else 'kaiju_hexshield_down'
        kit.shear_frame_and_render(sc, OUT, stem, px_per_pt=PX, normals=True)


# 7. Smoked Acrylic + Chrome Wireform Ramps (Subway Left & Mecha Right + _lo Floor Shadows)
def render_ramp(is_subway):
    name = 'kaiju_ramp_subway' if is_subway else 'kaiju_ramp_mecha'
    rect = (40.0, 416.0, 190.0, 836.0) if is_subway else (378.0, 416.0, 542.0, 836.0)
    mouth = (138.0, 745.0) if is_subway else (430.0, 745.0)
    ctrl = (64.0, 840.0) if is_subway else (504.0, 840.0)
    exit_pt = (99.0, 440.0) if is_subway else (508.0, 512.0)
    tint = (0.12, 0.82, 0.98) if is_subway else (0.98, 0.80, 0.16)

    # Sample smooth 3D centerline curve (climbs from mouth z=2 -> peak z=44 -> descends to exit z=12)
    n = 36
    center_3d = []
    for i in range(n + 1):
        t = i / n
        u = 1.0 - t
        x = u * u * mouth[0] + 2 * u * t * ctrl[0] + t * t * exit_pt[0]
        y = u * u * mouth[1] + 2 * u * t * ctrl[1] + t * t * exit_pt[1]
        z = 2.0 + 42.0 * math.sin(min(1.0, t * 1.15) * math.pi * 0.65)
        if t > 0.72:
            z = max(10.0, z * (1.0 - (t - 0.72) * 1.4))
        center_3d.append((x, y, z))

    def offset_rails(width_half, dz):
        left_r, right_r = [], []
        for i in range(len(center_3d)):
            p_prev = center_3d[max(0, i - 1)]
            p_next = center_3d[min(len(center_3d) - 1, i + 1)]
            dx, dy = p_next[0] - p_prev[0], p_next[1] - p_prev[1]
            ln = max(math.hypot(dx, dy), 0.001)
            nx, ny = -dy / ln, dx / ln
            cx, cy, cz = center_3d[i]
            left_r.append((cx + nx * width_half, cy + ny * width_half, cz + dz))
            right_r.append((cx - nx * width_half, cy - ny * width_half, cz + dz))
        return left_r, right_r

    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, center=((rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2))

    acrylic = kit.mat_smoked_acrylic('ramp_acrylic', tint)
    acrylic_wall = kit.mat_smoked_acrylic('ramp_acrylic_wall', tint)
    chrome = kit.mat_chrome('ramp_chrome')
    steel = kit.mat_brushed_steel('ramp_steel')

    def make_ribbon(rname, a_pts, b_pts, mat, thick=0.0):
        bm = bmesh.new()
        va = [bm.verts.new(p) for p in a_pts]
        vb = [bm.verts.new(p) for p in b_pts]
        for k in range(len(a_pts) - 1):
            bm.faces.new([va[k], va[k + 1], vb[k + 1], vb[k]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(rname)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat)
        for poly in me.polygons:
            poly.use_smooth = True
        obj = bpy.data.objects.new(rname, me)
        sc.collection.objects.link(obj)
        if thick:
            mod = obj.modifiers.new('s', 'SOLIDIFY')
            mod.thickness = thick
            mod.offset = -1
        return obj

    # Smoked acrylic flat U-channel deck (upper half) + twin chrome wireform return rails
    l_deck, r_deck = offset_rails(17.0, 0.0)
    l_wall, r_wall = offset_rails(17.0, 12.0)
    # Tangent-aligned stainless entrance flap
    d0 = (center_3d[1][0] - center_3d[0][0], center_3d[1][1] - center_3d[0][1])
    dln = max(math.hypot(*d0), 0.001)
    tx, ty = d0[0] / dln, d0[1] / dln
    flap_pts = [
        (l_deck[0][0] - tx * 14, l_deck[0][1] - ty * 14),
        (r_deck[0][0] - tx * 14, r_deck[0][1] - ty * 14),
        (r_deck[0][0] + tx * 4, r_deck[0][1] + ty * 4),
        (l_deck[0][0] + tx * 4, l_deck[0][1] + ty * 4),
    ]
    kit.prism('entrance_flap', flap_pts, 0.4, 2.2, steel, bevel=0.35)

    cut = 16
    make_ribbon('acrylic_floor', l_deck[:cut], r_deck[:cut], acrylic, thick=1.4)
    make_ribbon('acrylic_wall_l', l_deck[:cut], l_wall[:cut], acrylic_wall, thick=0.9)
    make_ribbon('acrylic_wall_r', r_deck[:cut], r_wall[:cut], acrylic_wall, thick=0.9)
    kit.tube_path('wire_l_lo', l_deck, 2.3, chrome)
    kit.tube_path('wire_r_lo', r_deck, 2.3, chrome)
    kit.tube_path('wire_l_hi', l_wall, 1.9, chrome)
    kit.tube_path('wire_r_hi', r_wall, 1.9, chrome)

    # Cross-ties every 6 segments for realistic welded wireform construction
    for i in range(4, len(center_3d) - 2, 6):
        kit.tube_path(f'tie_{i}', [l_wall[i], l_deck[i], r_deck[i], r_wall[i]], 1.5, chrome)

    # 1. Render oblique ramp sprite
    kit.apply_oblique_shear(sc)
    kit.set_ortho_camera(sc, rect[0], rect[1], rect[2], rect[3], RAMP_PX)
    kit.render_to(sc, OUT, name + '.png')

    # 2. Render baked floor shadow catcher pass (_lo.png)
    for o in list(sc.objects):
        if o.type == 'MESH' and o.visible_camera:
            o.visible_camera = False
    bpy.ops.mesh.primitive_plane_add(size=1000, location=((rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2, 0.0))
    catcher = bpy.context.object
    catcher.is_shadow_catcher = True
    sc.cycles.samples = 32
    kit.render_to(sc, OUT, name + '_lo.png')


# 8. Machined Plunger Rod + Rubber Tip + Helical Spring
def render_plunger():
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc)

    chrome = kit.mat_chrome('pl_chrome')
    steel = kit.mat_brushed_steel('pl_steel')
    rubber = kit.mat_rubber('pl_tip', (0.04, 0.04, 0.05))

    # Rubber shooter tip at top (+y)
    bpy.ops.mesh.primitive_cylinder_add(radius=8.5, depth=12.0, location=(0, 22.0, 12.0),
                                        rotation=(math.pi / 2, 0, 0), vertices=48)
    tip = bpy.context.object
    tip.data.materials.append(rubber)

    # Chrome plunger rod
    bpy.ops.mesh.primitive_cylinder_add(radius=4.2, depth=56.0, location=(0, -6.0, 12.0),
                                        rotation=(math.pi / 2, 0, 0), vertices=48)
    rod = bpy.context.object
    rod.data.materials.append(chrome)

    # Helical compression spring coils
    coil_pts = []
    turns = 8
    steps = turns * 14
    for i in range(steps + 1):
        t = i / steps
        ang = t * turns * 2.0 * math.pi
        y = 14.0 - t * 44.0
        coil_pts.append((8.2 * math.cos(ang), y, 12.0 + 8.2 * math.sin(ang)))
    kit.tube_path('spring', coil_pts, 1.35, steel, bevel_res=3)

    kit.shear_frame_and_render(sc, OUT, 'kaiju_plunger', px_per_pt=PX)


JOBS = [
    ('ball', render_ball),
    ('flipper_l', lambda: render_flipper('l')),
    ('flipper_r', lambda: render_flipper('r')),
    ('bumper', render_bumper),
    ('sling_l', lambda: render_sling('l')),
    ('sling_r', lambda: render_sling('r')),
    ('standup', render_standup),
    ('hexshield', render_hexshield),
    ('ramp_subway', lambda: render_ramp(True)),
    ('ramp_mecha', lambda: render_ramp(False)),
    ('plunger', render_plunger),
]

if __name__ == '__main__':
    for key, fn in JOBS:
        if not ONLY or ONLY in key:
            fn()
