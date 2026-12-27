// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M1 v1: the Naturalist's (Table 11) file with the "Kc" prefix.
// T11 M1 v1: copied from Quest & Flipper's committed file (HEAD 945ab32) with the "Nat" prefix.
// Pinball Lab Table 11 (The Naturalist): copied from CHOMP!'s committed file (fa86dbb, real ball scale) with the "Nat" prefix.
// T9 M1 v2: the ramp layer (CHOMP!'s: rampUp / rampDown on a KcRamp) plus a scripted ride (scoop holds, the Old Well's
// subway, the Forest Gate).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation
import simd

/// Which level a ball is on: the floor, up or down a ramp, or a scripted ride (the scene moves it along a path;
/// nothing collides with it).
enum KcBallLayer { case floor, rampUp, rampDown, ride }

/// One ball in play. The node carries the physics body; `visual` is the look. Per-ball state lives here, so
/// multiball works from the start.
final class KcBall: SKNode {
    /// The shaded steel ball (Grey Invasion's ball.png), counter-rotated every frame so the highlight stays top-left.
    let visual: SKSpriteNode
    private let shadow: SKSpriteNode
    /// T13 M2 v3: the ball's faint reflection in the playfield's clear coat (KcBallShader, mirrored), just below it.
    private let reflection: SKSpriteNode?
    private let shadowOffset = CGVector(dx: 4, dy: -4)
    /// In the oblique view the ball's centre (9 pt above the floor) draws this far up the table.
    private static let lift = KcTableLayout.ballRadius * KcTableLayout.oblique
    private let trail = Effects.ballTrail()
    private static let trailMinSpeed: CGFloat = 450
    private static let trailRate: CGFloat = 90
    /// Drawn this much bigger than the physics body (Grey Invasion M8 v3: true size looked too small).
    /// T7 M2 v4: drawn at true size now that the ball is real scale (radius 15; was 1.2× a radius-9 ball).
    static let lookScale: CGFloat = 1.0
    /// Where the ball was last frame (for line-crossing switches).
    var previousPosition: CGPoint
    /// T7 M2 v9: and its velocity then (for the flipper's contact launch).
    var previousVelocity = CGVector.zero
    /// T7 M2 v9: after a contact launch the flippers let this ball go for a few physics steps, so the still-rising face
    /// doesn't catch it a second time (which brought the stepped aim back).
    var flipperGhostSteps = 0 {
        didSet { if (flipperGhostSteps > 0) != (oldValue > 0) { updateCollisionMask() } }
    }
    /// Whether the one-way launch gate is solid for this ball (while it's above the gate moving down).
    private(set) var launchGateSolid = false
    /// T7 M1: whether the right outlane's one-way save gate is solid for this ball (while it moves right, so a ball
    /// can roll from the outlane back into the inlane but never out).
    private(set) var saveGateSolid = false
    /// T9 M1 v5: whether the upper flipper's diverter is solid for this ball (raised, and the ball above it).
    private(set) var diverterSolid = false
    /// T9 M1 v6: whether the orbit stop is solid for this ball (raised, and the ball on its right side).
    private(set) var orbitStopSolid = false

    /// T7 M2 v5: the ramp layer (Table 06's TourBall pattern). On a ramp the ball takes the ramp's ball category and
    /// collides with that ramp's rails (and other ramp balls) only; floor parts, sensors and switches ignore it.
    private(set) var layer: KcBallLayer = .floor
    /// The ramp a ramp-layer ball is on (its rails and ball category).
    var activeRamp: KcRamp? {
        didSet { if activeRamp !== oldValue { applyLevel() } }
    }
    /// How high the ramp under this ball is (0 on the floor); the scene sets it each frame. The ball draws lifted by
    /// height × oblique so it rides on the drawn ramp.
    var rampHeight: CGFloat = 0
    private var drawnHeight: CGFloat = 0
    var isOnFloor: Bool { layer == .floor }

    func setLayer(_ newLayer: KcBallLayer) {
        layer = newLayer
        if newLayer == .floor || newLayer == .ride { activeRamp = nil }
        physicsBody?.affectedByGravity = newLayer != .ride
        shadow.alpha = newLayer == .floor ? 1 : 0.6
        applyLevel()
        updateLook()
    }

