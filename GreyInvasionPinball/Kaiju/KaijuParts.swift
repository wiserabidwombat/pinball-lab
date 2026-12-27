import SpriteKit
import UIKit
import CoreGraphics

// Pinball Lab Table 12 (Kaiju Protocol): comic-book grey-box parts.
// Crisp ink outlines, bright cyan/yellow/crimson accents, and clean SpriteKit physics.

// MARK: - Ball

final class KaijuBall: SKNode {
    var previousPosition: CGPoint = .zero
    var previousVelocity: CGVector = .zero
    var lastHitTime: TimeInterval = 0
    /// Steps this floor ball is ghosted from flippers while the VPX coil flipper model solves its upswing.
    var flipperGhostSteps: Int = 0 {
        didSet {
            guard (flipperGhostSteps > 0) != (oldValue > 0), !isPlunging else { return }
            applyPhysicsMasks()
        }
    }
    /// True while this ball is a live Railgun plasma shot (1-shots towers, 2x Kaiju Crit).
    var isRailgunShot: Bool = false {
        didSet {
            glow.isHidden = !isRailgunShot
        }
    }
    var isPlunging: Bool = true {
        didSet {
            applyPhysicsMasks()
        }
    }
    var armedOrbit: String? = nil
    var armedOrbitAt: TimeInterval = 0
    var heldByToy: Bool = false
    /// Timestamp until which this ball counts as a live Upper 3rd Flipper Cross-Table Plasma Shot.
    var upperFlipperShotUntil: TimeInterval = 0
    /// World-space parallax offset updated each frame by KaijuTableScene.
    var parallaxShift: CGPoint = .zero
    /// Vertical height above (or below) the playfield floor in points (0 = floor, >0 = elevated ramp, <0 = recessed subway).
    var elevation: CGFloat = 0

    func applyPhysicsMasks() {
        guard let body = physicsBody else { return }
        if isPlunging {
            body.categoryBitMask = KaijuPhysicsCategory.plungeBall
            body.collisionBitMask = KaijuPhysicsCategory.plungeBallCollisions
        } else if flipperGhostSteps > 0 {
            body.categoryBitMask = KaijuPhysicsCategory.ghostBall
            body.collisionBitMask = KaijuPhysicsCategory.ghostBallCollisions
        } else {
            body.categoryBitMask = KaijuPhysicsCategory.ball
            body.collisionBitMask = KaijuPhysicsCategory.floorBallCollisions
        }
    }

    private let visual = SKNode()
    private let shadow: SKSpriteNode
    private let rollSprite: SKSpriteNode
    private let glintNode: SKSpriteNode
    private let glow: SKShapeNode
    private var rollPhase: CGFloat = 0
    private var lastRollPos: CGPoint = .zero
    private static let obliqueLift = KaijuTableLayout.ballRadius * KaijuTableLayout.oblique
    private static let shadowOffset = CGVector(dx: 4, dy: -4)

    /// Smooth, luminous Crystal Caliburn-style polished steel pinball texture (no hard horizon stripe).
    private static let chromeBallTexture: SKTexture = {
        let side = 160
        var pixels = [UInt8](repeating: 0, count: side * side * 4)

        func clamp01(_ v: Double) -> Double { min(max(v, 0.0), 1.0) }
        func smooth(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
            let t = clamp01((x - e0) / (e1 - e0))
            return t * t * (3.0 - 2.0 * t)
        }
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

        // Upper-left overhead cabinet key light + lower-right soft bounce light
        let kl = sqrt(0.36 * 0.36 + 0.44 * 0.44 + 0.82 * 0.82)
        let kx = -0.36 / kl, ky = 0.44 / kl, kz = 0.82 / kl
        let bl = sqrt(0.55 * 0.55 + 0.52 * 0.52 + 0.65 * 0.65)
        let bx = 0.55 / bl, by = -0.52 / bl, bz = 0.65 / bl

        for iy in 0..<side {
            let ny = 1.0 - (Double(iy) + 0.5) / Double(side) * 2.0
            let py = ny * 1.04
            for ix in 0..<side {
                let nx = (Double(ix) + 0.5) / Double(side) * 2.0 - 1.0
                let px = nx * 1.04
                let r2 = px * px + py * py
                let r = sqrt(r2)
                let alpha = 1.0 - smooth(0.93, 1.0, r)
                guard alpha > 0.004 else { continue }

                let nz = sqrt(max(0.001, 1.0 - min(r2, 0.999)))

                // Smooth spherical metallic steel shading (bright silver dome -> soft steel crescent shadow)
                let ndl = max(px * kx + py * ky + nz * kz, 0.0)
                let baseTone = pow(ndl, 0.72)

                // Cool-silver polished steel ramp (bright enough to pop off dark water, rich enough to look 3D)
                var cr = mix(0.22, 0.84, baseTone)
                var cg = mix(0.26, 0.88, baseTone)
                var cb = mix(0.33, 0.94, baseTone)

                // Soft lower-right ambient bounce crescent (classic Crystal Caliburn 3D sphere depth)
                let bounce = max(px * bx + py * by + nz * bz, 0.0)
                let rimFactor = smooth(0.45, 0.90, r)
                let bounceGlow = pow(bounce, 2.2) * rimFactor * 0.36
                cr += bounceGlow * 0.88
                cg += bounceGlow * 0.94
                cb += bounceGlow * 1.05

                // Crisp white studio window catchlight + soft chrome bloom
                let specSharp = pow(ndl, 48.0) * 0.95
                let specSoft  = pow(ndl, 9.0) * 0.24
                cr += specSharp + specSoft
                cg += specSharp + specSoft
                cb += specSharp + specSoft

                // Razor-thin dark steel outer edge so the ball stays crisp over bright explosions too
                let edgeBevel = smooth(0.86, 0.98, r)
                let bevelMul = mix(1.0, 0.28, edgeBevel)
                cr = clamp01(cr * bevelMul)
                cg = clamp01(cg * bevelMul)
                cb = clamp01(cb * bevelMul)

                let idx = (iy * side + ix) * 4
                pixels[idx + 0] = UInt8((cr * alpha * 255.0).rounded())
                pixels[idx + 1] = UInt8((cg * alpha * 255.0).rounded())
                pixels[idx + 2] = UInt8((cb * alpha * 255.0).rounded())
                pixels[idx + 3] = UInt8((alpha * 255.0).rounded())
            }
        }

        let cs = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cg = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: side * 4, space: cs, bitmapInfo: bitmapInfo,
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
            return SKTexture()
        }
        return SKTexture(cgImage: cg)
    }()

    /// Subtle circular reflected-environment flecks that rotate & roll with ball velocity so movement feels physically real.
    private static let rollSheenTexture: SKTexture = {
        let side: CGFloat = 96
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let g = ctx.cgContext
            let c = CGPoint(x: side / 2, y: side / 2)
            let rad = side * 0.44
            g.addEllipse(in: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2))
            g.clip()

            // Subtle curved metallic reflection arcs & micro-specks that convey true spherical spin
            let flecks: [(CGPoint, CGFloat, CGFloat, CGFloat, UIColor)] = [
                (CGPoint(x: c.x - 14, y: c.y + 10), 16, 6, -0.5, UIColor(white: 1.0, alpha: 0.26)),
                (CGPoint(x: c.x + 15, y: c.y - 12), 18, 5, 0.7,  UIColor(red: 0.12, green: 0.18, blue: 0.28, alpha: 0.28)),
                (CGPoint(x: c.x + 10, y: c.y + 16), 12, 4, 1.1,  UIColor(white: 1.0, alpha: 0.22)),
                (CGPoint(x: c.x - 16, y: c.y - 14), 14, 5, -0.9, UIColor(red: 0.10, green: 0.15, blue: 0.24, alpha: 0.24)),
                (CGPoint(x: c.x + 2,  y: c.y - 2),  10, 4, 0.3,  UIColor(white: 1.0, alpha: 0.16)),
            ]
            for (pt, w, h, ang, col) in flecks {
                g.saveGState()
                g.translateBy(x: pt.x, y: pt.y)
                g.rotate(by: ang)
                col.setFill()
                g.fillEllipse(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                g.restoreGState()
            }
        }
        return SKTexture(image: img)
    }()

    private static let glintTexture: SKTexture = {
        let side: CGFloat = 48
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let colors = [
                UIColor(white: 1.0, alpha: 0.92).cgColor,
                UIColor(white: 1.0, alpha: 0.28).cgColor,
                UIColor(white: 1.0, alpha: 0.0).cgColor,
            ] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.42, 1])!
            let c = CGPoint(x: side / 2, y: side / 2)
            ctx.cgContext.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: side / 2, options: [])
        }
        return SKTexture(image: img)
    }()

    private static let contactShadowTexture: SKTexture = {
        let side: CGFloat = 64
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let colors = [
                UIColor(white: 0, alpha: 0.58).cgColor,
                UIColor(white: 0, alpha: 0.28).cgColor,
                UIColor(white: 0, alpha: 0.0).cgColor,
            ] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.52, 1])!
            let c = CGPoint(x: side / 2, y: side / 2)
            ctx.cgContext.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: side / 2, options: [])
        }
        return SKTexture(image: img)
    }()

    override init() {
        let r = KaijuTableLayout.ballRadius
        shadow = SKSpriteNode(texture: Self.contactShadowTexture, size: CGSize(width: r * 2.55, height: r * 2.55))
        shadow.zPosition = -2

        glow = SKShapeNode(circleOfRadius: r + 4)
        glow.fillColor = SKColor(red: 0.10, green: 0.92, blue: 1.0, alpha: 0.35)
        glow.strokeColor = SKColor(red: 1.0, green: 0.92, blue: 0.25, alpha: 0.95)
        glow.lineWidth = 2.0
        glow.isHidden = true

        let sprite = SKSpriteNode(texture: Self.chromeBallTexture, size: CGSize(width: r * 2.10, height: r * 2.10))
        sprite.lightingBitMask = 0

        rollSprite = SKSpriteNode(texture: Self.rollSheenTexture, size: CGSize(width: r * 1.92, height: r * 1.92))
        rollSprite.lightingBitMask = 0
        rollSprite.zPosition = 0.5

        glintNode = SKSpriteNode(texture: Self.glintTexture, size: CGSize(width: r * 0.85, height: r * 0.85))
        glintNode.blendMode = .add
        glintNode.alpha = 0.55
        glintNode.zPosition = 1

        super.init()
        visual.addChild(glow)
        visual.addChild(sprite)
        visual.addChild(rollSprite)
        visual.addChild(glintNode)
        BallHighlight.attach(to: visual, radius: r)   // Settings: ball highlight

        zPosition = 50
        addChild(shadow)
        addChild(visual)

        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = true
        body.mass = KaijuTableLayout.ballMass
        body.restitution = KaijuTableLayout.ballRestitution
        body.friction = 0.02
        body.linearDamping = 0.0
        body.angularDamping = 0.15
        body.usesPreciseCollisionDetection = true
        body.allowsRotation = true
        body.categoryBitMask = KaijuPhysicsCategory.plungeBall
        body.collisionBitMask = KaijuPhysicsCategory.plungeBallCollisions
        body.contactTestBitMask = KaijuPhysicsCategory.floorBallContacts
        physicsBody = body
        updateLook()
    }

    /// Keeps overhead specular fixed while rolling the surface sheen along actual ball travel.
    func updateLook() {
        if elevation > 0.5 {
            zPosition = 58
        } else if elevation < -0.5 {
            zPosition = -17.5
        } else {
            zPosition = 50
        }

        let a = -zRotation
        let ca = cos(a), sa = sin(a)
        visual.zRotation = a
        let lift: CGFloat = elevation >= 0
            ? (KaijuTableLayout.ballRadius + elevation) * KaijuTableLayout.oblique
            : 0
        let sx = parallaxShift.x
        let sy = parallaxShift.y + lift
        visual.position = CGPoint(x: sx * ca - sy * sa, y: sx * sa + sy * ca)

        let scale: CGFloat = elevation > 0
            ? (1.0 + elevation * 0.0024)
            : (elevation < 0 ? 0.84 : 1.0)
        visual.setScale(scale)
        visual.alpha = elevation < 0 ? 0.86 : 1.0

        shadow.zRotation = a
        if elevation < -0.5 {
            shadow.alpha = 0
        } else {
            let elev = max(0, elevation)
            shadow.alpha = max(0.25, 1.0 - elev * 0.012)
            shadow.setScale(1.0 + elev * 0.006)
            let sdx = Self.shadowOffset.dx + elev * 0.24
            let sdy = Self.shadowOffset.dy - elev * 0.20
            shadow.position = CGPoint(x: sdx * ca - sdy * sa, y: sdx * sa + sdy * ca)
        }

        // True rolling illusion: spin surface reflection flecks based on actual distance traveled
        let r = KaijuTableLayout.ballRadius
        let dx = position.x - lastRollPos.x
        let dy = position.y - lastRollPos.y
        let dist = hypot(dx, dy)
        if dist > 0.05 && dist < 80 {
            let dirSign: CGFloat = (dx - dy) >= 0 ? -1 : 1
            rollPhase += (dist / r) * dirSign
            rollSprite.zRotation = rollPhase + zRotation * 0.5
        }
        lastRollPos = position

        // Subtle overhead cabinet catchlight shift as the ball traverses the table
        let sz = KaijuTableLayout.worldSize
        let ux = min(max(position.x / sz.width, 0), 1)
        let uy = min(max(position.y / sz.height, 0), 1)
        glintNode.position = CGPoint(x: -r * 0.30 + (0.5 - ux) * r * 0.22,
                                     y: r * 0.32 + (0.5 - uy) * r * 0.18)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func clampSpeed() {
        guard let body = physicsBody, !heldByToy else { return }
        let v = body.velocity
        let speed = hypot(v.dx, v.dy)
        let cap = KaijuTableLayout.maxBallSpeed
        if speed > cap, speed > 0 {
            let s = cap / speed
            body.velocity = CGVector(dx: v.dx * s, dy: v.dy * s)
        }
    }
}

