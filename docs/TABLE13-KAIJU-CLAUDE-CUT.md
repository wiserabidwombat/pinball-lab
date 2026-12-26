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
2. M2 v3 (written 2026-12-25, waiting on Aaron's ⌘R): **one lighting change** that folds the old v3–v5 together
   (Aaron 12-25: wrap Table 13 up): the ray-traced chrome ball (Window Seat's method, as an SKShader), its rim tinted
   by the live lights, its reflection in the clear coat, and an SKLightNode rig lighting the normal-mapped parts.
3. Next: **glowing inserts** (crisp cap + pre-blurred halo, overdrive toward white) → **flashers that light the table**
   (baked light pools added on fire + an SKLightNode in the rig) → **lighting moods** (normal / red alert / blackout
   bakes cross-faded by the modes; the gloss/AO mask bake kc_masks.png goes in with these if the clear coat needs it).
4. Then **M3**: a drawing of the upper-table layout (Python, gap checks, shot fan) for Aaron to approve **before any code**.
5. Later, in the art rounds once the upper table and toys exist (M9): **clear plastics and ramps** with tinted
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

### M2 v3 (tag "T13 M2 v3") — live lighting and a ray-traced chrome ball; uncommitted, waiting on Aaron's ⌘R
- **Window Seat studied (read only, nothing edited).** Table 16 has its own Metal renderer (WsRenderer +
  WsShaders.metal, no SpriteKit): the whole machine path traced in Blender once per lamp, a frame = the sum of those
  pictures times each lamp's colour now, and the ball ray traced into the result (reflect the eye ray off the sphere;
  down-going rays read the rendered table where they land, with a contact self-shadow; up-going rays see the room's
  soft panels; Fresnel toward white at the edge). **Decision:** Table 13 stays on SpriteKit. Porting the renderer means
  re-rendering every lamp of a table whose upper half doesn't exist yet and replacing the physics-scene drawing, a
  rewrite, not a round. The part of Window Seat that makes its ball "very real" is the ball shader, and that ports as
  one SKShader over our existing bake. The per-lamp light basis is noted as the way to do the lighting moods later
  (additive per-lamp bakes in SpriteKit) if the cross-faded GI bakes don't look real enough.
- **New `KaijuCut/KcLighting.swift`:**
  - `KcBallShader`: one shared SKShader for every ball. Each pixel builds the sphere's normal (in the table's lean
    K 0.404: the eye looks along (0, K, −1)), reflects the eye ray, and: down-going rays read **kc_lower.png at the
    real table point they land on** (4 taps, wider further out so it doesn't sparkle, the dark upper table where the
    bake ends), darkened near the contact; up-going rays see the dark room, a sheen toward the player and **the bake's
    three soft boxes**, placed from the ball, so highlights shift as it rolls; the cabinet sides at x 0 / 600 are
    dark; horizon and cabinet edge blended softly. Steel 0.80 → white by Fresnel. Rim: a cool edge all round (reads on
    the dark floor), the city's sodium from the right, plus the **live lights' colour from the side they're on**
    (SKAttribute a_glow / a_glowDir). Per-ball attribute a_ball = x, y, ramp height, reflection flag.
  - **Clear coat:** a second sprite per ball with the same shader, mirrored, r·K below the contact, alpha ≤ 0.14 fading
    away from the contact; hidden off the floor (ramps) and in the shooter lane (the plunger tip is there).
  - `KcLightRig`: three SKLightNodes, dark at rest, each with 1/3 of the ambient (Grand Tour's rule: unlit looks
    exactly as before): left / right sling (amber, 0.32 s fade, on every kick) and the launch (cyan, 0.45 s, strength
    by plunge power). Peak 0.65 (Grand Tour's 0.45 measured only ~7% brighter here). The same lights feed the ball rim.
  - SpriteKit lessons (shader compile errors at runtime, seen in the Simulator console): **uniforms and textures are
    only visible inside main()** (a helper can't take a sampler2D either), and **main() must not `return` early**.
- **Wiring (Kc files only):** KcBall (shader, reflection sprite, setGlow); KcFlipper and the plunger parts get their
  _n maps and lightingBitMask (the spring swaps its normal map with each frame); KcTableScene creates and steps the rig,
  flashes it on sling kicks and launches, feeds each ball's rim; tag "T13 M2 v3". DEBUG only: `-kcLightTest` (every
  light pulses: look + worst-case cost), `-kcAutoLaunch` (plunges each ball 1.5 s after it lands, for look checks).
- **Build:** Simulator BUILD SUCCEEDED (my own build/playlab-kc, simulator "iPhone 17 Pro Max · kaijucut", shut down
  after). Shader compiles (no "SKShader failed" in the console). 60 fps · low 58–59 with every light pulsing (the
  Simulator caps at 60). Lit-minus-unlit diff shows the light on the flipper rubber, the plunger chrome and the ball rim.
  Pictures in build/kc_m2v3/ (ballzoom3.png, lightdiff.png, roam_sheet4.png); backups build/kc_m2v3/bak/.
- **To check (⌘R "T13 M2 v3"):** the ball as it rolls: the table's lights and painting sliding across the chrome,
  highlights moving, a cool rim on the dark floor; a faint reflection under it on the playfield; on each sling kick an
  amber flash on that side's flipper and the ball's rim; on a launch a cyan flash on the plunger; fps · low on the
  120 Hz phone. If the ball reads too dark or too bright, or the flashes too weak or strong, those are one-number fixes.

### M3 v1 (2026-12-25) — the upper table, as a drawing for Aaron's approval; no Swift
M2 v3 stays uncommitted until Aaron has played it; the glowing inserts wait. Drawing: **`docs/TABLE13-M3-LAYOUT.png`**
(the numbers are in its right-hand panel). Tools: `tools/kc_upper.py` (the layout, on top of the unchanged
`kc_layout.py`), `tools/kc_m3.py` (gap and wedge check, straight fan, flip-timing windows, the drawing:
`python3 tools/kc_m3.py out.png report.json`, ~2.5 min; `--render-only` redraws from the report).

**What it fixes from Table 12:**
- **The skyline shields the Kaiju.** Three towers, 60 pt (2 balls) wide, stand 10 pt apart (closed) across the back of
  a plaza. Behind them, three channels lead to the Kaiju's jaw. Dividers that start in the tower gaps keep the channels
  apart, so the jaw can only be hit through the channel of a tower that has fallen. A ball can never sit on a standing
  tower's back, and each channel drains back out through its own slot. The jaw (catch / magnet) is at the top of the
  three channels; the subway portal (a hole with a lid) is in the centre channel just behind tower C.
- **The towers are a centrepiece behind the centre shot**, 69 % of the way up (the skyline mouth is at 57 %). Nothing
  stands in a row across the shot line.
- **Open lower table:** between the sling tops (26 %) and the shot line (55–58 %) there are only side-wall parts
  (the railgun on the left knee, the Power Grid bank on the right knee) and inserts. No magnet. The hex shield (between
  the flippers) and Apex Rex's stomp foot (in the plaza) are pop-ups.
- **Ramps** start right next to the skyline mouth (one nose post between them) and climb over the plaza's edges. As
  clear plastic later, the towers show through them. The left (subway) ramp returns to the left inlane. The right
  (mecha) ramp returns to the right inlane, or its diverter sends the ball across the top on a crossover wire to the
  railgun.

**Shot list** (left to right; numbered on the drawing, an arrow insert at each):
| # | Shot | What it does in the rules (from the brief) |
| :- | :--- | :--- |
| 1 | Left orbit (harbour) | Round the top into the D-E-F lanes / Reactor pops; an Omega Protocol major shot |
| 2 | Evac targets (2-bank on the left island) | Light the Evacuation locks (open question 2) |
| 3 | Left ramp (subway) | Evacuation multiball progress (3 ramps); charges the railgun; jackpots in multiball |
| 4 | Skyline (centre) | Hit the towers (3 hits each, 1 from the railgun); a fallen tower's channel leads to the Kaiju jaw (boss damage, catch / magnet hold) and, behind tower C, to the subway portal (to the railgun) |
| 5 | Right ramp (mecha) | Mecha Deployment; when the railgun is charged, its diverter sends the ball to the railgun |
| 6 | Mecha targets (2-bank on the right island) | Boss twists (e.g. Tidebreaker's wave targets); open question 2 |
| 7 | Right orbit (airstrike) + spinner | Voltjaw's Power Surge hurry-up on the spinner; an Omega major shot |
| 8 | Power Grid (3 standups, right knee) | Raise the hex shield, relight the kickback, rebuild a tower (City Rebuild) |
Toys that are not shots: the railgun (left knee; loaded by the subway or the mecha ramp; its 55° sweep fires the ball as a
scripted ride, so the shot needs no clear floor path), the Reactor pops and D-E-F top lanes (under the arch; they drain
into the orbit lanes), the hex shield and Apex Rex's stomp (pop-ups). Lamps: an arrow at every shot, 3 HP lamps under
each tower; Kaiju HP lamps go on the chamber roof in the lights milestone.

**Gap check: 0 wedges** (closed < 30, passage ≥ 45). Orbit lanes 52, ramp mouths 75, skyline mouth 88 (between the nose
posts), tower to tower 10 (closed: the shield), a fallen tower's slot to the jaw 46, the top lanes 56, over the top lanes
to the arch 46.6 (the orbit path). Eight 30–45 pt gaps are listed as fine, with the reason for each: they are behind a
wall, inside a ramp's own channel, or only exist while a tower stands (and its channel is then shut).

**Straight-line fan** (degrees from the sweet spots, left / right flipper): 1 L orbit 108 / 118, 2 Evac 101 / 112,
3 L ramp 94 / 104, 4 skyline 84 / 96, 5 R ramp 76 / 86, 6 Mecha 68 / 79, 7 R orbit 62 / 72, 8 Grid 55 / 67. The five
major shots are 9–14° apart. With eight shots in the fan, the targets fall between them.

**Flip-timing windows (ms)**, from Kc's own flipper carry model (ported from KcFlipper: the ball rolls down the resting
flipper from an inlane, the player flips at time t, the face carries it out at 35 rad/s). This is an estimate for the
layout; the Shot Lab measures the real windows in M5. Left flipper (the right flipper is the mirror, with railgun
rejects in place of the grid):
| Feed onto the flipper | R ramp | Mecha | R orbit | Grid | Skyline | On the flipper | Made |
| :--- | --: | --: | --: | --: | --: | --: | --: |
| 550 pt/s (a typical inlane) | 39 | 30 | 3 | 8 | – | 106 | 75 % |
| 300 pt/s (a slow inlane) | 118 | 23 | 4 | 11 | – | 182 | 85 % |
| 0 (dropped from a cradle) | 21 | 44 | 7 | 16 | 69 | 611 | 26 % |
What it shows:
- **From a moving inlane feed, each flipper has an early-flip plateau** (73–78° on the left flipper). The ball is near
  the pivot there, so its aim barely changes for 40–110 ms, and whatever sits on that plateau gets about half the
  window. I put each flipper's opposite ramp there (the progression shots). With the first sketch's ramp mouths, a
  wall between the skyline and the ramp got 113 ms, and the ramp only 6.
- **The skyline is the cradle shot from either flipper** (81–83°). A ball rolling on the flipper never leaves above
  ~78°, so the boss can't be hit off a live feed. Players have to set up the shot, which answers Table 12's "the head
  is the answer to everything".
- **The orbits are tight (3–7 ms)**, a skill shot, and the grid takes 8–16 ms. Late flips reject off the slings.
- **To tune in the Shot Lab (M5):** a slow roll from a cradle spends a long time at ~81° and lands on the right nose post
  (267 ms of the 611); the nose posts and the skyline mouth's width are the knobs. On the right flipper, late flips
  toward the left orbit clip the railgun (8–20 ms).

**Open questions for Aaron:**
1. Is the shape right: the skyline plaza with three towers and three channels to the Kaiju, ramps either side, orbits
   outside, pops and D-E-F under the arch?
2. The two island 2-banks (Evac on the left, Mecha on the right) fill what would otherwise be dead faces. Keep them as
   targets, or make one of them a scoop (e.g. an Evac lock scoop)?
3. The railgun fires as a scripted ride along its sweep instead of a real floor shot (a floor shot from the left knee
   would run into the left ramp's mouth). OK?
4. The right ramp's railgun diverter uses a crossover wire over the skyline. Or would you rather the left (subway) ramp
   fed the railgun, since it already passes the left knee?

### M3 v1 build (2026-12-25) — the upper table in grey box (tag "T13 M3 v1")
Aaron approved the drawing ("I'm liking the Kaiju table. Keep on going."). M2 v3 is committed as 80b15e0. Changes
from the drawing (the coordinator's picks): the Evac 2-bank is now a **lock scoop** in the left island's face; the
**left (subway) ramp** feeds the railgun (every 3rd one, a stand-in for "charged" until the rules) and the crossover wire
is gone; the railgun fires along an **animated path**. Gap check rerun: 0 wedges.

**Files.** `tools/kc_upper.py` (the layout), `tools/kc_gen_swift_upper.py` → `KaijuCut/KcUpperLayout.swift`
(generated; don't edit by hand), `KaijuCut/KcUpperTable.swift` (the toys, rides and hooks), `KcTableScene.swift`
(wiring, the tag, DEBUG `-kcShotTest`).

**What's in it.**
- Towers: edge-loop targets, 3 HP (a hit needs > 140 pt/s, 0.3 s apart). Each hit makes the tower shorter and warmer
  (blue → amber → red), and its HP lamps go out. At 0 it falls (body off) and its channel opens. A Kaiju hit raises the
  fallen towers again, each once no ball is in its channel or slot.
- Kaiju jaw: a target post; a hit gives points, a banner and a shake. The catch / magnet comes with the rules.
- Subway portal (behind tower C): a sensor; the ball rides hidden under the floor to the railgun.
- Ramps: ridden. A floor ball crossing an entry line going up faster than 250 pt/s rides the centre line (the drawn
  height follows the ramp). The left ramp returns to the left inlane, or every 3rd one drops into the railgun. The right
  ramp returns to the right inlane.
- Railgun: holds 1.6 s while the barrel sweeps to the weakest standing tower, then fires at 1500 pt/s (toppling that
  tower), or up the centre slot at the jaw if none stands. A second ball arriving meanwhile is let go beside it.
- Orbits (the right one with the spinner), the skyline line, D-E-F lanes (all 3 = bonus), Reactor pops (kick 620+),
  Evac lock scoop (1.2 s hold, then ejects), Mecha 2-bank, Power Grid 3-bank (all 3 = hex shield for 20 s, down after a
  hit).
- Placeholder points in `KcUpperPoints`. The build tag shows each tower's HP (× = fallen) and the shots made.

**Simulator check** (my own sim, DEBUG `-kcShotTest`: a test ball from a sweet spot at 1900 pt/s, aimed with a gravity
solve, every 9 s; drains don't cost balls): builds clean, **60 fps (low 58, worst 17–18 ms)**. All 8 shots register:
both ramps, Evac lock, both orbits round the top, Mecha bank, Power Grid → hex shield, and the skyline. Over two
cycles the third left ramp drops into the railgun, which toppled tower C. The skyline then went up C's channel to the
jaw (KAIJU HIT), the next skyline shot dropped into the portal and the subway fed the railgun, which toppled tower L.
0 stuck balls in 4 minutes. Pictures: build/kc_m3v1/top_b_crop.png, sheet1.png.
- **To check (⌘R "T13 M3 v1"):** the upper table is grey box, so look at play, not looks. Ramps: the ball should enter
  smoothly and come back out of its inlane. Towers: the hits count and drop, and a fallen tower's channel leads to the
  jaw. Then the railgun's sweep and shot, the scoop's hold and eject, and the orbits going round. Watch for the ball
  catching on a wall end. fps · low on the 120 Hz phone.

### M3 v2 (2026-12-25) — glowing inserts, and a 30-minute stuck-ball run (tag "T13 M3 v2")
The coordinator relayed Aaron's "keep going" (he is away), so this round didn't wait for M3 v1's ⌘R.

**Inserts.** `tools/kc_render_inserts.py` (Blender, Cycles, the table's own key, fill and soft boxes, and the floor
painting for the coat to reflect) renders flat, flush inserts straight down, so the game can turn them. They are
frosted white plastic with a regular diamond-cut underside (a Manhattan Voronoi bump with no randomness) under a clear
coat, with a thin dark seam. `_off` is unlit; `_on` glows from below, hot in the middle. `tools/kc_insert_halos.py`
makes each `_on` sprite's pre-blurred bloom halo (a tight 3 pt glow plus a wide 9 pt one, 3 px/pt, padded 22 pt).
Sprites: `KaijuCut/kc_insert_arrow_{off,on,halo}.png` (24 × 36 pt) and `kc_insert_round_{off,on,halo}.png` (14 pt).
- `KcInserts.swift`: an arrow plus a round pip 26 pt behind it at each of the 8 shots (in an arc across the city,
  y 612–705, each turned toward its shot), and the 9 tower HP lamps (round, 0.8 size). Each insert has three sprites:
  the unlit plastic (always drawn, tinted at 55 %), the lit sprite, and the halo drawn additively, which bleeds the light
  onto the paint. States: off, lit, flash(rate) and chase(rate), where a chase runs pip → arrow. Lamps fade like bulbs
  (on in ~1/28 s, off in ~1/12 s).
- Lit from the grey-box state (`KcUpperTable.lightInserts`, a stand-in until the rules): orbits lit green (the right one
  purple for the spinner); Evac pink, flashing while the scoop holds a ball; the subway ramp cyan, chasing magenta when
  the next ramp loads the railgun and flashing while the railgun holds it; the skyline warm white, chasing orange when a
  tower is down to 1 HP and flashing red while a channel to the jaw is open; the mecha ramp and bank amber; the Power
  Grid teal, flashing while the hex shield is up. HP lamps: one lit per HP, the last one flashing at 1 HP, all off once
  the tower falls.

**Stuck-ball run.** DEBUG `-kcShotTest -kcStuckRun`: random shots (either sweet spot, 45–135°, 900–2100 pt/s) fire as
soon as the table is empty, and drains are free. A ball that stays inside a 60 pt box for 8 s (on the floor or a ride)
is reported (KCSTUCK) and removed; KCRUN prints the totals every minute. Over **30 minutes: 587 shots, 585 drains,
0 balls stuck anywhere on the upper table.** Everything got used: 33 railgun loads, 32 Mecha banks, 26 mecha ramps,
23 hex shields, 22 subway ramps, 22 subways, 19 Evac locks, 11 railgun ramps, 17 orbits, 28 towers down, 9 Kaiju hits.
**One lower-table rest:** a ball came to a dead stop at (367, 236) (it moved within 22 × 42 pt, then v 0) beside the
resting right flipper's pivot, under the lane-guide end (386, 212). The run has no flipper robot, so a player would
simply flip it away. The flippers are unchanged, so I didn't touch them; M5's Shot Lab should check whether a ball can
come to rest on a resting flipper there. No geometry changed this round, so there was no new gap check.
**fps:** 60, low 48–60 (top camera, during the run), worst 17 ms.
- **To check (⌘R "T13 M3 v2"):** the inserts in the flying camera: they should read as lit plastic set into the
  painting (diamond cut, a soft glow onto the paint around them), not as stickers. Also check the colours per shot, the
  subway ramp's magenta chase when the railgun is next, the skyline going red when a tower falls, the HP lamps
  counting down, and fps · low on the 120 Hz phone. If any insert sits on something it shouldn't, its position is one
  number in `KcInserts.shots`.

### M3 v3 (2026-12-25) — the inlane notch (tag "T13 M3 v3")
The M3 v2 stuck run's one lower-table rest, (367, 236), was the notch Window Seat found (1ddcfba). The lower table is
the same cell kit: each inlane guide's 20° slant ends 1 pt off the flipper's pivot cap (the kit's 105° end, so the
raised flipper clears it), but its line passes 10.65 pt from the pivot, inside the 12 pt cap. So the cap's crown pokes
~0.7 pt above the guide's line. A ball rolling slowly down the inlane climbs onto that crown, stops where the cap is
only ~10° off level, and SpriteKit puts it to sleep (v exactly 0). The gap check never saw it, because the guide and
the pivot count as one part.
- **Measured:** DEBUG `-kcShotTest -kcNotchTest` sets 355 balls down round both guide ends: along the guide's last
  48 pt, round the cap from 40° to 140°, and over the whole 24 × 42 pt box the stuck ball wandered in (with small
  nudges). It also drops a few slowly from each inlane. 3 s later it logs where each ball is. **Before the fix: 9 held**
  (5 on the right at (378.1, 226.7), 4 on the left at (189.9, 226.7), mirror images). **After: 0 held**; every one
  rolled off the flipper and drained.
- **Fix:** `KcTableLayout.guideBridgeLeft / Right`, a 16 pt straight from the guide, 10 pt before its end, tangent over
  the cap's crown to its far side (74.5° round the left pivot, a 15.5° slope). From `tools/kc_layout.py`
  `guide_bridge_l()`, so the surface only ever falls toward the flipper. The guide, pivots, flipper lengths and angles
  are unchanged, so shot timing is too. The raised flipper's root still clears the guide's end (1.0 pt). The bridge
  lies along the guide's own line where a cradled ball could touch it. Gap check (`kc_checks.py`, the bridge added as
  its own part): **0 wedges**; the inlane past the bridge is 59 pt.
- Window Seat's note says Table 15 has the same guide and flippers, so it may have the notch too; not touched.

### M3 v1–v3 played (2026-12-25)
Aaron: "Kaiju is good. 117 at low and 17ms. Shots are good." Committed as f2f5574 (not pushed). Phone baseline for
what follows: low 117 fps, worst 17 ms.

### M3 v4 (2026-12-25) — flashers that light the table, and lighting moods (tag "T13 M3 v4")
- **Flasher domes** (`tools/kc_render_flashers.py`, Blender, Cycles, the table's own light): a frosted plastic dome,
  22 pt across, on a chrome ring, in the table's lean, unlit and lit (`kc_flasher_off / _on`); the game tints it. The
  **light pool** (`kc_flasher_pool`): a matte white floor lit only by a hot sphere light 70 pt up, rendered linear and
  turned into a soft alpha by `tools/kc_flasher_pool.py` (1 at the centre, 0.58 at a quarter of the reach, 0.24 at
  half, eased to 0 at the edge). It is drawn additively and tinted, at each flasher's reach. No SKEffectNode.
- **Four flashers** (`KcFlashers.swift`): over the skyline on the Kaiju chamber's roof (reach 230 pt), on the railgun
  (170), and at the top of each ramp (180; those domes stand above the tubes). Fired from the grey-box hooks: a tower
  falls (skyline, orange), a Kaiju hit (skyline red, plus both ramps), the railgun fires (railgun and skyline,
  magenta), a ramp is made (that ramp, in its insert's colour). A flash lights at once and fades over 0.38 s, on a
  square curve, so it reads as a strobe.
- **Live light:** each flasher also has a KcLightRig light at its dome (7 lights in the rig now: slings, launch and the
  4 flashers), coloured per flash, so the normal-mapped flippers and plunger and the chrome ball's rim catch the flash
  from its side.
- **Moods:** one multiply layer over the playfield at z 4, under the ball (10) and its shadow (5). The inserts moved
  above it (z 4.10–4.12), with the pools (4.3) and domes (4.4), so a mood tints and dims the table while every lamp
  still glows. The ramps draw above it, so they fade with the mood (alpha 0.35–1). Normal hides the layer, so it costs
  nothing. **Alert** is a red that breathes at 1.2 Hz, held while every tower is down (the Kaiju exposed).
  **Blackout** is (0.20, 0.22, 0.30): only the lamps and the ball, held while the railgun charges, so its shot fires
  out of the dark. Moods ease in over ~0.3 s and out over ~0.6 s. These triggers are placeholders until the rules.
- DEBUG: `-kcMood alert|blackout` holds a mood; `-kcFlashTest` fires each flasher in turn every 0.7 s.
- **Simulator:** 60 fps, low 58, worst 17 ms, the same in normal and in alert with the flash test running (a one-off
  low of 42 came only in the first seconds after launch). A 2-minute random stuck run had 0 stuck, with towers falling,
  the railgun and both ramps firing their flashers. Pictures: build/kc_m3v4/sheet.png, sheet2.png.
- **To check (⌘R "T13 M3 v4"):**
  - The flashes on a tower fall, a Kaiju hit, the railgun and each ramp: the pool on the playfield, and the flippers
    and ball rim catching the colour.
  - The red alert once all three towers are down, and the blackout while the railgun charges.
  - fps · low against the 117 baseline.
  - If a flash is too strong or too weak, or a mood too dark, each is one number in KcFlashers.

### M3 v4 committed (2026-12-26) — 461f90c
Aaron: "Kaiju is ready for next." Committed on its own (Table 13 files only), not pushed.

### M4 v1 (2026-12-26) — rules, part 1: the Kaiju fights (tag "T13 M4 v1"); uncommitted
The plan's rule milestones are M7–M8, but the coordinator brought them forward. The rulesheet is
**`docs/rules/kaiju-claude-cut.md`** (slug `kaijucut`, prefix KC, 18 rules), written from the brief and this plan.
The multiballs, the wizard's play, Protocol 2, bonus, multiplier, extra ball, skill shot and tilt are written there as
plans, marked `untested`.
- **New `KcRules.swift`:** the upper table now only reports what happened (`KcEvent`: tower hit/fall, jaw, railgun
  loaded/fired, ramps, orbits, spinner, lanes, pops, scoop, banks, hex save, slings). The rules score it, say it, light
  the inserts, fire the flashers and choose the mood. The grey-box placeholders (KcUpperPoints, the upper table's
  own banners, flashes and insert logic, the mood guess) are gone.
- **The shield:** a jaw hit damages a Kaiju only through a fallen tower's channel (the layout already makes the jaw
  unreachable otherwise; the rules also refuse it: `SHIELDED`). The railgun flies over the skyline: in a fight it always
  aims at the jaw and lands a 2 HP crit; outside a fight it topples the weakest tower.
- **Three Kaiju in order, drawn out by a falling tower:**
  - **Tidebreaker,** 3 HP, 150,000. The tide raises every fallen tower after each hit.
  - **Voltjaw,** 4 HP, 250,000. 20 spinner spins charge the Power Surge, worth +1 HP on the next hit.
  - **Apex Rex,** 5 HP, 400,000. His stomp jolts the table and pops his foot up in the plaza (a new post at (284, 860),
    from kc_upper.py's STOMP), first 6 s after he surfaces and then every 18 s after it comes down. The Mecha bank
    knocks it down.

  A fight lasts until the Kaiju is beaten, across balls. Beating one rebuilds the skyline. All three light Omega
  Protocol (the flag and the banner; its play is next).
- **Lamps, flashers, mood from the rules:**
  - The skyline arrow flashes red when the Kaiju is exposed, and chases in his colour while he is shielded.
  - The right orbit chases yellow (Voltjaw charging) and flashes when the surge is ready.
  - The Mecha bank flashes orange while the foot is up.
  - Flashers: the Kaiju's colour when he surfaces and on hits, all four when one is beaten.
  - Mood: alert while a Kaiju is exposed, blackout while the railgun charges.
- **Scores:** sling 500, pop 1,000, lane 2,500, orbit 10,000, ramp 15,000, scoop 10,000, target 2,500, bank 10,000,
  spin 300 (1,000 against Voltjaw), tower hit 2,500, fall 15,000, railgun shot 5,000, 50,000 per Kaiju HP, plus each
  Kaiju's prize.
- **Ball save:** 14 s from when the ball leaves the plunger, once per ball (`BALL SAVED`, back on the plunger).
- **HUD:** the status line under the score is the goal, e.g. `TIDEBREAKER ●●○ · HIT THE JAW`,
  `VOLTJAW ●●●● · TOPPLE A TOWER · SPIN FOR SURGE 7/20`, `MECHA BANK: KNOCK THE FOOT DOWN`, plus `· BALL SAVE`.
- **Rules Lab:** Table 13's own host in KcTableScene (DEBUG), run with `-playlab kaijucut -kcRules all`. 7 scripts
  (calibrate, shield, railgun, tidebreaker, voltjaw, apexRex, ballSave): **53 pass, 0 fail**. The first run had 5
  failures, all in one script's setup (its first jaw shot also counted as a tower hit), now fixed. A note for the lab
  thread is in docs/rules/PLAYLAB-NOTE-KAIJUCUT-RULES.md (the README coverage sync is theirs).
- **Simulator:** a 3-minute random-shot run had 0 stuck balls, 319,200 points, and Tidebreaker drawn out. 60 fps,
  low 52, worst 17 ms (that run fires a new ball every few seconds); the HUD read `TIDEBREAKER ●●● · HIT THE JAW`.
- **To check (⌘R "T13 M4 v1"):**
  - Topple a tower: the Kaiju surfaces, the table goes red, and the skyline arrow flashes.
  - Hit the jaw through the open channel and watch the HP pips. Tidebreaker's tower comes back up after each hit.
  - The railgun (every 3rd left ramp) takes 2 HP.
  - Voltjaw's spinner surge, and Apex Rex's stomp foot with the Mecha bank.
  - The ball save, and fps against the 117 baseline.
  - Do the fights feel too long or too short? HP, the surge count and the stomp time are each one number in KcRules.

### M4 v1 r2 + M4 v2 (2026-12-26) — tighter rule checks, and the railgun loop (tag "T13 M4 v2"); uncommitted
- **Aaron: "Kaiju got stuck in railgun charging, shooting and back to charging… loop."** Cause: in a fight the rules
  aim the railgun at the jaw, and the shot's path ended at (284, 1000), behind tower C, on the subway portal
  (284, 990). The portal sent the ball back to the railgun, again and again. Fix (KcUpperTable): after a jaw hit the
  flying ball falls back over the skyline to (284, 895) in the plaza and rolls to the flippers; for 2 s after a railgun
  shot lands, the portal ignores that ball. No geometry changed. New check `railgunStates` fires the railgun in 4
  states (no fight; a fight with a channel open; a fight with every tower standing; all towers down, Omega lit). Each
  time it checks that no ride is left, the railgun is empty, the blackout is off, and no "RAILGUN" banner follows for
  3 s: 27 pass.
- **Checks tightened** from the lab thread's Table 13 list in RULES-AUDIT.md. Exact scores; Apex Rex on his real 6 s
  and 18 s clocks; a drain after the 14 s save costs the ball; towers C and R's channels; the 0.3 s and 140 pt/s hit
  rule; 2 ramps don't load the railgun; the railgun topples the weakest tower; a Kaiju stays across balls and no second
  one comes; the tide after a railgun hit; Voltjaw's 4 HP, 1,000 a spin, 19 spins not enough, the surge on a railgun
  crit, his 250,000; the hex shield's raise, save and 20 s; the tilt. Rulesheet: 7 rules `asserted: full`,
  3 `partial` (Omega, hex shield, tilt: their unbuilt parts are pending), 8 **Pending (not built yet)**.
- **Shared route:** `HEADLESS=0 FAST=0 DEVICE="iPhone 17 Pro Max · kaijucut" DERIVED=build/playlab-kc python3
  tools/lab_health.py kaijucut --only rules --sync-rules`: **148 passed, 0 failed across 16 scripts**, 3.3 min,
  ShotLab/health-kaijucut-2026-12-26T12-47-32Z.json; README coverage refreshed by the tool. The default headless
  fast-forward run (8 steps a frame, zero render) hung for ~17 h on this table and was stopped. Not yet known why
  (probably Table 13's own `-kcRules` start under headless stepping). Use HEADLESS=0 FAST=0 for Table 13 for now.
- Bugs found by the checks: none in the rules. The railgun loop came from Aaron's play. Script setup fixes only:
  shots right after a hit act, the log window for a `.forbid` after a shot, a drain taking the plunger ball counting
  as a launch (lab only: `rulesLabDrain` now clears ballOnPlunger), and the spin counters carrying over between scripts.
