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
| [Chomp](chomp.md) | 35 | 35 | 35 | 0 | 100% | `advance`, `beachReset`, `biscuit`, `calibrate`, `cameo`, `cameoBoostTime`, `cameoFlamingo`, `cameoPond`, `cameoRaft`, `cameoScars`, `cameoSkinny`, `celebration`, `celebrationMassive`, `celebrationPerks`, `challenge`, `choiceAlternate`, `chumming`, `combos`, `combosMultiball`, `contract`, `festival`, `festivalMore`, `fishAwards`, `fishphone`, `frenzy`, `frenzyMore`, `hunt`, `huntHank`, `huntThrash`, `huntTiger`, `innerTubeAndTilt`, `junk`, `junkDarts`, `junkKeep`, `junkPieces`, `kevinBarrel`, `kmb`, `kmb1Full`, `kmb2Full`, `kmb3Full`, `knots`, `meltdown`, `quickMiss`, `quickshot`, `rewards`, `rewardsHank`, `rewardsThrash`, `search`, `searchFull`, `searchTimeout`, `shack`, `shackAwards`, `skillRefusals`, `skillShots`, `smack`, `smackRelight`, `taxi`, `taxiFull`, `touristsAndFlipLock`, `tubeSaves`, `victoryAndBonus`, `victoryChain`, `video`, `videoAward`, `wizard`, `wizardFail` |
| [Cthulhu Rising](cthulhu.md) | 18 | 18 | 18 | 0 | 100% | `awakening`, `calibrate`, `chance`, `kickback`, `lanesAndSigils`, `retriesAndEscapes`, `ritual`, `savesAndTilt`, `skillShot`, `tilt`, `tome2Finish`, `tomeAwards`, `tomeMystery`, `tomeRetries`, `tomes` |
| [Grand Tour](grandtour.md) | 20 | 20 | 20 | 0 | 100% | `ballSave`, `bonus`, `calibrate`, `chance`, `combos`, `extraBall`, `jupiter`, `kickback`, `liftoff`, `marsOrbits`, `marsTargets`, `mercury`, `moonshot`, `neptune`, `orbt`, `pluto`, `plutoDrain`, `plutoTimer`, `ringMoon`, `rocketPost`, `rocketWord`, `samples`, `skillMiss`, `skillShot`, `starMultiplier`, `stopRetry`, `sun`, `sunTimer`, `tilt`, `timeoutJupiter`, `timeoutMars`, `timeoutMercury`, `timeoutMoon`, `timeoutNeptune`, `timeoutSaturn`, `timeoutUranus`, `timeoutVenus`, `uranus`, `venus` |
| [Grey Invasion](greyinvasion.md) | 19 | 19 | 19 | 0 | 100% | `bonus`, `calibrate`, `chance`, `hangarLanes`, `hangarRamps`, `lanes`, `mothership`, `mothershipEscape`, `multiball`, `saves`, `skillShot`, `tilt`, `waveTimeout`, `waves` |
| [The Lamplight](lamplight.md) | 15 | 15 | 15 | 0 | 100% | `armchair`, `calibrate`, `catGift`, `chance`, `fireplace`, `loft`, `loopCombo`, `noSave`, `plungeAndCat`, `requests`, `rushAndFestival`, `saves`, `tilt` |
| [Monsoon](monsoon.md) | 14 | 14 | 14 | 0 | 100% | `calibrate`, `chance`, `dustStorm`, `lanesAndBanks`, `monsoon`, `multiplierCap`, `outlaneSave`, `paintRegions`, `saves`, `skillAndKickback`, `superbloom`, `tilt` |
| [Neon Labyrinth](neon.md) | 11 | 11 | 11 | 0 | 100% | `breach`, `calibrate`, `core`, `floorsAndPortals`, `kickback`, `multiplierAndSave`, `switchyard`, `tiltAndDrain` |
| [Quest & Flipper](quest.md) | 13 | 13 | 13 | 0 | 100% | `calibrate`, `drainAndTilt`, `escape`, `guards`, `plungeGhostRoots`, `treant`, `wisps`, `witch`, `witchBanish` |
| **Total** | **145** | **145** | **145** | **0** | **100%** | |
<!-- COVERAGE_END -->
