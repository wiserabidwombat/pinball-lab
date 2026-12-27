import SwiftUI
import UIKit
import RealityKit
import Foundation
import Observation

// The arcade room (Dec 2026): your favorite tables as pinball machines in a neon room, drawn by RealityKit. Swipe to
// walk along the row, tap a machine to step up to it. With no favorites yet, every table is in the room.
//
// The camera stays put and the row of machines slides past it. Everything in the room is made in code; each machine's
// playfield and backglass come from the table's own picture.

struct LabArcadeView<Header: View>: View {
    let wide: Bool
    let onPlay: (LabTable) -> Void
    @ViewBuilder let header: () -> Header

    @State private var room = ArcadeRoom()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("labArcadeTable") private var savedTable = ""

    var body: some View {
        ZStack {
            GeometryReader { geo in
                RealityView { (content: inout RealityViewCameraContent) in
                    content.camera = .virtual
                    content.add(room.root)
                    let room = room
                    room.ticker = content.subscribe(to: SceneEvents.Update.self) { event in
                        room.step(Float(event.deltaTime))
                    }
                }
                .contentShape(Rectangle())
                .gesture(walk(width: geo.size.width))
                .onTapGesture { room.tap(at: $0) }
                .onChange(of: geo.size, initial: true) { _, size in room.resize(size, wide: wide) }
                .accessibilityElement()
                .accessibilityLabel(room.current.map { "\($0.title). \($0.hook)" } ?? "Arcade")
                .accessibilityValue("Machine \(room.index + 1) of \(room.tables.count)")
                .accessibilityAdjustableAction { direction in
                    room.go(to: room.index + (direction == .increment ? 1 : -1))
                }
                .accessibilityAction { room.near = true }
            }
            .ignoresSafeArea()

            VStack(spacing: 0) {
                if room.near {
                    HStack {
                        LabBackButton(label: "Step back") { room.near = false }
                        Spacer()
                    }
                } else {
                    header()
                }
                Spacer(minLength: 0)
                    .allowsHitTesting(false)
                if let table = room.current { bar(table) }
            }
            .padding(.horizontal, wide ? 24 : 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .onAppear {
            room.reduceMotion = reduceMotion
            room.open(at: LabTable(rawValue: savedTable) ?? LabLibrary.shared.lastPlayed, wide: wide)
        }
        .onDisappear { room.close() }
        .onChange(of: room.index) { savedTable = room.current?.rawValue ?? "" }
        .onChange(of: reduceMotion) { room.reduceMotion = reduceMotion }
        .sensoryFeedback(.selection, trigger: room.index)
    }

    private func walk(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { room.drag(by: $0.translation.width) }
            .onEnded { room.drop(translation: $0.translation.width, predicted: $0.predictedEndTranslation.width) }
    }

    /// The panel under the row: what you're standing at, and PLAY.
    private func bar(_ table: LabTable) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(table.title)
                        .font(.orbitron(19, .black))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Text(table.hook)
                        .font(.system(.subheadline))
                        .foregroundStyle(.white.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                LabHeart(table: table)
                if !room.near { LabPlayButton(table: table) { onPlay(table) } }
            }
            if room.near {
                LabPlayButton(table: table, wide: true) { onPlay(table) }
                LabTableLinks(table: table) { onPlay(table) }
            } else {
                HStack {
                    Text(room.showsFavorites ? "Your favorites, \(room.index + 1) of \(room.tables.count)"
                                             : "Tap hearts to fill this room with favorites")
                    Spacer(minLength: 8)
                    if room.showsFavorites {
                        Text(room.tables.count > 1 ? "Swipe to walk along" : "Add more in All tables")
                    } else {
                        Text("\(room.index + 1) of \(room.tables.count)")
                    }
                }
                .font(.system(.footnote))
                .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(16)
        .background(LabHomeView.ink.opacity(0.92), in: RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).stroke(.white.opacity(0.1), lineWidth: 1))
        .frame(maxWidth: 560)
    }
}

// MARK: - The room

@MainActor
@Observable
final class ArcadeRoom {
    private(set) var tables: [LabTable] = []
    private(set) var showsFavorites = false
    private(set) var index = 0
    /// Standing at the machine, rather than back in the room.
    var near = false
    var current: LabTable? { tables.indices.contains(index) ? tables[index] : nil }

