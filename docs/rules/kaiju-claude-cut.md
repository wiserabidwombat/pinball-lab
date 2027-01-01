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

Rules marked *(M4 v1)* are in the game now. As of M7 v1 every rule is built and fully checked. `asserted: full` means the Rules Lab checks every part of the rule; `partial` means the built part is checked and the rest is pending.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `towerL` / `towerC` / `towerR` | The skyline: 3 towers, 3 HP each (1 railgun shot topples one) | 2,500 hit / 15,000 fall |
| `jawL` (event `jaw`) | The Kaiju's jaw, at the top of the three channels | 50,000 per HP of damage / 25,000 with no Kaiju |
| `subwayRamp` | Left ramp; every 4th one loads the railgun (T1 v1: was every 3rd; `Kc.railgunEvery`) | 15,000 |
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

- **[KC-SKL-01]** *D-E-F Skill Shot* — *(M7 v1)* Each served ball pulses one D-E-F lane; plunging through it within 5 s of the launch awards 25,000 and charges the railgun (the next subway ramp loads it): `SKILL SHOT 25,000 · RAILGUN CHARGED`. Any other lane, or after 5 s, ends the chance. `covers: skillShot,skillMiss` `asserted: full`

## Core Progression & Modes

- **[KC-PRG-01]** *The Skyline Shields the Kaiju* — *(M4 v1)* Each tower takes 3 hits (faster than 140 pt/s, 0.3 s apart), drawing shorter and redder, then falls and opens its own channel to the jaw. A jaw hit only damages a Kaiju through an open channel; with every tower standing the jaw can't be reached, and the rules also refuse it (`SHIELDED`). `covers: shield,skylineChannels` `asserted: full`
- **[KC-PRG-02]** *The Railgun* — *(M4 v1)* Every 4th subway ramp (T1 v1: was every 3rd; the count starts again when a Kaiju surfaces), or the subway portal behind a fallen tower C, loads the railgun. It holds the ball, sweeps 1.4 s toward its target and fires it as a ride. After a jaw shot the ball falls back into the plaza in front of tower C, and for 2 s the portal won't take it back (M4 v2: it used to land on the portal and reload forever). In a Kaiju fight it flies over the skyline at the jaw and takes 1 HP whatever stands (T1 v1: was 2, the Railgun Crit), but never the last HP: at 1 HP it says `FINISH IT THROUGH A CHANNEL`. T1 v2: two exceptions. A railgun the subway portal loaded (an aimed centre-channel shot) is a finisher and says `RAILGUN ARMED · FINISHER` as it loads (`Kc.railgunKillsFromPortal`). On Tidebreaker in Protocol 1, any railgun shot may finish (`Kc.firstKaijuEasyFinish`). The values live in KcTuning (`Kc.railgunDamage`, `Kc.railgunEvery`, `Kc.railgunReset`, `Kc.railgunKills`). Otherwise it topples the weakest standing tower in one shot. The table goes dark while it charges (the blackout mood). `covers: railgun,railgunLoad,railgunStates,railgunReset,railgunNoKill,railgunFinisher,firstKaijuFinish` `asserted: full`
- **[KC-MOD-01]** *Kaiju Fights* — *(M4 v1)* With no Kaiju out, toppling any tower draws out the next one (`<NAME> SURFACES!`). It stays until beaten, across balls. Each jaw hit through a channel deals 1 HP (50,000 a HP). Beating one awards its prize, rebuilds the skyline, and the next surfaces on the next fallen tower. While a Kaiju is out and a channel is open, the table pulses red (the alert mood) and the skyline arrow flashes; while it is shielded, the skyline arrow chases in its colour. `covers: fights,shield,tidebreaker` `asserted: full`
- **[KC-MOD-02]** *Tidebreaker (Harbour), 3 HP, 150,000* — *(M4 v1)* **The tide:** after every hit but the first of each fight (T1 v3, `Kc.tideSkipFirst`: `THE TIDE HOLDS BACK · HIT IT AGAIN`), every fallen tower rises again (once its channel is clear), so each hit needs a tower toppled first, or the railgun. `covers: tidebreaker,tideAfterRailgun,shield,tideSkipFirst` `asserted: full`
- **[KC-MOD-03]** *Voltjaw (Downtown), 4 HP, 250,000* — *(M4 v1)* **Power Surge:** spinner spins on the right orbit charge the surge (1,000 a spin). At 20 spins (`POWER SURGE READY`) the next hit, jaw or railgun, deals +1 HP (`SURGE … HIT`). The right orbit arrow chases while charging and flashes when ready. `covers: voltjaw,surgeRailgun` `asserted: full`
- **[KC-MOD-04]** *Apex Rex (Reactor), 5 HP, 400,000* — *(M4 v1; T1 v3 tried 4 in Protocol 1, T1 v4 is 5 again; `Kc.apexHP`)* **The Stomp:** 6 s after he surfaces, and every 18 s after the foot comes down, he stomps: the playfield jolts and his foot pops up in the plaza (`STOMP! FOOT BLOCKS THE PLAZA`), blocking the line to tower C. Completing the Mecha bank knocks it down (`FOOT KNOCKED DOWN!`, 25,000); otherwise it lifts by itself 8 s after the stomp (T1 v8, `Kc.stompFootTime`, 0 = up until the bank: `APEX REX STEPS BACK · PLAZA OPEN`). `covers: apexRex,stompFootTime` `asserted: full`
- **[KC-MOD-05]** *Evac Hurry-Up* — *(M5 v1)* Each Evac lock while a Kaiju is out starts a 15 s evacuation hurry-up on the ramps (50,000 counting down to 10,000, `EVACUATED! +n`); both ramps chase. It ends unclaimed with `EVAC HURRY-UP OVER`. `covers: hurryUp` `asserted: full`

