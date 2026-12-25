"""blender -b -P ws_render.py -- <print dir> <fonts dir> <out dir> <canvas height> <samples> <what: look|...>"""
import sys
if '--' not in sys.argv: sys.argv.insert(1, '--')
import bpy, os, math, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ws_table as T, ws_layout as L
from mathutils import Matrix
a = sys.argv[sys.argv.index('--') + 1:]; ART, FONTS, OUT, PH, SPP, WHAT = a[0], a[1], a[2], int(a[3]), int(a[4]), a[5]
os.makedirs(OUT, exist_ok=True); T.CAPS = os.path.join(FONTS, 'LeagueGothic.ttf'); sc = T.sc; S = T.S
def setup():
    sc.render.engine = 'CYCLES'; cy = sc.cycles; cy.samples = SPP; cy.use_denoising = True; cy.max_bounces = 8; cy.diffuse_bounces = 3; cy.glossy_bounces = 5; cy.transparent_max_bounces = 24; cy.sample_clamp_indirect = 6; cy.sample_clamp_direct = 60; cy.caustics_reflective = False; cy.caustics_refractive = False
    if sys.platform == 'darwin':
      p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
      for d in p.devices: d.use = d.type != 'CPU'
      cy.device = 'GPU'
    cam = bpy.data.cameras.new('c'); o = bpy.data.objects.new('c', cam); sc.collection.objects.link(o); sc.camera = o; cam.sensor_fit = 'VERTICAL'; cam.angle_y = L.FOVY; cam.clip_end = 200; cam.clip_start = .5
    o.location = [q * S for q in L.CAM]; o.rotation_euler = (L.TILT, 0, 0)
    sc.render.resolution_y = PH; sc.render.resolution_x = round(PH * L.ASPECT); sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = 'Standard'

def layer(groups):
    """One pass per light group, each denoised on its own, into one multilayer EXR."""
    vl = sc.view_layers[0]
    for g in list(vl.lightgroups): vl.lightgroups.remove(g)
    for g in groups: vl.lightgroups.add(name=g)
    vl.use_pass_z = True; vl.cycles.denoising_store_passes = True; vl.pass_alpha_threshold = 0.
    sc.cycles.use_denoising = True
    t = bpy.data.node_groups.new('comp', 'CompositorNodeTree'); sc.compositing_node_group = t; n = t.nodes; rl = n.new('CompositorNodeRLayers')
    fo = n.new('CompositorNodeOutputFile'); fo.format.media_type = 'MULTI_LAYER_IMAGE'; fo.format.file_format = 'OPEN_EXR_MULTILAYER'; fo.format.color_depth = '16'; fo.format.exr_codec = 'ZIP'
    for i in list(fo.file_output_items): fo.file_output_items.remove(i)
    for g in groups:
        d = n.new('CompositorNodeDenoise'); t.links.new(rl.outputs['Combined_' + g], d.inputs['Image']); t.links.new(rl.outputs['Denoising Albedo'], d.inputs['Albedo']); t.links.new(rl.outputs['Denoising Normal'], d.inputs['Normal'])
        fo.file_output_items.new('RGBA', g); t.links.new(d.outputs[0], fo.inputs[g])
    for nm, src in (('alpha', 'Alpha'), ('depth', 'Depth')): fo.file_output_items.new('FLOAT', nm); t.links.new(rl.outputs[src], fo.inputs[nm])
    sc.render.use_compositing = True; sc.render.compositor_device = 'CPU'
    return fo
def shoot(fo, name, border=None):
    fo.directory = OUT; fo.file_name = name; t = time.time()
    sc.render.use_border = border is not None; sc.render.use_crop_to_border = border is not None
    if border: sc.render.border_min_x, sc.render.border_max_x, sc.render.border_min_y, sc.render.border_max_y = border
    bpy.ops.render.render(write_still=False); print('RENDERED', name, round(time.time() - t, 1), flush=True)
if WHAT == 'layers':
    T.build(ART); setup(); fo = layer(T.GROUPS)
    over = set(T.COL['over'].objects); rest = [o for o in bpy.data.objects if o not in over and o.type != 'CAMERA']
    for o in over: o.visible_camera = False
    shoot(fo, 'A')
    for o in over: o.visible_camera = True
    for o in rest:
        if o.type != 'LIGHT': o.is_holdout = True
    sc.render.film_transparent = True; sc.cycles.film_transparent_glass = False
    shoot(fo, 'B')

if WHAT == 'moves':                                             # the parts that move, each in its other positions: moves <k from> <k to>
    k = int(a[6]); T.build(ART, dict(left=k / 7, right=k / 7, plunger=min(k, 4) / 4, spin=k * math.pi / 8, ring=1., sling=1.)); setup(); fo = layer([g for g in T.GROUPS if g != 'disp'])
    for o in T.COL['over'].objects: o.visible_camera = False
    W, H = sc.render.resolution_x, PH
    for r, ((u0, v0, u1, v1), n) in L.REGIONS.items():
        if k > n: continue
        x0, y0, x1, y1 = max(0, int(W / 2 + u0 * H)), max(0, int(v0 * H)), min(W, int(W / 2 + u1 * H) + 1), min(H, int(v1 * H) + 1)
        shoot(fo, f'{r}_{k}', ((x0 + .01) / W, (x1 + .01) / W, 1 - (y1 - .01) / H, 1 - (y0 - .01) / H))
