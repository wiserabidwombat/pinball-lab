---
table: 9 to Alive
slug: alive
prefix: NTA
scene: GreyInvasionPinball/NineToAlive/NtaRules.swift
balls: 3
---

# 9 to Alive — Rulesheet

## Overview

A 3-ball climb up an office tower full of zombies, on Neon Labyrinth's shared cell engine. Each building is a column of 8 single-screen floors: the Lobby, six middle floors shuffled from nine (a new shuffle every game; the Executive suite, when picked, is always the top middle floor) and the Roof. Every floor's only way up is the stairs up the middle, and each floor has its own goal that opens them. A zombie horde climbs from the basement behind you. Signal the helicopter from the Roof, catch its ladder, survive the escape multiball, and the run goes on in the next building, where the horde is faster.

Rules Lab: `tools/shotlab_run.sh alive ruleslab` (one tall column with every floor, `GreyInvasionPinball/NineToAlive/NtaRules.swift`). Room code: `GreyInvasionPinball/NineToAlive/Nta*Room.swift`.

## Canonical Shots & Switches

| Cannon / Event | Feature | Base Points |
| :--- | :--- | :--- |
| `stairs` / `exitTop` | The stairs up the middle (every floor) / out the top to the floor above | 5,000 open / 5,000 upstairs |
| `lane` → `door`, `doorWire` | Lobby revolving door (spinner up the left lane) | 100 a spin / 1,000 through |
| `B` `A` `R` → `deskB`… / `cabinetB`… | B · A · R barricade (reception desk, filing cabinets, server racks, weight rack) | 10,000 |
| `GARY` / `PAM` → `zombieGary` / `zombiePam` | Lobby zombies | 2,500 |
| `W1`–`W3` → `wall1`–`wall3` | Cubicle walls / HR form letters (drop targets across the stairs' mouth) | 1,000 / 1,500 |
| `ALARM` → `alarm` | Cubicle farm fire alarm | 5,000 |
| `conga` | Cubicle farm conga line | 2,500 |
| `LOCK` → `lock` | Server room door lock | 2,000 |
| `PROJ` → `projector` | Conference room projector | 2,000 |
| `cooler1`–`cooler3` → `cooler` | Break room water coolers (pop bumpers) | 250 |
| `lane` → `copier` | Copy room copier lane | 2,000 a copy |
| `laneL` / `laneR` → `sorted` | Mailroom chutes | 3,000 |
| `B` `A` `R` (trays) → `splat` | Cafeteria food fight | 2,000 |
| `lane` → `coolLane` | Gym cool-down lane | 2,000 |
| `1`–`4` → `dial1`–`dial4` | Executive suite safe dials | 2,000 |
| `H` `E` `L` `P` → `flareH`… | Roof flares (jackpots in the escape) | 5,000 / 100,000 |
| `ladder` → `ladderCatch` | Roof helicopter ladder | 50,000 escape |
| `leftOutlane` / `rightOutlane` | Kickback / outlane save | — |

## Skill Shots

No skill shot: every ball comes up from below onto a flipper.

## Core Progression & Modes

- **[NTA-PRG-01]** *Revolving Door Opens the Lobby Stairs* — Each spin of the revolving door (the right flipper's shot up the left lane) scores 100; one shot counts at most 20 spins, and at 40 counted spins (two shots) the stairs open (`STAIRS OPEN!`, 5,000). A ball through the lane rides the left return wire to the inlane. `covers: lobbyDoor` `asserted: full`
- **[NTA-PRG-02]** *Locked Stairs* — A shot into shut stairs bounces back out (`STAIRS LOCKED`). `covers: lobbyLocked` `asserted: full`
- **[NTA-PRG-03]** *Upstairs* — With a floor's stairs open, a shot in rides up and out the top (`UPSTAIRS!`, 5,000) and the ball comes up from below on the floor above. `covers: upstairs` `asserted: full`
- **[NTA-PRG-04]** *B · A · R Barricade* — All three B · A · R targets board up the stairwell (10,000): the horde stops climbing for 20 s, and another barricade adds 20 s more, up to 40 s. `covers: barricade` `asserted: full`
- **[NTA-PRG-05]** *Barricades on Every Floor* — Every floor but the Mailroom and the Executive suite has a B · A · R (the Lobby's desk; the Cubicle farm's, Conference room's and Break room's filing cabinets; the server racks; the HR desk; the Cafeteria's cabinets; the Gym's weight rack; the Copy room's panel while the copier isn't jammed). `covers: floorBarricades,copyBarricade` `asserted: full`
- **[NTA-PRG-06]** *Lobby Zombies* — GARY (the right flipper's steep cross shot) and PAM (the left flipper's) are standups: a bonk scores 2,500. `covers: zombies` `asserted: full`
- **[NTA-PRG-07]** *Lobby Drain Costs a Ball* — A drain on the Lobby always costs a ball. `covers: lobbyDrain` `asserted: full`
- **[NTA-PRG-08]** *Drains Drop a Floor* — A drain on a floor above the horde's next floor drops the ball to the floor below (`FROM ABOVE`) and costs nothing. `covers: floorDrop` `asserted: full`
- **[NTA-PRG-09]** *Zombies at the Door* — The horde never comes onto the ball's floor: it waits one floor below. With it right underneath, a drain costs a ball; the next ball comes up on the same floor and the horde is knocked back one floor. `covers: hordeAtDoor` `asserted: full`
- **[NTA-PRG-10]** *The Horde Climbs* — The horde climbs a floor at 75 s per floor at first, speeding up the longer the ball stays on one floor (+1× every 60 s), so ~52 s for the first floor; climbing higher starts the pace over. `covers: hordeClimb` `asserted: full`
- **[NTA-PRG-11]** *Cubicle Farm: Knock Down the Cubicles* — Three cubicle walls (drop targets) block the stairs' mouth, 1,000 each; all three down opens the stairs. `covers: cubicleWalls` `asserted: full`
- **[NTA-PRG-12]** *Cubicle Farm: The Conga Line* — Five zombies dance a loop round the stairs, dawdling across the front. Each time the line crosses the stairs, one knocked-down wall pops back up (`SOMEONE PUT A CUBICLE BACK!`). A bonk scatters the line for 4 s (2,500). `covers: cubicleConga` `asserted: full`
- **[NTA-PRG-13]** *Cubicle Farm: Fire Alarm* — The fire alarm (the left flipper's shot up the right wall, 5,000) sets off the sprinklers: every wall goes down (the stairs open) and the line scatters. `covers: cubicleAlarm` `asserted: full`
- **[NTA-PRG-14]** *Server Room: The Door Lock and the Laser* — Three hits on the door lock (2,000 each) open the stairs. A security laser across the lock is on 1.5 s, off 1.5 s (it flickers just before it comes on); a hit while it's on doesn't count (`ZAP! WAIT FOR THE LASER`). `covers: serverLock` `asserted: full`
- **[NTA-PRG-15]** *Conference Room: The Meeting* — A meeting table fills the stairs' mouth (`SHHH! WE'RE IN A MEETING`). Three projector hits (2,000 a slide) adjourn it: the stairs are open for 25 s on this floor, then the meeting comes back and the slides start over. `covers: conferenceMeeting` `asserted: full`
- **[NTA-PRG-16]** *Break Room: The Vending Machine* — Every water-cooler pop (250) charges the vending machine; at 20 pops it drops the stairwell key (`CLUNK!`, 10,000) and the stairs open for good. `covers: breakCoolers` `asserted: full`
- **[NTA-PRG-17]** *Copy Room: Print Your Exit Pass* — A shot up the copier lane makes a copy (2,000). The second copy jams the copier: the panel's buttons light 1 · 2 · 3 (B · A · R) and must be hit in order (1,000 each; a wrong one takes back one press; a lane shot makes no copy while jammed). Cleared (5,000), the jammed copy prints: two copies print the exit pass and the stairs open. `covers: copyJam` `asserted: full`
- **[NTA-PRG-18]** *HR Office: Fill In the Form* — The three walls across the stairs carry the letters of a short office word (FAX, PEN, INK …), shuffled. Hit them in order (1,500 each, each drops); a wrong letter pops the last one back up. All three down: `FORM FILED! STAIRS OPEN`. `covers: hrForm` `asserted: full`
- **[NTA-PRG-19]** *Mailroom: Sort the Packages* — A package addressed LEFT or RIGHT comes down the conveyor; shoot it up that side's chute (3,000). The wrong chute is `RETURN TO SENDER`: the same package comes again. Three sorted open the freight lift (the stairs). `covers: mailSort` `asserted: full`
- **[NTA-PRG-20]** *Cafeteria: Food Fight* — Three zombies queue at a counter across the stairs' mouth (`NO CUTTING!`). Each tray hit (2,000) sends the front one off; while any are still in line, one shuffles back every 12 s. The line cleared: the counter's gone and the stairs open for good. `covers: cafeteriaLine` `asserted: full`
- **[NTA-PRG-21]** *Gym: The Treadmill* — A belt across the climbing wall's foot runs 2 s and stops 1.5 s; a shot in while it runs is thrown back. The cool-down lane (2,000) stops it for 8 s. `covers: gymBelt` `asserted: full`
- **[NTA-PRG-22]** *Executive Suite: Crack the Safe* — Four dials; the combination is three different numbers in a shown order, the next one blinking (2,000 a click). A wrong number takes back one click (it counts as the first click when it is the first number). Cracked: 25,000 and the stairs open. `covers: execSafe` `asserted: full`
- **[NTA-PRG-23]** *Lobby: GARY and PAM* — From the second building on, the Lobby's zombies come out (never in the first building). After 20 s on the Lobby, GARY shambles out and blocks the door lane; after 30 s, PAM blocks the stairs; one is out at a time. A bonk knocks a blocking zombie home: 2,500 plus 5,000 for the clear. `covers: zombiesBlock` `asserted: full`

## Multiballs

- **[NTA-MB-01]** *H · E · L · P, the Helicopter and the Escape* — On the Roof, each flare's first hit lights its letter (5,000) and stalls the horde 5 s. All four call the helicopter: it flies in (10 s) and lowers a swinging rope ladder. A ball shot up through the bottom rung is caught and climbs in: ESCAPE (50,000), and the escape multiball starts with 3 balls. The flares are jackpots (100,000); all four collected relight them 50,000 higher. The horde waits and no drain costs a ball. When one ball (or none) is left, the multiball ends with the NEXT BUILDING bonus (250,000 × the building's number) and the run goes on in a fresh building's Lobby, where the horde climbs 10 s a floor faster (down to 30 s). `covers: roofEscape` `asserted: full`

## Wizard Mode

No wizard mode: the run goes on building after building, each faster than the last.

## Saves, Extras & Specials

- **[NTA-SAV-01]** *Kickback* — Every ball starts with the left outlane's kickback lit; it kicks one drain back into play. `covers: kickback` `asserted: full`
- **[NTA-SAV-02]** *Outlane Save* — Hitting every target on a floor lights its right outlane save (`OUTLANE SAVE LIT`). `covers: outlaneSave` `asserted: full`

## Bonus, Multipliers & Tilt

- **[NTA-NEG-01]** *Tilt* — Too many nudges tilt the ball: the flippers die and the floor's goals stop counting. `covers: tilt` `asserted: full`
