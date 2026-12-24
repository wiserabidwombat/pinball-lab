// Pinball Lab Table 10 (9 to Alive): the table's screen, copied from Neon Labyrinth's NlTableView (T10 M1 v1) with the
// "Nta" prefix. It runs Neon's shared cell engine (NlTableScene, NlGameState) with 9 to Alive's own column (NtaColumn).
// Neon's notes, kept:
// M1: menu, LED score strip, pause and game over cards, "‹ Tables"; v2: the lab launch hooks. A cell is one screen, so there's no camera
// button (always Top-Down) and no plunger (balls come in from below). How to Play and the labs come later.
import SwiftUI
import SpriteKit
import Foundation

struct NtaTableView: View {
    private enum Screen { case menu, playing }

    @State private var game: NlGameState
    @State private var settings: GameSettings
    @State private var scene: NlTableScene
    /// T10 M3 v1: the horde (its rules live in NtaHorde; the meter below reads it).
    @State private var horde: NtaHorde
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    /// T10 H1: How to Play (menu and pause card; NtaHowToPlay.swift).
    @State private var showHowTo = false
    /// T10 H1 (DEBUG): a How to Play capture hides the HUD.
    @State private var cleanShot = false
    @Environment(\.scenePhase) private var scenePhase

    /// Zombie green, the table's accent.
    static let accent = Color(red: 0.65, green: 0.79, blue: 0.34)
    private let onExit: () -> Void

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        let game = NlGameState(highScoreKey: "alive.highScore")   // T10 M1 v2: its own high score, not Neon's
        let settings = GameSettings()
        let horde = NtaHorde(floorCount: NtaColumn.floorCount)
        let scene = NlTableScene(game: game, settings: settings, column: NtaColumn.test(horde: horde))
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
        _horde = State(initialValue: horde)
    }

    var body: some View {
        ZStack {
            TableSKView(scene: scene, preferredFramesPerSecond: DisplayRate.max)   // 120 or the screen's 60; SKRenderer on devices (iPad pacing)
                .ignoresSafeArea()

            if screen == .playing && !cleanShot {
                playingOverlay
            }

            switch screen {
            case .menu:
                menuOverlay
            case .playing where isPaused:
                pauseOverlay
            case .playing where game.isGameOver:
                gameOverOverlay
            default:
                EmptyView()
            }

            if showHowTo {                                  // T10 H1
                NtaHowToPlayView { showHowTo = false }
            }
        }
        .background(Color.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onChange(of: settings.cameraMode) { _, _ in
            scene.refreshCamera()
        }
        .onAppear {
            // Game controller: A = Play / Resume / Play Again, Menu = pause (flippers and plunger: the scene)
            LabGamepad.shared.claim("alive", onA: { gamepadA() }, onMenu: { gamepadMenu() })
            #if DEBUG
            // `-playlab alive` (tools/playlab_run.sh alive) starts the Play Lab at once; `-shotlab alive`
            // (tools/shotlab_run.sh alive) the Shot Lab. The app quits when the run is done.
            if let goal = NtaRules.poseGoal, let pose = NtaRules.poses[goal] {   // T10 H1: tools/nta_pose_shots.sh
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    startGame()
                    try? await Task.sleep(for: .milliseconds(1500))
                    guard let box = NtaRules.poseBox else { print("NTAPOSE no column"); return }
                    guard let i = box.rooms.firstIndex(where: { NtaRules.name($0) == pose.floor }) else { return }
                    NtaRules.act("go:\(pose.floor)", box, scene)  // a real arrival, so the room knows the ball is there
                    try? await Task.sleep(for: .milliseconds(1200))
                    cleanShot = true
                    scene.debugPose(floor: i)                      // (it pauses the scene 0.6 s later)
                    let known = pose.acts.filter { (box.rooms[i] as? NtaRulesRoom)?.rulesAct($0) == true }
                    print("NTAPOSE \(goal) floor \(i) acts \(known.count)/\(pose.acts.count)")
                    if let cell = (box.rooms[i] as? NtaRulesRoom)?.rulesCell {   // target centres, for the picture script
                        for t in cell.targets {
                            let b = t.face.path?.boundingBox ?? .zero
                            let c = cell.convert(CGPoint(x: b.midX, y: b.midY), from: t.face)
                            print("NTATARGET \(t.name) \(Int(c.x)) \(Int(c.y))")
                        }
                        // T10 F1 (full art): every shape on the floor, in cell points, for tools/nta_art_render.py.
                        cell.enumerateChildNodes(withName: "//*") { node, _ in
                            guard let sh = node as? SKShapeNode, let path = sh.path, !sh.isHidden else { return }
                            var pts: [String] = []
                            path.applyWithBlock { e in
                                let el = e.pointee
                                let n = [CGPathElementType.moveToPoint: 1, .addLineToPoint: 1, .addQuadCurveToPoint: 2,
                                         .addCurveToPoint: 3][el.type] ?? 0
                                if el.type == .moveToPoint { pts.append("M") }
                                for k in 0..<n {
                                    let q = cell.convert(el.points[k], from: sh)
                                    pts.append("\(Int(q.x.rounded())),\(Int(q.y.rounded()))")
                                }
                                if el.type == .closeSubpath { pts.append("Z") }
                            }
                            func rgba(_ c: SKColor) -> String {
                                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                                c.getRed(&r, green: &g, blue: &b, alpha: &a)
                                return "\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255)),\(Int(a * 255))"
                            }
                            print("NTASHAPE \(node.name ?? "-") z \(sh.zPosition) lw \(sh.lineWidth) s \(rgba(sh.strokeColor)) f \(rgba(sh.fillColor)) p \(pts.joined(separator: " "))")
                        }
                    }
                }
            } else if PlayLab.launchTable == "alive" || (PlayLab.launchTable == nil && ShotLab.launchTable == "alive") {
                let shot = PlayLab.launchTable == nil
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    if shot && NtaRules.isLaunched {          // T10 B1: the Rules Lab (tools/shotlab_run.sh alive ruleslab)
                        startGame()
                        scene.debugStartRulesLab(UserDefaults.standard.string(forKey: "ruleslab-script") ?? "lobbyLocked")
                        return
                    }
                    screen = .playing
                    setPaused(false)
                    if shot { scene.debugStartShotLab() } else { scene.debugStartPlayLab() }
                }
            }
            #endif
        }
        .onDisappear { LabGamepad.shared.release("alive") }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, screen == .playing, !game.isGameOver {
                setPaused(true)
            }
        }
    }

    // MARK: - Actions

    private func startGame() {
        scene.newGame()
        screen = .playing
        setPaused(false)
    }

    private func goToMenu() {
        screen = .menu
        isPaused = false
        scene.isGamePaused = false
        scene.isAttractMode = true
    }

    private func gamepadA() {
        guard !showHowTo else { showHowTo = false; return }   // T10 H1: A closes How to Play
        switch screen {
        case .menu:
            startGame()
        case .playing:
            if isPaused { setPaused(false) } else if game.isGameOver { startGame() }
        }
    }

    private func gamepadMenu() {
        guard !showHowTo, screen == .playing, !game.isGameOver else { return }
        setPaused(!isPaused)
    }

    private func setPaused(_ paused: Bool) {
        isPaused = paused
        scene.isGamePaused = paused
    }

    // MARK: - HUD

    private var playingOverlay: some View {
        VStack {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    setPaused(true)
                } label: {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .foregroundStyle(.white)
                .accessibilityLabel("Pause")
                .disabled(game.isGameOver)

                ledStrip.allowsHitTesting(false)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            Spacer()

        }
    }

    /// Balls left and the score on a dark LED panel; the bottom row shows messages.
    private var ledStrip: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(0..<max(min(game.ballsLeft, 5), 0), id: \.self) { _ in
                        Circle()
                            .fill(Self.accent)
                            .frame(width: 8, height: 8)
                            .shadow(color: Self.accent.opacity(0.8), radius: 3)
                    }
                }
                .accessibilityLabel("Balls \(game.ballsLeft)")
                if game.multiplier > 1 {
                    Text("\(game.multiplier)X")
                        .font(.orbitron(14, .black))
                        .foregroundStyle(.yellow)
                        .shadow(color: .yellow.opacity(0.6), radius: 4)
                }
                Spacer(minLength: 4)
                Text(game.score.formatted())
                    .font(.orbitron(18, .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Self.accent)
                    .shadow(color: Self.accent.opacity(0.7), radius: 6)
            }
            Group {
                if let bonus = game.bonusText {
                    Text(bonus)
                        .font(.orbitron(14, .bold))
                        .foregroundStyle(.yellow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else if let banner = game.banner {
                    Text(banner)
                        .font(.orbitron(14, .bold))
                        .foregroundStyle(Self.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else if let status = game.status {
                    Text(status)
                        .font(.orbitron(12, .bold))
                        .foregroundStyle(Self.accent.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 17)
            NtaHordeMeter(horde: horde, accent: Self.accent)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Self.accent.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Overlays

    private var menuOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                VStack(spacing: 6) {
                    Text("9 TO ALIVE")
                        .font(.orbitron(30, .black))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(Self.accent)
                    Text("TABLE 10 · PINBALL LAB")
                        .font(.orbitron(12, .bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.top, 4)
                }
                .shadow(color: Self.accent.opacity(0.6), radius: 12)

                if game.highScore > 0 {
                    Text("High score \(game.highScore.formatted())")
                        .font(.orbitron(15))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer()

                overlayButton("Play", prominent: true, action: startGame)
                overlayButton("How to Play") { showHowTo = true }       // T10 H1

                Text("Touch left or right to flip · climb before the horde catches up: a drain drops you a floor, but on the Lobby or onto the horde it costs a ball")
                    .font(.system(.footnote))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 8)
                    .padding(.bottom, 32)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 32)
        }
        .overlay(alignment: .topLeading) {
            Button(action: onExit) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Tables")
                }
                .font(.orbitron(14, .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.12), in: Capsule())
            }
            .padding(.leading, 16)
            .padding(.top, 12)
            .accessibilityLabel("Back to all tables")
        }
    }

    private var pauseOverlay: some View {
        overlayCard {
            Text("Paused")
                .font(.orbitron(30, .black))
            Text("Score \(game.score.formatted())")
                .font(.orbitron(17))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.75))
            overlayButton("Resume", prominent: true) { setPaused(false) }
                .padding(.top, 8)
            volumeRow
            overlayButton("How to Play") { showHowTo = true }   // T10 H1
            #if DEBUG
            // T10 Roof round 2: straight to the Roof (no ball lost), to test it without climbing seven floors.
            // T10 Floors round 1: up one floor from the ball's (no ball lost), to test the floors in turn.
            overlayButton("Skip up a floor") {
                scene.debugSkip(to: min(horde.ballFloor + 1, NtaColumn.floorCount - 1))
                setPaused(false)
            }
            overlayButton("Skip to the Roof") {
                scene.debugSkip(to: NtaColumn.floorCount - 1)
                setPaused(false)
            }
            #endif
            overlayButton("Restart", action: startGame)
            overlayButton("Menu", action: goToMenu)
        }
    }

    private var gameOverOverlay: some View {
        overlayCard {
            Text("Game Over")
                .font(.orbitron(30, .black))
            Text("Score \(game.score.formatted())")
                .font(.orbitron(22, .bold))
                .monospacedDigit()
            if game.isNewHighScore {
                Text("New high score!")
                    .font(.orbitron(17, .bold))
                    .foregroundStyle(.yellow)
            } else {
                Text("High score \(game.highScore.formatted())")
                    .font(.orbitron(15))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
            }
            overlayButton("Play Again", prominent: true, action: startGame)
                .padding(.top, 8)
            overlayButton("Menu", action: goToMenu)
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: settings.soundVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .frame(width: 24)
            Slider(value: $settings.soundVolume, in: 0...1)
                .tint(Self.accent)
        }
        .frame(maxWidth: 240)
        .accessibilityLabel("Sound volume")
    }

    private func overlayCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 12, content: content)
                .foregroundStyle(.white)
                .padding(28)
                .frame(maxWidth: 300)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                .environment(\.colorScheme, .dark)
        }
    }

    private func overlayButton(_ title: String, prominent: Bool = false,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.orbitron(17, .bold))
                .frame(maxWidth: 240)
                .padding(.vertical, 12)
                .background(prominent ? Color(red: 0.22, green: 0.30, blue: 0.62) : .white.opacity(0.12),
                            in: Capsule())
        }
        .foregroundStyle(.white)
    }
}

