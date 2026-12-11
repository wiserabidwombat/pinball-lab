# The Lamplight: why the expert robot drains more when it cradles feeds (2026-12-11)

**Question.** On The Lamplight the expert robot drains more the more often it cradles an inlane feed. In the baseline,
its ball is also shorter than the advanced robot's. Is that the robot or the table?

**Answer: the robot.** The table's lower playfield is no more dangerous when the robot cradles. The robot loses
time in the loft because it trades its best shot for a weaker one:

- A left-inlane feed flipped live at mid-face goes up into the loft about 91% of the time. It drains within 5 s only
  about 2.5% of the time.
- Cradling that feed and aiming from the cradle sends the ball to the loft only 49–55% of the time. About 40% comes
  straight back down to the flippers.

No table change is needed.

## Runs

All runs: headless Play Lab, expert, 120 Hz, seed 12345, build b7805a6.

| Variant | Override | Games | Drains/min | s/ball | Ball time in loft | Drains per non-loft min |
|---|---|---|---|---|---|---|
| no feed sight | `Lab.feedSight=0` | 60 | 0.43 | 404 | 64% | 1.28 |
| sight, never cradle | `Lab.feedCradleExpert=0` | 34 | 0.42 | 436 | 65% | 1.25 |
| default (cradle 30%) | — | 60 | 0.94 | 206 | 50% | 1.98 |
| always cradle | `Lab.feedCradleExpert=1` | 60 | 1.16 | 191 | 38% | 1.97 |

- **Feed sight is not the cause.** With feed sight on and no cradling, the robot drains as little as with feed sight
  off (0.42 vs 0.43/min). The cradling is the cause.
- **The lower playfield is not more dangerous.** Default and always-cradle drain at the same rate per minute of ball
  time outside the loft (1.98 vs 1.97). The difference is that the ball spends less of its time in the loft
  (50% → 38%), where the loft flipper's window-seat shot almost never drains.

## Launches off the lower flippers

These are launches with one ball in play, with where the ball went in the next 5 s (`tools/playlab_feeds.py`).

**Cradled** means the ball sat still on a held flipper within the 1 s before the launch. **Moving** means a live or
blind flip on a rolling ball, which is mostly an inlane feed.

| Variant | L cradle → loft / drain | L moving → loft / drain | R cradle → loft / drain | R moving → loft / drain |
|---|---|---|---|---|
| sight, never cradle | 54% / 3.1% | **92% / 2.5%** (2,751) | 68% / 0.2% | 52% / 14.0% |
| default | 51% / 7.7% | 74% / 9.3% (1,557) | 70% / 0.5% | 45% / 19.6% |
| always cradle | 49% / 5.8% | 43% / 25.2% (556) | 69% / 0.2% | 29% / 20.1% |

- **Left inlane feeds.** The robot's blind flip of a left feed at mid-face (about 42 pt out) is The Lamplight's
  safest shot: 92% into the loft.
- **Cradling the left feed costs loft time.** Its feed decisions show the cradles replace that blind flip:
  - Always-cradle raises on 1,698 left feeds and flips 362 blind.
  - Never-cradle flips 3,127 blind.

  From the cradle the robot aims at the book target, ramp, mail, fireplace or loop. About 40% of those come back down,
  so the ball spends far less time in the loft.
  - At high cradle rates, the left flips that are still live are mostly loose balls, not feeds. They drain 25% of
    the time.
- **Right inlane feeds are the opposite.** Cradling a right feed is the safe choice: it drains 0.2–0.6% of the time,
  against 14–20% for a live right flip.

## Shot windows

The robot can't aim a feed at the loft, so it reaches the loft from a feed only by accident.

- **Inlane windows.** The Lamplight's inlane windows in `PlayLabWindows` give the left flipper only `mail` (61–65 pt)
  and the right flipper `kettle` and `leftLoop`. None of them is a loft shot.
- **No inlane Shot Lab data.** There is no inlane Shot Lab run for The Lamplight in `ShotLab/`; all ten Lamplight
  Shot Lab files are cradle sweeps.
- **Cradle windows.** The left cradle shots sit close together:

  | Shot | Delay |
  |---|---|
  | mail | 0.279 s |
  | fireplace | 0.307 s |
  | bookTarget | 0.322 s |
  | ramp | 0.441 s |
  | rightLoop | 0.502 s |

  The cradled shots aren't the drainers, though. The left cradle drains within 5 s only 3–8% of the time. They are
  simply worse than the live feed flip, because about 40% come back down.

