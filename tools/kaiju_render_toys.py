"""Table 12 (Kaiju Protocol) Phase 2: Renders hero 3D toys & recessed subway tunnel diorama in Cycles.

Outputs into <out_dir>:
  - kaiju_head_upper.png (+ _n.png)      Articulated Kaiju upper skull & horn crest
  - kaiju_head_jaw.png (+ _n.png)        Articulated lower mandible with fangs & hydraulic hinges
  - kaiju_tower_side_intact.png (+ _n)   38x28 West/East skyscraper (intact, damaged, rubble)
  - kaiju_tower_side_damaged.png (+ _n)
  - kaiju_tower_side_rubble.png (+ _n)
  - kaiju_tower_center_intact.png (+ _n) 56x30 Center HQ skyscraper (intact, damaged, rubble)
  - kaiju_tower_center_damaged.png (+ _n)
  - kaiju_tower_center_rubble.png (+ _n)
  - kaiju_railgun_base.png (+ _n.png)    Armored turret pedestal & azimuth bearing ring
  - kaiju_railgun_barrel.png (+ _n.png)  Twin electromagnetic rails + copper coils (pivot at origin, +X)
  - kaiju_subway_tunnel.png              Under-playfield recessed subway tunnel & tracks (negative parallax)
  - kaiju_subway_grate_closed.png (+ _n) Heavy cast-iron subway portal grate (closed / open)
  - kaiju_subway_grate_open.png (+ _n)

Usage:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python tools/kaiju_render_toys.py -- GreyInvasionPinball/Kaiju [samples] [only]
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
TUNNEL_PX = 3
os.makedirs(OUT, exist_ok=True)


# ------------------------------------------------------------------ 1. Articulated Kaiju Head
def render_kaiju_head():
    # Pass A: Upper cranium + swept dorsal horn crest + armored snout + glowing eye sockets
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, world_strength=0.85)

    carapace = kit.principled('k_carapace', (0.48, 0.50, 0.56), metal=0.22, rough=0.32, coat=0.7, coat_rough=0.12)
    crest_mat = kit.principled('k_crest', (0.30, 0.32, 0.38), metal=0.35, rough=0.28, coat=0.8)
    spine_glow = kit.principled('k_spine', (0.85, 0.92, 1.0), rough=0.18, coat=0.9,
                                emit_color=(0.90, 0.96, 1.0), emit_strength=0.85)
    chrome = kit.mat_chrome('k_chrome')
    dark = kit.mat_dark_steel('k_dark')
    ivory = kit.principled('k_ivory', (0.94, 0.92, 0.85), rough=0.24, coat=0.6)

    # Armored mechanical neck collar / mount plate
    kit.cyl(30.0, 0.0, 5.0, dark, bevel=0.8, name='collar')
    bpy.ops.mesh.primitive_torus_add(major_radius=29.0, minor_radius=1.6, location=(0, 0, 5.5),
                                     major_segments=64, minor_segments=14)
    bpy.context.object.data.materials.append(chrome)

    # Sculpted domed cranium
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=(0, 2, 16), segments=64, ring_count=32)
    skull = bpy.context.object
    skull.scale = (26.0, 25.0, 15.0)
    skull.data.materials.append(carapace)
    bpy.context.view_layer.objects.active = skull
    bpy.ops.object.transform_apply(scale=True)

    # Armored snout bridge extending forward (-Y toward player)
    snout_pts = [(-17, 2), (-13, -24), (0, -29), (13, -24), (17, 2)]
    kit.prism('snout', snout_pts, 10.0, 23.0, carapace, bevel=2.2)

    # Swept armored brow ridges over eye sockets
    for sgn in (-1, 1):
        brow_pts = [(sgn * 5, -6), (sgn * 22, -2), (sgn * 24, 6), (sgn * 6, 4)]
        kit.prism(f'brow_{sgn}', brow_pts, 21.0, 27.5, crest_mat, bevel=1.2)
        # Recessed glowing eye socket
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=(sgn * 13.0, -7.5, 22.0), segments=32, ring_count=16)
        eye = bpy.context.object
        eye.scale = (5.5, 3.2, 3.0)
        eye.rotation_euler = (0, 0, sgn * math.radians(-22))
        eye.data.materials.append(spine_glow)

    # Sweeping dorsal horns (left, right, center ridge)
    horn_specs = [
        ((-16, 10, 22), (-36, 32, 36), 6.5, 1.4, crest_mat),
        ((16, 10, 22), (36, 32, 36), 6.5, 1.4, crest_mat),
        ((-9, 14, 25), (-18, 34, 40), 4.5, 1.0, spine_glow),
        ((9, 14, 25), (18, 34, 40), 4.5, 1.0, spine_glow),
        ((0, 8, 28), (0, 38, 44), 5.2, 1.1, spine_glow),
    ]
    for idx, (p0, p1, r0, r1, mat) in enumerate(horn_specs):
        mid = ((p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5 + 3, (p0[2] + p1[2]) * 0.5 + 4)
        cu = bpy.data.curves.new(f'horn_{idx}', 'CURVE')
        cu.dimensions = '3D'
        cu.bevel_depth = 1.0
        cu.bevel_resolution = 4
        cu.use_fill_caps = True
        sp = cu.splines.new('POLY')
        sp.points.add(2)
        for k, (pt, rad) in enumerate([(p0, r0), (mid, (r0 + r1) * 0.55), (p1, r1)]):
            sp.points[k].co = (*pt, 1)
            sp.points[k].radius = rad
        cu.materials.append(mat)
        obj = bpy.data.objects.new(f'horn_{idx}', cu)
        sc.collection.objects.link(obj)

    # Upper canine fangs protruding under snout
    for fx, fz, rad in [(-11, 10, 2.4), (-5, 9.5, 1.8), (5, 9.5, 1.8), (11, 10, 2.4)]:
        bpy.ops.mesh.primitive_cone_add(radius1=rad, radius2=0.35, depth=8.0,
                                        location=(fx, -25.5, fz - 2.0),
                                        rotation=(math.radians(155), 0, 0), vertices=20)
        bpy.context.object.data.materials.append(ivory)

    kit.shear_frame_and_render(sc, OUT, 'kaiju_head_upper', px_per_pt=PX, pad=4.0)

    # Pass B: Articulated Lower Mandible (drops downward when roaring / locking a ball)
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, world_strength=0.85)

    jaw_mat = kit.principled('kj_jaw', (0.38, 0.40, 0.46), metal=0.28, rough=0.34, coat=0.65)
    throat = kit.principled('kj_throat', (0.95, 0.35, 0.14), rough=0.30,
                            emit_color=(1.0, 0.45, 0.15), emit_strength=1.4)
    ivory = kit.principled('kj_ivory', (0.95, 0.93, 0.86), rough=0.22, coat=0.6)
    chrome = kit.mat_chrome('kj_chrome')

    # U-shaped armored mandible
    jaw_pts = [(-21, 0), (-19, -20), (-11, -31), (0, -34), (11, -31), (19, -20), (21, 0),
               (14, 0), (12, -16), (0, -23), (-12, -16), (-14, 0)]
    kit.prism('mandible', jaw_pts, 1.5, 11.5, jaw_mat, bevel=1.6)

    # Glowing molten throat core inside jaw
    bpy.ops.mesh.primitive_cylinder_add(radius=12.5, depth=4.0, location=(0, -11, 3.0), vertices=32)
    bpy.context.object.data.materials.append(throat)

    # Chrome hydraulic hinge pistons on left & right cheeks
    for sgn in (-1, 1):
        kit.cyl(3.8, 2.0, 12.0, chrome, bevel=0.4, loc=(sgn * 20.5, -2.0), name=f'hinge_{sgn}')

    # Lower fangs pointing upward
    for fx, fy, rad, h in [(-12, -25, 2.3, 8.0), (-6, -29, 1.8, 6.5), (0, -30.5, 2.0, 7.0),
                           (6, -29, 1.8, 6.5), (12, -25, 2.3, 8.0)]:
        bpy.ops.mesh.primitive_cone_add(radius1=rad, radius2=0.35, depth=h,
                                        location=(fx, fy, 11.0 + h * 0.35),
                                        rotation=(math.radians(-18), 0, 0), vertices=20)
        bpy.context.object.data.materials.append(ivory)

    kit.shear_frame_and_render(sc, OUT, 'kaiju_head_jaw', px_per_pt=PX, pad=4.0)


# ------------------------------------------------------------------ 2. Destructible 3D Skyscrapers
def render_tower(kind, state):
    is_center = (kind == 'center')
    w = 56.0 if is_center else 38.0
    d = 30.0 if is_center else 28.0
    # 2.5x taller cyberpunk Shatterdome skyscrapers (base footprint untouched)
    h = 114.0 if is_center else 94.0
    stem = f'kaiju_tower_{kind}_{state}'

    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, world_strength=0.85)

    steel = kit.principled('tw_steel', (0.14, 0.22, 0.36), metal=0.62, rough=0.28, coat=0.75)
    upper_steel = kit.principled('tw_upper', (0.18, 0.28, 0.44), metal=0.68, rough=0.24, coat=0.80)
    dark_steel = kit.mat_dark_steel('tw_dark')
    chrome = kit.mat_chrome('tw_chrome')
    glass_gold = kit.principled('tw_gold', (1.0, 0.86, 0.34), rough=0.12, coat=0.95,
                                emit_color=(1.0, 0.84, 0.26), emit_strength=1.25)
    glass_cyan = kit.principled('tw_cyan', (0.16, 0.94, 1.0), rough=0.12, coat=0.95,
                                emit_color=(0.14, 0.94, 1.0), emit_strength=1.35)
    neon_trim = glass_gold if is_center else glass_cyan
    glass_dark = kit.principled('tw_off', (0.05, 0.08, 0.14), rough=0.14, coat=0.95)
    beacon = kit.principled('tw_beacon', (1.0, 0.18, 0.16), rough=0.16,
                            emit_color=(1.0, 0.20, 0.16), emit_strength=2.8)
    fire_glow = kit.principled('tw_fire', (1.0, 0.40, 0.08), rough=0.28,
                               emit_color=(1.0, 0.44, 0.10), emit_strength=2.2)
    concrete = kit.principled('tw_conc', (0.28, 0.27, 0.29), rough=0.76)

    hw, hd = w / 2.0, d / 2.0

    if state == 'rubble':
        # Low jagged collapsed concrete slabs + twisted steel beams + ember fissures
        slabs = [
            (-hw * 0.92, -hw * 0.10, -hd * 0.78, hd * 0.45, 0.0, 6.2, 0.12),
            (-hw * 0.20, hw * 0.88, -hd * 0.65, hd * 0.72, 0.0, 7.5, -0.16),
            (-hw * 0.62, hw * 0.55, -hd * 0.35, hd * 0.85, 2.0, 9.2, 0.08),
        ]
        for idx, (x0, x1, y0, y1, z0, z1, rot) in enumerate(slabs):
            o = kit.box(f'slab_{idx}', x0, x1, y0, y1, z0, z1, concrete, bevel=0.7)
            o.rotation_euler = (rot * 0.5, rot, rot * 0.8)
        kit.box('embers', -hw * 0.55, hw * 0.55, -hd * 0.35, hd * 0.35, 0.5, 4.2, fire_glow)
        for idx, (p0, p1) in enumerate([
            ((-hw * 0.7, -hd * 0.2, 3.0), (-hw * 0.1, hd * 0.5, 11.0)),
            ((hw * 0.6, -hd * 0.4, 2.5), (hw * 0.15, hd * 0.3, 10.0)),
        ]):
            kit.tube_path(f'rebar_{idx}', [p0, p1], 1.1, dark_steel)
        kit.shear_frame_and_render(sc, OUT, stem, px_per_pt=PX, pad=3.0)
        return

    # Stepped cyberpunk skyscraper geometry
    tier1_h = h * 0.64 if state == 'intact' else h * 0.56
    top_h = h if state == 'intact' else tier1_h

    # Heavy armored base plinth + glowing perimeter accent strip
    kit.box('plinth', -hw, hw, -hd, hd, 0.0, 6.0, dark_steel, bevel=0.6)
    kit.box('plinth_neon', -hw - 0.3, hw + 0.3, -hd - 0.3, hd + 0.3, 4.6, 6.2, neon_trim)

    # Lower main tower shaft
    kit.box('shaft_t1', -hw + 1.0, hw - 1.0, -hd + 1.0, hd - 1.0, 5.5, tier1_h, steel, bevel=0.8)

    # Vertical chrome curtain-wall mullions on front (-Y)
    cols = 5 if is_center else 3
    for c in range(cols + 1):
        mx = -hw + 2.0 + (w - 4.0) * c / cols
        kit.box(f'mullion_t1_{c}', mx - 0.75, mx + 0.75, -hd + 0.3, -hd + 1.8, 6.0, tier1_h, chrome)

    # Glowing window rows on lower shaft (front -Y and left/right sides ±X)
    row_pitch = 9.0
    rows_t1 = int((tier1_h - 10.0) // row_pitch)
    for r in range(rows_t1):
        wz0 = 9.0 + r * row_pitch
        wz1 = wz0 + 5.2
        if wz1 > tier1_h - 3.0:
            continue
        for c in range(cols):
            wx0 = -hw + 3.0 + (w - 6.0) * c / cols
            wx1 = wx0 + (w - 6.0) / cols - 1.8
            is_broken = (state == 'damaged' and ((r + c) % 2 == 0))
            if state == 'damaged' and r >= rows_t1 - 2 and c == cols // 2:
                wmat = fire_glow
            elif is_broken:
                wmat = glass_dark
            else:
                wmat = glass_cyan if ((r + c) % 3 == 0 and not is_center) or (is_center and r % 3 == 1) else glass_gold
            kit.box(f'win_t1_{r}_{c}', wx0, wx1, -hd + 0.5, -hd + 1.6, wz0, wz1, wmat)

        # Side facade window slits (±X) for oblique depth
        side_mat = glass_dark if (state == 'damaged' and r % 2 == 1) else (glass_cyan if r % 2 == 0 else glass_gold)
        kit.box(f'side_win_l_{r}', -hw + 0.4, -hw + 1.4, -hd + 5.0, hd - 5.0, wz0, wz1, side_mat)
        kit.box(f'side_win_r_{r}', hw - 1.4, hw - 0.4, -hd + 5.0, hd - 5.0, wz0, wz1, side_mat)

    if state == 'intact':
        # Glowing Shatterdome neon billboard / crown band at tier-1 setback
        kit.box('setback_ledge', -hw + 0.4, hw - 0.4, -hd + 0.4, hd - 0.4, tier1_h - 1.0, tier1_h + 2.8, dark_steel, bevel=0.5)
        kit.box('billboard_band', -hw - 0.2, hw + 0.2, -hd - 0.2, hd + 0.2, tier1_h - 0.2, tier1_h + 2.2, neon_trim)

        # Upper stepped penthouse tier (inset 18% in X and Y)
        uhw, uhd = hw * 0.80, hd * 0.80
        kit.box('shaft_t2', -uhw, uhw, -uhd, uhd, tier1_h + 2.0, top_h, upper_steel, bevel=0.7)

        # Vertical glowing corner accent strips on upper tier
        for sx in (-1, 1):
            cx = sx * (uhw - 0.5)
            kit.box(f'corner_neon_{sx}', cx - 0.9, cx + 0.9, -uhd - 0.3, -uhd + 1.2, tier1_h + 3.0, top_h - 1.0, neon_trim)

        # Upper-tier glowing windows
        u_cols = 3 if is_center else 2
        u_rows = int((top_h - tier1_h - 8.0) // 8.5)
        for r in range(u_rows):
            wz0 = tier1_h + 5.5 + r * 8.5
            wz1 = wz0 + 4.8
            if wz1 > top_h - 2.5:
                continue
            for c in range(u_cols):
                wx0 = -uhw + 2.6 + (2 * uhw - 5.2) * c / u_cols
                wx1 = wx0 + (2 * uhw - 5.2) / u_cols - 1.8
                wmat = glass_gold if (is_center or r % 2 == 0) else glass_cyan
                kit.box(f'win_t2_{r}_{c}', wx0, wx1, -uhd - 0.1, -uhd + 1.2, wz0, wz1, wmat)

        # Rooftop parapet crown, neon roof rim, HVAC units, helipad & tall communications spire
        kit.box('roof_cap', -uhw - 0.6, uhw + 0.6, -uhd - 0.6, uhd + 0.6, top_h - 0.8, top_h + 3.2, dark_steel, bevel=0.5)
        kit.box('roof_neon', -uhw - 0.8, uhw + 0.8, -uhd - 0.8, uhd + 0.8, top_h + 0.8, top_h + 2.4, neon_trim)
        kit.box('hvac_l', -uhw * 0.62, -uhw * 0.16, -uhd * 0.38, uhd * 0.38, top_h + 3.0, top_h + 8.5, chrome, bevel=0.4)
        if is_center:
            kit.cyl(8.2, top_h + 3.0, top_h + 4.4, dark_steel, bevel=0.3, loc=(uhw * 0.28, 0), name='helipad')
            bpy.ops.mesh.primitive_torus_add(major_radius=7.0, minor_radius=0.8, location=(uhw * 0.28, 0, top_h + 4.6),
                                             major_segments=48, minor_segments=12)
            bpy.context.object.data.materials.append(glass_gold)
        spire_h = 22.0 if is_center else 18.0
        kit.cyl(1.6, top_h + 3.0, top_h + 3.0 + spire_h * 0.45, dark_steel, loc=(0, uhd * 0.22), name='spire_base')
        kit.cyl(1.0, top_h + 3.0 + spire_h * 0.40, top_h + 3.0 + spire_h, chrome, loc=(0, uhd * 0.22), name='spire')
        bpy.ops.mesh.primitive_uv_sphere_add(radius=2.5, location=(0, uhd * 0.22, top_h + 4.2 + spire_h), segments=24, ring_count=12)
        bpy.context.object.data.materials.append(beacon)
    else:
        # Damaged: sheared-off upper floor, molten fire core, jagged concrete crown & bent antenna
        kit.box('broken_core', -hw * 0.58, hw * 0.52, -hd * 0.48, hd * 0.45, tier1_h - 2.0, tier1_h + 6.0, fire_glow)
        jagged = kit.box('cracked_top', -hw * 0.84, hw * 0.38, -hd * 0.72, hd * 0.66, tier1_h - 1.5, tier1_h + 12.0, concrete, bevel=0.5)
        jagged.rotation_euler = (0.14, -0.18, 0.08)
        jagged2 = kit.box('cracked_top_2', hw * 0.05, hw * 0.78, -hd * 0.55, hd * 0.50, tier1_h - 2.0, tier1_h + 8.5, dark_steel, bevel=0.4)
        jagged2.rotation_euler = (-0.12, 0.22, -0.10)
        kit.tube_path('bent_spire', [(2, 4, tier1_h + 4), (11, 6, tier1_h + 20)], 1.2, chrome)

    kit.shear_frame_and_render(sc, OUT, stem, px_per_pt=PX, pad=3.5)


# ------------------------------------------------------------------ 3. Sweeping 3D Railgun Turret
def render_railgun():
    # Pass A: Armored octagonal pedestal base + azimuth chrome bearing ring
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, world_strength=0.85)

    dark = kit.mat_dark_steel('rg_dark')
    steel = kit.mat_brushed_steel('rg_steel')
    chrome = kit.mat_chrome('rg_chrome')
    hazard = kit.mat_hazard_stripes('rg_haz', (0.12, 0.16, 0.24), (0.98, 0.80, 0.14), period=8.0)
    cyan = kit.principled('rg_cyan', (0.12, 0.90, 1.0), rough=0.18, emit_color=(0.12, 0.94, 1.0), emit_strength=1.1)

    kit.cyl(23.5, 0.0, 4.5, dark, verts=8, bevel=0.8, name='oct_base')
    kit.cyl(20.5, 4.0, 9.5, hazard, verts=32, bevel=0.6, name='turret_ring')
    bpy.ops.mesh.primitive_torus_add(major_radius=19.2, minor_radius=1.5, location=(0, 0, 10.2),
                                     major_segments=64, minor_segments=14)
    bpy.context.object.data.materials.append(chrome)
    kit.cyl(16.0, 9.0, 14.0, steel, verts=32, bevel=0.7, name='hub')
    bpy.ops.mesh.primitive_torus_add(major_radius=10.5, minor_radius=1.2, location=(0, 0, 14.3),
                                     major_segments=48, minor_segments=12)
    bpy.context.object.data.materials.append(cyan)

    kit.shear_frame_and_render(sc, OUT, 'kaiju_railgun_base', px_per_pt=PX, pad=3.0)

    # Pass B: Twin electromagnetic accelerator barrels pointing +X (pivot at origin, box -20..56 x -18..18)
    sc = kit.reset_scene(SAMPLES)
    kit.setup_studio_lights(sc, world_strength=0.90)

    steel = kit.mat_brushed_steel('rgb_steel')
    dark = kit.mat_dark_steel('rgb_dark')
    chrome = kit.mat_chrome('rgb_chrome')
    copper = kit.principled('rgb_copper', (0.86, 0.52, 0.20), metal=0.95, rough=0.24, coat=0.35)
    plasma = kit.principled('rgb_plasma', (0.14, 0.96, 1.0), rough=0.14,
                            emit_color=(0.14, 0.96, 1.0), emit_strength=1.8)

    # Armored breech housing behind pivot
    kit.box('breech', -16.0, 8.0, -11.5, 11.5, 8.0, 21.0, dark, bevel=1.2)
    kit.box('breech_top', -13.0, 5.0, -8.0, 8.0, 20.0, 23.0, steel, bevel=0.8)

    # Twin parallel machined accelerator rails (+X)
    kit.box('rail_top', 4.0, 48.0, 3.2, 9.2, 11.0, 19.5, chrome, bevel=0.7)
    kit.box('rail_bot', 4.0, 48.0, -9.2, -3.2, 11.0, 19.5, chrome, bevel=0.7)

    # Glowing cyan plasma accelerator core between rails
    kit.box('plasma_slot', 6.0, 45.0, -2.6, 2.6, 12.5, 18.0, plasma)

    # Copper electromagnetic induction coil collars along barrel
    for cx in (14.0, 24.0, 34.0, 42.0):
        kit.box(f'coil_{cx}', cx - 2.2, cx + 2.2, -10.8, 10.8, 10.0, 20.6, copper, bevel=0.5)

    # Exact asymmetric camera box matching KaijuRailgun anchor (20/76, 0.5) — no shear because barrel rotates 360/sweep!
    kit.set_ortho_camera(sc, -20, -18, 56, 18, PX)
    kit.render_to(sc, OUT, 'kaiju_railgun_barrel.png')
    kit.render_normals(sc, OUT, 'kaiju_railgun_barrel')


# ------------------------------------------------------------------ 4. Recessed Subway Tunnel & Portal Grate
def render_subway():
    # Pass A: Deep subterranean subway tunnel diorama (for negative-height parallax cutout window)
    # World span: x in [36..316] (280 pt), y in [535..945] (410 pt), centered around (176, 740)
    sc = kit.reset_scene(SAMPLES)
    # Dark subterranean lighting (dim overhead + glowing cyan tunnel lamps)
    kit.setup_studio_lights(sc, center=(176, 740), world_strength=0.14, floor_tint=(0.01, 0.02, 0.04))

    ballast = kit.principled('sub_ballast', (0.04, 0.045, 0.06), rough=0.88)
    concrete = kit.principled('sub_conc', (0.14, 0.16, 0.20), rough=0.68)
    yellow_strip = kit.principled('sub_yel', (0.96, 0.78, 0.14), rough=0.35, coat=0.4)
    tie_wood = kit.principled('sub_tie', (0.14, 0.10, 0.07), rough=0.80)
    rail_steel = kit.mat_chrome('sub_rail')
    lamp_cyan = kit.principled('sub_lamp', (0.14, 0.96, 1.0), rough=0.15,
                               emit_color=(0.14, 0.96, 1.0), emit_strength=3.2)

    # Tunnel bed floor covering the entire cutout + parallax margin
    kit.box('tunnel_bed', 16, 336, 510, 970, -34.0, -28.0, ballast)

    # Curved subway track centerline matching KaijuTableLayout: subwayPortalPos (284, 912) -> ctrl (135, 740) -> railgunLoaderPos (56, 565)
    p0, ctrl, p1 = (284.0, 912.0), (135.0, 740.0), (56.0, 565.0)
    n = 44
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1.0 - t
        x = u * u * p0[0] + 2 * u * t * ctrl[0] + t * t * p1[0]
        y = u * u * p0[1] + 2 * u * t * ctrl[1] + t * t * p1[1]
        pts.append((x, y))

    left_rail, right_rail = [], []
    plat_in, plat_out = [], []
    for i in range(len(pts)):
        pa = pts[max(0, i - 1)]
        pb = pts[min(len(pts) - 1, i + 1)]
        dx, dy = pb[0] - pa[0], pb[1] - pa[1]
        ln = max(math.hypot(dx, dy), 0.001)
        nx, ny = -dy / ln, dx / ln
        cx, cy = pts[i]
        left_rail.append((cx + nx * 9.0, cy + ny * 9.0, -25.0))
        right_rail.append((cx - nx * 9.0, cy - ny * 9.0, -25.0))
        plat_in.append((cx + nx * 21.0, cy + ny * 21.0, -20.0))
        plat_out.append((cx - nx * 21.0, cy - ny * 21.0, -20.0))

        # Railroad ties every 2 steps
        if i % 2 == 0:
            t_pts = [
                (cx + nx * 15 - dx / ln * 2.5, cy + ny * 15 - dy / ln * 2.5),
                (cx - nx * 15 - dx / ln * 2.5, cy - ny * 15 - dy / ln * 2.5),
                (cx - nx * 15 + dx / ln * 2.5, cy - ny * 15 + dy / ln * 2.5),
                (cx + nx * 15 + dx / ln * 2.5, cy + ny * 15 + dy / ln * 2.5),
            ]
            kit.prism(f'tie_{i}', t_pts, -28.0, -26.2, tie_wood)

        # Glowing cyan subway work lights along tunnel wall every 6 steps
        if i % 6 == 3:
            kit.cyl(3.2, -22.0, -18.0, lamp_cyan, loc=(cx + nx * 24, cy + ny * 24), name=f'lamp_{i}')

    kit.tube_path('rail_l', left_rail, 1.8, rail_steel)
    kit.tube_path('rail_r', right_rail, 1.8, rail_steel)
    kit.tube_path('curb_l', plat_in, 4.5, concrete)
    kit.tube_path('curb_r', plat_out, 4.5, concrete)
    kit.tube_path('safety_l', [(x, y, z + 3.2) for (x, y, z) in plat_in], 1.2, yellow_strip)

    kit.set_ortho_camera(sc, 36, 535, 316, 945, TUNNEL_PX)
    kit.render_to(sc, OUT, 'kaiju_subway_tunnel.png')

    # Pass B: Subway Portal Grate (Closed & Open)
    for is_open in (False, True):
        sc = kit.reset_scene(SAMPLES)
        kit.setup_studio_lights(sc, world_strength=0.80)
        iron = kit.mat_dark_steel('gr_iron')
        chrome = kit.mat_chrome('gr_chrome')
        glow = kit.principled('gr_glow', (0.14, 0.96, 1.0), rough=0.18,
                              emit_color=(0.14, 0.96, 1.0), emit_strength=2.2)

        # Outer cast-iron manhole ring
        bpy.ops.mesh.primitive_torus_add(major_radius=17.5, minor_radius=2.6, location=(0, 0, 2.2),
                                         major_segments=64, minor_segments=16)
        bpy.context.object.data.materials.append(chrome if is_open else iron)
        if is_open:
            bpy.ops.mesh.primitive_torus_add(major_radius=14.8, minor_radius=1.3, location=(0, 0, 1.8),
                                             major_segments=48, minor_segments=12)
            bpy.context.object.data.materials.append(glow)
        else:
            kit.cyl(16.0, 0.0, 1.2, iron, name='grate_base')
            for gx in (-10.0, -5.0, 0.0, 5.0, 10.0):
                half_y = math.sqrt(max(1.0, 16.0 * 16.0 - gx * gx)) - 1.0
                kit.box(f'bar_{gx}', gx - 1.1, gx + 1.1, -half_y, half_y, 1.2, 3.2, iron, bevel=0.3)

        stem = 'kaiju_subway_grate_open' if is_open else 'kaiju_subway_grate_closed'
        kit.shear_frame_and_render(sc, OUT, stem, px_per_pt=PX, pad=2.5)


JOBS = [
    ('head', render_kaiju_head),
    ('tower_side_intact', lambda: render_tower('side', 'intact')),
    ('tower_side_damaged', lambda: render_tower('side', 'damaged')),
    ('tower_side_rubble', lambda: render_tower('side', 'rubble')),
    ('tower_center_intact', lambda: render_tower('center', 'intact')),
    ('tower_center_damaged', lambda: render_tower('center', 'damaged')),
    ('tower_center_rubble', lambda: render_tower('center', 'rubble')),
    ('railgun', render_railgun),
    ('subway', render_subway),
]

if __name__ == '__main__':
    for key, fn in JOBS:
        if not ONLY or ONLY in key:
            fn()
