---
table: Chomp
slug: chomp
prefix: CH
scene: GreyInvasionPinball/Chomp/ChompTableScene.swift
balls: 3
---

# CHOMP! The Terror of Calamity Island — Rulesheet

## Overview

A 3-ball modern-scale shark-hunt table modeled on Jaws-style depth: 3-tier Skill Shots, Kevin's Cameos, Tourists & Mayor Meltdown beach closures leading to Tourist Taxi or Missing Sunscreen multiballs, the Stink Line & Flamingos leading to Kevin Multiball 1–3, Salty's Knot School bonus multipliers, Rival Shark Bounty Hunts (and **Kevin: The Contract**), Beach Junk sold to Salty, Fish Phone awards with Night Search, Feeding Frenzy, the **Say Cheese, Kevin!** final wizard mode, and the 6-ball **Super Celebration** finale.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `waveRamp` | Left Wave Ramp (feeds pier mini-flipper; spells S-A-L-T) | 750,000 |
| `centerRamp` | Center Ramp (starts Say Cheese, Kevin!) | 500,000 |
| `rightRamp` | Right Ramp (lights & starts Rival Shark Hunts / the Contract; collects Beach Junk; Salty's sell offer) | 1,000,000 |
| `boat` | Captive-ball Boat (5M shark hit, lights Cameos, super jackpots) | 5,000,000 |
| `reel` | Fishing Reel disc (15K/spin; spins light / advance hunts; starts Bounty & Contract Multiball; lights advance bounty at the bucket) | 15,000 / spin |
| `leftLoop` | Left Loop + spinner | 500,000 (10K/spin) |
| `harpoonGate` | Pier mini-flipper shot into Harpoon Lane (quickshots; Contract collect when lit) | 250,000 / lane |
| `chumBucket` | Chum Bucket target (fills Stink Line, lights Fin in Search) | 250,000 |
| `fin` | Pop-up roaming Fin target (Flamingos, Cameo/Wizard/Search jackpots) | 500,000 |
| `fishPhone0`–`fishPhone2` | 3-bank Fish Phone standups (Skill Shot 3, Fish Phone qualify / collect, ready flamingos, wizard, Contract add-a-ball) | 100,000 / 1,000,000 bank |
| `sharkTower0`–`sharkTower2` | 3-bank Shark Tower standups (Tourists, Photo Op, Search fin, Feeding Frenzy sets & flashing targets, advance bounty at the mini lane) | 250,000 / 1,000,000 bank |
| `buoy` | Buoy standup (2 hits in window light Inner Tube) | 100,000 |
| `bumper` | Beach-ball pop bumper (Skill Shot 1, Celebration 10M perk) | 50,000 |
| `rightInlane` | Right inlane rollover (starts Salty's Knot School when SALT lit) | 25,000 |
| `miniLane` | Lane above the pier mini-flipper (Skill Shot 2, arms the Fish Phone, advance bounty when lit) | 250,000 |

## Skill Shots

- **[CH-SKL-01]** *Skill Shot 1 (Bumper)* — Plunging onto `bumper` as first switch (below peak-Y cap) awards 5,000,000 + bonus ball-save time. `covers: skillShots`
- **[CH-SKL-02]** *Skill Shot 2 (Mini Lane)* — Plunging into `miniLane` without touching `bumper` awards 10,000,000 + Beach Junk lit. `covers: skillShots`
- **[CH-SKL-03]** *Skill Shot 3 (Flashing Fish Phone)* — Hitting the flashing `fishPhone` target as the first switch after launch awards 15,000,000 + Beach Junk lit. `covers: skillShots`

## Core Progression & Modes

- **[CH-MOD-01]** *Kevin's Cameos & Backup Jackpot* — Shooting `boat` lights/starts a Cameo; making lit cameo shots raises `fin` for the Cameo Jackpot (or Backup Jackpot at `boat`) and adds +1X Flip-Flop Smack. `covers: cameo`
- **[CH-MOD-02]** *Tourists, Mayor Meltdown & Beach Closures* — Shark Tower hits place tourists at beaches; saving 3 at a beach starts a Mayor Meltdown hurry-up; collecting closes the beach (permanent 20% shot boost); 8 tourists saved awards an Extra Ball. `covers: touristsAndFlipLock`
- **[CH-MOD-03]** *Salty's Knot School* — 4 `waveRamp` shots spell S-A-L-T and light `rightInlane`; rolling `rightInlane` starts a 4-shot timed knot sequence (1st knot = +1X `ballBonusX`, 2nd+ = +1X permanent `bonusX`, timeout = `KNOT SLIPPED`). `covers: knots`
- **[CH-MOD-04]** *Rival Sharks (Bounty Hunt)* — `rightRamp` lights and starts a Rival Shark hunt (e.g. Mako-Moto); completing ramps, bumper, bucket, and reel spins finds the shark; `reel` starts the 2-ball Bounty Multiball; green shots light `SHARK!` at `boat` until `FINAL SHOT` → `reel` (`HOOKED`) → `boat` (`CAPTURED`) → Celebration Multiball. `covers: hunt`
- **[CH-MOD-08]** *Revenge of Kevin (Video Mode)* — The Fish Phone's video award freezes the table for a 30 s 8-bit mode: the flipper buttons swim Kevin left / right to chomp falling pool floats (100) and flamingos (250), lifeguard buoys cost a life (3), 2x video scoring after 5,000; an extra-ball icon floats down once; the award is 3,000 × the video score (`REVENGE OF KEVIN · VIDEO n`), never smacked. `covers: video`
- **[CH-MOD-07]** *Rival Shark Rewards* — Captured sharks' rewards last the game: Mako-Moto — reel spins count 2x toward hunts, flip-lock 30 s; Thrash — a slipped knot gets one more try at `rightInlane` (`ONE MORE TRY`), 2x multiball scoring while flip-locked; Hank Hammerhead — the left flipper (not the bumper) changes the Fish Phone award, closed-beach boosts kept through the five-beach reset; Tiger — flip-lock relit after five major shots (`FLIP-LOCK RELIT`). `covers: rewards`
- **[CH-MOD-05]** *Advance Bounty* — During a hunt (single-ball), a `reel` shot lights the `chumBucket` and a Shark Tower hit lights the `miniLane` for 10 s each; collecting adds 2,500,000 to the bounty (`ADVANCE BOUNTY · +2.5M · TOTAL …`), paid × sharks captured at the capture. `covers: advance`
- **[CH-MOD-06]** *Fish Phone Awards* — Left-bank (`fishPhone`) hits in single-ball play light the Fish Phone (3, then +1 per award); `miniLane` arms it (the bank flashes); the next bank hit collects the lit award (`FISH PHONE COLLECTED`): Super Buoys (slings 100K × chain), Super Inner Tube (`buoy` 10M + 5M a shot), Cast 'n' Catch (center / right ramp count-ups to 30M), Revenge of Kevin (the video mode), Night Search; `bumper` changes the award; all five → Super Cast 'n' Catch. `covers: fishphone`
- **[CH-PRG-02]** *Quickshots* — `miniLane` lights the `harpoonGate` for a quickshot (unless Kevin has it lit); after the harpoon lane, hit the `fin` within the timer (6 s, −1 s each, min 3 s) for (3M + 200K per tourist saved) × the quickshot multiplier (+1x each, max 7x; a miss resets it); each lights Beach Junk; the 3rd awards an Extra Ball. `covers: quickshot`
- **[CH-PRG-03]** *Flip-Flop Smack (Machete)* — Completing the Fish Phone bank in single-ball play while the smack is lit lights the inlanes; rolling either arms the smack; the next shot's scoring is multiplied (2x base, +1x permanent per cameo jackpot, first-try non-Mako capture and completed Night Search); at a 4x+ base the `harpoonGate` relights it; the Beach Junk cash-out is never smacked. `covers: smack`
- **[CH-PRG-04]** *Biscuit's Stick (Pipit)* — Each Fish Phone bank completion in single-ball play throws Biscuit's stick at a random beach shot for 15 s; fetching it pays 5M × (fetches + 1) and an award in order: +1x Flip-Flop Smack (temporary), Beach Junk lit, Inner Tube lit, Beach Junk lit, Knot School lit, then +1x Smack (an award already lit becomes +1x Smack). `covers: biscuit`
- **[CH-PRG-05]** *Salty's Bait, Tackle & Therapy (Quint's Shack)* — A made `waveRamp` (single-ball) lights the shack at `rightRamp`; with no hunt lit or running it lights a Rival Shark hunt (that shot does nothing else), otherwise a random free award: 1–2 tourists, Fish Phone lit, Beach Junk lit, quickshot 7x, Knot School lit, Inner Tube lit, +5M bonus, +1x bonus (this ball) or 5M. `covers: shack`
- **[CH-PRG-06]** *Character Combos* — In single-ball play, seven shot sequences (each step within 5 s) pay a character combo, 5M + 5M for each combo already collected (`CHARACTER COMBO · <name> · nM`): Grandma loop → right ramp → center ramp; Biscuit wave ramp → harpoon lane; Finch right ramp → center ramp → reel → harpoon lane; the Chief center ramp → right ramp → loop; the Mayor reel → harpoon lane → buoy; Salty reel → harpoon lane → boat; the Goat center ramp → right ramp → chum bucket. Each combo's first collect adds +250K to every later Mayor Meltdown and to its closed beach's boost. `covers: combos`
- **[CH-PRG-01]** *Beach Junk & Salty's Offer* — Lit Beach Junk (skill shots 2–3, the 2nd cameo boost, 8 tourists, a first-try Mako-Moto, 4 Night Search jackpots) is collected at `rightRamp` in cycle order (the right flipper changes it): Binoculars, Snorkel, Fitness Tracker, Pool Noodle, Dog Crate, Lawn Darts; all six found + a lit `rightRamp` → sell (45M–375M by unused pieces + 50M a knot; qualifies Kevin: The Contract) or keep. `covers: junk`

## Multiballs

- **[CH-MB-01]** *Stink Line, Flamingos & Kevin Multiball 1–3* — `chumBucket` fills the Stink Line to raise `fin` for Flamingos; harpooning Flamingos lights Kevin Multiball; refilling Stink Line mid-multiball awards Add-a-Ball; completing KMB awards Victory Combos; finishing KMB 3 qualifies Say Cheese, Kevin!. `covers: kmb`
- **[CH-MB-02]** *Tourist Taxi (Rescue Multiball)* — Closing all 5 beaches queues Tourist Taxi (or choice on odd waves); save waiting tourists, spot the shark via Fish Phone bank, and collect Taxi Jackpots / Super Jackpot. `covers: taxi`
- **[CH-MB-03]** *Missing Sunscreen (Search Multiball)* — Alternate 5-beach closure multiball: light `fin` via `chumBucket` or Shark Tower, collect Fin Jackpots, then 5 Shark Jackpots at `boat`. `covers: search`
- **[CH-MB-04]** *Victory Combos* — Finishing a multiball activates timed Victory Combos on beach shots with closed-beach boosts. `covers: victoryAndBonus`
- **[CH-MB-05]** *Kevin: The Contract (Great White Bounty)* — With all four rival sharks captured (or Beach Junk sold), `rightRamp` lights and starts it; `reel` starts a 6-ball multiball (30 s save); beach shots raise it (`CONTRACT RAISED`), three `boat` hits light the `harpoonGate` (`HARPOON LANE LIT`), the harpoon lane collects (raised + 5M per ball) × sharks captured (`CONTRACT COLLECT`); once per game. `covers: contract`
- **[CH-MB-06]** *Night Search (Fish Phone Multiball)* — The Fish Phone's Night Search award starts a 2-ball multiball: lit beach shots pay `NIGHT SEARCH JACKPOT n` (2M + 250K each), 4 jackpots light Beach Junk, 8 light a 10 s super at `boat`, victory combos follow. `covers: fishphone`

## Wizard Mode

- **[CH-WIZ-05]** *Cameo Challenges* — After the Sandcastle Festival each cameo can be replayed as a challenge: a `boat` hit lights it, its beach shot starts it; boosting is off, 30 s, scoring 2x; completing one raises that start shot's multiplier +1x for the rest of the game (stacks with the Flip-Flop Smack; doesn't raise the Smack). `covers: challenge`
- **[CH-WIZ-04]** *Sandcastle Festival Fireworks (4th of July mini-wizard)* — With all five cameos played, the lit `centerRamp` starts it (single ball, plays alone, ahead of Say Cheese, Kevin!): each beach shot's inserts creep toward closing (one every 8 s, four to close); a lit beach shot is a firework (1M) and moves its inserts back; `fishPhone` targets are fireworks without moving inserts; a 4th shot in a row at one beach doesn't count; `harpoonGate` resets every timer; every 25 fireworks light a `boat` super jackpot (10M × open beaches) that reopens a closed beach; it ends when all five are closed (or with the ball); each firework adds 150K to SUPER CELEBRATION jackpots. `covers: festival`

