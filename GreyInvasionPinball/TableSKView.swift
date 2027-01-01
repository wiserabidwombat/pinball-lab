// iPad 60 Hz pacing (2026-10-26). On the iPad Air M3 (60 Hz, iOS 27.2) SpriteKit's own frame loop (SKView, and so
// SwiftUI's SpriteView) presented only 40 frames a second while the game updated 60 times: a known iOS 26/27 SpriteKit
// regression (Apple forums 800952, 815783, 821590), not load (Metal HUD: GPU 2.7 ms). Tested on the iPad: a bare scene
// with 400 shapes ran at exactly 40 through SKView and at a flat 60 through SKRenderer on our own timer. So on devices
// the tables are drawn by SKRenderer in a Metal view (SceneHostView); the Simulator keeps SKView, because the labs'
// screenshots go through SKView.texture(from:).
//
// What a scene needs from the host (RendererHostedScene): `hostView` stands in for `view` in the touch handlers,
// didMove(to:) is called once with a throwaway SKView so the table builds as before, and a `.resizeFill` scene is
// sized to the view in points (didChangeSize → refreshCamera, as SKView does).
import SwiftUI
import SpriteKit
import MetalKit
import QuartzCore

/// Lab fast-forward (Debug, Simulator only): launched with `-lab-fast N` (tools: FAST=N), the table is hosted by
/// SceneHostView and every drawn frame runs N updates of exactly 1/120 s on a clock of its own — the step devices use —
/// so a lab run goes N × 60 / 120 times real speed (N = 8: 4× real time, 8× the old half-speed 120 Hz pass). No
/// screenshots in this mode (they need SKView). 0 = off.
nonisolated enum LabFast {
    static let steps: Int = {
        #if DEBUG && targetEnvironment(simulator)
        guard let s = UserDefaults.standard.string(forKey: "lab-fast"), let n = Int(s) else { return 0 }
        return min(64, max(0, n))
        #else
        return 0
        #endif
    }()
    /// Zero-render headless stepping (`-lab-headless 1`): skips MTKView / Metal rendering and steps SKRenderer.update
    /// in a tight RunLoop batch loop (20–40× real time, never stalls on drawables).
    static let headless: Bool = {
        #if DEBUG && targetEnvironment(simulator)
        let s = UserDefaults.standard.string(forKey: "lab-headless") ?? ""
        return s == "1" || s.lowercased() == "true" || UserDefaults.standard.bool(forKey: "lab-headless")
        #else
        return false
        #endif
    }()
    /// 2026-12-23, tools/lab_replay_game.py --show (`-lab-show 1`): a lab game drawn on the screen in the same 1/120 s steps as
    /// headless, at real speed from `showFrom` seconds into the game (`-lab-from <s>`), as fast as it goes until then.
    static let show: Bool = {
        #if DEBUG && targetEnvironment(simulator)
        return UserDefaults.standard.string(forKey: "lab-show") == "1"
        #else
        return false
        #endif
    }()
    static let showFrom: Double = show ? UserDefaults.standard.double(forKey: "lab-from") : 0
    static var isOn: Bool { steps > 0 || headless || show }
    /// 2026-12-29, tools/lab_speed.py: headless, but stepped as SceneHostView steps on a device: `-lab-frames 60` (iPad) or
    /// 120 (iPhone) uneven frames a second, some dropped, each split into updates as there. The frames' times are made up
    /// (from -lab-frame-seed), not read from the Mac's clock: a busy Mac made single steps of 0.4 s. 0 = the labs' own even steps.
    static let frames: Double = {
        #if DEBUG && targetEnvironment(simulator)
        return min(120, max(0, UserDefaults.standard.double(forKey: "lab-frames")))
        #else
        return 0
        #endif
    }()
    /// `-lab-frame-spread 0.001`: hardly uneven and none dropped, only enough to send every ball another way (the check's control).
    static let spread: Double = UserDefaults.standard.object(forKey: "lab-frame-spread") == nil ? 0.3 : UserDefaults.standard.double(forKey: "lab-frame-spread")
    /// `-lab-size 820x1180`: the screen the headless table thinks it is on, in points.
    static let size: CGSize? = {
        #if DEBUG && targetEnvironment(simulator)
        let p = (UserDefaults.standard.string(forKey: "lab-size") ?? "").split(separator: "x").compactMap { Double($0) }
        return p.count == 2 && p[0] > 0 && p[1] > 0 ? CGSize(width: p[0], height: p[1]) : nil
        #else
        return nil
        #endif
    }()
}

