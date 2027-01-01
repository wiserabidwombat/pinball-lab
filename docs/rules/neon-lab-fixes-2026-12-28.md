# Neon Labyrinth: what the labs found, and what was done (2026-12-28)

Build tag **T8 M10 v1**. Nothing is committed. The files as they were are in `~/bak_t8m10/`, with a README on putting them back.

One finding was a real fault in the table (the stuck balls) and is fixed. Two were the lab's own doing.

| Finding | Confirmed? | Done |
|---|---|---|
| Ball through a wall at (919, 3079) | The report is there, but no wall leaks | No game change |
| Stuck balls at (509, 272) and (97, 270) | Yes, a real trap for two balls | Sling's lower end moved |
| Flat ledge at (995-1045, 2236) | Not reachable in a game | Lab drains those balls now |
| Balls stopped near the slings (Neon and 9 to Alive) | Mostly the lab's loose flippers | Lab steps every floor's flippers |
| Neon parts of `table-hooks-2026-12-28.patch` | n/a | Applied |

## 1. The wall at (919, 3079): false alarm

- Report: `shotlab-neon-leak-2026-12-28T15-54-13Z-p77227`, trial 3385.
- The ball was started at (936.7, 3074.0), inside data block 1 of cell B3's Vault (y 3073-3092, open underneath). It knocked the block down, rolled out where the block had been, and ended at (826.7, 2871.8), still inside B3.
- "Off the table" is because the tool takes one cell's wall for the outline of the whole grid.
- The remedy belongs in the shared `tools/shotlab_leaks.py` (don't start balls inside an open-bottomed block; know about grids). That file is not Neon's, so it was left alone, and **the walls check still fails on this one ball**.

## 2. Stuck balls at (509, 272) and (97, 270): real, fixed

- Report: `playlab-neon-2026-12-28T17-39-29Z-mac.json.gz`, games 71 (intermediate) and 131 (advanced).
- Both were in Core multiball. One ball sat on the inlane guide's slant and the second hung between it and the sling's lower corner: (509, 272) with (487, 292), and (97, 270) with (112, 295). There was about 21 pt of room past the lower ball; a ball needs 30.
- Fix: in `tools/nl_kit.py` the sling's lower corner went up from y 300 to 312.5, and its tip slid 13.4 pt up along its own face. `NlCellLayout.swift` was regenerated. The room is now at least 31.1 pt.
- **This sling move was made in this session; it was not there before.** The kick's direction is the same; the kicking face is about 13 pt shorter (177 to 163).
- 9 to Alive uses the same cell, so it gets the same fix.

## 3. The ledge at (995-1045, 2236): the lab, not the table

- It is the outside of the roof of the cell below. The lab's balls fell out of an upper cell's drain chute and landed there. A game takes the ball at the drain line first.
- Fix (DEBUG lab only): `labDrainUpperCells()` in `NlTableScene.swift`.

## 4. Balls stopped near the slings, Neon and 9 to Alive

- (121, 261) and (479, 261) are exactly a flipper's length plus a ball from a flipper's pivot. The lab moved only the active cell's flippers; the others hung loose and could hold a ball up. Neon's reports from before the sling move have the same stops.
- (417, 238), on 9 to Alive's HR floor, was not traced separately.
- Fix (DEBUG lab only): `updateShotLab` in `NlTableScene.swift` steps every cell's flippers and settles every cell's slings.

## 5. The patch

Only Neon's parts: the maze seed (three places) and the Whack-a-Gate pick draw from `labRandom`, and four rule checks compare the exact score.

## Files changed

- `tools/nl_kit.py`
- `GreyInvasionPinball/NeonLabyrinth/NlCellLayout.swift` (generated; the two sling lines). **Shared with 9 to Alive.**
- `GreyInvasionPinball/NeonLabyrinth/NlTableScene.swift`. **Shared with 9 to Alive.**
- `GreyInvasionPinball/NeonLabyrinth/NlWhackRoom.swift`

`docs/rules/neon.md` did not need a change.

## Tests

| Test | Before | After |
|---|---|---|
| 600 pairs of balls dropped at the trap | 30 stuck | **0 stuck** |
| 80 drops, seed 12345 | 22 stuck | 1 stuck, at (1072, 3108) |
| Wall test: stuck balls | 9 | 2, at (968, 3108) and (1072, 3108) |
| Wall test: through a wall | 1 of 3580 | 1 of 3636 (the false alarm above) |
| 9 to Alive's 3 stopped balls, replayed | 3 stopped | **0 stopped** |
| Neon's 26 stopped balls, replayed | stopped | **0 stopped** |
| Neon readiness: slings | FAIL (1 stopped) | **PASS** |
| Neon readiness: rules | 95 passed | 95 passed, 0 failed, with exact scores |
| Neon readiness: walls | FAIL | FAIL (the false alarm above) |
| 9 to Alive readiness: slings | FAIL (3 stopped) | **PASS** (0 stopped) |
| 9 to Alive readiness: rules, walls | PASS | PASS (243 checks; no ball left the table) |
| 24 robot games, seed 77 | 2 stuck games in 240 | 0 stuck games in 24 (too few games to prove a rare fault gone; the 600 pairs are the proof) |

The main app and the Mac lab app both build.

The balls left at y 3108 sit on top of cell B3's data blocks. 80 balls set on the same blocks in cell A1, where the room's rules run, all rolled off and drained.

## Watch: the table may play easier for a strong player

The same 12 advanced and expert robot games were played on two builds that differ only in the sling move (seed 77; the mazes were not the same, so the games are not matched pairs).

| 12 games | Old slings | New slings |
|---|---|---|
| Games over 1 million | 3 | 8 |
| Play time | 89 min | 160 min |
| Games with stuck balls | 1 (game 20: (509, 272) and (487, 289), the same trap) | 0 |

Balls lost per minute fell from 0.86 to 0.46 (advanced) and from 0.82 to 0.62 (expert). In the earlier 240-game run on the old slings, 29 of the 120 advanced and expert games passed 1 million (24%). Twelve games is a small sample and scores on this table swing widely, so this is a warning, not a measurement. The Sling Lab saw no change (13% of kicked balls lost, before and after). The control's report is `ShotLab/neon-oldslings-control-2026-12-28.json`.

## Not done

- The leak tool's false alarm (shared file).
- The cradle and inlane shot sweeps were not re-measured on the new layout, so the robots' timings may be called stale on both tables.
- 9 to Alive: 73 fast balls stuck in the wall test at (131, 8113), (469, 8112), (131, 9293) and (469, 9293). It was 72 before this change, so it is older; not looked into.

# Round 2: a tilted ball scores nothing (2026-12-29, T8 M10 v2)

**State: built and tested, not committed.** Files as they were: `~/bak_t8m10b/`.

- Cause: the slings and the room targets added their points with `game.add`, past the scene's `score(_:)`, and `score(_:)` had no tilt check. Each room checked for itself; the vault breach, the Core's hits and breach, the coils, locks and some ramps did not.
- Fix, in `NlTableScene.swift`: slings and targets go through `score(_:)`, which pays nothing on a tilted ball. Only the end-of-ball bonus goes round it, and it has its own tilt check. A tilted ball still knocks blocks down and still leaves by an exit; it earns no points for it.
- **Neon only** (`column.neon`). 9 to Alive shares the function. Its sheet (NTA-NEG-01) says the floor's goals stop counting, not that nothing scores, so its slings and targets still pay on a tilt. Open question for Aaron.
- Rules Lab lines: all 22 scripts of `rules-lab-lines-2026-12-29-neon.patch` are in, plus two more, `tiltVault` and `tiltCore`.
- The lab notes list no other mismatch for Neon. Their other open items are things the test maze can't check: sweeps over several exits (NL-PRG-07, 09, 10), the purge dropping a ball a row (NL-PRG-13) and unlocking the 4 x 4 mazes (NL-WIZ-01).
- The 12 new room scripts are in `RULES_ROOMS` in `tools/lab_health.py` (added by the lab side), so an ordinary Neon rules run plays each in its room.

## Results (2026-12-29)

| Check | Result |
|---|---|
| Neon rules | 326 passed, 0 failed, 41 scripts; 21 of 21 rules live-passing |
| 9 to Alive rules | 243 passed, 0 failed, 28 scripts; 27 of 27 rules live-passing |
| App build (Debug, simulator SDK) | succeeded |
| Mac lab build | succeeded |

- `tiltVault` and `tiltCore` failed at first (3 checks, the lab side's run). The table was right, the scripts were not: with dead flippers the ball drained in the 1.5 s between two shots, and the next ball, no longer tilted, was paid as it should be. They now shoot again at once (a lab-only act, `fire <shot>`), and check that the ball is still tilted when the breach lands. Both pay exactly 0.
- `NlCoreRoom.swift`: a Core breach on a tilted ball no longer announces JACKPOT 500,000, since it pays nothing. It still starts the multiball.
- A sling hit on a tilted ball has no script of its own; it goes through the same `score(_:)`.
- NL-NEG-01 is not tagged `asserted: full` yet; that is the lab side's call.
