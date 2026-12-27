// Window Seat's screen: steps the invisible SpriteKit scene (physics and rules) and draws the frame with WsRenderer.
import SwiftUI
import SpriteKit
import MetalKit
import QuartzCore

struct WsStage: UIViewRepresentable {
    let scene: WsScene
    func makeUIView(context: Context) -> UIView {
        #if DEBUG && targetEnvironment(simulator)
        if LabFast.headless { return HeadlessLabView(scene: scene) }
        #endif
        return WsHostView(scene: scene)
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

final class WsHostView: MTKView, MTKViewDelegate {
    private let stepper: SKRenderer
    private let queue: MTLCommandQueue
    private let table: WsScene
    private var renderer: WsRenderer?
    private let highlight = BallHighlight.current      // Settings: ball highlight
    private let dimming = Float(ArtDimming.current.amount)      // Settings: dim the table art
    private let frameInFlight = DispatchSemaphore(value: 2)
    private var lastUpdate: CFTimeInterval?, lastDraw: CFTimeInterval?
    /// Physics always steps at most 1/120 s, like the other tables (SceneHostView), so 60 Hz screens play the same.
    private static let maxStep: CFTimeInterval = 1.0 / 120, maxUpdates = 4
    #if DEBUG
    /// Frames per second and GPU time, for the pause card.
    static var pace = ""
    private var paceFrames = 0, paceStart = 0.0
    nonisolated(unsafe) private static var gpu = 0.0
    #endif

    init(scene: WsScene) {
        let dev = MTLCreateSystemDefaultDevice()!
        stepper = SKRenderer(device: dev)
        queue = dev.makeCommandQueue()!
        table = scene
        super.init(frame: .zero, device: dev)
        colorPixelFormat = .bgra8Unorm
        framebufferOnly = true
        preferredFramesPerSecond = DisplayRate.max
        isMultipleTouchEnabled = true
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        WsFont.register()
        if let lib = dev.makeDefaultLibrary(), let u = Bundle.main.url(forResource: "ws_light", withExtension: "json") {
            renderer = WsRenderer(device: dev, library: lib, folder: u.deletingLastPathComponent(), output: colorPixelFormat)
        }
        if renderer == nil { print("Window Seat: no renderer") }
        delegate = self
        scene.hostView = self
        stepper.scene = scene
        scene.didMove(to: SKView(frame: .zero))
    }
    required init(coder: NSCoder) { fatalError() }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        frameInFlight.wait()
        guard bounds.width > 0, let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let cb = queue.makeCommandBuffer() else { frameInFlight.signal(); return }
        cb.addCompletedHandler { @Sendable [frameInFlight] b in
            #if DEBUG
            WsHostView.gpu = (b.gpuEndTime - b.gpuStartTime) * 1000
            #endif
            frameInFlight.signal()
        }
        let now = CACurrentMediaTime()
        if let last = lastUpdate, now > last {
            let n = min(max(Int(((now - last) / Self.maxStep - 0.3).rounded(.up)), 1), Self.maxUpdates)
            for i in 1..<n { stepper.update(atTime: last + (now - last) * Double(i) / Double(n)) }
        }
        stepper.update(atTime: now)
        lastUpdate = now
        let dt = min(1.0 / 20, max(0, now - (lastDraw ?? now)))
        lastDraw = now
        var picture = table.picture(dt: dt)
        if highlight != .off { picture.ring = highlight.rgb }
        picture.dim = dimming
        renderer?.draw(picture, into: pass, size: drawableSize, commands: cb)
        cb.present(drawable)
        cb.commit()
        #if DEBUG
        paceFrames += 1
        if now - paceStart > 1 { Self.pace = String(format: "%.0f fps, GPU %.1f ms", Double(paceFrames) / (now - paceStart), Self.gpu); paceStart = now; paceFrames = 0 }
        #endif
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { table.touchesBegan(touches, with: event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { table.touchesMoved(touches, with: event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { table.touchesEnded(touches, with: event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { table.touchesCancelled(touches, with: event) }
}

/// The table's own lettering, registered when it's first needed.
enum WsFont {
    private static let once: Void = {
        for n in ["ws_oswald", "ws_yellowtail", "ws_leaguegothic"] {
            if let u = Bundle.main.url(forResource: n, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
        }
    }()
    static func register() { _ = once }
    static func sign(_ s: CGFloat) -> Font { register(); return .custom("Yellowtail-Regular", size: s) }
    static func caps(_ s: CGFloat) -> Font { register(); return .custom("WsOswald-SemiBold", size: s) }
}
