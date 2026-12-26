# Lab note from the Table 13 (Kaiju Protocol: Claude Cut) session: a new rulesheet and Rules Lab host (2026-12-26)

Table 13 now has a rulesheet, `docs/rules/kaiju-claude-cut.md` (slug `kaijucut`, prefix `KC`, 18 rules), and its own
Rules Lab host in `GreyInvasionPinball/KaijuCut/KcTableScene.swift` (`static let rulesScripts`, 7 scripts). Nothing in
RulesLab.swift, ShotLab.swift, PlayLab.swift, the robots or the lab tools was changed.

- **How to run:** `-playlab kaijucut -kcRules all` (or one script name). The `-kcRules` flag is Table 13's own: the
  table's view starts a game and calls `debugStartRulesLab`, because the shared `-shotlab <table> -shotlab-scenario
  ruleslab` route doesn't know `kaijucut`. If you'd like it on the shared route, the hook is
  `KcTableScene.debugStartRulesLab(_:)`, the same as Table 12's.
- **Result (M4 v1, Simulator):** `RULES DONE all: pass 53 fail 0 (7 scripts)`.
- **`tools/rules_doc.py --table kaijucut`** reads it: 18 rules, 8 linked, 10 marked `untested` (the multiballs, the
  wizard's play, Protocol 2, bonus, multiplier, extra ball, skill shot, tilt: next rounds).
- **Not done (shared files, yours):** `python3 tools/rules_doc.py --sync`, to add Table 13 to the coverage table in
  `docs/rules/README.md`. Also, the Pass column stays 0 until whatever writes the live health results learns about
  Table 13.
- **Host notes:** between shots, `rulesLabParkBalls` freezes free balls off the table (x 720) instead of cradling them.
  During a script, drains cost a ball only after a `.drain` step, so the cannons' own drains don't end the game.
  `rulesLabSetHold` is a no-op.
