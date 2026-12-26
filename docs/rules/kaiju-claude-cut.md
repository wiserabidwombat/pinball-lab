---
table: Kaiju Protocol: Claude Cut
slug: kaijucut
prefix: KC
scene: GreyInvasionPinball/KaijuCut/KcTableScene.swift
balls: 3
---

# Kaiju Protocol: Claude Cut — Rulesheet

## Overview

A 3-ball harbour city at night, defended against three giant Kaiju (Table 13: a fresh build from the same design brief as Table 12). Three skyscrapers stand across the back of the plaza and **shield the Kaiju**: each tower takes 3 hits, then falls and opens its own channel to the Kaiju's jaw. Topple a tower to draw out the next Kaiju (**Tidebreaker → Voltjaw → Apex Rex**), then hit the jaw through an open channel, or blast it with the **railgun**, which flies over the skyline. Each Kaiju has its own twist. Beating all three lights **Omega Protocol**, the 4-ball wizard mode; finishing it saves the city and starts **Protocol 2** with stronger Kaiju and bigger awards.

Rules marked *(M4 v1)* are in the game now. Rules marked **Pending (not built yet)** are the plan for the next rounds (`covers: untested`, not failures). `asserted: full` means the Rules Lab checks every part of the rule; `partial` means the built part is checked and the rest is pending.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `towerL` / `towerC` / `towerR` | The skyline: 3 towers, 3 HP each (1 railgun shot topples one) | 2,500 hit / 15,000 fall |
| `jawL` (event `jaw`) | The Kaiju's jaw, at the top of the three channels | 50,000 per HP of damage / 25,000 with no Kaiju |
| `subwayRamp` | Left ramp; every 3rd one drops into the railgun | 15,000 |
| `mechaRamp` | Right ramp | 15,000 |
| `harborOrbit` / `airstrikeOrbit` | Left and right orbits (the right one has the spinner) | 10,000 · 300 a spin (1,000 against Voltjaw) |
| `evacScoop` | Evac lock scoop on the left island | 10,000 |
| `mecha0`, `mecha1` | Mecha 2-bank on the right island | 2,500 target / 10,000 bank |
| `grid0`–`grid2` | Power Grid 3-bank on the right knee (raises the hex shield) | 2,500 target / 10,000 bank |
| `skyline` | The centre shot through the nose posts | 1,000 |
| subway portal (behind tower C) | Under the floor to the railgun | — |
| railgun (left knee) | Holds, sweeps and fires the ball as a ride | 5,000 a shot |
| `lane0`–`lane2`, bumpers | D-E-F top lanes, 3 Reactor pops | 2,500 lane / 10,000 all three · 1,000 pop |
| slings | Slingshots | 500 |

## Skill Shots

- **[KC-SKL-01]** *D-E-F Skill Shot* — **Pending (not built yet).** Each served ball pulses one D-E-F lane; plunging through it within 5 s awards 25,000 and charges the railgun at once. `covers: untested`

## Core Progression & Modes

- **[KC-PRG-01]** *The Skyline Shields the Kaiju* — *(M4 v1)* Each tower takes 3 hits (faster than 140 pt/s, 0.3 s apart), drawing shorter and redder, then falls and opens its own channel to the jaw. A jaw hit only damages a Kaiju through an open channel; with every tower standing the jaw can't be reached, and the rules also refuse it (`SHIELDED`). `covers: shield,skylineChannels` `asserted: full`
- **[KC-PRG-02]** *The Railgun* — *(M4 v1)* Every 3rd subway ramp, or the subway portal behind a fallen tower C, loads the railgun. It holds the ball, sweeps 1.4 s toward its target and fires it as a ride. After a jaw shot the ball falls back into the plaza in front of tower C, and for 2 s the portal won't take it back (M4 v2: it used to land on the portal and reload forever). In a Kaiju fight it flies over the skyline at the jaw and lands a **Railgun Crit** (2 HP, whatever stands). Otherwise it topples the weakest standing tower in one shot. The table goes dark while it charges (the blackout mood). `covers: railgun,railgunLoad,railgunStates` `asserted: full`
- **[KC-MOD-01]** *Kaiju Fights* — *(M4 v1)* With no Kaiju out, toppling any tower draws out the next one (`<NAME> SURFACES!`). It stays until beaten, across balls. Each jaw hit through a channel deals 1 HP (50,000 a HP). Beating one awards its prize, rebuilds the skyline, and the next surfaces on the next fallen tower. While a Kaiju is out and a channel is open, the table pulses red (the alert mood) and the skyline arrow flashes; while it is shielded, the skyline arrow chases in its colour. `covers: fights,shield,tidebreaker` `asserted: full`
- **[KC-MOD-02]** *Tidebreaker (Harbour), 3 HP, 150,000* — *(M4 v1)* **The tide:** after every hit, every fallen tower rises again (once its channel is clear), so each hit needs a tower toppled first, or the railgun. `covers: tidebreaker,tideAfterRailgun,shield` `asserted: full`
- **[KC-MOD-03]** *Voltjaw (Downtown), 4 HP, 250,000* — *(M4 v1)* **Power Surge:** spinner spins on the right orbit charge the surge (1,000 a spin). At 20 spins (`POWER SURGE READY`) the next hit, jaw or railgun, deals +1 HP (`SURGE … HIT`). The right orbit arrow chases while charging and flashes when ready. `covers: voltjaw,surgeRailgun` `asserted: full`
- **[KC-MOD-04]** *Apex Rex (Reactor), 5 HP, 400,000* — *(M4 v1)* **The Stomp:** 6 s after he surfaces, and every 18 s after the foot comes down, he stomps: the playfield jolts and his foot pops up in the plaza (`STOMP! FOOT BLOCKS THE PLAZA`), blocking the line to tower C. Completing the Mecha bank knocks it down (`FOOT KNOCKED DOWN!`, 25,000). `covers: apexRex` `asserted: full`
- **[KC-MOD-05]** *Evac Hurry-Up* — **Pending (not built yet).** Each Evac lock while a Kaiju is out starts a 15 s evacuation hurry-up on the ramps (50,000 counting down to 10,000). `covers: untested`

