---
table: Neon Labyrinth
slug: neon
prefix: NL
scene: GreyInvasionPinball/NeonLabyrinth/NlTableScene.swift
balls: 3
---

# Neon Labyrinth — Rulesheet

## Overview

A 3-ball maze of single-screen pinball cells. The ball is a program breaking into a neon grid to reach the **Core**. Every game builds a new maze: 3 × 3, or 4 × 4 once unlocked (breach the Core on a 3 × 3). Each cell is a room with a puzzle; solving it opens an exit to the left, right or upper cell. A drain drops the ball into the cell below (a setback, not a lost ball); only a drain on the bottom row costs a ball. Corridor rooms always open the **way on** (the open exit the ball didn't come in by: top, then right, then left); Junction rooms let the player choose the exit. Some cells are dead ends ("ACCESS DENIED").

Point values come from the code (NlPoints and each room's constants); every score is multiplied by the playfield multiplier.

## Canonical Shots & Switches

| Event | Feature | Points |
| :--- | :--- | :--- |
| `exitLeft` / `exitTop` / `exitRight` | Leave a cell through an exit portal | 5,000 |
| `ramp` | Up the centre ramp (Switchyard, Lock, Data Stream, Sentinel) | 1,000 |
| `block1`–`block4` / `breach` / `uplink` | Data Vault blocks, breach, uplink | 500 each / 10,000 |
| `switchLeft` / `switchRight` | The two angled targets beside the ramp (SWITCH, LOCK, FLOW, TOKEN) | 500 + the room's |
| `coilL` `coilB` `coilR` / `wellCatch` | Gravity Well coils / the well | 500 each, 10,000 powered / 5,000 fling |
| `laneL` / `laneR` | Power Ring spinner lanes | 100 a spin, 10,000 full ring |
| `gallery` | Sentinel hit | 5,000, 10,000 cleared |
| `bumper` / `overload` | Bumper Cluster pop / overload | 250 / 10,000 |
| `mole1`–`mole5` | Whack-a-Mole pillars | 2,500, 10,000 cleared |
| `lane` / `letter` / `hack` | Word lanes / a new letter / H-A-C-K | 500 / 1,000 / 10,000 |
| `token` / `booth` / `paid` | Toll Gate token / booth / toll paid | 1,000 / — / 5,000 |
| `core` / `coreHit` / `coreBreach` | Reach the Core / hit it / breach it | 250,000 / 25,000 / 500,000 |

## Skill Shots

- **[NL-SKL-01]** *Up From Below* — Every new ball rises up the centre of the bottom-left cell and pops onto a flipper (alternating sides); there is no plunger. `covers: floorsAndPortals,newBallFull,saveTooLate` `asserted: full`

## Core Progression & Modes

- **[NL-PRG-01]** *Data Vault (Corridor)* — Knock down all 4 data blocks (`block1`–`block4`) for SECTOR BREACHED (10,000); the uplink behind them then carries the ball out the way on. `covers: breach,vaultFull,wayOnFull` `asserted: full`
- **[NL-PRG-02]** *Switchyard (Junction)* — SWITCH ◄/► turn the turntable, RAILS steps the bridge; a ramp shot rides the lined-up rail out its exit. `covers: switchyard,switchyardFull` `asserted: full`
- **[NL-PRG-03]** *Room Portal Transitions* — An exit pays 5,000 and the ball enters the next cell from that side (or from below, through the top). `covers: floorsAndPortals,vaultFull,wayOnFull` `asserted: full`
- **[NL-PRG-04]** *Drain Drops a Row* — A drain above the bottom row drops the ball into the cell below (FROM ABOVE); solved cells stay as they are. `covers: floorsAndPortals,dropFull` `asserted: full`
- **[NL-PRG-05]** *Word (Corridor)* — Roll through the 4 lanes to light H-A-C-K (1,000 a new letter); a flipper press shifts the lit letters one lane that way. H-A-C-K = 10,000 and the next lane carries the ball out the way on. `covers: word,wordFull,wordShift` `asserted: full`
- **[NL-PRG-06]** *Toll Gate (Corridor)* — Every exit taken earns a token. Shoot the booth with 3 tokens to pay and ride out the way on (5,000); short, the booth throws the ball back. The TOKEN targets earn one each (1,000). `covers: toll,tollFull` `asserted: full`
- **[NL-PRG-07]** *Data Stream (Junction)* — FLOW ◄/► turn the current one exit left/right through the open exits; a ramp shot rides the current out. `covers: stream,streamFull`
- **[NL-PRG-08]** *Bumper Cluster (Corridor)* — 25 pops overload the cluster (10,000); the next pop throws the ball out the way on. `covers: bumper,bumperFull` `asserted: full`
- **[NL-PRG-09]** *Lock (Junction)* — A pointer sweeps the open exits; a LOCK target locks the one it shows (2,000); a ramp shot leaves that way, unlocked it's knocked back down. `covers: lock,lockFull`
- **[NL-PRG-10]** *Gravity Well (Junction)* — Light the 3 coils to power the well (10,000); the well catches the ball and an aim beam sweeps the exits; a flipper press flings it out the way the beam points (5,000), or it flings itself after 6 s. `covers: wellFull,wellByItself`
- **[NL-PRG-11]** *Power Ring (Corridor)* — Spinner lanes charge the ring (40 spins, at most 8 from one shot; it leaks when idle); full, the next lane made rides out the way on (10,000). `covers: ringFull` `asserted: full`
- **[NL-PRG-12]** *Sentinel (Corridor)* — A ramp shot fires at the sentinel sweeping the top; 3 hits (5,000 each) take it down (10,000) and the next ramp shot rides out the way on. `covers: sentinelFull` `asserted: full`
- **[NL-PRG-13]** *Whack-a-Mole (Corridor)* — One light pillar rises at a time (2,500 a hit); 5 hits within 60 s from the first clear the sector (10,000) and the uplink carries the ball out. Time out = PURGE: the ball drains to the cell below. `covers: whackFull,whackPurge`

## Multiballs

- **[NL-MB-01]** *Core Multiball* — Breaching the Core adds a ball; when only one ball is left the Core reboots with a new firewall, then faster firewalls. `covers: core,coreFull` `asserted: full`

## Wizard Mode

- **[NL-WIZ-01]** *The Core* — Reaching the Core's cell pays 250,000 (once a game). Shoot through the rotating firewall gaps: 3 hits (25,000 each) breach it for 500,000 and multiball. Breaching a 3 × 3 Core unlocks 4 × 4 mazes for good. `covers: core,coreFull`

## Saves, Extras & Specials

- **[NL-SAV-01]** *Kickback & Outlane Save* — Every ball starts with each cell's kickback lit; hitting all of a cell's targets lights its outlane save. `covers: kickback,outlanesFull` `asserted: full`
- **[NL-SAV-02]** *Ball Save* — For the first 10 seconds of every ball, a drain that would lose it brings it back up on the same sector, once per ball (not while tilted). `covers: ballSave,newBallFull,saveTooLate` `asserted: full`

## Bonus, Multipliers & Tilt

- **[NL-BON-01]** *Row Multiplier* — Each new row the ball reaches raises the multiplier by 1 (up to 6X); it resets when a ball is lost. `covers: climbMultiplier,bonusFull` `asserted: full`
- **[NL-BON-02]** *End-of-Ball Bonus* — A lost ball pays 2,500 for every sector breached (exit taken) that ball, at its multiplier. `covers: climbMultiplier,bonusFull` `asserted: full`
- **[NL-NEG-01]** *Tilt* — Three nudges tilt: dead flippers and no scoring until the ball reaches another sector (a drop to the row below counts), and that ball's bonus and multiplier climbs are forfeit. `covers: tiltAndDrain,tiltForfeitsBonus,tiltOnRow2ForfeitsBonus,tiltFull,tiltVault,tiltCore`
