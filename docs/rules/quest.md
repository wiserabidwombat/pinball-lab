---
table: Quest & Flipper
slug: quest
prefix: QF
scene: GreyInvasionPinball/QuestFlipper/QfTableScene.swift
balls: HP-based (30 HP, 4 HP per drain)
---

# Quest & Flipper — Rulesheet

## Overview

*T9 M9 (2026-12-27) redesign:* one forest island with five shots (left orbit + Graveyard spinner, Old Road ramp, the Treant's clearing, the Hollow Log, right orbit), the East Lantern on its corner, 3 mushroom bumpers and 3 moon lanes in the glade; a short right orbit returns to the right inlane. Glowing lamp inserts show the lit shots (each shot's colour; the Witch's lantern purple), the monster's HP and the ball save / Knight's shield. Geometry: quest/redesign/qf_layout_r3.py; art: qf_bake_r4.py.

An HP-based roguelite pinball visit to the Haunted Forest (`QfRunState`: Knight starts with 30 HP, 1.0 ball strength, 4 HP lost per drain, T9 M8 v3; 0 HP ends the run). Impact speed × ball strength deals damage (`impactSpeed / 100 × strength`). Break the Treant's bark and fell the Treant, then hit the Lantern Witch once (T9 M8 v3) to open the **Forest Gate** exit on the Old Road ramp—then either escape with your HP and gold, or stay to fight the optional **Lantern Witch** boss for 50 gold.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points / Effect |
| :--- | :--- | :--- |
| `bark0`–`bark2` | 3 Treant bark drop targets | 500 each / 1,000 all down |
| `trunk` | Treant trunk bash plate (60 HP; Witch Stump lantern) | 500 / 25,000 felled + 25 gold |
| `eastLantern` | East Lantern target (Witch lantern #2) | 500 |
| `oldRoad` | Old Road ramp (escapes via Forest Gate when `exitLit`) | 3,000 |
| `well` | Old Well scoop (subway to left inlane; Witch lantern #0) | 2,000 |
| `log` | Hollow Log scoop (ejects to left flipper) | 2,000 |
| `spinner` | Graveyard spinner on the left orbit (builds Dig spins) | 100 × spins |
| `orbit` | Graveyard orbit (left orbit, round the arch) | 3,000 |
| `eastOrbit` | East orbit (right orbit, round the arch; T9 M9) | 3,000 |
| `bumper0`–`bumper2` | 3 mushroom bumpers in the glade (T9 M9) | sling points; every 10th hit +2 gold |
| `moonLane0`–`moonLane2` | 3 moon top lanes (T9 M9) | target points; lights a moon |

## Skill Shots

- **[QF-SKL-01]** *Moon Lanes* (T9 M9) — A ball rolling down one of the 3 moon lanes under the arch lights its moon (`MOON LANE · n/3`); each flipper press moves the lit moons along (lane change). All three lit = `FULL MOON`: +3 HP (up to max) and the multiplier rises, then the moons reset. `covers: moons`

## Core Progression & Modes

- **[QF-PRG-01]** *Treant Fight Opens Forest Gate* — Dropping all 3 `bark0`–`bark2` targets (`BARK BROKEN`) exposes `trunk`; dealing 60 HP damage fells the Treant (`TREANT FELLED`, +25,000, +25 gold); the Lantern Witch then rises holding the gate (`HIT HER TO OPEN THE GATE`), and her first hit or her banishing opens the Forest Gate (`THE FOREST GATE OPENS`, T9 M8 v3). `covers: treant`
- **[QF-PRG-02]** *Escaping Through the Forest Gate* — When `exitLit` is true, making `oldRoad` diverts the ball into the Forest Gate (`THE FOREST GATE`) and ends the visit cleanly (`YOU LEAVE THE FOREST`) preserving remaining HP and gold. `covers: escape`
- **[QF-MOD-01]** *Wisps in the Glade* — Hitting any of the 3 drifting Wisps bursts it (+500, +5 gold). (The upper flipper and diverter were removed in the T9 M9 redesign.) `covers: wisps`
- **[QF-MOD-02]** *Haunt Ghost & Drifting Ghost* — Hitting the Haunt Ghost while visible (20 HP, +10 gold) or passing through the Drifting Ghost while visible (15 HP, +10 gold) banishes them. `covers: plungeGhostRoots`
- **[QF-MOD-03]** *Treant Roots Grab & Knockback* — During the Treant fight, Roots rise on the right sling: slow balls are grabbed and held (`THE ROOTS GRAB YOU`), fast hits knock them back (`ROOTS KNOCKED BACK`). `covers: plungeGhostRoots`
- **[QF-MOD-04]** *Scoops & Graveyard* — `well` searches and subways to the left inlane; `log` searches and ejects to the left flipper; `spinner` builds Dig spins; `orbit` scores Graveyard Orbit. Each search spot finds one thing per visit (`QfLoot`, T9 M6): the log's first catch (herb +5 HP or 10 gold), the Graveyard at 25 dig spins (herb +10 HP or 25 gold), the well's first catch (gear not yet owned: Bark Shield, Lantern Ball, Iron Ring, Moth Charm; else 40 gold) — `… · FOUND …`, then `… · SEARCHED`. `covers: calibrate`

## Multiballs

- *(None in Haunted Forest — single-ball roguelite visit.)*

## Wizard Mode

- **[QF-WIZ-01]** *Lantern Witch Boss Start & Damage* — After felling the Treant, the optional Lantern Witch (60 HP) rises (`THE LANTERN WITCH RISES`), hiding in one of 3 lanterns (`well`, `trunk`, `eastLantern`); hitting her active lantern deals damage (`WITCH −…`) and makes her flit. `covers: witch`
- **[QF-WIZ-02]** *Gravestone Sink & Witch Banishment* — Hitting the pop-up center Gravestone sinks it to clear the Stump lane; reducing the Witch to 0 HP banishes her (`LANTERN WITCH BANISHED`, +150,000 since T9 M9 v5, +50 gold) and regrows a new Treant. T9 M7: the table then pauses on a pick of 1 of 3 run perks (`QfPerks`: Vigour +10 max HP, Might +25% strength, Thick Hide armour +1, Fortune +50% monster gold, Second Wind full heal); robots and the Rules Lab skip the pick. `covers: witchBanish`

## Saves, Extras & Specials

- **[QF-SAV-01]** *HP Drain & Game Over* — Draining costs `max(1, drainDamage - armour)` HP (4 HP for default Knight, T9 M8 v3) and serves a new ball until HP reaches 0 (`THE FOREST TAKES YOU`). `covers: drainAndTilt`

- **[QF-SAV-02]** *Ball Save & the Knight's Shield* (T9 M8) — For 10 s after each launch (T9 M8 v4; was 6) (+5 s with the Long Save perk) a drain is free (`BALL SAVED`); the Knight's first drain of each visit costs no HP (`THE KNIGHT'S SHIELD HOLDS`). `covers: drainAndTilt`
- **[QF-RUN-01]** *Elite Visit* (T9 M8) — A visit from the map's Haunted Grove: monster HP ×1.5, monster gold ×2, the status line starts `ELITE ·`. (Run map only; not covered by the Rules Lab.)

## Bonus, Multipliers & Tilt

- **[QF-NEG-01]** *Bark Guards Trunk* — Hitting `trunk` while any `bark0`–`bark2` target is still up shows `THE BARK HOLDS` and deals 0 damage to `treantHP`. `covers: guards`
- **[QF-NEG-02]** *Empty Witch Lantern* — Hitting an unlit lantern during the Witch fight deals 0 damage and announces which lantern she is in. `covers: guards`
- **[QF-NEG-03]** *Tilt Disables Flippers* — Exceeding nudge warnings tilts the ball until the next serve. `covers: drainAndTilt`
