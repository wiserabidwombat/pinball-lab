// Window Seat: the picture. The machine was modelled and path traced in Blender, once for every lamp in it
// (tools/ws_render.py). Here those pictures are added up, each in the colour and strength its lamp has at this moment,
// and the ball is ray traced into the result. No SpriteKit and no UIKit in here, so tools can run it on the Mac too.
import Metal
import simd
import CoreGraphics
import CoreText
import Foundation
import Compression

/// Everything the renderer needs to know about one frame.
struct WsPicture {
    /// Lamp by lamp, linear colour. Names as in ws_light.json: amb, gi, gi2, w0…w5, b0…, the playfield lamps, …
    var lamps: [String: SIMD3<Float>] = [:]
    struct Ball { var at: SIMD3<Float>; var was: SIMD3<Float>; var onRamp: Bool }
    var balls: [Ball] = []
    var dim: Float = 0                      // Settings: dim the table art, 0 … 1
    var ring: SIMD3<Float>?                 // Settings: ball highlight, the ring's sRGB colour (nil = off)
    /// Moving parts, 0 at rest … 1 all the way: flipL, flipR, plunger, spin (half a turn), ring0…2, slingL, slingR.
    var parts: [String: Float] = [:]
    var flipL: SIMD4<Float> = .zero, flipR: SIMD4<Float> = .zero       // pivot, direction
    /// Who's at each window: the drawing to show, and how solid it is.
    var people: [(frame: Int, solid: Float)] = Array(repeating: (0, 1), count: 6)
    var drums = [Float](repeating: 0, count: 8)
    var words: (String, String) = ("", ""), wordsColor = SIMD3<Float>(1.0, 0.42, 0.06), wordsLight: Float = 1
    var room = SIMD3<Float>(repeating: 0.6), exposure: Float = 1.15, flash = SIMD3<Float>(repeating: 0)
    var torch = SIMD4<Float>(0, 0, 150, 0)
    var fade: Float = 1, shake = SIMD2<Float>(0, 0), time: Float = 0
}

private struct WsManifest: Decodable {
    struct Tex: Decodable { let n: String, l: Int, x: Int, y: Int, w: Int, h: Int, s: Float, b: Int, o: Int, c: Int, r: String?, k: Int? }
    struct Depth: Decodable { let w: Int, h: Int, o: Int, c: Int }
    let size: [Int], regions: [String: [Int]], depthA: Depth, depthB: Depth, tex: [Tex]
}

/// The shader's structs, laid out as in WsShaders.metal.
private struct FrameData {
    var view = SIMD4<Float>(), cam = SIMD4<Float>(), tilt = SIMD4<Float>(), room = SIMD4<Float>(), flash = SIMD4<Float>(), facade = SIMD4<Float>()
    var size = SIMD4<Float>(), fade = SIMD4<Float>(), torch = SIMD4<Float>()
    var box: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
        = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    var gone: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (.zero, .zero, .zero)
    var dim = SIMD4<Float>()
}
private struct BallData { var at = SIMD4<Float>(), was = SIMD4<Float>() }
private struct QuadData {
    var rect = SIMD4<Float>(), color = SIMD4<Float>(repeating: 1), more = SIMD4<Float>(), h0 = SIMD4<Float>(), h1 = SIMD4<Float>(), h2 = SIMD4<Float>()
}
private struct FlipData { var left = SIMD4<Float>(), right = SIMD4<Float>() }

final class WsRenderer {
    private struct Pic { let texture: MTLTexture; let rect: SIMD4<Float>; let scale: Float; let layer: Int; let part: Int; let step: Int; let holes: Int }
    let device: MTLDevice
    private var pics: [(name: String, pics: [Pic])] = []
    private var alpha: Pic!, people: MTLTexture!, digits: MTLTexture!
    private var wordTextures: [String: MTLTexture] = [:], wordOrder: [String] = []
    private var depthA: MTLTexture!, depthB: MTLTexture!
    private var partNames: [String] = [], partSteps: [Int] = [], partBoxes: [SIMD4<Float>] = []
    private let light, window, base, over, ball, drum, glass, lens, ring: MTLRenderPipelineState
    private var lit: MTLTexture!, litOver: MTLTexture!, frame: MTLTexture!
    private var frameData = FrameData()
    private var lastLit = 0, lastSize = SIMD2<Int>(0, 0)
    private var windowQuads: [QuadData] = [], drumQuads: [QuadData] = [], glassQuad = QuadData()
    private(set) var litPasses = 0

