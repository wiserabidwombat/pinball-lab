# Rules Lab lines that are still missing: CHOMP!, Neon, Kaiju, Quest (2026-12-29)

For the four tables' own threads. Written by the lab side; **no table file was changed**. Each table has a patch with the exact lines, all of them for the Rules Lab (`#if DEBUG`):

- `rules-lab-lines-2026-12-29-chomp.patch`: 51 new scripts. 1,011 checks pass.
- `rules-lab-lines-2026-12-29-neon.patch`: 22 new scripts. 213 of the 214 new checks pass; the other shows the tilt question below.
- `rules-lab-lines-2026-12-29-kaiju.patch`: 26 new scripts. 316 checks pass.
- `rules-lab-lines-2026-12-29-quest.patch`: 15 new scripts. 211 checks pass.

How to use one: `git apply --check docs/rules/rules-lab-lines-2026-12-29-<table>.patch`, then without `--check`. They were cut from the working copies of 29 December, uncommitted changes included, so if the check complains, put the lines in by hand. Then run the table's Rules Lab and `python3 tools/rules_doc.py --table <table>`.

The scripts ran on the Mac in a scratch copy with these patches in it, the old scripts and the new ones together (Neon's room scripts each in their room). They also passed six more times with the balls nudged onto other paths. They have not run in the table itself.

The rulesheet lines in each patch add the new scripts to `covers:` and tag a rule `asserted: full` only where the last column says so. Where the sheet and the code disagree, someone has to pick which is right; the scripts check what the code does now.

## CHOMP!

51 new scripts. With them 31 of the 35 rules below are, as I read the sheet, checked in full; 4 need something first.

Changes: `GreyInvasionPinball/Chomp/ChompTableScene.swift` (+477 lines), `GreyInvasionPinball/Chomp/ChompVideo.swift` (+9 lines), `docs/rules/chomp.md` (+35 lines).

| Rule | New scripts | Before it counts as checked in full |
|---|---|---|
| CH-SKL-01 Skill Shot 1 (Bumper) | `skillFull` | Nothing: tag it |
| CH-SKL-02 Skill Shot 2 (Mini Lane) | `skillFull` | Nothing: tag it |
| CH-SKL-03 Skill Shot 3 (Flashing Fish Phone) | `skillFull` | That a Fish Phone target which isn't flashing pays nothing isn't checked: the ball often bounces on to the flashing one. |
| CH-MOD-01 Kevin's Cameos & Backup Jackpot | `cameoFull`, `cameoBackup` | Nothing: tag it |
| CH-MOD-02 Tourists, Mayor Meltdown & Beach Closures | `beachFull`, `beachMultiball` | The sheet says a permanent 20% shot boost; the code adds it only to cameo shots that score at that beach. |
| CH-MOD-03 Salty's Knot School | `knotsFull`, `knotsDrain` | The sheet says a 4-shot knot; the code has 3 or 4 shots, on 12, 10, 8 and 6 s. |
| CH-MOD-04 Rival Sharks (Bounty Hunt) | `huntFull` | Nothing: tag it |
| CH-MOD-08 Revenge of Kevin (Video Mode) | `videoFull`, `videoPays` | Nothing: tag it |
| CH-MOD-07 Rival Shark Rewards | `rewardsMako`, `rewardsFull` | Nothing: tag it |
| CH-MOD-05 Advance Bounty | `huntFull` | Nothing: tag it |
| CH-MOD-06 Fish Phone Awards | `fishBuoys`, `fishTube`, `fishCast` | Nothing: tag it |
| CH-PRG-02 Quickshots | `quickFull`, `quickKevin` | Nothing: tag it |
| CH-PRG-03 Flip-Flop Smack (Machete) | `smackFull`, `smackMultiball` | Nothing: tag it |
| CH-PRG-04 Biscuit's Stick (Pipit) | `biscuitFull`, `biscuitTubeOut` | Nothing: tag it |
| CH-PRG-05 Salty's Bait, Tackle & Therapy (Quint's Shack) | `shackFull` | Nothing: tag it |
| CH-PRG-06 Character Combos | `combosFull` | Nothing: tag it |
| CH-PRG-01 Beach Junk & Salty's Offer | `junkFull`, `junkContract` | Nothing: tag it |
| CH-MB-01 Stink Line, Flamingos & Kevin Multiball 1–3 | `kmbFull`, `kmb3Wizard` | Nothing: tag it |
| CH-MB-02 Tourist Taxi (Rescue Multiball) | `taxiMore` | Nothing: tag it |
| CH-MB-03 Missing Sunscreen (Search Multiball) | `searchMore` | Nothing: tag it |
| CH-MB-04 Victory Combos | `victoryFull` | Nothing: tag it |
| CH-MB-05 Kevin: The Contract (Great White Bounty) | `contractFull`, `contractTasks` | Nothing: tag it |
| CH-MB-06 Night Search (Fish Phone Multiball) | `nightFull` | Nothing: tag it |
| CH-WIZ-05 Cameo Challenges | `challengeFull` | Nothing: tag it |
| CH-WIZ-04 Sandcastle Festival Fireworks (4th of July mini-wizard) | `festivalFull` | Nothing: tag it |
| CH-WIZ-01 Say Cheese, Kevin! (End-to-End) | `wizardFull` | Nothing: tag it |
| CH-WIZ-02 Keep Chumming & Relight | `chummingFull` | Nothing: tag it |
| CH-WIZ-03 Super Celebration (6-Ball Finale) | `celebrationFull` | The 1.2M super holds only after two jackpots; the sheet doesn't say so. |
| CH-SAV-01 Ball Save | `saveFull` | Nothing: tag it |
| CH-SAV-02 Inner Tube Save (Buoy + Action) | `tubeFull` | Nothing: tag it |
| CH-SAV-03 Flip-Lock (Action on Pier Flipper) | `lockFull` | Nothing: tag it |
| CH-BON-01 End-of-Ball Bonus | `bonusFull` | Nothing: tag it |
| CH-BON-02 Feeding Frenzy | `frenzyFull` | Nothing: tag it |
| CH-NEG-01 Tilt Wipes Bonus, Flip-Lock & Captures | `tiltFull`, `tiltCapture` | Nothing: tag it |
| CH-NEG-02 Exclusive Mode Isolation | `aloneTaxi`, `aloneSearch`, `aloneNight`, `aloneWizard`, `aloneCelebration`, `aloneContract` | Nothing: tag it |