    @ObservationIgnored let root = Entity()
    @ObservationIgnored var ticker: EventSubscription?
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private let row = Entity()
    @ObservationIgnored private let reflection = Entity()
    @ObservationIgnored private let posts = Entity()
    @ObservationIgnored private var floor: ModelEntity?
    @ObservationIgnored private var light: Entity?
    @ObservationIgnored private var slots: [Int: (machine: Entity, mirror: Entity)] = [:]
    @ObservationIgnored private var building: Task<Void, Never>?
    @ObservationIgnored private var size = CGSize(width: 440, height: 956)
    @ObservationIgnored private var wide = false
    /// Where the row is (in machines) and how far we've stepped up (0…1); both ease towards `index` and `near`.
    @ObservationIgnored private var place: Float = 0
    @ObservationIgnored private var closeness: Float = 0
    @ObservationIgnored private var dragFrom: Float?
    @ObservationIgnored private var settled = false

    private static let wallZ: Float = -1.7

    // MARK: Opening and closing

    func open(at table: LabTable?, wide: Bool) {
        guard tables.isEmpty else { return }
        self.wide = wide
        let favorites = LabLibrary.shared.favorites
        showsFavorites = !favorites.isEmpty
        tables = showsFavorites ? favorites : LabTable.allCases.reversed()
        index = table.flatMap { tables.firstIndex(of: $0) } ?? 0
        #if DEBUG
        near = UserDefaults.standard.bool(forKey: "labNear")       // `-labNear YES`: open standing at the machine
        #endif
        place = Float(index)
        closeness = near ? 1 : 0
        furnish()
        // The machine in front first, then its neighbours outward, letting the screen draw between machines.
        let order = tables.indices.sorted { abs($0 - index) < abs($1 - index) }
        building = Task { [weak self] in
            for i in order {
                guard let self, !Task.isCancelled else { return }
                self.addMachine(i)
                await Task.yield()
                if abs(i - self.index) >= 2 { try? await Task.sleep(for: .milliseconds(30)) }
            }
        }
    }

    func close() {
        building?.cancel()
        ticker?.cancel()
        ticker = nil
    }

    // MARK: Walking

    func resize(_ size: CGSize, wide: Bool) {
        guard size.width > 0, size.height > 0 else { return }
        self.size = size
        self.wide = wide
        settled = false
    }

    func go(to i: Int) {
        index = min(max(i, 0), max(tables.count - 1, 0))
        settled = false
    }

    func drag(by points: CGFloat) {
        guard !near else { return }
        let from = dragFrom ?? place
        dragFrom = from
        let moved = from - Float(points) / pointsPerMachine
        // Past either end the row pulls back.
        let last = Float(max(tables.count - 1, 0))
        place = moved < 0 ? moved * 0.3 : moved > last ? last + (moved - last) * 0.3 : moved
        settled = false
    }

    func drop(translation: CGFloat, predicted: CGFloat) {
        guard let from = dragFrom else { return }
        dragFrom = nil
        var to = Int((from - Float(predicted) / pointsPerMachine).rounded())
        // A short flick still moves one machine.
        if to == Int(from.rounded()), abs(translation) > 40 { to += translation < 0 ? 1 : -1 }
        go(to: to)
    }

    func tap(at point: CGPoint) {
        guard !near else { return }
        let step = Int((Float(point.x - size.width / 2) / pointsPerMachine).rounded())
        if step == 0 { near = true; settled = false } else { go(to: index + step) }
    }

    /// How far apart two machines are on the screen.
    private var pointsPerMachine: Float {
        let eye = view(near: false)
        let distance = simd_length(eye.from - eye.at)
        return Float(size.height) / (2 * tan(eye.angle * .pi / 360)) * spacing / distance
    }

    private var spacing: Float { wide ? 0.95 : 0.76 }

    private func view(near: Bool) -> (from: SIMD3<Float>, at: SIMD3<Float>, angle: Float) {
        let landscape = size.width > size.height
        switch (wide, near) {
        case (false, false): return ([0, 2.35, 2.95], [0, 1.27, -0.2], 46)
        case (false, true): return ([0, 2.5, 1.62], [0, 1.08, -0.2], 46)
        case (true, false): return landscape ? ([0, 2.3, 4.0], [0, 1.33, -0.2], 40) : ([0, 2.4, 4.0], [0, 1.25, -0.2], 46)
        case (true, true): return landscape ? ([0, 2.4, 1.75], [0, 1.08, -0.2], 46) : ([0, 2.42, 1.7], [0, 1.12, -0.2], 46)
        }
    }

