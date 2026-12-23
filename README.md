# Pinball Lab

Eleven original pinball tables for iPhone (nine playable, two being built), made one after another to see how far a table can go — from a one-screen
prototype to 3D-rendered machines, a watercolor painting that colors itself as you play, a procedural multi-room
dungeon crawl, and an HP-based roguelite visit. SwiftUI + SpriteKit, no game engine.

| | Table | What it added |
|---|---|---|
| 01 | **Orbit Pinball** | Where it started: one screen, flippers, planet bumpers, slingshots, drop targets, a wormhole, skill shot and ball save. |
| 02 | **Grey Invasion** | A 600 × 1300 table bigger than the screen with a flying camera, two ramps, multiball, three saucer waves and a Mothership finale, all art drawn in code, and the first robot "Shot Lab". |
| 03 | **Cthulhu Rising** | Every part modelled and rendered in 3D (Blender), a clear ramp, a swaying Cthulhu toy, spinner, magnet, up-kicker, three-act story tuned by simulation, and synthesized audio. |
| 04 | **Monsoon** | Color as progress: starts as a pencil sketch and every goal washes watercolor into its region (Metal shader, different every game), crossing wire habitrails with a diverter and helix, captive ball, dust devil, and a live storm soundtrack. |
| 05 | **The Lamplight** | Cozy bookshop table with an upper loft flipper, untimed Regular Requests, persistent shop/friendship progression, shop cat perches, cozy spots (Grandfather Clock, Armchair), Evening Rush, and seasonal Festival Nights. |
| 06 | **Grand Tour** | Solar-system tour with a 5-hit Blast Door countdown into Mission Control, nine planet/sun stops (Mercury through Sun Slingshot 3-ball multiball), Moonshot 2-ball multiball, R-O-C-K-E-T banks, and hidden Pluto bonus stop. |
| 07 | **CHOMP!** | Real-scale shark-hunt table with pier mini-flipper + Flip-Lock, 3-tier Skill Shots, Kevin's Cameos, Tourists & Mayor Meltdown beach closures, Kevin Multiball 1–3, Tourist Taxi & Missing Sunscreen multiballs, Salty's Knot School, Rival Shark Bounty Hunts, Say Cheese, Kevin! wizard mode, and 6-ball Super Celebration. |
| 08 | **Neon Labyrinth** | Procedural multi-room dungeon-crawl pinball: connected Vault, Switchyard, and Core rooms traversed via directional exit portals across multiple floors. |
| 09 | **Quest & Flipper** | HP-based roguelite visit to the Haunted Forest (drains cost HP, impact speed × ball strength deals damage), Treant boss opening the Forest Gate exit, wisps, ghosts, roots, and the optional Lantern Witch boss. |
| 10 | **9 to Alive** *(being built)* | Goofy office zombies climb a tower of one-screen floors built on Neon's cell engine: solve each floor to reach the stairs before the horde catches up. Not yet in the lab runners. |
| 11 | **The Naturalist** *(being built)* | A field station where four habitats meet: lure strange creatures out, stun them and catch them for the field journal. Not yet in the lab runners. |

Each table has a "How it evolved" page in the app with its stats and lessons learned, plus a How to Play screen.

## Playing

- Touch the left or right half of the screen to flip; pull down on the plunger to launch; quick-flick a flipper finger to nudge.
- Game controllers work too: L1/L2 and R1/R2 flip, hold A (or pull the right stick down) to plunge, Menu pauses, A plays and resumes.
- Requires iOS 27, iPhone. Runs at 120 fps on ProMotion iPhones.

## Project layout