## Neon Labyrinth

22 new scripts. With them 15 of the 21 rules below are, as I read the sheet, checked in full; 6 need something first.

Changes: `GreyInvasionPinball/NeonLabyrinth/NlPowerRingRoom.swift` (+1 lines), `GreyInvasionPinball/NeonLabyrinth/NlSentinelRoom.swift` (+9 lines), `GreyInvasionPinball/NeonLabyrinth/NlTableScene.swift` (+161 lines), `GreyInvasionPinball/NeonLabyrinth/NlWhackRoom.swift` (+1 lines), `docs/rules/neon.md` (+21 lines).

| Rule | New scripts | Before it counts as checked in full |
|---|---|---|
| NL-SKL-01 Up From Below | `newBallFull`, `saveTooLate` | Nothing: tag it |
| NL-PRG-01 Data Vault (Corridor) | `vaultFull`, `wayOnFull` | Nothing: tag it |
| NL-PRG-02 Switchyard (Junction) | `switchyardFull` | Nothing: tag it |
| NL-PRG-03 Room Portal Transitions | `vaultFull`, `wayOnFull` | Nothing: tag it |
| NL-PRG-04 Drain Drops a Row | `dropFull` | Nothing: tag it |
| NL-PRG-05 Word (Corridor) | `wordFull`, `wordShift` | Nothing: tag it |
| NL-PRG-06 Toll Gate (Corridor) | `tollFull` | Nothing: tag it |
| NL-PRG-07 Data Stream (Junction) | `streamFull` | In the test maze this room has one open exit, so turning the current from exit to exit is not checked. |
| NL-PRG-08 Bumper Cluster (Corridor) | `bumperFull` | Nothing: tag it |
| NL-PRG-09 Lock (Junction) | `lockFull` | One open exit in the test maze, so the pointer's sweep over several is not checked. |
| NL-PRG-10 Gravity Well (Junction) | `wellFull`, `wellByItself` | One open exit in the test maze, so the beam's sweep over several is not checked. |
| NL-PRG-11 Power Ring (Corridor) | `ringFull` | Nothing: tag it |
| NL-PRG-12 Sentinel (Corridor) | `sentinelFull` | Nothing: tag it |
| NL-PRG-13 Whack-a-Mole (Corridor) | `whackFull`, `whackPurge` | In the bottom row a purge loses the ball. Dropping it to the cell below needs the room higher up. |
| NL-MB-01 Core Multiball | `coreFull` | Nothing: tag it |
| NL-WIZ-01 The Core | `coreFull` | Unlocking the 4 × 4 mazes never happens in the test maze: try it by hand. |
| NL-SAV-01 Kickback & Outlane Save | `outlanesFull` | Nothing: tag it |
| NL-SAV-02 Ball Save | `newBallFull`, `saveTooLate` | Nothing: tag it |
| NL-BON-01 Row Multiplier | `bonusFull` | Nothing: tag it |
| NL-BON-02 End-of-Ball Bonus | `bonusFull` | Nothing: tag it |
| NL-NEG-01 Tilt | `tiltFull` | The sheet says no scoring while tilted; the code still pays 500 for a target. `tiltFull` fails on purpose until one of them changes. The same goes for slings, the vault's breach and core hits, by reading the code. |