    /// Once a frame.
    func step(_ dt: Float) {
        let wantPlace = Float(index), wantClose: Float = near ? 1 : 0
        let ease = reduceMotion ? 1 : 1 - exp(-min(dt, 0.05) * 9)
        if dragFrom == nil { place += (wantPlace - place) * ease }
        closeness += (wantClose - closeness) * ease
        let still = dragFrom == nil && abs(place - wantPlace) < 0.0005 && abs(closeness - wantClose) < 0.0005
        if still { place = wantPlace; closeness = wantClose }
        if still && settled { return }
        settled = still
        arrange()
    }

    private func arrange() {
        let a = view(near: false), b = view(near: true), t = closeness
        camera.camera.fieldOfViewInDegrees = a.angle + (b.angle - a.angle) * t
        camera.look(at: simd_mix(a.at, b.at, .init(repeating: t)), from: simd_mix(a.from, b.from, .init(repeating: t)),
                    relativeTo: nil)
        for (i, slot) in slots {
            let d = Float(i) - place
            let shown = abs(d) < (wide ? 3.6 : 2.3)
            slot.machine.isEnabled = shown
            slot.mirror.isEnabled = shown
            guard shown else { continue }
            let side = min(abs(d), 1), far = max(abs(d) - 1, 0)
            let z: Float = wide ? 0.15 - 0.15 * side - 0.2 * far : 0.1 - 0.52 * side - 0.2 * far
            let turn: Float = wide ? -0.16 * max(-2.2, min(2.2, d)) : -0.16 * max(-1.4, min(1.4, d))
            let where_ = Transform(rotation: simd_quatf(angle: turn, axis: [0, 1, 0]),
                                   translation: [d * spacing * (1 + 0.6 * t), 0, z])
            slot.machine.transform = where_
            slot.mirror.transform = where_
        }
        // The wall's posts and the floor's squares slide by with the row, and repeat.
        let slide = place * spacing
        posts.position.x = -(slide * 0.75).truncatingRemainder(dividingBy: 0.9)
        floor?.position.x = -slide.truncatingRemainder(dividingBy: 1.0)
    }

    // MARK: Building

    private func furnish() {
        camera.camera.near = 0.05
        camera.camera.far = 40
        camera.camera.fieldOfViewOrientation = .vertical
        root.addChild(camera)
        root.addChild(row)
        reflection.scale = [1, -1, 1]
        root.addChild(reflection)
        root.addChild(posts)

        // The wall, painted: violet light behind the neon sign, and two light strips.
        if let art = Self.texture(ArcadeWall(sign: wide), size: CGSize(width: 1600, height: 800), scale: 1.5) {
            var paint = UnlitMaterial(applyPostProcessToneMap: false)
            paint.color = .init(texture: .init(art))
            let wall = ModelEntity(mesh: .generatePlane(width: 8, height: 4), materials: [paint])
            wall.position = [0, 2, Self.wallZ]
            root.addChild(wall)
        }
        let post = Self.paint(UIColor(red: 0.07, green: 0.06, blue: 0.15, alpha: 1), rough: 0.6)
        let tall: Float = wide ? 2.22 : 4       // on iPad they stop at the blue strip, under the sign
        for k in -5...5 {
            let p = ModelEntity(mesh: .generateBox(width: 0.03, height: tall, depth: 0.03), materials: [post])
            p.position = [Float(k) * 0.9 + 0.45, tall / 2, Self.wallZ + 0.015]
            posts.addChild(p)
        }

        // A dark checkered floor, a little see-through so the machines' reflections show in it.
        if let checks = Self.texture(ArcadeFloor(), size: CGSize(width: 1000, height: 1000), scale: 1) {
            var tiles = PhysicallyBasedMaterial()
            tiles.baseColor = .init(tint: .white, texture: .init(checks))
            tiles.roughness = 0.75
            tiles.specular = 0.15
            tiles.metallic = 0.0
            tiles.blending = .transparent(opacity: 0.86)
            let f = ModelEntity(mesh: .generatePlane(width: 10, depth: 10), materials: [tiles])
            root.addChild(f)
            floor = f
        }

        for (x, color, power, shadow) in [(Float(-1.6), UIColor(red: 0.80, green: 0.74, blue: 1.0, alpha: 1), Float(210000), false),
                                          (1.6, UIColor(red: 0.68, green: 0.88, blue: 1.0, alpha: 1), 180000, false),
                                          (0, UIColor(red: 1.0, green: 0.95, blue: 0.88, alpha: 1), 280000, true)] {
            let lamp = SpotLight()
            lamp.light = SpotLightComponent(color: color, intensity: power, innerAngleInDegrees: 22, outerAngleInDegrees: 48,
                                            attenuationRadius: 9)
            if shadow { lamp.shadow = SpotLightComponent.Shadow() }
            lamp.look(at: [x * 0.4, 0.9, -0.1], from: [x, 3.9, 2.2], relativeTo: nil)
            root.addChild(lamp)
        }

        // What the chrome reflects: a dark violet room with a few soft lights.
        if let picture = Self.image(ArcadeSurroundings(), size: CGSize(width: 512, height: 256), scale: 1),
           let resource = try? EnvironmentResource(equirectangular: picture) {
            let glow = Entity()
            glow.components.set(ImageBasedLightComponent(source: .single(resource), intensityExponent: 2.2))
            root.addChild(glow)
            light = glow
        }
    }

