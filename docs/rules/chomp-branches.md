# CHOMP! — rule branch coverage (Rules Lab)

Each rule in [chomp.md](chomp.md) has a main-path script. This file lists the **branches** inside each rule and the
script that runs each one (`tools/lab_health.py chomp --only rules` runs them all). ✅ = a script runs it on real
balls; ⚙︎ = a script runs it with debug state set up first (the rule's logic, not every shot that gets there);
⬜ = not covered.

## Skill shots
- ✅ L1 bumper, L2 mini lane, L3 flashing target — `skillShots`
- ⚙︎ L1 refused after a high bounce off the pin · ✅ the lit levels end on another switch · ⚙︎ +5 s save bonus — `skillRefusals`

## Character combos
- ✅ all seven, each 5M more than the last · ✅ a step too late · ✅ none in a multiball — `combos`, `combosMultiball`
- ⚙︎ +250K per unique combo to the beaches — `combos`

## Kevin's Cameos (all five)
- ✅ Skinny Dip Panic: random blue / 2x shots, phase 2 roving shots (held still for the lab ⚙︎), the left loop, fin jackpot — `cameoSkinny`
- ✅ Flamingo Float Stampede to the wave ramp; ✅ fin missed → backup → BACKUP JACKPOT at the boat — `cameoFlamingo`
- ✅ Scar Comparison Night, three phases; ⚙︎ a shark tower hit cuts the value; ✅ ball lost in the fin window → backup — `cameoScars`
- ✅ Kiddie Pool Incident: a blue shot raises the reel award, reel awards, the harpoon right after a reel — `cameoPond`
- ✅ Pool Noodle Raft: ramps raise the fin, combos 2x / 4x / 3x, three fin awards — `cameoRaft`
- ✅ boosts 1 / 2 / 3 at the boat and a time-out — `cameoBoostTime` · ✅ challenges — `challenge`

## Tourists, beaches, Mayor Meltdown
- ✅ tower → tourist → rescue → meltdown → BEACH CLOSED; ✅ a full beach's last tourist goes elsewhere during a
  meltdown; ✅ a meltdown running out; ✅ 8 saved → extra ball — `meltdown`
- ⚙︎ the 5th closure resets the beaches and their boosts — `beachReset` · ✅ the choice alternates — `choiceAlternate`

## Stink Line, flamingos, Kevin Multiball
- ✅ KMB 1: reds, jackpot lit, 2X / 3X (capped), five jackpots → complete, add-a-ball, the end → level 2 — `kmb1Full`
- ⚙︎ KMB 2: jackpots lit after the switches, five chase jackpots → complete, 90 switches → boat super, its time-out — `kmb2Full`
- ✅ KMB 3: a red raises the boat hurry-up, boat jackpots, the hurry-up timing out, fin supers ×1 / ×2 — `kmb3Full`
- ✅ level 2's line (bucket start, a red arrow ⚙︎ held still), the ready barrel at the bank, the later flamingo — `kevinBarrel`
- ✅ flip-lock on / let go — `rewards`, `rewardsThrash` · ✅ inner tube — `innerTubeAndTilt`

## Tourist Taxi · Missing Sunscreen · victory · wizard · celebrations
- ✅ Taxi: the shark eating, 1X jackpots, chased off, the bank spotting it, add-a-ball, all 15 → boat → rising fin
  supers → time-out → victory combos — `taxiFull`
- ✅ Search: orange arrows (multiplier, add-a-ball), bucket / tower set light the fin, five fin jackpots, five shark
  jackpots → complete → victory — `searchFull`; ⚙︎ the shark phase timing out, drain-out → victory — `searchTimeout`
- ✅ victory jackpot and a combo chain — `victoryChain`
- ✅ the wizard in full — `wizard`; ✅ keep chumming — `chumming`; ✅ a failed phase and the relight — `wizardFail`
- ✅ Super Celebration: Rescue perk — `celebration`; Search perk — `celebrationPerks`; massive super — `celebrationMassive`

## Rival sharks and rewards
- ✅ Mako-Moto start to capture + celebration; ✅ first-try reward (Beach Junk) — `hunt`
- ✅ Thrash's tasks; got away; again with half the tasks; captured on the revisit with no first-try reward and the
  revisit's bounty (× captured, one less than a first try: 10M with Hank caught ⚙︎ first) — `huntThrash`
- ✅ Hank's tasks — `huntHank` · ✅ Tiger's tasks — `huntTiger` · ✅ advance bounty — `advance` · ✅ the contract — `contract`
- ⚙︎ Hank's left-flipper pick and kept boosts — `rewardsHank` · ⚙︎ Thrash's 2x while locked — `rewardsThrash` · ✅ Thrash's retry, Tiger's relight — `rewards`

## Beach Junk, Fish Phone, the rest
- ✅ each piece: Binoculars (2 tourists), Snorkel (save), Fitness Tracker (2x line), Dog Crate (fin arms a save),
  Pool Noodle (one more ball) — `junkPieces`; Lawn Darts (2x tasks) — `junkDarts`; sell — `junk`; ⚙︎ keep — `junkKeep`
  (pieces named before each collect ⚙︎: the lab's held flippers cycle them)
- ✅ Fish Phone: qualify, bumper changes the award, mini lane arms, another switch cancels, Super Buoys (and two
  sling hits in a row → 2X), Cast 'n'
  Catch count-up collect; ⚙︎ all five → Super Cast; ✅ Night Search jackpots 4 (Beach Junk) and 8 (super) and the
  boat super — `fishAwards`; Super Inner Tube — `fishphone`
- ✅ the shack's every award (awards picked ⚙︎) — `shackAwards` · ✅ Biscuit — `biscuit`
- ✅ smack relit by the harpoon lane at 4x (base set ⚙︎) — `smackRelight` · ✅ quickshots and a miss — `quickshot`, `quickMiss`
- ✅ Feeding Frenzy: all three → flash again at 1x, the next frenzy needs 5 sets — `frenzyMore`
- ✅ festival: worn out, a beach closing, the super reopening it — `festivalMore`
- ⚙︎ video: the award and the extra ball (score set) — `videoAward`
- ✅ inner tube: first-save grace, a later too-deep ball not saved, the trigger save; ⚙︎ the window shrinking — `tubeSaves`
- ✅ knots 1–2 and a slip — `knots`

## Not covered
- Nothing on the list. (⚙︎ branches prove the rule with debug setup, not every shot that leads there.)

## Bugs found by these scripts
- The Shot Lab and the Rules Lab both stalled on choice cards (shark, Taxi / Search) — they now take the first option.
- Salty's Shack's Beach Junk award was collected by the same right-ramp shot that gave it — now it waits for the next.
