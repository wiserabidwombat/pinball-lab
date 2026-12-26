// Pinball Lab: Table 13's (Kaiju Protocol: Claude Cut) Shot Lab and Play Lab host (debug builds). The table's own files hold
// only the hooks: `KcTableScene.lab`, and calls to `speed`, `update`, `event`, `banner` and `startIfLaunched`.
//
// Shots carry the names of the table's rules events (KcEvent.labName), and three that only the labs use, because the way
// to the jaw depends on which towers have fallen: "jawL" / "jawC" / "jawR" (a floor ball that reached the jaw up that
// tower's channel; the railgun's hits are "jawRailgun") and "portal" (a ball up tower C's channel that dropped into the
// subway and loaded the railgun). `-shotlab-scenario towersdown` sweeps the flippers with all three towers fallen.
#if DEBUG
import SpriteKit

@MainActor
final class KcLab {
    static let table = "KaijuCut"

    private unowned let scene: KcTableScene
    private(set) var shotLab: ShotLab?
    private(set) var playLab: PlayLab?
    fileprivate var starting = false
    fileprivate var lit: Set<String> = []
    private var nextGameAt: TimeInterval?
    private var left = false, right = false
    private var watchSpots: [ObjectIdentifier: (CGPoint, TimeInterval)] = [:]
    private var channel = 1, channelAt: TimeInterval = -10     // the tower channel a ball last went up
    private var railgunFiredAt: TimeInterval = -10, subwayRampAt: TimeInterval = -10
    private var fighting: KcRules.Boss?
    private let highScore: Int

    private init(_ scene: KcTableScene) {
        self.scene = scene
        highScore = scene.game.highScore
    }

