// Table Y: the table's screen: the menu, the score and the plan, pause, the end, How to Play.
import SwiftUI
import SpriteKit
import Foundation

struct TyTableView: View {
    private enum Screen { case menu, playing }

    @State private var game: TyGame
    @State private var settings: GameSettings
    @State private var scene: TyScene
    @State private var screen: Screen = .menu
    @State private var isPaused = false
    @State private var headline: (String, String?)?
    @State private var headlineToken = 0
    @State private var showGuide = false
    @Environment(\.scenePhase) private var scenePhase
    private let onExit: () -> Void

    /// Pictures for How to Play: no score on top.
    static var clean: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "tyClean")
        #else
        false
        #endif
    }
    static let paper = Color(red: 0.96, green: 0.92, blue: 0.82)
    static let gold = Color(red: 1.0, green: 0.80, blue: 0.45)
    static let red = Color(red: 1.0, green: 0.42, blue: 0.36)
    static let green = Color(red: 0.55, green: 0.92, blue: 0.66)
    static let ice = Color(red: 0.74, green: 0.93, blue: 1.0)
    static let ink = Color(red: 0.13, green: 0.12, blue: 0.16)
    static func type(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "AmericanTypewriter-Bold" : "AmericanTypewriter", size: size) }
    static func serif(_ size: CGFloat, italic: Bool = false) -> Font { .custom(italic ? "Baskerville-SemiBoldItalic" : "Baskerville-Bold", size: size) }

    init(onExit: @escaping () -> Void = {}) {
        self.onExit = onExit
        let game = TyGame()
        let settings = GameSettings()
        #if DEBUG
        let silent = TyRobot.isRequested && !UserDefaults.standard.bool(forKey: "tyShow")
        #else
        let silent = false
        #endif
        let scene = TyScene(game: game, settings: settings, silent: silent)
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
            case .playing:
                if !Self.clean { hud }
                if isPaused { pause } else if game.isGameOver { over }
            }
        }
        .background(Color.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            LabGamepad.shared.claim("tableY", onA: { padA() }, onMenu: { if screen == .playing, !game.isGameOver { setPaused(!isPaused) } })
            scene.look.onBig = { t, s in show(t, s) }
            #if DEBUG
            TyRobot.startIfRequested(scene: scene, game: game) { screen = .playing }
            if TyRobot.mode == "guide" { showGuide = true }
            if TyRobot.mode == "pose", screen != .playing { screen = .playing; let p = UserDefaults.standard.string(forKey: "tyPose") ?? ""; scene.labPose(p == "pause" ? "last" : p); if p == "pause" { isPaused = true } }
            #endif
        }
        .onDisappear {
            LabGamepad.shared.release("tableY")
            scene.tape.sleep()
        }
        .onChange(of: settings.soundVolume) { _, _ in scene.applyVolume() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, screen == .playing, !game.isGameOver { setPaused(true) }
        }
        .sheet(isPresented: $showGuide) { TyGuideView() }
    }

    // MARK: Actions

    private func start() {
        headline = nil
        setPaused(false)
        scene.newGame()
        screen = .playing
        UserDefaults.standard.set(true, forKey: TyGame.playedKey)
    }
    private func toMenu() {
        screen = .menu
        isPaused = false
        headline = nil
        scene.toMenu()
    }
    private func setPaused(_ p: Bool) { isPaused = p; scene.isGamePaused = p }
    private func padA() {
        switch screen {
        case .menu: start()
        case .playing: if isPaused { setPaused(false) } else if game.isGameOver { start() }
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

    // MARK: The score and the plan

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
                    Text(game.score.formatted()).font(Self.serif(29)).monospacedDigit().foregroundStyle(Self.paper)
                        .lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                        .shadow(color: .black.opacity(0.8), radius: 5)
                    Group {
                        if let b = game.banner { Text(b).foregroundStyle(Self.gold) }
                        else { Text(game.phase == .thirteenth ? "THE THIRTEENTH HOUR  \(game.strikes) OF 13" : "NIGHT \(game.night)  \(game.title.uppercased())").foregroundStyle(Self.paper.opacity(0.75)) }
                    }
                    .font(Self.type(12, bold: true)).lineLimit(1).minimumScaleFactor(0.55).frame(height: 17).shadow(color: .black, radius: 3)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 3) { Image(systemName: "stopwatch"); Text("\(game.tries)") }.font(Self.type(15, bold: true))
                        .foregroundStyle(game.tries == 1 ? Self.red : Self.paper).accessibilityElement(children: .ignore).accessibilityLabel("\(game.tries) minutes left on the watch")
                    crewDots
                    if game.takeBackOn { Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .bold)).foregroundStyle(Self.gold).accessibilityLabel("Ball save on") }
                }
                .foregroundStyle(Self.paper).frame(width: 56, alignment: .trailing).padding(.top, 8)
            }
            .padding(.horizontal, 10)
            if game.phase == .heist { plan }
            if let h = headline {
                VStack(spacing: 2) {
                    Text(h.0).font(Self.serif(21, italic: true)).foregroundStyle(Self.gold)
                    if let s = h.1 { Text(s).font(Self.type(13)).foregroundStyle(Self.paper) }
                }
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 10))
                .padding(.top, 8).padding(.horizontal, 30).allowsHitTesting(false).transition(.opacity)
            }
            Spacer()
            if game.ballOnPlunger, !game.isGameOver, settings.tipsOn, game.minutesPlayed == 0 {
                Text("Pull down on the right to launch").font(Self.type(13)).foregroundStyle(Self.paper)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.6), in: Capsule())
                    .padding(.bottom, 20).allowsHitTesting(false)
            }
        }
        .frame(maxWidth: 620)
    }
    /// A dot for each of you in the building, in that one's colour; the last is the ball you're playing.
    private var crewDots: some View {
        HStack(spacing: 2.5) {
            ForEach(max(0, game.crew - 5)..<(game.crew + 1), id: \.self) { i in
                Circle().fill(Color(TyGhost.color(i))).frame(width: i == game.crew ? 8 : 5.5, height: i == game.crew ? 8 : 5.5)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(game.crew + 1) of you")
    }
    /// The night's jobs: a picture of each room, and how much of it is done this minute.
    private var plan: some View {
        HStack(spacing: 5) {
            ForEach(game.jobs) { j in chip(j) }
            Image(systemName: game.vaultOpen ? "lock.open.fill" : "lock.fill").font(.system(size: 12, weight: .bold))
                .foregroundStyle(game.vaultOpen ? Self.ice : Self.paper.opacity(0.5)).frame(width: 26, height: 25)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6)).accessibilityLabel(game.vaultOpen ? "Vault open" : "Vault locked")
        }
        .padding(.top, 3).allowsHitTesting(false)
    }
    private func chip(_ j: TyJob) -> some View {
        HStack(spacing: 3) {
            switch j.task {
            case .locks(let a, let b, _):
                Image(systemName: Self.icon(a)); Image(systemName: "key.fill").font(.system(size: 8)).foregroundStyle(Self.red); Image(systemName: Self.icon(b))
            case .hands(let s, let n):
                Image(systemName: Self.icon(s)); Text("\(j.isDone ? n : j.progress)/\(n)"); Image(systemName: "person.2.fill").font(.system(size: 8))
            case .timed(let s, let n, _, _):
                Image(systemName: Self.icon(s)); if n > 1 { Text("\(j.isDone ? n : j.progress)/\(n)") }; Image(systemName: "clock.fill").font(.system(size: 8)).foregroundStyle(Self.green)
            case .take(let s, let n):
                Image(systemName: Self.icon(s)); Text("\(j.isDone ? n : j.progress)/\(n)")
            }
        }
        .font(.system(size: 11.5, weight: .bold)).monospacedDigit().foregroundStyle(j.isDone ? Self.ink : Self.paper)
        .padding(.horizontal, 6).frame(height: 25)
        .background(j.isDone ? Self.green : Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .ignore).accessibilityLabel(j.line + (j.isDone ? ", done" : ""))
    }
    static func icon(_ s: TyShot) -> String {
        switch s {
        case .loopL: return "sun.max.fill"
        case .rampL: return "lightbulb.fill"
        case .alleyL: return "bird.fill"
        case .vault: return "lock.fill"
        case .alleyR: return "hourglass"
        case .rampR: return "metronome.fill"
        case .loopR: return "drop.fill"
        }
    }

    // MARK: Menu

    private var menu: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.05), .black.opacity(0.72)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                notice
                button("Play", prominent: true, action: start)
                button("How to Play") { showGuide = true }
                if game.highScore > 0 { Text("Best score  \(game.highScore.formatted())").font(Self.type(14)).foregroundStyle(Self.paper.opacity(0.8)) }
            }
            .padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 420)
        }
        .overlay(alignment: .topLeading) { back { onExit() } }
    }
    /// The museum's visitor sign, with the table's title.
    private var notice: some View {
        VStack(spacing: 6) {
            Text("THE MUSEUM OF CLOCKS PRESENTS").font(Self.type(10, bold: true)).tracking(2)
            Text("Second Hand").font(Self.serif(44)).padding(.vertical, -4)
            Rectangle().fill(Self.gold).frame(width: 120, height: 1)
            Text("Closed at night.\nPlease do not touch anything twice.").font(Self.type(13)).multilineTextAlignment(.center)
        }
        .foregroundStyle(Self.paper).padding(.horizontal, 26).padding(.vertical, 18)
        .background(Color(red: 0.04, green: 0.17, blue: 0.15).opacity(0.96), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Self.gold, lineWidth: 1).padding(5))
        .shadow(color: .black.opacity(0.6), radius: 14, y: 8).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }
    private func back(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) { Image(systemName: "chevron.left"); Text("Tables") }.font(Self.type(15, bold: true)).foregroundStyle(Self.paper)
                .padding(.horizontal, 13).frame(height: 44).background(.black.opacity(0.4), in: Capsule())
        }
        .padding(.leading, 14).padding(.top, 8).accessibilityLabel("Back to all tables")
    }

    // MARK: Cards

    private var pause: some View {
        card {
            Text("Paused").font(Self.serif(30))
            if !game.jobs.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Tonight, all in one minute").font(Self.type(12, bold: true)).foregroundStyle(Self.gold)
                    ForEach(game.jobs) { j in
                        HStack(alignment: .firstTextBaseline, spacing: 6) { Image(systemName: j.isDone ? "checkmark" : Self.icon(j.task.rooms[0])).font(.system(size: 11)).frame(width: 16); Text(j.line).font(Self.type(13)).fixedSize(horizontal: false, vertical: true) }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Image(systemName: "lock.fill").font(.system(size: 11)).frame(width: 16); Text("Then the vault").font(Self.type(13)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
            Text("The watch has run down").font(Self.serif(25, italic: true)).multilineTextAlignment(.center)
            Text(game.score.formatted()).font(Self.serif(34)).monospacedDigit().foregroundStyle(Self.gold).minimumScaleFactor(0.6).lineLimit(1)
            Text(game.isNewHighScore ? "Your best score yet" : "Best \(game.highScore.formatted())").font(Self.type(14)).foregroundStyle(Self.paper.opacity(0.8))
            Text("\(game.nightsDone) \(game.nightsDone == 1 ? "vault" : "vaults") emptied in \(game.minutesPlayed) \(game.minutesPlayed == 1 ? "minute" : "minutes")").font(Self.type(14))
            button("Play Again", prominent: true, action: start)
            button("Menu", action: toMenu)
        }
    }
    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 12, content: content).foregroundStyle(Self.paper).padding(26).frame(maxWidth: 310)
                .background(Color(red: 0.03, green: 0.11, blue: 0.10).opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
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