## Proposed lab fix (robot only)

The robot should choose cradle or live flip per table and flipper, from measured returns, instead of one cradle rate
for the whole skill:

1. **Measure inlane feeds on The Lamplight.** Run a Shot Lab inlane sweep (`tools/shotlab_run.sh lamplight "" left,right
   inlane`) so the left flipper gets a named loft window. Then let the live aim take that window whenever no lit goal
   needs a cradle.
2. **Choose by measured value.**
   - Extend `PlayLabReturns` (or a new `feedReturns` table built by `tools/playlab_feeds.py`) with, per table and
     flipper, the loft and drain shares for a cradled feed and for a live flip.
   - Then `feedCradleChance` applies only where the cradle is the better choice. On The Lamplight that is the right
     flipper; the left flipper flips live to the loft.
3. **Until then**, an expert baseline for The Lamplight can use `Lab.feedCradleExpert=0`. That is 0.42 drains/min and
   436 s/ball, close to the old no-sight figure. It does give up the right-flipper cradles too.

## Table observation (not a defect)

A blind mid-face flip off the left inlane reaching the loft 92% of the time is a very strong, safe loop. That's in
keeping with a cozy table. If the left inlane → loft path ever feels too easy in real play, this is where to look.

## The fix, 2026-12-11 (Aaron: "Let's fix Lamplight in the Pinball lab now")

**Inlane Shot Lab.** `ShotLab/shotlab-the-lamplight-inlane-2026-12-11T14-58-10Z-p5962.json` has 302 trials, both lower
flippers, at 120 Hz.

- From the left inlane, the ramp into the loft shows up only at 30–37 pt along the flipper, in 6 of 14 trials. The
  rest drained or hit nothing.
- That's no reliable aimed loft window, so I added none to `PlayLabWindows`. The robot's existing mid-face flip is
  what reaches the loft, and the left feed keeps it.

**Robot.** `PlayLab.swift` has a new `PlayLabFeeds` table: a cradle share per table and lower flipper.

- It is applied by `PlaySkill.feedCradleChance(policy:)` and switched by `Lab.feedPolicy` (on by default, `=0` for
  the old play).
- The Lamplight is the only table on the list: left cradle 0, right cradle 1. Other tables take the same code path
  and random draws as before.
- The expert plays the policy as measured. The other skills can only cradle less than they already do, so on The
  Lamplight the advanced, intermediate and beginner robots don't change.

**Measured, switch off → on** (60 games each, 120 Hz, seed 12345, `ShotLab/sweep-ab-lamplight-2026-12-11T18-04-26Z.json`):

| Skill | Drains/min | s/ball | Ball time in loft | Hook / core |
|---|---|---|---|---|
| expert | 0.92 → 0.43 | 213 → 417 | 49% → 65% | 95% / 97% → 100% / 100% |
| advanced | 0.59 → 0.56 (noise) | 308 → 308 | 59% → 59% | 98% / 98% → 100% / 100% |

- The expert's ball is now longer than the advanced robot's again.
- The expert's left-feed flips reach the loft 91% of the time, with 2.2% drained within 5 s.
- Its right cradles drain 0.6% of the time.
- The Lamplight has no mini-wizard or final-wizard milestone, so the cross-table completion medians don't move.

**Recheck with the switch on by default.** This used the 2026-12-10 baseline's seed (20261209), 60 expert games and
the same caps (`ShotLab/playlab-the-lamplight-2026-12-11T18-04-56Z-p58682.json`).

| Expert | Drains/min | s/ball | Ball time in loft | Hook / core |
|---|---|---|---|---|
| 2026-12-10 baseline | 0.92 | 225 | 50% | 100% / 100% |
| switch on by default | 0.45 | 437 | 62% | 100% / 100% |

No other table is on the policy list, so their rows are unchanged by construction. The calibration medians don't move:
The Lamplight's expert hook and core were already 100%, and it has no wizard milestones.

Aaron accepted (2026-12-11) that Grey Invasion's and Cthulhu's finales are finished by most advanced and expert robots:
"They are early tables." See `docs/rules/RULES-AUDIT.md`.
