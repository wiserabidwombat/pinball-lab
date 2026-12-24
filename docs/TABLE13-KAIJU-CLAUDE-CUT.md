# Table 13 — Kaiju Protocol: Claude Cut (plan + handoff)

Aaron (2026-12-10): "We make this a second kaiju table … the original Gemini made version vs yours. To show how much
more you've learned. We would call this out in table notes." → option 1: a fresh build from the same design brief
(`docs/kaiju-protocol-design.md`), not a clone. Plus: "more graphics improvements. Lighting, reflections, etc. as real
as we can make it."

## The comparison
- **Table 12 (Gemini) is frozen** at commit d2d86e4 ("T12 M5 v3"). Nobody edits it from here on, so the "before" stays honest.
- **Same brief, same world:** 600 × 1300, real-scale physics (ball 30 pt, gravity −6.0, CHOMP!'s VPX coil flippers),
  3 balls, the brief's toys (skyline, railgun, jaw, subway, hex-shield, power grid) and its skill targets table.
- **Same labs measure both**, and the story page shows them side by side:
  - Shot Lab: stuck drops; how evenly shots spread across the fan (each major shot makeable on purpose from its flipper).
  - Play Lab (4 skills, enough games to beat noise): time per ball, drains /min, how often each skill reaches the primary
    hook, a boss, the mini-wizard and the wizard against the brief's targets.
  - Rules Lab + rulesheet coverage; frame-rate low in the biggest multiball.
- Notes stay factual: "built from the same brief; here is what the labs measured".

## Identity
- Prefix `Kc` (types `Kc…`, images `kc_…`, sounds `kc_sfx_…`), code in `GreyInvasionPinball/KaijuCut/`, art in
  `Assets.xcassets/KcArt`, sounds in `KcSounds/`. Build tags `T13 M<n> v<round>`. LabHome card "Kaiju Protocol: Claude Cut".
- Original theme and art: a harbour city at night defended against giant monsters, with our own monster and defence designs.
  No look-alike of an existing film's robot or monster, and no borrowed franchise terms (Jaeger, Breach, Drift).
  The brief's boss names stay (Tidebreaker, Voltjaw, Apex Rex).

## What changes from Table 12, and why
| Table 12 finding | Claude Cut |
| :--- | :--- |
| The boss takes hits while the buildings stand (Aaron: "weird") | The skyline shields the boss: it can only be hurt through a lane a fallen tower opened |
| Towers 38 × 28 pt (about one ball) in a row across the shot line | One real centrepiece toy behind the centre shot, towers 2–3 balls wide, sized from the art |
| Reactor Magnet in the middle of the lower table | Lower table kept open: between the sling tops and the shot line only side-wall parts and inserts |
| No shot lamps; "feels empty" | Arrow inserts at every shot, story lamps (tower HP, boss HP, locks) from the lights milestone |
| The Kaiju head lit in every mode; robots aim there ~130 of 180 times | Each boss has its own shots and its own twist; the head is the finisher, not the answer to everything |
| City Saved in 5 of 8 robot games, wizard ~20 s, no Protocol 2 | All 3 bosses light the wizard; Protocol 2 raises HP and awards; tuned to the brief's skill targets |
| Centre spire window 0.22–0.46 s; side shots 1–7 trials | Shot fan 10–15° apart along the shot line, each shot from the opposite flipper, checked in the layout render and the Shot Lab |

## Graphics: as real as we can make it
Proven on earlier tables (use from the start):
- Blender Cycles table bake with the oblique lean (K 0.404), lower + upper halves at 3 px/pt (Cthulhu).
- Part sprites rendered alone in the table's light with baked shadows, 6 px/pt (Cthulhu).
- Mirror-chrome ball rendered over the table's own floor, counter-rotated so reflections stay put (Grand Tour).
- Normal-mapped sprites lit live by SKLightNodes that flash on hits (Grand Tour), parallax (Grand Tour).
- Rendered ramps with height-lifted balls (Cthulhu, Lamplight); moderate emission on lit parts.

### The pipeline: who does what
- **Blender Cycles (offline, cloud shell):** every picture plus the data passes that drive the live effects.
- **SpriteKit:** physics, camera, sprites, z-order, SKLightNode lighting of normal-mapped parts.
- **Metal (SKShader fragment shaders):** small per-pixel effects on top. Devices already draw through SKRenderer (Metal).
- Not planned: SceneKit / RealityKit / a custom 3D renderer (would mean rebuilding physics, camera and the labs).
- Hard rules: no SKEffectNode or other offscreen passes (they broke under SKRenderer and hurt frame pacing at 120 Hz);
  every new effect gets its own round with the frame-rate low read on the phone in the busiest multiball.

### Data passes from Blender (alongside each colour PNG)
- **Normal map** (`_n.png`) for every part sprite, rendered from the same sheared (oblique, K 0.404) model and camera as
  the colour image, in SpriteKit's normal convention, so SKLightNode highlights land where the lean shows the surface.
  Grand Tour proved the SpriteKit side (TourLighting).
- **Packed mask texture for the playfield** (`kc_masks.png`, one lookup drives several effects):
  R = clear-coat gloss (bright on clear-coated paint and Mylar, dark on ink, wood grain, posts and holes),
  G = ambient occlusion, B = wipe / reveal progress map (only if a mode uses a reveal).
  Keep data in RGB only with alpha 1: SpriteKit textures are premultiplied, so data in alpha corrupts RGB (Monsoon's
  region map stored indices at 0/255 for the same reason, so colour management can't shift them).
- **Height**: ramp heights already come from the layout's height profile (`KcRamp.height(at:)`), so no depth pass is
  needed for reflections; a Mist/Z pass only if parallax needs it.

### Effects, each tried as its own measured round
1. **Chrome ball that reacts to the table** (SKShader on the ball sprite):
   - Start from the Cycles mirror ball over the table's own floor (Grand Tour), counter-rotated so reflections stay put.
   - In the shader, rebuild the sphere's normal from the sprite's UV: `n.xy = uv * 2 − 1`, `n.z = sqrt(1 − dot(n.xy, n.xy))`.
   - Per-ball values through **SKAttribute** (`a_light_color` vec4, `a_light_dir` vec2), one shared SKShader, so balls
     still batch; the scene sets them each frame from the nearest lit flasher or insert.
   - Schlick Fresnel rim from that light: tint the rim with its colour (screen blend), keep the dark core.
2. **The ball's reflection in the clear coat** (a second sprite per ball):
   - The ball image mirrored, pre-blurred and slightly tinted, additive at alpha ~0.15–0.25, above the floor art and
     below posts, plastics and ramps.
   - Placed by the lean: the ball's centre (height r) draws r × K up the table, so its mirror image (height −r) sits
     r × K down from the floor contact point.
   - SKShader samples the gloss mask (R) at the ball's world position (passed as an attribute): it shows on clear coat
     and fades on ink, wood and posts.
   - Alpha and sharpness fall with the ball's height on a ramp; gone once it's on a wire.
3. **Inserts that glow and bloom:**
   - Two renders per insert: the crisp cap, and a halo rendered with the compositor's Glare (Fog Glow) on a transparent
     film, cropped tight. Plus an "all lamps on" playfield bake for the light each insert throws on the paint around it.
   - One shared SKShader with an intensity attribute (0…1.5): above 1, mix the centre toward white
     (`mix(color, 1, overdrive)`) and widen the halo, like a bright LED; ease intensity a little, like a bulb's warm-up.
4. **Flashers that light the table:** rendered domes; each has a Cycles-baked light pool (the light it throws on the
   playfield, rails, toys and bumper skirts) added with `.add` when it fires, plus an SKLightNode so the normal-mapped
   parts and the ball's rim pick it up.
5. **GI moods:** baked GI variants (normal, red alert, blackout) cross-faded by the modes.
6. **Clear plastic ramps and plastics** with tinted refraction, bright rolled edges, balls visible through them.
7. **Toys with rendered stages:** towers intact / cracked / rubble with dust and debris; the boss animated from rendered frames.
8. **Reveals and wipes (only if a mode wants one, e.g. scorch marks or a flood):** the B channel holds a progress map;
   the overlay's SKShader shows `smoothstep(p − 0.05, p + 0.05, mask.b)` for a soft, clean moving edge at no CPU cost.
9. **Glow without SKEffectNode:** pre-blurred glow sprites for bloom; a light vignette at the cabinet edges.

Cost rules: keep shaders on small sprites (ball, reflection, inserts, flasher pools), never one per-pixel shader over the
whole table every frame; share one SKShader per effect and vary it per node with SKAttribute.

### The realism path, round by round (added at M2 v2; one effect per round, each with a frame-rate low read on the phone)
Aaron (2026-12-12): "the most realistic table with the most advanced graphics we've done yet."
1. M2 v1 ✓ lower table bake + chrome ball. M2 v2 ✓ rendered flippers + plunger (with normal maps).
2. M2 v3: **chrome ball rim light** (effect 1): one shared SKShader, Fresnel rim tinted by the nearest light (SKAttribute).
3. M2 v4: **the ball's reflection in the clear coat** (effect 2) + the gloss/AO mask bake (kc_masks.png, data in RGB only).
4. M2 v5: **live light on the parts**: an SKLightNode rig in the table's colours lighting the normal-mapped flippers,
   plunger and posts (the _n maps from M2 v2), so a flash reads on the hardware.
5. M2 v6: **inserts that glow and bloom** (effect 3): crisp cap + pre-blurred halo, overdrive toward white.
6. M2 v7: **flashers that light the table** (effect 4): baked light pools added on fire + the SKLightNode.
7. M2 v8: **GI moods** (effect 5): normal / red alert / blackout bakes cross-faded by the modes.
8. Later, in the art rounds once the upper table and toys exist (M9): **clear plastics and ramps** with tinted
   refraction (6), **toys with rendered damage stages** (7), **wipes and reveals** from the mask's B channel (8),
   **glow and vignette** without SKEffectNode (9).

## Milestones (the proven order)
1. **M1** Lab card + grey box, CHOMP!'s proven real-scale lower table copied under `Kc`.
2. **M2** Look development on the lower table: the table bake, the ball, then effects 1–5 above, one per round.
3. **M3** Upper table layout: Python layout with gap checks and the shot fan render, approved by Aaron before any Swift.
4. **M4** Toys: skyline shield, railgun, jaw, subway, hex-shield, power grid.
5. **M5** Shot Lab + Play Lab host.
6. **M6** Lights: shot arrows, story lamps, flashers, attract.
7. **M7** Rules core with the Rules Lab: the shield rule, three bosses with their own twists, Evacuation multiball.
8. **M8** Rules depth: Mecha multiball, Omega Protocol, Protocol 2, bonus; balance Play Lab against the brief's targets.
9. **M9** Art rounds (~5), including effects 6–9.
10. **M10** Juice (~3): effects, sounds, haptics.
11. **M11** Polish: How to Play with a picture for every goal, card picture, story page with the side-by-side comparison, frame-rate check.

## Log
### M0 (2026-12-10) — plan; Table 12 frozen
- Committed the Gemini table as-is: **d2d86e4** (Kaiju/, design doc, rulesheet, render tools, lab reference, its
  LabHome / LabStory / lab_health entries). Left out: PlayLab.swift (the Play Lab agent's feed-sight change),
  docs/rules/README.md (mixed rows), .gitignore, xcuserdata / xcshareddata, the five .jpeg files in the repo root.
- Aaron's T12 playtest notes (design input for T13): "the table feels a bit empty"; "It's weird hitting the boss while
  the buildings are up"; "Graphics feel kind of meh although better than where it started."
- This chat can read the claude.ai Project but not write to it, so this plan + handoff lives at
  `docs/TABLE13-KAIJU-CLAUDE-CUT.md` on the Mac; copy it into the Project as `gi-starter/TABLE13-KAIJU-CC.md` when convenient.
- Next: M1 (Lab card + grey box lower table).
- Aaron (09:27) added a graphics pipeline note (Blender data passes, SKAttribute + Fresnel chrome ball, clear-coat
  reflection sprite with a gloss mask, insert bloom with overdrive, smoothstep wipes, RGBA mask packing) → folded into
  "Graphics" above, with three adjustments: data kept out of alpha (premultiplied textures), the reflection placed by
  the lean (r × K below the contact point), ramp height taken from the layout's profile instead of a depth pass.

### M1 v1 (tag "T13 M1 v1") — Lab card + the grey box's floor; Simulator build OK, uncommitted
- Aaron (09:29): "Go!"
- **Geometry** (`tools/kc_layout.py` → `tools/kc_gen_swift_layout.py` → `KaijuCut/KcLayout.swift`, generated): the
  Naturalist's lower kit (Neon's cell kit: angled inlane feeds, straight guide + sharp corner + 20° slant, guide end
  at 105° round the pivot) re-centred on x 284 in Table 12's 600 × 1300 world: walls x 20 / 548, shooter lane
  x 548–593 (45), arch 1090–1270, pivots (185, 200) / (383, 200), 90 pt chute, Neon's deep knee on BOTH sides
  (the Naturalist's left one had become its Reed Bed). Upper table empty (M3).
- **Gap check** (`python3 tools/kc_checks.py out.png`): 0 wedges; outlanes 50, inlanes 50, shooter lane 45,
  flipper tips 47.4 at rest, knee → outlane post 47.5, closest pair 46.4 (slope / pivot, the kit's own).
- **Swift** (`GreyInvasionPinball/KaijuCut/`, 11 files): the Naturalist's Ball, Camera, Flipper, GameState,
  PhysicsCategory, Slingshot, Ramp, TableLayout, TableView under `Kc`; KcTableScene = the Naturalist's scene
  stripped to the cabinet (no scoops, rides, bumpers, spinner, drawn station / deck); build tag shows
  fps · low · worst, ball speed and sling kicks. Menu: "KAIJU PROTOCOL / CLAUDE CUT · TABLE 13", amber accent.
  Sounds: the shared MonSoundPlayer until the table's own set (M10).
- **LabHome / LabStory** (shared files, patched in place by `build/kc_m1v1/kc_m1v1_patch.py`, every anchor asserted;
  backups ~/bak_t13m1v1 in the device VM): `LabTable.kaijuCut` = 13, title, built line, blurb, firsts, amber,
  launch arg `kaijucut`, KcTableView; story stats / new / lessons for M1.
- **Build:** `xcodebuild … -derivedDataPath build/playlab-kc` BUILD SUCCEEDED, no warnings in KaijuCut/. Own Simulator
  "iPhone 17 Pro Max · kaijucut" (udid in build/kc_m1v1/udid); menu screenshot build/kc_m1v1/menu.png.
- **To check (⌘R "T13 M1 v1"):** Tables → Kaiju Protocol: Claude Cut → Play. Plunges go round the arch; flippers,
  slings and the angled inlane feeds feel like the Naturalist's (a held flipper traps inlane feeds); both outlanes
  and the knees; nudge / tilt; three balls → game over.
- Next: M2 look development on the lower table (Blender bake of the floor + chrome ball first).

### M1 v1 committed (2026-12-10 15:01) — 7c308ed
- Aaron: "Good start. Next." → **7c308ed** (KaijuCut/, tools/kc_layout.py / kc_checks.py / kc_gen_swift_layout.py,
  this doc, LabHome / LabStory's table-13 lines). Not pushed — Aaron pushes.

### M2 v1 (tag "T13 M2 v1") — look development: the lower table baked in Blender + the chrome ball; uncommitted
- **Floor painting** (`tools/kc_floor_lower.py out.png Orbitron.ttf`, 3 px/pt over world (−40, −75)–(640, 800)):
  a harbour city at night from above. The bay under the flippers, slings and inlanes (shore ~y 452 with a lit seawall,
  piers down both outlanes), the city grid above at 12° (roofs with parapets, rooftop lights, aircraft-warning reds,
  sodium street lights every 11 pt, traffic streaks on the avenues, dark parks), city lights' reflections streaking the
  water, and a monster's dark shape under the bay with seven glowing cyan back plates breaking the surface (original
  design). Black-enamel aprons: "KAIJU PROTOCOL" (amber), "CLAUDE CUT / TABLE 13 - CITY DEFENSE". Shooter lane plain.
- **Bake** (`tools/kc_bake_lower.py -- floor.png out.png 1.0 48`, bpy 5.3.1 Cycles CPU, ~4 min on the 2-CPU shell):
  Grand Tour's tour_bake_lower.py materials and helpers on our geometry (kc_layout.py): clear-coated floor, black
  metal-flake cabinet with chrome rails, gunmetal side walls + both knees with chrome caps, the shooter lane's walls,
  chrome wire lane guides (angled feeds) and post rails, rubber-ringed chrome posts, sling bands under smoked-amber
  plastics with chrome screws, aprons with chrome lips. Moonlit cool key from the upper left, a warm sodium fill from
  the right. Found on the way: in bpy 5.3 a Principled BSDF's Alpha rendered opaque here, so `principled(alpha < 1)`
  now mixes a Transparent BSDF explicitly; a miter limit stops the sling plastic spiking past its top post.
  Game copy: the top 40 pt fade to transparent into the grey upper table (M3).
- **Ball** (`tools/kc_bake_ball.py`): Grand Tour's proven dark chrome ball (CC2-style), 192 px.
- **Swift:** KcTableScene `addLowerArt()` (kc_lower at z −19.4, preloaded), slings `artBaked` (kick flash only),
  posts under the art drawn clear (physics only); KcBall uses kc_ball when present. Tag "T13 M2 v1".
- Pixels checked on the Mac after transfer (PNG bytes re-encode; decoded sums match). Simulator build OK, no warnings
  in KaijuCut/; screenshot build/kc_m2v1/menu.png. Backups ~/bak_t13m2v1.
- **To check (⌘R "T13 M2 v1"):** the look of the lower table on the phone (brightness, readability of the ball on
  the dark water and city, the rails and posts against the art), and fps · low in the debug tag (one 2040 × 2625
  texture added). The flippers are still grey-box (rendered flippers next).
- Next options: rendered flippers + plunger; then the plan's effects 1–5 one per round (ball rim tint shader,
  clear-coat reflection, insert bloom, flasher light pools, GI moods).

### M2 v2 (tag "T13 M2 v2") — rendered flippers and plunger; committed 2026-12-24 on Aaron's OK ("Kaiju looks good")
- Aaron (2026-12-12): "Let's do that. … I want this to be the most realistic table with the most advanced graphics
  we've done yet." → the realism path above.
- **Render** (`tools/kc_render_parts.py`, Blender 5.3.1 on the Mac: `/Applications/Blender.app/Contents/MacOS/Blender -b
  -P tools/kc_render_parts.py -- floor.png out_dir 128`, ~1 min on 12 CPUs; then `python3 tools/kc_parts_feather.py
  out_dir`). The lower bake's light exactly (cool moonlit key from the upper left, warm sodium fill from the right, the
  same soft boxes and world); the chrome reflects the table's own floor painting (an unseen plane under the parts);
  each part's soft shadow baked in through a shadow catcher; the feather step fades the last 3 pt of every sprite so a
  shadow never ends in a hard line. A normal map (`_n`, linear, n/2 + 1/2, Grand Tour's method) for every sprite.
- **Flippers** (`kc_flipper_left/right`, 6 px/pt, box `KcTableLayout.flipperArtBox` x −22…102, y −24…20 round the
  pivot, mirrored for the right): ivory clear-coated bat with a raised spine, a tall amber rubber band whose outer edge
  is the physics outline (pivot r 12, tip r 6, 80 long), chrome pivot cap with a hex nut. Straight down, no lean: they
  rotate, so a baked lean would swing round with them (as on Grand Tour).
- **Plunger**, in the table's lean (K 0.404), boxes relative to the block's rest centre (570.5, 95): black rubber tip
  with a chrome ferrule and collar (`kc_plunger_tip`) and the polished rod (`kc_plunger_rod`) ride on the physics block;
  the chrome shooter housing on the lane plate (`kc_plunger_housing`) and the spring stay put; the spring has 7 frames
  (`kc_plunger_spring_0…6`, pull 0, 10 … 60 pt), so it visibly compresses as you pull.
- **Swift** (Kc files only): KcFlipper draws the render in flipperArtBox (scaled per flipper length / pivot radius);
  KcTableScene `addPlungerArt(on:)` (block drawn clear; rod z 0.1 < spring 0.2 < tip 0.3 < housing 0.4) and
  `updatePlungerSpring()` in didFinishUpdate (frame from the block's position, so the release snap-back shows too).
  KcTableView: DEBUG-only `-kcAutoPlay` starts a game a second after the table opens (Simulator look checks).
  Physics shapes unchanged. Tag "T13 M2 v2". The _n maps are in the bundle but unused until the live-light round.
- **Build:** Simulator BUILD SUCCEEDED, no errors or warnings in KaijuCut/. Screenshot `build/kc_m2v2/sim2.png`
  (`-playlab kaijucut -kcAutoPlay`): flippers and plunger show; 60 fps · low 58 (the Simulator's 60 Hz). Preview
  composite over the bake at rest and full pull: `build/kc_m2v2/preview_m2v2.png`. Backups `build/kc_m2v2/bak/`.
- **To check (⌘R "T13 M2 v2"):** the flippers' look as they swing (ivory, amber rubber, chrome cap; the shadow turns
  with them); pull the plunger slowly: the tip and rod slide down and the spring compresses in steps, then snaps back on
  release; the housing at the bottom of the lane (Top-Down camera shows it all); fps · low on the 120 Hz phone.