/// A table scene that can be drawn by the SKRenderer host: `hostView` is the touch surface when `view` is nil.
@MainActor
protocol RendererHostedScene: SKScene {
    var hostView: UIView? { get set }
}

struct TableSKView: UIViewRepresentable {
    let scene: SKScene
    var preferredFramesPerSecond: Int

    /// Devices draw with SKRenderer (the iPad fix); the Simulator keeps SKView for the labs. "skUseSKView" = true
    /// forces SKView on a device (the pause card's debug "Loop" button; takes effect the next time a table opens).
    static var usesRenderer: Bool {
        #if targetEnvironment(simulator)
        return LabFast.isOn          // lab fast-forward runs on the renderer host; otherwise SKView for the labs
        #else
        return !UserDefaults.standard.bool(forKey: "skUseSKView")
        #endif
    }

    func makeUIView(context: Context) -> UIView {
        #if DEBUG && targetEnvironment(simulator)
        if LabFast.headless {
            return HeadlessLabView(scene: scene)
        }
        #endif
        if Self.usesRenderer {
            return SceneHostView(scene: scene, preferredFramesPerSecond: preferredFramesPerSecond)
        }
        let view = SKView(frame: .zero)
        view.preferredFramesPerSecond = preferredFramesPerSecond
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if let host = view as? SceneHostView {
            if host.preferredFramesPerSecond != preferredFramesPerSecond {
                host.preferredFramesPerSecond = preferredFramesPerSecond
            }
        } else if let skView = view as? SKView {
            if skView.preferredFramesPerSecond != preferredFramesPerSecond {
                skView.preferredFramesPerSecond = preferredFramesPerSecond
            }
            if skView.scene !== scene { skView.presentScene(scene) }
        }
    }
}

/// Draws an SKScene with SKRenderer into a Metal view on MTKView's display link, bypassing SKView's frame loop.
/// Touches are forwarded to the scene, which reads them against `hostView`.
final class SceneHostView: MTKView, MTKViewDelegate {
    private let renderer: SKRenderer
    private let queue: MTLCommandQueue
    private let skScene: SKScene

    init(scene: SKScene, preferredFramesPerSecond fps: Int) {
        let dev = MTLCreateSystemDefaultDevice()!
        renderer = SKRenderer(device: dev)
        queue = dev.makeCommandQueue()!
        skScene = scene
        super.init(frame: .zero, device: dev)
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float_stencil8   // SKRenderer draws with a stencil (masks, crop nodes)
        framebufferOnly = true
        preferredFramesPerSecond = fps
        isPaused = false
        enableSetNeedsDisplay = false
        isMultipleTouchEnabled = true
        isUserInteractionEnabled = !LabFast.show           // a tap would flip a flipper and change the replayed game
        let bg = scene.backgroundColor
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        bg.getRed(&r, green: &g, blue: &b, alpha: &a)
        clearColor = MTLClearColor(red: Double(r), green: Double(g), blue: Double(b), alpha: 1)
        delegate = self

        (scene as? RendererHostedScene)?.hostView = self
        renderer.scene = scene
        scene.didMove(to: SKView(frame: .zero))      // builds the table once (the scenes guard on isBuilt)
    }

    required init(coder: NSCoder) { fatalError() }

    private func fitScene() {
        guard skScene.scaleMode == .resizeFill, bounds.width > 0, skScene.size != bounds.size else { return }
        skScene.size = bounds.size          // points, like SKView's .resizeFill (fires didChangeSize)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        fitScene()
    }