/// T10 M3 v1: its own view, so only the meter redraws as the horde climbs (not the whole table screen).
struct NtaHordeMeter: View {
    let horde: NtaHorde
    let accent: Color

    /// T10 M3 v1: the horde meter (Notion: 8 floor pips, the horde and the ball, a bar to the next floor). Green = floors
    /// the horde holds; the bar under the next pip = how far up the stairs it is; the white ring = the ball's floor.
    /// It glows red when the horde is right under the ball (a drain costs a ball).
    /// T10 M3 v4: while a barricade holds, the pip the horde is climbing toward is boarded up (two brown planks) and
    /// shows the seconds left instead of its name.
    var body: some View {
        let danger = Color(red: 0.95, green: 0.33, blue: 0.30)
        let plank = Color(red: 0.62, green: 0.42, blue: 0.22)
        return HStack(spacing: 3) {
            ForEach(0..<horde.floorCount, id: \.self) { i in
                let held = i <= horde.level
                let climbing = i == horde.level + 1
                let isBall = i == horde.ballFloor
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(held ? accent.opacity(0.85) : Color.white.opacity(0.10))
                    if climbing {
                        GeometryReader { g in
                            Rectangle()
                                .fill(horde.isStalled ? plank : isBall && i > 0 ? danger : accent)
                                .frame(width: g.size.width * min(max(horde.progress, 0), 1), height: 3)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                    if climbing && horde.isStalled {
                        VStack(spacing: 3) {
                            ForEach(0..<2, id: \.self) { k in
                                Capsule()
                                    .fill(plank)
                                    .frame(height: 3)
                                    .rotationEffect(.degrees(k == 0 ? -10 : 8))
                            }
                        }
                        .padding(.horizontal, 1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    Text(climbing && horde.isStalled ? "\(Int(horde.stallLeft.rounded(.up)))" : horde.name(i))
                        .font(.orbitron(8, .bold))
                        .foregroundStyle(held ? Color.black : Color.white.opacity(0.75))
                        .shadow(color: .black, radius: climbing && horde.isStalled ? 1.5 : 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3)
                    .stroke(isBall ? (horde.isAtTheDoor && i > 0 ? danger : Color.white) : Color.clear,
                            lineWidth: 1.5))
            }
        }
        .frame(height: 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(horde.level < 0 ? "Horde in the basement" : "Horde on floor \(horde.name(horde.level))")
    }
}
