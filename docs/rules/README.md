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
| [9 to Alive](alive.md) | 27 | 27 | 27 | 0 | 100% | `barricade`, `breakCoolers`, `cafeteriaLine`, `conferenceMeeting`, `copyBarricade`, `copyJam`, `cubicleAlarm`, `cubicleConga`, `cubicleWalls`, `execSafe`, `floorBarricades`, `floorDrop`, `gymBelt`, `hordeAtDoor`, `hordeClimb`, `hrForm`, `kickback`, `lobbyDoor`, `lobbyDrain`, `lobbyLocked`, `mailSort`, `outlaneSave`, `roofEscape`, `serverLock`, `tilt`, `upstairs`, `zombies`, `zombiesBlock` |
| [Chomp](chomp.md) | 35 | 35 | 35 | 0 | 100% | `advance`, `beachReset`, `biscuit`, `calibrate`, `cameo`, `cameoBoostTime`, `cameoFlamingo`, `cameoPond`, `cameoRaft`, `cameoScars`, `cameoSkinny`, `celebration`, `celebrationMassive`, `celebrationPerks`, `challenge`, `choiceAlternate`, `chumming`, `combos`, `combosMultiball`, `contract`, `festival`, `festivalMore`, `fishAwards`, `fishphone`, `frenzy`, `frenzyMore`, `hunt`, `huntHank`, `huntThrash`, `huntTiger`, `innerTubeAndTilt`, `junk`, `junkDarts`, `junkKeep`, `junkPieces`, `kevinBarrel`, `kmb`, `kmb1Full`, `kmb2Full`, `kmb3Full`, `knots`, `meltdown`, `quickMiss`, `quickshot`, `rewards`, `rewardsHank`, `rewardsThrash`, `search`, `searchFull`, `searchTimeout`, `shack`, `shackAwards`, `skillRefusals`, `skillShots`, `smack`, `smackRelight`, `taxi`, `taxiFull`, `touristsAndFlipLock`, `tubeSaves`, `victoryAndBonus`, `victoryChain`, `video`, `videoAward`, `wizard`, `wizardFail` |
| [Cthulhu Rising](cthulhu.md) | 18 | 18 | 18 | 0 | 100% | `awakening`, `calibrate`, `chance`, `kickback`, `lanesAndSigils`, `retriesAndEscapes`, `ritual`, `savesAndTilt`, `skillShot`, `tilt`, `tome2Finish`, `tomeAwards`, `tomeMystery`, `tomeRetries`, `tomes` |
| [Grand Tour](grandtour.md) | 20 | 20 | 20 | 0 | 100% | `ballSave`, `bonus`, `calibrate`, `chance`, `combos`, `extraBall`, `jupiter`, `kickback`, `liftoff`, `marsOrbits`, `marsTargets`, `mercury`, `moonshot`, `neptune`, `orbt`, `pluto`, `plutoDrain`, `plutoTimer`, `ringMoon`, `rocketPost`, `rocketWord`, `samples`, `skillMiss`, `skillShot`, `starMultiplier`, `stopRetry`, `sun`, `sunTimer`, `tilt`, `timeoutJupiter`, `timeoutMars`, `timeoutMercury`, `timeoutMoon`, `timeoutNeptune`, `timeoutSaturn`, `timeoutUranus`, `timeoutVenus`, `uranus`, `venus` |
| [Grey Invasion](greyinvasion.md) | 19 | 19 | 19 | 0 | 100% | `bonus`, `calibrate`, `chance`, `hangarLanes`, `hangarRamps`, `lanes`, `mothership`, `mothershipEscape`, `multiball`, `saves`, `skillShot`, `tilt`, `waveTimeout`, `waves` |
| [Kaiju Protocol: Claude Cut](kaiju-claude-cut.md) | 18 | 18 | 18 | 0 | 100% | `apexRex`, `ballSave`, `ballSaveFirst`, `ballSaveTimeout`, `bonus`, `calibrate`, `cityRebuild`, `cradleSettle`, `evacMultiball`, `evacSave`, `evacTwoTowers`, `extraBall`, `fastShots`, `fights`, `fireAt`, `firstKaijuFinish`, `guardRailgunBase`, `hexShield`, `hurryUp`, `inlaneJamTop`, `kickback`, `mechaFromKaiju`, `mechaMultiball`, `multiplier`, `omegaFail`, `omegaNotEarly`, `omegaProtocol`, `oneMultiball`, `portalBusy`, `protocol2`, `protocol2Stomp`, `protocol2Surge`, `railgun`, `railgunFinisher`, `railgunLoad`, `railgunNoKill`, `railgunRace`, `railgunReset`, `railgunStates`, `scoopQueue`, `shield`, `skillMiss`, `skillShot`, `skylineChannels`, `stompFootTime`, `surgeRailgun`, `tideAfterRailgun`, `tideSkipFirst`, `tidebreaker`, `tilt`, `tiltLosses`, `voltjaw` |
| [Kaiju Protocol](kaiju.md) | 14 | 14 | 14 | 0 | 100% | `calibrate`, `evacuationMultiball`, `hexShieldAndRebuild`, `kaijuBattleTrackA`, `mechaDeployment`, `omegaProtocol`, `savesBonusAndTilt`, `skillShotAndDef`, `towersAndSubway` |
| [The Lamplight](lamplight.md) | 15 | 15 | 15 | 0 | 100% | `armchair`, `calibrate`, `catGift`, `chance`, `fireplace`, `loft`, `loopCombo`, `noSave`, `plungeAndCat`, `requests`, `rushAndFestival`, `saves`, `tilt` |
| [Monsoon](monsoon.md) | 14 | 14 | 14 | 0 | 100% | `calibrate`, `chance`, `dustStorm`, `lanesAndBanks`, `monsoon`, `multiplierCap`, `outlaneSave`, `paintRegions`, `saves`, `skillAndKickback`, `superbloom`, `tilt` |
| [Neon Labyrinth](neon.md) | 17 | 17 | 12 | 0 | 100% | `ballSave`, `breach`, `bumper`, `calibrate`, `climbMultiplier`, `core`, `floorsAndPortals`, `kickback`, `lock`, `multiplierAndSave`, `stream`, `switchyard`, `tiltAndDrain`, `tiltForfeitsBonus`, `tiltOnRow2ForfeitsBonus`, `toll`, `word` |
| [Quest & Flipper](quest.md) | 12 | 12 | 12 | 0 | 100% | `calibrate`, `drainAndTilt`, `escape`, `guards`, `moons`, `plungeGhostRoots`, `treant`, `wisps`, `witch`, `witchBanish` |
| **Total** | **209** | **209** | **204** | **0** | **100%** | |
<!-- COVERAGE_END -->
