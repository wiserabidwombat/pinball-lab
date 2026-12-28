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

**Where it actually stands (2026-12-26), and the order from here.** The build tags ran ahead of the list above (the
lights came with M3, the rules with M4–M6). Done: lower table and look (M1–M2), upper table and toys (M3), rules part 1
with three Kaiju fights (M4, committed 734bbc9), the two multiballs and the Evac hurry-up (M5 v1), Omega Protocol and
Protocol 2 (M6 v1). Next, in this order:
1. ~~**The last rules**~~ (done in M7 v1): the skill shot, the D-E-F multiplier, the bonus, the extra ball, the City
   Rebuild and kickback, Evac's two-tower start, the tilt's losses.
2. **The upper-table graphics pass** (Aaron, 2026-12-26: "we still have a graphics pass on the top of the table"):
   a Blender-rendered upper playfield and plaza art; towers that crumble in stages with their HP; a rendered Kaiju and
   jaw; clear plastic ramps with the lean-correct look; the railgun, the Evac scoop, the target banks, pops and
   plastics. All baked with the table's materials, light and oblique shear, each with a normal map for the live lights.
3. **How to Play** with a picture for every goal (each Kaiju, both multiballs, the hurry-up, Omega, Protocol 2, the
   ball saves, D-E-F).
4. **Shot Lab and Play Lab tuning** against the brief's skill targets, including Omega's reach (5–15% of
   intermediates should get there; see the M6 v1 note on path length).
5. **The story page:** the side-by-side comparison with Table 12.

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

### M4 v1 r2 + M4 v2 (2026-12-26) — tighter rule checks, and the railgun loop; committed with M4 v1 as 734bbc9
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

### M5 v1 (2026-12-26) — the two multiballs and the Evac hurry-up (tag "T13 M5 v1"); committed
- **Evacuation (2-ball), virtual lock.** Each subway ramp lights the Evac lock; the scoop locks it and kicks the ball
  back. The 3rd lock starts it: a second ball auto-launched up the shooter lane, 12 s ball save (drained balls served
  again). Both ramps pay 50,000 jackpots, +25,000 each; every 3rd lights the jaw for a 250,000 super.
- **Mecha Deployment (3-ball).** Lit by beating the 2nd Kaiju, or 2 Mecha bank completions (standing in for City
  Rebuild); started at the mecha ramp; 15 s save. The mecha ramp's diverter sends every ball to the railgun at its top
  (`mechaRampToRailgun`), each railgun shot pays 150,000 double jackpot; both orbits and the subway ramp are 100,000
  jackpots, all three light the jaw for a 500,000 super (which relights them).
- **Stacking.** One multiball at a time (a lit Mecha waits while Evac runs). A Kaiju fight goes on through either: the
  jaw pays a lit super and still deals damage. The blackout mood is off in multiball (the railgun keeps loading).
- **Evac hurry-up.** A lock while a Kaiju is out: 15 s on the ramps, 50,000 counting down to 10,000.
- **Ball handling (KcUpperTable).** The scoop holds one ball at a time; a ball dropping in while one is held waits
  hidden and ejects 0.7 s after it. The railgun takes one ball: `railgunBusy` (loaded or one on its way) shuts the
  portal and stops both ramps diverting, so a second ball rolls on. Multiball drains: during the save every drained
  ball is served again; with one ball left the multiball ends; nothing costs a ball while it runs.
- **Inserts and flashers.** Start: all four flashers in the multiball's colour, shake. Jackpots flash their ramp
  flasher and the skyline; the jackpot shots' inserts flash, the skyline insert flashes white for a lit super.
