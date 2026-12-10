import SpriteKit

/// Improve mode's flip-spot bands for Kaiju Protocol: the ball-centre distance from each flipper's pivot
/// at the flip that made each shot, from Shot Lab (`shotlab-kaiju-2026-12-09T23-23-13Z-p22996.json`),
/// padded 1.5 pt each side. Because Kaiju uses the 0.5 ms sub-stepped VPX flipper model, 60 Hz and 120 Hz
/// share the same bands. The centre shot hits the Central Spire while it stands and the Kaiju Core once
/// it collapses (or when Core is targeted), so both share the centre band and the scene lights one at a time.
enum KaijuCoachBands {
    private static let core = SKColor(red: 1.00, green: 0.28, blue: 0.28, alpha: 1)
    private static let tower = SKColor(red: 1.00, green: 0.62, blue: 0.22, alpha: 1)
    private static let subway = SKColor(red: 0.18, green: 0.92, blue: 1.00, alpha: 1)
    private static let mecha = SKColor(red: 1.00, green: 0.88, blue: 0.24, alpha: 1)
    private static let harbor = SKColor(red: 0.38, green: 0.72, blue: 1.00, alpha: 1)
    private static let airstrike = SKColor(red: 0.42, green: 0.96, blue: 0.58, alpha: 1)
    private static let railgun = SKColor(red: 0.84, green: 0.46, blue: 1.00, alpha: 1)
    private static let grid = SKColor(red: 1.00, green: 0.42, blue: 0.66, alpha: 1)

    private static func band(_ shot: String, _ label: String, _ from: CGFloat, _ to: CGFloat,
                             _ color: SKColor) -> FlipCoach.Band {
        FlipCoach.Band(shot: shot, label: label, from: from - 1.5, to: to + 1.5, color: color)
    }

    /// Central Spire and the Kaiju Core behind it share the inner centre band.
    private static func center(_ from: CGFloat, _ to: CGFloat) -> [FlipCoach.Band] {
        [band("towerC", "SPIRE", from, to, tower), band("kaijuCore", "CORE", from, to, core)]
    }

    static let left120 = center(28.8, 47.6) + [
        band("towerR", "EAST", 49.1, 52.2, tower),
        band("mechaRamp", "MECHA", 55.4, 57.1, mecha),
        band("airstrikeOrbit", "AIRSTRIKE", 62.4, 66.2, airstrike),
        band("grid", "GRID", 68.1, 72.1, grid),
    ]

    static let right120 = center(28.8, 47.6) + [
        band("towerL", "WEST", 49.1, 52.2, tower),
        band("subwayRamp", "SUBWAY", 55.4, 57.1, subway),
        band("harborOrbit", "HARBOR", 60.6, 68.1, harbor),
        band("railgunLoaded", "RAILGUN", 70.1, 72.1, railgun),
    ]

    static let upper120 = [
        band("subwayRamp", "SUBWAY", 24.0, 35.0, subway),
        band("railgunLoaded", "RAILGUN", 39.0, 49.0, railgun),
    ]

    static let left60 = left120
    static let right60 = right120
    static let upper60 = upper120

    /// The colour key (CoachKey): every shot with a mark, and the flippers it's on.
    static var key: [CoachKeyEntry] {
        CoachKey.entries([("left", left120), ("right", right120), ("upper", upper120)])
    }
}
