import Foundation
import Observation

// Pinball Lab Table 12 (Kaiju Protocol): live HUD and game state observed by KaijuTableView.
@MainActor
@Observable
final class KaijuGameState {
    private static let highScoreKey = "kaiju_high_score"

    var score: Int = 0
    var highScore: Int = UserDefaults.standard.integer(forKey: highScoreKey)
    var isNewHighScore: Bool = false
    var ballsLeft: Int = KaijuTableLayout.ballsPerGame
    var multiplier: Int = 1
    var playfieldMultiplier: Int = 1
    var isGameOver: Bool = false
    var ballOnPlunger: Bool = true
    var isTilted: Bool = false
    var isRobot: Bool = false

    // Live toy & mode indicators for HUD & Action button
    var railgunLoaded: Bool = false
    var hexShieldUp: Bool = false
    var kickbackLit: Bool = true
    var subwayOpen: Bool = false
    var intactTowers: Int = 3
    var kaijuHits: Int = 0
    var kaijuDefeated: Int = 0
    var extraBallLit: Bool = false

    // Active boss / multiball telemetry for Milestone 3 comic HUD
    var activeBossName: String? = nil
    var bossHP: Int = 0
    var bossMaxHP: Int = 0
    var bossTimeLeft: Int = 0
    var activeMultiballName: String? = nil

    var banner: String? = nil
    var status: String? = "DEFEND THE CITY"
    var bonusText: String? = nil

    /// Points tallied by source name for PlayLab balance reporting.
    var bySource: [String: Int] = [:]

    func resetForNewGame() {
        score = 0
        isNewHighScore = false
        ballsLeft = KaijuTableLayout.ballsPerGame
        multiplier = 1
        playfieldMultiplier = 1
        isGameOver = false
        ballOnPlunger = true
        isTilted = false
        railgunLoaded = false
        hexShieldUp = false
        kickbackLit = true
        subwayOpen = false
        intactTowers = 3
        kaijuHits = 0
        kaijuDefeated = 0
        extraBallLit = false
        activeBossName = nil
        bossHP = 0
        bossMaxHP = 0
        bossTimeLeft = 0
        activeMultiballName = nil
        banner = nil
        status = "DEFEND THE CITY"
        bonusText = nil
        bySource.removeAll()
    }

    func addScore(_ points: Int, source: String = "other") {
        guard !isTilted, points > 0 else { return }
        let total = points * max(1, playfieldMultiplier)
        score += total
        bySource[source, default: 0] += total
        if !isRobot, score > highScore {
            highScore = score
            isNewHighScore = true
            UserDefaults.standard.set(highScore, forKey: Self.highScoreKey)
        }
    }
}
