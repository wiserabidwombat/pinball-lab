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
    /// T13 T1 v3: seconds of ball save on the game's first ball (beginners' 23 s balls). Later balls: `ballSaveSeconds`.
    static var ballSaveFirst: TimeInterval { TimeInterval(LabOverrides.cg("Kc.ballSaveFirst", 15)) }
    /// T13 T1 v3: Tidebreaker's tide skips the first hit of each fight, so that channel stays open for a second jaw hit.
    static var tideSkipFirst: Bool { LabOverrides.on("Kc.tideSkipFirst", true) }
    /// T13 T1 v3: Apex Rex's HP in Protocol 1 (T1 v3 tried 4: intermediates then reached Omega in ~30%, over the
    /// brief, so T1 v4 is 5 again; the key stays for the lab. Was 5; experts beat Kaiju 2 in 63% of games, Kaiju 3 in 30%). Picked
    /// over a stomp-time centre-channel bonus or an earlier foot drop: one number, and every route to the jaw gains.
    /// Protocol 2+ keeps 5 + the Protocol's bonus.
    static var apexHPFirst: Int { max(1, Int(LabOverrides.cg("Kc.apexHP", 5))) }   // T1 v4: back to 5 (4 overshot)
    /// T13 T1 v5: the ramp mouths' front line (KcUpperTable.mouthEntry); 0 turns it off (the T1 v4 mouths).
    static var mouthY: CGFloat { LabOverrides.cg("Kc.mouthY", 772) }
    /// T13 T1 v11: how far in front of the Evac scoop's mouth its funnel line sits (KcUpperTable.scoopFunnel); 0 = off.
    static var scoopFunnel: CGFloat { LabOverrides.cg("Kc.scoopFunnel", 20) }
    static var scoopLip: CGFloat { LabOverrides.cg("Kc.scoopLip", 10) }
    /// T13 T1 v8: Apex Rex's foot lifts by itself this long after a stomp; 0 is the old way (up until the Mecha bank).
    static var stompFootTime: TimeInterval { TimeInterval(LabOverrides.cg("Kc.stompFootTime", 8)) }
    /// T13 T1 v6: the cradle damper's speed loss per 1/120 s for a slow ball on a held flipper (KcFlipper.dampCradle);
    /// 0 turns it off. T1 v10: 0.25, on Aaron's "Yes, add it" (the cradle test: off, a fast catch rocks 8–9 s; 0.08
    /// settles in 3.4–4.1 s, 0.25 in 0.6–1.9 s). T1 v12 (Aaron: the ball "barely even moves back down the flipper"):
    /// only the speed off and into the face is lost, never the roll along it.
    static var cradleDamp: CGFloat { LabOverrides.cg("Kc.cradleDamp", 0.25) }
    /// T13 T1 v4: the kick off a standing tower's roof (was 210 sideways, 340 up).
    static var roofKickX: CGFloat { LabOverrides.cg("Kc.roofKickX", 480) }
    static var roofKickY: CGFloat { LabOverrides.cg("Kc.roofKickY", 520) }
}
