"""Table 12 (Kaiju Protocol) Visual Overhaul: Renders the 600x1300 clearcoated Pacific Rim playfield + baked AO + normal map.

If `kaiju_playfield_art.jpg` (or `.png`) is placed in `tools/` or `<out_dir>`, it is UV-mapped across the
entire 600x1300 maple playfield deck under a satin-clearcoat Cycles shader with real AO, recessed insert
sockets, brushed-steel rails, exposed maple shooter lane, and metallic apron plates baked right on top.

Outputs:
  - kaiju_playfield.png   (1800 x 3900 @ 3 px/pt)
  - kaiju_playfield_n.png (1800 x 3900 tangent-space normal map with recessed insert bevels & rail grooves)

Usage:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python tools/kaiju_render_playfield.py -- GreyInvasionPinball/Kaiju 64
"""
import math
import os
import sys
import bpy
import bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kaiju_blender_kit as kit

argv = sys.argv[sys.argv.index('--') + 1:]
OUT = os.path.abspath(argv[0])
SAMPLES = int(argv[1]) if len(argv) > 1 else 64
PX = 3
os.makedirs(OUT, exist_ok=True)


def find_artwork():
    script_dir = os.path.dirname(os.path.abspath(__file__))
    candidates = [
        os.path.join(script_dir, 'kaiju_playfield_art.jpg'),
        os.path.join(script_dir, 'kaiju_playfield_art.png'),
        os.path.join(OUT, 'kaiju_playfield_art.jpg'),
        os.path.join(OUT, 'kaiju_playfield_art.png'),
    ]
    for p in candidates:
        if os.path.isfile(p):
            return p
    return None


def quad_curve(p0, c, p1, n=24):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append((
            u * u * p0[0] + 2 * u * t * c[0] + t * t * p1[0],
            u * u * p0[1] + 2 * u * t * c[1] + t * t * p1[1],
        ))
    return pts


def arch_offset(inset, right_half, x_min, x_max):
    mid = (300.0, 1270.0)
    if right_half:
        p0, c, p1 = mid, (589.0, 1270.0), (589.0, 1000.0)
    else:
        p0, c, p1 = (20.0, 1000.0), (20.0, 1270.0), mid
    pts = []
    for i in range(65):
        t = i / 64.0
        u = 1.0 - t
        px = u * u * p0[0] + 2 * u * t * c[0] + t * t * p1[0]
        py = u * u * p0[1] + 2 * u * t * c[1] + t * t * p1[1]
        dx = 2 * u * (c[0] - p0[0]) + 2 * t * (p1[0] - c[0])
        dy = 2 * u * (c[1] - p0[1]) + 2 * t * (p1[1] - c[1])
        ln = max(math.hypot(dx, dy), 0.001)
        qx, qy = px + dy / ln * inset, py - dx / ln * inset
        if x_min <= qx <= x_max:
            pts.append((qx, qy))
    return pts


def make_artwork_material(art_path):
    """Clearcoated printed playfield wood deck using the Pacific Rim illustration."""
    m = kit.principled('pf_artwork', (1.0, 1.0, 1.0), metal=0.0, rough=0.42,
                       coat=0.55, coat_rough=0.22, spec=0.42)
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']

    tex = nt.nodes.new('ShaderNodeTexImage')
    img = bpy.data.images.load(art_path)
    img.colorspace_settings.name = 'sRGB'
    tex.image = img
    tex.extension = 'EXTEND'

    # Slightly deepen contrast so real-time SpriteKit GI lights & glowing inserts pop over the art
    bc = nt.nodes.new('ShaderNodeBrightContrast')
    bc.inputs['Bright'].default_value = -0.04
    bc.inputs['Contrast'].default_value = 0.08

    nt.links.new(tex.outputs['Color'], bc.inputs['Color'])
    nt.links.new(bc.outputs['Color'], bsdf.inputs['Base Color'])
    return m


