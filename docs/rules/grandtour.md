---
table: Grand Tour
slug: grandtour
prefix: GT
scene: GreyInvasionPinball/Tour/TourTableScene.swift
balls: 3
---

# Grand Tour — Rulesheet

## Overview

A 3-ball solar-system tour table. Drop the 5-hit Blast Door countdown to open Mission Control and launch the next stop on the ring: Mercury → Venus → Mars → Moonshot (2-ball MB) → Jupiter → Saturn → Uranus → Neptune → Sun Slingshot (3-ball MB). Completing all 9 stops starts Tour 2+ (awards × tour number) and lights the hidden bonus stop **Pluto** for that ball only.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `rocket` | Center Blast Door / Mission Control scoop | 500 drop / 5,000 liftoff / 10,000 MC |
| `roc0`–`roc2`, `ketK`, `ketE`, `ketT` | R-O-C-K-E-T standup banks | 250 letter / 50 repeat / 10,000 word |
| `sample0`–`sample2` | 3-bank Sample drop targets (opens Rover) | 750 drop / 3,000 bank |
| `moon` / `saturn` | Left Moon ramp & right Saturn ramp | 7,500 each |
| `leftOrbit` / `rightOrbit` | Left & right orbits (feed spinners & pops) | 5,000 (20/spin) |
| `bumper` | Pop bumpers (Neptune Deep) | 100 |

## Skill Shots

- **[GT-SKL-01]** *ORBT / STAR Top Lane Skill Shot* — Each served ball rings one S-T-A-R top lane (it blinks fast); steer the blinking lane onto R with the flippers, then plunge: the first top lane after launch decides it, and the ringed lane awards 10,000 (plus its normal 500). `covers: skillShot,skillMiss,chance` `asserted: full`

## Core Progression & Modes

- **[GT-PRG-01]** *Countdown & Liftoff* — 5 hits on the Blast Door (`rocket`) complete the countdown (`LIFTOFF · MISSION CONTROL OPEN`) and drop the door to expose Mission Control. `covers: liftoff,mercury` `asserted: full`
- **[GT-PRG-02]** *Samples Open Rover* — Dropping all 3 `sample0`–`sample2` targets completes the bank (`SAMPLES COLLECTED · ROVER OPEN`) and lights the Rover scoop (2,000 / 15,000 home). `covers: samples` `asserted: full`
- **[GT-PRG-03]** *R-O-C-K-E-T Word* — Spelling all 6 letters (`roc0`–`roc2`, `ketK`, `ketE`, `ketT`) awards 10,000 and advances rocket perks. `covers: rocketWord` `asserted: full`
- **[GT-MOD-01]** *Mercury Dash* — 30 s: one shot lit on left (`leftOrbit`/`moon`) and one on right (`saturn`/`rightOrbit`); make both to visit Mercury (the first shot 25,000; the completing shot pays 250,000 × tour instead). `covers: mercury,timeoutMercury,chance` `asserted: full`
- **[GT-MOD-02]** *Venus Veil* — 40 s: 3 hidden shots; each R-O-C-K-E-T hit reveals one; make all 3 revealed shots to visit Venus. `covers: venus,timeoutVenus,chance` `asserted: full`
- **[GT-MOD-03]** *Mars Recon* — 45 s: drop all 3 `sample0`–`sample2` targets — each made orbit (`leftOrbit`/`rightOrbit`, both lit) drops the next one (`SAMPLE n/3`) — then shoot the Rover hole to visit Mars. While the Rover is lit the bunker roof's trap door and the top orbit gate are open, so `leftOrbit` loops round into the Rover. `covers: marsOrbits,marsTargets,timeoutMars` `asserted: full`
- **[GT-MOD-04]** *Jupiter Storm* — 40 s: build 40 spinner spins, then make either `moon` or `saturn` ramp to visit Jupiter. `covers: jupiter,timeoutJupiter` `asserted: full`
- **[GT-MOD-05]** *Ring Runner (Saturn)* — 45 s: make 3 `saturn` ramps, each within 8 s of the previous one (chain resets to 0 if the 8 s window expires). Both `saturn` and `moon` are lit: once the chain has started, a `moon` ramp renews the 8 s without counting (`RING SPINNING`). `covers: ringMoon,timeoutSaturn` `asserted: full`
- **[GT-MOD-06]** *Uranus Roll* — 40 s: make 5 lit shots with the active side alternating between left (`leftOrbit`/`moon`) and right (`saturn`/`rightOrbit`) after each make. `covers: uranus,timeoutUranus,chance` `asserted: full`
- **[GT-MOD-07]** *Neptune Deep* — 50 s: build 60 spinner spins, then score 10 `bumper` hits to visit Neptune. `covers: neptune,timeoutNeptune` `asserted: full`
- **[GT-MOD-08]** *Stop Timeout / Drain Retry* — Letting a stop's timer expire or draining ends the stop unvisited and keeps it queued for the next Mission Control. `covers: stopRetry,timeoutMercury,timeoutVenus,timeoutMars,timeoutMoon,timeoutJupiter,timeoutSaturn,timeoutUranus,timeoutNeptune` `asserted: full`

## Multiballs

- **[GT-MB-01]** *Moonshot (2-Ball Multiball)* — 45 s lock clock: 2 `moon` ramp locks launch a 2-ball multiball; first jackpot on `moon` or `saturn` (150,000 + 50,000/step) visits the Moon. `covers: moonshot,timeoutMoon` `asserted: full`

## Wizard Mode

- **[GT-WIZ-01]** *Sun Slingshot (3-Ball Multiball)* — 60 s: make all 4 floor jackpots (`leftOrbit`, `moon`, `saturn`, `rightOrbit` at 250,000 × tour each) to drop the blast door and light the 1,000,000 × tour Super Jackpot at Mission Control, completing the tour. `covers: sun,sunTimer` `asserted: full`
- **[GT-WIZ-02]** *Hidden Bonus Stop: Pluto* — Completing a tour lights Pluto at the next Mission Control for that ball only: both orbits, then `saturn` in 30 s for a one-off 2,500,000 award (lost on drain if unplayed). `covers: pluto,plutoDrain,plutoTimer` `asserted: full`

## Saves, Extras & Specials

- **[GT-SAV-01]** *Ball Save & Rocket Post Save* — Early drains return the ball; the center Rocket Post save catches center drains when lit (+1,000). `covers: ballSave,rocketPost` `asserted: full`
- **[GT-SAV-02]** *Kickback & Extra Ball* — Lit kickback saves left-outlane drains; earning an Extra Ball increments `ballsLeft`. `covers: kickback,extraBall` `asserted: full`

## Bonus, Multipliers & Tilt

- **[GT-BON-01]** *ORBT / STAR Multiplier (1X–6X) & Combos* — Completing O-R-B-T (the inlanes and outlanes) or S-T-A-R (the top lanes) raises the playfield multiplier +1X, up to 6X; chaining shots awards 10,000–50,000 combos. `covers: orbt,combos,starMultiplier` `asserted: full`
- **[GT-BON-02]** *End-of-Ball Bonus* — Tallies `25,000 × planets visited + 1,000 × ramp/orbit shots this ball` × multiplier. `covers: bonus` `asserted: full`
- **[GT-NEG-01]** *Tilt Wipes Bonus & Flippers* — Tilting disables flippers, forfeits the end-of-ball bonus, and a tilted ball scores nothing until the next ball. `covers: tilt` `asserted: full`