| Path | What's there |
|---|---|
| `GreyInvasionPinball/` | The app (folder-synced Xcode group). Shared lab engines (`ShotLab.swift`, `PlayLab.swift`, `RulesLab.swift`, `PlayLabWindows.swift`, `PlayLabReturns.swift`, `LabOverrides.swift`) and Grey Invasion at top level; table folders `Orbit/`, `Cthulhu/`, `Monsoon/`, `Lamplight/`, `Tour/`, `Chomp/`, `NeonLabyrinth/`, `QuestFlipper/`, and the two in progress, `NineToAlive/` and `Naturalist/`. |
| `GreyInvasionPinball/Assets.xcassets` | Per-table art sets (`OrbitArt`, `CthArt`, `MonArt`, `QfArt`, etc.). |
| `GreyInvasionPinball/Sounds` (and `*Sounds`) | Each table's sound effects and dynamic music/storm loops. |
| `docs/rules/` | Standardized, machine-checked Markdown rulesheets for all 8 lab tables (`README.md` defines the format and live coverage matrix). |
| `docs/HANDOFF.md` | The build diary: every milestone and playtest round, what changed and why. |
| `tools/` | Python & shell scripts for art, sound, Shot Lab, Play Lab, Rules Lab, parameter sweeps, flight-recorder replays, and rulesheet auditing. |
| `Info.plist` | Keys merged into the generated Info.plist: 120 Hz, controller support, App Store category. |
| `CREDITS.md` | Every asset, its source and licence. |

## Standardized Table Rulesheets (`docs/rules/`)

Every active table has a canonical rulesheet in `docs/rules/<slug>.md` following a single standard (see [`docs/rules/README.md`](docs/rules/README.md)):

- **YAML frontmatter**: `table`, `slug`, `prefix`, `scene`, and `balls` (or HP rules).
- **8 standard sections**: `Overview`, `Canonical Shots & Switches`, `Skill Shots`, `Core Progression & Modes`, `Multiballs`, `Wizard Mode`, `Saves, Extras & Specials`, and `Bonus, Multipliers & Tilt`.
- **Stable Rule IDs + `covers:` links**: Every testable rule is tagged with `[PREFIX-CAT-NN]` (categories: `SKL`, `PRG`, `MOD`, `MB`, `WIZ`, `SAV`, `BON`, `NEG`) and `` `covers: <script1,script2 | untested>` `` pointing to its Swift `RulesLab` script(s). All **130/130 rules (100%)** are currently live-passing across all 8 tables.

Audit rulesheet formatting, broken script links, and live pass/fail coverage across all 8 tables with `tools/rules_doc.py` (also run automatically by `tools/lab_health.py` on every `rules` check):

```bash
python3 tools/rules_doc.py                 # 8-table coverage matrix + live health status
python3 tools/rules_doc.py --untested      # list every untested Rule ID across all tables
python3 tools/rules_doc.py --table chomp   # rule-by-rule breakdown for one table
python3 tools/rules_doc.py --check --sync  # validate links & refresh docs/rules/README.md
```

## Testing labs (Debug builds)

Three automated labs live in Debug builds (excluded from Release builds):