    private func addMachine(_ i: Int) {
        let machine = ArcadeMachine.make(tables[i])
        let mirror = machine.clone(recursive: true)
        // Upside down, a mesh's faces wind the other way: draw both sides of the reflection.
        mirror.visitModels { model in
            model.materials = model.materials.map { material in
                if var m = material as? PhysicallyBasedMaterial { m.faceCulling = .none; return m }
                if var m = material as? UnlitMaterial { m.faceCulling = .none; return m }
                return material
            }
        }
        if let light {
            let receiver = ImageBasedLightReceiverComponent(imageBasedLight: light)
            for e in [machine, mirror] { e.visitAll { $0.components.set(receiver) } }
        }
        row.addChild(machine)
        reflection.addChild(mirror)
        slots[i] = (machine, mirror)
        settled = false
        arrange()
    }

    // MARK: Helpers

    static func image(_ view: some View, size: CGSize, scale: CGFloat) -> CGImage? {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.cgImage
    }

    static func texture(_ view: some View, size: CGSize, scale: CGFloat) -> TextureResource? {
        image(view, size: size, scale: scale).flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }

    static func paint(_ color: UIColor, rough: Float, metal: Float = 0, coat: Float = 0) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: color)
        m.roughness = .init(floatLiteral: rough)
        m.metallic = .init(floatLiteral: metal)
        if coat > 0 {
            m.clearcoat = .init(floatLiteral: coat)
            m.clearcoatRoughness = 0.15
        }
        return m
    }
}

private extension Entity {
    func visitAll(_ body: (Entity) -> Void) {
        body(self)
        children.forEach { $0.visitAll(body) }
    }

    func visitModels(_ change: (inout ModelComponent) -> Void) {
        visitAll { e in
            guard var model = e.components[ModelComponent.self] else { return }
            change(&model)
            e.components.set(model)
        }
    }
}

// MARK: - One machine

/// A pinball machine in meters, standing on y 0 and facing +z.
@MainActor
private enum ArcadeMachine {
    /// The cabinet's sides and playfield slope up towards the back.
    private static let slope: Float = atan2(0.26, 1.2)