    /// When the last update ran (nil before the first frame).
    private var lastUpdate: CFTimeInterval?
    /// 2026-11-08 (Aaron on Table 06: stray lines across the screen, red stripes, a grey square round the ball; gone with
    /// SKView, back with SKRenderer): frames were committed without waiting, so the next update could rewrite SpriteKit's
    /// geometry (Table 06's grey box is all SKShapeNodes, many changing every frame) while the GPU was still drawing the
    /// last frame from it. One frame in flight: each draw waits until the previous command buffer has completed.
    private let frameInFlight = DispatchSemaphore(value: 1)
    /// 2026-11-06 (Aaron: "Let's fix Cthulhu at 60hz"): SpriteKit steps physics once per update, so a 60 Hz screen took
    /// 16.7 ms physics steps where the tables were designed and tuned on 8.3 ms ones. That changed shots: on Cthulhu the
    /// upper flipper's Lagoon window shrank from ~11 pt to ~4 pt, its sigil and eye shots mostly missed, and the Ritual
    /// (five candles, two of them upper-flipper shots) almost never reached the Awakening at 60 Hz (robots: 1 of 6
    /// Rituals vs 11 of 14). So a long frame is now split into updates of at most 1/120 s: a 60 Hz screen runs two
    /// physics steps per drawn frame and plays exactly like a 120 Hz one (and the 60 Hz flip assists, which only act on
    /// steps over 1/90 s, stay off). Capped at 4 updates, so a long hitch doesn't snowball.
    private static let maxStep: CFTimeInterval = 1.0 / 120
    private static let maxUpdatesPerFrame = 4
    /// Lab fast-forward: the clock the fixed steps run on (never the wall clock).
    private var fastClock: CFTimeInterval = 1000

    func draw(in view: MTKView) {
        frameInFlight.wait()
        guard bounds.width > 0, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let cb = queue.makeCommandBuffer() else { frameInFlight.signal(); return }
        cb.addCompletedHandler { @Sendable [frameInFlight] _ in frameInFlight.signal() }   // runs off the main thread
        fitScene()
        let now = CACurrentMediaTime()
        #if DEBUG && targetEnvironment(simulator)
        if LabFast.show { showSteps(now) }
        #endif
        if LabFast.show {
            // stepped above
        } else if LabFast.isOn {
            // Lab fast-forward: N updates of exactly 1/120 s per drawn frame, whatever the wall clock says.
            for _ in 0..<LabFast.steps {
                fastClock += Self.maxStep
                renderer.update(atTime: fastClock)
            }
        } else {
            if let last = lastUpdate, now > last {
                // 120 Hz: 8.3 ms → 1 update. 60 Hz: 16.7 ms → 2. The 0.3 of slack keeps ProMotion's uneven frames (up
                // to ~10.8 ms) at one update, so 120 Hz devices play exactly as before.
                let n = min(max(Int(((now - last) / Self.maxStep - 0.3).rounded(.up)), 1), Self.maxUpdatesPerFrame)
                for i in 1..<n { renderer.update(atTime: last + (now - last) * Double(i) / Double(n)) }
            }
            renderer.update(atTime: now)                     // update, actions, physics, didFinishUpdate
        }
        lastUpdate = now
        renderer.render(withViewport: CGRect(origin: .zero, size: drawableSize),
                        commandBuffer: cb, renderPassDescriptor: pass)
        cb.present(drawable)
        cb.commit()
    }

    #if DEBUG && targetEnvironment(simulator)
    /// A shown replay: HeadlessLabView's steps (from the game's first, memory freed after each), as many as the time that
    /// has passed; before `showFrom`, as many as fit in the frame.
    private func showSteps(_ now: CFTimeInterval) {
        guard PlayLab.hasBegun, !skScene.isPaused else { return }
        let step = {
            self.fastClock += Self.maxStep
            autoreleasepool { self.renderer.update(atTime: self.fastClock) }
        }
        let deadline = now + 0.05
        while PlayLab.gameSeconds < LabFast.showFrom {
            step()
            if CACurrentMediaTime() >= deadline { return }
        }
        for _ in 0..<min(Self.maxUpdatesPerFrame, Int(((now - (lastUpdate ?? now)) / Self.maxStep).rounded())) { step() }
    }
    #endif

