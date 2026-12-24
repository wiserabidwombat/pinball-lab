---
table: Grey Invasion
slug: greyinvasion
prefix: GI
scene: GreyInvasionPinball/TableScene.swift
balls: 3
---

# Grey Invasion — Rulesheet

## Overview

A 3-ball classic alien-invasion campaign table. Light the Hangar to launch four escalating waves (Scout Saucers, Fighter Squadron, Abductors, and the Mothership finale), lock balls in the Abduction scoop for Abduction Multiball, and build U-F-O lane multipliers up to 5X. Destroying the Mothership advances to Invasion 2+ with all campaign awards multiplied by the invasion number.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `hangar` | Hangar scoop (starts lit waves, collects Extra Ball) | 1,000 |
| `abduction` | Abduction scoop (locks balls, saves cows in Wave 3) | 1,500 |
| `leftRamp` | Defense Cannon left ramp | 2,500 |
| `rightRamp` | Tractor Beam right ramp | 2,500 |
| `orbit` | Left-to-right top orbit | 1,000 |
| `fighter0`–`fighter3` | 4-bank Fighter drop targets | 250 each / 5,000 bank |
| `lane0`–`lane2` | Top U-F-O rollover lanes | 500 lit / 50 repeat |
| `bumper` | Three saucer pop bumpers (Mothership shields) | 100 |

## Skill Shots

- **[GI-SKL-01]** *Pulsing U-F-O Lane Skill Shot* — Plunging directly into the pulsing top lane awards 10,000 pts. `covers: skillShot,chance` `asserted: full`

## Core Progression & Modes

- **[GI-PRG-01]** *Light Hangar via Ramps* — Making 3 ramps (`leftRamp` or `rightRamp`) during `.building` lights the Hangar for the next wave. `covers: hangarRamps` `asserted: full`
- **[GI-PRG-02]** *Light Hangar via U-F-O Lanes* — Completing all 3 U-F-O lanes (`lane0`–`lane2`) immediately lights the Hangar if building. `covers: hangarLanes` `asserted: full`
- **[GI-MOD-01]** *Wave 1: Scout Saucers* — Shooting lit `hangar` starts a 30 s wave with 2 random lit shots; each hit pays `5,000 + 250/s` left; clearing both pays +25,000 wave clear bonus. `covers: waves,chance` `asserted: full`
- **[GI-MOD-02]** *Wave 1 Timeout Retry* — Letting the 30 s Wave 1 timer expire ends the wave failed and keeps the Hangar lit for retry. `covers: waveTimeout` `asserted: full`
- **[GI-MOD-03]** *Wave 2: Fighter Squadron* — Untimed wave: knock down all 4 `fighter0`–`fighter3` targets, then shoot `leftRamp` (Defense Cannon) for 10,000 + 50,000 wave clear bonus and light Extra Ball at `hangar`. `covers: waves` `asserted: full`
- **[GI-MOD-04]** *Wave 3: Abductors* — Save 3 cows via `abduction` or `rightRamp` (20 s per cow, 7,500 each + 75,000 wave clear bonus); scoop does not lock balls while active. `covers: waves` `asserted: full`

## Multiballs

- **[GI-MB-01]** *Abduction Multiball Start* — Locking 3 balls in `abduction` (5,000 per lock) starts Abduction Multiball (+10,000) with 2–4 balls in play. `covers: multiball` `asserted: full`
- **[GI-MB-02]** *Abduction Jackpot* — Making `rightRamp` (Tractor Beam) during Abduction Multiball awards a 50,000 pt Jackpot. `covers: multiball` `asserted: full`

## Wizard Mode

- **[GI-WIZ-01]** *Mothership Start* — Shooting lit `hangar` on Wave 4 launches the Mothership 2-ball multiball with 3 shield generators (3 hits each). `covers: mothership` `asserted: full`
- **[GI-WIZ-02]** *Mothership Shields & Core Open* — Knocking all 3 shield generators to 0 via `bumper` or shield shots (`orbit`, `hangar`, `abduction`) pays 25,000 and opens the Core on `leftRamp`/`rightRamp`. `covers: mothership` `asserted: full`
- **[GI-WIZ-03]** *Mothership Core Hits & Destruction* — 3 Core hits (250,000 each; shields reset after hits 1 and 2) destroy the Mothership (+1,000,000) and advance to Invasion 2+ (all campaign awards × invasion). `covers: mothership` `asserted: full`
- **[GI-WIZ-04]** *Mothership Escape* — Draining to 1 ball before destruction ends the wave, relights `hangar`, and preserves `coreHits` made so far. `covers: mothershipEscape` `asserted: full`

## Saves, Extras & Specials

- **[GI-SAV-01]** *Ball Save (Shields Up)* — Draining during the ball-save window returns the ball without losing `ballsLeft` or `multiplier`. `covers: saves` `asserted: full`
- **[GI-SAV-02]** *Fighter Bank Kickback* — Completing all 4 `fighter0`–`fighter3` targets awards 5,000 and lights the left outlane kickback. `covers: lanes,waves` `asserted: full`
- **[GI-SAV-03]** *Extra Ball at Hangar* — Clearing Wave 2 lights Extra Ball at `hangar` (once per game); shooting `hangar` collects it before starting Wave 3. `covers: waves,mothership` `asserted: full`

## Bonus, Multipliers & Tilt

- **[GI-BON-01]** *U-F-O Lane Multiplier* — Completing all 3 U-F-O lanes raises the playfield multiplier by +1X (up to 5X); resets to 1X on ball drain. `covers: lanes` `asserted: full`
- **[GI-BON-02]** *End-of-Ball Bonus* — Draining a non-tilted ball tallies end-of-ball bonus × multiplier before serving the next ball. `covers: bonus` `asserted: full`
- **[GI-NEG-01]** *Tilt Wipes Bonus & Flippers* — Exceeding nudge warnings tilts the ball, disabling flippers and awarding 0 end-of-ball bonus. `covers: tilt` `asserted: full`
