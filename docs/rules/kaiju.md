---
table: Kaiju Protocol
slug: kaiju
prefix: KP
scene: GreyInvasionPinball/Kaiju/KaijuTableScene.swift
balls: 3
---

# Kaiju Protocol — Rulesheet

## Overview

A 3-ball comic-book city-defense table with 2 main flippers and five interlocking toys: a **Destructible City Skyline** (`towerL`, `towerC`, `towerR`), a **Hidden Subway Tunnel** behind the center spire (`subwayPortal`), an **Interactive Sweeping Railgun** (`railgun`), the **Kaiju Jaw Magnet** (`kaijuCore`), and a **Pop-Up Hex-Shield** center post (`hexShield`) powered by the right-wall Power Grid 3-Bank (`grid0`–`grid2`). Players advance parallel tracks — defeating 3 Kaiju (**Tidebreaker → Voltjaw → Apex Rex**) while launching **Evacuation 2-Ball Multiball** and **Mecha Deployment 3-Ball Multiball** — to qualify the **Omega Protocol 4-Ball Wizard Mode** and final Railgun sniper shot (`CITY SAVED`).

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `towerL` / `towerC` / `towerR` | Destructible City Skyline (3 HP each; 1-shot by Railgun) | 7,500 hit / 25,000 collapse (40,000 Railgun) |
| `subwayPortal` | Hidden Subway Tunnel behind `towerC` (feeds Railgun) | 15,000 |
| `railgunLoader` / `railgunFire` | Interactive Sweeping Railgun (1,950 pt/s plasma shot) | 10,000 fire / 2× Kaiju Crit |
| `kaijuCore` | Upper-center Kaiju Jaw Magnet (0.8 s hold + ROOOAAR!) | 25,000 (50,000 Railgun Crit) |
| `grid0`–`grid2` | Right-wall Power Grid 3-Bank (Hex-Shield + Rebuild) | 5,000 hit / 20,000 bank |
| `subwayRamp` / `mechaRamp` | Left Subway Ramp & Right Mecha Ramp wireforms | 20,000 each |
| `harborOrbit` / `airstrikeOrbit` | Left Harbor Orbit & Right Airstrike Orbit (+ spinner) | 15,000 (1,000/spin) |
| `lane0`–`lane2` / `bumper` | Top D-E-F Rollover Lanes & 3 Reactor Pop Bumpers | 5,000 lane / 2,500 bumper |

## Skill Shots

- **[KP-SKL-01]** *D-E-F Plunge Skill Shot* — Rolling through the lit top D-E-F lane within 5 s of plunge awards `25,000` and raises the playfield multiplier by `+1X`. `covers: skillShotAndDef,skillShotFull,skillShotTooLate,skillShotWrongLane` `asserted: full`

## Core Progression & Modes

- **[KP-PRG-01]** *Destructible Skyline & Hidden Subway* — Each tower (`towerL`, `towerC`, `towerR`) collapses into rubble after 3 normal hits (or 1 Railgun shot), physically opening the lane behind it. Collapsing `towerC` opens `subwayPortal`, which streaks the ball straight into the Railgun Loader. `covers: towersAndSubway,sideTowers,railgunTowers,spireAndTunnel,railgunSweep,railgunFiresItself,railgunCrit` `asserted: full`
- **[KP-PRG-02]** *Interactive Sweeping Railgun* — Loading the Railgun sweeps a 54° targeting laser (22° to 76°) across the skyline and Kaiju; pressing Action, either Flipper, or Gamepad A fires a `1,950 pt/s` plasma shot that 1-shots standing towers and deals 2× Crit damage on `kaijuCore`. `covers: towersAndSubway,kaijuBattleTrackA,spireAndTunnel,railgunSweep,railgunFiresItself,railgunCrit`
- **[KP-PRG-03]** *Power Grid, Hex-Shield & City Rebuild* — Completing `grid0`–`grid2` raises the center `hexShield` post, relights left-outlane Kickback, and rebuilds 1 collapsed tower (restoring City Defense Bonus). `covers: hexShieldAndRebuild,powerGrid` `asserted: full`
- **[KP-MOD-01]** *Track A: Kaiju Boss Battles (Tidebreaker → Voltjaw → Apex Rex)* — Collapsing any tower or hitting `kaijuCore` twice starts the next Kaiju battle (45 s timer, +10 s on `kaijuCore` hits). Lit shots deal 1 HP (`kaijuCore` Railgun Crits deal 2 HP); defeating Tidebreaker (4 HP, `250,000`), Voltjaw (5 HP, `400,000`), and Apex Rex (6 HP, `600,000`) qualifies Omega Protocol. `covers: kaijuBattleTrackA,sideTowers,railgunTowers,tidebreaker,voltjaw,apexRex,kaijuRetreats` `asserted: full`
- **[KP-MOD-02]** *Kaiju Jaw Magnet Lock* — Direct hits on `kaijuCore` catch the ball in the electromagnetic jaw for 0.8 s with `"ROOOAAR!"` shockwaves before ejecting cleanly toward a flipper. `covers: kaijuBattleTrackA,tidebreaker,voltjaw,apexRex,kaijuRetreats`

