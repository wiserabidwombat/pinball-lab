---
table: Quest & Flipper
slug: quest
prefix: QF
scene: GreyInvasionPinball/QuestFlipper/QfTableScene.swift
balls: HP-based (30 HP, 5 HP per drain)
---

# Quest & Flipper — Rulesheet

## Overview

An HP-based roguelite pinball visit to the Haunted Forest (`QfRunState`: Knight starts with 30 HP, 1.0 ball strength, 5 HP lost per drain; 0 HP ends the run). Impact speed × ball strength deals damage (`impactSpeed / 100 × strength`). Break the Treant's bark and fell the Treant to open the **Forest Gate** exit on the Old Road ramp—then either escape with your HP and gold, or stay to fight the optional **Lantern Witch** boss for 50 gold.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points / Effect |
| :--- | :--- | :--- |
| `bark0`–`bark2` | 3 Treant bark drop targets | 500 each / 1,000 all down |
| `trunk` | Treant trunk bash plate (60 HP; Witch Stump lantern) | 500 / 25,000 felled + 25 gold |
| `eastLantern` | East Lantern target (Witch lantern #2) | 500 |
| `oldRoad` | Old Road ramp (escapes via Forest Gate when `exitLit`) | 3,000 |
| `well` | Old Well scoop (subway to left inlane; Witch lantern #0) | 2,000 |
| `log` | Hollow Log scoop (ejects to left flipper) | 2,000 |
| `spinner` | Graveyard spinner (builds Dig spins) | 100 × spins |
| `orbit` | Graveyard orbit (upper arch) | 3,000 |

## Skill Shots

- **[QF-SKL-01]** *Upper Diverter / Glade Plunge* — While any Wisp is alive, the arch orbit-stop and diverter feed plunges onto the upper flipper under the Witch's Glade. `covers: plungeGhostRoots`

## Core Progression & Modes

- **[QF-PRG-01]** *Treant Fight Opens Forest Gate* — Dropping all 3 `bark0`–`bark2` targets (`BARK BROKEN`) exposes `trunk`; dealing 60 HP damage fells the Treant (`TREANT FELLED`, +25,000, +25 gold) and opens the Forest Gate (`THE FOREST GATE OPENS`). `covers: treant`
- **[QF-PRG-02]** *Escaping Through the Forest Gate* — When `exitLit` is true, making `oldRoad` diverts the ball into the Forest Gate (`THE FOREST GATE`) and ends the visit cleanly (`YOU LEAVE THE FOREST`) preserving remaining HP and gold. `covers: escape`
- **[QF-MOD-01]** *Wisps in the Glade* — Hitting any of the 3 drifting Wisps bursts it (+500, +5 gold) and lowers the upper diverter once all 3 are down. `covers: wisps`
- **[QF-MOD-02]** *Haunt Ghost & Drifting Ghost* — Hitting the Haunt Ghost while visible (20 HP, +10 gold) or passing through the Drifting Ghost while visible (15 HP, +10 gold) banishes them. `covers: plungeGhostRoots`
- **[QF-MOD-03]** *Treant Roots Grab & Knockback* — During the Treant fight, Roots rise on the right sling: slow balls are grabbed and held (`THE ROOTS GRAB YOU`), fast hits knock them back (`ROOTS KNOCKED BACK`). `covers: plungeGhostRoots`
- **[QF-MOD-04]** *Scoops & Graveyard* — `well` searches and subways to the left inlane; `log` searches and ejects to the left flipper; `spinner` builds Dig spins; `orbit` scores Graveyard Orbit. Each search spot finds one thing per visit (`QfLoot`, T9 M6): the log's first catch (herb +5 HP or 10 gold), the Graveyard at 25 dig spins (herb +10 HP or 25 gold), the well's first catch (gear not yet owned: Bark Shield, Lantern Ball, Iron Ring, Moth Charm; else 40 gold) — `… · FOUND …`, then `… · SEARCHED`. `covers: calibrate`

## Multiballs

- *(None in Haunted Forest — single-ball roguelite visit.)*

## Wizard Mode

- **[QF-WIZ-01]** *Lantern Witch Boss Start & Damage* — After felling the Treant, the optional Lantern Witch (60 HP) rises (`THE LANTERN WITCH RISES`), hiding in one of 3 lanterns (`well`, `trunk`, `eastLantern`); hitting her active lantern deals damage (`WITCH −…`) and makes her flit. `covers: witch`
- **[QF-WIZ-02]** *Gravestone Sink & Witch Banishment* — Hitting the pop-up center Gravestone sinks it to clear the Stump lane; reducing the Witch to 0 HP banishes her (`LANTERN WITCH BANISHED`, +50,000, +50 gold) and regrows a new Treant. `covers: witchBanish`

## Saves, Extras & Specials

- **[QF-SAV-01]** *HP Drain & Game Over* — Draining costs `max(1, drainDamage - armour)` HP (5 HP for default Knight) and serves a new ball until HP reaches 0 (`THE FOREST TAKES YOU`). `covers: drainAndTilt`

## Bonus, Multipliers & Tilt

- **[QF-NEG-01]** *Bark Guards Trunk* — Hitting `trunk` while any `bark0`–`bark2` target is still up shows `THE BARK HOLDS` and deals 0 damage to `treantHP`. `covers: guards`
- **[QF-NEG-02]** *Empty Witch Lantern* — Hitting an unlit lantern during the Witch fight deals 0 damage and announces which lantern she is in. `covers: guards`
- **[QF-NEG-03]** *Tilt Disables Flippers* — Exceeding nudge warnings tilts the ball until the next serve. `covers: drainAndTilt`
