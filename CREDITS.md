# Pinball Lab — credits

Pinball Lab by Aaron Tilley, built with Claude, in Swift, SwiftUI and SpriteKit. Shown in the app from the home screen's Credits button (LabCreditsView in LabStory.swift); each table also keeps its own credits screen.

## Shared

| Asset | File | Source | License |
|---|---|---|---|
| App icon (flask, pinball, orbit ring) | Assets.xcassets/AppIcon.appiconset/AppIcon.png | Drawn for Pinball Lab (tools/art_lab_icon.py) | Original, no license needed |
| Orbitron font (variable) | Orbitron.ttf | Matt McInerney, Google Fonts (github.com/google/fonts, ofl/orbitron) | SIL Open Font License 1.1 |
| Mechanical pinball sounds: flippers, bumpers, slings, standups, drops, rollovers, spinner, holes, kick-out, bank reset, plunger, knocker, gears, ball bounce and roll (29 kit_*.wav) | KitSounds/ (played by KitSound.swift) | "Pinball Machines" by C.A. Sound, bought from Sonniss by Aaron Tilley (2026-12); cut, resampled and levelled by tools/sfx_kit.py from his picks | Royalty-free licence; the raw library is not redistributed (`PINBALL MACHINES/` is gitignored) |

## Table 01 · Orbit Pinball

| Asset | File | Source | License |
|---|---|---|---|
| Planets, asteroids, wormhole ring, stars, nebula, ball | Assets.xcassets/OrbitArt (orbit_*) | Kenney (kenney.nl): Planets and Space Shooter Remastered | CC0 1.0 (public domain) |
| Sound effects (13 orbit_sfx_*.wav) | OrbitSounds/ | Kenney (kenney.nl): Sci-fi Sounds and Impact Sounds | CC0 1.0 (public domain) |

## Table 02 · Grey Invasion