// MARK: - Flipper (CHOMP! real-scale VPX coil + 0.5 ms sub-stepped flipper model)

final class KaijuFlipper: SKNode {
    enum Side { case left, right }

    let side: Side
    var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            if isPressed { haptic.impactOccurred() }
        }
    }

    private let raiseSign: CGFloat
    private let restRotation: CGFloat
    private let haptic = Haptic(style: .light)
    private let length: CGFloat
    private let pivotRadius: CGFloat
    private let tipRadius: CGFloat
    private let travel: CGFloat = KaijuTableLayout.flipperTravel
    private var raisedAtStep: CGFloat = 0
    private var stepDt: CGFloat = 1.0 / 120

    // VPX coil upswing state (exact CHOMP! model)
    private var coilOmega: CGFloat = 0
    private var pressedFor: CGFloat = 0
    private var swingPath: [CGFloat] = []
    private var swingStepH: CGFloat = 0
    var isSwingingUp: Bool { !swingPath.isEmpty }

    init(side: Side, pivot: CGPoint,
         length: CGFloat = KaijuTableLayout.flipperLength,
         pivotRadius: CGFloat = KaijuTableLayout.flipperPivotRadius,
         tipRadius: CGFloat = KaijuTableLayout.flipperTipRadius) {
        self.side = side
        self.length = length
        self.pivotRadius = pivotRadius
        self.tipRadius = tipRadius
        raiseSign = side == .left ? 1 : -1
        restRotation = -raiseSign * KaijuTableLayout.flipperRestAngle
        super.init()
        position = pivot
        zRotation = restRotation
        zPosition = 40
        buildShape()
        haptic.prepare()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func attach(to scene: SKScene) {
        scene.addChild(self)
        physicsBody?.pinned = true
    }

    private var raised: CGFloat { (zRotation - restRotation) * raiseSign }

    func step(dt: CGFloat) {
        guard let body = physicsBody, dt > 0 else { return }
        let slack: CGFloat = 0.05
        if raised < -slack || raised > travel + slack {
            zRotation = restRotation + raiseSign * min(max(raised, 0), travel)
        }
        raisedAtStep = raised
        stepDt = dt

        swingPath = []
        if !isPressed { pressedFor = 0; coilOmega = 0 }
        if KaijuTableLayout.flipperModel, isPressed, raised < travel - 0.01 {
            let n = max(1, Int((dt / 0.0005).rounded(.up)))
            let h = dt / CGFloat(n)
            var r = max(raised, 0), w = coilOmega
            var path: [CGFloat] = [r]
            for _ in 0..<n {
                pressedFor += h
                let pull = 1 - exp(-pressedFor / KaijuTableLayout.flipperCoilRamp)
                w = min(w + KaijuTableLayout.flipperCoilAccel * pull * h, KaijuTableLayout.flipperMaxSpeed)
                r += w * h
                if r >= travel { r = travel; w = 0 }
                path.append(r)
            }
            coilOmega = w
            swingPath = path
            swingStepH = h
            body.angularVelocity = 0
            zRotation = restRotation + raiseSign * r
            return
        }
        if KaijuTableLayout.flipperModel { coilOmega = 0 }

        let target: CGFloat = isPressed ? travel : 0
        let wanted = (target - raised) / dt
        let speed = min(max(wanted, -KaijuTableLayout.flipperDownSpeed), KaijuTableLayout.flipperUpSpeed)
        body.isResting = false
        body.angularVelocity = raiseSign * speed
        let bounce = KaijuTableLayout.flipperRestitution
        if body.restitution != bounce { body.restitution = bounce }
    }

    func reaches(_ p: CGPoint, ballRadius R: CGFloat) -> Bool {
        hypot(p.x - position.x, p.y - position.y) < length + pivotRadius + R + 14
    }

    private func halfThickness(_ along: CGFloat) -> CGFloat {
        pivotRadius + (tipRadius - pivotRadius) * min(max(along / length, 0), 1)
    }

    private func armDirection(_ theta: CGFloat) -> CGVector {
        side == .left ? CGVector(dx: cos(theta), dy: sin(theta)) : CGVector(dx: -cos(theta), dy: -sin(theta))
    }

    @discardableResult
    func solveSwing(_ ball: KaijuBall, ballRadius R: CGFloat) -> Bool {
        guard swingPath.count > 1, let body = ball.physicsBody else { return false }
        let p0 = ball.previousPosition
        guard reaches(p0, ballRadius: R) else { return false }
        let g = (scene?.physicsWorld.gravity.dy ?? KaijuTableLayout.gravity) * 150
        var px = p0.x, py = p0.y
        var vx = ball.previousVelocity.dx, vy = ball.previousVelocity.dy
        let h = swingStepH
        var touched = false
        for i in 1..<swingPath.count {
            let theta = restRotation + raiseSign * swingPath[i]
            let omega = raiseSign * (swingPath[i] - swingPath[i - 1]) / h
            vy += g * h
            px += vx * h
            py += vy * h
            let arm = armDirection(theta)
            let dx = px - position.x, dy = py - position.y
            let along = min(max(dx * arm.dx + dy * arm.dy, 0), length)
            let qx = position.x + along * arm.dx, qy = position.y + along * arm.dy
            var nx = px - qx, ny = py - qy
            let dist = hypot(nx, ny)
            let half = halfThickness(along)
            guard dist < half + R, dist > 0.001 else { continue }
            nx /= dist; ny /= dist
            touched = true
            px = qx + nx * (half + R)
            py = qy + ny * (half + R)
            let cx = qx + nx * half - position.x, cy = qy + ny * half - position.y
            let rvx = vx + omega * cy, rvy = vy - omega * cx
            let vn = rvx * nx + rvy * ny
            guard vn < 0 else { continue }
            let e = -vn < KaijuTableLayout.flipperBounceThreshold ? 0
                : KaijuTableLayout.flipperElasticity / (1 + KaijuTableLayout.flipperElasticityFalloff * -vn / 1000)
            let jn = -(1 + e) * vn
            var tx = rvx - vn * nx, ty = rvy - vn * ny
            let vt = hypot(tx, ty)
            var dvt: CGFloat = 0
            if vt > 0.001 {
                tx /= vt; ty /= vt
                dvt = min(KaijuTableLayout.flipperRubberFriction * jn, 2.0 / 7.0 * vt)
            }
            vx += jn * nx - dvt * tx
            vy += jn * ny - dvt * ty
        }
        guard touched else { return false }
        ball.position = CGPoint(x: px, y: py)
        body.velocity = CGVector(dx: vx, dy: vy)
        return true
    }

    func flipAssist(_ body: SKPhysicsBody, ballAt p: CGPoint, ballRadius: CGFloat) {
        let swung = raised - raisedAtStep
        guard isPressed, swung > 0.02, stepDt > 1.0 / 90 else { return }
        let omega = min(swung / stepDt, KaijuTableLayout.flipperUpSpeed)
        let dx = p.x - position.x, dy = p.y - position.y
        let c = cos(zRotation), s = sin(zRotation)
        let lx = dx * c + dy * s
        let ly = -dx * s + dy * c
        let along = side == .left ? lx : -lx
        guard along > -pivotRadius, along < length, ly > 0 else { return }
        let t = min(max(along / length, 0), 1)
        let half = pivotRadius + (tipRadius - pivotRadius) * t
        guard ly - half - ballRadius < 3 else { return }
        let surface = omega * max(along, 0)
        let n = CGVector(dx: -s, dy: c)
        let v = body.velocity
        let vn = v.dx * n.dx + v.dy * n.dy
        guard vn < surface else { return }
        body.velocity = CGVector(dx: v.dx + (surface - vn) * n.dx, dy: v.dy + (surface - vn) * n.dy)
    }

    private func buildShape() {
        let len = length, r0 = pivotRadius, r1 = tipRadius
        let dir: CGFloat = side == .left ? 1 : -1
        let tip = CGPoint(x: dir * len, y: 0)

        let outline = CGMutablePath()
        outline.addArc(center: .zero, radius: r0, startAngle: .pi / 2, endAngle: 3 * .pi / 2, clockwise: false)
        outline.addLine(to: CGPoint(x: len, y: -r1))
        outline.addArc(center: CGPoint(x: len, y: 0), radius: r1, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
        outline.closeSubpath()
        var mirror = CGAffineTransform(scaleX: dir, y: 1)
        let path = outline.copy(using: &mirror) ?? outline

        let imageName = side == .left ? "kaiju_flipper_l" : "kaiju_flipper_r"
        if let sprite = KaijuTableLayout.artSprite(imageName) {
            sprite.size = CGSize(width: 112 * len / KaijuTableLayout.flipperLength,
                                 height: 36 * r0 / KaijuTableLayout.flipperPivotRadius)
            sprite.anchorPoint = CGPoint(x: side == .left ? 18.0 / 112.0 : 94.0 / 112.0, y: 0.5)
            addChild(sprite)
        } else {
            let shape = SKShapeNode(path: path)
            shape.fillColor = SKColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 1)
            shape.strokeColor = SKColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
            shape.lineWidth = 3.0
            shape.lineJoin = .round
            addChild(shape)

            let hub = SKShapeNode(circleOfRadius: r0 * 0.45)
            hub.fillColor = SKColor(red: 0.92, green: 0.20, blue: 0.22, alpha: 1)
            hub.strokeColor = SKColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
            hub.lineWidth = 1.8
            addChild(hub)
        }

        let quadPoints: [CGPoint] = side == .left
            ? [CGPoint(x: 0, y: -r0), CGPoint(x: len, y: -r1), CGPoint(x: len, y: r1), CGPoint(x: 0, y: r0)]
            : [CGPoint(x: 0, y: r0), CGPoint(x: -len, y: r1), CGPoint(x: -len, y: -r1), CGPoint(x: 0, y: -r0)]
        let quad = CGMutablePath()
        quad.addLines(between: quadPoints)
        quad.closeSubpath()

        let body = SKPhysicsBody(bodies: [
            SKPhysicsBody(circleOfRadius: r0),
            SKPhysicsBody(circleOfRadius: r1, center: tip),
            SKPhysicsBody(polygonFrom: quad),
        ])
        body.isDynamic = true
        body.allowsRotation = true
        body.affectedByGravity = false
        body.mass = KaijuTableLayout.flipperMass
        body.angularDamping = 0
        body.linearDamping = 0
        body.friction = KaijuTableLayout.flipperFriction
        body.restitution = KaijuTableLayout.flipperRestitution
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = KaijuPhysicsCategory.flipper
        body.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall
        body.contactTestBitMask = KaijuPhysicsCategory.none
        physicsBody = body
    }
}

