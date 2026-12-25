// Runs Window Seat on the Mac with no simulator: the robot flat out, or a picture of any state.
//   ws_mac -tableWs sweep|play … | -tableWs pose -wsPose watch -wsAssets <dir> -wsLib x.metallib -wsOut a.png [-wsW 1320 -wsH 2868]
import SpriteKit
import Metal
import ImageIO
import UniformTypeIdentifiers
setvbuf(stdout, nil, _IOLBF, 0)
let d = UserDefaults.standard, dev = MTLCreateSystemDefaultDevice()!
MainActor.assumeIsolated {
    let game = WsGame(), scene = WsScene(game: game, settings: GameSettings(), silent: true)
    let sk = SKRenderer(device: dev); sk.scene = scene
    scene.didMove(to: SKView(frame: .zero))
    var clock = 1000.0
    func step() { clock += 1.0 / 120; autoreleasepool { sk.update(atTime: clock) } }
    if WsRobot.isRequested {
        WsRobot.startIfRequested(scene: scene, game: game) {}
        let cap = d.object(forKey: "wsMinutes") == nil ? 600 : d.double(forKey: "wsMinutes")
        while clock < 1000 + cap * 60 { step() }
        print("TIME CAP"); exit(1)
    }
    scene.isAttractMode = true
    let W = max(330, d.integer(forKey: "wsW") == 0 ? 1320 : d.integer(forKey: "wsW")), H = d.integer(forKey: "wsH") == 0 ? 2868 : d.integer(forKey: "wsH")
    let folder = URL(fileURLWithPath: d.string(forKey: "wsAssets")!)
    CTFontManagerRegisterFontsForURL(folder.appendingPathComponent("ws_oswald.ttf") as CFURL, .process, nil)
    let r = WsRenderer(device: dev, library: try! dev.makeLibrary(URL: URL(fileURLWithPath: d.string(forKey: "wsLib")!)), folder: folder, output: .bgra8Unorm)!
    let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false); td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
    let out = dev.makeTexture(descriptor: td)!, q = dev.makeCommandQueue()!
    for name in (d.string(forKey: "wsPose") ?? "watch").split(separator: ",").map(String.init) {
        for _ in 0..<5 { step() }
        scene.labPose(name)
        for i in 0..<3 {
            step()
            let cb = q.makeCommandBuffer()!, pd = MTLRenderPassDescriptor()
            pd.colorAttachments[0].texture = out; pd.colorAttachments[0].storeAction = .store
            var pic = scene.picture(dt: 1.0 / 60)
            for kv in (d.string(forKey: "wsParts") ?? "").split(separator: ",") { let q = kv.split(separator: "="); pic.parts[String(q[0])] = Float(q[1]) }
            r.draw(pic, into: pd, size: CGSize(width: W, height: H), commands: cb); cb.commit(); cb.waitUntilCompleted()
            if i == 2 { print(name, String(format: "GPU %.1f ms", (cb.gpuEndTime - cb.gpuStartTime) * 1000)) }
        }
        var px = [UInt8](repeating: 0, count: W * H * 4); out.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
        let c = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: (d.string(forKey: "wsOut") ?? ".") + "/\(name).jpg") as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.93] as CFDictionary); CGImageDestinationFinalize(dst)
    }
    exit(0)
}