1. **Shot Lab** (`ShotLab.swift`) — Sweeps every flip delay on every flipper (cradle, inlane, drop, hold, post-pass) to measure exact shot timing windows, plus a `scatter` stuck-ball finder.
2. **Play Lab** (`PlayLab.swift`) — Runs robot players at four skills (`beginner`, `intermediate`, `advanced`, `expert`, plus calibrated `custom`) through full games with real rules and 120 Hz physics. Each tier has distinct timing accuracy (`timingSigma`: `0.100 / 0.030 / 0.010 / 0.0045 s`, tunable via `Lab.sigma*`), catch/aim rates (including Intermediate cradle + inlane aiming and Expert's lit-shot-first post-pass logic), and per-skill default game caps (`480 / 600 / 900 / 1200 s`), recording drains, scores, aims, intent, objectives, 4-tier digital completion benchmarks, watchdog incidents, and 120 Hz flight-recorder dumps.
3. **Rules Lab** (`RulesLab.swift`) — Fires a deterministic shot cannon and real physical inputs (`.plunge`, `.drain`, `.action`, `.nudge`) through scripted rule sequences, asserting banners, forbidden events (`.forbid`), live table state flags (`rulesLabFlags` / `.assertFlag`), score ranges, multipliers, and ball counts. Runs all scripts for a table in a single Simulator launch (`-ruleslab-script all`) with clean table resets between scripts.

All three labs run **120 Hz** by default. Ask for the legacy 60 Hz pass with `HZ=60` / `HZ=both` or `-shotlab-hz` / `-playlab-hz`.

### How the Play Lab robots play

The robots are a measuring instrument, so what each skill does is written down here and every habit has a switch.

| Skill | Flip timing error | Catches a ball coming down | Aims | Follows the table's goals | Target time per ball |
|---|---|---|---|---|---|
| `beginner` | 100 ms | never | no | no | 20–60 s |
| `intermediate` | 30 ms | 40% | 30% of the time, at a lit shot | no (the lights, not the rules) | 1–2 min |
| `advanced` | 10 ms | 85% | always | yes | 2–5 min |
| `expert` | 4.5 ms | 95% | always | yes, and plans the way across | 10+ min |

- **Goals.** Each lab table tells the lab what is lit (`playLabLit`) and what it is asking for, most important first
  (`playLabGoals`, e.g. Grey Invasion: jackpot → the running wave's targets → Extra Ball → start the wave → ramps that
  light the Hangar). Advanced and expert robots shoot the first goal's shots before anything else that is lit. The
  report's **Playing with intent** section shows, for every aimed flip, whether it went at the goal, at another lit shot,
  was a feeder, came from an upper flipper, or had nothing reachable lit — and how long each lit shot took to make.
- **Feeders.** When the wanted shot belongs to the other flipper, the expert shoots whichever of its own shots most
  often brings the ball back there. Those return rates are measured from real robot games by
  `tools/playlab_returns.py`, which writes `PlayLabReturns.swift`.
- **Inlane feeds.** The aiming robots see a ball coming down an inlane while it is still on its way (`Lab.feedSight`); the expert cradles 30% of those and shoots from the cradle, the others flip at them (`Lab.feedCradleExpert` / `Advanced` / `Intermediate`; `=1` plays a table's feed loops at full strength).
- **Two-ball play.** In multiball a second flipper may catch and aim while the first holds its ball (expert only; measured 2026-12-08, it cost the advanced robot points on Grey Invasion). `Lab.twoBallAdvanced=1` gives it to the advanced robot for a test.
- **Completion benchmarks** are what the skill tiers are calibrated to: the share of games that reach a table's
  primary hook, core loop, mini-wizard and final wizard (bands in `playlab_report.py`: `DIGITAL_TARGETS`, and each
  table's milestones in `TABLE_MILESTONES`). The robots are the same on every table and are held to those bands at the
  **median across the tables** — `tools/playlab_calibration.py` prints that median and each table beside it. A single
  table far outside a band is a finding about that table, not a reason to retune the robots.
- **Time-per-ball targets** come from published pinball data (beginner and expert) and estimates (the middle two); a
  table can have its own (The Lamplight is a cozy table: roughly double). The report judges every skill against them
  under that skill's own game cap.

Switches and values (pass with `OVERRIDE="…"` / `-override "…"`; `LabOverrides.swift` has the full list):

| On by default | Off by default | Values |
|---|---|---|
| `Lab.nudge`, `Lab.goals`, `Lab.feeder`, `Lab.intentBySkill`, `Lab.feedSight`, `Lab.twoBall`, `Lab.riskPick`, `Lab.postPass` (only where a flipper has a measured pass timing) | `Lab.deadBounce`, `Lab.mbTrap`, `Lab.passExplore`, `Lab.expertNudgeMulti` | `Lab.sigmaBeginner` / `Intermediate` / `Advanced` / `Expert`, `Lab.intermediateCatch`, `Lab.advancedCatch`, `Lab.intermediateAim`, `Lab.tipLead`, `Lab.feedCatchSpeed`, `Lab.cradleStill`, `Lab.expertNudgeReach`, `Lab.expertNudgeCooldown`, `Lab.feedCradleExpert` / `Advanced` / `Intermediate` |

A change to any of these moves the baselines: re-run the sweep and re-accept the health references afterwards.
Robot scores vary a great deal from game to game — an A/B needs about 12–24 games per arm before a difference in
score or drains means anything.

### Headless, Fast-Forward & Parallel Workers (Simulator)

- **Headless zero-render stepping (`HEADLESS=1`, default in `lab_health.py` and `lab_sweep.py`)**: Steps physics at exact 1/120 s ticks without Metal rendering — dramatically faster and immune to Simulator GPU stalls. Pass `--gui` to `lab_health.py` or `HEADLESS=0` to render frames.
- **Fast-forward (`FAST=8`, `-lab-fast N`)**: Runs N fixed 1/120 s steps per tick (~4–8× real time).
- **Parallel Simulators (`--jobs 4` / `PARALLEL=4`)**: Builds once and dispatches tables or sweep variants across cloned Simulators (`<DEVICE> · lab 2`, `· lab 3`, … auto-cloned via `simctl clone` on first use).
- **Deterministic seeding (`SEED=12345`, `-lab-seed N`)**: Reproducible PRNG per game so A/B sweeps and health checks compare apples to apples.

### 5-Second 120 Hz Flight-Recorder Micro-Replays

`PlayLab` and `RulesLab` continuously record a 5-second 120 Hz ring buffer (`FlightRecorder`: ball positions/velocities, flipper buttons, robot mode, shots, banners, aims, nudges):

- **Play Lab**: Auto-dumps `ShotLab/flight-<table>-…-incident-….json` on every watchdog incident, and on up to 6 drains per game when `FLIGHT_DRAINS=1` (`-lab-flight-drains 1`).
- **Rules Lab**: Auto-dumps `ShotLab/flight-<table>-…-rules-<script>-step<N>.json` on any `RULES FAIL`.
- **Interactive slow-mo viewer** (`tools/lab_replay.py`): Prints a terminal kinematic breakdown and opens a self-contained dark-mode HTML canvas player with play/pause, 0.1×–1× speed, frame stepping, velocity vectors, flipper states, and an event timeline:

```bash
HEADLESS=1 FLIGHT_DRAINS=1 tools/playlab_run.sh chomp 1 120 advanced
python3 tools/lab_replay.py ShotLab/flight-….json --html     # opens in browser (--no-open to skip)
```

### On the pause card

| Button | What it does |
|---|---|
| **Shot Lab** | Runs the Shot Lab on this table. |
| **Lab: …** | Runs a table-specific Shot Lab scenario (e.g., GI *bank down*; Cthulhu *Cthulhu up*, *sigils down*, *ritual*; Monsoon *devil raging*; Lamplight *books down*, *cat on mantel*). |
| **Play Lab** | All four skills at 120 Hz. |
| **Play Lab · quick** | One expert game at the device's own rate, 3-minute cap; shares the report when done. |
| **Watch the robots** | Robots play at real speed with sound and camera; nothing saved. Menu stops it. |
| **Record me** | Records one of your own games for `playlab_calibrate.py`. |
| **What-if** | Live `LabOverrides` (e.g., `Lab.nudge=0, Lab.tipLead=0.04`). Applies until app quit. |

### From the Mac's Terminal (unattended, in the Simulator)

Run from the project root. Table slugs: `greyinvasion`, `lamplight`, `cthulhu`, `monsoon`, `grandtour`, `chomp`, `neon`, `quest`.

**Health Check (one-command regression check)** — `tools/lab_health.py TABLE[,TABLE…]`

```bash
python3 tools/lab_health.py all --jobs 4                              # full 8-table check (stuck + windows + play + rules + rulesheet drift)
python3 tools/lab_health.py all --only rules --jobs 4 --sync-rules    # full RulesLab suite + refresh docs/rules/README.md (~0.5 min)
python3 tools/lab_health.py chomp,quest --only rules --jobs 2         # comma-separated table subset
python3 tools/lab_health.py chomp --accept                            # save accepted baseline in tools/lab_accepted/ & sync rules matrix
python3 tools/lab_health.py chomp --only stuck,windows --all-windows  # include inlane & post-pass sweeps
```

**Parameter Sweep & Auto-Tuning** — `tools/lab_sweep.py` & `tools/shotlab_windows.py`

```bash
# Parallel A/B or grid sweep of LabOverrides, ranked against the baseline. --games 2 is a smoke test: use 12+ games
# per skill before trusting a difference in score or drains.
python3 tools/lab_sweep.py chomp --variant base="" --variant tight="Lab.tipLead=0.04" --variant loose="Lab.tipLead=0.07" --games 12 --jobs 3
python3 tools/lab_sweep.py neon --param Nl.coreInnerGap=95,110,125 --include-baseline --jobs 4

# Auto-update PlayLabWindows.swift directly from the latest Shot Lab sweeps (--dry-run previews diff)
python3 tools/shotlab_windows.py --swift --table chomp --only cradle --dry-run
```

**Shot Lab & Rules Lab** — `tools/shotlab_run.sh TABLE [SCENARIO] [FLIPPERS] [START]`

```bash
tools/shotlab_run.sh monsoon                          # full cradle sweep, every flipper
tools/shotlab_run.sh cthulhu "" "" inlane             # inlane feed sweep
tools/shotlab_run.sh chomp "" "" scatter              # stuck-ball finder (DROPS=80..150)
RULES_SCRIPT=all HEADLESS=1 tools/shotlab_run.sh chomp ruleslab   # full RulesLab suite
RULES_SCRIPT=wizard,knots tools/shotlab_run.sh chomp ruleslab     # specific scripts
```

- Starts (`START=`): `cradle` (default), `inlane`, `drop`, `hold`, `holdfast`, `pass`, `scatter`.

**Play Lab & Multi-Table Baseline Sweep** — `tools/playlab_run.sh` & `tools/playlab_sweep.sh`

```bash
HEADLESS=1 tools/playlab_run.sh chomp 2 120 advanced,expert
HEADLESS=1 FLIGHT_DRAINS=1 tools/playlab_run.sh quest 1 120 advanced
HEADLESS=1 PARALLEL=4 tools/playlab_sweep.sh 2 120 greyinvasion lamplight cthulhu monsoon grandtour chomp neon quest
BASELINE=latest HEADLESS=1 PARALLEL=4 tools/playlab_sweep.sh 2 120 greyinvasion lamplight cthulhu monsoon
```

- Key environment variables: `HEADLESS=1`, `FAST=8`, `SEED=12345`, `SKIP_BUILD=1`, `BUILD_ONLY=1`, `FLIGHT_DRAINS=1`, `RULES_SCRIPT=all`, `DEVICE="iPhone 18 Pro Max"`, `CAP=SECONDS` (overrides per-skill defaults `480/600/900/1200`), `OVERRIDE="…"`, `CUSTOM="…"`, `BASELINE=latest|<stamp>`, `PARALLEL=4`.

### Launch arguments (Xcode scheme or `simctl launch`)

| Argument | Meaning |
|---|---|
| `-shotlab TABLE` | Open the table, run Shot Lab (or Rules Lab when `-shotlab-scenario ruleslab`), quit when saved. |
| `-shotlab-scenario NAME` · `-shotlab-flippers left,right` · `-shotlab-start inlane` · `-shotlab-hz 120\|60\|both` · `-shotlab-drops N` | Shot Lab configuration. |
| `-ruleslab-script all\|name1,name2` | RulesLab script(s) to execute in a single launch (default: `all`). |
| `-playlab TABLE` | Open the table, run Play Lab, quit when saved. |
| `-playlab-games N` · `-playlab-hz 120\|60\|both` · `-playlab-skills expert,custom` · `-playlab-cap SECONDS` · `-playlab-plunge [REPEATS]` | Play Lab configuration. |
| `-lab-fast N` · `-lab-headless 1` · `-lab-seed N` · `-lab-flight-drains 1` | Fast-forward steps/tick, zero-render stepping, deterministic PRNG seed, drain flight dumps. |
| `-override "Lab.nudge=0,Lab.sigmaExpert=0.0045"` · `-playlab-custom "base=intermediate,sigma=0.018,catch=0.70"` | What-if overrides & custom skill profile. |

### Analysis & reporting tools (`tools/`)

| Tool | What it does |
|---|---|
| `lab_health.py TABLE\|all [--only …] [--jobs N] [--sync-rules] [--accept]` | One-command parallel health check (stuck balls, windows, Play Lab, Rules Lab, and rulesheet drift/coverage) against `tools/lab_accepted/`. |
| `lab_sweep.py TABLE --variant / --param [--games N] [--jobs N]` | Parallel A/B and grid parameter sweep ranked against the baseline (give it enough games: 12+ per skill). |
| `lab_refresh.py TABLE [--only cradle,inlane,pass]` | One-command calibration refresh: Shot Lab sweeps and the plunge sweep, then regenerates `PlayLabWindows.swift` and `PlayLabReturns.swift`. |
| `playlab_returns.py [--since DATE] [--print]` | Measures, from Play Lab reports, where the ball comes back after each cradle shot (same flipper / other flipper / drain) and writes `PlayLabReturns.swift` for the feeder rule. |
| `lab_replay.py FLIGHT.json [--html] [--no-open]` | Terminal summary + interactive dark-mode slow-mo HTML viewer for 120 Hz flight-recorder dumps and Play Lab replays. |
| `lab_replay_game.py REPORT.json [GAME] [--show] [--from S]` | Plays one game of a `HEADLESS=1 SEED=…` Play Lab report again on the same build and checks it is the same game; `--show` draws it in the Simulator, `--from` jumps to a time. |
| `rules_doc.py [--table SLUG] [--untested] [--check] [--sync]` | Audits `docs/rules/*.md` against Swift `rulesScripts` and live `ShotLab/health-*.json` pass/fail results. |
| `playlab_report.py REPORT.json --html` | Play Lab report: scores, drains, time per ball against the design targets (per-skill caps), objectives, 4-tier digital completion benchmarks, aims, intent, heat maps, time-to-objective curves, and replay player. |
| `playlab_calibration.py [--since DATE] [--min-games N] [REPORTS…]` | Are the robots calibrated? Median completion rates per skill across the tables against the benchmark bands, then each table's own completion and time per ball. |
| `playlab_index.py --out ShotLab/sweep-X.html REPORTS… [--baseline latest]` | Multi-table comparison index + JSON baseline manifest. |
| `playlab_merge.py` / `playlab_calibrate.py` / `playlab_halloffame.py` | Merge runs, calibrate custom skill from human recordings, refresh in-app Hall of Fame. |
| `shotlab_windows.py` / `shotlab_stuck.py` / `shotlab_analyze.py` | Extract timing windows (and sync `PlayLabWindows.swift` via `--swift`), map stuck spots, compute per-skill shot odds. |

## Credits

Built by Aaron Tilley with Claude. Kenney (kenney.nl) CC0 art and sounds, Orbitron and Cinzel fonts (SIL OFL 1.1);
Monsoon's desert-storm painting was generated with ChatGPT from Aaron's description; everything else was made for these
tables. Full list in [CREDITS.md](CREDITS.md).