- **Rules Lab:** 8 new scripts (evacMultiball, evacSave, mechaMultiball, mechaFromKaiju, oneMultiball, hurryUp,
  scoopQueue, portalBusy). In the lab the extra balls wait parked so shots stay one at a time. Shared route with only
  DEVICE and DERIVED (the lab thread's watchdog): **220 passed, 0 failed across 24 scripts**, 4.9 min,
  health-kaijucut-2026-12-26T13-27-03Z.json. The RULES lines don't appear in lab_health's own output (it prints only
  the summary); the per-script counts are in the health JSON.
- **Robot runs** (`-kcAutoPlay -kcShotTest -kcStuckRun -kcMultiball evac|mecha`, a multiball forced on every shot,
  no flippers, 6 min each): Evac 23 multiballs, 138 drains, **0 stuck**, Simulator fps low 58; Mecha 19 multiballs,
  224 drains, **0 stuck**, fps low 52. The robot can't flip, so it mostly tests serving, re-serving and draining with
  3–4 balls out; the scoop queue and the busy railgun are checked by scoopQueue and portalBusy.
- Rulesheet: KC-MB-01 partial (toppling 2 towers in a ball is pending), KC-MB-02 and KC-MOD-05 full; 13 of 18 covered.

### M6 v1 (2026-12-26) — Omega Protocol, City Saved, Protocol 2 (tag "T13 M6 v1"); committed
- **Omega Protocol (4-ball).** Lit by beating all three Kaiju; started by the next jaw hit through a channel or by the
  railgun. 4 balls (3 served), 20 s save, the alert mood; every tower falls (`toppleAll`). The four major shots (both
  orbits, both ramps) chase in Omega white-blue, 250,000 each. All four make the Omega Core ready: both ramps feed the
  railgun (`subwayRampToRailgun`, `mechaRampToRailgun`), a plain jaw hit is shielded, and the railgun's shot at the
  jaw is the Omega Core Sniper Shot: CITY SAVED 2,500,000 and the mode's total. One ball left before that: FAILED,
  still lit, the towers rise.
- **Protocol 2+.** `KcRules.ProtocolSpec.table` (data): HP bonus, score ×, surge spins, Apex Rex's stomp clocks,
  Tidebreaker's tide clock. P2: +2 HP, ×2, 25 spins, stomp 4 s / 12 s, tide every 20 s. P3: +3, ×3, 30, 3 s / 9 s,
  14 s. Every score goes through `add()`, which multiplies (banners for jackpots still show the base value; to fix).
- **Bug found by the checks:** Protocol 2 crashed the status line (the HP pips counted the base HP); fixed.
- **Reach (design target 5–15% of intermediates).** The path: topple a tower and deal 3 + 4 + 5 = 12 Kaiju HP (1 a
  channel shot, 2 a railgun shot, +1 a surge), through the shield, Apex Rex's foot and the tide, then 4 Omega shots
  and a ramp into the railgun with 4 balls out. That is long, near Table 12's wizard, which looks right for 5–15% but
  is not measured: Table 13 has no flipping Play Lab robot yet. Measure it in the tuning milestone.
- **Rules Lab:** 5 new scripts (omegaProtocol, omegaFail, omegaNotEarly, protocol2, protocol2Stomp); railgunStates'
  last state now expects Omega to start. Normal route: **259 passed, 0 failed across 29 scripts**, 5.8 min
  (health-kaijucut-2026-12-26T14-18-33Z.json). Fast route (HEADLESS=1 FAST=8): the same 259 / 0, 0.1 min, RULES lines
  printed live (290). DEVICE must be the full simulator name; "kaijucut" alone ran nothing (0 / 0).
- **Robot run, 4 balls** (`-kcMultiball omega`, 8 min): 20 Omega starts, 400 drains, **0 stuck**, Simulator fps low 51.

### M7 v1 (2026-12-26) — the last rules (tag "T13 M7 v1"); committed
- **Skill shot:** each served ball pulses one D-E-F lane (KcUpperTable `skillLane`); through it within 5 s of the launch:
  25,000, and the railgun is charged (`chargeRailgun`: the next subway ramp loads it).
- **D-E-F multiplier:** each completion raises the playfield multiplier 1X–5X for the ball; every score goes through
  `add()` (× Protocol × playfield), and the banners show the value paid (`shown()`), which fixes M6's Protocol banners.
- **City Defense bonus** at the end of each (unsaved) ball: 15,000 a standing tower + 10,000 a Kaiju HP dealt, ×.
- **Extra ball:** lit at the Evac scoop by beating the 2nd Kaiju, once a game.
- **City Rebuild and the kickback:** the Power Grid (hex shield) also rebuilds one fallen tower (`rebuildOne`, waits
  for a clear tower) and relights the left outlane kickback (KcLayout.kickback (45, 300); lit at the game's start; it
  sends a falling ball up at 1,450 pt/s). 2 City Rebuilds light Mecha (the bank-twice stand-in is gone).
- **Evacuation's second start:** 2 towers toppled in one ball (Rules Lab topples don't count).
- **Tilt:** also drops the hex shield, drops a held railgun ball unfired (`tiltCancel`), and forfeits the bonus.
- **Rules Lab:** 10 new scripts (skillShot, skillMiss, multiplier, bonus, extraBall, cityRebuild, kickback,
  evacTwoTowers, tiltLosses, protocol2Surge); mechaMultiball now lights Mecha by City Rebuilds and checks the bank
  doesn't. Default route (fast headless, the lab thread's new default): **327 passed, 0 failed across 39 scripts**,
  health-kaijucut-2026-12-26T14-31-57Z.json; the rulesheet: **all 18 rules `asserted: full`, 18/18 live-passing.**
- Not checked by a robot yet: the skill shot from a real plunge (the lab sets the lane and fires down it), and the
  kickback in real play (the lab fires down the outlane). Worth a look on the phone.

### G1 v1 (2026-12-26) — the upper-table graphics pass begins: the upper playfield baked (tag "T13 G1 v1"); committed
- **Painting** (`tools/kc_floor_upper.py out.png Orbitron.ttf`, 3 px/pt over world (−40, 740)–(640, 1340)): the
  harbour city carried on from the lower floor (12° grid, dark roofs, rooftop and window lights, sodium street lights,
  traffic, parks, a street glow); the plaza under the skyline (dark paving, amber chevrons to the towers, an original
  civil-defence roundel); the towers' footings; the lair behind them (churned dark ground, cyan fissures up the three
  channels to the jaw, red hazard chevrons, a red glow ring round the jaw); both orbit lanes as highways (dashed amber
  centre line, blue edge lights); dark D-E-F lane beds; the pops' cyan reactor rings; insert holes exactly at
  kc_upper.TOWER_HP_LAMPS (the positions KcInserts uses), sized from the round insert sprite (102 px / 6 × 0.8).
- **Bake** (`Blender -b -P tools/kc_bake_upper.py -- floor_upper.png out.png 1.0 64 color`, Blender 5.3.1 on the Mac,
  ~1 min): the lower bake's materials, light (moonlight from the upper left, the city's warm fill from the right, the
  same soft boxes moved up the table) and oblique shear (K 0.404), on the upper geometry: clear-coated floor, black
  flake cabinet with chrome rails, the head beyond the arch with a chrome arch cap, the side walls, the shooter lane
  wall, every upper wall (orbit, island, ramp, plaza, chamber roof, dividers) as gunmetal with a chrome cap and chrome
  end posts, the nose posts, the D-E-F lane posts. The ramps, towers, jaw, pops, scoop, targets and spinner stay the
  game's own (towers with crumble stages: G1 v2).
- **RGB mask** (`… ao` and `… gloss` passes + numpy): R gloss (the clear-coated floor), G ambient occlusion (an overcast
  white-sky pass), B a reveal map (distance from the jaw); build/kc_g1v1/kc_upper_masks.png. Not in the app yet: no
  shader reads it until the clear-coat reflection round, so it stays out of the bundle.
- **Swift:** KcTableScene `addUpperArt()` (kc_upper at z −19.45, under the lower bake's fade, over the wall lines it
  replaces); the nose posts draw clear when the art is there; KcBallShader also reads kc_upper (`u_upper`), so the
  chrome ball reflects the upper table, not the dark grey-box colour. Physics unchanged.
