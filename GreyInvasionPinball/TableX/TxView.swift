// Table X: the table's screen: the menu, the score up in the sky, pause, the end of the night, the record shelf, How to Play.
import SwiftUI
import SpriteKit
import Foundation

/// The songs you've made, newest first.
@MainActor
@Observable
final class TxShelf {
    private static let key = "tableX.songs"
    private(set) var songs: [TxSong] = []
    init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let s = try? JSONDecoder().decode([TxSong].self, from: d) { songs = s }
    }
    func add(_ s: TxSong) {
        songs.insert(s, at: 0)
        // keep the newest 24, and always the ones that saw the sunrise
        while songs.count > 24 { if let i = songs.lastIndex(where: { $0.joined.count < 7 }) { songs.remove(at: i) } else { songs.removeLast() } }
        if let d = try? JSONEncoder().encode(songs) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}

struct TxTableView: View {
    private enum Screen { case menu, playing, listening }

    @State private var game: TxGame
    @State private var settings: GameSettings
    @State private var scene: TxScene
    @State private var shelf = TxShelf()
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    @State private var lastSong: TxSong?
    @State private var headline: (String, String?)?
    @State private var headlineToken = 0
    @State private var showShelf = false
    @State private var showGuide = false
    @State private var player: Task<Void, Never>?
    @State private var listeningTo: TxSong?
    @Environment(\.scenePhase) private var scenePhase
    private let onExit: () -> Void