    // MARK: Touches → the scene

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        skScene.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        skScene.touchesMoved(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        skScene.touchesEnded(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        skScene.touchesCancelled(touches, with: event)
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Zero-render lab host (`-lab-headless 1`): drives SpriteKit physics via SKRenderer.update(atTime:) in tight
/// fixed 1/120 s batches without Metal drawables or vsync throttling, while yielding to MainActor every ~12 ms
/// so SwiftUI's .onAppear launch tasks and exit() run immediately.
final class HeadlessLabView: UIView {
    private let renderer: SKRenderer
    private let skScene: SKScene
    private var timer: Timer?
    private var fastClock: CFTimeInterval = 1000
    private static let fixedStep: CFTimeInterval = 1.0 / 120
    private static let maxBatchSteps = 128
    private static let tickBudgetSeconds: CFTimeInterval = 0.012

    init(scene: SKScene) {
        let dev = MTLCreateSystemDefaultDevice()!
        renderer = SKRenderer(device: dev)
        skScene = scene
        super.init(frame: .zero)
        backgroundColor = .black
        (scene as? RendererHostedScene)?.hostView = self
        if LabFast.frames > 0 || LabFast.size != nil {
            atexit { print(String(format: "LAB SPEED %.1f s played, %d updates, longest %.1f ms, screen %.0fx%.0f", HeadlessLabView.played, HeadlessLabView.updates, HeadlessLabView.longest * 1000, HeadlessLabView.width, HeadlessLabView.height)) }
        }
        renderer.scene = scene
        scene.didMove(to: SKView(frame: .zero))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit(LabFast.size ?? bounds.size)
    }

    private func fit(_ screen: CGSize) {
        guard skScene.scaleMode == .resizeFill, screen.width > 0, skScene.size != screen else { return }
        skScene.size = screen
        // Nothing is ever drawn here, so SpriteKit takes the screen for 0 × 0 and would shrink the scene to it at the next update.
        if LabFast.size != nil { skScene.scaleMode = .aspectFit }
    }

    /// How long the table has played, for tools/lab_speed.py; said when the app quits.
    nonisolated(unsafe) private static var played = 0.0, updates = 0, longest = 0.0, width = 0.0, height = 0.0

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            if let screen = LabFast.size { fit(screen) }      // on the Mac no window is on the screen and nothing is laid out
            startStepping()
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    private func startStepping() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.001, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepBatch() }
        }
    }

    private func stepBatch() {
        guard !skScene.isPaused else { return }
        // A Play Lab run steps from its first game on: the frames before it depended on how fast the app launched.
        if PlayLab.launchTable != nil, !PlayLab.hasBegun { return }
        (Self.width, Self.height) = (skScene.size.width, skScene.size.height)
        let deadline = CACurrentMediaTime() + Self.tickBudgetSeconds
        if LabFast.frames > 0 {
            repeat { deviceFrame() } while !skScene.isPaused && CACurrentMediaTime() < deadline
            return
        }
        // Lab.batch: steps per timer tick (testing that a run doesn't depend on how fast the Mac is).
        for _ in 0..<max(1, Int(LabOverrides.cg("Lab.batch", CGFloat(Self.maxBatchSteps)))) {
            fastClock += Self.fixedStep
            Self.played += Self.fixedStep
            Self.updates += 1
            // Memory is freed after every step, not when the timer tick ends: how many steps fit in a tick depends on the
            // Mac's load, and a removed ball's body freed later moved the addresses of the bodies made after it, which
            // changes the physics (tools/lab_fixed_physics.cpp).
            autoreleasepool { renderer.update(atTime: fastClock) }
            if skScene.isPaused || CACurrentMediaTime() >= deadline { break }
        }
    }