    /// `-playlab kaijucut` / `-shotlab kaijucut` (not with `-kcRules`, `-kcPose` or `-kcAutoPlay`, which drive the table themselves).
    static func startIfLaunched(_ scene: KcTableScene, open: @escaping () -> Void) {
        guard PlayLab.launchTable == "kaijucut" || ShotLab.launchTable == "kaijucut",
              !ProcessInfo.processInfo.arguments.contains(where: ["-kcRules", "-kcPose", "-kcAutoPlay"].contains) else { return }
        Task { @MainActor in
            while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(500))
            open()
            scene.isAttractMode = false
            let lab = KcLab(scene)
            scene.lab = lab
            if PlayLab.launchTable != nil {
                let play = PlayLab(host: scene)
                lab.playLab = play
                play.beginGame(now: scene.gameTime)
            } else {
                scene.shotLabResetTable()
                lab.shotLab = ShotLab(host: scene)
            }
        }
    }

    // MARK: What the scene calls

    /// Table time per second of frame time (1 in fast and headless runs).
    var speed: Double { shotLab?.physicsSpeed ?? playLab.map { Double($0.physicsSpeed) } ?? 1 }

    /// Each frame, before the drains. False: the scene leaves drains and new balls alone (the Shot Lab's ball is its own).
    func update(now: TimeInterval) -> Bool {
        scene.physicsWorld.speed = CGFloat(speed)
        for b in scene.balls where b.isOnFloor && b.position.y > 925 && b.position.y < 975 {
            channel = b.position.x < 249 ? 0 : b.position.x < 319 ? 1 : 2
            channelAt = now
        }
        if let lab = shotLab {
            if !lab.update(now: now) {
                _ = lab.save(now: now)
                shotLab = nil
                ShotLab.quitIfLaunchedForLab()
            }
            return false
        }
        guard let lab = playLab else { return true }
        if let boss = scene.rules.boss, boss != fighting { lab.objective("fight\(boss.rawValue + 1)", now: now) }
        fighting = scene.rules.boss
        if !scene.game.isGameOver, nextGameAt == nil { play(lab, now) } else { left = false; right = false }
        // Set every frame: the scene's own updateFlippers() only knows the fingers and the gamepad.
        scene.leftFlipper.isPressed = left && !scene.nudge.tilted
        scene.rightFlipper.isPressed = right && !scene.nudge.tilted
        nextGame(lab, now)
        return true
    }

    /// A line of the rules' log: "event:<name>" for a shot or switch, else something that happened ("BOSS DEFEATED …").
    func event(_ text: String) {
        let now = scene.gameTime
        guard text.hasPrefix("event:") else { happened(text, now); return }
        let name = String(text.dropFirst(6))
        shot(name, now)
        switch name {
        case "jaw":
            shot(now - railgunFiredAt < 0.6 ? "jawRailgun" : "jaw" + ["L", "C", "R"][channel], now)
        case "railgunFired":
            railgunFiredAt = now
            playLab?.objective("railgunFire", now: now)
        case "subwayRamp":
            subwayRampAt = now
        case "railgunLoaded":
            if channel == 1, now - channelAt < 2.5, now - subwayRampAt > 2.5 { shot("portal", now) }
        case "towerFallL", "towerFallC", "towerFallR": playLab?.objective("towerCollapse", now: now)
        case "gridComplete": playLab?.objective("hexShieldUp", now: now)
        case "hexSave": playLab?.objective("hexSave", now: now)
        default: break
        }
    }

    func banner(_ text: String) {
        playLab?.banner(text)
        let now = scene.gameTime
        if text.hasPrefix("JACKPOT") || text.hasPrefix("MECHA JACKPOT") || text.hasPrefix("OMEGA JACKPOT") {
            playLab?.objective("jackpot", now: now)
        } else if text == "TILT" {
            playLab?.objective("tilt", now: now)
        }
    }

    private func shot(_ name: String, _ now: TimeInterval) {
        shotLab?.event(name, at: now)
        playLab?.shot(name, now: now)
    }

    private func happened(_ text: String, _ now: TimeInterval) {
        let names: [(String, String)] = [
            ("BOSS DEFEATED TIDEBREAKER", "kaiju1"), ("BOSS DEFEATED VOLTJAW", "kaiju2"), ("BOSS DEFEATED APEX REX", "kaiju3"),
            ("MULTIBALL START EVACUATION", "evacuationMB"), ("MULTIBALL START MECHA", "mechaMB"),
            ("MULTIBALL START OMEGA", "omegaProtocol"), ("OMEGA CORE READY", "omegaCore"), ("CITY SAVED", "citySaved"),
            ("SKILL SHOT", "skillShot"), ("SUPER JACKPOT", "superJackpot"), ("DOUBLE JACKPOT", "jackpot"),
            ("EXTRA BALL", "extraBall"), ("BALL SAVED", "ballSaved"), ("KICKBACK", "kickback"), ("CITY REBUILD", "cityRebuild"),
        ]
        for (start, name) in names where text.hasPrefix(start) { playLab?.objective(name, now: now) }
    }

    // MARK: The robot

    private func play(_ lab: PlayLab, _ now: TimeInterval) {
        let goals = scene.playLabGoals ?? []
        lit = Set(goals.filter { $0.name != "grid" }.flatMap(\.shots))
        var wanted: [String] = []
        for s in goals.flatMap(\.shots) + ["subwayRamp", "mechaRamp", "towerC", "towerL", "towerR", "evacScoop", "airstrikeOrbit",
                                           "harborOrbit", "mecha0", "mecha1", "grid0", "grid1", "grid2"] where !wanted.contains(s) {
            wanted.append(s)
        }
        var view = PlayRobotView(now: now, balls: scene.balls.map { b in
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: !b.isOnFloor,
                               isHeld: !b.isOnFloor, onPlunger: scene.isOnPlunger(b), id: ObjectIdentifier(b).hashValue)
        }, wanted: wanted)
        // The flippers don't move the lit lanes here: the robot sees them only in the plunge sweep, which notes the lane.
        let lanes = KcUpperLayout.topLaneRollovers
        if lab.config.plungeSweep { view.lanes = PlayRobotView.Lanes(xs: lanes.map(\.x), y: lanes[0].y, lit: lanes.map { _ in false }) }
        view.skillPlunge = PlayLabWindows.skillPlunge(table: Self.table, lane: scene.rules.skillLane, sixty: false)
        watchdog(now, lab)
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge { scene.applyNudge(direction) }
        left = cmd.left
        right = cmd.right
        if let power = cmd.plunge, scene.isBallOnPlunger {
            scene.plungerPull = power * KcTableLayout.plungerMaxPull
            scene.releasePlunger()
        }
    }

    /// A ball off the table, or one that hasn't moved 4 pt in 5 s with nothing holding it: recorded and taken away. The last
    /// one is served again and costs nothing.
    private func watchdog(_ now: TimeInterval, _ lab: PlayLab) {
        let size = KcTableLayout.worldSize
        for ball in scene.balls {
            let id = ObjectIdentifier(ball), p = ball.position
            var kind: String?
            if !p.x.isFinite || !p.y.isFinite || p.x < -30 || p.x > size.width + 30 || p.y > size.height + 30 {
                kind = "offTable"
            } else if !ball.isOnFloor || scene.isOnPlunger(ball) || isCradled(ball) || p.y < KcLayout.drainLineY {
                watchSpots[id] = (p, now)
            } else if let spot = watchSpots[id], hypot(p.x - spot.0.x, p.y - spot.0.y) < 4 {
                if now - spot.1 > 5 { kind = "stuck" }
            } else {
                watchSpots[id] = (p, now)
            }
            guard let kind else { continue }
            lab.incident(PlayIncident(kind: kind, x: p.x.isFinite ? Double(p.x).rounded() : -1, y: p.y.isFinite ? Double(p.y).rounded() : -1,
                                      upper: !ball.isOnFloor, time: lab.elapsed(now: now).rounded()))
            watchSpots[id] = nil
            scene.removeBall(ball)
            if scene.rules.multiball != nil, scene.balls.count <= 1 { scene.rules.endMultiball() }
            if scene.balls.isEmpty, scene.nextBallAt == nil { scene.nextBallAt = now + 0.5 }
        }
    }

    private func isCradled(_ ball: KcBall) -> Bool {
        let flippers = scene.playLabFlippers
        for (i, pressed) in [left, right].enumerated() where pressed {
            if hypot(ball.position.x - flippers[i].cradle.x, ball.position.y - flippers[i].cradle.y) < 30 { return true }
        }
        return false
    }

    /// At game over (or the cap) the game is recorded; the next starts 2 s later.
    private func nextGame(_ lab: PlayLab, _ now: TimeInterval) {
        if let due = nextGameAt {
            guard now >= due else { return }
            nextGameAt = nil
            if !lab.isDone { lab.beginGame(now: now); return }
            _ = lab.save()
            playLab = nil
            lab.stop(saving: false)
            PlayLab.quitIfLaunchedForLab()
            return
        }
        let over = scene.game.isGameOver
        guard lab.current != nil, over || lab.isTimeUp(now: now) else { return }
        lab.endGame(score: scene.game.score, ballsPlayed: KcTableLayout.ballsPerGame - scene.game.ballsLeft + (over ? 0 : 1),
                    endedBy: over ? "gameOver" : "time", now: now)
        nextGameAt = now + 2
    }

    fileprivate func gameStarts() {
        left = false
        right = false
        watchSpots.removeAll()
        fighting = nil
        channelAt = -10
        railgunFiredAt = -10
        subwayRampAt = -10
    }

    /// A robot's score is no high score.
    fileprivate func restoreHighScore() {
        scene.game.highScore = highScore
        UserDefaults.standard.set(highScore, forKey: "kaijuCut.highScore")
    }
}