| Asset | File | Source | License |
|---|---|---|---|
| Playfield, ball, shadow and all table art | playfield.png, ball.png, ballshadow.png, … | Drawn for this table (tools/*.py in the Project) | Original, no license needed |
| Sound effects (28 sfx_*.wav) | Sounds/ | Kenney (kenney.nl): Sci-fi Sounds 1.0 and Impact Sounds; converted, trimmed and levelled by tools/make_sfx.py | CC0 1.0 (public domain) |
| Grey Invasion's original icon (no longer the app icon) | tools/art_icon.py | Drawn for this table | Original, no license needed |

## Table 03 · Cthulhu Rising

| Asset | File | Source | License |
|---|---|---|---|
| Table art (lower table, flippers, plunger) | Assets.xcassets/CthArt (cth_*) | Modelled and rendered in Blender for this table (tools/cth_floor_lower.py, cth_render_lower.py, cth_render_parts.py) | Original, no license needed |
| Cinzel font (lettering printed in the table art; the font file isn't bundled) | — | The Cinzel Project Authors, Google Fonts (github.com/google/fonts, ofl/cinzel) | SIL Open Font License 1.1 |
| Sound effects: bells, gongs, chants, the rumble, Cthulhu's roar and squelches; the Awakening drone loop | CthSounds/cth_sfx_*.wav, cth_loop_awakening.wav | Synthesized for this table (tools/cth_make_sfx.py, cth_make_loops.py) | Original, no license needed |
| Sound effects: flippers, bumpers, slings, targets, holes, gates, plunger (mixed into some of the above) | CthSounds/cth_sfx_*.wav | Kenney (kenney.nl): Impact Sounds; converted, trimmed and levelled by tools/cth_make_sfx.py | CC0 1.0 (public domain) |

## Table 04 · Monsoon

| Asset | File | Source | License |
|---|---|---|---|
| Desert storm watercolor (the playfield painting and the card picture) | Assets.xcassets/MonArt/mon_lower, mon_upper (+ _sketch), mon_lab_thumb (tools/mon_floor.py, mon_lab_thumb.py) | Generated with ChatGPT (OpenAI) from Aaron Tilley's description | AI-generated for this table; OpenAI's terms of use assign the output to the user |
| Table art and parts (cabinet, rails, guides, slings, storm-cloud bumpers, saguaro targets, flippers, spinner) | Assets.xcassets/MonArt/mon_* | Modelled and rendered in Blender for this table, with a watercolor and pencil pass (tools/mon_render_lower.py, mon_render_table.py, mon_watercolor.py, mon_upper_art.py, mon_render_parts.py, mon_parts_sketch.py, mon_render_flippers.py, mon_render_flipper_upper.py, mon_render_spinner.py) | Original, no license needed |
| Cinzel font (lettering printed on the apron; the font file isn't bundled) | — | The Cinzel Project Authors, Google Fonts (github.com/google/fonts, ofl/cinzel) | SIL Open Font License 1.1 |
| Sound effects: thunder, raindrops, rain, brush washes, chimes, sand, the helix whir (mixed into most) | MonSounds/mon_sfx_*.wav | Synthesized for this table (tools/mon_make_sfx.py) | Original, no license needed |
| Storm bed loops: desert wind and cicadas, distant thunder, rain, birds after the storm | MonSounds/mon_loop_*.wav | Synthesized for this table (tools/mon_make_loops.py) | Original, no license needed |
| Sound effects: flippers, slings, gates, spinner, holes, kickback, plunger, standups, captive ball, diverter | MonSounds/mon_sfx_*.wav | Kenney (kenney.nl): Impact Sounds; converted, trimmed and levelled by tools/mon_make_sfx.py | CC0 1.0 (public domain) |

## Table 05 · The Lamplight

| Asset | File | Source | License |
|---|---|---|---|
| Table art (floor painting with the rug, fireplace, loft and kettle lane; cabinet, rails, guides, slings) | Assets.xcassets/LmpArt/lmp_lower, lmp_upper | Painted and rendered in Blender for this table (tools/lmp_floor_table.py, lmp_floor_upper.py, lmp_rug.py, lmp_bake_table.py, lmp_split_table.py); the rug is an original design in the style of a reference photo Aaron shared | Original, no license needed |
| Sound effects: the shop door's bell, teacup clinks, the till, pages, the fire, chimes, the cat's meow, purr and swat | LmpSounds/lmp_sfx_*.wav | Synthesized for this table (tools/lmp_make_sfx.py) | Original, no license needed |
| Sound effects: flippers, slings, the post, gates, spinner, holes, plunger, fire-screen clank, cat flap, dumbwaiter (mixed into some) | LmpSounds/lmp_sfx_*.wav | Kenney (kenney.nl): Impact Sounds; converted, trimmed and levelled by tools/lmp_make_sfx.py | CC0 1.0 (public domain) |

## Table 06 · Orbit: Grand Tour

| Asset | File | Source | License |
|---|---|---|---|
| Earth's surface (land, oceans, ice) on the floor painting | tools/earthsrc/bmng.jpg (used by tools/tour_floor_lower.py) | NASA Earth Observatory, Blue Marble: Next Generation (Reto Stöckli, NASA GSFC); 5400 × 2700 copy from the matplotlib basemap-data package | NASA imagery, public domain (credit NASA requested) |
| Clouds, the hurricane, Andromeda (M31, M32, M110), the Whirlpool, the Sombrero, the constellations (real star positions), the planets and the rest of the floor painting | tools/earthsrc/clouds.png; tools/tour_floor_lower.py, tour_cloud_map.py, tour_sky_fx.py | Painted procedurally for this table; the hurricane and Andromeda follow reference photos Aaron shared (looks only, no pixels used) | Original, no license needed |
| The ball (dark polished steel) | Tour/tour_ball.png | Rendered in Blender for this table (tools/tour_bake_ball.py) | Original, no license needed |
| Space sounds: liftoff, Mission Control chatter, stop stingers, visited / lost, jackpots, ramp, orbit, lanes, ball save, drain (tour_sfx_*.wav) and the background bed (tour_bed_*.wav) | Tour/tour_sfx_*.wav, Tour/tour_bed_*.wav | Synthesized for this table (tools/tour_make_sfx.py: FM lasers, ring modulation, filtered noise) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 07 · CHOMP! The Terror of Calamity Island

A summer-shark-movie parody on a classic table's rules and layout, renamed; no film names, quotes, music or art are used.

| Asset | File | Source | License |
|---|---|---|---|
| Playfield floor (sand to deep water, boardwalk, rowboat, lifeguard towers, inserts, Snack Shack and Salty's signs, CHOMP! wordmark) | Assets.xcassets/ChompArt/chomp_floor | Drawn in code for this table (tools/chomp_art_floor.py) | Original, no license needed |
| Kevin (the shark in the boat) | Assets.xcassets/ChompArt/chomp_kevin | Drawn in code for this table (tools/chomp_art_kevin.py) | Original, no license needed |
| Card picture | Assets.xcassets/ChompArt/chomp_lab_thumb | A Simulator capture of the table | Original, no license needed |
| Shrikhand and Nunito fonts (lettering printed in the floor art; the font files aren't bundled) | tools/fonts/ | Google Fonts (github.com/google/fonts, ofl/shrikhand, ofl/nunito) | SIL Open Font License 1.1 |
| Beach sounds: steel drums, ukulele, marimba, whistles, gulls, splashes, the wave whoosh, Biscuit's bark, jackpots and fanfares (chomp_sfx_*.wav) and the surf bed (chomp_bed_*.wav) | ChompSounds/ | Synthesized for this table (tools/chomp_make_sfx.py, chomp_make_bed.py) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 08 · Neon Labyrinth

| Asset | File | Source | License |
|---|---|---|---|
| The grid, walls, rooms, lamps and glow | NeonLabyrinth/ (SpriteKit shapes) | Drawn in code for this table | Original, no license needed |
| How to Play pictures and card picture | NeonLabyrinth/nl_howto_maze.jpg, nl_goal_*.jpg; Assets.xcassets/NeonArt/neon_lab_thumb | The table's own frames (tools/nl_pose_shots.sh, tools/nl_howto_goals.py) | Original, no license needed |
| Synth sounds: portal, breach, uplink, ramp, capture, switch, blip, drain, whoosh, Core (nl_sfx_*.wav) and the bed layers (nl_loop_*.wav) | NlSounds/ | Synthesized for this table (tools/nl_make_sfx.py) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 09 · Quest & Flipper

| Asset | File | Source | License |
|---|---|---|---|
| Playfield art, Treant, Knight and Witch, ghosts, wisps, lamps, bumpers, flippers and props (qf_*, qf2_*, qf3_*) | Assets.xcassets/QfArt/ | Generated for this table with SpriteCook (spritecook.ai), composed in code (quest/redesign/qf_bake_r4.py in the project files) | Generated for this project; SpriteCook terms |
| How to Play pictures and card picture | QuestFlipper/qf_howto_map.jpg, qf_goal_*.jpg; Assets.xcassets/QfArt/qf_lab_thumb | The table's own frames (tools/qf_pose_shots.sh, tools/qf_howto_goals.py) | Original, no license needed |
| Forest sounds (qf_sfx_*.wav) and the forest bed (qf_loop_forest.wav) | QfSounds/ | Synthesized for this table (tools/qf_make_sfx.py) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 10 · 9 to Alive

| Asset | File | Source | License |
|---|---|---|---|
| Floor art, props, signs and stairs (nta_floor_*.jpg) and zombie faces (nta_zombie_*.png) | NineToAlive/ | Drawn for this table (tools/nta_art_render.py, tools/nta_zombie_render.py) | Original, no license needed |
| How to Play pictures and card picture | NineToAlive/nta_goal_*.jpg; Assets.xcassets/NtaArt/nta_lab_thumb | The table's own frames (tools/nta_pose_shots.sh, tools/nta_howto_goals.py) | Original, no license needed |
| Theme sounds: stairs, groan, upstairs, whoosh, jackpot, drain, rotor (nta_sfx_*.wav) and the bed (nta_loop_bed.wav) | NineToAlive/ | Synthesized for this table (tools/nta_make_sfx.py) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 14

| Asset | File | Source | License |
|---|---|---|---|
| Table art (playfield, parts, lights) | Assets.xcassets/TxArt/ | Modelled and rendered in Blender for this table (tools/tx_render_house.py); people and small pieces drawn in code (tools/tx_draw_people.py) | Original, no license needed |
| Card and How to Play pictures | Assets.xcassets/TxArt/tx_thumb*, tx_howto_* | Simulator captures of the table (tools/tx_howto.py) | Original, no license needed |
| Double bass, piano, cello, trumpet and violin notes | TableX/Sounds/tx_*.wav | tonejs-instruments by Nicholas Brosowsky (github.com/nbrosowsky/tonejs-instruments), via the npm packages tonejs-instrument-contrabass, -piano, -cello, -trumpet, -violin; trimmed, levelled and resampled by tools/tx_make_sounds.py | Creative Commons Attribution 3.0 (credit required); npm packages MIT |
| All other sounds | TableX/Sounds/tx_*.wav | Synthesized for this table (tools/tx_make_sounds.py) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 15

| Asset | File | Source | License |
|---|---|---|---|
| Table art (playfield, parts, lights) | Assets.xcassets/TyArt/ | Modelled and rendered in Blender for this table (tools/ty_render_museum.py) | Original, no license needed |
| Card and How to Play pictures | Assets.xcassets/TyArt/ty_thumb*, ty_howto_* | Simulator captures of the table (tools/ty_howto.py) | Original, no license needed |
| Double bass, piano, trumpet and violin notes in the music | TableY/Sounds/ty_part_*.m4a, ty_rewind.wav | tonejs-instruments by Nicholas Brosowsky (github.com/nbrosowsky/tonejs-instruments), the same notes as Table 14, arranged and mixed by tools/ty_make_sounds.py | Creative Commons Attribution 3.0 (credit required); npm packages MIT |
| The tune, the drums, the vibraphone and all other sounds | TableY/Sounds/ty_*.wav, ty_part_*.m4a | Written and synthesized for this table (tools/ty_make_sounds.py) | Original, no license needed |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 16 · Window Seat

| Asset | File | Source | License |
|---|---|---|---|
| The machine, the building, its neighbours and all lighting | WindowSeat/ws_light.bin, ws_light.json | Modelled and path traced in Blender for this table (tools/ws_table.py, ws_table_sets.py, ws_print.py, ws_people.py, ws_render.py, ws_pack.py) | Original, no license needed |
| How to Play pictures and thumbnail | Assets.xcassets/WsArt (ws_*) | The table's own frames (tools/ws_howto.py) | Original, no license needed |
| Yellowtail font (the sign) | WindowSeat/ws_yellowtail.ttf | Astigmatic, Google Fonts (github.com/google/fonts, apache/yellowtail) | Apache License 2.0 |
| Oswald font (messages, menus) | WindowSeat/ws_oswald.ttf | Google Fonts (github.com/google/fonts, ofl/oswald), one weight of it renamed WsOswald | SIL Open Font License 1.1 |
| League Gothic and Limelight fonts (printed on the playfield only, not in the app) | in the rendered art | Google Fonts | SIL Open Font License 1.1 |
| Double bass, piano, trumpet, saxophone, trombone and cello notes | WindowSeat/Sounds/ws_part_*.flac, ws_sfx_*.wav | tonejs-instruments by Nicholas Brosowsky (github.com/nbrosowsky/tonejs-instruments), arranged and mixed by tools/ws_make_sounds.py | Creative Commons Attribution 3.0 |
| Vibraphone, drums, rain and other effects | WindowSeat/Sounds/ | Synthesized for this table (tools/ws_make_sounds.py) | Original, no license needed |

## Table 11 · The Naturalist

| Asset | File | Source | License |
|---|---|---|---|
| Journal page, pond, boardwalk, stations, pencil flippers and parts | Assets.xcassets/NatArt (nat_*) | Drawn by code for this table (tools/nat_art.py) | Original, no license needed |
| The 24 creatures | Assets.xcassets/NatArt (nat_c_*, nat_b_*) | AI-generated with SpriteCook (gpt-image-2), cut out by tools/nat_creatures.py | Generated on Aaron's SpriteCook account |
| How to Play pictures and thumbnail | Assets.xcassets/NatArt (nat_howto_*, nat_lab_thumb) | The table's own frames (tools/nat_howto.py) | Original, no license needed |
| Music, creature calls and effects | Naturalist/Sounds/ | Synthesized for this table (tools/nat_make_sounds.py) | Original, no license needed |
| Patrick Hand, Caveat Brush and IM Fell English fonts | Naturalist/Fonts/ (and lettered into the art) | Google Fonts (github.com/google/fonts, ofl/patrickhand, ofl/caveatbrush, ofl/imfellenglish) | SIL Open Font License 1.1 |
| Mechanical sounds | KitSounds/ (see Shared) | C.A. Sound "Pinball Machines" via Sonniss | Royalty-free licence |

## Table 13 · Kaiju Protocol: Claude Cut

| Asset | File | Source | License |
|---|---|---|---|
| Playfield, towers, Kaiju, ramps, flashers, inserts, ball and parts | KaijuCut/kc_*.png | Painted in code, modelled and rendered in Blender for this table (tools/kc_floor_*.py, kc_bake_*.py, kc_render_*.py) | Original, no license needed |
| How to Play pictures and thumbnail | KaijuCut/kc_goal_*.jpg, kc_howto_map.jpg; Assets.xcassets/KcArt/kc_lab_thumb | The table's own frames (tools/kc_howto_goals.py) | Original, no license needed |
| Orbitron lettering (printed in the art) | in the rendered art | Orbitron (see Shared) | SIL Open Font License 1.1 |
| Sounds | MonSounds/ (see Table 04) | Table 04 Monsoon's set: synthesized, and Kenney Impact Sounds | Original; CC0 1.0 |