    /// One frame as SceneHostView.draw plays it: the time since the last one in updates of at most 1/120 s, four at most.
    /// A frame comes up to 15% of its length early or late (ProMotion's 8.3 ms ones up to 10.8), and 1 in 500 is dropped.
    private var frameCount = 0.0, lastFrame = 1000.0
    private var luck = UInt64(truncatingIfNeeded: UserDefaults.standard.integer(forKey: "lab-frame-seed")) &+ 0x9E37_79B9_7F4A_7C15
    private func deviceFrame() {
        func chance() -> Double {
            luck ^= luck << 13; luck ^= luck >> 7; luck ^= luck << 17
            return Double(luck >> 11) / Double(1 << 53)
        }
        frameCount += chance() < 0.002 && LabFast.spread > 0.1 ? 2 : 1
        let last = lastFrame, now = 1000 + (frameCount + LabFast.spread * (chance() - 0.5)) / LabFast.frames
        lastFrame = now
        let n = min(max(Int(((now - last) / Self.fixedStep - 0.3).rounded(.up)), 1), 4)
        for i in 1...n { autoreleasepool { renderer.update(atTime: i == n ? now : last + (now - last) * Double(i) / Double(n)) } }
        Self.played += now - last
        Self.updates += n
        Self.longest = max(Self.longest, (now - last) / Double(n))
    }
}
#endif

#if DEBUG
/// The pacing test (pause card): a bare scene, one ball plus `load` drifting shapes, drawn by either loop.
/// iPad Air M3: 400 shapes ran at 40 fps through SKView and 60 through SKRenderer.
final class BlankPacingScene: SKScene {
    private let ball = SKShapeNode(circleOfRadius: 18)
    private var velocity = CGVector(dx: 520, dy: 380)
    private var last: TimeInterval?
    private var extras: [(SKShapeNode, CGVector)] = []

    init(load: Int, title: String) {
        super.init(size: CGSize(width: 400, height: 800))
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = SKColor(white: 0.12, alpha: 1)
        ball.fillColor = .white
        ball.strokeColor = .clear
        addChild(ball)
        for i in 0..<load {
            let n = SKShapeNode(rectOf: CGSize(width: 10, height: 10), cornerRadius: 2)
            n.fillColor = SKColor(hue: CGFloat(i % 12) / 12, saturation: 0.6, brightness: 0.8, alpha: 1)
            n.strokeColor = .clear
            n.position = CGPoint(x: CGFloat(i % 20) * 18 - 180, y: CGFloat(i / 20) * 18 - 300)
            addChild(n)
            extras.append((n, CGVector(dx: CGFloat((i * 37) % 200) - 100, dy: CGFloat((i * 53) % 200) - 100)))
        }
        let hint = SKLabelNode(text: "Pacing test · \(title) · \(load) shapes · tap to close")
        hint.fontName = "Menlo"
        hint.fontSize = 16
        hint.fontColor = SKColor(white: 0.7, alpha: 1)
        hint.name = "hint"
        addChild(hint)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func update(_ currentTime: TimeInterval) {
        let dt = CGFloat(min(currentTime - (last ?? currentTime), 1.0 / 30))
        last = currentTime
        var p = ball.position
        p.x += velocity.dx * dt
        p.y += velocity.dy * dt
        let hx = size.width / 2 - 18, hy = size.height / 2 - 18
        if abs(p.x) > hx { velocity.dx = -velocity.dx; p.x = max(-hx, min(hx, p.x)) }
        if abs(p.y) > hy { velocity.dy = -velocity.dy; p.y = max(-hy, min(hy, p.y)) }
        ball.position = p
        for (n, v) in extras {
            var q = n.position
            q.x += v.dx * dt; q.y += v.dy * dt
            if q.x < -hx { q.x += 2 * hx } else if q.x > hx { q.x -= 2 * hx }
            if q.y < -hy { q.y += 2 * hy } else if q.y > hy { q.y -= 2 * hy }
            n.position = q
        }
        childNode(withName: "hint")?.position = CGPoint(x: 0, y: -size.height / 2 + 60)
    }
}

/// The pacing test's view: the loop is chosen explicitly, whatever TableSKView would pick.
struct PacingTestView: UIViewRepresentable {
    let scene: SKScene
    let useRenderer: Bool

    func makeUIView(context: Context) -> UIView {
        if useRenderer { return SceneHostView(scene: scene, preferredFramesPerSecond: DisplayRate.max) }
        let view = SKView(frame: .zero)
        view.preferredFramesPerSecond = DisplayRate.max
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
#endif