def make_uv_slab(name, x0, x1, y0, y1, z0, z1, mat):
    """Creates a playfield slab with exact [0..1] UVs mapped across (x0..x1, y0..y1) on the top face."""
    bm = bmesh.new()
    v0 = bm.verts.new((x0, y0, z0))
    v1 = bm.verts.new((x1, y0, z0))
    v2 = bm.verts.new((x1, y1, z0))
    v3 = bm.verts.new((x0, y1, z0))
    v4 = bm.verts.new((x0, y0, z1))
    v5 = bm.verts.new((x1, y0, z1))
    v6 = bm.verts.new((x1, y1, z1))
    v7 = bm.verts.new((x0, y1, z1))
    bm.faces.new((v3, v2, v1, v0))
    top = bm.faces.new((v4, v5, v6, v7))
    bm.faces.new((v0, v1, v5, v4))
    bm.faces.new((v1, v2, v6, v5))
    bm.faces.new((v2, v3, v7, v6))
    bm.faces.new((v3, v0, v4, v7))
    uv_layer = bm.loops.layers.uv.new('UVMap')
    for loop in top.loops:
        vx, vy = loop.vert.co.x, loop.vert.co.y
        loop[uv_layer].uv = ((vx - x0) / (x1 - x0), (vy - y0) / (y1 - y0))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def build_playfield():
    sc = kit.reset_scene(SAMPLES)
    art_path = find_artwork()
    print(f'playfield artwork: {art_path or "NONE (fallback tarmac)"}')

    # Balanced overhead arcade lighting — eliminate harsh white hotspot so playfield art stays rich & saturated
    kit.setup_studio_lights(sc, center=(300, 650), world_strength=0.45)
    for o in list(sc.objects):
        if o.type == 'LIGHT' and o.name == 'key':
            o.data.energy = 2.1
            o.rotation_euler = (math.radians(-42), math.radians(-28), 0)
        elif o.type == 'LIGHT' and o.name == 'fill':
            o.data.energy = 0.65
        elif o.type == 'MESH' and o.data.materials and o.data.materials[0].name.startswith('softbox_'):
            # Keep softboxes as subtle edge sheen only — never a blown-out white blob on the floor
            em = o.data.materials[0].node_tree.nodes.get('Emission')
            if em:
                em.inputs['Strength'].default_value *= 0.28

    tarmac = kit.principled('pf_tarmac', (0.024, 0.036, 0.068), rough=0.38, coat=0.60, coat_rough=0.20)
    deck_mat = make_artwork_material(art_path) if art_path else tarmac
    shooter_wood = kit.principled('pf_wood', (0.28, 0.19, 0.11), rough=0.32, coat=0.72, coat_rough=0.16)
    apron_metal = kit.mat_dark_steel('pf_apron')
    steel = kit.mat_brushed_steel('pf_steel')
    chrome = kit.mat_chrome('pf_chrome')
    bezel = kit.principled('pf_bezel', (0.02, 0.025, 0.04), rough=0.32, coat=0.65, coat_rough=0.14)
    cyan_ring = kit.principled('pf_cyan', (0.08, 0.72, 0.90), rough=0.20, coat=0.85,
                               emit_color=(0.10, 0.88, 1.0), emit_strength=0.35)

    # 1. Main clearcoated playfield slab (z = -6..0) with Pacific Rim artwork UV-mapped edge-to-edge
    make_uv_slab('playfield_slab', 0, 600, 0, 1300, -6.0, 0.0, deck_mat)

    # 2. Exposed clearcoated dark maple shooter lane track (x = 548..589)
    kit.box('shooter_track', 548, 589, 40, 1020, 0.0, 0.45, shooter_wood)

    # 3. Recessed bevel sockets for major shot inserts & boss badges (catches real-time SKLightNode normals!)
    insert_spots = [
        (46, 780, 16), (138, 695, 16), (284, 745, 18),
        (430, 695, 16), (522, 710, 16), (96, 565, 15),
        (196, 342, 20), (284, 342, 20), (372, 342, 20),
        (47, 300, 11), (284, 912, 20),
    ]
    for i, (ix, iy, ir) in enumerate(insert_spots):
        bpy.ops.mesh.primitive_torus_add(
            major_radius=ir, minor_radius=2.0, location=(ix, iy, 0.45),
            major_segments=40, minor_segments=10,
        )
        o = bpy.context.object
        o.name = f'insert_bezel_{i}'
        o.scale = (1.0, 1.0, 0.48)
        o.data.materials.append(bezel)

    # 4. Lower metallic apron plates (left & right of center drain) + brushed chrome trim
    left_apron = [(0, 0), (250, 0), (250, 105), (20, 185), (0, 185)]
    right_apron = [(318, 0), (548, 0), (548, 185), (318, 105)]
    kit.prism('apron_left', left_apron, 0.0, 6.0, apron_metal, bevel=1.2)
    kit.prism('apron_right', right_apron, 0.0, 6.0, apron_metal, bevel=1.2)
    kit.tube_path('apron_trim_l', [(20, 185, 6.5), (250, 105, 6.5)], 2.2, chrome)
    kit.tube_path('apron_trim_r', [(548, 185, 6.5), (318, 105, 6.5)], 2.2, chrome)

    # 5. Brushed stainless steel outer cabinet wall, arch, shooter divider, orbit rails & inlane/outlane guides
    arch_l = quad_curve((20, 1000), (20, 1270), (300, 1270), 20)
    arch_r = quad_curve((300, 1270), (589, 1270), (589, 1000), 20)
    outer_pts = [(20, 185)] + arch_l + arch_r[1:] + [(589, 40)]
    kit.tube_path('outer_rail', [(x, y, 10.0) for x, y in outer_pts], 3.2, steel)
    kit.tube_path('shooter_wall', [(548, 40, 10.0), (548, 955, 10.0)], 2.8, steel)

    # Left & right orbit inner brushed-steel guide rails
    left_orb = [(96, 830), (72, 875)] + arch_offset(52, False, 0, 164)
    right_orb = [(466, 705), (496, 745)] + list(reversed(arch_offset(93, True, 406, 600)))
    kit.tube_path('left_orbit_rail', [(x, y, 9.0) for x, y in left_orb], 2.5, steel)
    kit.tube_path('right_orbit_rail', [(x, y, 9.0) for x, y in right_orb], 2.5, steel)

    # Inlane / outlane chrome wire guides + outlane posts
    for guide_name, pts in [
        ('left_lane', [(74, 405), (74, 315), (179 + 13 * math.sin(math.pi / 6), 220 + 13 * math.cos(math.pi / 6))]),
        ('right_lane', [(494, 405), (494, 315), (568 - (179 + 13 * math.sin(math.pi / 6)), 220 + 13 * math.cos(math.pi / 6))]),
        ('left_outlane', [(74, 315), (74, 215)]),
        ('right_outlane', [(494, 315), (494, 215)]),
        ('left_out_post', [(74, 405), (64, 417)]),
        ('right_out_post', [(494, 405), (504, 417)]),
    ]:
        kit.tube_path(guide_name, [(x, y, 8.0) for x, y in pts], 2.4, chrome)

    # Armored dark-steel housings behind Railgun & Power Grid (replaces white wireframe polygons!)
    kit.prism('railgun_housing', [(20, 504), (48, 538), (52, 598), (20, 636)], 0.0, 9.0, apron_metal, bevel=1.0)
    kit.prism('grid_housing', [(528, 524), (506, 620), (548, 656), (548, 524)], 0.0, 9.0, apron_metal, bevel=1.0)
    kit.tube_path('railgun_trim', [(20, 504, 9.2), (48, 538, 9.2), (52, 598, 9.2), (20, 636, 9.2)], 1.6, cyan_ring)

    # 6. Soft AO occluders (invisible to camera AND glossy reflections so they only cast gentle contact shadows)
    occluders = []
    for bx, by in [(184, 1082), (384, 1082), (284, 1108)]:
        occluders.append(kit.cyl(20, 2.5, 22.0, bezel, loc=(bx, by), name='ao_bumper'))
    for tx, ty, tw, th in [(186, 855, 34, 24), (284, 815, 50, 26), (382, 855, 34, 24)]:
        occluders.append(kit.box('ao_tower', tx - tw / 2, tx + tw / 2, ty - th / 2, ty + th / 2, 2.5, 34.0, bezel))
    occluders.append(kit.cyl(26, 2.5, 36.0, bezel, loc=(284, 1005), name='ao_kaiju'))
    for o in occluders:
        o.visible_camera = False
        o.visible_glossy = False

    # Render albedo + normal map (straight down 0..600 x 0..1300)
    kit.set_ortho_camera(sc, 0, 0, 600, 1300, PX)
    kit.render_to(sc, OUT, 'kaiju_playfield.png')
    kit.render_normals(sc, OUT, 'kaiju_playfield')


if __name__ == '__main__':
    build_playfield()