- **Checks:** build/kc_g1v1/overlay.png (every wall, post and the insert holes from the game's own layout over the
  bake): walls sit on their bases (the tops lean up the table by z × K, as on the lower bake), insert holes and reactor
  rings centred. In the Simulator the chrome ball reads clearly on the plaza (dark core, bright rim);
  build/kc_g1v1/T13_G1v1_screenshot.png. Simulator 60 fps, low 60.
- **To check (⌘R "T13 G1 v1"):** the look on the phone (the seam at y 800 where the lower city meets the upper, the
  plaza, the lair's glow, the ball on the upper table), and the fps low with the new 2040 × 1800 texture.

### G1 v2 (2026-12-26): the three towers as rendered toys (tag "T13 G1 v2"); committed
- **Render** (`Blender -b -P tools/kc_render_towers.py -- floor_upper.png out_dir 96`, ~3 min): the parts renderer's
  scene, light, shadow catcher and normal-map pass, in the table's lean. Three original office towers (glass curtain
  wall lit floor by floor, dark gravel roofs with an LED trim, crown, plant, water tank, beacon on an antenna), each a
  little different. Per tower: `_3` intact, `_2` cracked (the crown sheared off a corner, charred cut faces, debris,
  a fire), `_1` broken (a jagged stump, bare girders, fires, a heap at its foot), `_0` rubble (a heap of slabs, glass
  and girders, smouldering), and `_rise1…3` (scaffolded at 25/50/75 % tall with a crane). Each has a normal map
  (`_n`). Shrunk to 3 px/pt (240 × 222) with a 3 pt alpha feather: 42 PNGs, 1.4 MB in all.
- **Swift (KcUpperTable):** `showTowerArt` swaps the stage by HP (a tower waiting to fall already shows its rubble).
  Risen from rubble by the tide or a City Rebuild, it plays rise1 → rise2 → rise3 → intact (0.14 s a frame). The
  sprite is lit by the table's live lights through its normal map (KcLightRig). The grey-box drawing stays as the
  fallback if the art is missing. Physics, rules and the HP inserts are unchanged.
- **Checks:** Rules Lab 327/0 across 39 scripts, rulesheet 18/18. Drawn robot run: 41 shots, 40 drains, 0 stuck,
  58 fps in the Simulator. I watched every stage in the Simulator, a tower rising again in the robot run, and the
  red Omega mood on the rubble.
- **Next (G1 v3):** the Kaiju's jaw and head in the lair, rendered (original design), then the ramps.

### G1 v3 (2026-12-26): the Kaiju heads in the lair and Apex Rex's foot (tag "T13 G1 v3"); committed
- **Render** (`Blender -b -P tools/kc_render_kaiju.py -- floor_upper.png out_dir 64`, ~3 min): the parts renderer's
  scene, light, shadow catcher and normal-map pass, in the table's lean. Three original heads in a dark pool at the
  jaw, mouth on the catch:
  - **Tidebreaker** (sea): a wet deep-teal serpent head with glassy fin fans, cyan glowing spots, barnacles and cyan eyes.
  - **Voltjaw** (electric): faceted charcoal armour, yellow crystal spines down the ridge and on the cheeks, hot teeth.
  - **Apex Rex** (reptile): a long olive scaly snout, swept-back horns, bony back plates and orange eyes.
- **States** (each with a normal map), per Kaiju T/V/A: `_hidden` (submerged, only brow and eyes, ripples), `_up`
  (surfaced, snout raised, mouth open), `_hit` (thrown back, mouth wide, a flash in its colour), `_down` (slumped
  sideways, eyes dark). Plus `kc_kaiju_foot`, Apex Rex's three-clawed stomp foot. 3 px/pt, 26 PNGs, 1.6 MB.
- **Swift:** each frame the scene calls `upper.setKaiju(fighting:defeated:)`:
  - with no fight, the next Kaiju waits submerged;
  - in a fight, the Kaiju is surfaced;
  - a jaw hit shows `_hit` for 0.35 s;
  - beaten, it shows `_down` for 3 s.

  The jaw post and the KAIJU label draw clear when the art is there. The sprite sits 14 pt below the jaw's box centre
  so it stays under the roof's peak. The foot sprite rides the stomp post, so it pops up with the post's own scale
  animation. Physics unchanged.
- **Checks:**
  - Rules Lab: 327/0, rulesheet 18/18.
  - Robot runs: 45 and 26 shots, 0 stuck, 58 fps in the Simulator.
  - The voltjaw and apexRex scripts show surfaced → hit → defeated in the Simulator.
- **Known:** the pool reads a little like a plate (its glossy rim); could tone it down after Aaron sees it.
- **Next (per plan):** the clear plastic ramps, then the railgun, the scoop, the target banks, the pops and the spinner.

### G1 v4 (2026-12-26): clear plastic ramps, and the Kaiju pool fix (tag "T13 G1 v4"); committed
- **Ramps** (`Blender -b -P tools/kc_render_ramps.py -- floor.png floor_upper.png out_dir 64 Orbitron.ttf`, ~2 min).
  The geometry is rebuilt from the game's own ramp path (KcUpperLayout.rampPath) and height profile
  (KcRamp.heightAlong: rise 110 to 40, held to the apex 262, down to 12), sheared by the lean. Parts:
  - a clear floor, lightly tinted: Subway cool blue-grey, Mecha amber; alpha 0.24;
  - clear side walls 12 pt tall, alpha 0.16;
  - chrome wire rails on the wall tops and a lower pair inside;
  - chrome brackets every 90 pt where the ramp is up: a strap under the floor and two posts to the playfield;
  - a steel entrance flap;
  - decals on the floor: chevrons and the ramp's name in Orbitron.

  Two images per ramp, 3 px/pt, 1.8 MB in all: `kc_ramp_<subway|mecha>` at z 29.5 (over floor balls, under a riding
  ball; the floor, the city and the towers show through) and `_lo`, its soft shadow on the playfield at z −18.65.
