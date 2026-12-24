---
table: Monsoon
slug: monsoon
prefix: MON
scene: GreyInvasionPinball/Monsoon/MonTableScene.swift
balls: 3
---

# Monsoon — Rulesheet

## Overview

A 3-ball watercolor-painting desert table. Every shot lays real-time washes of color onto its region (Sky, Mesas, Saguaros, Arroyo, Desert). Painting regions lights **Monsoon Multiball** at the Arroyo scoop; collecting wildflowers during Monsoon lights the **Superbloom** finale. Completing Superbloom finishes the painting and starts a fresh pencil sketch on Cycle 2+ with multiplied awards.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `arroyo` | Arroyo scoop (starts Monsoon & Superbloom) | 1,500 |
| `mesaRamp` | Mesa Ramp + Helix wireform (jackpots & super jackpots) | 2,500 |
| `standup0`–`standup2` | 3-bank Saguaro standup targets | 250 each / 5,000 bank |
| `captive` | Captive ball top switch (`captiveTop`) | 100 knock / 2,500 top |
| `orbit` | Top orbit (paints Sky) | 1,000 |
| `lane0`–`lane2` | Top rollover lanes (multiplier 1X–5X, skill shot) | 500 lit / 50 repeat |
| `bumper` | Pop bumpers (small Sky touches) | 100 |

## Skill Shots

- **[MON-SKL-01]** *Ringed Top Lane Skill Shot* — Plunging straight into the ringed top lane awards 10,000 pts. `covers: skillAndKickback,chance` `asserted: full`

## Core Progression & Modes

- **[MON-PRG-01]** *Paint Regions (Sky / Mesas / Saguaros / Arroyo / Desert)* — Repeated shots to each region's feature lay color washes (+250) until the region completes (+10,000). `covers: paintRegions,lanesAndBanks,dustStorm` `asserted: full`
- **[MON-PRG-02]** *Dust Storm* — Painting the Desert floor starts Dust Storm, where Dust Devil passes award 5,000 × cycle. `covers: dustStorm` `asserted: full`
- **[MON-PRG-03]** *Captive Ball Top* — Driving the captive ball to the top switch (`captiveTop`) awards 2,500 and advances its region/lit feature. `covers: lanesAndBanks` `asserted: full`
- **[MON-PRG-04]** *Saguaro Standup Bank* — Hitting all 3 `standup0`–`standup2` targets awards 5,000 and advances the Saguaros region. `covers: lanesAndBanks` `asserted: full`

## Multiballs

- **[MON-MB-01]** *Monsoon Multiball Start* — Shooting `arroyo` when Monsoon is lit starts Monsoon Multiball (`MONSOON!`) with 2–4 balls in play. `covers: monsoon,paintRegions` `asserted: full`
- **[MON-MB-02]** *Monsoon Helix Jackpot & Wildflowers* — Shooting `mesaRamp` during Monsoon awards a 25,000 Helix Jackpot and advances Wildflowers (`HELIX JACKPOT · WILDFLOWERS 1/…`). `covers: monsoon` `asserted: full`

## Wizard Mode

- **[MON-WIZ-01]** *Superbloom Start* — Shooting `arroyo` when Superbloom is lit launches the Superbloom multiball finale (`SUPERBLOOM!`). `covers: superbloom` `asserted: full`
- **[MON-WIZ-02]** *Superbloom Super Jackpot* — Making `mesaRamp` during Superbloom awards a 75,000 × cycle Super Jackpot (`SUPER JACKPOT`). `covers: superbloom` `asserted: full`
- **[MON-WIZ-03]** *Painting Finished → New Sketch* — Completing Superbloom finishes the painting, resets the canvas to a fresh sketch, and increments the cycle multiplier. `covers: superbloom` `asserted: full`

## Saves, Extras & Specials

- **[MON-SAV-01]** *Ball Save* — Early drains return the ball without losing `ballsLeft` or `multiplier`. `covers: saves` `asserted: full`
- **[MON-SAV-02]** *Kickback & Outlane Save* — Lit kickback / outlane save returns a ball draining down the outlane. `covers: skillAndKickback,outlaneSave` `asserted: full`

## Bonus, Multipliers & Tilt

- **[MON-BON-01]** *Top Lane Multiplier (1X–5X)* — Completing `lane0`–`lane2` raises playfield `multiplier` up to 5X; resets to 1X on ball drain. `covers: lanesAndBanks,multiplierCap,saves` `asserted: full`
- **[MON-NEG-01]** *Tilt Wipes Bonus & Flippers* — Tilting disables flippers and cancels end-of-ball bonus. `covers: tilt` `asserted: full`
