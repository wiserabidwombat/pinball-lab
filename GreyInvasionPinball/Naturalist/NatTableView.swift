// Pinball Lab Table 11 (The Naturalist): the table's screen. The score card, the menu, pause and game over; the field journal
// is in NatJournal.swift and How to Play in NatGuide.swift.
import SwiftUI
import SpriteKit
import Foundation

struct NatTableView: View {
    private enum Screen { case menu, playing }
    private enum Sheet { case journal, guide }

    @State private var game: NatGame
    @State private var settings: GameSettings
    @State private var scene: NatTableScene
    @State private var screen: Screen = .menu
    @State private var sheet: Sheet?
    @State private var isPaused = false
    @Environment(\.scenePhase) private var scenePhase
    private let onExit: () -> Void

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        #if DEBUG
        let game = NatGame(journal: NatLab.journal), settings = GameSettings()
        #else
        let game = NatGame(journal: .shared), settings = GameSettings()
        #endif
        let scene = NatTableScene(game: game, settings: settings)
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                TableSKView(scene: scene, preferredFramesPerSecond: DisplayRate.max)
                    .ignoresSafeArea()

                if screen == .playing { playingOverlay }

                switch screen {
                case .menu: menuOverlay
                case .playing where isPaused: pauseOverlay
                case .playing where game.isGameOver: gameOverOverlay
                default: EmptyView()
                }