// MARK: - Slingshot

final class KaijuSlingshot: SKNode {
    let kickNormal: CGVector
    let isLeft: Bool
    let anchorPoint: CGPoint
    /// Visual holder shifted by KaijuParallax (physics stay anchored on the floor).
    let art = SKNode()
    private let bodyShape: SKShapeNode?
    private let flashOverlay: SKShapeNode
    private var lastFire: TimeInterval = -1

    init(top: CGPoint, corner: CGPoint, tip: CGPoint) {
        isLeft = corner.x < KaijuTableLayout.mirrorSum / 2
        anchorPoint = CGPoint(x: (top.x + corner.x + tip.x) / 3, y: (top.y + corner.y + tip.y) / 3)
        let dx = tip.x - top.x, dy = tip.y - top.y
        let len = max(hypot(dx, dy), 0.001)
        var nx = -dy / len, ny = dx / len
        let cx = corner.x - top.x, cy = corner.y - top.y
        if nx * cx + ny * cy > 0 { nx = -nx; ny = -ny }
        kickNormal = CGVector(dx: nx, dy: ny)

        let path = CGMutablePath()
        path.move(to: top)
        path.addLine(to: corner)
        path.addLine(to: tip)
        path.closeSubpath()

        flashOverlay = SKShapeNode(path: path)
        flashOverlay.fillColor = SKColor(red: 1.0, green: 0.90, blue: 0.30, alpha: 1)
        flashOverlay.strokeColor = .clear
        flashOverlay.blendMode = .add
        flashOverlay.alpha = 0

        let spriteName = isLeft ? "kaiju_sling_l" : "kaiju_sling_r"
        let bakedSprite = KaijuTableLayout.artSprite(spriteName)
        if let bakedSprite {
            let cxBox = (min(top.x, corner.x, tip.x) + max(top.x, corner.x, tip.x)) / 2
            let cyBox = (min(top.y, corner.y, tip.y) + max(top.y, corner.y, tip.y)) / 2
            bakedSprite.position = CGPoint(x: cxBox, y: cyBox)
            bodyShape = nil
            super.init()
            art.addChild(bakedSprite)
            art.addChild(flashOverlay)
        } else {
            let shape = SKShapeNode(path: path)
            shape.fillColor = SKColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 1)
            shape.strokeColor = SKColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 1)
            shape.lineWidth = 3.0
            shape.lineJoin = .round
            bodyShape = shape
            super.init()
            art.addChild(shape)
            art.addChild(flashOverlay)
        }

        zPosition = 20
        addChild(art)

        // Passive walls on the back and bottom edges
        let backWall = SKNode()
        let backPath = CGMutablePath()
        backPath.move(to: top)
        backPath.addLine(to: corner)
        backPath.addLine(to: tip)
        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        let backBody = SKPhysicsBody(edgeChainFrom: backPath)
        backBody.restitution = KaijuTableLayout.wallRestitution
        backBody.friction = KaijuTableLayout.wallFriction
        backBody.categoryBitMask = KaijuPhysicsCategory.wall
        backBody.collisionBitMask = allBalls
        backWall.physicsBody = backBody
        addChild(backWall)

        // Active kicker face
        let p0 = CGPoint(x: top.x + dx * KaijuTableLayout.slingKickFrom,
                         y: top.y + dy * KaijuTableLayout.slingKickFrom)
        let p1 = CGPoint(x: top.x + dx * KaijuTableLayout.slingKickTo,
                         y: top.y + dy * KaijuTableLayout.slingKickTo)
        let face = SKNode()
        face.name = "slingFace"
        let faceBody = SKPhysicsBody(edgeFrom: p0, to: p1)
        faceBody.restitution = 0.2
        faceBody.friction = 0.05
        faceBody.categoryBitMask = KaijuPhysicsCategory.sling
        faceBody.collisionBitMask = allBalls
        faceBody.contactTestBitMask = allBalls
        face.physicsBody = faceBody
        addChild(face)

        // Corner rubber posts (physics always active; vector discs shown only when baked sprite is absent)
        for (pt, rad) in [(top, KaijuTableLayout.slingTopPostRadius),
                          (corner, KaijuTableLayout.slingCornerPostRadius),
                          (tip, KaijuTableLayout.slingTipPostRadius)] {
            let post: SKNode
            if bakedSprite == nil {
                let disc = SKShapeNode(circleOfRadius: rad)
                disc.fillColor = SKColor(red: 0.92, green: 0.22, blue: 0.24, alpha: 1)
                disc.strokeColor = SKColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
                disc.lineWidth = 1.8
                post = disc
            } else {
                post = SKNode()
            }
            post.position = pt
            let pb = SKPhysicsBody(circleOfRadius: rad)
            pb.isDynamic = false
            pb.restitution = 0.15
            pb.categoryBitMask = KaijuPhysicsCategory.wall
            pb.collisionBitMask = allBalls
            post.physicsBody = pb
            addChild(post)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func kick(ball: KaijuBall, now: TimeInterval) -> Bool {
        guard now - lastFire > 0.09, let body = ball.physicsBody else { return false }
        lastFire = now
        let s = KaijuTableLayout.slingKickSpeed
        body.velocity = CGVector(dx: kickNormal.dx * s, dy: kickNormal.dy * s)
        flash()
        return true
    }

    func flash() {
        flashOverlay.removeAllActions()
        flashOverlay.alpha = 0.72
        flashOverlay.run(.fadeOut(withDuration: 0.14))
        bodyShape?.fillColor = SKColor(red: 1.0, green: 0.90, blue: 0.30, alpha: 1)
        bodyShape?.run(.sequence([
            .wait(forDuration: 0.08),
            .run { [weak self] in self?.bodyShape?.fillColor = SKColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 1) }
        ]))
    }
}

