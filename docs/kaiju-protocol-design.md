# Table 10 — Kaiju Protocol (Design & Milestone Spec)

## Identity & Aesthetic

- **Theme**: Miniature city defense against escalating giant Kaiju.
- **Visual Style**: Bold comic-book / halftone ink — thick crisp ink outlines, Ben-Day halftone floor shadows, glowing city-window inserts, pop-up comic bursts (`KRAAK!`, `ZAP!`, `ROOOAAR!`, `BOOM!`), and heavy GI flashers (crimson/cyan city alerts).
- **Scale & Format**: 600 × 1300 full-length playfield, 2 main flippers, 3 balls, real-scale ball/flipper physics (CHOMP! / Grand Tour proven lower cabinet).

## Signature Toys & Interlocking Mechanics

1. **Destructible City Skyline (`towerL`, `towerC`, `towerR`)**
   - Three bashable miniature skyscraper clusters across the mid-upper playfield with lit window tiers.
   - Each tower collapses into flat rubble after 2–3 direct hits (or **1 Railgun blast**), physically removing its blocker body and opening the shot lane behind it.
   - Intact towers at end-of-ball multiply the **City Defense Bonus** (risk-reward: smash fast for wide lanes, or snipe around standing towers for big multipliers).

2. **Interactive Sweeping Railgun (`railgun`)**
   - Mounted on the left mid-wall (`x ≈ 68, y ≈ 600`) with an unobstructed sightline across the skyline and Kaiju bay.
   - Loaded via `mechaRamp` (when Railgun is charged) or via the hidden **Subway Tunnel** behind `towerC`.
   - Sweeps a glowing comic targeting laser across a 55° arc (`towerL` → `kaijuCore` → `towerC` → `towerR`); pressing **Action or either Flipper** fires the ball at `~2,200 pt/s`.
   - Hitting a standing tower demolishes it in 1 hit; hitting the exposed `kaijuCore` lands a **2× Railgun Crit**.

3. **Kaiju Jaw Magnet (`kaijuCore`)**
   - Upper-centerpiece Kaiju head behind the skyline.
   - When exposed (or during multiballs / Omega Protocol), an electromagnetic jaw-lock catches direct Core hits, holds the ball glowing for ~0.8 s with `"ROOOAAR!"` shockwave rings, registers boss damage, and spits it out cleanly (or holds for multiball release).

4. **Hidden Subway Tunnel (`subwayPortal`)**
   - Recessed scoop directly behind `towerC` (unreachable while `towerC` stands).
   - Once `towerC` collapses into rubble, shooting the exposed portal visibly streaks the ball beneath a translucent comic-ink street grate (cyan under-floor trail) straight into the **Railgun Loader**.

5. **Pop-Up Hex-Shield Barrier (`hexShield`)**
   - Center post between the lower flipper tips.
   - Completing the right-wall **Power Grid 3-Bank (`grid0`–`grid2`)** snaps the glowing comic-ink hex barrier up; it saves one center drain with a `"ZAP!"` flash before dropping (and relights left-outlane **Kickback** / triggers **City Rebuild**).

## Canonical Shots & Layout Plan

| Shot / Switch | Location | Role |
| :--- | :--- | :--- |
| `harborOrbit` | Left outer arch | Feeds D-E-F top lanes & Reactor pop bumpers |
| `subwayRamp` | Left inner ramp | Returns to left inlane; locks balls for Evacuation MB & charges Railgun |
| `towerL` / `towerC` / `towerR` | Upper-center skyline | Destructible skyscraper shields; `towerC` hides `subwayPortal` |
| `subwayPortal` | Behind `towerC` | Under-floor express feed directly into `railgun` |
| `kaijuCore` | Upper center behind skyline | Kaiju Jaw Magnet boss target & Super Jackpot |
| `mechaRamp` | Right inner ramp | Returns to right inlane; diverts to `railgun` when charged |
| `airstrikeOrbit` | Right outer arch + spinner | High-value spinner loop; Voltjaw Power Surge hurry-up |
| `railgun` | Left mid-wall cannon | Sweeping laser cannon; timed Action/Flipper fire |
| `grid0`–`grid2` | Right mid-wall 3-bank | Raises `hexShield`, relights Kickback, triggers City Rebuild |
| `lane0`–`lane2` | Top D-E-F rollovers | 1X–5X playfield multiplier & Skill Shot |
| `bumper` | Upper Reactor nest (3 pops) | Reactor energy & top-lane exit scatter |

## Parallel Rule Tracks (3-Ball Modern Arcade)