    static let maxBalls = 6

    init?(device: MTLDevice, library: MTLLibrary, folder: URL, output: MTLPixelFormat) {
        self.device = device
        func pipe(_ v: String, _ f: String, _ format: MTLPixelFormat, _ blend: (MTLBlendFactor, MTLBlendFactor)?) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: v); d.fragmentFunction = library.makeFunction(name: f)
            let c = d.colorAttachments[0]!
            c.pixelFormat = format
            if let (s, t) = blend {
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = s; c.destinationRGBBlendFactor = t; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .one
            }
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        guard let a = pipe("ws_quad", "ws_light", .rgba16Float, (.one, .one)), let b = pipe("ws_quad", "ws_window", .rgba16Float, (.one, .one)),
              let c = pipe("ws_quad", "ws_base", .rgba16Float, nil), let d = pipe("ws_quad", "ws_over", .rgba16Float, (.one, .oneMinusSourceAlpha)),
              let e = pipe("ws_quad", "ws_ball", .rgba16Float, (.one, .oneMinusSourceAlpha)), let g = pipe("ws_quad", "ws_drum", .rgba16Float, (.zero, .sourceColor)),
              let h = pipe("ws_quad", "ws_glass", .rgba16Float, (.one, .one)), let i = pipe("ws_full", "ws_lens", output, nil),
              let j = pipe("ws_quad", "ws_ring", output, (.one, .oneMinusSourceAlpha)) else { return nil }
        (light, window, base, over, ball, drum, glass, lens, ring) = (a, b, c, d, e, g, h, i, j)
        guard load(folder) else { return nil }
        buildFixed()
    }

    // MARK: - Loading

    private func load(_ folder: URL) -> Bool {
        guard let j = try? Data(contentsOf: folder.appendingPathComponent("ws_light.json")), let m = try? JSONDecoder().decode(WsManifest.self, from: j),
              let bin = Self.unpack(folder.appendingPathComponent("ws_light.xzc")) else { return false }
        let W = Float(m.size[0]), H = Float(m.size[1])
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> SIMD4<Float> { SIMD4((Float(x) - W / 2) / H, Float(y) / H, Float(w) / H, Float(h) / H) }
        partNames = m.regions.keys.sorted()
        partSteps = partNames.map { m.regions[$0]![4] }
        partBoxes = partNames.map { let r = m.regions[$0]!; return rect(r[0], r[1], r[2], r[3]) }
        // which boxes each lamp has pictures for
        var holes: [String: Int] = [:]
        for t in m.tex { if let r = t.r, let i = partNames.firstIndex(of: r) { holes[t.n, default: 0] |= 1 << i } }
        var byName: [String: [Pic]] = [:]
        for t in m.tex {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: t.b == 5 ? .astc_5x5_ldr : t.b == 8 ? .astc_8x8_ldr : .astc_6x6_ldr, width: t.w, height: t.h, mipmapped: false)
            d.usage = .shaderRead
            guard let tex = device.makeTexture(descriptor: d) else { return false }
            bin.withUnsafeBytes { p in
                tex.replace(region: MTLRegionMake2D(0, 0, t.w, t.h), mipmapLevel: 0, withBytes: p.baseAddress! + t.o, bytesPerRow: (t.w + t.b - 1) / t.b * 16)
            }
            let part = t.r.flatMap { partNames.firstIndex(of: $0) } ?? -1
            let pic = Pic(texture: tex, rect: rect(t.x, t.y, t.w, t.h), scale: t.s, layer: t.l, part: part, step: t.k ?? 0, holes: t.l == 0 ? holes[t.n] ?? 0 : 0)
            switch t.n {
            case "alpha": alpha = pic
            case "people": people = tex
            default: byName[t.n, default: []].append(pic)
            }
        }
        pics = byName.keys.sorted().map { ($0, byName[$0]!) }
        guard alpha != nil, people != nil, let a = depth(bin, m.depthA), let b = depth(bin, m.depthB) else { return false }
        depthA = a; depthB = b
        return true
    }
    /// The light file, from tools/shrink_assets.py: its full size, the piece size and the piece count, then each piece's packed
    /// size, then the pieces (LZMA). The pieces are unpacked side by side, so the table still opens quickly.
    nonisolated private static func unpack(_ url: URL) -> Data? {
        guard let file = try? Data(contentsOf: url, options: .alwaysMapped), file.count > 12 else { return nil }
        func word(_ i: Int) -> Int { file.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self))) } }
        let size = word(0), piece = word(1), count = word(2)
        guard size > 0, piece > 0, count == (size + piece - 1) / piece, file.count >= 12 + count * 4 else { return nil }
        let sizes = (0..<count).map { word(3 + $0) }
        let starts = (0..<count).map { 12 + count * 4 + sizes[..<$0].reduce(0, +) }
        guard 12 + count * 4 + sizes.reduce(0, +) <= file.count else { return nil }
        let out = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        let good = UnsafeMutablePointer<Bool>.allocate(capacity: count)
        defer { good.deallocate() }
        file.withUnsafeBytes { p in
            nonisolated(unsafe) let src = p.bindMemory(to: UInt8.self).baseAddress!, out = out, good = good
            DispatchQueue.concurrentPerform(iterations: count) { i in
                let n = min(piece, size - i * piece)
                good[i] = compression_decode_buffer(out + i * piece, n, src + starts[i], sizes[i], nil, COMPRESSION_LZMA) == n
            }
        }
        guard (0..<count).allSatisfy({ good[$0] }) else { out.deallocate(); return nil }
        return Data(bytesNoCopy: out, count: size, deallocator: .custom { p, _ in p.deallocate() })
    }
    /// Depth pictures: 16 bits a pixel, deflated.
    private func depth(_ bin: Data, _ d: WsManifest.Depth) -> MTLTexture? {
        let n = d.w * d.h * 2
        var raw = [UInt8](repeating: 0, count: n)
        let got = bin.withUnsafeBytes { p in compression_decode_buffer(&raw, n, p.bindMemory(to: UInt8.self).baseAddress! + d.o, d.c, nil, COMPRESSION_ZLIB) }
        guard got == n else { return nil }
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Unorm, width: d.w, height: d.h, mipmapped: false)
        t.usage = .shaderRead
        let tex = device.makeTexture(descriptor: t)
        tex?.replace(region: MTLRegionMake2D(0, 0, d.w, d.h), mipmapLevel: 0, withBytes: raw, bytesPerRow: d.w * 2)
        return tex
    }

    // MARK: - Where things are

    /// World point -> canvas (x from the middle, y down from the top, both in canvas heights) and how far away it is.
    static func canvas(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SIMD3<Float> {
        typealias L = WsLayout
        let dx = x - L.camera.x, dy = y - L.camera.y, dz = z - L.camera.z
        let f = dy * sin(L.tilt) - dz * cos(L.tilt), up = dy * cos(L.tilt) + dz * sin(L.tilt), k = 0.5 / tan(L.fovY / 2) / f
        return SIMD3(Float(dx * k), Float(0.5 - up * k), Float(f))
    }
    private static func facade(_ x: CGFloat, _ t: CGFloat, _ out: CGFloat) -> SIMD3<Float> {
        typealias L = WsLayout
        return canvas(x, L.facadeY + t * sin(L.facadeLean) - out * cos(L.facadeLean), L.facadeZ + t * cos(L.facadeLean) + out * sin(L.facadeLean))
    }
    /// A quad for four canvas corners (top left, top right, bottom right, bottom left), with the way back to 0…1 on it.
    private static func quad(_ q: [SIMD3<Float>]) -> QuadData {
        let xs = q.map(\.x), ys = q.map(\.y)
        var d = QuadData()
        d.rect = SIMD4(xs.min()!, ys.min()!, xs.max()! - xs.min()!, ys.max()! - ys.min()!)
        // unit square -> quad (Heckbert), then inverted
        let p = q.map { SIMD2<Float>($0.x, $0.y) }
        let s = p[0] - p[1] + p[2] - p[3], d1 = p[1] - p[2], d2 = p[3] - p[2]
        let den = d1.x * d2.y - d2.x * d1.y
        let g = (s.x * d2.y - d2.x * s.y) / den, h = (d1.x * s.y - s.x * d1.y) / den
        let m = simd_float3x3(rows: [SIMD3(p[1].x - p[0].x + g * p[1].x, p[3].x - p[0].x + h * p[3].x, p[0].x),
                                     SIMD3(p[1].y - p[0].y + g * p[1].y, p[3].y - p[0].y + h * p[3].y, p[0].y), SIMD3(g, h, 1)]).inverse
        let r = m.transpose
        d.h0 = SIMD4(r.columns.0, 0); d.h1 = SIMD4(r.columns.1, 0); d.h2 = SIMD4(r.columns.2, 0)
        return d
    }
    private func buildFixed() {
        typealias L = WsLayout
        windowQuads = L.windows.map { r in
            Self.quad([Self.facade(r.minX, r.maxY, -8.5), Self.facade(r.maxX, r.maxY, -8.5), Self.facade(r.maxX, r.minY, -8.5), Self.facade(r.minX, r.minY, -8.5)])
        }
        drumQuads = L.reels.map { r in
            let o = -L.reelIn
            return Self.quad([Self.facade(r.minX, r.maxY, o), Self.facade(r.maxX, r.maxY, o), Self.facade(r.maxX, r.minY, o), Self.facade(r.minX, r.minY, o)])
        }
        let g = L.glass
        glassQuad = Self.quad([Self.canvas(g.minX, g.maxY, L.glassZ), Self.canvas(g.maxX, g.maxY, L.glassZ), Self.canvas(g.maxX, g.minY, L.glassZ), Self.canvas(g.minX, g.minY, L.glassZ)])
        digits = Self.draw(device, 96, 1280, mips: true) { c in
            for i in 0..<10 { Self.line(c, "\(i)", font: "WsOswald-SemiBold", size: 104, in: CGRect(x: 0, y: 1280 - CGFloat(i + 1) * 128, width: 96, height: 128), track: 0) }
        }
    }

    // MARK: - Letters

    /// A grey picture drawn with Core Graphics, white on black.
    static func draw(_ device: MTLDevice, _ w: Int, _ h: Int, mips: Bool, _ body: (CGContext) -> Void) -> MTLTexture? {
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        c.setFillColor(gray: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.setFillColor(gray: 1, alpha: 1)
        body(c)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w, height: h, mipmapped: mips)
        if mips { d.mipmapLevelCount = min(6, d.mipmapLevelCount) }
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d), let p = c.data else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: p, bytesPerRow: w)
        // the smaller copies: Core Graphics halves them, so there's no command buffer to wait for
        for l in 1..<max(1, t.mipmapLevelCount) {
            let nw = max(1, w >> l), nh = max(1, h >> l)
            guard let whole = c.makeImage(), let s = CGContext(data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: nw, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { break }
            s.interpolationQuality = .medium
            s.draw(whole, in: CGRect(x: 0, y: 0, width: nw, height: nh))
            if let p = s.data { t.replace(region: MTLRegionMake2D(0, 0, nw, nh), mipmapLevel: l, withBytes: p, bytesPerRow: nw) }
        }
        return t
    }
    static func line(_ c: CGContext, _ s: String, font: String, size: CGFloat, in r: CGRect, track: CGFloat) {
        var pt = size
        for _ in 0..<2 {
            let f = CTFontCreateWithName(font as CFString, pt, nil)
            let a = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): f, NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
                                                              NSAttributedString.Key(kCTKernAttributeName as String): track])
            let l = CTLineCreateWithAttributedString(a), w = CTLineGetTypographicBounds(l, nil, nil, nil) - Double(track)
            if CGFloat(w) > r.width { pt *= r.width / CGFloat(w); continue }
            c.textPosition = CGPoint(x: r.midX - CGFloat(w) / 2, y: r.midY - CTFontGetCapHeight(f) / 2)
            CTLineDraw(l, c)
            return
        }
    }
    private func words(_ a: String, _ b: String) -> MTLTexture? {
        let key = a + "\n" + b
        if let t = wordTextures[key] { return t }
        let t = Self.draw(device, 1120, 192, mips: true) { c in
            if b.isEmpty { Self.line(c, a, font: "WsOswald-SemiBold", size: 92, in: CGRect(x: 40, y: 0, width: 1040, height: 192), track: 6) }
            else {
                Self.line(c, a, font: "WsOswald-SemiBold", size: 68, in: CGRect(x: 40, y: 88, width: 1040, height: 92), track: 5)
                Self.line(c, b, font: "WsOswald-SemiBold", size: 46, in: CGRect(x: 40, y: 10, width: 1040, height: 70), track: 4)
            }
        }
        wordTextures[key] = t
        wordOrder.append(key)
        if wordOrder.count > 24 { wordTextures[wordOrder.removeFirst()] = nil }
        return t
    }

    // MARK: - A frame

    private func targets(_ w: Int, _ h: Int) {
        guard lastSize != SIMD2(w, h) else { return }
        lastSize = SIMD2(w, h)
        lastLit = 0
        func make(_ mips: Bool) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: mips)
            if mips { d.mipmapLevelCount = min(8, d.mipmapLevelCount) }
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            return device.makeTexture(descriptor: d)
        }
        lit = make(true); litOver = make(false); frame = make(true)
    }
    private func bytes<T: BitwiseCopyable>(_ e: MTLRenderCommandEncoder, _ v: T, _ i: Int, vertex: Bool = false) {
        withUnsafeBytes(of: v) { p in
            e.setFragmentBytes(p.baseAddress!, length: MemoryLayout<T>.stride, index: i)
            if vertex { e.setVertexBytes(p.baseAddress!, length: MemoryLayout<T>.stride, index: i) }
        }
    }
    private func pass(_ cb: MTLCommandBuffer, _ t: MTLTexture, clear: Bool = true) -> MTLRenderCommandEncoder? {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = clear ? .clear : .dontCare; p.colorAttachments[0].storeAction = .store
        p.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return cb.makeRenderCommandEncoder(descriptor: p)
    }

    func draw(_ s: WsPicture, into pass0: MTLRenderPassDescriptor, size: CGSize, commands cb: MTLCommandBuffer) {
        typealias L = WsLayout
        let W = Float(size.width), H = Float(size.height)
        targets(Int(size.width), Int(size.height))
        guard lit != nil, litOver != nil, frame != nil else { return }
        // ---- the numbers
        frameData.view = SIMD4(2 * H / W, 1, 2 * s.shake.x, 2 * s.shake.y)
        frameData.cam = SIMD4(Float(L.camera.x), Float(L.camera.y), Float(L.camera.z), Float(0.5 / tan(L.fovY / 2)))
        frameData.tilt = SIMD4(Float(sin(L.tilt)), Float(cos(L.tilt)), Float(L.aspect), s.time)
        frameData.room = SIMD4(s.room, s.exposure)
        frameData.flash = SIMD4(s.flash, 0.06)
        frameData.facade = SIMD4(Float(L.facadeY), Float(L.facadeZ), Float(sin(L.facadeLean)), Float(cos(L.facadeLean)))
        frameData.size = SIMD4(W, H, Float(min(s.balls.count, Self.maxBalls)), H)
        frameData.fade = SIMD4(s.fade, s.fade, s.fade, 0.30)
        frameData.torch = s.torch
        frameData.dim = SIMD4(s.dim, 0, 0, 0)
        // where each moving part is: the position under it, how far on to the next
        var at = [(Int, Float)](repeating: (0, 0), count: partNames.count), gone = [Float](repeating: 0, count: 12), box = [SIMD4<Float>](repeating: .zero, count: 9)
        for i in partNames.indices {
            let v = min(max(s.parts[partNames[i]] ?? 0, 0), 1), n = Float(partNames[i] == "spin" ? partSteps[i] + 1 : partSteps[i])
            let q = (v * n * 16).rounded() / 16, k = min(Int(q), Int(n))
            at[i] = (k, q - Float(k))
            var still: Float = k == 0 ? 1 - at[i].1 : 0
            if partNames[i] == "spin", k == Int(n) - 1 { still = at[i].1 } else if partNames[i] == "spin", k == Int(n) { still = 1; at[i] = (0, 0) }
            gone[i] = 1 - still; box[i] = partBoxes[i]
        }
        withUnsafeMutableBytes(of: &frameData.box) { p in box.withUnsafeBytes { p.copyMemory(from: $0) } }
        withUnsafeMutableBytes(of: &frameData.gone) { p in gone.withUnsafeBytes { p.copyMemory(from: UnsafeRawBufferPointer(rebasing: $0[0..<48])) } }

        // ---- the lamps, only when something about them has changed
        var hash = Hasher()
        for (n, _) in pics { let v = s.lamps[n] ?? .zero; hash.combine(Int(v.x * 512)); hash.combine(Int(v.y * 512)); hash.combine(Int(v.z * 512)) }
        for a in at { hash.combine(a.0); hash.combine(a.1) }
        for p in s.people { hash.combine(p.frame); hash.combine(Int(p.solid * 64)) }
        for d in s.drums { hash.combine(Int(d * 64)) }
        hash.combine(s.words.0); hash.combine(s.words.1); hash.combine(s.wordsColor); hash.combine(Int(s.wordsLight * 64)); hash.combine(s.shake)
        let now = hash.finalize() | 1
        if now != lastLit {
            lastLit = now
            litPasses += 1
            for layer in 0...1 {
                guard let e = pass(cb, layer == 0 ? lit : litOver) else { return }
                bytes(e, frameData, 0, vertex: true)
                e.setRenderPipelineState(light)
                var inWindow = false
                for (name, list) in pics {
                    guard let c = s.lamps[name], max(c.x, c.y, c.z) > 0.003 else { continue }
                    let w = name.count == 2 && name.first == "w" ? Int(name.suffix(1)) : nil
                    for p in list where p.layer == layer {
                        var k: Float = 1
                        if p.part >= 0 {
                            let (i, f) = at[p.part]
                            k = p.step == i ? 1 - f : p.step == i + 1 ? f : 0
                            if k <= 0 { continue }
                        }
                        var q = QuadData()
                        if let w, layer == 0, p.part < 0 {
                            q = windowQuads[w]
                            q.more = SIMD4(Float(w), Float(s.people[w].frame), s.people[w].solid, 0)
                            if !inWindow { e.setRenderPipelineState(window); inWindow = true; e.setFragmentTexture(people, index: 1) }
                        } else if inWindow { e.setRenderPipelineState(light); inWindow = false }
                        q.rect = p.rect
                        q.color = SIMD4(c * p.scale * k, 1)
                        var bits = 0
                        if p.part < 0 { for i in partNames.indices where p.holes & (1 << i) != 0 && gone[i] > 0 { bits |= 1 << i } }
                        q.more.w = p.part >= 0 ? -1 : Float(bits)
                        bytes(e, q, 1, vertex: true)
                        e.setFragmentTexture(p.texture, index: 0)
                        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    }
                }
                if layer == 0 {
                    e.setRenderPipelineState(drum)
                    e.setFragmentTexture(digits, index: 0)
                    for (i, q) in drumQuads.enumerated() where i < s.drums.count {
                        var q = q
                        q.more = SIMD4(s.drums[i], 0, 0, 0)
                        bytes(e, q, 1, vertex: true)
                        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    }
                    if !s.words.0.isEmpty, s.wordsLight > 0.01, let t = words(s.words.0, s.words.1) {
                        var q = glassQuad
                        q.color = SIMD4(s.wordsColor * s.wordsLight, 1)
                        e.setRenderPipelineState(glass)
                        bytes(e, q, 1, vertex: true)
                        e.setFragmentTexture(t, index: 0)
                        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    }
                }
                e.endEncoding()
            }
            if let b = cb.makeBlitCommandEncoder() { b.generateMipmaps(for: lit); b.endEncoding() }
        }

        // ---- the machine, the balls, the ramps over them
        guard let e = pass(cb, frame) else { return }
        bytes(e, frameData, 0, vertex: true)
        var balls = s.balls.prefix(Self.maxBalls).map { BallData(at: SIMD4($0.at, Float(L.ballRadius)), was: SIMD4($0.was, $0.onRamp ? 1 : 0)) }
        if balls.isEmpty { balls = [BallData()] }
        e.setFragmentBytes(balls, length: MemoryLayout<BallData>.stride * balls.count, index: 2)
        var q = QuadData()
        q.rect = SIMD4(-Float(L.aspect) / 2, 0, Float(L.aspect), 1)
        bytes(e, q, 1, vertex: true)
        bytes(e, FlipData(left: s.flipL, right: s.flipR), 3)
        e.setRenderPipelineState(base)
        e.setFragmentTexture(lit, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        for front in 0...1 {
            e.setRenderPipelineState(ball)
            e.setFragmentTexture(lit, index: 0); e.setFragmentTexture(depthA, index: 1); e.setFragmentTexture(depthB, index: 2)
            for b in s.balls.prefix(Self.maxBalls) {
                let c = Self.canvas(CGFloat(b.at.x), CGFloat(b.at.y), CGFloat(b.at.z)), d = Self.canvas(CGFloat(b.was.x), CGFloat(b.was.y), CGFloat(b.was.z))
                let r = Float(L.ballRadius) * frameData.cam.w / min(c.z, d.z) * 1.08 + 0.002
                var q = QuadData()
                let x0 = min(c.x, d.x) - r, y0 = min(c.y, d.y) - r
                q.rect = SIMD4(x0, y0, max(c.x, d.x) + r - x0, max(c.y, d.y) + r - y0)
                q.more = SIMD4(Float(front), 0, 0, 0)
                bytes(e, q, 1, vertex: true)
                bytes(e, BallData(at: SIMD4(b.at, Float(L.ballRadius)), was: SIMD4(b.was, b.onRamp ? 1 : 0)), 2)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
            if front == 0 {
                q.rect = alpha.rect
                bytes(e, q, 1, vertex: true)
                e.setRenderPipelineState(over)
                e.setFragmentTexture(litOver, index: 0); e.setFragmentTexture(alpha.texture, index: 1)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }
        e.endEncoding()
        if let b = cb.makeBlitCommandEncoder() { b.generateMipmaps(for: frame); b.endEncoding() }

        // ---- the lens
        guard let f = cb.makeRenderCommandEncoder(descriptor: pass0) else { return }
        f.setRenderPipelineState(lens)
        bytes(f, frameData, 0)
        f.setFragmentTexture(frame, index: 0)
        f.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        // ---- the ball highlight, over the finished picture so ramps and bloom can't hide it
        if let color = s.ring {
            f.setRenderPipelineState(ring)
            bytes(f, frameData, 0, vertex: true)
            for b in s.balls.prefix(Self.maxBalls) {
                let c = Self.canvas(CGFloat(b.at.x), CGFloat(b.at.y), CGFloat(b.at.z))
                let r = Float(L.ballRadius) * frameData.cam.w / c.z * 2.5
                var q = QuadData()
                q.rect = SIMD4(c.x - r, c.y - r, 2 * r, 2 * r)
                q.color = SIMD4(color, s.fade)
                bytes(f, q, 1, vertex: true)
                f.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }
        f.endEncoding()
    }
}