                switch sheet {
                case .journal: NatJournalView(journal: game.journal, canChoose: screen == .menu || game.isGameOver) { sheet = nil }
                case .guide: NatGuideView { sheet = nil }
                case nil: EmptyView()
                }
            }
            .onChange(of: geo.safeAreaInsets.top, initial: true) { _, top in scene.hudRoom = top + 68 }
        }
        .background(NatInk.brown)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onChange(of: settings.cameraMode) { _, _ in scene.refreshCamera() }
        .onAppear {
            // Game controller: A = Play / Resume / Play Again, Menu = pause (flippers and plunger: the scene)
            LabGamepad.shared.claim("naturalist", onA: { gamepadA() }, onMenu: { gamepadMenu() })
            #if DEBUG
            showLabScreen()
            NatRobot.startIfRequested(scene: scene, game: game)
            NatLab.startIfLaunched(scene) { screen = .playing; setPaused(false) }
            #endif
        }
        .onDisappear {
            LabGamepad.shared.release("naturalist")
            scene.leave()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, screen == .playing, !game.isGameOver { setPaused(true) }
        }
    }

    // MARK: - Actions

    private func startGame() {
        sheet = nil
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
        if sheet != nil { sheet = nil; return }
        switch screen {
        case .menu: startGame()
        case .playing: if isPaused { setPaused(false) } else if game.isGameOver { startGame() }
        }
    }
    private func gamepadMenu() {
        guard screen == .playing, !game.isGameOver, sheet == nil else { return }
        setPaused(!isPaused)
    }
    private func setPaused(_ paused: Bool) {
        isPaused = paused
        scene.isGamePaused = paused
    }
    #if DEBUG
    /// Opens a screen for a picture of it: -natScreen play|pause|over
    private func showLabScreen() {
        guard let s = UserDefaults.standard.string(forKey: "natScreen"), s != "menu" else { return }
        startGame()
        if s == "pause" { setPaused(true) }
        if s == "over" { game.labFinish() }
    }
    #endif

    // MARK: - The score card

    private var playingOverlay: some View {
        VStack {
            HStack(spacing: 8) {
                Button { setPaused(true) } label: {
                    Image(systemName: "pause.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(NatInk.ink)
                        .frame(width: 44, height: 60).natPaper(12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pause")
                .disabled(game.isGameOver)
                scoreCard.allowsHitTesting(false)
            }
            .frame(maxWidth: 620)
            .padding(.horizontal, 10)
            .padding(.top, 4)

            Spacer()

            if game.ballOnPlunger && !game.isGameOver && settings.tipsOn {
                Text("Pull down on the plunger to launch")
                    .font(NatFont.hand(18)).foregroundStyle(NatInk.ink)
                    .padding(.horizontal, 14).padding(.vertical, 6).natPaper(10)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 12).padding(.bottom, 24)
                    .allowsHitTesting(false)
            }
        }
    }

    private var scoreCard: some View {
        VStack(spacing: 1) {
            HStack(spacing: 8) {
                Text("Ball \(game.ball)").font(NatFont.hand(17)).foregroundStyle(NatInk.soft)
                    .accessibilityLabel("Ball \(game.ball) of \(NatGame.ballsPerGame)")
                ForEach(Habitat.allCases) { baitPips($0) }
                Spacer(minLength: 2)
                Text(game.score.formatted()).font(NatFont.brush(25)).lineLimit(1).minimumScaleFactor(0.55).foregroundStyle(NatInk.ink)
            }
            .frame(height: 29)
            Group {
                if let banner = game.banner {
                    Text(banner).font(NatFont.brush(21)).foregroundStyle(NatInk.red)
                } else {
                    Text(game.status).font(NatFont.hand(18)).foregroundStyle(NatInk.ink)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity).frame(height: 24)
        }
        .padding(.horizontal, 12)
        .frame(height: 60)
        .natPaper(12)
    }

    /// How much bait a habitat has: a full column brings a creature out.
    private func baitPips(_ h: Habitat) -> some View {
        let need = game.need(h), has = game.waiting.contains(h) ? need : min(need, game.bait[h] ?? 0), out = game.quarry?.creature.habitat == h
        return VStack(spacing: 2) {
            Image(systemName: NatInk.symbol(h)).font(.system(size: 13, weight: .semibold)).frame(height: 15)
                .foregroundStyle(out ? NatInk.red : NatInk.habitatText(h))
            HStack(spacing: 2) {
                ForEach(0..<need, id: \.self) { i in
                    Circle().fill(i < has ? NatInk.habitat(h) : .clear).stroke(NatInk.habitatText(h), lineWidth: 1).frame(width: 5.5, height: 5.5)
                }
            }
        }
        .frame(width: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(h.title) bait \(has) of \(need)")
    }

    // MARK: - Cards

    private var menuOverlay: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.45), .black.opacity(0.1), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 12) {
                Spacer()
                VStack(spacing: 10) {
                    Text("The Naturalist").font(NatFont.italic(46)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(game.journal.recorded) of \(game.journal.roster.count) creatures recorded").font(NatFont.hand(20)).foregroundStyle(NatInk.soft)
                    if game.highScore > 0 { Text("High score \(game.highScore.formatted())").font(NatFont.hand(20)).foregroundStyle(NatInk.soft) }
                    companions
                    NatButton(title: "Play", prominent: true, action: startGame)
                    NatButton(title: "Field Journal", symbol: "book.fill") { sheet = .journal }
                    NatButton(title: "How to Play", symbol: "questionmark.circle") { sheet = .guide }
                    Text("Touch left or right to flip. Pull down to launch.").font(NatFont.hand(16)).foregroundStyle(NatInk.soft)
                }
                .foregroundStyle(NatInk.ink)
                .padding(20)
                .frame(maxWidth: 350)
                .natPaper(18)
                Spacer()
            }
            .padding(.horizontal, 24)
        }
        .overlay(alignment: .topLeading) {
            Button(action: onExit) {
                HStack(spacing: 5) { Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)); Text("Tables").font(NatFont.brush(20)) }
                    .foregroundStyle(NatInk.ink).padding(.horizontal, 14).frame(minHeight: 44).natPaper(12)
            }
            .buttonStyle(.plain)
            .padding(.leading, 16).padding(.top, 8)
            .accessibilityLabel("Back to all tables")
        }
    }

    @ViewBuilder private var companions: some View {
        let list = game.journal.companions.compactMap { game.journal.creature($0) }
        if !list.isEmpty {
            HStack(spacing: 8) {
                ForEach(list) { c in
                    VStack(spacing: 0) {
                        Image("nat_c_\(c.id)").resizable().scaledToFit().frame(height: 54)
                        Text(c.name).font(NatFont.hand(14)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(NatInk.soft)
                    }
                }
            }
        }
    }

    private var pauseOverlay: some View {
        card {
            Text("Paused").font(NatFont.italic(36))
            Text(game.score.formatted()).font(NatFont.brush(26)).foregroundStyle(NatInk.soft)
            NatButton(title: "Resume", prominent: true) { setPaused(false) }
            HStack(spacing: 10) {
                Image(systemName: settings.soundVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 26)
                Slider(value: $settings.soundVolume, in: 0...1).tint(NatInk.red).accessibilityLabel("Sound volume")
            }
            .frame(minHeight: 44)
            NatButton(title: "Camera: \(settings.cameraMode.label)", symbol: "camera.fill") { settings.cameraMode = settings.cameraMode.next }
            HStack(spacing: 10) {
                NatButton(title: "Journal", symbol: "book.fill") { sheet = .journal }
                NatButton(title: "How to", symbol: "questionmark.circle") { sheet = .guide }
            }
            HStack(spacing: 10) {
                NatButton(title: "Restart", action: startGame)
                NatButton(title: "Menu", action: goToMenu)
            }
        }
    }

    private var gameOverOverlay: some View {
        card {
            Text("Day's End").font(NatFont.italic(38))
            Text(game.score.formatted()).font(NatFont.brush(36))
            Text(game.isNewHighScore ? "A new high score!" : "High score \(game.highScore.formatted())")
                .font(NatFont.hand(20)).foregroundStyle(game.isNewHighScore ? NatInk.red : NatInk.soft)
            if !game.nettedThisGame.isEmpty { catches }
            Text("Journal: \(game.journal.recorded) of \(game.journal.roster.count). Station: \(NatGame.levelNames[game.stationLevel - 1]).")
                .font(NatFont.hand(18)).foregroundStyle(NatInk.soft).multilineTextAlignment(.center)
            NatButton(title: "Play Again", prominent: true, action: startGame)
            HStack(spacing: 10) {
                NatButton(title: "Journal", symbol: "book.fill") { sheet = .journal }
                NatButton(title: "Menu", action: goToMenu)
            }
        }
    }

    /// What was netted this game, the new ones first.
    private var catches: some View {
        let new = game.newThisGame, again = game.nettedThisGame.filter { c in !new.contains(c) }
        let shown = Array((new + again).reduce(into: [Creature]()) { if !$0.contains($1) { $0.append($1) } }.prefix(6))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(shown) { c in
                VStack(spacing: 0) {
                    Image("nat_c_\(c.id)").resizable().scaledToFit().frame(height: 56)
                    Text(c.name).font(NatFont.hand(14)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(new.contains(c) ? "New" : " ").font(NatFont.brush(14)).foregroundStyle(NatInk.red)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            VStack(spacing: 11, content: content)
                .foregroundStyle(NatInk.ink)
                .padding(22)
                .frame(maxWidth: 340)
                .natPaper(18)
                .environment(\.colorScheme, .light)
                .padding(20)
        }
    }
}