### Skill Shot & Ball Save
- **[KP-SKL-01]** Plunging into the pulsing **D-E-F** top lane awards Skill Shot (+15,000) and **instant Railgun Charge**.
- **[KP-SAV-01]** Generous **14 s ball save** on plunge (`BALL SAVED`).

### Track A — Kaiju Battles
1. **[KP-MOD-01] Tidebreaker (Harbor)** — Collapse 1+ tower to open Core; 3 Core hits (or 1 Railgun Crit + 1 hit) defeat it (+150,000).
2. **[KP-MOD-02] Voltjaw (Downtown)** — 2 towers shielding; lights timed **Power Surge** on `airstrikeOrbit` spinner; 4 Core hits (or 2 Railgun Crits) defeat it (+250,000).
3. **[KP-MOD-03] Apex Rex (Reactor)** — All 3 towers up; periodic **Stomp Shockwave** jolts playfield; 5 Core hits (or 2 Railgun Crits + 1 hit) defeat it (+400,000).

### Track B — City Multiballs & Mini-Wizard
- **[KP-MB-01] Evacuation Multiball (2-Ball — Primary Hook)** — 3 `subwayRamp` shots (or collapsing any 2 towers) launch 2-ball multiball; ramps & exposed Core pay Jackpots (50,000 + 25,000/step).
- **[KP-MB-02] Mecha Deployment (3-Ball — Mini-Wizard)** — Unlocks after defeating 2 Kaiju *or* 2 City Rebuilds (`grid0`–`grid2`). `mechaRamp` auto-reloads `railgun` for **Double Railgun Jackpots**.

### Final Wizard — Omega Protocol (4-Ball)
- **[KP-WIZ-01]** Unlocks after defeating all 3 Kaiju. All towers collapse; all 4 major shots (`harborOrbit`, `subwayRamp`, `mechaRamp`, `airstrikeOrbit`) light for Super Jackpots (250,000 × cycle).
- **[KP-WIZ-02]** Completing all 4 loads the Railgun for the **Omega Core Sniper Shot** → **CITY SAVED (+2,500,000 × cycle)** and starts **Protocol 2+**.

### Saves, Bonus & Negative Rules
- **[KP-SAV-02]** Clearing `grid0`–`grid2` raises **Hex-Shield** center post, relights left-outlane **Kickback**, and rebuilds 1 collapsed tower.
- **[KP-BON-01]** **D-E-F** lanes raise playfield multiplier (1X–5X); end-of-ball **City Defense Bonus** scales with intact towers + Kaiju defeated × multiplier.
- **[KP-NEG-01]** Standing `towerC` blocks `subwayPortal`; tilting disables flippers, drops Hex-Shield, cancels Railgun, and wipes end-of-ball bonus.

## Digital Playtest Targets (+10% Mobile Benchmarks)

| Skill Tier | Avg Min | Primary Hook (Evac MB / Tidebreaker) | Core Loop (1–2 Kaiju / Rebuild) | Mini-Wizard (Mecha MB) | Final Wizard (Omega) |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Beginner | 2–3 | 45–60% | 15–25% | <5% | 0% |
| Intermediate | 5–8 | 90%+ | 50–70% | 20–30% | 5–15% |
| Advanced | 10–15 | 98%+ | 90%+ | 50–70% | 25–35% |
| Expert | 12–20 | 99%+ | 98%+ | 85–95% | 50–75% |

## Milestone Plan

1. **M1 — Geometry & Grey Box**: Python layout generator (`tools/kaiju_layout.py` + clearances/sim check) → Swift `KaijuTableLayout.swift` + grey-box `KaijuTableScene.swift` (cabinet, 2 flippers, ramps, orbits, 3 destructible towers, subway tunnel, railgun, jaw magnet, hex-shield, power grid) + Shot Lab windows + 0-incident scatter check.
2. **M2 — Full Rules & RulesLab**: Implement Track A (3 Kaiju), Track B (Evacuation MB + Mecha Deployment), Omega Protocol, Hex-Shield, City Defense Bonus, `docs/rules/kaiju.md`, and 100% passing `RulesLab` suite.
3. **M3 — Play Lab Balance Pass**: Run 4-tier PlayLab (`GAMES=6–10`) and tune shot windows, timers, and scoring to hit the +10% digital benchmarks above.
4. **M4 — Comic-Book Art, Halftone Shaders & Audio**: Inked skyline & Kaiju sprites, halftone shadows, comic onomatopoeia bursts (`KRAAK!`, `ZAP!`, `ROOOAAR!`), GI blackout/alert flashers, and synthesized sound effects.
