---
table: Chomp
slug: chomp
prefix: CH
scene: GreyInvasionPinball/Chomp/ChompTableScene.swift
balls: 3
---

# CHOMP! The Terror of Calamity Island — Rulesheet

## Overview

A 3-ball modern-scale shark-hunt table modeled on Jaws-style depth: 3-tier Skill Shots, Kevin's Cameos, Tourists & Mayor Meltdown beach closures leading to Tourist Taxi or Missing Sunscreen multiballs, the Stink Line & Flamingos leading to Kevin Multiball 1–3, Salty's Knot School bonus multipliers, Rival Shark Bounty Hunts, the **Say Cheese, Kevin!** final wizard mode, and the 6-ball **Super Celebration** finale.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `waveRamp` | Left Wave Ramp (feeds pier mini-flipper; spells S-A-L-T) | 750,000 |
| `centerRamp` | Center Ramp (starts Say Cheese, Kevin!) | 500,000 |
| `rightRamp` | Right Ramp (lights & starts Rival Shark Hunts) | 1,000,000 |
| `boat` | Captive-ball Boat (5M shark hit, lights Cameos, super jackpots) | 5,000,000 |
| `reel` | Fishing Reel disc (15K/spin, starts Bounty Multiball) | 15,000 / spin |
| `leftLoop` | Left Loop + spinner | 500,000 (10K/spin) |
| `harpoonGate` | Pier mini-flipper shot into Harpoon Lane | 250,000 / lane |
| `chumBucket` | Chum Bucket target (fills Stink Line, lights Fin in Search) | 250,000 |
| `fin` | Pop-up roaming Fin target (Flamingos, Cameo/Wizard/Search jackpots) | 500,000 |
| `fishPhone0`–`fishPhone2` | 3-bank Fish Phone standups (Skill Shot 3, ready flamingos, wizard) | 100,000 / 1,000,000 bank |
| `sharkTower0`–`sharkTower2` | 3-bank Shark Tower standups (Tourists, Photo Op, Search fin) | 250,000 / 1,000,000 bank |
| `buoy` | Buoy standup (2 hits in window light Inner Tube) | 100,000 |
| `bumper` | Beach-ball pop bumper (Skill Shot 1, Celebration 10M perk) | 50,000 |
| `rightInlane` | Right inlane rollover (starts Salty's Knot School when SALT lit) | 25,000 |

## Skill Shots

- **[CH-SKL-01]** *Skill Shot 1 (Bumper)* — Plunging onto `bumper` as first switch (below peak-Y cap) awards 5,000,000 + bonus ball-save time. `covers: skillShots`
- **[CH-SKL-02]** *Skill Shot 2 (Mini Lane)* — Plunging into `miniLane` without touching `bumper` awards 10,000,000 + Beach Junk lit. `covers: skillShots`
- **[CH-SKL-03]** *Skill Shot 3 (Flashing Fish Phone)* — Hitting the flashing `fishPhone` target as the first switch after launch awards 15,000,000 + Beach Junk lit. `covers: skillShots`

## Core Progression & Modes

- **[CH-MOD-01]** *Kevin's Cameos & Backup Jackpot* — Shooting `boat` lights/starts a Cameo; making lit cameo shots raises `fin` for the Cameo Jackpot (or Backup Jackpot at `boat`) and adds +1X Flip-Flop Smack. `covers: cameo`
- **[CH-MOD-02]** *Tourists, Mayor Meltdown & Beach Closures* — Shark Tower hits place tourists at beaches; saving 3 at a beach starts a Mayor Meltdown hurry-up; collecting closes the beach (permanent 20% shot boost); 8 tourists saved awards an Extra Ball. `covers: touristsAndFlipLock`
- **[CH-MOD-03]** *Salty's Knot School* — 4 `waveRamp` shots spell S-A-L-T and light `rightInlane`; rolling `rightInlane` starts a 4-shot timed knot sequence (1st knot = +1X `ballBonusX`, 2nd+ = +1X permanent `bonusX`, timeout = `KNOT SLIPPED`). `covers: knots`
- **[CH-MOD-04]** *Rival Sharks (Bounty Hunt)* — `rightRamp` lights and starts a Rival Shark hunt (e.g. Mako-Moto); completing ramps, bumper, bucket, and reel spins finds the shark; `reel` starts the 2-ball Bounty Multiball; green shots light `SHARK!` at `boat` until `FINAL SHOT` → `reel` (`HOOKED`) → `boat` (`CAPTURED`) → Celebration Multiball. `covers: hunt`

## Multiballs

- **[CH-MB-01]** *Stink Line, Flamingos & Kevin Multiball 1–3* — `chumBucket` fills the Stink Line to raise `fin` for Flamingos; harpooning Flamingos lights Kevin Multiball; refilling Stink Line mid-multiball awards Add-a-Ball; completing KMB awards Victory Combos; finishing KMB 3 qualifies Say Cheese, Kevin!. `covers: kmb`
- **[CH-MB-02]** *Tourist Taxi (Rescue Multiball)* — Closing all 5 beaches queues Tourist Taxi (or choice on odd waves); save waiting tourists, spot the shark via Fish Phone bank, and collect Taxi Jackpots / Super Jackpot. `covers: taxi`
- **[CH-MB-03]** *Missing Sunscreen (Search Multiball)* — Alternate 5-beach closure multiball: light `fin` via `chumBucket` or Shark Tower, collect Fin Jackpots, then 5 Shark Jackpots at `boat`. `covers: search`
- **[CH-MB-04]** *Victory Combos* — Finishing a multiball activates timed Victory Combos on beach shots with closed-beach boosts. `covers: victoryAndBonus`

## Wizard Mode

- **[CH-WIZ-01]** *Say Cheese, Kevin! (End-to-End)* — Lit at `centerRamp` after KMB 3: Phase 1 Bad Day (6 shots + `rightRamp` hurry-up) → Phase 2 Clash on the Crow's Nest (`fishPhone0`–`2` → `centerRamp` → 3 `boat` bashes + `leftLoop` hurry-up) → Phase 3 The Photo Op (3× `fin` + `towerLit`, final `fin` → `boat` `KEVIN SAID CHEESE`). `covers: wizard`
- **[CH-WIZ-02]** *Keep Chumming & Relight* — Choosing Keep Chumming at lit `centerRamp` defers the wizard mode; filling a fresh 4-hit Stink Line at `chumBucket` relights `SAY CHEESE, KEVIN! RELIT`. `covers: chumming`
- **[CH-WIZ-03]** *Super Celebration (6-Ball Finale)* — Follows wizard completion with 6 balls (`2...6`), escalating Celebration Jackpots (250K + 75K each), 1.2M Super Jackpot at `boat`, Rescue 10M `bumper` perk, and ends the game when finished. `covers: celebration`

## Saves, Extras & Specials

- **[CH-SAV-01]** *Ball Save* — 10 s + skill-shot bonus ball save on each ball; multiball ball save auto-serves drained balls. `covers: innerTubeAndTilt`
- **[CH-SAV-02]** *Inner Tube Save (Buoy + Action)* — Two `buoy` hits within the double-hit window light Inner Tube; pressing Action arms a shortening window that fires a left-outlane drain back up (+1,000,000). `covers: innerTubeAndTilt`
- **[CH-SAV-03]** *Flip-Lock (Action on Pier Flipper)* — During multiball, pressing Action while holding a ball on the raised pier flipper locks it raised for 20 s (30 s after Mako-Moto), once per ball (unlimited after Tiger). `covers: touristsAndFlipLock`

## Bonus, Multipliers & Tilt

- **[CH-BON-01]** *End-of-Ball Bonus* — Tallies `(ballBonus + frenzyBank) × (bonusX + ballBonusX)` where major shots add 250K and other non-spinner switches add 25K. `covers: victoryAndBonus`
- **[CH-NEG-01]** *Tilt Wipes Bonus, Flip-Lock & Captures* — Tilting ends Flip-Lock, disables flippers, blocks Bounty captures, and awards `TILT · NO BONUS`. `covers: innerTubeAndTilt`
- **[CH-NEG-02]** *Exclusive Mode Isolation* — While Rescue, Search, Bounty MB, Wizard, or Super Celebration runs, Stink Line, Knots, and other exclusive modes do not stack. `covers: taxi,search`
