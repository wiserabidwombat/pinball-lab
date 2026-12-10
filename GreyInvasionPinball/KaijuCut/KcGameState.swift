// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M1 v1: the Naturalist's (Table 11) file with the "Kc" prefix.
// Kaiju Protocol: Claude Cut (Table 13): the score and the HUD's state, from the Naturalist's (T11 M1 v1). Grows
// with the rules (M7–M8).
import Foundation
import Observation

private let kcHighScoreKey = "kaijuCut.highScore"

/// Table 13 point values (placeholders until the rules milestone).
enum KcPoints {
    static let slingshot = 10
}

/// Shared between the SpriteKit scene and the SwiftUI HUD.
@MainActor
@Observable
final class KcGameState {
    var score = 0
    var ball = 1
    var ballsLeft = KcTableLayout.ballsPerGame
    var ballOnPlunger = false
    /// Short HUD message; the scene clears it.
    var banner: String?
    /// The current goal; shown dim when there's no banner.
    var status: String?
    var highScore = UserDefaults.standard.integer(forKey: kcHighScoreKey)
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
        ballsLeft = KcTableLayout.ballsPerGame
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
        UserDefaults.standard.set(score, forKey: kcHighScoreKey)
    }
}
