---
table: The Lamplight
slug: lamplight
prefix: LMP
scene: GreyInvasionPinball/Lamplight/LmpTableScene.swift
balls: 3
---

# The Lamplight — Rulesheet

## Overview

A cozy 3-ball bookshop table with an upper loft flipper, persistent shop/friendship progression, seasonal cycles, and untimed Regular Requests. Help regulars complete their shot sequences to raise the bonus multiplier (1X–5X), earn finds and tips, trigger Evening Rushes, and reach each season's Festival Night.

## Canonical Shots & Switches

| Cannon / Event | Feature | Notes |
| :--- | :--- | :--- |
| `book0`–`book3` | 4-bank fire screen / bookshelf drop targets | Opens the Fireplace when all 4 drop |
| `fireplace` | Fireplace scoop | Opens after clearing `book0`–`book3` |
| `kettle` | Tea kettle target | Step 2 of Tea requests |
| `mail` | Mail slot scoop | Completes Favor requests; reachable from loft |
| `ramp` | Loft ramp | Feeds the upper loft flipper; Step 1 of Tea |
| `leftLoop` / `rightLoop` | Left & right orbits | Completes Book requests & Loop Combos |
| `windowSeat` | Upper-loft Window Seat shot | Loft flipper target |

## Skill Shots

- **[LMP-SKL-01]** *Full Plunge to Loft (Lucky Evening)* — A full plunge reaching the loft awards a Lucky Evening (rare and better finds × 1.5 in the draw until closing). `covers: plungeAndCat,chance` `asserted: full`

## Core Progression & Modes

- **[LMP-PRG-01]** *Fire Screen Opens Fireplace* — Knocking down all 4 `book0`–`book3` targets lights and opens the Fireplace (`FIREPLACE OPEN`), and shooting `fireplace` collects the Fireplace award. `covers: fireplace` `asserted: full`
- **[LMP-MOD-01]** *Regular Requests (Book)* — Completing `book0`–`book3` followed by `leftLoop` or `rightLoop` fulfills a Book request, awarding points, tips, and +1X bonus multiplier. `covers: requests,chance` `asserted: full`
- **[LMP-MOD-02]** *Regular Requests (Tea)* — Making `ramp` followed by `kettle` fulfills a Tea request. `covers: requests` `asserted: full`
- **[LMP-MOD-03]** *Regular Requests (Favor)* — Shooting `mail` fulfills a Favor request. `covers: requests` `asserted: full`
- **[LMP-MOD-04]** *Regular Requests (Chat)* — Getting the ball up to the loft fulfills a Chat request. `covers: requests,plungeAndCat` `asserted: full`
- **[LMP-MOD-05]** *Shop Cat & Cat Gift* — Interacting with the shop cat at her nightly perch triggers her perch perk; waking her from a nap pays 500 plus a book, or (30% chance, 60% with the cat bed) a Cat Gift for the collection instead. `covers: plungeAndCat,catGift,chance` `asserted: full`
- **[LMP-MOD-06]** *Window Seat & Loft Finds* — Shooting `windowSeat` from the loft flipper awards a loft find and increments `loftFindsTonight`. `covers: loft,chance` `asserted: full`

## Multiballs

- **[LMP-MB-01]** *Evening Rush* — Fulfilling consecutive requests triggers an Evening Rush multiball/frenzy and increments `rushesTonight`. `covers: rushAndFestival` `asserted: full`

## Wizard Mode

- **[LMP-WIZ-01]** *Festival Night* — Reaching the seasonal request threshold lights and starts the season's Festival Night (`festivalTonight`). `covers: rushAndFestival` `asserted: full`

## Saves, Extras & Specials

- **[LMP-SAV-01]** *Ball Save* — There is no ball save by default. The Grandfather Clock gives each ball an 8 s save (once per ball), and the Rush and Festival Night start with 10 s and 15 s of save; a saved drain returns the ball without decrementing `ballsLeft`. `covers: saves,noSave,rushAndFestival` `asserted: full`
- **[LMP-SAV-02]** *Cozy Spots (Armchair Bonus Hold)* — When the Armchair cozy spot is active, `bonusX` is retained across ball drains instead of resetting to 1X. `covers: armchair` `asserted: full`

## Bonus, Multipliers & Tilt

- **[LMP-BON-01]** *Loop Combo → Lucky Evening* — Chaining `leftLoop`/`rightLoop` triggers a Loop Combo and sets `lucky = true`. `covers: loopCombo` `asserted: full`
- **[LMP-BON-02]** *Request Bonus Multiplier (1X–5X)* — Each completed regular request raises `bonusX` by +1X up to 5X (reaching 3X+ triggers `bonus3x`). `covers: requests` `asserted: full`
- **[LMP-NEG-01]** *Tilt Wipes Bonus & Flippers* — Tilting disables flippers and cancels the end-of-ball bonus. `covers: tilt` `asserted: full`
