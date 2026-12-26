# Rules Audit — finished tables (2026-12-10)

Aaron: "Let's get 100 percent on completed tables for rules." Before this audit `tools/rules_doc.py` showed 100% because
every rule *named* a passing Rules Lab script, but many scripts didn't assert the rule they named (PLAYLAB-GAPS G1–G3:
"at least N" score checks, timers expired by debug actions, caps/resets/negative cases never driven).

This audit went rule by rule through the five finished tables (Grey Invasion, Cthulhu Rising, Monsoon, The Lamplight,
Grand Tour), classified what each script really asserted, and rewrote the lab-only scripts so every rule is asserted
clause by clause. No gameplay code or tuning changed. Where a table doesn't do what its rulesheet says, the script still
asserts the rulesheet and the rule is listed under **Table findings** (its script fails until Aaron decides: fix the
table or change the rulesheet).

## How "fully asserted" is counted

- A rule line in `docs/rules/<table>.md` now ends with `` `asserted: full` `` when its covering scripts assert every
  clause: exact point values (`.markScore` right before the scoring shot, `.assertScoreRange` from the code's constants,
  slack only for the shot's own switch), caps driven past, resets after a drain or a mode end, negative cases with
  `.forbid`, and real timers (`.forbid` for most of the clock, then `.expect` the expiry) instead of `.act` shortcuts.
- `python3 tools/rules_doc.py` has two new columns: **Full** (rules tagged `asserted: full`) and **Full✓** (those whose
  scripts also pass in the latest `ShotLab/health-<table>-*.json`). Full✓ is the real coverage number; a table finding
  keeps its rule out of Full✓. `--unasserted` lists every rule that isn't Full✓.
- Engine: one new lab-only step, `.assertValue(key, lo...hi)`, backed by `rulesLabValue(_:)` on each table (ballsLeft,
  mode timers, counters, invasion / tour number, lit shots…), because `.assert(label, closure)` can't see the scene
  from the static script table.

Setup shortcuts that remain (`.act`) only put the table into a state (e.g. light the Mothership, clear a random skill
lane, set a multiplier to test that a save keeps it); the behaviour each rule is about is always exercised with real
shots, drains, nudges and clocks.

## Grey Invasion (19 rules) — 19 fully asserted, 18 passing, 1 table finding

Scripts (TableScene.swift, `rulesScripts`): calibrate, hangarRamps, hangarLanes, lanes, waves, waveTimeout, mothership,
mothershipEscape, multiball, skillShot, bonus, saves, tilt. Final run: 247 pass, 1 fail (the finding below).

| Rule | Before | After (what is asserted now) |
| :--- | :--- | :--- |
| GI-SKL-01 Skill shot | PARTIAL: banner only, score folded into a ≥13,000 total | FULL: ringed lane = 10,000 + 500 lane exactly; a different lane gives no skill shot (`.forbid`) |
| GI-PRG-01 Hangar via ramps | PARTIAL: 3 ramps → lit; never checked 2 don't | FULL: 2 ramps → not lit (`.forbid` + flag), 3rd → HANGAR LIT |
| GI-PRG-02 Hangar via lanes | NOT EXERCISED (named `waves`, which only used ramps) | FULL: lanes 0–1 don't light it, lane 2 lights it and raises 2X |
| GI-MOD-01 Wave 1 | PARTIAL: banners only | FULL: 2 lit shots, 30 s clock, scout = 5,000 + 250 × whole seconds left (+ shot), second pays + 25,000 clear |
| GI-MOD-02 Wave 1 timeout | PARTIAL: expired by `.act("expireWave")` | FULL: real 30 s clock (`.forbid` 27.5 s, then SCOUTS ESCAPED), Hangar stays lit, Hangar restarts Wave 1 with 2 new lit shots |
| GI-MOD-03 Wave 2 | PARTIAL: banners only | FULL: cannon not lit before the 4th fighter (`.forbid`), no clock (32 s `.forbid` on ESCAPED), clear = 10,000 + 50,000 + 2,500 ramp |
| GI-MOD-04 Wave 3 | PARTIAL: banners, ≥50,000 total | FULL: scoop save = 7,500 + 1,500 and no lock (`.forbid` BALL LOCKED, locks 0), the real 20 s abductor clock, ramp save 7,500 + 2,500, clear 7,500 + 75,000 + 2,500 |
| GI-MB-01 Multiball start | PARTIAL: banners + ball count | FULL: each lock 5,000 + 1,500, lock count 1 → 2 → 0, start 10,000 + 1,500, 2–4 balls |
| GI-MB-02 Jackpot | PARTIAL: ≥50,000 over the whole script | FULL: no jackpot outside multiball (`.forbid`), jackpot = 50,000 + 2,500 ramp |
| GI-WIZ-01 Mothership start | PARTIAL | FULL: 2 balls, 9 shield hits (3 × 3) |
| GI-WIZ-02 Shields / core open | PARTIAL: 7 orbits then flag | FULL: a bumper and a shield shot each knock a generator; last hit pays 25,000 (+1,000 Hangar) and opens the core |
| GI-WIZ-03 Core hits / destroy | PARTIAL: stopped at the first core hit | FULL: 3 core hits at 250,000 (+2,500 ramp), shields back to 9 after hits 1 and 2, a ramp with shields up is no core hit, 3rd = 1,250,000 + ramp, Invasion 2, Wave 1; Invasion 2's Wave 2 clear pays × 2 (122,500) |
| GI-WIZ-04 Escape | PARTIAL: `.act("escapeMothership")` | FULL: a real drain to one ball after the 15 s ball save → MOTHERSHIP ESCAPED, Hangar relit for the Mothership, core hits kept (1) and still 1 after restarting it |
| GI-SAV-01 Ball save | PARTIAL: banner only | FULL: drain after the 10 s window loses the ball; drain inside it is saved with ballsLeft and a 3X multiplier kept |
| GI-SAV-02 Fighter bank kickback | PARTIAL: ≥1,000 total | FULL: each fighter 250, the 4th 250 + 5,000, kickback flag |
| GI-SAV-03 Extra Ball | PARTIAL: flag only | FULL: with the Hangar lit for Wave 3 the Hangar collects the Extra Ball first (+1 ball, no wave start); a second Wave 2 clear in the same game lights none |
| GI-BON-01 Lane multiplier | PARTIAL: 2X only | FULL: 2X → 5X, a 5th set stays 5X (`.forbid` 6X), lane pays 500 × 5, back to 1X when the ball is lost |
| GI-BON-02 Bonus | PARTIAL: folded into a total | FULL: 2 ramps × 500 × 2X = 2,000 exactly at the drain, ball lost, 1X after |
| GI-NEG-01 Tilt | PARTIAL: tilted flag only | FULL: flippers dead (0 raised while held), no ball save, bonus 0 — **fails: table finding GI-1** |

**Table finding GI-1 (GI-NEG-01):** the rulesheet says a tilted ball gets no end-of-ball bonus, but Grey Invasion pays it.
Expected +0 at the drain after a tilt; actual +1,000 (2 ramps × 500). `TableScene.swift` drain handling: the tilted
branch falls into `startBonus(at:)` (the `else` after the outlane / Shields Up saves), and `updateBonus` adds `bonusBase`
with no tilt check. Fix options: zero `bonusBase` in `startBonus` when `nudge.tilted` (matches the rulesheet and the
other tables), or change the rulesheet to "tilt ends the ball and kills the flippers; the bonus still counts".

Not asserted / notes: the skill shot is fired by the cannon at the ringed lane (`.act("armSkill")` puts the ring on lane
0) rather than plunged, because which lane a plunge reaches isn't deterministic. The kickback's actual save of a left
outlane drain is GI-SAV-02's flag only (the rule is "lights the kickback").

## Cthulhu Rising (18 rules) — 18 fully asserted, 16 passing, 2 table findings

Scripts (CthTableScene.swift): calibrate, skillShot, tomes, tomeRetries, tome2Finish, ritual, awakening,
retriesAndEscapes, lanesAndSigils, kickback, savesAndTilt, tilt. Final run: 327 pass, 2 fail (the findings below).
Shots with a variable spinner count use a `net` value (score since `.act("mark:<shot>")` ÷ multiplier − spinner points −
the shot's base). Tome finishes also pay a random mystery award (kickback / +1X / 50,000 × cycle); the setup act
`maxMultiplier` (5X, kickback lit) forces the 50,000 so tome values are exact.

| Rule | Before | After |
| :--- | :--- | :--- |
| CTH-SKL-01 | PARTIAL: lane forced by act, "≥10,000" | FULL: the real random skill lane = 10,500 exactly; a non-skill first lane = 500 and no skill shot |
| CTH-PRG-01 | PARTIAL | FULL: orbit, ramp, lagoon and the Sigil bank each give a clue (2 light the Library), no clues once lit; lane completion lights it alone |
| CTH-MOD-01 | PARTIAL: 4 ramps only | FULL: 50 s clock, 1 page per spin at 500, ramp +10 pages, finish 25,000 (+ mystery) |
| CTH-MOD-02 | PARTIAL: banners | FULL: 30 s clock, 2 glyphs, unlit shots do nothing, glyph 5,000, finish 5,000 + 50,000 — **fails: finding CTH-1** (`tome2Finish`) |
| CTH-MOD-03 | PARTIAL: banners | FULL: untimed (55 s), ramp before the seals does nothing, seals (4 × 250 + 5,000 + 5,000) × 5X, finish 75,000, Ritual lit |
| CTH-MOD-04 | PARTIAL: `expireTome` act | FULL: real clocks; Tome I keeps its pages and restarts with a full 50 s, Tome II keeps its glyph; the clock stops while the ball is on the plunger / bonus counting |
| CTH-MB-01 | PARTIAL | FULL: unlit Library starts nothing; lit → Ritual, 2 balls |
| CTH-MB-02 | PARTIAL: "≥100,000" | FULL: 10,000 per candle, a lit candle again pays nothing, 5th = 10,000 + 100,000 and the Awakening starts (3 balls) |
| CTH-MB-03 | PARTIAL: `endMultiball` act | FULL: real one-ball drain after the 10 s save: Ritual falters, relit, candles kept |
| CTH-WIZ-01 | PARTIAL: `awaken` act | FULL: from 5 real candles, and by re-entering the Library after an escape; 3 balls |
| CTH-WIZ-02 | PARTIAL | FULL: Library / Sigil don't cut tentacles; ramp, orbit and Cthulhu 30,000 each; Eye opens after 4; ramp after does nothing |
| CTH-WIZ-03 | PARTIAL: "≥1,000,000" | FULL: Eye 250,000 per hit, 3rd + 1,000,000, cycle 2 resets research, cycle-2 Tome I pays × 2 |
| CTH-WIZ-04 | PARTIAL: act | FULL: drains after the 25 s save; at 1 ball he escapes, Ritual relit, tentacles back to 4, Eye hits kept, re-summon and banish |
| CTH-SAV-01 | PARTIAL: banner | FULL: early drain saved with balls and 2X kept; used up after one; drain at 11 s lost |
| CTH-SAV-02 | PARTIAL: flag | FULL: real left-outlane kickback fires once, unlit drains, Sigil bank relights; outlane save (from a tome) saves one right-outlane drain |
| CTH-BON-01 | PARTIAL: 2X | FULL: lanes 500 / 50 repeat, 2X → 5X, 6th set stays 5X, drain resets to 1X |
| CTH-NEG-01 | PARTIAL | FULL: single Sigils 250 and no clue; the 4th completes the bank, 5,250 and 1 clue |
| CTH-NEG-02 | PARTIAL: "TILT" also matched "TILT WARNING" | FULL: 2nd nudge = warning only, 3rd tilts, flippers dead, bonus 0 — **fails: finding CTH-2** (`tilt`) |

**Table finding CTH-1 (CTH-MOD-02):** the last Tome II glyph doesn't pay its 5,000. Expected 5,000 glyph + 50,000 finish
(net 105,000 with the forced mystery 50,000); actual 100,000. `CthCampaign.tomeShot` case 1:
`if litShots.isEmpty { return finishTome(1) }` returns before the `.progress(points: glyphPoints…)` event.

**Table finding CTH-2 (CTH-NEG-02):** a tilted ball still gets its bonus (+2,000 in the test). `startBonus` / `updateBonus`
in CthTableScene.swift never check `nudge.tilted`. Dead flippers work.

**Table finding CTH-3 (CTH-WIZ-01, not failing — script works around it):** re-summoning within 1 s of an escape (while
Cthulhu is still sinking) starts the Awakening but he never rises: `CthCthulhu.rise` has `guard state == .asleep`
(CthCthulhu.swift ~L152), so the Lagoon stays open and the Eye can't be hit. The script waits 2 s before re-summoning.

**Rulesheet gap CTH-4:** every tome finish also pays the random mystery award (`mysteryAward()`), which the rulesheet
doesn't mention.

Not asserted: the skill shot is fired by the cannon at the ringed lane (the plunge's lane isn't deterministic); the
10 s Elder Sign window is checked at ~5 s (saved) and 11 s (lost), not at the exact edge.

## Monsoon (14 rules) — 14 fully asserted, 13 passing, 1 table finding

Scripts (MonTableScene.swift): calibrate, skillAndKickback, paintRegions, lanesAndBanks, dustStorm, monsoon, superbloom,
multiplierCap, outlaneSave, saves, tilt. Final run: 282 pass, 1 fail (the finding). Value shots park the ball the moment
their switch fires; the orbit cannon now starts above the spinner so parked balls don't keep spinning it.

| Rule | Before | After |
| :--- | :--- | :--- |
| MON-SKL-01 | PARTIAL: act + cannon, "≥", no miss | FULL: a real `.plunge(0.65)` into the ringed lane = 10,500 exactly; same plunge with the ring elsewhere = no skill shot |
| MON-PRG-01 | PARTIAL: no +250 / +10,000 values | FULL: wash and completion values for all five regions, wash counts, no washes once painted |
| MON-PRG-02 | NOT EXERCISED (act started the storm) | FULL: a real dust-devil pass paints the desert and starts the storm; pass = 5,000; real 30 s expiry; cycle 2 = 10,000 per pass |
| MON-PRG-03 | PARTIAL: banner | FULL: 2,850 exactly (100 + 2,500 + 250 wash), Saguaros advance |
| MON-PRG-04 | PARTIAL | FULL: 500 / 500 / 5,750, lit standup again = 250 and no bank, bank resets after 1 s, second bank paints Saguaros |
| MON-MB-01 | PARTIAL | FULL: unlit Arroyo starts nothing; start value exact; 2–4 balls (code gives 2); also lit by really painting 3 regions |
| MON-MB-02 | PARTIAL: "≥1" | FULL: 27,750 per helix jackpot (2,500 + 250 + 25,000), wildflowers 1 → 2 |
| MON-WIZ-01 | PARTIAL | FULL: unlit start does nothing; start 1,500; 3 balls |
| MON-WIZ-02 | PARTIAL: × cycle never checked | FULL: 77,500 at cycle 1, 152,500 at cycle 2 |
| MON-WIZ-03 | NOT EXERCISED (acts) | FULL: the 25 s save runs out in real time, drains to 1 ball → THE PAINTING IS FINISHED with no ball lost, 4 s, A NEW SKETCH, cycle 2 with everything reset, cycle-2 wash = 500 |
| MON-SAV-01 | PARTIAL | FULL: early save keeps ballsLeft and 2X; the same ball draining again is lost; after the real 10 s window, not saved |
| MON-SAV-02 | PARTIAL: kickback only | FULL: kickback fires once, a Saguaro bank relights it, unlit drains, next ball starts lit; the outlane save (from a painted region) saves one right-outlane drain, then is used up |
| MON-BON-01 | PARTIAL: 2X | FULL: lane 500 × multiplier at 1X–5X, 5th set stays 5X, repeat 50, reset to 1X on a lost ball |
| MON-NEG-01 | PARTIAL: banner + flag | FULL: flippers dead with the hold on, no save, bonus 0 — **fails: finding MON-1** (`tilt`) |

**Table finding MON-1 (MON-NEG-01):** a tilted ball still gets its bonus (+1,000 for 1 shot). MonTableScene.swift: the
drain branch in `update()` calls `startBonus(at:)` without checking `nudge.tilted`; `startBonus` / `updateBonus`
(`game.add(bonusBase)`) don't check it either.

Setup acts kept: `lightSuperbloom` / `lightMonsoon` (Monsoon is also lit for real in `paintRegions`), `fillDesert` (desert
at 5.75 of 6 washes; the last real pass completes it), `newSketch` (puts dustStorm on cycle 2), `drainExtra` (drops all
but one ball so the real drain code ends a multiball).

## The Lamplight (15 rules) — 15 fully asserted, 14 passing, 1 table finding

Scripts (LmpTableScene.swift): calibrate, plungeAndCat, fireplace, requests, loft, loopCombo, rushAndFestival, armchair,
saves, tilt. Final run: 180 pass, 2 fail (both the finding). Every script now starts on a fresh sandboxed shop
(`LmpShop` `beginSandbox`), so Rules Lab runs no longer write friendship and season progress into Aaron's real save, as
the old scripts did. The `startRush` / `startFestival` shortcuts are gone: both start from real requests.

| Rule | Before | After |
| :--- | :--- | :--- |
| LMP-SKL-01 | PARTIAL | FULL: 0.6 plunge = no full plunge; 1.0 plunge = FULL PLUNGE · THE LOFT, +2,500, Lucky Evening that survives a drain |
| LMP-PRG-01 | PARTIAL | FULL: 3 panels don't open it; 4th +1,100; fireplace +2,500 and a find; second visit no second find |
| LMP-MOD-01 Book | PARTIAL | FULL: loop before the bank doesn't advance; bank then loop exact value; tips and bonusX |
| LMP-MOD-02 Tea | PARTIAL | FULL: kettle first is out of order; ramp then kettle +6,500 (+ kettle-lane spinner ≤ 300); bonusX 4 |
| LMP-MOD-03 Favor | PARTIAL | FULL: +7,000, request / tips / bonusX counters |
| LMP-MOD-04 Chat | PARTIAL | FULL: by ramp +6,000; by full plunge +7,500 |
| LMP-MOD-05 Cat | NOT EXERCISED (event only) | FULL as far as deterministic: kettle perch pays double; window seat gives an extra find; waking her from a nap +500 and a gift-or-book |
| LMP-MOD-06 Loft | PARTIAL | FULL: ramp +1,000; window seat +5,000 and a loft find |
| LMP-MB-01 Rush | NOT EXERCISED (act) | FULL: 2 requests no Rush; 3rd → THE EVENING RUSH, 2 balls, requests pay double (+12,000) |
| LMP-WIZ-01 Festival | NOT EXERCISED (act) | FULL: 9th request of the season lights it; not started until the fireplace; then 3 balls; festival shot +26,000 |
| LMP-SAV-01 | PARTIAL | FULL: clock save keeps the ball; once per ball; real 8 s window (on at 7 s, off at 8.6 s); Rush save and its 10 s |
| LMP-SAV-02 | PARTIAL | FULL: ARMCHAIR KEEPS 2X, bonus +6,000 exactly, 2X on the next ball, next request makes 3X |
| LMP-BON-01 | PARTIAL | FULL: loops > 5 s apart no combo; within 5 s × 2 (+1,500, lucky) and × 3 (+2,500) |
| LMP-BON-02 | PARTIAL | FULL: 1X → 5X by real requests, 5th stays 5X, drain pays (5 × 3,000 + 2 × 500) × 5 = 80,000, resets to 1X |
| LMP-NEG-01 | PARTIAL | FULL: TILT, flippers dead, tilted drain not saved, no bonus, next ball clean — **fails: finding LMP-1** (`tilt`) |

**Table finding LMP-1 (LMP-NEG-01):** a tilted drain still pays the bonus ("BONUS 2,500", +2,500). `payBonus()` in
LmpTableScene.swift (~L1864–1890) never checks `nudge.tilted`; it's called from the drain code in `update()` (~L1633).

**Rulesheet wording LMP-2 (LMP-SAV-01, not failing):** the sheet reads as if a ball save is always there; in the code
the only saves are the Grandfather Clock cozy piece (8 s, once per ball) and the Rush / Festival save. Without them an
early drain costs the ball. **LMP-3 (LMP-MOD-05):** the Cat Gift is a 30% chance (60% with the cat bed), otherwise a
book; the script asserts "gift or book".

Not asserted: the better rare-book odds of a Lucky Evening (random; `lucky == true` is asserted), and the `bonus3x`
Play Lab objective (no banner; `bonusX == 3` is asserted instead).

## Grand Tour (20 rules) — 19 fully asserted (+1 partial), 16 fully asserted and passing, 3 table findings

Scripts (TourTableScene.swift, Rules Lab section only; the Grand Tour session's code untouched): 36 scripts, including
one real-time timeout script per stop (timeoutMercury … timeoutMoon), sunTimer, pluto / plutoDrain / plutoTimer, combos,
ballSave, rocketPost, kickback, extraBall, bonus, tilt, skillShot. Final run: 746 pass, 5 fail (the findings). A
`.wait(4.2)` before each value check keeps the combo window shut; combos are checked exactly in `combos`.

| Rule | Before | After |
| :--- | :--- | :--- |
| GT-SKL-01 | NOT EXERCISED (never plunged) | FULL: a real plunge into the lit lane — **fails: finding GT-1** (`skillShot`) |
| GT-PRG-01 | PARTIAL: "≥1" | FULL: 500 per door hit, 4 hits don't lift off, 5th lifts off, door state |
| GT-PRG-02 | PARTIAL | FULL: 750 / 3,000 bank, Rover lit 15,000, unlit 2,000 |
| GT-PRG-03 | PARTIAL: "≥10,000" | FULL: letter 250, repeat 50, word 10,250, extra ball lit once a game, letters clear |
| GT-MOD-01 Mercury | PARTIAL | FULL: unlit shots nothing, per-shot values, real 30 s timeout |
| GT-MOD-02 Venus | PARTIAL | FULL: hidden shots don't count, reveal counts, real 40 s timeout |
| GT-MOD-03 Mars | PARTIAL | FULL: orbits drop samples 1–3, trap door flag, Rover lit, real 45 s timeout |
| GT-MOD-04 Jupiter | PARTIAL: spins by act | FULL: real spins (soft orbit stays under 40, full orbit builds the storm), ramp before the storm ignored, timeout |
| GT-MOD-05 Saturn | PARTIAL | FULL: Moon before the chain ignored, the chain lapses after 8 s and restarts, Moon renews 8 s, timeout |
| GT-MOD-06 Uranus | PARTIAL | FULL: wrong side ignored, alternation, timeout |
| GT-MOD-07 Neptune | PARTIAL: acts | FULL: bumpers before the spins ignored, real spins, 10 single bumper hits counted, timeout |
| GT-MOD-08 Retry | PARTIAL | FULL: every ring stop times out in real time and comes back next Mission Control; a drain loses the stop |
| GT-MB-01 Moonshot | PARTIAL: "≥150k" | FULL: Saturn doesn't lock, locks exact, 2 balls, clock paused in multiball, jackpot steps, ends at 1 ball, 45 s timeout |
| GT-WIZ-01 Sun | PARTIAL: "≥1M" | FULL: 4 jackpots, door, Super Jackpot, tour 2, and the 60 s clock — **clock fails: finding GT-2** (`sunTimer`) |
| GT-WIZ-02 Pluto | PARTIAL: lit by act | FULL: lit by a real tour, Saturn first ignored, 2,500,000 (not × tour), not a visit, lost on drain, 30 s timeout |
| GT-SAV-01 | PARTIAL | FULL: one save then lost; lost after 10 s; rocket post +1,000 × multiplier then drops; no catch unlit |
| GT-SAV-02 | PARTIAL | FULL: kickback once, a save doesn't relight it, a lost ball does; extra ball collected → ballsLeft + 1 |
| GT-BON-01 | PARTIAL: 2X | PARTIAL (tagged `asserted: partial`) — S-T-A-R's part undecided; asserted for O-R-B-T and combos: 500 / lane, 5,000, 2X → 6X cap, reset on drain; combos 10k–50k, none for the same shot or after 4 s |
| GT-BON-02 | PARTIAL: "≥8,500" | FULL: (25,000 + 2 × 1,000) × 2 = 54,000; next ball 26,000 at 1X; planets kept |
| GT-NEG-01 | PARTIAL | FULL: flippers dead, no save, bonus 0 — **fails: finding GT-3** (`tilt`) |

**Table finding GT-1 (GT-SKL-01):** there is no skill shot. A plunge into the lit top lane lights an S-T-A-R lane
(500, `starOver` ~L1780) and nothing more; neither `rollOver` (~L1735) nor `starOver` has skill-shot code.

**Table finding GT-2 (GT-WIZ-01):** the Sun's 60 s clock never runs. `stopClockPaused` (~L1130) is true whenever
`anyMultiball`, and the Sun is always a multiball, so "SUN LOST · TIME" never comes; the Sun only ends by draining to one
ball.

**Table finding GT-3 (GT-NEG-01):** a tilted drain still pays the bonus (+2,000 for 2 shots). `awardBonus()` (~L2989)
runs on every lost ball with no `nudge.tilted` check.

**Rulesheet wording (not failing):** GT-MOD-01 "25,000/shot + 250,000": the completing shot pays the 250,000 with no extra
25,000 (a Mercury visit is 275,000 + shot points); scripts assert the code. GT-BON-01 "ORBT / STAR multiplier": only
O-R-B-T raises the multiplier; S-T-A-R completion scores 5,000 and doesn't — not asserted either way until the wording
is settled. Exact Jupiter 40 / Neptune 60 spin thresholds are bracketed (a soft orbit stays under, a full orbit goes
over), not hit exactly.

## Fixes, 2026-12-11 (Aaron: "fix 1 and 2")

- **Tilt forfeits the bonus** (GI-1, CTH-2, MON-1, LMP-1): a tilted drain now pays no end-of-ball bonus.
  `TableScene.startBonus`, `CthTableScene.startBonus`, `MonTableScene.startBonus`: `if nudge.tilted { bonusBase = 0 }`;
  `LmpTableScene.payBonus`: `base = nudge.tilted ? 0 : …` (so no BONUS banner either). Grand Tour's GT-3 goes to the
  Grand Tour session.
- **Tome II's last glyph pays its 5,000** (CTH-1): `CthCampaign.tomeShot` case 1 returns the glyph's `.progress`
  (no banner) before `finishTome(1)`.
- Build tags: GI `Lab v9`, Cthulhu `T3 M11 v5`, Monsoon `T4 M11 v8`, Lamplight `T5 M9 v45`.
- Health (rules): Grey Invasion 248/0, Cthulhu 329/0, Monsoon 283/0, Lamplight 182/0 — all four tables 100% Full✓.

## Grand Tour follow-up, 2026-12-11

Grand Tour committed its fixes (84b498a tilt, 27c437d skill shot, 67cf516 Sun clock); S-T-A-R raising the multiplier
(r11) was still uncommitted in the working tree at this run. Aaron decided: S-T-A-R raises the multiplier like O-R-B-T;
Mercury's completing shot pays the 250,000 visit only. Scripts (Rules Lab section only): `sunTimer` forbid 46 → 49 s;
`skillShot` asserts the ring on R and exactly 10,500; new `skillMiss` (a lane change moves the ring: no skill shot, 500);
new `starMultiplier` (S-T-A-R → 2X, then O-R-B-T → 3X); `tilt` now asserts a tilted drain scores 0. GT-BON-01 is
`asserted: full`. Rules Lab: 770 pass, 0 fail, 38 scripts; Grand Tour 20/20 Full✓.

## Decision, 2026-12-11 (Aaron)

Grey Invasion's and Cthulhu Rising's finales are finished by most advanced and expert Play Lab robots. Accepted as is:
"They are early tables." This is a decision, not a finding to fix; no tuning change is planned for either finale.

## Chance rules, 2026-12-24

Two Rules Lab steps: `.seed(n)` fixes what the table's chance rules draw next (0 = random again; every script starts
random), and `.assertRate(trial, seed:trials:chances:)` runs the table's own rule code thousands of times and checks each
outcome's share against the documented chance, within 4 standard deviations. Scripts: `chance` on all five tables,
`catGift` (The Lamplight), `tomeAwards` (Cthulhu Rising).

- **LMP-3 closed (LMP-MOD-05):** four real wake-ups on fixed seeds give book, gift, book with the cat bed, gift with it;
  over 20,000 draws each the gift comes 30% of the time, 60% with the bed.
- **A Lucky Evening's odds are asserted** (LMP-SKL-01): rare and better finds weigh 1.5 times as much.
- **CTH-4 closed (CTH-MOD-01):** the rulesheet lists the mystery award, and each of the three awards is asserted through a
  real tome finish, plus the thirds, and the points standing in for an award that can't be given.
- Also asserted: Tome II's glyph pairs, Wave 1's shot pairs, the skill lanes, Mercury, Venus, Uranus, the kinds of request.
- Not asserted (not in the rulesheets): festival nights' treasure odds, the pity finds, where the cat starts the night.

## Kaiju Protocol: Claude Cut (Table 13), 2026-12-26: 18 rules — 0 fully asserted, 8 linked and passing, 10 untested

First look, from the rulesheet, the scripts and Table 13's own run (T13 M4 v1: 7 scripts, 53 checks, 0 failures); nothing
was run again. The table is still being built, so this is a list of what is missing, not of faults. No rule gets
`asserted: full` yet. What the eight passing scripts leave out:

| Rule | Not asserted yet |
| :--- | :--- |
| KC-PRG-01 Skyline | towers C and R opening their channels, the 0.3 s between hits, a hit slower than 140 pt/s |
| KC-PRG-02 Railgun | that 2 ramps don't load it, the subway portal, toppling the weakest tower with no Kaiju out |
| KC-MOD-01 Kaiju Fights | a Kaiju staying across balls, no second one while one is out |
| KC-MOD-02 Tidebreaker | the tide after a railgun hit; the prize is an "at least" check (`.assertScoreDelta`) |
| KC-MOD-03 Voltjaw | 4 HP at the start, 1,000 a spin, 19 spins not being enough, the surge on a railgun hit, the 250,000 |
| KC-MOD-04 Apex Rex | the real 6 s and 18 s clocks (`stompNow` starts it), 5 HP at the start, the 25,000 and the 400,000 |
| KC-WIZ-01 Omega Protocol | everything after the lit flag (not built yet) |
| KC-SAV-01 Ball Save | the 14 s: a drain after it costs the ball |

Untested: KC-SKL-01, KC-MOD-05, KC-MB-01, KC-MB-02, KC-WIZ-02, KC-SAV-02, KC-SAV-03, KC-BON-01, KC-BON-02, KC-NEG-01.
KC-SAV-02 (hex shield), D-E-F and the nudge tilt are partly in the game already, so they could get scripts first.