// MARK: - Shot Lab

extension KcTableScene: ShotLabHost {
    var shotLabTableName: String { KcLab.table }

    var shotLabMajorEvents: Set<String> {
        ["subwayRamp", "mechaRamp", "harborOrbit", "airstrikeOrbit", "evacScoop", "towerL", "towerC", "towerR",
         "jawL", "jawC", "jawR", "portal", "mecha0", "mecha1", "grid0", "grid1", "grid2"]
    }

    /// Neon's lower table (its angled feeds) and gravity: the same sweeps.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...1.00 }
    var shotLabInlaneDelays: ClosedRange<Double>? { 0.30...1.30 }

    /// The cradle is where a ball that rolls onto a raised flipper comes to rest, in the V with the guide's end.
    /// Measured from the experts' trapped balls in robot games: 3.5 pt off, and every shot from the cradle misses its window.
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let l = KcLayout.pivotLeft, r = KcLayout.pivotRight, m = KcTableLayout.mirrorSum
        let left = CGPoint(x: l.x, y: l.y + 29)
        let ix = KcLayout.inlaneReleaseLeft.x, iy = KcLayout.laneGuidePostLeft.y + 10
        return [
            ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
            ShotLab.FlipperSpec(name: "right", pivot: r, cradle: CGPoint(x: m - left.x, y: left.y),
                                starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: m - ix, inlaneTopY: iy)),
        ]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        (index == 0 ? leftFlipper : rightFlipper)?.isPressed = pressed
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = KcBall(at: point)
        addChild(ball)
        balls.append(ball)
    }

    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    /// The bare table: no ball, no kickback; towers standing, or all fallen for `towersdown`.
    func shotLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        rules.reset()
        rules.debugSetKickback(false)
        if ShotLab.launchScenario == "towersdown" { (0..<3).forEach(upper.debugTopple) }
    }

    var shotLabProbes: [ShotLab.Probe] { [ShotLab.Probe(name: "midLine", y: 600), ShotLab.Probe(name: "shotLine", y: 765)] }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        balls.first.map { ($0.position, $0.physicsBody?.velocity ?? .zero) }
    }

    /// Not in the shooter lane, the slings, the island fronts or outside the walls.
    func shotLabValidScatterDrop(_ p: CGPoint) -> Bool {
        if p.x > KcLayout.laneWallX - 16 || p.x < 36 || p.y < 140 || p.y > 1250 { return false }
        func inside(_ poly: [CGPoint]) -> Bool {
            var hit = false, j = poly.count - 1
            for i in poly.indices {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { hit.toggle() }
                j = i
            }
            return hit
        }
        return !inside(KcLayout.slingLeft) && !inside(KcLayout.slingRight) && inside(KcLayout.outerWall)
            && !inside(KcUpperTable.islandL) && !inside(KcUpperTable.islandR)
    }
}

