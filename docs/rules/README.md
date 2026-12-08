# Pinball Lab — Standardized Table Rulesheets

This directory holds the canonical, machine-checked rulesheet for every Pinball Lab table. Each file follows a single standard so players, designers, and automated `RulesLab` tests share one source of truth.

## Standard Format

Every table rulesheet (`docs/rules/<slug>.md`) uses:

1. **YAML Frontmatter**
   ```yaml
   ---
   table: Table Display Name
   slug: <cli_slug>
   prefix: <2-3 letter ID prefix>
   scene: GreyInvasionPinball/.../TableScene.swift
   balls: 3 # or "HP-based (30 HP)"
   ---
   ```
2. **Standard Sections (in order)**
   - `## Overview`
   - `## Canonical Shots & Switches` (exact `rulesCannon` / `ShotLab` names)
   - `## Skill Shots`
   - `## Core Progression & Modes`
   - `## Multiballs`
   - `## Wizard Mode`
   - `## Saves, Extras & Specials`
   - `## Bonus, Multipliers & Tilt`
3. **Stable Rule IDs**
   Every testable rule is a bullet with a bracketed ID and a `covers:` tag:
   ```markdown
   - **[PREFIX-CAT-NN]** *Short Name* — Concrete trigger, mechanic, and scoring/state effect. `covers: <script1,script2 | untested>`
   ```
   - **Categories (`CAT`)**:
     - `SKL` — Skill shots & plunge rules
     - `PRG` — Core progression, locks, banks, lanes
     - `MOD` — Timed/untimed modes & hurry-ups
     - `MB` — Multiballs & jackpots
     - `WIZ` — Wizard mode & finales
     - `SAV` — Ball save, kickback, outlane saves, extra balls, flip-lock
     - `BON` — End-of-ball bonus, multipliers, combos
     - `NEG` — Negative / guard rules (tilt wipe, guarded targets, exclusive-mode blocking)

## Auditing & Syncing Coverage

Run the rules audit tool from the project root:

```bash
python3 tools/rules_doc.py                 # full 8-table coverage matrix + live health status
python3 tools/rules_doc.py --untested      # list every untested rule ID across all tables
python3 tools/rules_doc.py --table chomp   # audit one table in detail
python3 tools/rules_doc.py --check         # exit non-zero if any covers: script is missing in Swift
python3 tools/rules_doc.py --sync          # refresh the table below
```

<!-- COVERAGE_START -->
## Live Coverage Summary

| Table | Rules | Covered | Live Pass | Untested | Coverage | Swift Scripts |
| :--- | ---: | ---: | ---: | ---: | ---: | :--- |
| [Chomp](chomp.md) | 20 | 17 | 17 | 3 | 85% | `calibrate`, `cameo`, `celebration`, `chumming`, `hunt`, `innerTubeAndTilt`, `kmb`, `knots`, `search`, `skillShots`, `taxi`, `victoryAndBonus`, `wizard` |
| [Cthulhu Rising](cthulhu.md) | 18 | 18 | 18 | 0 | 100% | `awakening`, `calibrate`, `lanesAndSigils`, `retriesAndEscapes`, `ritual`, `savesAndTilt`, `skillShot`, `tomes` |
| [Grand Tour](grandtour.md) | 20 | 20 | 20 | 0 | 100% | `calibrate`, `jupiterAndNeptune`, `kickbackAndBonus`, `liftoff`, `mercury`, `moonshot`, `orbt`, `pluto`, `rocketWord`, `samples`, `saturnAndUranus`, `savesAndTilt`, `stopRetry`, `sun`, `venusAndMars` |
| [Grey Invasion](greyinvasion.md) | 19 | 19 | 19 | 0 | 100% | `calibrate`, `lanes`, `mothership`, `multiball`, `savesAndTilt`, `skillAndBonus`, `waveAndEscape`, `waves` |
| [The Lamplight](lamplight.md) | 15 | 13 | 13 | 2 | 87% | `armchair`, `calibrate`, `fireplace`, `loft`, `loopCombo`, `requests`, `rushAndFestival`, `savesAndTilt` |
| [Monsoon](monsoon.md) | 14 | 13 | 13 | 1 | 93% | `calibrate`, `dustStorm`, `lanesAndBanks`, `monsoon`, `savesAndTilt`, `skillAndKickback`, `superbloom` |
| [Neon Labyrinth](neon.md) | 11 | 8 | 8 | 3 | 73% | `breach`, `calibrate`, `core`, `floorsAndPortals`, `kickback`, `switchyard`, `tiltAndDrain` |
| [Quest & Flipper](quest.md) | 13 | 10 | 10 | 3 | 77% | `calibrate`, `drainAndTilt`, `escape`, `guards`, `treant`, `wisps`, `witch`, `witchBanish` |
| **Total** | **130** | **118** | **118** | **12** | **91%** | |
<!-- COVERAGE_END -->