- **[CH-WIZ-01]** *Say Cheese, Kevin! (End-to-End)* — Lit at `centerRamp` after KMB 3: Phase 1 Bad Day (6 shots + `rightRamp` hurry-up) → Phase 2 Clash on the Crow's Nest (`fishPhone0`–`2` → `centerRamp` → 3 `boat` bashes + `leftLoop` hurry-up) → Phase 3 The Photo Op (3× `fin` + `towerLit`, final `fin` → `boat` `KEVIN SAID CHEESE`). `covers: wizard`
- **[CH-WIZ-02]** *Keep Chumming & Relight* — Choosing Keep Chumming at lit `centerRamp` defers the wizard mode; filling a fresh 4-hit Stink Line at `chumBucket` relights `SAY CHEESE, KEVIN! RELIT`. `covers: chumming`
- **[CH-WIZ-03]** *Super Celebration (6-Ball Finale)* — Follows wizard completion with 6 balls (`2...6`), escalating Celebration Jackpots (250K + 75K each), 1.2M Super Jackpot at `boat`, Rescue 10M `bumper` perk, and ends the game when finished. `covers: celebration`

## Saves, Extras & Specials

- **[CH-SAV-01]** *Ball Save* — 10 s + skill-shot bonus ball save on each ball; multiball ball save auto-serves drained balls. `covers: innerTubeAndTilt`
- **[CH-SAV-02]** *Inner Tube Save (Buoy + Action)* — Two `buoy` hits within the double-hit window light Inner Tube; pressing Action arms a shortening window that fires a left-outlane drain back up (+1,000,000). `covers: innerTubeAndTilt`
- **[CH-SAV-03]** *Flip-Lock (Action on Pier Flipper)* — During multiball, pressing Action while holding a ball on the raised pier flipper locks it raised for 20 s (30 s after Mako-Moto), once per ball (unlimited after Tiger). `covers: touristsAndFlipLock`