// MARK: - Reactor Pop Bumper

final class KaijuBumper: SKNode {
    /// Visual holder shifted by KaijuParallax (physics stays anchored at floor `position`).
    let art = SKNode()
    /// Dynamic SKLightNode flashing electric cyan across nearby chrome and balls on hit.
    let light = SKLightNode()
    private let visualTarget: SKNode
    private let flashDisc: SKShapeNode
    private var lastHit: TimeInterval = -1

    init(at point: CGPoint, radius: CGFloat = KaijuTableLayout.bumperRadius) {
        flashDisc = SKShapeNode(circleOfRadius: radius - 1)
        flashDisc.position = CGPoint(x: 0, y: 7.5)
        flashDisc.fillColor = SKColor(red: 0.45, green: 0.96, blue: 1.0, alpha: 1)
        flashDisc.strokeColor = .clear
        flashDisc.blendMode = .add
        flashDisc.alpha = 0

        if let sprite = KaijuTableLayout.artSprite("kaiju_bumper") {
            visualTarget = sprite
            super.init()
            art.addChild(sprite)
        } else {
            let group = SKNode()
            let ring = SKShapeNode(circleOfRadius: radius)
            ring.fillColor = SKColor(red: 0.12, green: 0.80, blue: 0.95, alpha: 1)
            ring.strokeColor = SKColor(red: 0.06, green: 0.08, blue: 0.12, alpha: 1)
            ring.lineWidth = 3.0
            let cap = SKShapeNode(circleOfRadius: radius * 0.62)
            cap.fillColor = SKColor(red: 1.0, green: 0.86, blue: 0.20, alpha: 1)
            cap.strokeColor = SKColor(red: 0.06, green: 0.08, blue: 0.12, alpha: 1)
            cap.lineWidth = 2.0
            group.addChild(ring)
            group.addChild(cap)
            visualTarget = group
            super.init()
            art.addChild(group)
        }

        position = point
        zPosition = 25
        addChild(art)
        art.addChild(flashDisc)

        light.categoryBitMask = KaijuLighting.category
        light.falloff = KaijuLighting.falloff
        light.ambientColor = KaijuLighting.ambientShare
        light.lightColor = .black
        light.isEnabled = KaijuLighting.mode != 2
        art.addChild(light)

        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.isDynamic = false
        body.restitution = 0.2
        body.categoryBitMask = KaijuPhysicsCategory.bumper
        body.collisionBitMask = allBalls
        body.contactTestBitMask = allBalls
        physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func kick(ball: KaijuBall, now: TimeInterval) -> Bool {
        guard now - lastHit > 0.06, let body = ball.physicsBody else { return false }
        lastHit = now
        let dx = ball.position.x - position.x
        let dy = ball.position.y - position.y
        let len = max(hypot(dx, dy), 0.001)
        let s = KaijuTableLayout.bumperKickSpeed
        body.velocity = CGVector(dx: dx / len * s, dy: dy / len * s)
        flashDisc.removeAllActions()
        flashDisc.alpha = 0.72
        flashDisc.run(.fadeOut(withDuration: 0.18))
        if KaijuLighting.mode == 0 {
            light.removeAction(forKey: "flash")
            light.lightColor = KaijuLighting.flash(1, r: 0.35, g: 0.94, b: 1.0)
            let d = CGFloat(KaijuLighting.flashDuration)
            light.run(.customAction(withDuration: KaijuLighting.flashDuration) { node, t in
                (node as? SKLightNode)?.lightColor = KaijuLighting.flash(max(0, 1 - t / d), r: 0.35, g: 0.94, b: 1.0)
            }, withKey: "flash")
        }
        visualTarget.removeAction(forKey: "pop")
        visualTarget.run(.sequence([
            .scale(to: 1.14, duration: 0.04),
            .scale(to: 1.0, duration: 0.11),
        ]), withKey: "pop")
        return true
    }

    /// Visual-only glow used by the attract-mode light sweep (zero physics side effects).
    func setAttractLit(_ lit: Bool) {
        flashDisc.removeAllActions()
        flashDisc.alpha = lit ? 0.68 : 0
        if KaijuLighting.mode == 0 {
            light.removeAction(forKey: "flash")
            light.lightColor = lit ? KaijuLighting.flash(0.75, r: 0.35, g: 0.94, b: 1.0) : .black
        }
    }
}

// MARK: - Rollover Lane Sensor + Lamp

final class KaijuRollover: SKNode {
    let id: String
    var isLit = false {
        didSet { updateLamp() }
    }
    private let lamp: SKShapeNode
    private let label: SKLabelNode
    private var lastTrigger: TimeInterval = -1

    init(id: String, letter: String, sensorAt: CGPoint, lampAt: CGPoint) {
        self.id = id
        lamp = SKShapeNode(circleOfRadius: 11)
        lamp.position = CGPoint(x: lampAt.x - sensorAt.x, y: lampAt.y - sensorAt.y)
        lamp.lineWidth = 2.0
        lamp.strokeColor = SKColor(red: 0.06, green: 0.08, blue: 0.12, alpha: 1)

        label = SKLabelNode(text: letter)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 12
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        lamp.addChild(label)

        super.init()
        position = sensorAt
        zPosition = 12
        addChild(lamp)

        let wire = SKShapeNode(rectOf: CGSize(width: 4, height: 18), cornerRadius: 2)
        wire.fillColor = SKColor(white: 0.78, alpha: 0.85)
        wire.strokeColor = .clear
        addChild(wire)

        let body = SKPhysicsBody(rectangleOf: KaijuTableLayout.laneSensorSize)
        body.isDynamic = false
        body.categoryBitMask = KaijuPhysicsCategory.rollover
        body.collisionBitMask = KaijuPhysicsCategory.none
        body.contactTestBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        physicsBody = body
        updateLamp()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func canTrigger(now: TimeInterval) -> Bool {
        guard now - lastTrigger > 0.25 else { return false }
        lastTrigger = now
        return true
    }

    private func updateLamp() {
        lamp.fillColor = isLit
            ? SKColor(red: 1.0, green: 0.86, blue: 0.20, alpha: 1)
            : SKColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 1)
        label.fontColor = isLit ? .black : SKColor(white: 0.72, alpha: 1)
    }
}

// MARK: - Toy 1: Destructible City Skyline Tower

final class KaijuTower: SKNode {
    let id: String
    let displayName: String
    let towerSize: CGSize
    /// Visual holder shifted by KaijuParallax (physics stay anchored on the floor).
    let art = SKNode()
    private(set) var hp: Int = KaijuTableLayout.towerMaxHP
    var isCollapsed: Bool { hp <= 0 }

    private let building: SKShapeNode?
    private let cracks: SKShapeNode?
    private let rubble: SKShapeNode?
    private let spriteIntact: SKSpriteNode?
    private let spriteDamaged: SKSpriteNode?
    private let spriteRubble: SKSpriteNode?
    private let baseShadow: SKShapeNode
    private let rimGlow: SKShapeNode
    private let hpPill: SKShapeNode
    private let hpLabel: SKLabelNode
    private var windows: [SKShapeNode] = []
    private var lastHit: TimeInterval = -1

    init(id: String, name: String, center: CGPoint, size: CGSize) {
        self.id = id
        self.displayName = name
        self.towerSize = size

        let isCenter = (id == "towerC")
        let accentColor = isCenter
            ? SKColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 1)
            : SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 1)

        baseShadow = SKShapeNode(rectOf: CGSize(width: size.width + 10, height: size.height + 10), cornerRadius: 6)
        baseShadow.position = CGPoint(x: 5, y: -6)
        baseShadow.fillColor = SKColor(white: 0, alpha: 0.65)
        baseShadow.strokeColor = .clear
        baseShadow.zPosition = -2

        rimGlow = SKShapeNode(rectOf: CGSize(width: size.width + 8, height: size.height + 8), cornerRadius: 5)
        rimGlow.fillColor = accentColor.withAlphaComponent(0.14)
        rimGlow.strokeColor = accentColor
        rimGlow.lineWidth = 2.4
        rimGlow.glowWidth = 5.5
        rimGlow.zPosition = -1

