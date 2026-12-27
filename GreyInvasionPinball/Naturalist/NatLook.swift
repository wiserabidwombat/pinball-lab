// Pinball Lab Table 11 (The Naturalist): how the table looks. The page, the pond, the station and the parts are drawn by
// tools/nat_art.py in ink and watercolour; this puts them in place, lights the inserts, and turns day into night.
import SpriteKit
import Foundation

@MainActor
final class NatLook {
    typealias F = NatStationLayout
    /// Every insert on the page. The same names and places are in tools/nat_art.py, which draws them unlit.
    enum Lamp: Hashable {
        case shot(NatShot), bait(Habitat, Int), letter(Int), net, guardRight, times(Int), again, surveyed(Habitat), caught(Int), mushroom(Int), shelf(Int), dockArrow
    }
    static let habitatColor: [Habitat: SKColor] = [
        .sky: SKColor(red: 0.16, green: 0.55, blue: 0.92, alpha: 1), .cave: SKColor(red: 0.58, green: 0.33, blue: 0.86, alpha: 1),
        .pond: SKColor(red: 0.02, green: 0.66, blue: 0.62, alpha: 1), .grove: SKColor(red: 0.36, green: 0.68, blue: 0.13, alpha: 1)]
    static let stationColor = SKColor(red: 0.98, green: 0.60, blue: 0.08, alpha: 1)
    static let red = SKColor(red: 0.93, green: 0.24, blue: 0.20, alpha: 1)
    static func color(_ s: NatShot) -> SKColor { s.habitat.flatMap { habitatColor[$0] } ?? stationColor }

    /// The line each shot is drawn along: from the flipper that makes it to its lane's mouth.
    static func shotLine(_ s: NatShot) -> (from: CGPoint, to: CGPoint) {
        switch s {
        case .sky: return (F.sweetRight, CGPoint(x: 46, y: 790))
        case .cave: return (F.sweetRight, CGPoint(x: 180, y: 830))
        case .station: return (CGPoint(x: 300, y: 214), CGPoint(x: 300, y: 880))
        case .pond: return (F.sweetLeft, CGPoint(x: 432, y: 805))
        case .grove: return (F.sweetLeft, CGPoint(x: 552, y: 820))
        }
    }
    static func onLine(_ s: NatShot, y: CGFloat) -> CGPoint {
        let l = shotLine(s), k = (y - l.from.y) / (l.to.y - l.from.y)
        return CGPoint(x: l.from.x + (l.to.x - l.from.x) * k, y: y)
    }
    static func place(_ l: Lamp) -> CGPoint {
        switch l {
        case .shot(let s): return onLine(s, y: s == .station ? 760 : s == .sky ? 745 : 725)
        case .bait(let h, let i): return onLine(NatShot(h), y: (h == .sky ? 640 : 668) - CGFloat(i) * 25)
        case .letter(let i): return CGPoint(x: [47, 103.5, 496.5, 553][i], y: 425)
        case .net: return CGPoint(x: 47, y: 365)
        case .guardRight: return CGPoint(x: 553, y: 365)
        case .times(let i): return CGPoint(x: 236 + CGFloat(i) * 32, y: 352)
        case .again: return CGPoint(x: 300, y: 128)
        case .surveyed(let h):
            let a: CGFloat = [.sky: 135, .cave: 225, .grove: 45, .pond: 315][h]!
            return CGPoint(x: 300 + 40 * cos(a * .pi / 180), y: 492 + 40 * sin(a * .pi / 180))
        case .caught(let i): return CGPoint(x: 284 + CGFloat(i) * 32, y: 401)
        case .mushroom(let i): return F.bumpers[i]
        case .shelf(let i): return i == 0 ? CGPoint(x: 226, y: 872) : CGPoint(x: 378, y: 862)
        case .dockArrow: return CGPoint(x: 432, y: 900)
        }
    }

