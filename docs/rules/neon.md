---
table: Neon Labyrinth
slug: neon
prefix: NL
scene: GreyInvasionPinball/NeonLabyrinth/NlTableScene.swift
balls: 3
---

# Neon Labyrinth — Rulesheet

## Overview

A 3-ball procedural multi-room dungeon-crawl pinball table. Navigate connected pinball cells (Vault, Switchyard, Core, Dead-End, and Floor-Transition rooms) through directional exit portals (`exitLeft`, `exitTop`, `exitRight`) to locate and breach the **Core Room** (`NlCoreRoom`) for 250,000 pts.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `block1`–`block4` | Vault room barrier targets (cell 0) | 500 each |
| `uplink` | Vault uplink target (opens after breach) | 500 |
| `ramp` | Room turntable ramp (feeds exits) | 1,000 |
| `switchLeft` / `switchRight` | Switchyard rail switches | 500 |
| `rails` | Switchyard rail loop | 500 |
| `exitLeft` / `exitTop` / `exitRight` | Room transition portals | 5,000 |
| `coreHit` / `coreBreach` | Core Room boss targets & breach | 250,000 |

## Skill Shots

- **[NL-SKL-01]** *Clean Launch Into Active Cell* — Plunging enters the active cell's playfield without triggering an early drain. `covers: floorsAndPortals`

## Core Progression & Modes

- **[NL-PRG-01]** *Vault Room Breach & Uplink* — Clearing all 4 barrier targets (`block1`–`block4`) triggers `event:breach`, exposing `uplink` (`event:uplink`). `covers: breach`
- **[NL-PRG-02]** *Switchyard Rails & Switches* — Hitting `switchLeft`/`switchRight` aligns tracks for `rails` runs (avoiding `derail`). `covers: switchyard`
- **[NL-PRG-03]** *Room Portal Transitions* — Making `exitLeft`, `exitTop`, or `exitRight` awards 5,000 and transitions the ball into the adjacent maze cell (`fromBelow`/`fromAbove`/`fromLeft`/`fromRight`). `covers: floorsAndPortals`
- **[NL-PRG-04]** *Multi-Floor Transitions* — Using floor portals transitions cleanly between floors (`floorDown` / `floorUp`) while preserving per-floor room state. `covers: floorsAndPortals`

## Multiballs

- **[NL-MB-01]** *Core / Room Multiball (if active)* — Multi-ball play stays contained inside the active cell with independent watchdog/drain tracking. `covers: core`

## Wizard Mode

- **[NL-WIZ-01]** *Core Room Breach* — Reaching the Core cell (`NlCoreRoom`), scoring `coreHit`s, and completing `coreBreach` awards 250,000 pts. `covers: core`

## Saves, Extras & Specials

- **[NL-SAV-01]** *Per-Floor Kickback & Outlane Save* — Each floor starts with `kickbackLit = true`; completing save targets lights `outlaneSave` to rescue outlane drains. `covers: kickback`
- **[NL-SAV-02]** *Ball Save* — Early drains return the ball without losing `ballsLeft` or `multiplier`. `covers: multiplierAndSave`

## Bonus, Multipliers & Tilt

- **[NL-BON-01]** *Multiplier & Reset on Drain* — Playfield multiplier scales up to 6X and resets to 1X on ball drain. `covers: multiplierAndSave`
- **[NL-NEG-01]** *Tilt Wipes Bonus & Flippers* — Tilting disables flippers and forfeits end-of-ball bonus. `covers: tiltAndDrain`