## Multiballs

- **[KC-MB-01]** *Evacuation Multiball (2-ball)* — *(M5 v1)* A virtual lock: each subway ramp lights the Evac lock (`EVAC LOCK LIT`, the scoop's insert flashes), and the scoop locks it and kicks the ball back (`BALL n LOCKED`). The 3rd lock starts 2-ball multiball, the second ball auto-launched, with a 12 s ball save (drained balls are served again). Both ramps pay jackpots, 50,000 then +25,000 each; every 3rd jackpot lights the jaw for a 250,000 super jackpot, and the skyline flashes white. A Kaiju fight goes on during it: a jaw hit pays the super and still does damage. One ball left ends it. Its other start *(M7 v1)*: toppling 2 towers in one ball (`TWO TOWERS DOWN · EVACUATE!`). `covers: evacMultiball,evacSave,oneMultiball,evacTwoTowers` `asserted: full`
- **[KC-MB-02]** *Mecha Deployment (3-ball, mini-wizard)* — *(M5 v1)* Lit after beating the 2nd Kaiju, or 2 City Rebuilds (M7 v1; the Mecha bank no longer lights it): `MECHA DEPLOYMENT LIT`, the mecha ramp chases. The mecha ramp starts it: 3 balls, a 15 s save. In it, the mecha ramp's diverter sends every ball over the crossover wire to the railgun (one at a time), and each railgun shot pays a 150,000 double jackpot. Both orbits and the subway ramp are 100,000 jackpots; making all three lights the jaw for a 500,000 super, which relights them. Only one multiball runs at a time. `covers: mechaMultiball,mechaFromKaiju,oneMultiball` `asserted: full`

## Wizard Mode

- **[KC-WIZ-01]** *Omega Protocol (4-ball)* — *(M6 v1)* Beating all three Kaiju lights it (`OMEGA PROTOCOL LIT`); the next jaw hit through a channel or by the railgun starts it, never sooner. 4 balls, 20 s ball save, the alert mood. Every tower falls; the four major shots (both orbits, both ramps) chase in Omega white-blue and pay 250,000 each. Collecting all four readies the Omega Core: both ramps feed the railgun (a plain jaw shot is `OMEGA CORE SHIELDED`), and the railgun's shot at the jaw is the **Omega Core Sniper Shot**: `CITY SAVED` (2,500,000), then the mode's total. One ball left before that fails it (`OMEGA PROTOCOL FAILED · STILL LIT`): the towers rise, and it can be restarted the same way. `covers: omegaProtocol,omegaFail,omegaNotEarly,apexRex` `asserted: full`
- **[KC-WIZ-02]** *Protocol 2+* — *(M6 v1)* City Saved starts the next Protocol: the Kaiju return one by one, from a data table: Protocol 2 gives +2 HP each, ×2 every score, Voltjaw's surge needs 25 spins, Apex Rex stomps 4 s after he surfaces and every 12 s, and Tidebreaker's tide also rebuilds the towers every 20 s. Protocol 3 is +3 HP, ×3, 30 spins, 3 s / 9 s, a 14 s tide; past that the HP and the multiplier keep climbing. `covers: omegaProtocol,protocol2,protocol2Stomp,protocol2Surge` `asserted: full`

## Saves, Extras & Specials

- **[KC-SAV-01]** *Ball Save* — *(M4 v1)* 10 s (T1 v1: was 14; `Kc.ballSave`), 15 s on the game's first ball (T1 v3, `Kc.ballSaveFirst`), from the moment the ball leaves the plunger lane, once per ball: a drain inside it returns the ball to the plunger without costing it (`BALL SAVED`). The status line shows `BALL SAVE` while it is on. `covers: ballSave,ballSaveTimeout,ballSaveFirst` `asserted: full`
- **[KC-SAV-02]** *Hex Shield* — Completing the Power Grid raises the hex shield between the flippers for 20 s; it stops one centre drain (`ZAP! HEX SHIELD SAVE`) and drops. *(M7 v1)* It also counts toward relighting the left outlane's kickback (lit at the start of the game; `KICKBACK!` sends the ball back up; T1 v1: two Power Grids relight it, `KICKBACK 1/2` then `KICKBACK LIT`; `Kc.kickbackGrids`) and rebuilds one fallen tower (`CITY REBUILD n`). `covers: hexShield,cityRebuild,kickback` `asserted: full`
- **[KC-SAV-03]** *Extra Ball* — *(M7 v1)* Beating the second Kaiju lights extra ball at the Evac scoop (`EXTRA BALL LIT · EVAC SCOOP`), once a game: the scoop collects it (`EXTRA BALL!`, one more ball). `covers: extraBall` `asserted: full`

## Bonus, Multipliers & Tilt

- **[KC-BON-01]** *D-E-F Multiplier* — *(M7 v1)* Completing D-E-F (10,000) raises the playfield multiplier, 1X–5X, for the ball (`D-E-F · 2X PLAYFIELD`): every score and the bonus. It resets at the next ball. `covers: multiplier` `asserted: full`
- **[KC-BON-02]** *City Defense Bonus* — *(M7 v1)* End of ball: 15,000 × standing towers + 10,000 × Kaiju HP dealt that ball, × the multiplier (and the Protocol): `CITY DEFENSE BONUS n`. `covers: bonus,multiplier` `asserted: full`
- **[KC-NEG-01]** *Tilt* — The nudge tilt kills the flippers until the next ball, and *(M7 v1)* drops the hex shield, drops a ball held in the railgun unfired, and forfeits the bonus (`BONUS FORFEITED · TILT`). `covers: tilt,tiltLosses` `asserted: full`

## Rules Lab (DEBUG)

Shared route: `DEVICE="iPhone 17 Pro Max · kaijucut" DERIVED=build/playlab-kc python3 tools/lab_health.py kaijucut --only rules --sync-rules` (that simulator was deleted on 27 Dec to free disk: make a new one first, and follow the shared-Mac rules in `docs/TABLE13-KAIJU-CLAUDE-CUT.md`); Table 13's own: `-playlab kaijucut -kcRules all` (or a comma list). 52 scripts in `KcTableScene.rulesScripts`: `calibrate`, `shield`, `skylineChannels`, `railgun`, `railgunLoad`, `railgunStates`, `evacMultiball`, `evacSave`, `mechaMultiball`, `mechaFromKaiju`, `oneMultiball`, `hurryUp`, `scoopQueue`, `railgunRace`, `portalBusy`, `omegaProtocol`, `omegaFail`, `omegaNotEarly`, `protocol2`, `protocol2Stomp`, `skillShot`, `skillMiss`, `multiplier`, `bonus`, `extraBall`, `cityRebuild`, `kickback`, `evacTwoTowers`, `tiltLosses`, `protocol2Surge`, `fights`, `tidebreaker`, `railgunNoKill`, `railgunFinisher`, `firstKaijuFinish`, `fastShots`, `railgunReset`, `tideAfterRailgun`, `voltjaw`, `surgeRailgun`, `apexRex` (on the real 6 s and 18 s clocks), `fireAt`, `guardRailgunBase`, `inlaneJamTop`, `stompFootTime`, `ballSave`, `ballSaveTimeout`, `ballSaveFirst`, `tideSkipFirst`, `cradleSettle`, `hexShield`, `tilt`. Score checks are exact. M7 v1: 327 pass, 0 fail across the first 39 scripts; the other 13 came later, with the T1 tuning rounds (to T1 v12). 29 Dec 2026 (T1 v13, on the Mac runner: `ON_MAC=1 PLAY_MAC=build/play_mac_kc/mac SKIP_BUILD=1 RULES_SCRIPT=all tools/shotlab_run.sh kaijucut ruleslab`): 410 pass, 0 fail across all 52 scripts.
