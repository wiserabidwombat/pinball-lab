// Pinball Lab Table 09 (Quest & Flipper): the table's screen, from Neon Labyrinth's (CHOMP!'s) with the "Qf" prefix.
// T9 M1 v1: menu, LED strip with the run's HP and the score, the plunger hint, pause (with the camera button) and game
// over cards, "‹ Tables". T9 M4 v1: How to Play (menu and pause card; QfHowToPlay.swift).
import SwiftUI
import SpriteKit
import Foundation

struct QfTableView: View {
    private enum Screen { case menu, playing, map }     // T9 M5 v1: the run map

    @State private var game: QfGameState
    @State private var settings: GameSettings
    @State private var scene: QfTableScene
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    @State private var showHowTo = false         // T9 M4 v1: How to Play (menu and pause)
    @State private var runMap = QfRunMap()        // T9 M5 v1: the run (saved between launches)
    /// This visit was entered from the run map: it ends back on the map with the run's HP and gold.
    @State private var inRun = false
    @Environment(\.scenePhase) private var scenePhase

    /// Lantern amber, the table's accent (lantern light is the forest's only warm colour).
    static let accent = Color(red: 1.0, green: 0.72, blue: 0.30)
    private let onExit: () -> Void

    #if DEBUG
    /// T9 M4 v1: DEBUG `-questPose <goal>`: no HUD and no build tag, for the How to Play pictures.
    static let cleanShot = ProcessInfo.processInfo.arguments.contains("-questPose")
    #else
    static let cleanShot = false
    #endif

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        let game = QfGameState()
        let settings = GameSettings()
        let scene = QfTableScene(game: game, settings: settings)
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
    }

    var body: some View {
        ZStack {
            TableSKView(scene: scene, preferredFramesPerSecond: DisplayRate.max)   // 120 or the screen's 60; SKRenderer on devices (iPad pacing)
                .ignoresSafeArea()

            if screen == .playing, !Self.cleanShot {         // T9 M4 v1: a pose hides the HUD
                playingOverlay
            }

            switch screen {
            case .menu:
                menuOverlay
            case .map:
                QfRunMapView(map: runMap, onEnterForest: { enterForest(grove: $0) }, onExit: { screen = .menu })
            case .playing where isPaused:
                pauseOverlay
            case .playing where game.isGameOver:
                gameOverOverlay
            default:
                EmptyView()
            }

            if screen == .playing, !isPaused, let choices = game.perkChoices {   // T9 M7 v1: the Witch's reward
                perkCard(choices)
            }

            if showHowTo {                                  // T9 M4 v1
                QfHowToPlayView { showHowTo = false }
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
            LabGamepad.shared.claim("quest", onA: { gamepadA() }, onMenu: { gamepadMenu() })
            #if DEBUG
            // T9 M4 v1: `-questHowTo` opens How to Play over the menu; `-questPose <goal>` poses the table for its picture.
            if ProcessInfo.processInfo.arguments.contains("-questHowTo") { showHowTo = true }
            if ProcessInfo.processInfo.arguments.contains("-questMap") { openMap() }   // T9 M5 v1: open the run map at launch
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-questPose"), i + 1 < args.count {
                let pose = args[i + 1]
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    screen = .playing
                    setPaused(false)
                    scene.debugPose(pose)
                }
            }
            // DEBUG `-playlab quest -questRampProbe`: fires balls up the Old Road at rising speeds (prints RAMPPROBE).
            // T9 M3 v1: `-shotlab quest` (tools/shotlab_run.sh quest) starts the Shot Lab at once; the app quits when done.
            if PlayLab.launchTable == nil && ShotLab.launchTable == "quest" {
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
            // T9 M3 v4: `-playlab quest` (tools/playlab_run.sh quest) starts the Play Lab; the app quits when done.
            if PlayLab.launchTable == "quest" && !ProcessInfo.processInfo.arguments.contains("-questRampProbe")
                && !Self.cleanShot && !ProcessInfo.processInfo.arguments.contains("-questMap") {                           // T9 M4 v1: `-playlab quest -questPose <goal>` only opens the table
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    screen = .playing
                    setPaused(false)
                    scene.debugStartPlayLab()
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-questRampProbe") {
                Task { @MainActor in
                    while scene.view == nil && scene.hostView == nil { try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .milliseconds(500))
                    screen = .playing
                    setPaused(false)
                    scene.debugStartRampProbe()
                }
            }
            #endif
        }
        .onDisappear { LabGamepad.shared.release("quest") }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, screen == .playing, !game.isGameOver {
                setPaused(true)
            }
        }
    }

    // MARK: - Actions

    private func startGame() {
        inRun = false
        scene.newGame()
        screen = .playing
        setPaused(false)
    }

    /// T9 M5 v1: the Haunted Forest from the run map, with the run's HP, gold and gear.
    private func enterForest(grove: Bool) {
        inRun = true
        runMap.visitStarting(grove: grove)                    // T9 M8: the Haunted Grove is an elite visit
        scene.newGame(run: runMap.run, elite: runMap.inGrove)
        screen = .playing
        setPaused(false)
    }

    private func openMap() {
        if !runMap.isActive { runMap.newRun() }
        screen = .map
        isPaused = false
        scene.isGamePaused = false
        scene.isAttractMode = true
    }

    /// The visit is over: hand the run back to the map.
    private func backToMap() {
        runMap.visitEnded(run: game.run, escaped: game.leftForest,
                          treants: game.treantsFelled, witches: game.witchesBanished)   // T9 M8
        inRun = false
        openMap()
    }

    /// Fled from the pause card: keep this HP, lose this visit's gold.
    private func fleeToMap() {
        runMap.visitAbandoned(run: game.run, treants: game.treantsFelled, witches: game.witchesBanished)
        inRun = false
        openMap()
    }

    private func goToMenu() {
        screen = .menu
        isPaused = false
        scene.isGamePaused = false
        scene.isAttractMode = true
    }

    private func gamepadA() {
        guard !showHowTo else { showHowTo = false; return }   // T9 M4 v1: A closes How to Play
        if screen == .playing, !isPaused, let first = game.perkChoices?.first {   // T9 M8: A takes the first perk
            scene.choosePerk(first)
            return
        }
        switch screen {
        case .menu:
            startGame()
        case .map:
            break
        case .playing:
            if isPaused { setPaused(false) } else if game.isGameOver { if inRun { backToMap() } else { startGame() } }
        }
    }

    private func gamepadMenu() {
        guard !showHowTo, screen == .playing, !game.isGameOver else { return }
        setPaused(!isPaused)
    }

    private func setPaused(_ paused: Bool) {
        isPaused = paused
        scene.isGamePaused = paused || game.perkChoices != nil   // T9 M7 v1: a perk card keeps the table paused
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

            if game.ballOnPlunger && !game.isGameOver && settings.tipsOn {
                Text("Pull down on the plunger to launch")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 12)
                    .padding(.bottom, 24)
                    .allowsHitTesting(false)
            }
        }
    }

    /// The run's HP and the score on a dark LED panel; the bottom row shows messages.
    private var ledStrip: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(hpColor)
                    Text("\(game.hp)/\(game.maxHP)")
                        .font(.orbitron(13, .bold))
                        .monospacedDigit()
                        .foregroundStyle(hpColor)
                }
                .accessibilityLabel("Health \(game.hp) of \(game.maxHP)")
                HStack(spacing: 3) {
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("\(game.run.gold)")
                        .font(.orbitron(13, .bold))
                        .monospacedDigit()
                }
                .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.40))
                .accessibilityLabel("Gold \(game.run.gold)")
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
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Self.accent.opacity(0.35), lineWidth: 1))
    }

    /// Red when one more drain would end the game.
    private var hpColor: Color {
        game.hp <= game.run.damagePerDrain ? Color(red: 1.0, green: 0.35, blue: 0.30) : Self.accent
    }

    // MARK: - Overlays

    private var menuOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                VStack(spacing: 6) {
                    Text("QUEST & FLIPPER")
                        .font(.orbitron(30, .black))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(Self.accent)
                    Text("THE HAUNTED FOREST · TABLE 09")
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
                overlayButton(runMap.isActive && !runMap.isOver ? "Journey · Day \(runMap.day)" : "New Journey",
                              action: openMap)                                // T9 M5 v1: the run map
                overlayButton("How to Play") { showHowTo = true }       // T9 M4 v1

                Text("Touch left or right to flip · pull down to launch · drains cost HP")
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
            overlayButton("Camera: \(settings.cameraMode.label)") {
                settings.cameraMode = settings.cameraMode.next
            }
            overlayButton("How to Play") { showHowTo = true }           // T9 M4 v1
            if inRun {                                                   // T9 M5 v1
                overlayButton("Flee to the Map", action: fleeToMap)
            } else {
                overlayButton("Restart", action: startGame)
                overlayButton("Menu", action: goToMenu)
            }
        }
    }

    private var gameOverOverlay: some View {
        overlayCard {
            Text(game.leftForest ? "You Escaped" : "Game Over")
                .font(.orbitron(30, .black))
            if game.leftForest {
                Text("Out of the Haunted Forest with \(game.hp) HP")
                    .font(.orbitron(13))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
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
            if inRun {                                                   // T9 M5 v1
                overlayButton("Back to the Map", prominent: true, action: backToMap)
                    .padding(.top, 8)
            } else {
                overlayButton("Play Again", prominent: true, action: startGame)
                    .padding(.top, 8)
                overlayButton("Menu", action: goToMenu)
            }
        }
    }

    /// T9 M7 v1: pick 1 of 3 perks for the rest of the run (QfPerks).
    private func perkCard(_ choices: [String]) -> some View {
        overlayCard {
            Text("Witch Banished")
                .font(.orbitron(24, .black))
                .foregroundStyle(Self.accent)
            Text("Choose a perk for the rest of this run")
                .font(.orbitron(12))
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            ForEach(choices, id: \.self) { id in
                if let p = QfPerks.perk(id) {
                    Button {
                        scene.choosePerk(id)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: p.symbol)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(Self.accent)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.orbitron(15, .bold))
                                Text(p.what)
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: 260)
                        .background(Color(red: 0.22, green: 0.30, blue: 0.62).opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundStyle(.white)
                    .accessibilityLabel("\(p.name): \(p.what)")
                }
            }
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