    private unowned let scene: SKScene
    private var lamps: [Lamp: (core: SKSpriteNode, halo: SKSpriteNode)] = [:]
    private var level: [Lamp: CGFloat] = [:]
    private var painted: [SKSpriteNode] = []              // tinted by the hour
    private var mushrooms: [SKSpriteNode] = [], mushroomBounce: [CGFloat] = [0, 0, 0]
    private var station: SKSpriteNode!, stationGlow: SKSpriteNode!, stationLevel = 0
    private var deck: SKSpriteNode!, ripples: SKSpriteNode!, lily: SKSpriteNode!, lilyBounce: CGFloat = 0
    private var herons: [SKSpriteNode] = [], reedLight: SKSpriteNode!
    private var spinner: SKSpriteNode!, spin: CGFloat = 0, spinSpeed: CGFloat = 0
    private var fireflies: SKNode?
    /// The crystal cave under the pond. The water opens on it when a ball goes in, and stays open this long after the last one has left.
    private var cavern: SKSpriteNode!, cavernGlow: SKSpriteNode!
    private static let caveSeconds: CGFloat = 3
    private var caveLeft: CGFloat = 0, caveFlare: CGFloat = 0, water: CGFloat = 0.94
    private(set) var caveOpen: CGFloat = 0
    private var time: CGFloat = 0
    private(set) var isNight = false

    init(scene: SKScene) {
        self.scene = scene
        build()
        setNight(FieldJournal.isNight)
    }

    @discardableResult
    private func paint(_ name: String, _ box: CGRect, z: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(imageNamed: name)
        s.size = box.size
        s.position = CGPoint(x: box.midX, y: box.midY)
        s.zPosition = z
        scene.addChild(s)
        painted.append(s)
        return s
    }

