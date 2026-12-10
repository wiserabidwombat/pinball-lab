import SwiftUI
import SpriteKit
import Foundation

// Pinball Lab Table 12 (Kaiju Protocol): SwiftUI view, HUD, Railgun Action button, and Lab launch hooks.
struct KaijuTableView: View {
    private enum Screen { case menu, playing }

    @State private var game: KaijuGameState
    @State private var settings: GameSettings
    @State private var scene: KaijuTableScene
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    @State private var showHowToPlay = false
    @State private var showCoachKey = false
    @Environment(\.scenePhase) private var scenePhase

    static let accent = Color(red: 1.0, green: 0.30, blue: 0.26)
    static let cyan = Color(red: 0.15, green: 0.92, blue: 1.0)
    private let onExit: () -> Void

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        let game = KaijuGameState()
        let settings = GameSettings()
        let scene = KaijuTableScene(game: game, settings: settings)
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
    }

    var body: some View {
        ZStack {
            TableSKView(scene: scene, preferredFramesPerSecond: DisplayRate.max)
                .ignoresSafeArea()

            if screen == .playing {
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

            if showHowToPlay {
                KaijuHowToPlayView { showHowToPlay = false }
            }

            if showCoachKey {
                CoachKeyView(table: "Kaiju Protocol", entries: KaijuCoachBands.key) {
                    showCoachKey = false
                    CoachKey.markSeen("kaiju")
                }
            }
        }
        .onPreferenceChange(KaijuHUDBottomKey.self) { bottom in
            if bottom > 0 { scene.setHUDReserve(bottom + 4) }
        }
        .background(Color.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onChange(of: settings.cameraMode) { _, _ in
            scene.refreshCamera()
        }
        .onAppear {
            LabGamepad.shared.claim("kaiju", onA: { gamepadA() }, onMenu: { gamepadMenu() })
            #if DEBUG
            if PlayLab.launchTable == "kaiju" {
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    screen = .playing
                    setPaused(false)
                    scene.debugStartPlayLab()
                }
            }
            if PlayLab.launchTable == nil, ShotLab.launchTable == "kaiju" {
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    if ShotLab.launchScenario == "ruleslab" {
                        startGame()
                        scene.debugStartRulesLab(UserDefaults.standard.string(forKey: "ruleslab-script") ?? "calibrate")
                    } else {
                        screen = .playing
                        setPaused(false)
                        scene.debugStartShotLab()
                    }
                }
            }
            #endif
        }
        .onDisappear { LabGamepad.shared.release("kaiju") }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, screen == .playing, !game.isGameOver {
                setPaused(true)
            }
        }
    }

    // MARK: - Actions

    private func startGame() {
        scene.newGame()
        if settings.improveOn, !CoachKey.seen("kaiju") { showCoachKey = true }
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
        if showCoachKey { showCoachKey = false; CoachKey.markSeen("kaiju"); return }
        guard !showHowToPlay else { return }
        switch screen {
        case .menu:
            startGame()
        case .playing:
            if isPaused {
                setPaused(false)
            } else if game.isGameOver {
                startGame()
            } else if game.railgunLoaded {
                scene.triggerActionButton()
            }
        }
    }

    private func gamepadMenu() {
        guard !showCoachKey, !showHowToPlay, screen == .playing, !game.isGameOver else { return }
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
            .background(GeometryReader { g in
                Color.clear.preference(key: KaijuHUDBottomKey.self, value: g.frame(in: .global).maxY)
            })

            Spacer()

            // Pulsing Railgun Fire Action Button when loaded
            if game.railgunLoaded && !game.isGameOver && !isPaused {
                Button {
                    scene.triggerActionButton()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "scope")
                        Text("FIRE RAILGUN!")
                    }
                    .font(.orbitron(16, .black))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Self.cyan, in: Capsule())
                    .overlay(Capsule().stroke(Color.yellow, lineWidth: 2.5))
                    .shadow(color: Self.cyan.opacity(0.8), radius: 10)
                }
                .padding(.bottom, 18)
            } else if game.ballOnPlunger && !game.isGameOver && settings.tipsOn {
                Text("Pull down on the plunger to launch")
                    .font(.orbitron(13))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
            }
        }
    }

    private var ledStrip: some View {
        VStack(spacing: 4) {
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
                        .font(.orbitron(13, .black))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.yellow, in: RoundedRectangle(cornerRadius: 4))
                }
                // Skyline integrity pips (3 comic towers) + Hex-Shield indicator
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(idx < game.intactTowers ? Self.cyan : Color.white.opacity(0.18))
                            .frame(width: 5, height: idx == 1 ? 11 : 8)
                    }
                    if game.hexShieldUp {
                        Image(systemName: "hexagon.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Self.cyan)
                    }
                }
                Spacer(minLength: 4)
                Text(game.score.formatted())
                    .font(.orbitron(18, .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Color.yellow)
                    .shadow(color: Self.accent.opacity(0.75), radius: 6)
            }
            if let bossName = game.activeBossName, game.bossMaxHP > 0 {
                HStack(spacing: 6) {
                    Text(bossName)
                        .font(.orbitron(10, .black))
                        .foregroundStyle(.yellow)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.16))
                            Capsule()
                                .fill(Self.accent)
                                .frame(width: geo.size.width * CGFloat(game.bossHP) / CGFloat(max(1, game.bossMaxHP)))
                        }
                    }
                    .frame(height: 6)
                    Text("\(game.bossTimeLeft)s")
                        .font(.orbitron(10, .bold))
                        .monospacedDigit()
                        .foregroundStyle(Self.cyan)
                }
                .frame(height: 13)
            }
            Group {
                if let bonus = game.bonusText {
                    Text(bonus)
                        .font(.orbitron(13, .bold))
                        .foregroundStyle(.yellow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else if let banner = game.banner {
                    Text(banner)
                        .font(.orbitron(13, .black))
                        .foregroundStyle(Self.cyan)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else if let status = game.status {
                    Text(status)
                        .font(.orbitron(11, .bold))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 16)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(red: 0.05, green: 0.07, blue: 0.13).opacity(0.92), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(game.activeMultiballName != nil ? Color.yellow : Self.accent.opacity(0.75), lineWidth: 1.8))
    }

    // MARK: - Overlays

    private var menuOverlay: some View {
        ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                VStack(spacing: 6) {
                    Text("KAIJU PROTOCOL")
                        .font(.orbitron(34, .black))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(Color.yellow)
                        .shadow(color: Self.accent, radius: 0, x: 2, y: 2)
                    Text("TABLE 12 · CITY DEFENSE · COMIC EDITION")
                        .font(.orbitron(11, .bold))
                        .tracking(2)
                        .foregroundStyle(Self.cyan)
                        .padding(.top, 4)
                }
                .shadow(color: Self.accent.opacity(0.65), radius: 12)

                if game.highScore > 0 {
                    Text("High score \(game.highScore.formatted())")
                        .font(.orbitron(15))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer()

                overlayButton("Play", prominent: true, action: startGame)
                overlayButton("How to Play") { showHowToPlay = true }
                cameraButton

                Text("Touch left or right to flip · pull down to launch")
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
            if let tally = scene.drainTally {
                VStack(spacing: 4) {
                    Text("DRAINS THIS GAME")
                        .font(.orbitron(10))
                        .tracking(1.5)
                        .foregroundStyle(.white.opacity(0.55))
                    HStack(spacing: 22) {
                        ForEach(Array(tally.enumerated()), id: \.offset) { _, column in
                            VStack(spacing: 1) {
                                Text("\(column.count)")
                                    .font(.orbitron(20, .bold))
                                    .monospacedDigit()
                                Text(column.label)
                                    .font(.orbitron(10))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
            if let meter = scene.shotMeter {
                ShotMeterView(cells: meter)
            }
            overlayButton("Resume", prominent: true) { setPaused(false) }
                .padding(.top, 8)
            cameraButton
            overlayButton("Improve: \(settings.improveOn ? "On" : "Off")") {
                settings.improveOn.toggle()
                if settings.improveOn, !CoachKey.seen("kaiju") { showCoachKey = true }
            }
            if settings.improveOn {
                overlayButton("Colour Key") { showCoachKey = true }
            }
            volumeRow
            overlayButton("How to Play") { showHowToPlay = true }
            overlayButton("Restart", action: startGame)
            overlayButton("Menu", action: goToMenu)
            #if DEBUG
            LabOverridesField()
            debugButton("Shot Lab") { scene.debugStartShotLab(); setPaused(false) }
            debugButton("Play Lab") { scene.debugStartPlayLab(); setPaused(false) }
            debugButton("Play Lab · quick") { PlayLab.nextRunIsQuick = true; scene.debugStartPlayLab(); setPaused(false) }
            debugButton("Rules Lab · all") { scene.debugStartRulesLab("all"); setPaused(false) }
            #endif
        }
    }

    #if DEBUG
    private func debugButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.25), in: Capsule())
        }
        .foregroundStyle(.orange)
    }
    #endif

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

    private var cameraButton: some View {
        overlayButton("Camera: \(settings.cameraMode.label)") {
            settings.cameraMode = settings.cameraMode.next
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
            Color.black.opacity(0.38).ignoresSafeArea()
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
                .background(prominent ? Self.accent : .white.opacity(0.12), in: Capsule())
        }
        .foregroundStyle(.white)
    }
}

private struct KaijuHUDBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