        hpPill = SKShapeNode(rectOf: CGSize(width: 40, height: 15), cornerRadius: 4)
        hpPill.position = CGPoint(x: 0, y: -size.height * 0.5 - 12)
        hpPill.fillColor = SKColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 0.92)
        hpPill.strokeColor = accentColor.withAlphaComponent(0.95)
        hpPill.lineWidth = 1.6
        hpPill.zPosition = 4

        hpLabel = SKLabelNode(text: "HP \(KaijuTableLayout.towerMaxHP)")
        hpLabel.fontName = "AvenirNext-Heavy"
        hpLabel.fontSize = 9.5
        hpLabel.fontColor = .white
        hpLabel.verticalAlignmentMode = .center
        hpPill.addChild(hpLabel)

        let kind = isCenter ? "center" : "side"
        let sIntact = KaijuTableLayout.artSprite("kaiju_tower_\(kind)_intact")
        let sDamaged = KaijuTableLayout.artSprite("kaiju_tower_\(kind)_damaged")
        let sRubble = KaijuTableLayout.artSprite("kaiju_tower_\(kind)_rubble")

        if let sIntact {
            sIntact.setScale(1.12)
            sDamaged?.setScale(1.12)
            sRubble?.setScale(1.10)
            spriteIntact = sIntact
            spriteDamaged = sDamaged
            spriteRubble = sRubble
            sDamaged?.isHidden = true
            sRubble?.isHidden = true
            building = nil; cracks = nil; rubble = nil
            super.init()
            position = center
            zPosition = 26
            addChild(baseShadow)
            if let sRubble { addChild(sRubble) }
            addChild(art)
            art.addChild(rimGlow)
            art.addChild(sIntact)
            if let sDamaged { art.addChild(sDamaged) }
            art.addChild(hpPill)
        } else {
            spriteIntact = nil; spriteDamaged = nil; spriteRubble = nil
            let b = SKShapeNode(rectOf: size, cornerRadius: 3)
            b.fillColor = SKColor(red: 0.18, green: 0.29, blue: 0.48, alpha: 1)
            b.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            b.lineWidth = 3.4

            let roof = SKShapeNode(rectOf: CGSize(width: size.width * 0.64, height: 6), cornerRadius: 1)
            roof.position = CGPoint(x: 0, y: size.height * 0.5 + 3)
            roof.fillColor = SKColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 1)
            roof.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            roof.lineWidth = 2.0
            b.addChild(roof)

            let spire = SKShapeNode(rectOf: CGSize(width: 2.5, height: 10))
            spire.position = CGPoint(x: 0, y: size.height * 0.5 + 10)
            spire.fillColor = SKColor(red: 1.0, green: 0.30, blue: 0.28, alpha: 1)
            spire.strokeColor = .clear
            b.addChild(spire)

            let crackPath = CGMutablePath()
            crackPath.move(to: CGPoint(x: -size.width * 0.35, y: size.height * 0.35))
            crackPath.addLine(to: CGPoint(x: -size.width * 0.06, y: 2))
            crackPath.addLine(to: CGPoint(x: size.width * 0.12, y: -size.height * 0.12))
            crackPath.addLine(to: CGPoint(x: size.width * 0.32, y: -size.height * 0.38))
            let cNode = SKShapeNode(path: crackPath)
            cNode.strokeColor = SKColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 0.95)
            cNode.lineWidth = 2.2
            cNode.isHidden = true
            b.addChild(cNode)

            let rPath = CGMutablePath()
            let hw = size.width * 0.48, hh = size.height * 0.36
            rPath.move(to: CGPoint(x: -hw, y: -hh))
            rPath.addLine(to: CGPoint(x: -hw * 0.65, y: hh * 0.7))
            rPath.addLine(to: CGPoint(x: -hw * 0.15, y: hh * 0.2))
            rPath.addLine(to: CGPoint(x: hw * 0.2, y: hh))
            rPath.addLine(to: CGPoint(x: hw * 0.75, y: hh * 0.35))
            rPath.addLine(to: CGPoint(x: hw, y: -hh))
            rPath.closeSubpath()
            let rNode = SKShapeNode(path: rPath)
            rNode.fillColor = SKColor(red: 0.24, green: 0.16, blue: 0.16, alpha: 0.72)
            rNode.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 0.9)
            rNode.lineWidth = 2.0
            rNode.isHidden = true

            building = b; cracks = cNode; rubble = rNode
            super.init()
            position = center
            zPosition = 26
            addChild(baseShadow)
            addChild(rNode)
            addChild(art)
            art.addChild(rimGlow)
            art.addChild(b)
            art.addChild(hpPill)

            let cols = 3, rows = 2
            let wx = size.width / CGFloat(cols + 1)
            let wy = size.height / CGFloat(rows + 1)
            for r in 0..<rows {
                for c in 0..<cols {
                    let win = SKShapeNode(rectOf: CGSize(width: 6, height: 5), cornerRadius: 1)
                    win.position = CGPoint(x: -size.width / 2 + wx * CGFloat(c + 1),
                                           y: -size.height / 2 + wy * CGFloat(r + 1))
                    win.fillColor = SKColor(red: 1.0, green: 0.92, blue: 0.35, alpha: 1)
                    win.strokeColor = SKColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.7)
                    win.lineWidth = 0.8
                    b.addChild(win)
                    windows.append(win)
                }
            }
        }

        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.restitution = 0.45
        body.friction = 0.05
        body.categoryBitMask = KaijuPhysicsCategory.tower
        body.collisionBitMask = allBalls
        body.contactTestBitMask = allBalls
        physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    /// Applies damage (`instantCollapse` for Railgun shots). Returns `(accepted, collapsedNow)`.
    func takeHit(instantCollapse: Bool, now: TimeInterval) -> (accepted: Bool, collapsedNow: Bool) {
        guard !isCollapsed, now - lastHit > 0.10 else { return (false, false) }
        lastHit = now
        hp = instantCollapse ? 0 : max(0, hp - 1)
        updateVisuals()
        if isCollapsed {
            physicsBody?.categoryBitMask = KaijuPhysicsCategory.none
            physicsBody?.collisionBitMask = KaijuPhysicsCategory.none
            physicsBody?.contactTestBitMask = KaijuPhysicsCategory.none
            return (true, true)
        } else {
            let shakeNode: SKNode? = (hp < KaijuTableLayout.towerMaxHP ? (spriteDamaged ?? spriteIntact) : spriteIntact) ?? building
            shakeNode?.run(.sequence([
                .moveBy(x: -3, y: 2, duration: 0.03),
                .moveBy(x: 6, y: -2, duration: 0.04),
                .moveBy(x: -3, y: 0, duration: 0.03),
            ]))
            return (true, false)
        }
    }

    func rebuild() {
        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        hp = KaijuTableLayout.towerMaxHP
        physicsBody?.categoryBitMask = KaijuPhysicsCategory.tower
        physicsBody?.collisionBitMask = allBalls
        physicsBody?.contactTestBitMask = allBalls
        updateVisuals()
    }

    private func updateVisuals() {
        let isCenter = (id == "towerC")
        let baseAccent = isCenter
            ? SKColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 1)
            : SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 1)
        let statusColor: SKColor = isCollapsed
            ? SKColor(red: 1.0, green: 0.45, blue: 0.16, alpha: 0.85)
            : (hp == 1 ? SKColor(red: 1.0, green: 0.28, blue: 0.24, alpha: 1)
               : (hp == 2 ? SKColor(red: 1.0, green: 0.78, blue: 0.20, alpha: 1) : baseAccent))

        hpLabel.text = isCollapsed ? "DOWN" : "HP \(hp)"
        hpLabel.fontColor = isCollapsed ? statusColor : (hp == 1 ? statusColor : .white)
        hpPill.strokeColor = statusColor
        baseShadow.isHidden = isCollapsed
        rimGlow.isHidden = isCollapsed
        rimGlow.strokeColor = statusColor
        rimGlow.fillColor = statusColor.withAlphaComponent(hp == 1 ? 0.24 : 0.14)
        rimGlow.removeAction(forKey: "warn")
        if !isCollapsed && hp == 1 {
            rimGlow.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.45, duration: 0.22),
                .fadeAlpha(to: 1.0, duration: 0.22),
            ])), withKey: "warn")
        } else {
            rimGlow.alpha = 1.0
        }

        if let spriteIntact {
            let intact = (hp >= KaijuTableLayout.towerMaxHP)
            spriteIntact.isHidden = !intact
            spriteDamaged?.isHidden = (intact || isCollapsed)
            spriteRubble?.isHidden = !isCollapsed
            if hp == 1, let dmg = spriteDamaged {
                dmg.color = SKColor(red: 1.0, green: 0.38, blue: 0.25, alpha: 1)
                dmg.colorBlendFactor = 0.28
            } else {
                spriteDamaged?.colorBlendFactor = 0
            }
            return
        }

        building?.isHidden = isCollapsed
        rubble?.isHidden = !isCollapsed
        cracks?.isHidden = (hp >= KaijuTableLayout.towerMaxHP || isCollapsed)
        cracks?.strokeColor = hp == 1
            ? SKColor(red: 1.0, green: 0.28, blue: 0.24, alpha: 1)
            : SKColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 0.9)

        if !isCollapsed {
            let litRatio = CGFloat(hp) / CGFloat(KaijuTableLayout.towerMaxHP)
            building?.fillColor = hp == 1
                ? SKColor(red: 0.62, green: 0.20, blue: 0.24, alpha: 1)
                : (hp == 2 ? SKColor(red: 0.36, green: 0.30, blue: 0.44, alpha: 1)
                           : SKColor(red: 0.18, green: 0.29, blue: 0.48, alpha: 1))
            let litCount = Int((CGFloat(windows.count) * litRatio).rounded(.up))
            for (i, w) in windows.enumerated() {
                w.fillColor = i < litCount
                    ? SKColor(red: 1.0, green: 0.92, blue: 0.35, alpha: 1)
                    : SKColor(white: 0.12, alpha: 0.8)
            }
        }
    }
}