    private func build() {
        paint("nat_page", CGRect(origin: .zero, size: F.worldSize), z: -20)
        // past the table's edges (iPad, landscape): the desk the journal lies on
        paint("nat_desk", CGRect(x: 320 - 1300, y: 680 - 1300, width: 2600, height: 2600), z: -21)
        let pond = CGRect(x: 30, y: 980, width: 390, height: 350)
        cavern = SKSpriteNode(imageNamed: "nat_cavern")           // not tinted at night: it has its own light
        cavernGlow = SKSpriteNode(imageNamed: "nat_cavern_glow")
        for (n, z) in [(cavern!, 3), (cavernGlow!, 5.5)] as [(SKSpriteNode, CGFloat)] {
            n.size = pond.size
            n.position = CGPoint(x: pond.midX, y: pond.midY)
            n.zPosition = z
            n.alpha = 0
            scene.addChild(n)
        }
        cavernGlow.blendMode = .add
        SKTexture.preload([cavern.texture!, cavernGlow.texture!]) {}      // so the first shot in doesn't wait for them
        deck = paint("nat_deck", CGRect(x: 30, y: 980, width: 390, height: 350), z: 13)
        ArtDimming.dim(deck)   // Settings: dim the table art
        paint("nat_deck_rim", CGRect(x: 30, y: 980, width: 390, height: 350), z: 13.5)
        ripples = SKSpriteNode(imageNamed: "nat_ripple")
        ripples.zPosition = 13.2
        ripples.alpha = 0
        scene.addChild(ripples)
        paint("nat_ramp", CGRect(x: 340, y: 930, width: 130, height: 270), z: 15)
        paint("nat_waterfall", CGRect(x: 60, y: 460, width: 200, height: 550), z: 16)
        station = paint("nat_station_1", CGRect(x: 190, y: 800, width: 240, height: 300), z: 12)
        stationGlow = SKSpriteNode(imageNamed: "nat_glow")
        stationGlow.size = CGSize(width: 150, height: 130)
        stationGlow.position = CGPoint(x: 300, y: 905)
        stationGlow.zPosition = 12.1
        stationGlow.color = Self.stationColor
        stationGlow.colorBlendFactor = 1
        stationGlow.blendMode = .add
        stationGlow.alpha = 0
        scene.addChild(stationGlow)
        for p in F.bumpers { mushrooms.append(paint("nat_mushroom", CGRect(x: p.x - 33, y: p.y - 33, width: 66, height: 66), z: 5)) }
        let l = F.deckLilyPops[0]
        lily = paint("nat_lily", CGRect(x: l.x - 30, y: l.y - 30, width: 60, height: 60), z: 18)
        for face in F.deckHeronFaces {
            let c = CGPoint(x: (face[0].x + face[1].x) / 2, y: (face[0].y + face[1].y) / 2)
            herons.append(paint("nat_heron_target", CGRect(x: c.x - 13, y: c.y - 13, width: 40, height: 48), z: 18))
        }
        reedLight = SKSpriteNode(imageNamed: "nat_glow")
        reedLight.size = CGSize(width: 90, height: 90)
        reedLight.position = F.deckReedHole
        reedLight.zPosition = 13.6
        reedLight.color = Self.habitatColor[.pond]!
        reedLight.colorBlendFactor = 1
        scene.addChild(reedLight)
        let (a, b) = F.spinnerLine
        spinner = paint("nat_spinner", CGRect(x: a.x + 2, y: a.y - 14, width: b.x - a.x - 4, height: 28), z: 11.5)

        for s in NatShot.allCases { add(.shot(s), "nat_arrow", CGSize(width: 34, height: 40), Self.color(s), turn: true, along: s) }
        for h in Habitat.allCases {
            for i in 0..<3 { add(.bait(h, i), "nat_dot", CGSize(width: 19, height: 19), Self.habitatColor[h]!) }
            add(.surveyed(h), "nat_dot", CGSize(width: 34, height: 34), Self.habitatColor[h]!)
        }
        for i in 0..<4 { add(.letter(i), "nat_dot", CGSize(width: 32, height: 32), Self.stationColor) }
        add(.net, "nat_dot", CGSize(width: 28, height: 28), Self.red)
        add(.guardRight, "nat_dot", CGSize(width: 28, height: 28), Self.red)
        for i in 0..<5 { add(.times(i), "nat_dot", CGSize(width: 27, height: 27), Self.stationColor) }
        for i in 0..<2 { add(.caught(i), "nat_dot", CGSize(width: 23, height: 23), Self.red) }
        add(.again, "nat_dot", CGSize(width: 40, height: 40), Self.red)
        for i in 0..<2 { add(.shelf(i), "nat_dot", CGSize(width: 18, height: 18), Self.stationColor) }
        for i in 0..<3 { add(.mushroom(i), "nat_glow", CGSize(width: 100, height: 100), Self.stationColor) }
        for (l, n) in lamps {
            switch l {
            case .mushroom: n.core.zPosition = 4.9; n.halo.zPosition = 13.3; n.halo.size = CGSize(width: 130, height: 130)      // its light shows through the water
            case .shelf: n.core.zPosition = 12.2; n.halo.zPosition = 12.15
            default: break
            }
        }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "natBare") { return }
        #endif
        addPollen()
    }

    private func add(_ l: Lamp, _ image: String, _ size: CGSize, _ color: SKColor, turn: Bool = false, along s: NatShot? = nil) {
        let core = SKSpriteNode(imageNamed: image), halo = SKSpriteNode(imageNamed: "nat_glow")
        core.size = size
        halo.size = CGSize(width: size.width * 2.3, height: size.width * 2.3)
        for n in [core, halo] {
            n.position = Self.place(l)
            n.color = color
            n.colorBlendFactor = 1
            n.alpha = 0
            scene.addChild(n)
        }
        core.zPosition = -15
        halo.zPosition = -15.5
        if turn, let s { let q = Self.shotLine(s); core.zRotation = atan2(q.to.y - q.from.y, q.to.x - q.from.x) - .pi / 2 }
        lamps[l] = (core, halo)
        level[l] = 0
    }

    private func addPollen() {
        let e = SKEmitterNode()
        e.particleTexture = SKTexture(imageNamed: "nat_mote")
        e.particleBirthRate = 2.2
        e.particleLifetime = 11
        e.particlePositionRange = CGVector(dx: 560, dy: 1200)
        e.particleSpeed = 9
        e.particleSpeedRange = 8
        e.emissionAngleRange = .pi * 2
        e.xAcceleration = 1.2
        e.particleScale = 0.12
        e.particleScaleRange = 0.08
        e.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0, 0.75, 0.75, 0], times: [0, 0.2, 0.8, 1])
        e.position = CGPoint(x: 300, y: 700)
        e.zPosition = 24
        e.particleColorBlendFactor = 1
        scene.addChild(e)
        fireflies = e
    }

    func setNight(_ on: Bool) {
        isNight = on
        for s in painted {
            s.color = SKColor(red: 0.40, green: 0.47, blue: 0.78, alpha: 1)
            s.colorBlendFactor = on ? 1 : 0
        }
        if let e = fireflies as? SKEmitterNode {
            e.particleColor = on ? SKColor(red: 1, green: 0.95, blue: 0.4, alpha: 1) : SKColor(red: 0.80, green: 0.66, blue: 0.30, alpha: 1)
            e.particleBlendMode = on ? .add : .alpha
            e.particleBirthRate = on ? 5 : 2.2
            e.particleScale = on ? 0.22 : 0.12
        }
        for n in lamps.values { n.halo.blendMode = on ? .add : .alpha }
        reedLight.blendMode = on ? .add : .alpha
    }

    // MARK: Things that move

    func hitMushroom(_ i: Int) { mushroomBounce[i] = 1; caveFlare = 1 }
    func hitLily(at p: CGPoint) { lilyBounce = 1; ripple(at: p) }
    func ripple(at p: CGPoint) {
        ripples.removeAllActions()
        ripples.position = p
        ripples.setScale(0.25)
        ripples.alpha = 0.9
        ripples.run(.group([.scale(to: 1.1, duration: 0.8), .fadeOut(withDuration: 0.8)]))
    }
    func spun(_ speed: CGFloat) { spinSpeed = max(spinSpeed, min(50, speed / 45)) }
    /// The station's new front, with the old one fading behind it.
    func setStation(_ level: Int, animated: Bool) {
        guard level != stationLevel else { return }
        stationLevel = level
        let new = SKTexture(imageNamed: "nat_station_\(level)")
        guard animated else { station.texture = new; return }
        let ghost = station.copy() as! SKSpriteNode
        ghost.zPosition = 12.05
        scene.addChild(ghost)
        station.texture = new
        ghost.run(.sequence([.fadeOut(withDuration: 1.2), .removeFromParent()]))
        station.run(.sequence([.scale(to: 1.12, duration: 0.25), .scale(to: 1, duration: 0.5)]))
    }

    // MARK: Every frame

    func step(_ dt: CGFloat, game: NatGame, attract: Bool, ballUnderPond: Bool, ballOnPond: Bool) {
        time += dt
        let t = time
        var want: [Lamp: CGFloat] = [:]
        let blink: CGFloat = sin(t * 9) > 0 ? 1 : 0.12, slow = 0.62 + 0.38 * sin(t * 3.2)
        if attract {
            // the menu: a light runs out along every shot, then round the letters
            for (i, s) in NatShot.allCases.enumerated() {
                let f = (t * 1.1 - CGFloat(i) * 0.35).truncatingRemainder(dividingBy: 3)
                want[.shot(s)] = f > 1.0 && f < 1.9 ? 1 : 0
                if let h = s.habitat { for k in 0..<3 { want[.bait(h, k)] = f > 0.55 - CGFloat(k) * 0.2 && f < 1.5 - CGFloat(k) * 0.2 ? 1 : 0 } }
            }
            for i in 0..<4 { want[.letter(i)] = Int(t * 2) % 4 == i ? 1 : 0 }
            for (i, h) in [Habitat.sky, .grove, .pond, .cave].enumerated() { want[.surveyed(h)] = Int(t * 1.6) % 4 == i ? 1 : 0.1 }
        } else {
            for h in Habitat.allCases {
                let s = NatShot(h), n = game.need(h), have = game.bait[h] ?? 0
                let full = game.waiting.contains(h)
                for i in 0..<3 {
                    want[.bait(h, i)] = game.isMultiball ? (game.isLit(s) ? blink : 0) : full ? slow : i < have + (3 - n) ? 1 : 0
                }
                want[.shot(s)] = !game.isLit(s) ? 0 : game.isMultiball ? blink : have + 1 >= n ? blink : slow
                want[.surveyed(h)] = game.isMigrationReady ? blink : game.surveyed.contains(h) ? 1 : 0
            }
            if case .migration = game.mode, !game.isWindingDown {
                for h in Habitat.allCases { want[.shot(NatShot(h))] = 0; want[.surveyed(h)] = Int(t * 6) % 4 == Habitat.allCases.firstIndex(of: h)! ? 1 : 0.1 }
            }
            want[.shot(.station)] = game.isStationLit ? blink : 0.0
            for i in 0..<4 { want[.letter(i)] = game.letters[i] ? 1 : 0 }
            for i in 0..<5 { want[.times(i)] = game.multiplier >= i + 2 ? 1 : 0 }
            for i in 0..<2 { want[.caught(i)] = game.isExpeditionReady ? blink : game.sinceExpedition > i ? 1 : 0 }
            want[.net] = game.isNetLit ? slow : 0
            want[.guardRight] = game.isGuarded(left: false) ? slow : 0
            want[.again] = game.saveLeft > 0 ? (game.saveLeft < 3 ? blink : 1) : 0
            for i in 0..<2 { want[.shelf(i)] = game.stationLevel >= 2 ? (game.shelves.contains(i) ? 1 : slow * 0.4) : 0 }
            for i in 0..<3 { want[.mushroom(i)] = (game.skillLeft > 0 || game.ballOnPlunger) && game.litMushroom == i ? blink : isNight ? 0.35 : 0 }
        }
        let k = min(1, dt * 14)
        for (l, n) in lamps {
            let v = level[l]! + ((want[l] ?? 0) - level[l]!) * k
            level[l] = v
            n.core.alpha = v
            var glow: CGFloat = isNight ? 0.8 : 0.45
            if case .mushroom = l { glow = 0.9 }
            n.halo.alpha = v * glow
        }
        for i in mushrooms.indices {
            mushroomBounce[i] = max(0, mushroomBounce[i] - dt * 4)
            mushrooms[i].setScale(1 + 0.28 * mushroomBounce[i])
        }
        lilyBounce = max(0, lilyBounce - dt * 3.5)
        lily.setScale(1 + 0.22 * lilyBounce)
        lily.zRotation = 0.06 * sin(t * 0.8)
        for (i, h) in herons.enumerated() { h.zRotation += ((game.herons.contains(i) ? -1.25 : 0) - h.zRotation) * k; h.alpha = 1 }
        let canNetHere = game.quarry.map { $0.isStunned && $0.creature.habitat == .pond } ?? false
        reedLight.alpha += ((canNetHere ? blink : ballOnPond ? 0.35 : 0) - reedLight.alpha) * k
        stationGlow.alpha += ((game.isStationLit && !attract ? 0.35 + 0.35 * blink : isNight ? 0.3 : 0) - stationGlow.alpha) * k
        // The water opens on the cave while a ball is in it, stays open a while after, then closes slowly; a ball on the pond
        // itself needs its water at once. Before the launch the water only thins, to show the lit mushroom.
        if ballOnPond { caveLeft = 0 }
        else if ballUnderPond && !attract {
            if caveLeft == 0 { caveFlare = 1 }
            caveLeft = Self.caveSeconds
        } else { caveLeft = max(0, caveLeft - dt) }
        caveOpen += ((caveLeft > 0 ? 1 : 0) - caveOpen) * min(1, dt * (caveLeft > 0 ? 12 : ballOnPond ? 8 : 1.6))
        caveFlare = max(0, caveFlare - dt * 2.2)
        let isAiming = !attract && !ballOnPond && (game.ballOnPlunger || game.skillLeft > 0)
        water += ((isAiming ? 0.35 : 0.94) - water) * min(1, dt * 7)
        deck.alpha = water * (1 - caveOpen)
        cavern.alpha = caveOpen
        cavernGlow.alpha = caveOpen * min(1, 0.42 + 0.10 * sin(t * 2.6) + 0.55 * caveFlare)
        lily.alpha = 1 - 0.6 * caveOpen                           // it floats right over a mushroom
        if spinSpeed > 0 {
            spin += spinSpeed * dt
            spinSpeed = max(0, spinSpeed - dt * (14 + spinSpeed * 0.5))
            spinner.yScale = max(0.12, abs(cos(spin)))
        } else { spinner.yScale += (1 - spinner.yScale) * k }
    }
}
