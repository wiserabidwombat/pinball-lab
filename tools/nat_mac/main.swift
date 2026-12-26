// Runs The Naturalist on the Mac with no Simulator: the robot flat out, or pictures of any state.
//   nat_mac -tableNat sweep|play …       (NatRobot.swift)
//   nat_mac -natPose menu,chase,… -natOut <dir> [-natW 1320 -natH 2868]      (NatPoses in this file)
import SpriteKit
import Metal
import ImageIO
import UniformTypeIdentifiers
setvbuf(stdout, nil, _IOLBF, 0)
let d = UserDefaults.standard, dev = MTLCreateSystemDefaultDevice()!
MainActor.assumeIsolated {
    NatGame.isTesting = true
    let journal = FieldJournal(saves: false)
    let share = d.double(forKey: "natFull")                         // a journal that is part full already
    if share > 0 { for c in journal.roster.filter({ !$0.isLegendary }).prefix(Int(Double(journal.roster.count) * share)) { journal.record(c) } }
    if let pals = d.string(forKey: "natPals") {                     // companions for the robot: ids with commas
        for c in journal.roster { journal.record(c) }
        _ = journal.complete(.ten); _ = journal.complete(.twenty)
        for id in pals.split(separator: ",") { if let c = journal.creature(String(id)) { journal.toggleCompanion(c) } }
        for g in d.string(forKey: "natGoals") == nil ? [] : ResearchGoal.allCases { _ = journal.complete(g) }
    }
    let settings = GameSettings()
    let game = NatGame(journal: journal), scene = NatTableScene(game: game, settings: settings, silent: true)
    let sk = SKRenderer(device: dev)
    let W = d.integer(forKey: "natW") == 0 ? 1320 : d.integer(forKey: "natW"), H = d.integer(forKey: "natH") == 0 ? 2868 : d.integer(forKey: "natH")
    let k = d.double(forKey: "natScale") == 0 ? 3.0 : d.double(forKey: "natScale")
    scene.size = CGSize(width: Double(W) / k, height: Double(H) / k)
    sk.scene = scene
    scene.didMove(to: SKView(frame: .zero))
    var clock = 1000.0
    func step() { clock += 1.0 / 120; autoreleasepool { sk.update(atTime: clock) } }
    let q = dev.makeCommandQueue()!
    let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false); td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
    let zd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float_stencil8, width: W, height: H, mipmapped: false); zd.usage = .renderTarget; zd.storageMode = .private
    let out = dev.makeTexture(descriptor: td)!, z = dev.makeTexture(descriptor: zd)!
    func draw() -> Double {
        let cb = q.makeCommandBuffer()!, pd = MTLRenderPassDescriptor()
        pd.colorAttachments[0].texture = out; pd.colorAttachments[0].loadAction = .clear; pd.colorAttachments[0].storeAction = .store
        pd.depthAttachment.texture = z; pd.stencilAttachment.texture = z
        sk.render(withViewport: CGRect(x: 0, y: 0, width: W, height: H), commandBuffer: cb, renderPassDescriptor: pd)
        cb.commit(); cb.waitUntilCompleted()
        return (cb.gpuEndTime - cb.gpuStartTime) * 1000
    }
    func save(_ name: String) {
        var px = [UInt8](repeating: 0, count: W * H * 4); out.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
        let c = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: (d.string(forKey: "natOut") ?? ".") + "/\(name).jpg") as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary); CGImageDestinationFinalize(dst)
    }
    if NatRobot.isRequested {
        NatRobot.startIfRequested(scene: scene, game: game)
        let cap = d.object(forKey: "natMinutes") == nil ? 600 : d.double(forKey: "natMinutes")
        // -natFilm 1: what a player sees round every cave shot of a real game; the third one is pictured (needs -natOut)
        let film = d.bool(forKey: "natFilm")
        var opened: Double?, shots = 0, pictures: [Double] = []
        while clock < 1000 + cap * 60 {
            step()
            guard film else { continue }
            if opened == nil, scene.look.caveOpen > 0.5 {
                opened = clock; shots += 1
                if shots == 3 { pictures = [0.1, 0.6, 1.5, 3, 5, 6, 7, 8.5].map { clock + $0 } }
            } else if let o = opened, scene.look.caveOpen < 0.5 { print(String(format: "CAVE open %.1f s", clock - o)); opened = nil }
            if let p = pictures.first, clock >= p { pictures.removeFirst(); _ = draw(); _ = draw(); save("film-\(8 - pictures.count)") }
        }
        print("TIME CAP"); exit(1)
    }
    for name in (d.string(forKey: "natPose") ?? "menu").split(separator: ",").map(String.init) {
        NatPoses.set(name, scene, game, settings, step)
        for i in 0..<3 {
            step()
            let ms = draw()
            if i == 2 { print(name, String(format: "GPU %.1f ms", ms)) }
        }
        save(name)
    }
    exit(0)
}