- **Swift:** KcUpperTable.buildRamps clears the drawn tube and the SUBWAY/MECHA labels when the art is there, and
  places both sprites. The ride (the scene moves the ball along the path) is unchanged. A riding ball already casts
  its own shadow, offset by its height × the lean (KcBall), so it reads lifted off the floor.
- **Kaiju pool:** the pool now fades out toward its edge (a spherical-gradient alpha), so it soaks into the lair's
  ground instead of reading like a plate. The foam ring is gone and the ripples are darker and smaller. All 13
  head images were re-rendered.
- **Checks:**
  - Rules Lab: 327/0, rulesheet 18/18.
  - Drawn robot run: 38 shots, 37 drains, 0 stuck, 58 fps in the Simulator.
  - A ball seen riding the Subway ramp's turn, with the city showing through the plastic.
- **Not this round:** the railgun art (next with the scoop, the target banks, the pops and the spinner).

### G1 v5 (2026-12-26): the remaining upper toys rendered (tag "T13 G1 v5"); committed
- **Render** (`Blender -b -P tools/kc_render_toys.py -- floor_upper.png out_dir 48`, ~1 min). Every sprite has a
  normal map, is in the table's light and lean (the barrel is straight down, since it turns), and was shrunk to
  3 px/pt (450 KB in all):
  - **the railgun:** a gunmetal swivel base with chrome bolts and a cable; the barrel (copper coil rings, chrome rails,
    a muzzle) and a charged barrel (coils and conduit glow cyan, shown while a ball is loaded); a muzzle flash
    (additive, on firing);
  - **the Evac scoop:** a dark steel cup, chrome lip, pink ring;
  - **the Power Grid and Mecha standups**, each on its own segment, unlit and lit;
  - **the Reactor pops:** red skirt, steel body, a translucent blue cap with a reactor trefoil; lit for 0.12 s on each hit;
  - **the spinner:** six frames round its axle, animated per spin;
  - **the D-E-F lanes:** wire rollovers, with the round insert as their lamp;
  - **the Hex-Shield post:** a chrome post with a glowing hex cap, shown and hidden with the post.
- **Swift:** KcUpperTable.addToyArt clears each shape's fill and stroke and places the art. Moving toys (barrel,
  pops, hex) carry their art as a child. refreshLamps swaps the lit textures; flash() swaps the pop cap; the spinner
  plays its frames. Physics unchanged.
- **Checks:**
  - Rules Lab: 327/0, rulesheet 18/18.
  - Drawn robot run: 44 shots, 43 drains, 0 stuck, 58 fps in the Simulator.
- **Still plain shapes:**
  - the shooter lane's one-way launch gate (an orange line);
  - the two slingshots (flat filled triangles with posts, from the M1 grey box);
  - the text placards (EVAC, MECHA, POWER GRID, RAILGUN, APEX, the D/E/F letters).

  Proposed for G1 v6, with the clear-coat reflection from the RGB mask.

### G1 v6 (2026-12-26): the last graphics round (tag "T13 G1 v6"); committed
- **Placards printed in the bakes** (`python3 tools/kc_placards.py lower_base upper_base lower_out upper_out Orbitron.ttf`;
  the bases are the G1 v1 kc_upper.png and the committed kc_lower.png, kept in build/kc_g1v6/). EVAC, MECHA, POWER GRID,
  RAILGUN, APEX and the D/E/F letters are ink under the clear coat: a soft dark key line, the colour, a faint highlight.
  KcUpperTable.label() draws nothing once the upper art exists, so no floating labels remain.
- **Slingshots:** the baked smoky plastics now carry printed art (a dark skyline with lit windows over a cyan glow,
  an amber stripe along the kicking face), printed on the plastic's top (lifted 23·K) and clipped to it. The rubber,
  posts, plastic and screws were already rendered in the lower bake; the code shapes stay hidden (artBaked).
- **Launch gate:** rendered (`kc_render_toys.py … gate`): a steel flap on a chrome hinge rod with an amber edge
  strip, with a normal map; the orange line is cleared.
- **Clear coat:** kc_gloss.png (680×1415, 1 px/pt over the whole table) joins the upper bake's gloss mask with a
  lower one (coat everywhere, brightest on the inserts). The ball's mirrored reflection reads it with one tap at the
  ball's spot, so the reflection is strong on coated art and inserts and faint on metal. It's only on the ball's
  small mirror sprite, as the cost rules say.
- Physics unchanged. Rules Lab 327/0, 18/18; drawn robot run 40 shots, 0 stuck, 58 fps.
- **Nothing on the table is a plain shape now** except debug-only overlays and the HUD.

