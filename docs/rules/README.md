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
| [Chomp](chomp.md) | 20 | 13 | 13 | 7 | 65% | `calibrate`, `cameo`, `celebration`, `chumming`, `hunt`, `innerTubeAndTilt`, `kmb`, `knots`, `search`, `taxi`, `wizard` |
| [Cthulhu Rising](cthulhu.md) | 18 | 13 | 13 | 5 | 72% | `awakening`, `calibrate`, `lanesAndSigils`, `ritual`, `savesAndTilt`, `tomes` |
| [Grand Tour](grandtour.md) | 20 | 15 | 15 | 5 | 75% | `calibrate`, `liftoff`, `mercury`, `moonshot`, `orbt`, `pluto`, `rocketWord`, `samples`, `saturnAndUranus`, `savesAndTilt`, `sun`, `venusAndMars` |
| [Grey Invasion](greyinvasion.md) | 19 | 15 | 15 | 4 | 79% | `calibrate`, `lanes`, `mothership`, `multiball`, `savesAndTilt`, `waves` |
| [The Lamplight](lamplight.md) | 15 | 13 | 13 | 2 | 87% | `armchair`, `calibrate`, `fireplace`, `loft`, `loopCombo`, `requests`, `rushAndFestival`, `savesAndTilt` |
| [Monsoon](monsoon.md) | 14 | 9 | 9 | 5 | 64% | `calibrate`, `lanesAndBanks`, `monsoon`, `savesAndTilt`, `superbloom` |
| [Neon Labyrinth](neon.md) | 11 | 5 | 5 | 6 | 45% | `breach`, `calibrate`, `core`, `kickback`, `switchyard`, `tiltAndDrain` |
| [Quest & Flipper](quest.md) | 13 | 8 | 8 | 5 | 62% | `calibrate`, `drainAndTilt`, `escape`, `guards`, `treant`, `witch` |
| **Total** | **130** | **91** | **91** | **39** | **70%** | |
<!-- COVERAGE_END -->