    static func make(_ table: LabTable) -> Entity {
        let g = Entity()
        let accent = UIColor(table.accent)
        let body = ArcadeRoom.paint(accent.darkened(0.42), rough: 0.35, coat: 0.8)
        let chrome = ArcadeRoom.paint(UIColor(white: 0.86, alpha: 1), rough: 0.16, metal: 1)
        let black = ArcadeRoom.paint(UIColor(white: 0.05, alpha: 1), rough: 0.4)

        func box(_ w: Float, _ h: Float, _ d: Float, _ m: any RealityKit.Material, at p: SIMD3<Float>,
                 tilt: Float = 0, lean: Float = 0, round: Float = 0) {
            let e = ModelEntity(mesh: .generateBox(width: w, height: h, depth: d, cornerRadius: round), materials: [m])
            e.position = p
            e.orientation = simd_quatf(angle: tilt, axis: [1, 0, 0]) * simd_quatf(angle: lean, axis: [0, 0, 1])
            g.addChild(e)
        }

        // Cabinet: a sloping body between two taller sides, each with a lit stripe and a chrome rail.
        func side(_ lift: Float) -> [SIMD2<Float>] { [[0.6, 0.56], [0.6, 0.93 + lift], [-0.6, 1.19 + lift], [-0.6, 0.5]] }
        if let middle = prism(side(-0.05), width: 0.54) { g.addChild(ModelEntity(mesh: middle, materials: [body])) }
        let stripe = glow(accent, 1.2)
        for s: Float in [-1, 1] {
            if let panel = prism(side(0), width: 0.022) {
                let e = ModelEntity(mesh: panel, materials: [body])
                e.position.x = s * 0.281
                g.addChild(e)
            }
            box(0.036, 0.014, 1.235, chrome, at: [s * 0.281, 1.066, 0], tilt: slope)
            box(0.004, 0.05, 1.0, stripe, at: [s * 0.294, 0.8, 0], tilt: 0.12)
            for z: Float in [0.57, -0.55] { box(0.045, 0.68, 0.045, chrome, at: [s * 0.285, 0.34, z], lean: s * 0.02) }
        }

        // The playfield, lit from inside, with the table's picture on it.
        if let picture = table.picture?.cgImage, let art = try? TextureResource(image: picture, options: .init(semantic: .color)) {
            var lit = UnlitMaterial(applyPostProcessToneMap: false)
            lit.color = .init(tint: UIColor(white: 0.95, alpha: 1), texture: .init(art))
            let field = ModelEntity(mesh: .generatePlane(width: 0.535, depth: 1.127), materials: [lit])
            field.position = [0, 1.026, 0]
            field.orientation = simd_quatf(angle: slope, axis: [1, 0, 0])
            g.addChild(field)
        }

        // Front: lock bar, coin door, start button, plunger.
        box(0.6, 0.05, 0.06, chrome, at: [0, 0.925, 0.6], round: 0.008)
        box(0.24, 0.2, 0.012, black, at: [0, 0.735, 0.606], round: 0.004)
        let coin = glow(UIColor(red: 1.0, green: 0.30, blue: 0.10, alpha: 1), 1)
        for s: Float in [-1, 1] { box(0.034, 0.05, 0.012, coin, at: [s * 0.05, 0.75, 0.613], round: 0.003) }
        let start = ModelEntity(mesh: .generateCylinder(height: 0.03, radius: 0.024), materials: [glow(accent, 1.6)])
        start.position = [-0.21, 0.83, 0.61]
        start.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        g.addChild(start)
        let rod = ModelEntity(mesh: .generateCylinder(height: 0.1, radius: 0.011), materials: [chrome])
        rod.position = [0.23, 0.83, 0.64]
        rod.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        g.addChild(rod)
        let knob = ModelEntity(mesh: .generateSphere(radius: 0.022), materials: [chrome])
        knob.position = [0.23, 0.83, 0.7]
        g.addChild(knob)

        // Backbox and its lit backglass.
        box(0.5, 0.14, 0.18, black, at: [0, 1.22, -0.58])
        box(0.7, 0.68, 0.2, body, at: [0, 1.62, -0.58])
        if let art = ArcadeRoom.texture(ArcadeBackglass(table: table), size: CGSize(width: 400, height: 380), scale: 2) {
            var lit = UnlitMaterial(applyPostProcessToneMap: false)
            lit.color = .init(texture: .init(art))
            let glass = ModelEntity(mesh: .generatePlane(width: 0.64, height: 0.61), materials: [lit])
            glass.position = [0, 1.62, -0.477]
            g.addChild(glass)
        }
        for s: Float in [-1, 1] { box(0.02, 0.66, 0.02, chrome, at: [s * 0.335, 1.62, -0.475]) }
        box(0.69, 0.02, 0.02, chrome, at: [0, 1.95, -0.475])
        return g
    }

    private static func glow(_ color: UIColor, _ strength: Float) -> PhysicallyBasedMaterial {
        var m = ArcadeRoom.paint(color, rough: 0.4)
        m.emissiveColor = .init(color: color)
        m.emissiveIntensity = strength
        return m
    }