// MARK: - Play Lab

extension KcTableScene: PlayLabHost {
    var playLabTableName: String { KcLab.table }
    var playLabBallRadius: CGFloat { KcTableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }
    var playLabLit: Set<String>? { lab?.lit }

    var playLabObjectives: [PlayObjective] {
        [("skillShot", "Plunge through the pulsing D-E-F lane"), ("towerCollapse", "Topple a tower"),
         ("fight1", "Draw out Tidebreaker (Kaiju 1)"), ("kaiju1", "Beat Tidebreaker"),
         ("fight2", "Draw out Voltjaw (Kaiju 2)"), ("kaiju2", "Beat Voltjaw"),
         ("fight3", "Draw out Apex Rex (Kaiju 3)"), ("kaiju3", "Beat Apex Rex: Omega Protocol lit"),
         ("evacuationMB", "Start Evacuation (2-ball)"), ("mechaMB", "Start Mecha Deployment (3-ball)"),
         ("omegaProtocol", "Start Omega Protocol (4-ball wizard)"), ("omegaCore", "All four Omega shots: the core is ready"),
         ("citySaved", "Finish Omega Protocol (CITY SAVED)"), ("jackpot", "Score a jackpot"), ("superJackpot", "Score a super jackpot"),
         ("railgunFire", "Load and fire the railgun"), ("hexShieldUp", "Complete the Power Grid: hex shield"),
         ("hexSave", "The hex shield saves a ball"), ("cityRebuild", "Rebuild a tower"), ("extraBall", "Collect the extra ball"),
         ("kickback", "The kickback saves a ball"), ("ballSaved", "Ball save"), ("tilt", "Tilt")]
            .map { PlayObjective(name: $0.0, text: $0.1) }
    }

