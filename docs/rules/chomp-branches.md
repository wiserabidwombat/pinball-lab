# CHOMP! — rule branch coverage (Rules Lab)

Each rule in [chomp.md](chomp.md) has a main-path script. This file lists the **branches** inside each rule and the
script that runs each one (`tools/lab_health.py chomp --only rules` runs them all). ✅ = a script runs it on real
balls; ⚙︎ = a script runs it with debug state set up first (the rule's logic, not the shots that get there);
⬜ = not covered yet.

## Skill shots (CH-SKL)
- ✅ L1 bumper, L2 mini lane, L3 flashing target — `skillShots`
- ⬜ L1 refused after a high bounce off the pin · ⬜ the lit levels end on another switch · ⬜ the +5 s save bonus

## Character combos (CH-PRG-06)
- ✅ all seven sequences, each paying 5M more than the last — `combos`
- ⚙︎ the beaches' combo bonus (+250K per unique combo) — `combos` (state check)
- ✅ a step too late (> 5 s) breaks the combo — `combos`
- ✅ no combos in a multiball — `combosMultiball`

## Tourists, beaches, Mayor Meltdown (CH-MOD)
- ✅ tower hit → tourist, rescue, 3 rescued → Mayor Meltdown, shot → BEACH CLOSED — `meltdown`
- ✅ a Mayor Meltdown running out — `meltdown`
- ✅ 8 saved → EXTRA BALL — `meltdown`
- ⚙︎ the 5th closure resets the beaches and clears the boosts — `beachReset`
- ⬜ a beach filling during another's hurry-up waits, then starts its own

## Rival sharks (CH-MB / CH-MOD-05)
- ✅ Mako-Moto: light, pick, tasks, reel, boat hits with regain, hook, capture, celebration — `hunt`
- ✅ Thrash's tasks; got away (drained to one ball); hunted again with half the tasks — `huntThrash`
- ✅ Hank Hammerhead's tasks — `huntHank` · ✅ Tiger's tasks — `huntTiger`
- ✅ advance bounty (bucket, mini lane) — `advance` · ✅ Kevin: The Contract — `contract`
- ⬜ first-try rewards (Beach Junk / Smack) · ⬜ revisit bounty value (one less)

## Shark rewards
- ✅ Thrash: one more try on a slipped knot — `rewards` · ⚙︎ Thrash: 2x while flip-locked in a multiball — `rewardsThrash`
- ✅ Tiger: five shots relight flip-lock — `rewards`
- ⚙︎ Hank: the left flipper picks the Fish Phone award; boosts kept through the reset — `rewardsHank`

## Still to cover (next rounds)
- Cameos: each of the five, their phases, jackpot, backup on a miss and on a lost ball, time-out, boosts 1–3
- Kevin Multiball: reds, jackpot, 2X / 3X, five jackpots, add-a-ball; KMB 2 relight and boat super; KMB 3 hurry-up,
  time-out, fin supers; the ready-barrel flamingo; flip-lock let go early
- Tourist Taxi: jackpots 1X–3X, the shark eating, the bank spotting it, all 15 → boat → fin supers, add-a-ball
- Missing Sunscreen: fin jackpots, shark phase, five shark jackpots, add-a-ball from the orange arrows
- The Taxi / Search choice alternating on the 2nd / 3rd waves · victory combos chaining
- Say Cheese, Kevin!: a failed phase and the relight · Super Celebration: Search perk, massive super
- Beach Junk: keep instead of sell; each piece's effect · Fish Phone: the other awards, cancel, bumper change,
  all five → Super Cast · Night Search jackpots 4 / 8 and its super
- Biscuit: a missed stick, the award order · Smack: harpoon relight at 4x · Shack: each free award
- Quickshot: misses, 3 → extra ball · Feeding Frenzy: later sets, all three → flash again · Festival: the 25-firework
  super, repeat-shot deactivation · Video: the award and the extra ball · Inner tube: first-save grace, the window
  shrinking · Knots 3–4 timers