    private func applyLevel() {
        switch layer {
        case .floor: zPosition = 10
        case .ride: zPosition = 30
        case .rampUp, .rampDown: zPosition = activeRamp?.ballZ ?? 30
        }
        updateCollisionMask()
    }

    init(at point: CGPoint) {
        let r = KcTableLayout.ballRadius
        // T13 M2 v1: the table's own Blender-rendered chrome ball (tools/kc_bake_ball.py), else the shared grey-box ball.
        visual = SKSpriteNode(imageNamed: UIImage(named: "kc_ball") != nil ? "kc_ball" : "ball")
        visual.size = CGSize(width: r * 2 * KcBall.lookScale, height: r * 2 * KcBall.lookScale)
        shadow = SKSpriteNode(imageNamed: "ballshadow")
        shadow.size = CGSize(width: r * 2.7 * KcBall.lookScale, height: r * 2.7 * KcBall.lookScale)
        shadow.zPosition = -5
        // T13 M2 v3: the ray-traced chrome (KcBallShader; Window Seat's method on SpriteKit), and its clear-coat copy.
        if let shader = KcBallShader.shared {
            visual.shader = shader
            let mirror = SKSpriteNode(texture: visual.texture)
            mirror.size = visual.size
            mirror.shader = shader
            mirror.zPosition = -4
            mirror.setValue(SKAttributeValue(vectorFloat4: vector_float4(0, 0, 0, 1)), forAttribute: "a_ball")
            mirror.setValue(SKAttributeValue(vectorFloat4: .zero), forAttribute: "a_glow")
            mirror.setValue(SKAttributeValue(vectorFloat4: .zero), forAttribute: "a_glowDir")
            visual.setValue(SKAttributeValue(vectorFloat4: .zero), forAttribute: "a_glow")
            visual.setValue(SKAttributeValue(vectorFloat4: .zero), forAttribute: "a_glowDir")
            reflection = mirror
        } else {
            reflection = nil
        }
        previousPosition = point
        super.init()
        position = point
        name = "ball"
        zPosition = 10

        addChild(shadow)
        if let reflection { addChild(reflection) }
        addChild(trail)
        addChild(visual)
        BallHighlight.attach(to: visual, radius: r * KcBall.lookScale)   // Settings: ball highlight

        let body = SKPhysicsBody(circleOfRadius: r)
        body.mass = KcTableLayout.ballMass
        body.restitution = KcTableLayout.ballRestitution
        body.friction = 0.1
        body.linearDamping = 0.05
        body.angularDamping = 0.1
        body.allowsRotation = true
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = KcPhysicsCategory.ball
        body.contactTestBitMask = KcPhysicsCategory.slingshot | KcPhysicsCategory.bumper
            | KcPhysicsCategory.rollover | KcPhysicsCategory.target
        physicsBody = body
        updateCollisionMask()
        updateLook()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Keeps the highlight and the shadow fixed in world space while the body rolls (after physics).
    func updateLook() {
        let a = -zRotation
        visual.zRotation = a
        // M2 v5: ease toward the ramp's height so leaving the wire doesn't jump.
        drawnHeight += (rampHeight - drawnHeight) * 0.35
        if abs(rampHeight - drawnHeight) < 0.05 { drawnHeight = rampHeight }
        let lift = Self.lift + drawnHeight * KcTableLayout.oblique
        visual.position = CGPoint(x: -lift * sin(a), y: lift * cos(a))
        visual.setScale(1 + 0.15 * drawnHeight / KcTableLayout.rampTopHeight)
        shadow.zRotation = a
        let so = CGVector(dx: shadowOffset.dx, dy: shadowOffset.dy + drawnHeight * KcTableLayout.oblique)
        shadow.position = CGPoint(x: so.dx * cos(a) - so.dy * sin(a),
                                  y: so.dx * sin(a) + so.dy * cos(a))
        if let reflection {
            // Where it is and how high (the shader reads the table under it), and the mirror image r·K below the contact.
            let p = position
            let here = vector_float4(Float(p.x), Float(p.y), Float(drawnHeight), 0)
            visual.setValue(SKAttributeValue(vectorFloat4: here), forAttribute: "a_ball")
            reflection.setValue(SKAttributeValue(vectorFloat4: vector_float4(here.x, here.y, 0, 1)), forAttribute: "a_ball")
            reflection.zRotation = a
            reflection.position = CGPoint(x: Self.lift * sin(a), y: -Self.lift * cos(a))
            // Off the floor there's no clear coat under it, and the shooter lane is a bare plate (the plunger tip sits there).
            reflection.alpha = p.x > KcLayout.laneWallX ? 0 : max(0, 1 - drawnHeight / 6)
            reflection.isHidden = reflection.alpha <= 0
        }
        if trail.targetNode == nil { trail.targetNode = scene }
        trail.position = visual.position
        let v = physicsBody?.velocity ?? .zero
        let rate = hypot(v.dx, v.dy) > Self.trailMinSpeed ? Self.trailRate : 0
        if trail.particleBirthRate != rate { trail.particleBirthRate = rate }
    }

    /// T13 M2 v3: what the live lights add to the rim (KcLightRig.rim), once a frame.
    func setGlow(_ color: SIMD3<Float>, from dir: SIMD2<Float>) {
        guard reflection != nil, color != lastGlow || dir != lastGlowDir else { return }
        lastGlow = color; lastGlowDir = dir
        visual.setValue(SKAttributeValue(vectorFloat4: vector_float4(color.x, color.y, color.z, 0)), forAttribute: "a_glow")
        visual.setValue(SKAttributeValue(vectorFloat4: vector_float4(dir.x, dir.y, 0, 0)), forAttribute: "a_glowDir")
    }
    private var lastGlow = SIMD3<Float>(repeating: 0), lastGlowDir = SIMD2<Float>(repeating: 0)

    func setLaunchGateSolid(_ solid: Bool) {
        guard solid != launchGateSolid else { return }
        launchGateSolid = solid
        updateCollisionMask()
    }

    func setDiverterSolid(_ solid: Bool) {
        guard solid != diverterSolid else { return }
        diverterSolid = solid
        updateCollisionMask()
    }

    func setOrbitStopSolid(_ solid: Bool) {
        guard solid != orbitStopSolid else { return }
        orbitStopSolid = solid
        updateCollisionMask()
    }

    func setSaveGateSolid(_ solid: Bool) {
        guard solid != saveGateSolid else { return }
        saveGateSolid = solid
        updateCollisionMask()
    }

    private func updateCollisionMask() {
        guard let body = physicsBody else { return }
        if layer == .ride {                                    // riding — nothing touches it
            body.categoryBitMask = KcPhysicsCategory.rideBall
            body.collisionBitMask = 0
            body.contactTestBitMask = 0
            return
        }
        if layer != .floor {                                   // on a ramp: its level only, and no floor contacts
            body.categoryBitMask = activeRamp?.ballCategory ?? KcPhysicsCategory.rampBall
            body.collisionBitMask = (activeRamp?.wallCategory ?? KcPhysicsCategory.rampWall)
                | (activeRamp?.ballCategory ?? KcPhysicsCategory.rampBall)
            body.contactTestBitMask = 0
            return
        }
        body.categoryBitMask = flipperGhostSteps > 0 ? KcPhysicsCategory.ghostBall : KcPhysicsCategory.ball
        body.contactTestBitMask = KcPhysicsCategory.slingshot | KcPhysicsCategory.bumper
            | KcPhysicsCategory.rollover | KcPhysicsCategory.target
        var mask = KcPhysicsCategory.wall | KcPhysicsCategory.flipper | KcPhysicsCategory.slingshot
            | KcPhysicsCategory.bumper | KcPhysicsCategory.target | KcPhysicsCategory.ball
            | KcPhysicsCategory.toy                         // M3 v4: the boat's captive ball
        if launchGateSolid { mask |= KcPhysicsCategory.launchGate }
        if saveGateSolid || diverterSolid { mask |= KcPhysicsCategory.diverter }
        if orbitStopSolid { mask |= KcPhysicsCategory.orbitStop }
        if flipperGhostSteps > 0 { mask &= ~KcPhysicsCategory.flipper }
        body.collisionBitMask = mask
    }
}
