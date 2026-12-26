// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 T1 v1: the balance knobs in one place, so the Play Lab can
// sweep them without a rebuild: `-override "Kc.railgunDamage=2,Kc.railgunEvery=3"` (Debug; Release always uses these
// defaults). Every value is read when it's used.
//
// T1 v2 (the lab's replay at T1 v1, beginner / intermediate / expert): Omega 0 / 7 / 5%, one Kaiju beaten
// 2 / 38 / 57%, median ball time 28 / 68 / 139 s: experts stalled on the last HP (about 1.4 channel hits a game).
//
// Why (the lab's 60-game runs at T13 H1 v2): 60% of intermediates reached Omega Protocol against the brief's 5–15%
// (Table 12: 17%), and the railgun made about 17 of the 21 jaw hits in an intermediate game. Median ball times were
// 34 / 119 / 210 s (beginner / intermediate / expert) against Table 12's 35 / 57 / 103 s.
import CoreGraphics
import Foundation

enum KcTuning {
    /// HP a railgun shot takes from a Kaiju (was 2: the Railgun Crit).
    static var railgunDamage: Int { max(0, Int(LabOverrides.cg("Kc.railgunDamage", 1))) }
    /// Every n-th subway ramp loads the railgun (was 3).
    static var railgunEvery: Int { max(1, Int(LabOverrides.cg("Kc.railgunEvery", 4))) }
    /// The subway ramps counted toward the railgun start again when a Kaiju surfaces (was: they carried over).
    static var railgunResetOnSurface: Bool { LabOverrides.on("Kc.railgunReset", true) }
    /// The railgun may take a Kaiju's last HP (was: yes). Now the last HP must come through a channel.
    static var railgunCanKill: Bool { LabOverrides.on("Kc.railgunKills", false) }
    /// T13 T1 v2: …except a railgun the subway portal loaded (an aimed shot up the centre channel): it may finish a
    /// Kaiju, and says so when it loads ("RAILGUN ARMED · FINISHER"). Only read while `railgunCanKill` is off.
    static var railgunKillsFromPortal: Bool { LabOverrides.on("Kc.railgunKillsFromPortal", true) }
    /// T13 T1 v2: on the first Kaiju of the first Protocol (Tidebreaker), any railgun shot may land the last hit (a
    /// little back for beginners). Picked over "Tidebreaker 3 HP, first tide skipped" because it changes one rule and
    /// leaves the fight itself as the rulesheet has it.
    static var firstKaijuEasyFinish: Bool { LabOverrides.on("Kc.firstKaijuEasyFinish", true) }
    /// Seconds of ball save after a ball leaves the plunger (was 14).
    static var ballSaveSeconds: TimeInterval { TimeInterval(LabOverrides.cg("Kc.ballSave", 10)) }
    /// Completed Power Grids needed to relight the kickback after it fires (was 1).
    static var kickbackGrids: Int { max(1, Int(LabOverrides.cg("Kc.kickbackGrids", 2))) }
}
