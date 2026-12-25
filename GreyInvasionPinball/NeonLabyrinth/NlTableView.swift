// Pinball Lab Table 08 (Neon Labyrinth): the table's screen, copied from CHOMP!'s (fa86dbb) with the "Nl" prefix.
// M1: menu, LED score strip, pause and game over cards, "‹ Tables"; v2: the lab launch hooks. A cell is one screen, so there's no camera
// button (always Top-Down) and no plunger (balls come in from below). How to Play and the labs come later.
import SwiftUI
import SpriteKit
import Foundation

struct NlTableView: View {
    private enum Screen { case menu, playing }

    @State private var game: NlGameState
    @State private var settings: GameSettings
    @State private var scene: NlTableScene
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    #if DEBUG
    @State private var debugGrid = NlColumn.neonGridSize     // T8 M7 v3: the DEBUG next-maze size switch
    @State private var debugNewRooms = NlColumn.neonNewRooms // T8 M8 v6: the DEBUG newest-rooms-only switch
    #endif
    /// T8 M9: the menu's maze size (3 × 3, or 4 × 4 once unlocked) and whether 4 × 4 is unlocked.
    @State private var menuGrid = NlColumn.neonGridSize
    @State private var grid4Unlocked = NlColumn.neonGrid4Unlocked
    #if DEBUG
    #endif
    @Environment(\.scenePhase) private var scenePhase
    /// T8 M9 (DEBUG): a How to Play capture hides the HUD.
    @State private var cleanShot = false
    /// T8 M9: How to Play (menu and pause card; NlHowToPlay.swift).
    @State private var showHowTo = false

    /// Neon cyan, the table's accent (route / neutral in its colour language).
    static let accent = Color(red: 0.10, green: 0.85, blue: 1.0)
    private let onExit: () -> Void

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        let game = NlGameState()
        let settings = GameSettings()
        // T8 M7 v1: the first game's maze is built with the table; the Shot Lab keeps the hand-made test maze
        // (its cell numbers: A1 a Vault, B1 a Switchyard, C3 the Core).
        #if DEBUG
        let first: NlColumn? = ShotLab.launchTable == "neon" || NlColumn.poseRoom != nil ? nil : NlColumn.neonFirstMaze()
        #else
        let first: NlColumn? = NlColumn.neonFirstMaze()
        #endif
        let scene = NlTableScene(game: game, settings: settings, column: first)
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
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

