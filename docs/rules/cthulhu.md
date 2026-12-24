---
table: Cthulhu Rising
slug: cthulhu
prefix: CTH
scene: GreyInvasionPinball/Cthulhu/CthTableScene.swift
balls: 3
---

# Cthulhu Rising — Rulesheet

## Overview

A 3-ball cosmic-horror story table in three acts: **Act 1 (Research)** earns clues to read three Tomes at the Library, **Act 2 (The Ritual)** is a 2-ball multiball lighting five candles, and **Act 3 (The Awakening)** is a 3-ball finale where Cthulhu rises to be banished. Banishing Cthulhu starts Cycle 2+ with all campaign awards multiplied by the cycle number.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `library` | Library scoop (starts Tomes & Ritual) | 1,500 |
| `lagoon` | Lagoon scoop (upper-flipper shot) | 1,500 |
| `rightRamp` | Right ramp (pages in Tome I, finish Tome III, tentacle hits) | 2,500 |
| `orbit` | Top orbit + spinner (pages in Tome I, tentacle hits) | 1,000 (100/500 spin) |
| `sigil0`–`sigil3` | 4-bank Sigil drop targets | 250 each / 5,000 bank |
| `lane0`–`lane2` | Top rollover lanes (multiplier 1X–5X, clues) | 500 lit / 50 repeat |
| `bumper` | Pop bumpers | 100 |

## Skill Shots

- **[CTH-SKL-01]** *Top Lane Skill Shot* — Plunging into the lit skill-shot top lane awards 10,000 pts. `covers: skillShot,chance` `asserted: full`

## Core Progression & Modes

- **[CTH-PRG-01]** *Earn Clues to Light Library* — Making 2 major shots, completing `lane0`–`lane2`, or clearing `sigil0`–`sigil3` during Research lights the Library for the next Tome. `covers: tomes,lanesAndSigils` `asserted: full`
- **[CTH-MOD-01]** *Tome I: Necronomicon* — 50 s timer: turn 40 pages (1 per spinner spin at 500 pts, 10 per `rightRamp`) to finish Tome I (+25,000 × cycle). Every finished tome (I, II or III) also pays one random mystery award, each a third of the time: the kickback lit, +1X, or 50,000 × cycle (the points also stand in for a kickback already lit and a multiplier already at 5X). `covers: tomes,tomeRetries,tomeMystery,tomeAwards,chance` `asserted: full`
- **[CTH-MOD-02]** *Tome II: Pnakotic Manuscripts* — 30 s timer: hit 2 random lit glyph shots (5,000 each) to finish Tome II (+50,000 × cycle). `covers: tomes,tomeRetries,tome2Finish,chance` `asserted: full`
- **[CTH-MOD-03]** *Tome III: Sea Captain's Log* — Untimed: break all 4 `sigil0`–`sigil3` seals (+5,000), then shoot `rightRamp` to finish Tome III (+75,000 × cycle) and light the Ritual. `covers: tomes` `asserted: full`
- **[CTH-MOD-04]** *Tome Timeout Preserves Progress* — Running out of time on Tome I or II returns to `libraryLit` and keeps pages/glyphs already earned for the retry. `covers: tomeRetries` `asserted: full`

## Multiballs

- **[CTH-MB-01]** *The Ritual Start* — Shooting `library` when `ritualLit` starts the 2-ball Ritual multiball (`THE RITUAL BEGINS`). `covers: ritual` `asserted: full`
- **[CTH-MB-02]** *Light Five Candles → Summoning* — Hitting all 5 ritual shots (`orbit`, `rightRamp`, `library`, `lagoon`, `sigil`) awards 10,000 per candle, 100,000 Summoning bonus, and immediately launches The Awakening. `covers: ritual,retriesAndEscapes` `asserted: full`
- **[CTH-MB-03]** *Ritual Falter Retains Candles* — Draining to 1 ball during the Ritual returns to `ritualLit` while keeping all already-lit candles. `covers: retriesAndEscapes` `asserted: full`

## Wizard Mode

- **[CTH-WIZ-01]** *The Awakening Start* — Completing all 5 candles (or re-entering `library` with 5 candles lit) launches the 3-ball Awakening finale (`THE AWAKENING! CTHULHU RISES`). `covers: ritual,awakening,retriesAndEscapes` `asserted: full`
- **[CTH-WIZ-02]** *Cut Four Tentacles → Eye Open* — 4 tentacle hits via Cthulhu, `rightRamp`, or `orbit` (5,000 + 25,000 cut each) open the Eye. `covers: awakening` `asserted: full`
- **[CTH-WIZ-03]** *Strike the Eye → Banish Cthulhu* — 3 direct hits on Cthulhu while the Eye is open (250,000 each) banish Cthulhu (+1,000,000) and advance to Cycle 2+. `covers: awakening` `asserted: full`
- **[CTH-WIZ-04]** *Cthulhu Escape Preserves Eye Hits* — Draining to 1 ball during the Awakening resets tentacles to 4, keeps all 5 candles and `eyeHits`, and relights `library`. `covers: retriesAndEscapes` `asserted: full`

## Saves, Extras & Specials

- **[CTH-SAV-01]** *Elder Sign Ball Save* — Early drains return the ball without losing `ballsLeft` or `multiplier`. `covers: savesAndTilt` `asserted: full`
- **[CTH-SAV-02]** *Kickback & Outlane Save* — Completing the Sigil bank / lighting kickback saves a ball draining down the left outlane. `covers: kickback` `asserted: full`

## Bonus, Multipliers & Tilt

- **[CTH-BON-01]** *Top Lane Multiplier (1X–5X)* — Completing `lane0`–`lane2` raises playfield `multiplier` up to 5X; resets to 1X on ball drain. `covers: lanesAndSigils` `asserted: full`
- **[CTH-NEG-01]** *Single Sigil Not a Clue* — Hitting a single `sigil` target during Research does not earn a clue; only completing the full 4-target bank does. `covers: lanesAndSigils` `asserted: full`
- **[CTH-NEG-02]** *Tilt Wipes Bonus & Flippers* — Tilting disables flippers and forfeits end-of-ball bonus. `covers: tilt` `asserted: full`
