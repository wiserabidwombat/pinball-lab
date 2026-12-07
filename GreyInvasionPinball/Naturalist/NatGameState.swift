// Pinball Lab Table 11 (The Naturalist): the score and the HUD's state, from Quest & Flipper's (T9 M1 v1) with balls
// instead of HP. Grows with the rules (bait, creatures, the field journal) in a later milestone.
import Foundation
import Observation

private let natHighScoreKey = "naturalist.highScore"

/// Table 11 point values (placeholders until the rules milestone).
enum NatPoints {
    static let slingshot = 10
    static let bumper = 100
    static let scoop = 2000
    static let laneShot = 1500
    static let orbit = 3000
    static let ramp = 3000
    static let spin = 100
}

/// Shared between the SpriteKit scene and the SwiftUI HUD.
@MainActor
@Observable
final class NatGameState {
    var score = 0
    var ball = 1
    var ballsLeft = NatTableLayout.ballsPerGame
    var ballOnPlunger = false
    /// Short HUD message; the scene clears it.
    var banner: String?
    /// The current goal; shown dim when there's no banner.
    var status: String?
    var highScore = UserDefaults.standard.integer(forKey: natHighScoreKey)
    var isNewHighScore = false
    var isGameOver = false

    func add(_ points: Int) {
        score += points
    }

    /// The last ball in play drained: the next ball, or game over.
    func ballDrained() {
        ballOnPlunger = false
        ballsLeft -= 1
        if ballsLeft <= 0 {
            isGameOver = true
            recordHighScore()
        } else {
            ball += 1
        }
    }

    func reset() {
        score = 0
        ball = 1
        ballsLeft = NatTableLayout.ballsPerGame
        ballOnPlunger = false
        banner = nil
        status = nil
        isNewHighScore = false
        isGameOver = false
    }

    private func recordHighScore() {
        guard score > highScore else { return }
        highScore = score
        isNewHighScore = true
        UserDefaults.standard.set(score, forKey: natHighScoreKey)
    }
}