These scripts need their room in A1 (`NL_ROOM=…`), so they fail in an ordinary `all` run: `wellFull` in GravityWell, `wellByItself` in GravityWell, `ringFull` in PowerRing, `sentinelFull` in Sentinel, `whackFull` in Whack, `whackPurge` in Whack, `lockFull` in Lock, `bumperFull` in Bumper, `streamFull` in Stream, `tollFull` in Toll, `wordFull` in Word, `wordShift` in Word. The lab side adds them to `RULES_ROOMS` in `tools/lab_health.py` once they are in the table.

No script may end in game over: 0.6 s later the table builds another maze, and every script after it plays in that one.

## Kaiju Protocol

26 new scripts. With them 9 of the 14 rules below are, as I read the sheet, checked in full; 5 need something first.

Changes: `GreyInvasionPinball/Kaiju/KaijuModes.swift` (+8 lines), `GreyInvasionPinball/Kaiju/KaijuTableScene.swift` (+223 lines), `docs/rules/kaiju.md` (+14 lines).

| Rule | New scripts | Before it counts as checked in full |
|---|---|---|
| KP-SKL-01 D-E-F Plunge Skill Shot | `skillShotFull`, `skillShotTooLate`, `skillShotWrongLane` | Nothing: tag it |
| KP-PRG-01 Destructible Skyline & Hidden Subway | `sideTowers`, `railgunTowers`, `spireAndTunnel`, `railgunSweep`, `railgunFiresItself`, `railgunCrit` | Nothing: tag it |
| KP-PRG-02 Interactive Sweeping Railgun | `spireAndTunnel`, `railgunSweep`, `railgunFiresItself`, `railgunCrit` | The sheet says 2,200 pt/s and 55°; the code fires at 1,950 pt/s and sweeps 22° to 76° (54°). Firing with a flipper or the pad can't be scripted, only Action: try those by hand. |
| KP-PRG-03 Power Grid, Hex-Shield & City Rebuild | `powerGrid` | Nothing: tag it |
| KP-MOD-01 Track A: Kaiju Boss Battles (Tidebreaker → Voltjaw → Apex Rex) | `sideTowers`, `railgunTowers`, `tidebreaker`, `voltjaw`, `apexRex`, `kaijuRetreats` | Nothing: tag it |
| KP-MOD-02 Kaiju Jaw Magnet Lock | `tidebreaker`, `voltjaw`, `apexRex`, `kaijuRetreats` | That the jaw lets go toward a flipper isn't checked, only the 0.8 s hold. |
| KP-MB-01 Evacuation 2-Ball Multiball (Primary Hook) | `evacuationFull` | The sheet says a 12 s ball save; the code gives 6 s. |
| KP-MB-02 Mecha Deployment 3-Ball Multiball (Mini-Wizard) | `mechaByRailgun`, `mechaByKaiju` | The sheet says a 15 s ball save; the code gives 8 s. |
| KP-WIZ-01 Omega Protocol (4-Ball Wizard & Sniper Finish) | `omegaFull`, `omegaByRailgun` | Nothing: tag it |
| KP-SAV-01 Ball Save, Hex-Shield Save & Kickback | `powerGrid`, `ballSaveClock`, `kickbackOnce` | The sheet says a 10 s ball save; the code gives 8 s. |
| KP-SAV-02 Extra Ball | `extraBallSubway` | Nothing: tag it |
| KP-BON-01 D-E-F Multiplier (1X–6X) & Shot Combos | `multiplierCap`, `combos` | Nothing: tag it |
| KP-BON-02 City Defense Bonus | `cityBonus` | Nothing: tag it |
| KP-NEG-01 Tilt Wipes Bonus & Flippers | `tiltFull` | Nothing: tag it |