// MARK: - Power Grid Standup Target (Right Mid-Wall)

final class KaijuGridTarget: SKNode {
    let index: Int
    var isLit = false {
        didSet { updateVisual() }
    }
    private let plate: SKShapeNode?
    private let sprite: SKSpriteNode?
    private let texUnlit: SKTexture?
    private let texLit: SKTexture?
    private let glowHalo: SKShapeNode
    private var lastHit: TimeInterval = -1

    init(index: Int, center: CGPoint, normal: CGFloat) {
        self.index = index
        let sz = KaijuTableLayout.gridTargetSize
        glowHalo = SKShapeNode(rectOf: CGSize(width: sz.width + 6, height: sz.height + 6), cornerRadius: 3)
        glowHalo.fillColor = .clear
        glowHalo.lineWidth = 2.0
        glowHalo.glowWidth = 4.5
        glowHalo.zPosition = -1

        if let s = KaijuTableLayout.artSprite("kaiju_standup") {
            s.setScale(1.12)
            sprite = s
            texUnlit = s.texture
            texLit = UIImage(named: "kaiju_standup_lit").map { SKTexture(image: $0) }
            plate = nil
            super.init()
            addChild(glowHalo)
            addChild(s)
        } else {
            let p = SKShapeNode(rectOf: sz, cornerRadius: 2)
            p.strokeColor = SKColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 1)
            p.lineWidth = 2.2
            plate = p
            sprite = nil; texUnlit = nil; texLit = nil
            super.init()
            addChild(glowHalo)
            addChild(p)
        }
        position = center
        zRotation = normal - .pi / 2
        zPosition = 24

        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        let body = SKPhysicsBody(rectangleOf: sz)
        body.isDynamic = false
        body.restitution = 0.4
        body.categoryBitMask = KaijuPhysicsCategory.gridTarget
        body.collisionBitMask = allBalls
        body.contactTestBitMask = allBalls
        physicsBody = body
        updateVisual()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func registerHit(now: TimeInterval) -> Bool {
        guard now - lastHit > 0.12 else { return false }
        lastHit = now
        isLit = true
        let target: SKNode? = sprite ?? plate
        target?.run(.sequence([.scale(to: 1.24, duration: 0.05), .scale(to: 1.12, duration: 0.08)]))
        return true
    }

    private func updateVisual() {
        glowHalo.strokeColor = isLit
            ? SKColor(red: 0.18, green: 0.96, blue: 1.0, alpha: 1)
            : SKColor(red: 1.0, green: 0.34, blue: 0.28, alpha: 0.85)
        glowHalo.fillColor = isLit
            ? SKColor(red: 0.18, green: 0.96, blue: 1.0, alpha: 0.28)
            : SKColor(red: 1.0, green: 0.28, blue: 0.24, alpha: 0.16)
        if let sprite {
            sprite.texture = isLit ? (texLit ?? texUnlit) : texUnlit
        } else {
            plate?.fillColor = isLit
                ? SKColor(red: 0.15, green: 0.95, blue: 1.0, alpha: 1)
                : SKColor(red: 0.92, green: 0.25, blue: 0.28, alpha: 1)
        }
    }
}

// MARK: - Toy 2: Interactive Sweeping Railgun

final class KaijuRailgun: SKNode {
    var sweepAngle: CGFloat = 45 * .pi / 180
    private var sweepDir: CGFloat = 1
    var isLoaded: Bool = false {
        didSet {
            laser.isHidden = !isLoaded
            chargeRing.isHidden = !isLoaded
            baseShape?.fillColor = isLoaded
                ? SKColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 1)
                : SKColor(red: 0.22, green: 0.28, blue: 0.40, alpha: 1)
            if isLoaded {
                chargeRing.run(.repeatForever(.sequence([
                    .scale(to: 1.18, duration: 0.28),
                    .scale(to: 0.94, duration: 0.28),
                ])), withKey: "pulse")
            } else {
                chargeRing.removeAction(forKey: "pulse")
                chargeRing.setScale(1.0)
            }
        }
    }

    /// Visual holder shifted by KaijuParallax.
    let art = SKNode()
    private let baseShape: SKShapeNode?
    private let chargeRing: SKShapeNode
    private let turretPivot = SKNode()
    private let barrelGroup = SKNode()
    private let laser: SKShapeNode

    override init() {
        chargeRing = SKShapeNode(circleOfRadius: 25)
        chargeRing.fillColor = .clear
        chargeRing.strokeColor = SKColor(red: 1.0, green: 0.90, blue: 0.22, alpha: 0.95)
        chargeRing.lineWidth = 2.6
        chargeRing.glowWidth = 4.5
        chargeRing.isHidden = true

        let laserPath = CGMutablePath()
        laserPath.move(to: CGPoint(x: 44, y: 0))
        laserPath.addLine(to: CGPoint(x: 470, y: 0))
        laser = SKShapeNode(path: laserPath)
        laser.strokeColor = SKColor(red: 0.15, green: 0.98, blue: 1.0, alpha: 0.86)
        laser.lineWidth = 3.2
        laser.glowWidth = 5.0
        laser.isHidden = true

        let bakedBase = KaijuTableLayout.artSprite("kaiju_railgun_base")
        let bakedBarrel = KaijuTableLayout.artSprite("kaiju_railgun_barrel")
        if bakedBase == nil {
            let b = SKShapeNode(circleOfRadius: 20)
            b.fillColor = SKColor(red: 0.22, green: 0.28, blue: 0.40, alpha: 1)
            b.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            b.lineWidth = 3.2
            baseShape = b
        } else {
            baseShape = nil
        }

        super.init()
        position = KaijuTableLayout.railgunPivot
        zPosition = 32
        addChild(art)
        art.addChild(chargeRing)
        if let bakedBase {
            art.addChild(bakedBase)
        } else if let baseShape {
            art.addChild(baseShape)
        }
        barrelGroup.addChild(laser)
        if let bakedBarrel {
            bakedBarrel.size = CGSize(width: 76, height: 36)
            bakedBarrel.anchorPoint = CGPoint(x: 20.0 / 76.0, y: 0.5)
            barrelGroup.addChild(bakedBarrel)
        } else {
            let topRail = SKShapeNode(rect: CGRect(x: 2, y: 2.5, width: 36, height: 5), cornerRadius: 2)
            topRail.fillColor = SKColor(red: 0.86, green: 0.91, blue: 0.97, alpha: 1)
            topRail.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            topRail.lineWidth = 2.0
            let botRail = SKShapeNode(rect: CGRect(x: 2, y: -7.5, width: 36, height: 5), cornerRadius: 2)
            botRail.fillColor = SKColor(red: 0.86, green: 0.91, blue: 0.97, alpha: 1)
            botRail.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            botRail.lineWidth = 2.0
            let coreSlot = SKShapeNode(rect: CGRect(x: 6, y: -2.2, width: 30, height: 4.4), cornerRadius: 1)
            coreSlot.fillColor = SKColor(red: 0.15, green: 0.95, blue: 1.0, alpha: 0.9)
            coreSlot.strokeColor = .clear
            barrelGroup.addChild(coreSlot)
            barrelGroup.addChild(topRail)
            barrelGroup.addChild(botRail)
        }
        turretPivot.addChild(barrelGroup)
        art.addChild(turretPivot)
        turretPivot.zRotation = sweepAngle
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func step(dt: CGFloat) {
        let speed = isLoaded ? KaijuTableLayout.railgunSweepSpeed : KaijuTableLayout.railgunSweepSpeed * 0.45
        sweepAngle += sweepDir * speed * dt
        if sweepAngle >= KaijuTableLayout.railgunMaxAngle {
            sweepAngle = KaijuTableLayout.railgunMaxAngle
            sweepDir = -1
        } else if sweepAngle <= KaijuTableLayout.railgunMinAngle {
            sweepAngle = KaijuTableLayout.railgunMinAngle
            sweepDir = 1
        }
        turretPivot.zRotation = sweepAngle
    }

    func triggerRecoil() {
        barrelGroup.removeAllActions()
        barrelGroup.position = .zero
        barrelGroup.run(.sequence([
            .moveTo(x: -10, duration: 0.04),
            .moveTo(x: 0, duration: 0.16),
        ]))
    }

    var muzzleWorldPosition: CGPoint {
        CGPoint(x: position.x + cos(sweepAngle) * KaijuTableLayout.railgunMuzzleOffset,
                y: position.y + sin(sweepAngle) * KaijuTableLayout.railgunMuzzleOffset)
    }

    var fireVelocity: CGVector {
        let s = KaijuTableLayout.railgunFireSpeed
        return CGVector(dx: cos(sweepAngle) * s, dy: sin(sweepAngle) * s)
    }
}

// MARK: - Toy 3: Articulated 3D Kaiju Jaw Magnet Head (Boss-Themed)

final class KaijuJawHead: SKNode {
    struct Palette {
        let primary: SKColor
        let accent: SKColor
        let eye: SKColor
    }

