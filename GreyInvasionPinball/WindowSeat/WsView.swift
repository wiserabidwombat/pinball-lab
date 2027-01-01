// Window Seat: the screens around the table: the menu, pause, the end. The score and every message are on the machine.
import SwiftUI
import SpriteKit
import Foundation

struct WsTableView: View {
    private enum Screen { case menu, playing }

    @State private var game: WsGame
    @State private var settings: GameSettings
    @State private var scene: WsScene
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    @State private var showGuide = false
    @Environment(\.scenePhase) private var scenePhase
    private let onExit: () -> Void

    /// Pictures for How to Play: nothing on top of the table.
    static var clean: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "wsClean")
        #else
        false
        #endif
    }
    static let paper = Color(red: 0.96, green: 0.91, blue: 0.80)
    static let gold = Color(red: 1.0, green: 0.74, blue: 0.36)
    static let ink = Color(red: 0.09, green: 0.10, blue: 0.13)
    static let night = Color(red: 0.035, green: 0.055, blue: 0.085)

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        WsFont.register()
        let game = WsGame()
        let settings = GameSettings()
        #if DEBUG
        let silent = WsLab.isLaunched || WsRobot.mode != nil && !UserDefaults.standard.bool(forKey: "wsShow")
        #else
        let silent = false
        #endif
        let scene = WsScene(game: game, settings: settings, silent: silent)
        scene.isAttractMode = true
        _game = State(initialValue: game)
        _settings = State(initialValue: settings)
        _scene = State(initialValue: scene)
    }

    var body: some View {
        ZStack {
            WsStage(scene: scene).ignoresSafeArea()
            if !Self.clean {
                switch screen {
                case .menu: menu
                case .playing:
                    if isPaused { pause } else if game.isGameOver { over } else { pauseButton }
                }
            }
        }
        .background(Color.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            LabGamepad.shared.claim("windowSeat", onA: { padA() }, onMenu: { if screen == .playing, !game.isGameOver { setPaused(!isPaused) } })
            #if DEBUG
            WsRobot.startIfRequested(scene: scene, game: game) { screen = .playing }
            WsLab.startIfLaunched(scene) { screen = .playing; setPaused(false) }
            if WsRobot.mode == "guide" { showGuide = true }
            if WsRobot.mode == "pose", screen != .playing {
                let p = UserDefaults.standard.string(forKey: "wsPose") ?? ""
                if p != "attract" { screen = .playing }
                scene.labPose(p == "pause" ? "call" : p)
                if p == "pause" { isPaused = true }
            }
            #endif
        }
        .onDisappear {
            LabGamepad.shared.release("windowSeat")
            scene.music.sleep()
        }
        .onChange(of: settings.soundVolume) { _, _ in scene.applyVolume() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, screen == .playing, !game.isGameOver { setPaused(true) }
        }
        .sheet(isPresented: $showGuide) { WsGuideView() }
    }

    // MARK: Actions

    private func start() {
        setPaused(false)
        scene.newGame()
        screen = .playing
        UserDefaults.standard.set(true, forKey: WsGame.playedKey)
    }
    private func toMenu() {
        screen = .menu
        isPaused = false
        scene.toMenu()
    }
    private func setPaused(_ p: Bool) { isPaused = p; scene.isGamePaused = p }
    private func padA() {
        switch screen {
        case .menu: start()
        case .playing: if isPaused { setPaused(false) } else if game.isGameOver { start() }
        }
    }

    // MARK: Screens

    private var pauseButton: some View {
        VStack {
            HStack {
                Button { setPaused(true) } label: {
                    Image(systemName: "pause.fill").font(.system(size: 14, weight: .bold)).frame(width: 34, height: 34)
                        .background(.black.opacity(0.4), in: Circle()).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain).foregroundStyle(Self.paper).accessibilityLabel("Pause")
                Spacer()
            }
            .padding(.leading, 12)
            Spacer()
        }
        // the score is painted on the machine's drums, where VoiceOver can't see it
        .accessibilityElement(children: .contain).accessibilityValue("Score \(game.score.formatted()), ball \(game.ball)")
        .ignoresSafeArea(edges: .top).padding(.top, 8)
    }
    private var menu: some View {
        ZStack {
            LinearGradient(colors: [.clear, .clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 13) {
                Spacer()
                Text("ONE OF THEM DID IT").font(WsFont.caps(15)).tracking(4).foregroundStyle(Self.gold).shadow(color: .black, radius: 4).padding(.bottom, 6)
                button("Play", prominent: true, action: start)
                button("How to Play") { showGuide = true }
            }
            .padding(.horizontal, 24).padding(.bottom, 34).frame(maxWidth: 420)
        }
        .overlay(alignment: .topLeading) {
            Button(action: onExit) {
                HStack(spacing: 5) { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)); Text("TABLES") }.font(WsFont.caps(15)).foregroundStyle(Self.paper)
                    .padding(.horizontal, 14).frame(height: 44).background(.black.opacity(0.45), in: Capsule())
            }
            .buttonStyle(.plain).padding(.leading, 14).accessibilityLabel("Back to all tables")
        }
    }
    private var pause: some View {
        card {
            Text(" Paused ").font(WsFont.sign(40))
            VStack(alignment: .leading, spacing: 6) {
                Text("CASE \(game.caseNumber)").font(WsFont.caps(15)).tracking(2).foregroundStyle(Self.gold)
                if game.clues.isEmpty { note("eye", "No clues yet. Watch a lit window") }
                ForEach(game.clues, id: \.self) { c in note("magnifyingglass", c.wsSentence) }
                note("lightbulb.fill", "Could be " + ListFormatter.localizedString(byJoining: game.suspects.sorted().map { WsNeighbour.all[$0].name }).replacingOccurrences(of: " and ", with: " or "))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            button("Resume", prominent: true) { setPaused(false) }
            HStack(spacing: 10) {
                Image(systemName: settings.soundVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 24)
                Slider(value: $settings.soundVolume, in: 0...1).tint(Self.gold)
            }
            .frame(maxWidth: 240).accessibilityLabel("Sound volume")
            button("How to Play") { showGuide = true }
            button("Restart", action: start)
            button("Menu", action: toMenu)
            #if DEBUG
            Text("T16 M1 v1 · \(WsHostView.pace)").font(.system(size: 10, design: .monospaced)).foregroundStyle(Self.paper.opacity(0.5))
            #endif
        }
    }
    private var over: some View {
        card {
            Text(" Lights Out ").font(WsFont.sign(42))
            Text(game.score.formatted()).font(WsFont.caps(38)).monospacedDigit().foregroundStyle(Self.gold).minimumScaleFactor(0.6).lineLimit(1)
            Text(game.isNewHigh ? "Your best night yet" : "Best \(game.high.formatted())").font(.system(size: 15, weight: .medium)).foregroundStyle(Self.paper.opacity(0.8))
            Text("\(game.casesSolved) \(game.casesSolved == 1 ? "case" : "cases") closed, \(game.stats.clues) \(game.stats.clues == 1 ? "clue" : "clues")").font(.system(size: 15))
            if game.mode != .arrest { Text("It was \(WsNeighbour.all[game.culprit].name). It usually is.").font(.system(size: 15)).italic().multilineTextAlignment(.center) }
            button("Play Again", prominent: true, action: start)
            button("Menu", action: toMenu)
        }
    }
    private func note(_ icon: String, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) { Image(systemName: icon).font(.system(size: 12)).foregroundStyle(Self.gold).frame(width: 16); Text(t).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true) }
    }
    private func card<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            // the lettering leans past its own box, hence the spaces round it
            VStack(spacing: 12, content: content).foregroundStyle(Self.paper).padding(26).frame(maxWidth: 320)
                .background(Self.night.opacity(0.95), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Self.gold.opacity(0.35), lineWidth: 1))
        }
    }
    private func button(_ t: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(WsFont.caps(19)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 250).frame(height: 48)
                .foregroundStyle(prominent ? Self.ink : Self.paper)
                .background(prominent ? Self.gold : Color.white.opacity(0.13), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
extension String {
    /// THEY WEAR A HAT -> They wear a hat
    fileprivate var wsSentence: String {
        var s = lowercased()
        for n in WsNeighbour.all { s = s.replacingOccurrences(of: n.short.lowercased(), with: n.name) }
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}