One existing line changes too: `hexShieldAndRebuild` now lets a stray spin (1,000) through. With more scripts before it, that spin turned up.

## Quest & Flipper

15 new scripts. With them 13 of the 14 rules below are, as I read the sheet, checked in full; 1 need something first.

Changes: `GreyInvasionPinball/QuestFlipper/QfTableScene.swift` (+170 lines), `docs/rules/quest.md` (+14 lines).

| Rule | New scripts | Before it counts as checked in full |
|---|---|---|
| QF-SKL-01 Moon Lanes | `moonsFull`, `moonsAtFullHP` | Nothing: tag it |
| QF-PRG-01 Treant Fight Opens Forest Gate | `treantFull`, `barkGrowsBack` | Nothing: tag it |
| QF-PRG-02 Escaping Through the Forest Gate | `escapeFull` | Nothing: tag it |
| QF-MOD-01 Wisps in the Glade | `wispsFull` | Nothing: tag it |
| QF-MOD-02 Haunt Ghost & Drifting Ghost | `ghostFull`, `drifterFull` | Nothing: tag it |
| QF-MOD-03 Treant Roots Grab & Knockback | `rootsFull` | Nothing: tag it |
| QF-MOD-04 Scoops & Graveyard | `searchesFull` | Nothing: tag it |
| QF-WIZ-01 Lantern Witch Boss Start & Damage | `witchFull` | Nothing: tag it |
| QF-WIZ-02 Gravestone Sink & Witch Banishment | `banishFull` | The gravestone needs 3 hits, which the sheet doesn't say. The perk pick is skipped in the lab: try it by hand. |
| QF-SAV-01 HP Drain & Game Over | `savesFull` | Nothing: tag it |
| QF-SAV-02 Ball Save & the Knight's Shield | `savesFull` | Nothing: tag it |
| QF-NEG-01 Bark Guards Trunk | `barkGuardsFull` | Nothing: tag it |
| QF-NEG-02 Empty Witch Lantern | `witchFull` | Nothing: tag it |
| QF-NEG-03 Tilt Disables Flippers | `tiltFull` | Nothing: tag it |