## Multiballs

- **[KP-MB-01]** *Evacuation 2-Ball Multiball (Primary Hook)* — Starts on 3 `subwayRamp` locks or 2 collapsed towers (6 s Ball Save). Lit orbits and ramps pay escalating Jackpots (`100,000+`), lighting `kaijuCore` for the `250,000` Super Jackpot. `covers: evacuationMultiball,evacuationFull`
- **[KP-MB-02]** *Mecha Deployment 3-Ball Multiball (Mini-Wizard)* — Qualified by 3 `mechaRamp` charges plus 1 defeated Kaiju (or 1 Railgun fire); launches 3 balls (8 s Ball Save) with `150,000` Mecha Jackpots and `350,000` Mecha Railgun Supers. `covers: mechaDeployment,mechaByRailgun,mechaByKaiju`

## Wizard Mode

- **[KP-WIZ-01]** *Omega Protocol (4-Ball Wizard & Sniper Finish)* — Qualified by defeating all 3 Kaiju (or 2 Kaiju + both Multiballs) and started at `kaijuCore` or `subwayPortal`. Collect 4 Omega Jackpots (`200,000` each) to light the Final Sniper Shot (`OMEGA SNIPER LIT!`); hitting `kaijuCore` or firing the Railgun awards `CITY SAVED · 1,500,000`. `covers: omegaProtocol,omegaFull,omegaByRailgun` `asserted: full`

## Saves, Extras & Specials

- **[KP-SAV-01]** *Ball Save, Hex-Shield Save & Kickback* — Early drains return the ball (8 s); raised `hexShield` catches 1 center drain (`ZAP!`) before dropping; lit Kickback fires left-outlane drains back into play. `covers: hexShieldAndRebuild,savesBonusAndTilt,powerGrid,ballSaveClock,kickbackOnce`
- **[KP-SAV-02]** *Extra Ball* — Defeating 2 Kaiju lights Extra Ball at `railgunLoader` / `subwayPortal` once per game, incrementing `ballsLeft`. `covers: kaijuBattleTrackA,extraBallSubway` `asserted: full`

## Bonus, Multipliers & Tilt

- **[KP-BON-01]** *D-E-F Multiplier (1X–6X) & Shot Combos* — Completing top D-E-F lanes raises the multiplier up to 6X; linking different major shots within 4.5 s awards `15,000 × combo`. `covers: skillShotAndDef,savesBonusAndTilt,multiplierCap,combos` `asserted: full`
- **[KP-BON-02]** *City Defense Bonus* — End-of-ball tallies `15,000 × intact towers + 5,000 × Kaiju hits` × multiplier. `covers: savesBonusAndTilt,cityBonus` `asserted: full`
- **[KP-NEG-01]** *Tilt Wipes Bonus & Flippers* — Tilting disables flippers, Railgun, and Kickback and forfeits end-of-ball bonus. `covers: savesBonusAndTilt,tiltFull` `asserted: full`
