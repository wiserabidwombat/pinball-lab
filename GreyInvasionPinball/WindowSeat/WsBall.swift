// Window Seat: one ball in play. It carries the physics body and says how high it is; WsRenderer draws it.
import SpriteKit
import CoreGraphics

/// Which level a ball is on: the floor, up or down a ramp, or held in the telephone (nothing touches it, nobody sees it).
enum WsBallLayer { case floor, rampUp, rampDown, held }

final class WsBall: SKNode {
    /// Where the ball was last step (for line-crossing switches), and its velocity then (for the flippers).
    var previousPosition: CGPoint
    var previousVelocity = CGVector.zero
    /// After a contact launch the flippers let this ball go for a few steps, so the rising face can't catch it twice.
    var flipperGhostSteps = 0 { didSet { if (flipperGhostSteps > 0) != (oldValue > 0) { updateMasks() } } }
    private(set) var launchGateSolid = false
    private(set) var layer: WsBallLayer = .floor
    /// The ramp a ramp ball is on (its rails and ball category).
    var activeRamp: WsRamp? { didSet { if activeRamp !== oldValue { updateMasks() } } }
    var isOnFloor: Bool { layer == .floor }
    /// How high the bottom of the ball is: the ramp under it, or falling off the end of one.
    private(set) var height: CGFloat = 0
    private var fall: CGFloat = 0

    init(at point: CGPoint) {
        previousPosition = point
        super.init()
        position = point
        name = "ball"
        let body = SKPhysicsBody(circleOfRadius: WsTableLayout.ballRadius)
        body.mass = WsTableLayout.ballMass
        body.restitution = WsTableLayout.ballRestitution
        body.friction = 0.1
        body.linearDamping = 0.05
        body.angularDamping = 0.1
        body.allowsRotation = true
        body.usesPreciseCollisionDetection = true
        physicsBody = body
        updateMasks()
    }
    required init?(coder: NSCoder) { fatalError() }

    func setLayer(_ l: WsBallLayer) {
        layer = l
        if l == .floor || l == .held { activeRamp = nil }
        if l == .held { height = 0; fall = 0 }
        physicsBody?.affectedByGravity = l != .held
        updateMasks()
    }
    func setLaunchGateSolid(_ s: Bool) { if s != launchGateSolid { launchGateSolid = s; updateMasks() } }

    /// Once a step: sit on the ramp, or drop to the floor.
    func settleHeight(dt: CGFloat) {
        if layer == .rampUp || layer == .rampDown {
            let h = activeRamp?.height(at: position) ?? 0
            height += (h - height) * 0.5
            fall = 0
        } else if height > 0 {
            fall += 700 * dt
            height = max(0, height - fall * dt)
        }
    }

    private func updateMasks() {
        typealias C = WsPhysicsCategory
        guard let body = physicsBody else { return }
        switch layer {
        case .held:
            body.categoryBitMask = C.rideBall; body.collisionBitMask = 0; body.contactTestBitMask = 0
        case .rampUp, .rampDown:                                   // its own level only
            body.categoryBitMask = activeRamp?.ballCategory ?? C.rampBall
            body.collisionBitMask = (activeRamp?.wallCategory ?? C.rampWall) | (activeRamp?.ballCategory ?? C.rampBall)
            body.contactTestBitMask = 0
        case .floor:
            body.categoryBitMask = flipperGhostSteps > 0 ? C.ghostBall : C.ball
            body.contactTestBitMask = C.slingshot | C.bumper | C.target
            var m = C.wall | C.flipper | C.slingshot | C.bumper | C.target | C.ball
            if launchGateSolid { m |= C.launchGate }
            if flipperGhostSteps > 0 { m &= ~C.flipper }
            body.collisionBitMask = m
        }
    }
}