    /// Pictures for How to Play: no score on top.
    static var clean: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "txClean")
        #else
        false
        #endif
    }
    static let paper = Color(red: 0.96, green: 0.92, blue: 0.82)
    static let gold = Color(red: 1.0, green: 0.80, blue: 0.45)
    static let ink = Color(red: 0.13, green: 0.12, blue: 0.16)
    static func type(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "AmericanTypewriter-Bold" : "AmericanTypewriter", size: size) }
    static func serif(_ size: CGFloat, italic: Bool = false) -> Font { .custom(italic ? "Baskerville-SemiBoldItalic" : "Baskerville-Bold", size: size) }

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        let game = TxGame()
        let settings = GameSettings()
        #if DEBUG
        let silent = TxRobot.isRequested
        #else
        let silent = false
        #endif
        let scene = TxScene(game: game, settings: settings, silent: silent)
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
    }

    var body: some View {
        ZStack {
            TableSKView(scene: scene, preferredFramesPerSecond: DisplayRate.max).ignoresSafeArea()
            switch screen {
            case .menu: menu
            case .listening: listening
            case .playing:
                if !Self.clean { hud }
                if isPaused { pause } else if game.isGameOver { over }
            }
        }
        .background(Color.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            LabGamepad.shared.claim("tableX", onA: { padA() }, onMenu: { if screen == .playing, !game.isGameOver { setPaused(!isPaused) } })
            scene.look.onBig = { t, s in show(t, s) }
            scene.onSongFinished = { song in lastSong = song; shelf.add(song) }
            #if DEBUG
            TxRobot.startIfRequested(scene: scene, game: game) { screen = .playing }
            if TxRobot.mode == "guide" { showGuide = true }
            if TxRobot.mode == "over" { start(); lastSong = TxSong(title: "Laundry Line Waltz", night: 1, score: 0, parts: [], joined: [0, 1, 3]); game.score = 1_204_750; game.isGameOver = true }
            if TxRobot.mode == "sound" { TxRobot.soundCheck() }
            if TxRobot.mode == "pose", screen != .playing { screen = .playing; scene.labPose(UserDefaults.standard.string(forKey: "txPose") ?? "") }
            #endif
        }
        .onDisappear {
            LabGamepad.shared.release("tableX")
            player?.cancel()
            scene.band.stop()
        }
        .onChange(of: settings.soundVolume) { _, _ in scene.applyVolume() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { if screen == .playing, !game.isGameOver { setPaused(true) }; scene.band.stop() }
            else if screen != .menu { scene.band.start() }
        }
        .sheet(isPresented: $showShelf) { TxShelfView(shelf: shelf) { s in showShelf = false; listen(s) } }
        .sheet(isPresented: $showGuide) { TxGuideView() }
    }

    // MARK: Actions

    private func start() {
        player?.cancel()
        lastSong = nil
        headline = nil
        scene.newGame()
        screen = .playing
        setPaused(false)
        UserDefaults.standard.set(true, forKey: TxGame.playedKey)
    }
    private func toMenu() {
        player?.cancel()
        screen = .menu
        isPaused = false
        scene.isGamePaused = false
        scene.isAttractMode = true
        scene.band.stop()
        scene.look.show(parts: [])
    }
    private func setPaused(_ p: Bool) { isPaused = p; scene.isGamePaused = p }
    private func padA() {
        switch screen {
        case .menu: start()
        case .playing: if isPaused { setPaused(false) } else if game.isGameOver { start() }
        case .listening: toMenu()
        }
    }
    private func show(_ t: String, _ s: String?) {
        headlineToken += 1
        let mine = headlineToken
        withAnimation(.easeOut(duration: 0.25)) { headline = (t, s) }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.4))
            if headlineToken == mine { withAnimation(.easeIn(duration: 0.4)) { headline = nil } }
        }
    }

    /// Plays a song back with nobody at the flippers: the neighbours come in one by one and the building performs it.
    private func listen(_ song: TxSong) {
        player?.cancel()
        listeningTo = song
        screen = .listening
        scene.isGamePaused = false
        scene.isAttractMode = true
        let band = scene.band
        band.start()
        band.reset(night: song.night)
        band.seq.set(master: Float(settings.soundVolume))
        band.seq.set(drip: false)
        for p in TxPart.allCases where song.parts.indices.contains(p.rawValue) { band.seq.set(pattern: song.parts[p.rawValue], for: p) }
        scene.look.show(parts: [])
        let order = [1, 2, 3, 0, 5, 4, 6].filter { song.joined.contains($0) }
        let bar = 4 * 60 / band.seq.tempo
        player = Task { @MainActor in
            var playing: [Int] = []
            for p in order {
                playing.append(p)
                band.seq.set(TxPart(rawValue: p)!, on: true)
                scene.look.show(parts: playing, sun: song.joined.count == 7 ? 0.12 * CGFloat(playing.count) : 0)
                try? await Task.sleep(for: .seconds(bar * (playing.count == 1 ? 2 : 4)))
                if Task.isCancelled { return }
            }
            if song.joined.count == 7 { scene.look.show(parts: playing, sun: 1) }
            try? await Task.sleep(for: .seconds(bar * 8))
            if Task.isCancelled { return }
            for p in order.reversed() {
                band.seq.set(TxPart(rawValue: p)!, on: false)
                playing.removeAll(where: { $0 == p })
                scene.look.show(parts: playing, sun: song.joined.count == 7 ? 1 : 0)
                try? await Task.sleep(for: .seconds(bar))
                if Task.isCancelled { return }
            }
            toMenu()
        }
    }

    // MARK: The score, up in the sky

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Button { setPaused(true) } label: {
                    Image(systemName: "pause.fill").font(.system(size: 14, weight: .bold)).frame(width: 34, height: 34)
                        .background(.black.opacity(0.35), in: Circle()).frame(width: 44, height: 44)
                }
                .foregroundStyle(Self.paper).accessibilityLabel("Pause").disabled(game.isGameOver)
                Spacer(minLength: 4)
                VStack(spacing: 1) {
                    Text(game.score.formatted()).font(Self.serif(30)).monospacedDigit().foregroundStyle(Self.paper)
                        .lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                        .shadow(color: .black.opacity(0.8), radius: 5)
                    line
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Ball \(game.ball)").font(Self.type(13, bold: true))
                    if game.multiplier > 1 { Text("\(game.multiplier)×").font(Self.type(15, bold: true)).foregroundStyle(Self.gold) }
                    if game.ballSaveOn { Image(systemName: "moon.zzz.fill").font(.system(size: 11)).foregroundStyle(Self.gold).accessibilityLabel("Ball save on") }
                }
                .foregroundStyle(Self.paper.opacity(0.85)).frame(width: 52, alignment: .trailing).padding(.top, 8)
            }
            .padding(.horizontal, 10)
            if let h = headline {
                VStack(spacing: 2) {
                    Text(h.0).font(Self.serif(21, italic: true)).foregroundStyle(Self.gold)
                    if let s = h.1 { Text(s).font(Self.type(13)).foregroundStyle(Self.paper) }
                }
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 10))
                .padding(.top, 6).allowsHitTesting(false).transition(.opacity)
            }
            Spacer()
            if game.ballOnPlunger, !game.isGameOver, settings.tipsOn, game.ball == 1, game.score == 0 {
                Text("Pull down on the right to launch").font(Self.type(13)).foregroundStyle(Self.paper)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.6), in: Capsule())
                    .padding(.bottom, 20).allowsHitTesting(false)
            }
        }
        .frame(maxWidth: 620)
    }
    private var line: some View {
        Group {
            if let b = game.bonusLine { Text(b).foregroundStyle(Self.gold) }
            else if let b = game.banner { Text(b).foregroundStyle(Self.gold) }
            else { Text(game.status).foregroundStyle(Self.paper.opacity(0.8)) }
        }
        .font(Self.type(13, bold: true)).lineLimit(1).minimumScaleFactor(0.55).frame(height: 18)
        .shadow(color: .black, radius: 3)
    }

    // MARK: Menu

    private var menu: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.05), .black.opacity(0.72)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                notice
                button("Play", prominent: true, action: start)
                HStack(spacing: 10) {
                    button("How to Play") { showGuide = true }
                    if !shelf.songs.isEmpty { button("Your songs") { showShelf = true } }
                }
                if game.highScore > 0 { Text("Best night  \(game.highScore.formatted())").font(Self.type(14)).foregroundStyle(Self.paper.opacity(0.8)) }
            }
            .padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 420)
        }
        .overlay(alignment: .topLeading) { back { onExit() } }
    }
    /// The landlord's notice: the table's title.
    private var notice: some View {
        VStack(spacing: 5) {
            Text("NOTICE TO ALL TENANTS").font(Self.type(11, bold: true)).tracking(2)
            Text("Quiet Hours").font(Self.serif(46)).padding(.vertical, -4)
            Text("10 P.M. to 7 A.M.").font(Self.type(16, bold: true))
            Text("No instruments. No exceptions.").font(Self.type(13))
            Text("E. Gale, 3B").font(.custom("SnellRoundhand-Bold", size: 19)).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(Self.ink).padding(.horizontal, 22).padding(.vertical, 16)
        .background(Self.paper, in: RoundedRectangle(cornerRadius: 3))
        .overlay(alignment: .top) { Circle().fill(Color(red: 0.75, green: 0.2, blue: 0.2)).frame(width: 13, height: 13).shadow(radius: 2, y: 2).offset(y: -4) }
        .shadow(color: .black.opacity(0.6), radius: 14, y: 8)
        .rotationEffect(.degrees(-1.6)).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }
    private func back(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) { Image(systemName: "chevron.left"); Text("Tables") }.font(Self.type(15, bold: true)).foregroundStyle(Self.paper)
                .padding(.horizontal, 13).frame(height: 44).background(.black.opacity(0.4), in: Capsule())
        }
        .padding(.leading, 14).padding(.top, 8).accessibilityLabel("Back to all tables")
    }

    private var listening: some View {
        VStack {
            HStack { Spacer(); Button { toMenu() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44).background(.black.opacity(0.4), in: Circle()) }.accessibilityLabel("Stop") }
                .foregroundStyle(Self.paper).padding(.horizontal, 14)
            Spacer()
            if let s = listeningTo {
                VStack(spacing: 4) {
                    Text(s.title).font(Self.serif(27, italic: true)).foregroundStyle(Self.gold)
                    Text(Self.credits(s.joined)).font(Self.type(12)).foregroundStyle(Self.paper).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20).padding(.vertical, 12).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12)).padding(.bottom, 30)
            }
        }
        .padding(.top, 6)
    }
    static func credits(_ joined: [Int]) -> String {
        joined.filter { TxNeighbour.all.indices.contains($0) }.map { "\(TxNeighbour.all[$0].name), \(TxNeighbour.all[$0].plays)" }.joined(separator: "  ·  ")
    }

    // MARK: Cards

    private var pause: some View {
        card {
            Text("Paused").font(Self.serif(32))
            button("Resume", prominent: true) { setPaused(false) }
            HStack(spacing: 10) {
                Image(systemName: settings.soundVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 24)
                Slider(value: $settings.soundVolume, in: 0...1).tint(Self.gold)
            }
            .frame(maxWidth: 240).accessibilityLabel("Sound volume")
            button("How to Play") { showGuide = true }
            button("Restart", action: start)
            button("Menu", action: toMenu)
        }
    }
    private var over: some View {
        card {
            Text(game.mornings > 0 ? "You made it to morning" : "Back to bed").font(Self.serif(27, italic: true)).multilineTextAlignment(.center)
            Text(game.score.formatted()).font(Self.serif(34)).monospacedDigit().foregroundStyle(Self.gold).minimumScaleFactor(0.6).lineLimit(1)
            Text(game.isNewHighScore ? "Your best night yet" : "Best night \(game.highScore.formatted())").font(Self.type(14)).foregroundStyle(Self.paper.opacity(0.8))
            if let s = lastSong {
                VStack(spacing: 3) {
                    Text("Tonight you wrote").font(Self.type(12)).foregroundStyle(Self.paper.opacity(0.7))
                    Text(s.title).font(Self.serif(22, italic: true)).foregroundStyle(Self.gold)
                }
                .padding(.top, 4)
                button("Hear it", prominent: true) { listen(s) }
            }
            button("Play Again", prominent: lastSong == nil, action: start)
            button("Menu", action: toMenu)
        }
    }
    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 12, content: content).foregroundStyle(Self.paper).padding(26).frame(maxWidth: 310)
                .background(Color(red: 0.08, green: 0.08, blue: 0.14).opacity(0.94), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Self.gold.opacity(0.35), lineWidth: 1))
        }
    }
    private func button(_ t: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(Self.type(17, bold: true)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 250).frame(height: 46)
                .foregroundStyle(prominent ? Self.ink : Self.paper)
                .background(prominent ? Self.gold : Color.white.opacity(0.13), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The songs you've written.
struct TxShelfView: View {
    let shelf: TxShelf
    let onPlay: (TxSong) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List(shelf.songs) { s in
                Button { onPlay(s) } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(Color.black)
                            Circle().stroke(.white.opacity(0.12), lineWidth: 1).padding(6)
                            Circle().fill(s.joined.count == 7 ? TxTableView.gold : Color(red: 0.6, green: 0.35, blue: 0.4)).padding(15)
                            Circle().fill(.black).padding(21.5)
                        }
                        .frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).font(TxTableView.serif(19, italic: true)).foregroundStyle(TxTableView.paper)
                            Text("\(s.joined.count) \(s.joined.count == 1 ? "player" : "players") · \(s.date.formatted(date: .abbreviated, time: .omitted))")
                                .font(TxTableView.type(12)).foregroundStyle(TxTableView.paper.opacity(0.65))
                        }
                        Spacer()
                        Image(systemName: "play.fill").foregroundStyle(TxTableView.gold)
                    }
                }
                .listRowBackground(Color.white.opacity(0.05))
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.06, green: 0.06, blue: 0.12))
            .navigationTitle("Your songs").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark).tint(TxTableView.gold)
    }
}