            if showHowTo {                                  // T8 M9
                NlHowToPlayView { showHowTo = false }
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
            LabGamepad.shared.claim("neon", onA: { gamepadA() }, onMenu: { gamepadMenu() })
            #if DEBUG
            // M1 v2: `-playlab neon` (tools/playlab_run.sh neon) starts the Play Lab at once; `-shotlab neon`
            // (tools/shotlab_run.sh neon) the Shot Lab. The app quits when the run is done.
            if NlColumn.poseRoom != nil {                  // T8 M9: a How to Play capture (tools/nl_pose_shots.sh)
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    startGame()
                    try? await Task.sleep(for: .milliseconds(3000))
                    cleanShot = true
                    scene.labUseTestMaze()         // the test maze (its room in A1), not the Menu's generated one
                    scene.debugPose()
                }
            } else if PlayLab.launchTable == "neon" || (PlayLab.launchTable == nil && ShotLab.launchTable == "neon") {
                let shot = PlayLab.launchTable == nil
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    if shot && ShotLab.launchScenario == "ruleslab" {
                        startGame()
                        scene.debugStartRulesLab(UserDefaults.standard.string(forKey: "ruleslab-script") ?? "calibrate")
                    } else {
                        screen = .playing
                        setPaused(false)
                        if shot { scene.debugStartShotLab() } else { scene.debugStartPlayLab() }
                    }
                }
            }
            #endif
        }
        .onDisappear { LabGamepad.shared.release("neon") }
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
        grid4Unlocked = NlColumn.neonGrid4Unlocked       // T8 M9: a Core breach may have just unlocked 4 × 4
        menuGrid = NlColumn.neonGridSize
        isPaused = false
        scene.isGamePaused = false
        scene.isAttractMode = true
    }

    private func gamepadA() {
        guard !showHowTo else { showHowTo = false; return }   // T8 M9: A closes How to Play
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
                    // T8 M4 v6: no shrink-to-fit (it measured the text again on every new banner; standup hits, which
                    // always show one, were Aaron's slow frames). Banners fit at 13 pt; a long one truncates.
                    Text(banner)
                        .font(.orbitron(13, .bold))
                        .foregroundStyle(Self.accent)
                        .lineLimit(1)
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
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Self.accent.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Overlays

    /// T8 M9: the maze size on the Menu: both sizes once 4 × 4 is unlocked, else how to unlock it.
    @ViewBuilder private var mazeSizeRow: some View {
        if grid4Unlocked {
            HStack(spacing: 10) {
                Text("MAZE")
                    .font(.orbitron(12, .bold))
                    .foregroundStyle(.white.opacity(0.6))
                ForEach([3, 4], id: \.self) { n in
                    Button {
                        NlColumn.setNeonGrid4Unlocked(true)   // T8 M9 (review): keeps an older unlock (saved as size 4)
                        NlColumn.setNeonGridSize(n)
                        menuGrid = n
                        #if DEBUG
                        debugGrid = n
                        #endif
                        scene.mazeSizeChanged()
                    } label: {
                        Text("\(n) × \(n)")
                            .font(.orbitron(15, .bold))
                            .frame(width: 84, height: 40)
                            .background(Self.accent.opacity(menuGrid == n ? 0.45 : 0.12), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Self.accent.opacity(menuGrid == n ? 0.9 : 0.3), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                }
            }
        } else {
            Text("Breach the Core to unlock 4 × 4 mazes")
                .font(.orbitron(11, .bold))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var menuOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                VStack(spacing: 6) {
                    Text("NEON LABYRINTH")
                        .font(.orbitron(30, .black))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(Self.accent)
                    Text("TABLE 08 · PINBALL LAB")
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

                mazeSizeRow

                overlayButton("Play", prominent: true, action: startGame)
                overlayButton("How to Play") { showHowTo = true }   // T8 M9

                Text("Touch left or right to flip · breach the sectors, reach the Core")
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
            overlayButton("Restart", action: startGame)
            overlayButton("How to Play") { showHowTo = true }       // T8 M9
            overlayButton("Menu", action: goToMenu)
            #if DEBUG
            skipGrid
            #endif
        }
    }

    #if DEBUG
    /// T8 M6 v3: DEBUG "Skip to" (Aaron 2026-11-29): tap a cell to bring the ball up from below there.
    private var skipGrid: some View {
        VStack(spacing: 6) {
            Text("SKIP TO")
                .font(.orbitron(11, .bold))
                .foregroundStyle(.white.opacity(0.6))
            ForEach(Array(scene.debugCellRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.index) { cell in
                        Button {
                            setPaused(false)
                            scene.debugSkip(to: cell.index)
                        } label: {
                            VStack(spacing: 1) {                 // T8 M8 v6: the cell's room under its name
                                Text(cell.name)
                                    .font(.orbitron(13, .bold))
                                Text(cell.room)
                                    .font(.system(size: 9, weight: .semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .opacity(0.75)
                            }
                                .frame(width: 52, height: 36)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                    }
                }
            }
            // T8 M7 v3: the next maze's size (saved; 3 × 3 locks 4 × 4 again). Applies from the next maze built: at
            // game over, or behind the Menu.
            HStack(spacing: 6) {
                Text("NEXT MAZE")
                    .font(.orbitron(11, .bold))
                    .foregroundStyle(.white.opacity(0.6))
                ForEach([3, 4], id: \.self) { n in
                    Button {
                        if n == 3 { NlColumn.setNeonGrid4Unlocked(false) } else { NlColumn.setNeonGrid4Unlocked(true) }
                        NlColumn.setNeonGridSize(n)
                        debugGrid = n
                        menuGrid = n
                        grid4Unlocked = NlColumn.neonGrid4Unlocked
                        scene.mazeSizeChanged()
                    } label: {
                        Text("\(n)×\(n)")
                            .font(.orbitron(13, .bold))
                            .frame(width: 52, height: 36)
                            .background(.white.opacity(debugGrid == n ? 0.35 : 0.12), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                }
            }
            .padding(.top, 4)
            // T8 M8 v6: next mazes with only the newest rooms (Word, Toll Gate, Data Stream). From the next maze built.
            Button {
                debugNewRooms.toggle()
                UserDefaults.standard.set(debugNewRooms, forKey: NlColumn.neonNewRoomsKey)
            } label: {
                Text(debugNewRooms ? "NEW ROOMS ONLY: ON" : "NEW ROOMS ONLY: OFF")
                    .font(.orbitron(11, .bold))
                    .frame(width: 200, height: 32)
                    .background(.white.opacity(debugNewRooms ? 0.35 : 0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
        }
        .padding(.top, 6)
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