## Multiballs

- **[KC-MB-01]** *Evacuation Multiball (2-ball)* — **Pending (not built yet).** Lock 3 balls at the Evac scoop (or topple 2 towers in one ball) to start 2-ball multiball with a 12 s ball save. Ramps pay 50,000 jackpots (+25,000 each); after 3 jackpots, the jaw lights for a 250,000 super jackpot. `covers: untested`
- **[KC-MB-02]** *Mecha Deployment (3-ball, mini-wizard)* — **Pending (not built yet).** Lit after 2 Kaiju or 2 City Rebuilds; started at the mecha ramp. 3 balls (15 s save); the mecha ramp reloads the railgun every time, and railgun shots pay double jackpots (150,000). `covers: untested`

## Wizard Mode

- **[KC-WIZ-01]** *Omega Protocol (4-ball)* — Beating all three Kaiju lights it (M4 v1 lights it: `OMEGA PROTOCOL LIT`); the next jaw hit starts it. Every tower falls; the four major shots (both orbits, both ramps) light for 250,000 super jackpots. Collecting all four loads the railgun for the **Omega Core Sniper Shot**: `CITY SAVED` (2,500,000). Pending (not built yet): its play, so only the lit flag is checked. `covers: apexRex` `asserted: partial`
- **[KC-WIZ-02]** *Protocol 2+* — **Pending (not built yet).** After City Saved the bosses return with +2 HP each and awards × the protocol number. `covers: untested`

## Saves, Extras & Specials

- **[KC-SAV-01]** *Ball Save* — *(M4 v1)* 14 s from the moment the ball leaves the plunger lane, once per ball: a drain inside it returns the ball to the plunger without costing it (`BALL SAVED`). The status line shows `BALL SAVE` while it is on. `covers: ballSave,ballSaveTimeout` `asserted: full`
- **[KC-SAV-02]** *Hex Shield* — *(M4 v1, the toy)* Completing the Power Grid raises the hex shield between the flippers for 20 s; it stops one centre drain (`ZAP! HEX SHIELD SAVE`) and drops. Pending (not built yet): it also relights the kickback and rebuilds one fallen tower (City Rebuild). Checked: the raise, the save and the 20 s. `covers: hexShield` `asserted: partial`
- **[KC-SAV-03]** *Extra Ball* — **Pending (not built yet).** Beating the second Kaiju lights extra ball at the Evac scoop, once a game. `covers: untested`

## Bonus, Multipliers & Tilt

- **[KC-BON-01]** *D-E-F Multiplier* — **Pending (not built yet).** Completing D-E-F (10,000 in M4 v1) raises the playfield multiplier, 1X–5X, for the ball. `covers: untested`
- **[KC-BON-02]** *City Defense Bonus* — **Pending (not built yet).** End of ball: 15,000 × standing towers + 10,000 × Kaiju HP dealt, × the multiplier. `covers: untested`
- **[KC-NEG-01]** *Tilt* — The nudge tilt kills the flippers until the next ball (in the game now); pending (not built yet): it also cancels the railgun and the hex shield and forfeits the bonus. Checked: the warning, the tilt, dead flippers until the next ball. `covers: tilt` `asserted: partial`

## Rules Lab (DEBUG)

Shared route: `DEVICE="iPhone 17 Pro Max · kaijucut" DERIVED=build/playlab-kc python3 tools/lab_health.py kaijucut --only rules --sync-rules`; Table 13's own: `-playlab kaijucut -kcRules all` (or a comma list). 16 scripts in `KcTableScene.rulesScripts`: `calibrate`, `railgunStates`, `shield`, `skylineChannels`, `railgun`, `railgunLoad`, `fights`, `tidebreaker`, `tideAfterRailgun`, `voltjaw`, `surgeRailgun`, `apexRex` (on the real 6 s and 18 s clocks), `ballSave`, `ballSaveTimeout`, `hexShield`, `tilt`. Score checks are exact. M4 v2: 148 pass, 0 fail (ShotLab/health-kaijucut-2026-12-26T12-47-32Z.json).
