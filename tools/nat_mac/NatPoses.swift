// States of the table worth a picture (How to Play uses them too: tools/nat_howto.py).
import SpriteKit
@MainActor enum NatPoses {
    static func set(_ name: String, _ s: NatTableScene, _ g: NatGame, _ st: GameSettings, _ step: () -> Void) {
        UserDefaults.standard.set(name.contains("night") ? "1" : "0", forKey: "natNight")
        st.cameraMode = name.contains("fly") ? .flying : .topDown
        s.isAttractMode = false
        s.newGame()
        if name == "menu" || name == "menu-night" { s.isAttractMode = true; for _ in 0..<150 { step() }; return }
        if name.hasPrefix("plunge") { for _ in 0..<60 { step() }; return }
        s.labStart()
        switch name.split(separator: "-")[0] {
        case "bait": g.labSet(bait: [.sky: 1, .cave: 2, .grove: 1], letters: [false, true, false, true], points: 128_400); s.labBall(at: CGPoint(x: 226, y: 235))
        case "chase": g.labSet(quarry: "vaneCrane", bait: [.grove: 1, .pond: 2], points: 214_300); s.labCreature("vaneCrane", at: CGPoint(x: 440, y: 650), quarry: true, hits: 2); s.labBall(at: CGPoint(x: 290, y: 300), velocity: CGVector(dx: 120, dy: 420))
        case "net": g.labSet(quarry: "compassHare", stunned: true, bait: [.sky: 1, .pond: 2], points: 229_300); s.labCreature("compassHare", at: CGPoint(x: 466, y: 660), quarry: true, stunned: true); s.labBall(at: CGPoint(x: 226, y: 235))
        case "pond": g.labSet(quarry: "rippleOtter", bait: [.sky: 1, .cave: 2], points: 341_050); s.labCreature("rippleOtter", at: CGPoint(x: 190, y: 1165), quarry: true, hits: 2); s.labBall(at: CGPoint(x: 300, y: 1090), onDeck: true)
        case "expedition": g.labSet(mode: .expedition(.grove), balls: 2, points: 812_000)
            for (i, c) in ["hoardSquirrel", "drumBee", "mapMoth"].enumerated() { s.labCreature(c, at: CGPoint(x: [180, 305, 440][i], y: [690, 640, 700][i]), quarry: false) }
            s.labBall(at: CGPoint(x: 340, y: 520), velocity: CGVector(dx: 300, dy: 900)); s.labBall(at: CGPoint(x: 226, y: 235))
        case "migration": g.labSet(mode: .migration, balls: 3, points: 2_410_000)
            for (i, c) in ["stagOfHours", "lanternFrog", "geodeBear", "vaneCrane", "mossbackTurtle", "fogOwl"].enumerated() { s.labCreature(c, at: CGPoint(x: 80 + 90 * i, y: [650, 720, 660, 735, 640, 720][i]), quarry: false) }
            s.labBall(at: CGPoint(x: 340, y: 520), velocity: CGVector(dx: 300, dy: 900)); s.labBall(at: CGPoint(x: 226, y: 235)); s.labBall(at: CGPoint(x: 430, y: 330), velocity: CGVector(dx: -100, dy: 500))
        case "super": g.labSet(mode: .expedition(.cave), balls: 2, superLit: true, points: 1_120_000); s.labBall(at: CGPoint(x: 226, y: 235))
        case "legend": g.labSet(mode: .expedition(.grove), quarry: "stagOfHours", stunned: true, balls: 2, points: 1_120_000); s.labCreature("stagOfHours", at: CGPoint(x: 300, y: 660), quarry: true, stunned: true); s.labBall(at: CGPoint(x: 226, y: 235))
        case "lanes": g.labSet(points: 188_000, times: 3); for i in [0, 1, 3] { g.labSet(letters: [i <= 3, true, false, true]) }; s.labBall(at: CGPoint(x: 496, y: 470))
        case "saves": g.labSet(points: 88_000, save: 9); s.labBall(at: CGPoint(x: 47, y: 330))
        case "clear": break
        case "cave": s.labBall(at: CGPoint(x: 180, y: 700), velocity: CGVector(dx: 0, dy: 1500))
        case "ready": g.labSet(ready: true, points: 402_000); s.labBall(at: CGPoint(x: 226, y: 235))
        case "survey": g.labSet(survey: true, points: 1_402_000); s.labBall(at: CGPoint(x: 226, y: 235))
        case let n where n.hasPrefix("station"): s.look.setStation(Int(n.dropFirst(7))!, animated: false); g.labSet(points: 50_000)
        default: break
        }
        let wait = name.hasPrefix("cave") ? 12 + 60 * (Int(name.split(separator: "-").last ?? "") ?? 0) : ["saves", "lanes"].contains(name) ? 4 : 45      // cave-3: 1.5 s after the shot
        for _ in 0..<wait { step() }
        if name == "saves" { g.labSet(save: 9); for _ in 0..<6 { step() } }
    }
}