    /// Flip timings: PlayLabWindows, from this table's Shot Lab. The catch settings are Neon's, whose lower table this is.
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        return specs.indices.map { i in
            let name = specs[i].name, right = i == 1
            var f = PlayRobotFlipper(name: name, pivot: specs[i].pivot, length: KcTableLayout.flipperLength,
                                     restAngle: KcTableLayout.flipperRestAngle, pointsLeft: right, cradle: specs[i].cradle,
                                     rightButton: right, upper: false,
                                     shots: PlayLabWindows.shots(table: KcLab.table, flipper: name, sixty: false),
                                     inlane: PlayLabWindows.inlane(table: KcLab.table, flipper: name, sixty: false),
                                     feedCatchSpeed: 300, cradleStillSpeed: 15, tipLead: 0.05,
                                     passDelay: PlayLabWindows.passDelay(table: KcLab.table, flipper: name, sixty: false))
            f.catchSeconds = 6
            return f
        }
    }

    /// What a player who knows the rules goes for, most important first.
    var playLabGoals: [PlayGoal]? {
        let sides = ["L", "C", "R"]
        let hp = (0..<3).map(upper.debugTowerHP)
        let standing = (0..<3).filter { hp[$0] > 0 }.sorted { hp[$0] < hp[$1] }.map { "tower" + sides[$0] }
        // The jaw: up a fallen tower's channel, or knock a tower down first.
        let open = (0..<3).filter { hp[$0] == 0 }.flatMap { $0 == 1 ? ["jawC", "portal"] : ["jaw" + sides[$0]] }
        let jaw = open.isEmpty ? standing : open
        var goals: [PlayGoal] = []
        func add(_ name: String, _ shots: [String]) { if !shots.isEmpty { goals.append(PlayGoal(name: name, shots: shots)) } }

        if let m = rules.multiball {
            if m == .omega {
                if rules.omegaCoreReady { add("omegaCore", ["subwayRamp", "mechaRamp"]); return goals }
                let names: [KcRules.OmegaShot: String] = [.harbor: "harborOrbit", .subway: "subwayRamp", .mecha: "mechaRamp",
                                                          .airstrike: "airstrikeOrbit"]
                add("omega", KcRules.OmegaShot.allCases.filter(rules.omegaShotsLit.contains).compactMap { names[$0] })
                return goals
            }
            if rules.superLit { add("super", jaw) }
            if m == .evac {
                add("evac", ["subwayRamp", "mechaRamp"])
            } else {
                let names: [KcRules.MechaShot: String] = [.harbor: "harborOrbit", .airstrike: "airstrikeOrbit", .subway: "subwayRamp"]
                add("mecha", KcRules.MechaShot.allCases.filter(rules.mechaShotsLit.contains).compactMap { names[$0] } + ["mechaRamp"])
            }
        } else {
            if rules.extraBallLit { add("extraBall", ["evacScoop"]) }
            if rules.hurryUntil != nil { add("hurry", ["subwayRamp", "mechaRamp"]) }
            if rules.omegaLit { add("omegaStart", jaw) }
            if rules.mechaLit { add("mechaStart", ["mechaRamp"]) }
        }
        if let boss = rules.boss {
            if boss == .apexRex, upper.footUp { add("foot", ["mecha0", "mecha1"]) }
            add("fight\(boss.rawValue + 1)", jaw)
            if boss == .voltjaw, !rules.surgeReady { add("surge", ["airstrikeOrbit"]) }
        } else if !rules.omegaLit {
            add("towers", standing)
        }
        if rules.multiball == nil { add("lock", [rules.lockLit ? "evacScoop" : "subwayRamp"]) }
        if !upper.hexUp { add("grid", ["grid0", "grid1", "grid2"]) }
        return goals
    }

    func playLabStartGame(variant: Int) -> String {
        lab?.gameStarts()
        newGame()
        return ""
    }

    func playLabEndGame() -> [String: Int] {
        if !game.isGameOver {
            removeAllBalls()
            nextBallAt = nil
        }
        return ["protocol": rules.protocolLevel, "kaijuBeaten": rules.defeated + 3 * (rules.protocolLevel - 1)]
    }

    func playLabStop() { lab?.restoreHighScore() }
}
#endif