## Bonus, Multipliers & Tilt

- **[CH-BON-01]** *End-of-Ball Bonus* — Tallies `(ballBonus + frenzyBank) × (bonusX + ballBonusX)` where major shots add 250K and other non-spinner switches add 25K. `covers: victoryAndBonus`
- **[CH-BON-02]** *Feeding Frenzy* — Complete Shark Tower sets (2 for the first, then 5, 8, …) start a 20 s Feeding Frenzy (`FEEDING FRENZY!`): the flashing `sharkTower` targets bank base × 1, 2, 3 into `frenzyBank` (paid in every end-of-ball bonus, `BANKED …`); every other switch raises the base (+75K, spins +15K); each later frenzy +250K; a flashing hit adds 2.5M to a running hunt's bounty. `covers: frenzy`
- **[CH-NEG-01]** *Tilt Wipes Bonus, Flip-Lock & Captures* — Tilting ends Flip-Lock, disables flippers, blocks Bounty captures, and awards `TILT · NO BONUS`. `covers: innerTubeAndTilt`
- **[CH-NEG-02]** *Exclusive Mode Isolation* — While Rescue, Search, Bounty / Contract MB, Night Search, Wizard, or Super Celebration runs, Stink Line, Knots, Feeding Frenzy, hunt tasks, Beach Junk collection and other exclusive modes do not stack. `covers: taxi,search`