### H1 v1 (2026-12-26): How to Play (tag "T13 H1 v1"); committed
- **KcHowToPlay.swift** (Quest & Flipper's screen, Kc colours): opens from the menu and the pause card ("How to Play").
  An intro, a numbered map of the table (15 spots), then sections: the skill shot, the skyline shield, the railgun, the
  three Kaiju, Evacuation (and the hurry-up), Mecha Deployment, the extra ball, Omega Protocol, Protocol 2, the city's
  defences (hex shield and City Rebuild, kickback, ball save), and the multiplier and bonus. 14 goal pictures.
- **Pictures:** DEBUG `-playlab kaijucut -cameraMode topDown -kcPose <goal>` (KcTableScene.debugPose) sets the goal up
  with the real rules (topples, Rules Lab shots and setters), lets it settle, freezes it, and prints the camera
  (`KCPOSE cam`); `-kcPose` also hides the HUD and build tag. `-kcHowTo` opens the screen at launch.
  `python3 tools/kc_howto_goals.py <poses> <out>` draws the gold shot paths, numbers and rings and saves
  kc_goal_*.jpg and kc_howto_map.jpg (~900 px, 140–255 KB each) into GreyInvasionPinball/KaijuCut/.
  Poses: map skill towers jaw railgun voltjaw apex second evac mecha omega protocol2 lanes hex.
- Rules Lab 327/0 (the rules are untouched).

### H1 v2 (2026-12-26): lab hooks and the railgun double load (tag "T13 H1 v2"); committed
- **Lab hooks** (the lab thread's build/kc_lab/kc_hooks.py, read first): `private` dropped on the KcTableScene members
  KcLab reads; DEBUG `var lab: KcLab?` with event, banner, silent-sfx, speed and update hooks; `KcLab.startIfLaunched`
  in KcTableView's DEBUG onAppear; five game random calls take `using: &labRandom` (the system generator in normal
  play). KcLab.swift (DEBUG-only) sits in KaijuCut/. Note: `-playlab kaijucut` now starts the lab's robots unless
  `-kcRules` is given, so `-kcPose` / `-kcAutoPlay` runs need a guard there.
- **Release build fix:** KcUpperTable.debugToppling (read by KcRules) was declared inside `#if DEBUG`, so Release
  didn't compile since M7 v1; it is declared in every build now (always false in Release).
- **Railgun double load** (the lab's first robot games: a ball stuck for good at (69, 617)): the subway portal checked
  only `railgunBall == nil`, missing a ramp ball already riding in, so both loaded and the second was dropped in the
  breech. The portal now checks `railgunBusy`. The ramp feed, the mecha crossover and Omega's feed already did; the
  skill shot's charge goes through the ramp's check. New Rules Lab script `railgunRace` (a ball dropped on the portal
  the moment a ramp ball rides in): failed before the fix (a ball left still), passes after.

### T1 v1 (2026-12-26): stuck spots and the railgun's weight (tag "T13 T1 v1"); committed
The lab's 60-game runs at H1 v2: 60% of intermediates reached Omega Protocol (the brief: 5–15%; Table 12: 17%), the
railgun made about 17 of 21 jaw hits, and median ball times were 34 / 119 / 210 s.
- **KcTuning.swift (new):** every balance knob in one place, read when used, overridable in Debug with `-override`:
  `Kc.railgunDamage` 1 (was 2), `Kc.railgunEvery` 4 (was 3), `Kc.railgunReset` 1 (the count starts again when a Kaiju
  surfaces; was 0), `Kc.railgunKills` 0 (the railgun can't take the last HP; was 1), `Kc.ballSave` 10 s (was 14),
  `Kc.kickbackGrids` 2 (Power Grids to relight the kickback; was 1). The old build is
  `Kc.railgunDamage=2,Kc.railgunEvery=3,Kc.railgunReset=0,Kc.railgunKills=1,Kc.ballSave=14,Kc.kickbackGrids=1`.
- **The railgun:** a jaw shot is "RAILGUN HIT" (1 HP; a Power Surge adds 1). At 1 HP it does nothing but score:
  "RAILGUN · <name> 1 HP · FINISH IT THROUGH A CHANNEL". The ramp count banner reads `SUBWAY RAMP n/3`.
- **Kickback:** after it fires, the first Power Grid says `KICKBACK 1/2`, the second `KICKBACK LIT`. Reset per game.
- **Stuck spots:**
  - (480, 791) and (88, 824) / (137, 826): balls found inside the closed islands (behind the Mecha bank; above the
    Evac scoop). No way in was found in the flight files (the ball is already there at the window's start), so a ball
    lying still inside either island's outline for 0.6 s is put back in front of it, rolling away (KcUpperTable
    `freeTrappedBalls`, as Grey Invasion's fighter bank).
  - (238, 986): a ball on a standing tower's roof behind it, boxed in by the side wall and the divider. Towers now
    rise only while the whole chamber is empty (they checked only their own channel), and a ball still on a standing
    tower's roof for 0.8 s is kicked up and over toward the nearest fallen tower's channel.
  - (450, 285) + (461, 257): two balls locked in the right inlane in multiball. Two or more still at either inlane's
    bend for 1 s: all but the lowest are pushed back up the lane (Grey Invasion's Lab v10 fix; KcTableScene
    `freeInlaneJams`).
  - Gap check (tools/kc_checks.py): 0 wedges (the geometry is unchanged).
- **Rules Lab:** 7 scripts updated for the new values (kickback, railgun, railgunLoad, railgunStates (now also
  "can't kill" and the channel finish), skillShot, surgeRailgun, tideAfterRailgun) and a new `railgunReset`:
  352 passed, 0 failed across 41 scripts; rulesheet 18/18.
- **Drop test** (150 drops): the Mecha corner 0 (was 4 of 300). Left: 2 drops placed inside tower R's own slot rest at
  (368, 946) (not seen in games), and 1 in the plunger lane (normal).
- How to Play text and the rulesheet (KC-PRG-02, KC-SAV-01, the Power Grid) carry the new numbers.

### T1 v2 (2026-12-26): solid islands and towers; the railgun finisher (tag "T13 T1 v2"); committed
The lab's replay at T1 v1 (beginner / intermediate / expert): Omega 0 / 7 / 5%, one Kaiju beaten 2 / 38 / 57%, median
ball time 28 / 68 / 139 s, no stuck balls. Experts stalled on the last HP (about 1.4 channel hits a game). The lab also
traced how balls got into the islands: fast shots (1,500–2,800 pt/s, 12–24 pt a step, 3+ balls) through the Mecha face.
- **Solid islands:** each island is filled with static convex polygons behind its thin edges (right: one quad with its
  face 2 pt behind the Mecha targets, so their edges still take the hit and score; left: three quads round the Evac
  scoop's pocket, which stays open). The towers are solid blocks, not edge loops: two drop-test balls lay inside
  tower R's outline at (368, 946). The balls already had usesPreciseCollisionDetection. The Power Grid strip to the
  side wall (2.5–9.7 pt, the plunger lane behind it) can't hold a ball and is left as it was. The T1 v1 rescue stays as
  a backstop (now tested against the solid pieces, so a ball in the scoop's pocket is never moved), and its comment says
  what the cause was. Gap check: 0 wedges.
- **The railgun finisher** (KcTuning): a railgun the subway portal loaded may land the last hit
  (`Kc.railgunKillsFromPortal` 1), and says `RAILGUN ARMED · FINISHER` as it loads in a fight. A ramp-loaded one still
  can't (`FINISH IT THROUGH A CHANNEL`). `Kc.railgunKills` 1 still lets every railgun finish.
- **The first Kaiju:** on Tidebreaker in Protocol 1 any railgun shot may finish (`Kc.firstKaijuEasyFinish` 1). Chosen
  over "Tidebreaker 3 HP with the first tide skipped": one rule, and the fight plays as the rulesheet has it.
- The railgun insert's chase (one ramp from loading) followed the old 3 (`== 2`); it reads `railgunEvery − 1` now.
- **New Rules Lab scripts:** `fastShots` (600 balls at 1,500–3,000 pt/s straight at the Mecha face, the Evac faces and
  scoop walls and the standing towers' fronts, 6+ in play; a ball seen inside a solid or a standing tower counts as
  through; expects 0), `railgunNoKill`, `railgunFinisher`, `firstKaijuFinish`; `railgunStates` now finishes
  Tidebreaker with the railgun.
- How to Play and the rulesheet (KC-PRG-02) carry the new rules.
- **Results:** fastShots alone, 5 seeds × 600 (`-override Kc.fastSeed=n`): 0 through. In the first full run 1 of 600 got
  in (the flight file starts after it, so the spot is unknown). Likely cause: a tower rising on the tide while a ball
  flew at it (~20 pt a step at 2,500 pt/s, outside the rise check one step, inside the risen tower the next). Towers now
  also wait for any ball within 60 pt in front of them. Then the full run: 367 passed, 0 failed across 45 scripts,
  rulesheet 18/18. Two scripts that load the railgun through the portal in a fight (portalBusy, skylineChannels) now
  expect `RAILGUN ARMED · FINISHER`.
- The first fast-shot run (14 "through" at (118, 831)) was a harness bug: the starts were on the closed side of most
  faces, so balls began inside the solids. Fixed before the results above.

### T1 v3 (2026-12-26): the roof escape, Apex Rex, beginners (tag "T13 T1 v3"); uncommitted
The lab's replay at T1 v2 (beginner / intermediate / expert; Table 12): Omega 0 / 12 / 25% (0 / 17 / 80), one Kaiju
beaten 5 / 70 / 88% (32 / 75 / 92), all three 0 / 23 / 30%, median ball 23 / 77 / 136 s. One ball went up the right
orbit at ~2,900 pt/s and left the table through the arch near (473, 1270).
- **The wall guard** (KcTableScene `guardOuterWall`, after every physics step): each floor ball's move is checked
  against the outer wall from y 700 up (the arch, both upper sides, the shooter lane's outside). A move that crossed it
  outward is put back at the crossing, 1 pt inside, and bounces off as from the rail. Why not only thicker walls: a step
  is 1/120 s on a phone but 1/60 s in the Simulator, so 3,000 pt/s is 25–50 pt a step, and SpriteKit's precise
  collision didn't stop such balls against static bodies: the fast-shot test saw them cross both the thin edge and a
  40 pt solid rind in one frame.
- **The rind:** 40 pt of static convex quads outside that wall, as a second line.
- **Mecha targets are solid blocks** (10 pt deep, still targets; the island's solid right behind), and the island walls
  that a solid backs are drawn only. A thin edge in front of a solid was a trap of its own: a fast ball whose centre
  crossed the edge was held between the two at speed 0 (the test caught one at (430, 788)).
- **Apex Rex 4 HP in Protocol 1** (`Kc.apexHP`, was 5). Picked over a stomp-time centre-channel bonus or an earlier foot
  drop: one number, every route to the jaw gains, nothing new to learn. Protocol 2+ keeps 5 + the bonus.
- **Beginners:** the game's first ball has a 15 s save (`Kc.ballSaveFirst`; later balls 10 s), and Tidebreaker's tide
  skips the first hit of each fight (`Kc.tideSkipFirst`): `THE TIDE HOLDS BACK · HIT IT AGAIN`, the channel stays open.
- **fastShots** now fires 900 balls, a third of them up both orbits at 2,000–3,500 pt/s, and also requires 0 escapes
  (a ball beyond the outer wall's line by more than 8 pt). A ball counts as "through" only when inside a solid for 3
  checks running (one step's overlap at the moment of contact is the physics, not a way in). New scripts
  `ballSaveFirst`, `tideSkipFirst`; `shield`, `tideAfterRailgun`, `bonus`, `apexRex`, `ballSaveTimeout` updated.
- **Results:** fastShots on 8 seeds × 900 (7,200 shots, 2,400 up the orbits): 0 escapes, 0 through; the wall guard put
  back 9 orbit balls near (512–518, 1207–1211), the arch's right shoulder. One more "through" was a test shot that
  started overlapping the Evac island; the test now starts clear of the solids. The first-ball save reads
  `game.ball == 1` (newGame calls newBall right after reset). Full Rules Lab: 389 passed, 0 failed across 47 scripts,
  rulesheet 18/18.

### T1 v4 (2026-12-26): Apex 5 HP again, the wall guard all the way down, a firmer roof rescue (tag "T13 T1 v4"); uncommitted
The lab's replay at T1 v3: Omega 0 / 28 / 18% (intermediates overshoot), so Apex Rex goes back to 5 HP; the 15 s
first-ball save and the tide skip stay. A ball left through the left outlane wall near (20, 315), and a ball on tower
L's roof at (200, 986) was nudged 21 times in 35 s.
- **The wall guard** now covers every outer wall, the full height: the outer wall, the right playfield wall (the
  shooter lane behind it) and the lane's lower wall, and a crossing either way is put back on the side the ball came
  from (so no ball crosses between the lane and the playfield either).
- **Roof rescue:** the first kick is 480 sideways and 520 up (`Kc.roofKickX`, `Kc.roofKickY`; was 210 / 340), toward
  the nearest fallen tower's channel. A ball back on a roof within 5 s is set down in the plaza in front of that tower,
  rolling down at 250.
- **fastShots** also fires a sixth of its 900 balls hard down the outlanes into their outer walls (2,000–3,500 pt/s,
  15°–50° off the wall), and an escape is now any ball outside the whole outer wall's outline.
- **Results:** fastShots 6 seeds × 900: 0 escapes, 0 through; the guard put back 26 balls (outlane walls near y 220,
  the arch's right shoulder near (515, 1209)). Rules Lab 389 passed, 0 failed across 47 scripts, rulesheet 18/18.
- **The subway ramp (read only, not changed):** see the report in HANDOFF / the lab thread: the left ramp's mouth
  narrows from 79 pt at y 800 to 57 pt at the entry line (y 860), between the vertical outer wall at x 153 and the
  plaza wall slanting in from (234, 795) to (184, 930). A shot up-left at ~106° clips x 153 before it reaches y 860
  and comes straight back (Shot Lab inlane sweep: right flipper, flip point 47.8, back down at 986 pt/s from x 152).

### T1 v5 (2026-12-26): the ramp mouths (tag "T13 T1 v5"); uncommitted
The lab: of 1,295 missed expert subway-ramp aims, 13% were heading at the mouth, and 109 of those turned back off its
right lip (the nose post at (234, 795)), about a dozen at y 860.
- **A front line for each mouth** (KcUpperTable `mouthEntry`, `Kc.mouthY` 772, 0 turns it off): a ball crossing y 772
  going up (> 250 pt/s), whose line reaches y 800 between the lips (x 160–226; mirrored 342–408 for the Mecha ramp),
  starts the ride there, before it can touch the nose post or the x 153 wall. Skyline shots (past x 226) aren't
  taken. No wall moved, so the art and the gaps are as they were (kc_checks: 0 wedges); the y 860 line stays.
- **Shot Lab inlane sweep, before → after:** subway ramp (right flipper) 3 → 4 flip points of ~117 (direct 1 → 2:
  43.7 and 45.7, launch 99°–103°; 65.2 and 68.0 via the sling as before); Mecha ramp (left flipper) the same, 3 → 4.
  The next point out (47.8, 106°) crosses y 772 left of the mouth and comes off the Evac island: aim, not the lip.
- fastShots 3 seeds × 900: 0 escapes, 0 through. Rules Lab 389 / 0 across 47 scripts, 18/18.
- **Cradle (read only):** ball restitution 0.1, friction 0.1, linear damping 0.05, angular damping 0.1, rotation on,
  mass 0.08; flipper restitution 0.3, friction 0.4, mass 2, damping 0, pinned; a held flipper within 0.01 rad of its
  stop is left to SpriteKit. A rolling ball on the raised face loses almost nothing per rock (0.05 damping, no rolling
  resistance). The suggestion for later: a cradle damper (a ball touching a held, stopped flipper below ~80 pt/s
  loses ~8% speed per step), settling in ~1–2 s without touching flips or the feel of shots.

### T1 v6–v7 (2026-12-26): cradle damper (off), solids push a ball out (tags "T13 T1 v6", "T13 T1 v7"); uncommitted
- **Cradle damper** (KcFlipper `dampCradle`, `Kc.cradleDamp`): a ball under 80 pt/s touching a held flipper at its
  stop loses that share of its speed per 1/120 s. **Off (0) by default until Aaron decides**; 0.25 is the value that
  settles a catch in 1–2 s. The DEBUG `cradleSettle` script times it (off: 7.9–9.1 s; 0.08: 3.4–4.2 s; 0.25: 0.6–1.9 s).
- **Push-out** (KcUpperTable `pushOutOfSolids`, every physics step): a floor ball whose centre is inside an island
  piece, a Mecha target block or a standing tower is put back out at once by the face nearest where it was the step
  before, onto open floor (fastShots seed 44 had held one at (439, 791) in a Mecha block). Every push-out seen left by
  the front face.
- fastShots with the seed really passed (`-override "Kc.fastSeed=n"` quoted: zsh doesn't split a variable, so the
  earlier seed runs were the default seed): seeds 11, 44, 88, 22, 66 all 0 held, 0 escaped (3–5 push-outs each).
- Shot Lab inlane sweep: each ramp 4 flip points (2 direct), as at v5. Rules Lab 391 / 0 across 48 scripts, 18/18.

### T1 v8 (2026-12-26): Apex Rex's foot lifts by itself (tag "T13 T1 v8"); uncommitted
The lab: experts stall at Apex Rex; his foot was up for 68%+ of the fight, and aimed portal shots against him went in
5 of 35 (95 of 96 on the first two Kaiju). The foot now lifts by itself 8 s after each stomp (`Kc.stompFootTime`;
0 = the old way, up until the Mecha bank): `APEX REX STEPS BACK · PLAZA OPEN`, no score. The Mecha bank still knocks it
down sooner, for the 25,000. The next stomp is stompEvery (18 / 12 / 9 s by Protocol) after either. New script
`stompFootTime`; Rules Lab 401 / 0 across 49 scripts, 18/18. The cradle damper stays off.

### T1 v9 (2026-12-26): two stuck-ball fixes (tag "T13 T1 v9"); uncommitted
The lab at v8: experts reach Omega 15% → 32%, intermediates 17% → 18%; the foot change stays.
- **The wall guard puts a ball down clear** (`guardSpotClear`: not in or touching the railgun base, an island / target
  solid or a post): if the spot 1 pt inside the crossing isn't clear, it steps back along the ball's path in 3 pt steps
  toward where it was, else puts it where it was (the lab: one put back at (68, 625), inside the railgun base, ~6 s).
  The railgun base (a closed edge loop) is also in the push-out list now, so a ball inside it by any route is freed
  (never the railgun's own ball).
- **Inlane jam rescue** reaches y 500, both sides (was 232–304; the lab: two balls side by side at (474, 476) and
  (447, 463) for 5 s).
- New scripts `guardRailgunBase` (a ball crossing the wall beside the base: put back at (74, 648), clear) and
  `inlaneJamTop` (the lab's two balls, right then mirrored left: both freed in ~1 s). fastShots seeds 11, 44, 88, 22, 66:
  0 held, 0 escaped. Rules Lab 406 / 0 across 51 scripts, 18/18.

### T1 v10 (2026-12-26): the cradle damper on (tag "T13 T1 v10"); uncommitted
Aaron chose "Yes, add it": `Kc.cradleDamp` 0.25. `cradleSettle` at the lab's fixed 1/120 s steps: a 400 pt/s catch lies
still in 2.4 s, a 700 pt/s one in 1.9 s (off: 8.5 s); at the Simulator's own 60 Hz, 0.6 / 1.9 s. 0.35 and 0.5 give the
same 2.4 s: what's left is the ball's slow roll down to the pivot, not the rocking. The script asserts within 3 s.
Shot Lab inlane sweep: each ramp 4 flip points (2 direct), unchanged; outcome counts within ±2 of v7's sweep. Rules Lab
404 / 2 across 51 scripts: the 2 were `cradleSettle`'s first limit (2 s); with the 3 s limit it passes on its own.

### T1 v11 + v12 (2026-12-26): Evac scoop funnel; the cradle damper takes only the bounce (tag "T13 T1 v12"); uncommitted
- **v11, Evac scoop** (the lab: an 8 ms window from a trapped ball). `KcUpperTable.scoopFunnel`: a line `Kc.scoopFunnel`
  (20) pt in front of the mouth. A ball crossing it going in (> 60 pt/s by its speed before the step) whose line meets
  the mouth, or up to `Kc.scoopLip` (10) pt past either lip, goes into the scoop. Pocket, walls and art unchanged.
  A ball the funnel took never touched the scoop's sensor, so its eject (from the sensor's centre) was caught again
  at once (`scoopQueue`, `evacMultiball` failed): an ejected ball is now ignored by both for 0.3 s (`scoopQuiet`).
  Shot Lab, trapped ball: the scoop's window 0.879–0.907 s, 28 ms (v10: one 8 ms step). DEBUG `fireAt` traces one shot.
- **v12, cradle** (Aaron on v10: the ball "barely even moves back down the flipper"). `KcFlipper.dampCradle` now
  takes only the speed along the face's normal; the roll along it and the spin are untouched (`Kc.cradleDamp` 0.25).
  Measured per 1/120 s step (`build/kc_lab/cradle12/`), 400 and 700 pt/s catches, both flippers: lands 0.75 / 1.70 s,
  last hop off the face 0.91 / 1.70 s, reaches the base (≤ 15 pt from the pivot) 1.04 / 1.70 s — the same with the
  damper off. It then rocks in the V between the raised flipper and the inlane guide, up to ~35 pt up the face, and
  lies still 10 pt from the pivot after 6.7–7.2 s (off: 8.2–8.4; 0.5: 6.2–6.7). That rocking is along the face, so
  it's left alone. `cradleSettle` now checks the base within 2 s, rest within 20 pt of the pivot, still within 9.5 s.
- Checks: inlane sweep flip points unchanged (4 a ramp, 2 direct); gap check 0 wedges; fastShots 5 seeds × 900,
  0 through, 0 escaped; Rules Lab 410 / 0 across 52 scripts, rulesheet 18 / 18.

### T1 v13 (2026-12-27): the home card picture (tag "T13 T1 v13")

- Aaron: "I didn't see a table image for Kaiju on its card."
- kc_lab_thumb (Assets.xcassets/KcArt, 420×750 PNG, the same spec as neon_lab_thumb and nta_lab_thumb): the whole table from a `-kcPose map` capture in the Top-Down camera (build/kc_t1v13), cropped to the screen's full width, world y 146–1302.
- LabHome.swift, Table 13's lines only: thumbnail "kc_lab_thumb"; the blurb and tags no longer say it is being built (tags: Same brief as Table 12, Built by Claude, Toppling towers, Three Kaiju, Rules Lab).

### Running builds and labs on the shared Mac (2026-12-28)

The Mac froze on 28 Dec from too many runs at once. Every later round follows these rules:
- Start nothing new while the load average (`uptime`) is above 8. Check memory (`memory_pressure`) before each run, run at most 2 games at once, and shut down any simulator you start.
- Simulator build: put `python3 tools/lab_load.py build` straight in front of the xcodebuild command, from the repo root, with no quotes and no `cd … &&` inside it. If a build is already running, let it finish; never start extra builds in parallel.
- Mac-runner build: `tools/play_mac/build.sh build/<your folder>/mac`, with nothing in front, because it takes the lock itself. Then run with `PLAY_MAC=<that folder> SKIP_BUILD=1`, plus `ON_MAC=1` for the Shot, Stuck, Sling, rules and readiness tools.
- shotlab_run.sh, playlab_run.sh and lab_health.py don't lock the builds they start: build first as above, then run them with `SKIP_BUILD=1`.
- "Not started: <reason>" from the lock means try again later. Don't work around it.
- Table 12's Rules Lab on the Mac: `ON_MAC=1 PLAY_MAC=<folder> SKIP_BUILD=1 RULES_SCRIPT=all tools/shotlab_run.sh kaiju ruleslab` (without RULES_SCRIPT=all it runs only calibrate).