    static func palette(for boss: KaijuBoss?) -> Palette {
        switch boss {
        case .tidebreaker:
            return Palette(primary: SKColor(red: 0.08, green: 0.62, blue: 0.88, alpha: 1),
                           accent: SKColor(red: 0.15, green: 0.96, blue: 1.0, alpha: 1),
                           eye: SKColor(red: 1.0, green: 0.94, blue: 0.25, alpha: 1))
        case .voltjaw:
            return Palette(primary: SKColor(red: 0.92, green: 0.68, blue: 0.10, alpha: 1),
                           accent: SKColor(red: 1.0, green: 0.95, blue: 0.30, alpha: 1),
                           eye: SKColor(red: 0.15, green: 0.96, blue: 1.0, alpha: 1))
        case .apexRex, nil:
            return Palette(primary: SKColor(red: 0.80, green: 0.14, blue: 0.22, alpha: 1),
                           accent: SKColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 1),
                           eye: SKColor(red: 1.0, green: 0.94, blue: 0.25, alpha: 1))
        }
    }

    /// Visual holder shifted by KaijuParallax (physics stay anchored at floor `kaijuCorePos`).
    let art = SKNode()
    private let upperSprite: SKSpriteNode?
    private let jawSprite: SKSpriteNode?
    private let head: SKShapeNode?
    private let crest: SKShapeNode?
    private let jawRing: SKShapeNode
    private let leftEye: SKShapeNode
    private let rightEye: SKShapeNode
    private var currentAccent: SKColor = SKColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 1)

    override init() {
        let r = KaijuTableLayout.kaijuCoreRadius

        jawRing = SKShapeNode(circleOfRadius: r + 8)
        jawRing.fillColor = .clear
        jawRing.strokeColor = SKColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 0.78)
        jawRing.lineWidth = 2.6
        jawRing.glowWidth = 3.0

        let lEyePath = CGMutablePath()
        lEyePath.move(to: CGPoint(x: -16, y: 10))
        lEyePath.addLine(to: CGPoint(x: -5, y: 4))
        lEyePath.addLine(to: CGPoint(x: -14, y: 1))
        lEyePath.closeSubpath()
        leftEye = SKShapeNode(path: lEyePath)
        leftEye.fillColor = SKColor(red: 1.0, green: 0.94, blue: 0.25, alpha: 1)
        leftEye.strokeColor = .black
        leftEye.lineWidth = 1.2

        let rEyePath = CGMutablePath()
        rEyePath.move(to: CGPoint(x: 16, y: 10))
        rEyePath.addLine(to: CGPoint(x: 5, y: 4))
        rEyePath.addLine(to: CGPoint(x: 14, y: 1))
        rEyePath.closeSubpath()
        rightEye = SKShapeNode(path: rEyePath)
        rightEye.fillColor = SKColor(red: 1.0, green: 0.94, blue: 0.25, alpha: 1)
        rightEye.strokeColor = .black
        rightEye.lineWidth = 1.2

        if let upper = KaijuTableLayout.artSprite("kaiju_head_upper") {
            let jaw = KaijuTableLayout.artSprite("kaiju_head_jaw")
            upperSprite = upper
            jawSprite = jaw
            head = nil; crest = nil
            leftEye.position = CGPoint(x: 0, y: -6)
            rightEye.position = CGPoint(x: 0, y: -6)
            leftEye.strokeColor = .clear
            rightEye.strokeColor = .clear
            leftEye.glowWidth = 3.0
            rightEye.glowWidth = 3.0
            leftEye.blendMode = .add
            rightEye.blendMode = .add
            leftEye.alpha = 0.75
            rightEye.alpha = 0.75
            super.init()
            position = KaijuTableLayout.kaijuCorePos
            zPosition = 28
            addChild(art)
            art.addChild(jawRing)
            if let jaw { jaw.zPosition = 1; art.addChild(jaw) }
            upper.zPosition = 2
            art.addChild(upper)
            upper.addChild(leftEye)
            upper.addChild(rightEye)
        } else {
            upperSprite = nil; jawSprite = nil
            let crestPath = CGMutablePath()
            crestPath.move(to: CGPoint(x: -r * 0.95, y: 4))
            crestPath.addLine(to: CGPoint(x: -r * 1.32, y: r * 0.95))
            crestPath.addLine(to: CGPoint(x: -r * 0.55, y: r * 0.72))
            crestPath.addLine(to: CGPoint(x: 0, y: r * 1.28))
            crestPath.addLine(to: CGPoint(x: r * 0.55, y: r * 0.72))
            crestPath.addLine(to: CGPoint(x: r * 1.32, y: r * 0.95))
            crestPath.addLine(to: CGPoint(x: r * 0.95, y: 4))
            crestPath.closeSubpath()
            let cNode = SKShapeNode(path: crestPath)
            cNode.fillColor = SKColor(red: 0.45, green: 0.08, blue: 0.14, alpha: 1)
            cNode.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            cNode.lineWidth = 3.0
            cNode.lineJoin = .round

            let hNode = SKShapeNode(circleOfRadius: r)
            hNode.fillColor = SKColor(red: 0.80, green: 0.14, blue: 0.22, alpha: 1)
            hNode.strokeColor = SKColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
            hNode.lineWidth = 3.6

            let fangsPath = CGMutablePath()
            fangsPath.move(to: CGPoint(x: -14, y: -9))
            fangsPath.addLine(to: CGPoint(x: -9, y: -18))
            fangsPath.addLine(to: CGPoint(x: -4, y: -11))
            fangsPath.addLine(to: CGPoint(x: 0, y: -17))
            fangsPath.addLine(to: CGPoint(x: 4, y: -11))
            fangsPath.addLine(to: CGPoint(x: 9, y: -18))
            fangsPath.addLine(to: CGPoint(x: 14, y: -9))
            let fangs = SKShapeNode(path: fangsPath)
            fangs.fillColor = .white
            fangs.strokeColor = .black
            fangs.lineWidth = 1.6
            fangs.lineJoin = .round

            crest = cNode; head = hNode
            super.init()
            position = KaijuTableLayout.kaijuCorePos
            zPosition = 28
            addChild(art)
            art.addChild(jawRing)
            art.addChild(cNode)
            art.addChild(hNode)
            hNode.addChild(leftEye)
            hNode.addChild(rightEye)
            hNode.addChild(fangs)
        }

        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = 0.35
        body.categoryBitMask = KaijuPhysicsCategory.kaijuCore
        body.collisionBitMask = allBalls
        body.contactTestBitMask = allBalls
        physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func applyTheme(boss: KaijuBoss?, isOmega: Bool) {
        let p = isOmega
            ? Palette(primary: SKColor(red: 0.96, green: 0.22, blue: 0.16, alpha: 1),
                      accent: SKColor(red: 1.0, green: 0.90, blue: 0.22, alpha: 1),
                      eye: .white)
            : Self.palette(for: boss)
        if let upperSprite {
            upperSprite.color = p.primary
            upperSprite.colorBlendFactor = 0.38
            jawSprite?.color = p.primary
            jawSprite?.colorBlendFactor = 0.32
        } else {
            head?.fillColor = p.primary
            crest?.fillColor = p.primary.withAlphaComponent(0.72)
        }
        jawRing.strokeColor = p.accent.withAlphaComponent(0.85)
        leftEye.fillColor = p.eye
        rightEye.fillColor = p.eye
        currentAccent = p.accent
    }

    /// Opens or closes the articulated lower mandible (used when locking/releasing a ball).
    func setJawOpen(_ open: Bool) {
        guard let jawSprite else { return }
        jawSprite.removeAction(forKey: "jaw")
        jawSprite.run(.moveTo(y: open ? -11 : 0, duration: open ? 0.08 : 0.14), withKey: "jaw")
    }

    func pulseRoar() {
        if let upperSprite {
            upperSprite.run(.sequence([.scale(to: 1.12, duration: 0.08), .scale(to: 1.0, duration: 0.18)]))
            jawSprite?.run(.sequence([
                .moveTo(y: -12, duration: 0.08),
                .wait(forDuration: 0.22),
                .moveTo(y: 0, duration: 0.16),
            ]), withKey: "jaw")
        } else {
            head?.run(.sequence([.scale(to: 1.18, duration: 0.08), .scale(to: 1.0, duration: 0.16)]))
            crest?.run(.sequence([.scale(to: 1.15, duration: 0.08), .scale(to: 1.0, duration: 0.16)]))
        }
        let ring = SKShapeNode(circleOfRadius: KaijuTableLayout.kaijuCoreRadius)
        ring.fillColor = .clear
        ring.strokeColor = currentAccent
        ring.lineWidth = 4.0
        ring.glowWidth = 4.0
        ring.zPosition = 1
        addChild(ring)
        ring.run(.sequence([
            .group([.scale(to: 3.0, duration: 0.42), .fadeOut(withDuration: 0.42)]),
            .removeFromParent()
        ]))
    }
}

// MARK: - Toy 5: Pop-Up Hex-Shield Center Post

final class KaijuHexShield: SKNode {
    private(set) var isRaised: Bool = false
    private let hex: SKShapeNode?
    private let sprite: SKSpriteNode?
    private let texDown: SKTexture?
    private let texUp: SKTexture?
    private let aura: SKShapeNode

