// Pinball Lab Table 06 (Orbit: Grand Tour): score, balls and high score (milestone 1), from Table 04's game state.
// Grows with the rules in milestone 7.
import Foundation
import Observation

private let tourHighScoreKey = "grandtour.highScore"

/// Table 06 point values (placeholders until the rules milestone).
enum TourPoints {
    static let slingshot = 10
    static let laneLit = 500
    static let laneRepeat = 50
    static let lanesComplete = 5_000
    static let rocketPost = 1_000
    // Milestone 2 (placeholder scoring until the rules milestone)
    static let countdownDrop = 500
    static let countdownComplete = 5_000
    static let missionControl = 10_000
    static let sampleDrop = 750
    static let samplesComplete = 3_000
    static let rover = 2_000
    static let roverHome = 15_000
    static let rocketLetter = 250
    static let rocketRepeat = 50
    static let rocketComplete = 10_000
    // Milestone 3 (placeholder)
    static let orbit = 5_000
    static let spin = 20
    static let starLit = 500
    static let starRepeat = 50
    static let starComplete = 5_000
    static let skillShot = 10_000         // T6 M11 r9: the plunge into the ringed S-T-A-R lane
    static let bumper = 100
    static let moon = 7_500
    static let saturn = 7_500
    // M8 v1: the tour (first guesses; tuned in the balance round)
    static let modeShot = 25_000          // M8 v8: was 10,000
    static let modeComplete = 250_000     // × the tour number (M8 v8: was 100,000)
    static let jackpot = 150_000          // M8 v4: Moonshot's first jackpot, +jackpotStep each after
    static let jackpotStep = 50_000
    static let sunJackpot = 250_000       // M8 v6: Sun Slingshot's floor jackpots, × the tour number
    static let superJackpot = 1_000_000   // × the tour number
    static let plutoAward = 2_500_000     // M8 v9: the hidden stop, once (not × the tour)
    // M8 v7: combos, the end-of-ball bonus
    static let combo = 10_000             // M8 v8c: a 2-way combo; +10k a link (10k, 20k, 30k) …
    static let comboMax = 50_000          // … then 50k for every link after
    static let bonusPlanet = 25_000       // each planet visited this game
    static let bonusShot = 1_000          // each ramp / orbit made this ball
}

/// Shared between the SpriteKit scene and the SwiftUI HUD.
@MainActor
@Observable
final class TourGameState {
    static let ballsPerGame = TourTableLayout.ballsPerGame
    static let maxMultiplier = 6

    var score = 0
    var ballsLeft = ballsPerGame
    /// A robot (Play Lab) game: never recorded as the high score.
    var isRobot = false
    var ballOnPlunger = false
    var multiplier = 1
    /// Short HUD message; the scene clears it.
    var banner: String?
    /// The end-of-ball bonus count while it runs (shown in the LED strip instead of the banner).
    var bonusText: String?
    /// The mission and goal (from the rules milestone); shown dim when there's no banner.
    var status: String?
    var highScore = UserDefaults.standard.integer(forKey: tourHighScoreKey)
    var isNewHighScore = false

    var isGameOver: Bool { ballsLeft == 0 }

    /// M8 v8 (balance round): where the points came from, by the scoring function's name (the Play Lab reports it).
    var bySource: [String: Int] = [:]

    /// T6 M11 r8: a tilted ball scores nothing until the next ball (the scene sets and clears it).
    var tilted = false

    func add(_ points: Int, from source: String = #function) {
        guard !tilted else { return }
        score += points * multiplier
        bySource[source, default: 0] += points * multiplier
    }

    /// M8 v7: points already multiplied (the end-of-ball bonus).
    func addRaw(_ points: Int, from source: String = #function) {
        score += points
        bySource[source, default: 0] += points
    }

    /// Returns true if the multiplier went up (false when it's already at the max).
    @discardableResult
    func raiseMultiplier() -> Bool {
        guard multiplier < Self.maxMultiplier else { return false }
        multiplier += 1
        return true
    }

    /// A drain a save rescued: no ball lost, multiplier kept.
    func ballSaved() {
        ballOnPlunger = false
    }

    func ballDrained() {
        ballOnPlunger = false
        multiplier = 1
        ballsLeft = max(0, ballsLeft - 1)
        if isGameOver { recordHighScore() }
    }

    func reset() {
        score = 0
        bySource = [:]
        ballsLeft = Self.ballsPerGame
        ballOnPlunger = false
        multiplier = 1
        tilted = false
        banner = nil
        bonusText = nil
        status = nil
        isNewHighScore = false
    }

    private func recordHighScore() {
        guard !isRobot, score > highScore else { return }
        highScore = score
        isNewHighScore = true
        UserDefaults.standard.set(score, forKey: tourHighScoreKey)
    }
}