    /// A flat outline in z and y, given some width along x.
    private static func prism(_ outline: [SIMD2<Float>], width: Float) -> MeshResource? {
        var points: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], triangles: [UInt32] = []
        let middle = outline.reduce(SIMD2<Float>.zero, +) / Float(outline.count)
        let center = SIMD3<Float>(0, middle.y, middle.x)
        func face(_ corners: [SIMD3<Float>]) {
            var corners = corners
            var n = simd_normalize(simd_cross(corners[1] - corners[0], corners[2] - corners[0]))
            if simd_dot(n, corners[0] - center) < 0 { corners.reverse(); n = -n }
            let base = UInt32(points.count)
            points += corners
            normals += Array(repeating: n, count: corners.count)
            for k in 1..<UInt32(corners.count - 1) { triangles += [base, base + k, base + k + 1] }
        }
        func at(_ p: SIMD2<Float>, _ x: Float) -> SIMD3<Float> { [x, p.y, p.x] }
        let h = width / 2
        face(outline.map { at($0, -h) })
        face(outline.map { at($0, h) })
        for i in outline.indices {
            let a = outline[i], b = outline[(i + 1) % outline.count]
            face([at(a, -h), at(b, -h), at(b, h), at(a, h)])
        }
        var mesh = MeshDescriptor(name: "side")
        mesh.positions = MeshBuffers.Positions(points)
        mesh.normals = MeshBuffers.Normals(normals)
        mesh.primitives = .triangles(triangles)
        return try? MeshResource.generate(from: [mesh])
    }
}

private extension UIColor {
    /// The cabinet paint: the table's color, much darker, leaning to the room's violet black.
    func darkened(_ amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * amount + 0.02, green: g * amount + 0.02, blue: b * amount + 0.04, alpha: 1)
    }
}

// MARK: - Painted surfaces (drawn once each, as textures)

private struct ArcadeBackglass: View {
    let table: LabTable

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black
            if let picture = table.picture {
                Image(uiImage: picture).resizable().scaledToFill()
                    .frame(width: 400, height: 380, alignment: .top)
                    .clipped()
                    .saturation(1.2)
            }
            LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0.35), .init(color: .black.opacity(0.9), location: 0.68),
                                   .init(color: .black.opacity(0.97), location: 1)], startPoint: .top, endPoint: .bottom)
            Text(table.title.uppercased())
                .font(.orbitron(60, .black))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.35)
                .foregroundStyle(.white)
                .shadow(color: table.accent, radius: 4)
                .shadow(color: table.accent, radius: 14)
                .frame(width: 368, height: 140)
                .padding(.bottom, 14)
        }
        .frame(width: 400, height: 380)
    }
}

private struct ArcadeWall: View {
    /// The neon sign; on a phone the title is already on the screen.
    let sign: Bool

    var body: some View {
        // 8 by 4 meters at 200 points a meter; the floor is the bottom edge.
        ZStack {
            Color(red: 0.055, green: 0.047, blue: 0.125)
            RadialGradient(colors: [Color(red: 0.24, green: 0.17, blue: 0.66), .clear], center: UnitPoint(x: 0.5, y: 0.36),
                           startRadius: 0, endRadius: 430)
            strip(Color(red: 0.55, green: 0.45, blue: 1.0)).position(x: 800, y: 776)
            if sign {
                strip(Color(red: 0.18, green: 0.78, blue: 1.0)).position(x: 800, y: 356)
                Text("PINBALL LAB")
                    .font(.orbitron(68, .bold))
                    .foregroundStyle(.white)
                    .shadow(color: Self.violet, radius: 3)
                    .shadow(color: Self.violet, radius: 9)
                    .shadow(color: Self.violet, radius: 26)
                    .position(x: 800, y: 290)
            }
        }
    }

    private static let violet = Color(red: 0.62, green: 0.50, blue: 1.0)

    private func strip(_ color: Color) -> some View {
        Rectangle().fill(color).frame(width: 1600, height: 4).shadow(color: color, radius: 10)
    }
}

private struct ArcadeFloor: View {
    var body: some View {
        // 10 by 10 meters in half-meter squares.
        Canvas { context, size in
            let n = 20, s = size.width / CGFloat(n)
            for y in 0..<n {
                for x in 0..<n {
                    let light = (x + y) % 2 == 0
                    context.fill(Path(CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: s, height: s)),
                                 with: .color(light ? Color(red: 0.085, green: 0.07, blue: 0.17) : Color(red: 0.04, green: 0.036, blue: 0.09)))
                }
            }
        }
    }
}

private struct ArcadeSurroundings: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.34), Color(red: 0.20, green: 0.19, blue: 0.26), .black],
                           startPoint: .top, endPoint: .bottom)
            ForEach(0..<4, id: \.self) { k in
                RoundedRectangle(cornerRadius: 6).fill(.white).frame(width: 76, height: 30)
                    .position(x: 64 + CGFloat(k) * 128, y: 52).blur(radius: 3)
            }
        }
    }
}