    override init() {
        let r = KaijuTableLayout.hexShieldRadius
        let path = CGMutablePath()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3
            let p = CGPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()

        aura = SKShapeNode(path: path)
        aura.fillColor = .clear
        aura.strokeColor = SKColor(red: 0.15, green: 0.96, blue: 1.0, alpha: 0.9)
        aura.lineWidth = 2.6
        aura.glowWidth = 4.5
        aura.setScale(1.38)
        aura.isHidden = true

        if let s = KaijuTableLayout.artSprite("kaiju_hexshield_down") {
            sprite = s
            texDown = s.texture
            texUp = UIImage(named: "kaiju_hexshield_up").map { SKTexture(image: $0) }
            hex = nil
            super.init()
            addChild(aura)
            addChild(s)
        } else {
            let shape = SKShapeNode(path: path)
            shape.lineWidth = 2.4
            hex = shape
            sprite = nil; texDown = nil; texUp = nil
            super.init()
            addChild(aura)
            addChild(shape)
        }

        position = KaijuTableLayout.hexShieldPos
        zPosition = 26

        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = KaijuTableLayout.hexShieldRestitution
        body.categoryBitMask = KaijuPhysicsCategory.none
        body.collisionBitMask = KaijuPhysicsCategory.none
        body.contactTestBitMask = KaijuPhysicsCategory.none
        physicsBody = body
        updateVisual()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func setRaised(_ raised: Bool) {
        let allBalls = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        isRaised = raised
        physicsBody?.categoryBitMask = raised ? KaijuPhysicsCategory.hexShield : KaijuPhysicsCategory.none
        physicsBody?.collisionBitMask = raised ? allBalls : KaijuPhysicsCategory.none
        physicsBody?.contactTestBitMask = raised ? allBalls : KaijuPhysicsCategory.none
        updateVisual()
    }

    private func updateVisual() {
        aura.isHidden = !isRaised
        aura.removeAllActions()
        if isRaised {
            aura.run(.repeatForever(.sequence([
                .scale(to: 1.55, duration: 0.35),
                .scale(to: 1.28, duration: 0.35),
            ])))
        }
        if let sprite {
            sprite.texture = isRaised ? (texUp ?? texDown) : texDown
        } else {
            hex?.fillColor = isRaised
                ? SKColor(red: 0.15, green: 0.96, blue: 1.0, alpha: 0.98)
                : SKColor(white: 0.22, alpha: 0.35)
            hex?.strokeColor = isRaised
                ? SKColor(red: 1.0, green: 0.92, blue: 0.25, alpha: 1)
                : SKColor(white: 0.45, alpha: 0.35)
        }
    }

    /// Visual-only aura override for the attract-mode sweep; pass `nil` to restore normal gameplay visuals.
    func setAttractLit(_ lit: Bool?) {
        guard let lit else {
            aura.setScale(1.38)
            updateVisual()
            return
        }
        aura.removeAllActions()
        aura.setScale(1.42)
        aura.isHidden = !lit
    }
}

// MARK: - Toy 6: Jaeger Reactor Magnet ("Breach Vortex" & 2X Drift Sync)

final class KaijuReactorMagnet: SKNode {
    private let coreRing: SKShapeNode
    private let spinArcs = SKNode()
    private let statusLabel: SKLabelNode
    private var chargePips: [SKShapeNode] = []

    override init() {
        let r = KaijuTableLayout.reactorMagnetRadius

        // Outer brushed dark-steel electromagnetic collar (flush with playfield)
        let bezel = SKShapeNode(circleOfRadius: r + 3)
        bezel.fillColor = SKColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 0.78)
        bezel.strokeColor = SKColor(red: 0.54, green: 0.62, blue: 0.74, alpha: 0.85)
        bezel.lineWidth = 2.4

        // Inner glowing plasma reactor ring
        coreRing = SKShapeNode(circleOfRadius: r - 7)
        coreRing.fillColor = SKColor(red: 0.12, green: 0.86, blue: 1.0, alpha: 0.14)
        coreRing.strokeColor = SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 0.88)
        coreRing.lineWidth = 2.6
        coreRing.glowWidth = 4.5

        // Rotating 3-blade magnetic vortex arcs inside the core
        for i in 0..<3 {
            let start = CGFloat(i) * (.pi * 2 / 3)
            let p = CGMutablePath()
            p.addArc(center: .zero, radius: r - 12, startAngle: start, endAngle: start + 0.95, clockwise: false)
            let arc = SKShapeNode(path: p)
            arc.strokeColor = SKColor(red: 0.20, green: 0.96, blue: 1.0, alpha: 0.85)
            arc.lineWidth = 2.6
            arc.lineCap = .round
            spinArcs.addChild(arc)
        }

        statusLabel = SKLabelNode(text: "SYNC")
        statusLabel.fontName = "AvenirNext-Heavy"
        statusLabel.fontSize = 8.5
        statusLabel.fontColor = SKColor(red: 0.80, green: 0.96, blue: 1.0, alpha: 0.92)
        statusLabel.verticalAlignmentMode = .center

        super.init()
        position = KaijuTableLayout.reactorMagnetPos
        zPosition = -9 // Flush under balls (50) and above playfield (-20) / inserts (-10)

        addChild(bezel)
        addChild(coreRing)
        addChild(spinArcs)
        addChild(statusLabel)

        // 3 Drift Sync charge pips arranged around the outer collar
        for i in 0..<3 {
            let ang = .pi / 2 + CGFloat(i - 1) * 0.78
            let pip = SKShapeNode(circleOfRadius: 4.5)
            pip.position = CGPoint(x: cos(ang) * (r + 1), y: sin(ang) * (r + 1))
            pip.fillColor = SKColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 0.95)
            pip.strokeColor = SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 0.7)
            pip.lineWidth = 1.4
            addChild(pip)
            chargePips.append(pip)
        }

        spinArcs.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 2.8)))
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    func updateState(charges: Int, driftSyncActive: Bool, vortexArmed: Bool, holdingBall: Bool) {
        let color: SKColor
        if holdingBall {
            color = SKColor(red: 1.0, green: 0.28, blue: 0.22, alpha: 1)
            statusLabel.text = "VORTEX!"
            spinArcs.speed = 6.5
        } else if driftSyncActive {
            color = SKColor(red: 1.0, green: 0.82, blue: 0.18, alpha: 1)
            statusLabel.text = "2X SYNC"
            spinArcs.speed = 3.2
        } else if vortexArmed {
            color = SKColor(red: 1.0, green: 0.44, blue: 0.16, alpha: 1)
            statusLabel.text = "VORTEX"
            spinArcs.speed = 2.0
        } else {
            color = SKColor(red: 0.16, green: 0.94, blue: 1.0, alpha: 1)
            statusLabel.text = "SYNC"
            spinArcs.speed = 1.0
        }

        coreRing.strokeColor = color
        coreRing.fillColor = color.withAlphaComponent(holdingBall ? 0.36 : (driftSyncActive ? 0.26 : 0.14))
        statusLabel.fontColor = driftSyncActive ? SKColor(red: 1.0, green: 0.94, blue: 0.55, alpha: 1) : .white

        for child in spinArcs.children {
            (child as? SKShapeNode)?.strokeColor = color.withAlphaComponent(0.88)
        }
        for (i, pip) in chargePips.enumerated() {
            let lit = driftSyncActive || i < charges
            pip.fillColor = lit ? color : SKColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 0.95)
            pip.strokeColor = lit ? .white : color.withAlphaComponent(0.6)
        }
    }
}

// MARK: - Comic-Book Pop-Up Sound Burst ("KRAAK!", "ZAP!", "ROOOAAR!", "BOOM!")

enum KaijuComicBurst {
    static func spawn(_ text: String, at point: CGPoint, color: SKColor, in scene: SKScene) {
        let container = SKNode()
        // Keep big comic callouts inside the visible playfield width
        let clampedX = min(max(point.x, 96), 472)
        container.position = CGPoint(x: clampedX, y: point.y)
        container.zPosition = 92

        // Bold jagged double-rimmed comic starburst backing polygon
        let spikes = 12
        let rx: CGFloat = max(64, CGFloat(text.count) * 12.6)
        let ry: CGFloat = 34
        let starPath = CGMutablePath()
        for i in 0..<(spikes * 2) {
            let a = CGFloat(i) * .pi / CGFloat(spikes)
            let mult: CGFloat = (i % 2 == 0) ? 1.0 : 0.66
            let p = CGPoint(x: cos(a) * rx * mult, y: sin(a) * ry * mult)
            if i == 0 { starPath.move(to: p) } else { starPath.addLine(to: p) }
        }
        starPath.closeSubpath()

        // Outer black comic ink shadow burst
        let inkBurst = SKShapeNode(path: starPath)
        inkBurst.position = CGPoint(x: 3, y: -4)
        inkBurst.setScale(1.06)
        inkBurst.fillColor = SKColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.92)
        inkBurst.strokeColor = .black
        inkBurst.lineWidth = 3.0
        inkBurst.lineJoin = .miter
        container.addChild(inkBurst)

        // Main colored-rim comic starburst
        let burst = SKShapeNode(path: starPath)
        burst.fillColor = SKColor(red: 0.05, green: 0.07, blue: 0.13, alpha: 0.94)
        burst.strokeColor = color
        burst.lineWidth = 4.2
        burst.lineJoin = .miter
        burst.glowWidth = 3.0
        container.addChild(burst)

        // Thick comic drop-shadow behind lettering
        let bg = SKLabelNode(text: text)
        bg.fontName = "AvenirNext-HeavyItalic"
        bg.fontSize = 30
        bg.fontColor = .black
        bg.verticalAlignmentMode = .center
        bg.position = CGPoint(x: 3, y: -3)
        container.addChild(bg)

        // Crisp foreground comic lettering
        let fg = SKLabelNode(text: text)
        fg.fontName = "AvenirNext-HeavyItalic"
        fg.fontSize = 30
        fg.fontColor = color
        fg.verticalAlignmentMode = .center
        container.addChild(fg)

        scene.addChild(container)
        container.setScale(0.25)
        container.run(.sequence([
            .group([
                .sequence([
                    .scale(to: 1.24, duration: 0.10),
                    .scale(to: 1.04, duration: 0.08),
                    .wait(forDuration: 0.78),
                    .scale(to: 0.92, duration: 0.32),
                ]),
                .moveBy(x: 0, y: 36, duration: 1.28),
                .sequence([
                    .wait(forDuration: 0.96),
                    .fadeOut(withDuration: 0.32),
                ])
            ]),
            .removeFromParent()
        ]))
    }
}
