// Table Y: one ball (Table 13's ball, with a glow it carries).
// T9 M1 v2: the ramp layer (CHOMP!'s: rampUp / rampDown on a TyRamp) plus a scripted ride (scoop holds, the Old Well's
// subway, the Forest Gate).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

/// Which level a ball is on: the floor, up or down a ramp, or a scripted ride (the scene moves it along a path;
/// nothing collides with it).
enum TyBallLayer { case floor, rampUp, rampDown, ride }

/// One ball in play. The node carries the physics body; `visual` is the look. Per-ball state lives here, so
/// multiball works from the start.
final class TyBall: SKNode {
    /// The shaded steel ball (Grey Invasion's ball.png), counter-rotated every frame so the highlight stays top-left.
    let visual: SKSpriteNode
    private let shadow: SKSpriteNode
    private let shadowOffset = CGVector(dx: 4, dy: -4)
    /// In the oblique view the ball's centre (9 pt above the floor) draws this far up the table.
    private static let lift = TyTableLayout.ballRadius * TyTableLayout.oblique
    let trail = Effects.ballTrail()
    /// Warm light the ball carries (the scene sets it: strong in the dark).
    let glow = SKSpriteNode(imageNamed: "spark")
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
    private(set) var layer: TyBallLayer = .floor
    /// The ramp a ramp-layer ball is on (its rails and ball category).
    var activeRamp: TyRamp? {
        didSet { if activeRamp !== oldValue { applyLevel() } }
    }
    /// How high the ramp under this ball is (0 on the floor); the scene sets it each frame. The ball draws lifted by
    /// height × oblique so it rides on the drawn ramp.
    var rampHeight: CGFloat = 0
    private var drawnHeight: CGFloat = 0
    var isOnFloor: Bool { layer == .floor }

    func setLayer(_ newLayer: TyBallLayer) {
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
        let r = TyTableLayout.ballRadius
        // T13 M2 v1: the table's own Blender-rendered chrome ball (tools/tx_bake_ball.py), else the shared grey-box ball.
        visual = SKSpriteNode(imageNamed: UIImage(named: "ty_ball") != nil ? "ty_ball" : "ball")
        visual.size = CGSize(width: r * 2 * TyBall.lookScale, height: r * 2 * TyBall.lookScale)
        shadow = SKSpriteNode(imageNamed: "ballshadow")
        shadow.size = CGSize(width: r * 2.7 * TyBall.lookScale, height: r * 2.7 * TyBall.lookScale)
        shadow.zPosition = -5
        previousPosition = point
        super.init()
        position = point
        name = "ball"
        zPosition = 10

        addChild(shadow)
        addChild(trail)
        glow.size = CGSize(width: 130, height: 130); glow.blendMode = .add; glow.color = SKColor(red: 1, green: 0.85, blue: 0.6, alpha: 1)
        glow.colorBlendFactor = 1; glow.alpha = 0.12; glow.zPosition = -3
        addChild(glow)
        addChild(visual)
        BallHighlight.attach(to: visual, radius: r * TyBall.lookScale)   // Settings: ball highlight

        let body = SKPhysicsBody(circleOfRadius: r)
        body.mass = TyTableLayout.ballMass
        body.restitution = TyTableLayout.ballRestitution
        body.friction = 0.1
        body.linearDamping = 0.05
        body.angularDamping = 0.1
        body.allowsRotation = true
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = TyPhysicsCategory.ball
        body.contactTestBitMask = TyPhysicsCategory.slingshot | TyPhysicsCategory.bumper
            | TyPhysicsCategory.rollover | TyPhysicsCategory.target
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
        let lift = Self.lift + drawnHeight * TyTableLayout.oblique
        visual.position = CGPoint(x: -lift * sin(a), y: lift * cos(a))
        visual.setScale(1 + 0.15 * drawnHeight / TyTableLayout.rampTopHeight)
        shadow.zRotation = a
        let so = CGVector(dx: shadowOffset.dx, dy: shadowOffset.dy + drawnHeight * TyTableLayout.oblique)
        shadow.position = CGPoint(x: so.dx * cos(a) - so.dy * sin(a),
                                  y: so.dx * sin(a) + so.dy * cos(a))
        if trail.targetNode == nil { trail.targetNode = scene }
        trail.position = visual.position
        let v = physicsBody?.velocity ?? .zero
        let rate = hypot(v.dx, v.dy) > Self.trailMinSpeed ? Self.trailRate : 0
        if trail.particleBirthRate != rate { trail.particleBirthRate = rate }
    }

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
            body.categoryBitMask = TyPhysicsCategory.rideBall
            body.collisionBitMask = 0
            body.contactTestBitMask = 0
            return
        }
        if layer != .floor {                                   // on a ramp: its level only, and no floor contacts
            body.categoryBitMask = activeRamp?.ballCategory ?? TyPhysicsCategory.rampBall
            body.collisionBitMask = (activeRamp?.wallCategory ?? TyPhysicsCategory.rampWall)
                | (activeRamp?.ballCategory ?? TyPhysicsCategory.rampBall)
            body.contactTestBitMask = 0
            return
        }
        body.categoryBitMask = flipperGhostSteps > 0 ? TyPhysicsCategory.ghostBall : TyPhysicsCategory.ball
        body.contactTestBitMask = TyPhysicsCategory.slingshot | TyPhysicsCategory.bumper
            | TyPhysicsCategory.rollover | TyPhysicsCategory.target
        var mask = TyPhysicsCategory.wall | TyPhysicsCategory.flipper | TyPhysicsCategory.slingshot
            | TyPhysicsCategory.bumper | TyPhysicsCategory.target | TyPhysicsCategory.ball
            | TyPhysicsCategory.toy                         // M3 v4: the boat's captive ball
        if launchGateSolid { mask |= TyPhysicsCategory.launchGate }
        if saveGateSolid || diverterSolid { mask |= TyPhysicsCategory.diverter }
        if orbitStopSolid { mask |= TyPhysicsCategory.orbitStop }
        if flipperGhostSteps > 0 { mask &= ~TyPhysicsCategory.flipper }
        body.collisionBitMask = mask
    }
}
