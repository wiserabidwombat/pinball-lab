// Pinball Lab Table 11 (The Naturalist): the Pond Deck + the Growing Field Station. M1 v2 = round 4's FLOOR in grey
// box, playable (Aaron 11-28: ideas 1 + 4 from the research round; the Burrow later). From the M1 v1 scene (Quest's kit):
//   - the lower table (Neon Labyrinth's cell kit with the angled inlane feeds, both knees), the shooter lane with
//     CHOMP!'s plunger and a one-way launch gate;
//   - five direct shots: the LEFT ORBIT (round the arch, made along the top), the CULVERT (a lane straight up under the
//     deck into the pops), the FIELD STATION scoop (a catch zone; subway to the right inlane), the BOARDWALK RAMP (made
//     in its channel: the ball rides the ramp to the DOCK, waits, then rides the WATERFALL wire down to the left inlane:
//     the deck's physics come in M1 v3, this round the dock hands straight on to the waterfall), the RIGHT ORBIT (the
//     spinner; the branch turns it into the pops);
//   - three pop bumpers in the open back, under the deck's water.
// Drawn only this round: the Pond Deck (water, walls, its flippers, the Reed Bed, the Heron bank, the lily pop, the
// creature's swim), the ramp, the waterfall wire, the station's L1 tent.
// Geometry: NatStationLayout.swift (generated from tools/nat_deck.py, checked by nat_deck_checks.py / nat_deck_sim.py).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class NatTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    /// A ball moved along a path by the scene (collisions and gravity off), then let go with a set velocity.
    private struct Ride {
        let ball: NatBall
        let path: [CGPoint]
        let cumulative: [CGFloat]
        var s: CGFloat = 0
        let speed: CGFloat
        let release: CGVector
        /// Hidden while riding (a subway under the table).
        let hidden: Bool
        /// At its end the ball is held in the dock (the ramp's end) instead of being let go.
        var toDock = false
        var total: CGFloat { cumulative.last ?? 0 }
    }

    /// A scoop: catches a floor ball whose path passes within `radius` of `center` (or that is inside its catch zone),
    /// holds it, then sends it by subway to an inlane.
    private struct Scoop {
        enum Kind { case station, dock }
        let kind: Kind
        let center: CGPoint
        let radius: CGFloat
        let zone: [CGPoint]
        var held: NatBall? = nil
        var releaseAt: TimeInterval = 0
        var ignored: NatBall? = nil
        var ignoreUntil: TimeInterval = 0
    }

    private let game: NatGameState
    private let settings: GameSettings
    private let cameraRig = NatCameraRig()
    private let sound = MonSoundPlayer()
    /// The touch surface when the SKRenderer host draws the scene (devices); `view` is nil then.
    weak var hostView: UIView?
    private var buildTag: SKLabelNode?
    private var buildTagBack: SKShapeNode?
    private var buildTagAt: TimeInterval = 0
    private var fpsWindowStart: CFTimeInterval = 0
    private var fpsLastFrame: CFTimeInterval = 0
    private var fpsFrames = 0
    private var fpsWorstGap: CFTimeInterval = 0
    private var fpsShown = 0
    private var fpsWorstShown = 0
    private var fpsLow = 0
    private var lastStep: CGFloat = 0

    private var balls: [NatBall] = []
    private var rides: [Ride] = []
    private var slingshots: [NatSlingshot] = []
    private var leftFlipper: NatFlipper!
    private var rightFlipper: NatFlipper!
    private var plunger: SKShapeNode!
    private var isBuilt = false
    private let hitHaptic = Haptic(style: .medium)

    private var scoops: [Scoop] = []
    private var bumperNodes: [SKShapeNode] = []
    private var bumperLastHit: [TimeInterval] = []
    private var bumperFlashUntil: [TimeInterval] = []
    private var spinnerFlash: SKShapeNode?
    private var lastSpinAt: TimeInterval = 0
    /// Shots made this game (left orbit, culvert, station, ramp, right orbit), for the build tag until the rules count bait.
    private var shots: [String: Int] = [:]
    private var spins: CGFloat = 0
    /// Balls that went up the left orbit's lane: only they can make the orbit (M1 v1 review: a bumper kick across the top
    /// counted as one).
    private var orbitArmed: Set<ObjectIdentifier> = []
    private var pops = 0

    // Plunger and input
    private var plungerStartY: CGFloat = 0
    private var plungerPull: CGFloat = 0
    private var activeTouches: [UITouch: Control] = [:]
    private let nudge = Nudge()
    private var padLeft = false
    private var padRight = false
    private var padAArmed = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches never eat timers.
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var nextBallAt: TimeInterval?
    private var bannerClearAt: TimeInterval?
    /// The menu: physics stopped, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls() }
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() }
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    // Grey-box colours (the skill's): green walls on near-black, orange for anything that kicks or is one-way,
    // silver for wires, salmon bumper discs; each habitat gets a faint tint so its parts read at a glance.
    static let wallColor = SKColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1)
    static let floorColor = SKColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1)
    static let islandColor = SKColor(red: 0.07, green: 0.14, blue: 0.10, alpha: 1)
    static let kickColor = SKColor(red: 1.0, green: 0.60, blue: 0.24, alpha: 1)
    static let wireColor = SKColor(white: 0.78, alpha: 0.75)
    static let targetColor = SKColor(red: 1.0, green: 0.82, blue: 0.42, alpha: 1)
    static let bumperColor = SKColor(red: 0.94, green: 0.54, blue: 0.49, alpha: 1)
    static let pondColor = SKColor(red: 0.29, green: 0.64, blue: 0.78, alpha: 1)
    static let caveColor = SKColor(red: 0.54, green: 0.49, blue: 0.66, alpha: 1)
    static let groveColor = SKColor(red: 0.37, green: 0.68, blue: 0.35, alpha: 1)
    static let skyColor = SKColor(red: 0.88, green: 0.72, blue: 0.30, alpha: 1)
    static let cabinColor = SKColor(red: 0.82, green: 0.52, blue: 0.31, alpha: 1)
    static let waterColor = SKColor(red: 0.24, green: 0.56, blue: 0.72, alpha: 1)
    static let deckWallColor = SKColor(red: 0.62, green: 0.83, blue: 0.92, alpha: 1)
    static let labelColor = SKColor(white: 1, alpha: 0.35)
    static let buildTagText = "T11 M1 v2"
    init(game: NatGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: NatTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.01, green: 0.01, blue: 0.03, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: NatTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        buildTable()
        addBuildTag()
        refreshCamera()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        refreshCamera()
    }

    /// The table menu is shown Top-Down; play uses the saved camera (Flying, Wide or Top-Down).
    private var effectiveCameraMode: CameraMode { isAttractMode ? .topDown : settings.cameraMode }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        typealias F = NatStationLayout
        addFloor()
        addWall(points: F.outerWall, friction: NatTableLayout.railFriction, restitution: NatTableLayout.railRestitution)
        addWall(points: F.rightWall)
        addWall(points: F.shooterLaneWall)
        for pts in [F.laneGuideLeft, F.laneGuideRight, F.outlanePostRailLeft, F.outlanePostRailRight, F.leftKnee, F.rampLip] {
            addWall(points: pts)
        }
        for block in [F.leftDivider, F.station, F.rightDivider] {
            addWall(points: block, fill: Self.islandColor)
        }
        addWall(points: [F.branch.0, F.branch.1], friction: NatTableLayout.railFriction,
                restitution: NatTableLayout.railRestitution)
        for p in [F.laneGuidePostLeft, F.laneGuidePostRight, F.outlanePostLeft, F.outlanePostRight] {
            addPost(at: p, radius: F.laneGuidePostRadius)
        }
        for p in F.mouthPosts { addPost(at: p, radius: F.postRadius) }

        for s in [F.slingLeft, F.slingRight] {
            let sling = NatSlingshot(top: s[0], corner: s[1], tip: s[2], artBaked: false,
                                     kickFrom: NatTableLayout.slingKickFrom, kickTo: NatTableLayout.slingKickTo)
            addChild(sling)
            slingshots.append(sling)
        }
        hitHaptic.prepare()

        leftFlipper = NatFlipper(side: .left, pivot: F.pivotLeft)
        rightFlipper = NatFlipper(side: .right, pivot: F.pivotRight)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        addPlunger()
        addLaunchGate()
        addBumpers()
        // The dock is only a hold point at the ramp's end (it never catches floor balls).
        scoops = [Scoop(kind: .station, center: F.stationHole, radius: 18, zone: F.stationCatchZone),
                  Scoop(kind: .dock, center: F.dock, radius: 0, zone: [])]
        addHole(at: F.stationHole)
        addSpinner()
        addSwitchMarks()
        addDrawnStation()
        addDrawnDeck()
        addDrawnRamp()
        addDrawnWaterfall()
        addAreaLabels()
    }

    private func addFloor() {
        let path = CGMutablePath()
        path.addLines(between: NatStationLayout.outerWall)
        path.closeSubpath()
        let floor = SKShapeNode(path: path)
        floor.fillColor = Self.floorColor
        floor.strokeColor = .clear
        floor.zPosition = -20
        addChild(floor)
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = NatTableLayout.wallFriction,
                         restitution: CGFloat = NatTableLayout.wallRestitution,
                         fill: SKColor? = nil,
                         z: CGFloat = -19.5) {
        // A closed outline (last point = first) is an edge LOOP (CHOMP! M3 v13b: an edge chain lost its closing edge).
        let closed = points.count > 2 && points.first == points.last
        let path = CGMutablePath()
        if closed {
            path.addLines(between: Array(points.dropLast()))
            path.closeSubpath()
        } else {
            path.addLines(between: points)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = Self.wallColor
        node.fillColor = fill ?? .clear
        node.lineWidth = 3
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = z
        let body = closed ? SKPhysicsBody(edgeLoopFrom: path) : SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = NatPhysicsCategory.wall
        body.collisionBitMask = NatPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
    }

    private func addPost(at p: CGPoint, radius r: CGFloat) {
        let post = SKShapeNode(circleOfRadius: r)
        post.position = p
        post.fillColor = SKColor(white: 0.85, alpha: 1)
        post.strokeColor = Self.wallColor
        post.lineWidth = 1.5
        post.zPosition = -19
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = NatTableLayout.postRestitution
        body.friction = 0.2
        body.categoryBitMask = NatPhysicsCategory.wall
        body.collisionBitMask = NatPhysicsCategory.ball
        post.physicsBody = body
        addChild(post)
    }

    private func addPlunger() {
        let size = NatTableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = NatTableLayout.plungerRestPosition
        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = NatPhysicsCategory.wall
        body.collisionBitMask = NatPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        plunger = node
    }

    /// The one-way flap at the top of the shooter lane: solid only for a ball above it (NatBall.launchGateSolid).
    private func addLaunchGate() {
        let (a, b) = NatStationLayout.launchGate
        let path = CGMutablePath()
        path.addLines(between: [a, b])
        let node = SKShapeNode(path: path)
        node.strokeColor = Self.kickColor
        node.lineWidth = 4
        node.lineCap = .round
        node.zPosition = -18.5
        let body = SKPhysicsBody(edgeFrom: a, to: b)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = NatPhysicsCategory.launchGate
        body.collisionBitMask = NatPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
    }

    private func addHole(at p: CGPoint) {
        let hole = SKShapeNode(circleOfRadius: 15)
        hole.position = p
        hole.fillColor = .black
        hole.strokeColor = Self.targetColor
        hole.lineWidth = 2
        hole.zPosition = -18.8
        addChild(hole)
    }

    /// The three pop bumpers under the deck: static discs; a hit sets the ball's velocity away from the centre (in contacts).
    private func addBumpers() {
        let r = NatStationLayout.bumperRadius
        for c in NatStationLayout.bumpers {
            let node = SKShapeNode(circleOfRadius: r)
            node.position = c
            node.fillColor = Self.bumperColor
            node.strokeColor = SKColor(white: 1, alpha: 0.8)
            node.lineWidth = 2
            node.zPosition = -18
            let body = SKPhysicsBody(circleOfRadius: r)
            body.isDynamic = false
            body.restitution = 0.1
            body.friction = 0.1
            body.categoryBitMask = NatPhysicsCategory.bumper
            body.collisionBitMask = NatPhysicsCategory.ball
            node.physicsBody = body
            addChild(node)
            bumperNodes.append(node)
        }
        bumperLastHit = Array(repeating: -1, count: bumperNodes.count)
        bumperFlashUntil = Array(repeating: 0, count: bumperNodes.count)
    }

    /// The right orbit's spinner across the lane (it spins from the ball's speed; drawn as a bar that flashes).
    private func addSpinner() {
        let (a, b) = NatStationLayout.spinnerLine
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: a.x + 3, y: a.y), CGPoint(x: b.x - 3, y: b.y)])
        let node = SKShapeNode(path: path)
        node.strokeColor = Self.kickColor
        node.lineWidth = 4
        node.zPosition = -18
        addChild(node)
        spinnerFlash = node
    }

    /// Dashed marks on the floor where the lane switches sit (left orbit, culvert, station catch line, ramp made, right orbit).
    private func addSwitchMarks() {
        typealias F = NatStationLayout
        let marks: [(CGFloat, CGFloat, CGFloat, SKColor)] = [
            (F.wallLeftX + 4, F.orbitLeftInnerX - 4, F.orbitLeftSwitchY, Self.groveColor),
            (F.culvertLeftX + 6, F.culvertRightX - 6, F.culvertSwitchY, Self.pondColor),
            (F.stationLeftX + 6, F.stationRightX - 6, F.stationCatchZone[0].y, Self.cabinColor),
            (F.rampCenterX - F.rampChannelHalfWidth + 4, F.rampCenterX + F.rampChannelHalfWidth - 4, F.rampMadeY, Self.skyColor),
            (F.orbitRightInnerX + 4, F.wallRightX - 4, F.orbitRightSwitchY, Self.groveColor),
        ]
        for (x0, x1, y, color) in marks {
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: x0, y: y), CGPoint(x: x1, y: y)])
            let node = SKShapeNode(path: path.copy(dashingWithPhase: 0, lengths: [5, 4]))
            node.strokeColor = color.withAlphaComponent(0.8)
            node.lineWidth = 2
            node.zPosition = -18.6
            addChild(node)
        }
    }

    /// A polyline offset sideways by `w` (+ = left of the direction of travel).
    private static func offset(_ path: [CGPoint], _ w: CGFloat) -> [CGPoint] {
        path.indices.map { i in
            let a = path[max(0, i - 1)], b = path[min(path.count - 1, i + 1)]
            let len = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            return CGPoint(x: path[i].x - (b.y - a.y) / len * w, y: path[i].y + (b.x - a.x) / len * w)
        }
    }

    private func addLine(_ points: [CGPoint], color: SKColor, width: CGFloat, z: CGFloat, dashed: Bool = false) {
        guard points.count > 1 else { return }
        let path = CGMutablePath()
        path.addLines(between: points)
        let node = SKShapeNode(path: dashed ? path.copy(dashingWithPhase: 0, lengths: [4, 4]) : path)
        node.strokeColor = color
        node.lineWidth = width
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = z
        addChild(node)
    }

    /// The boardwalk ramp's raised part, from the made line to the dock (drawn; a made ball rides it).
    private func addDrawnRamp() {
        typealias F = NatStationLayout
        let path = F.rampPath.filter { $0.y >= F.rampMadeY - 30 || $0.x < F.rampCenterX - 1 }
        let w = F.rampChannelHalfWidth
        let band = CGMutablePath()
        band.addLines(between: Self.offset(path, w) + Self.offset(path, -w).reversed())
        band.closeSubpath()
        let plastic = SKShapeNode(path: band)
        plastic.fillColor = Self.skyColor.withAlphaComponent(0.16)
        plastic.strokeColor = Self.skyColor.withAlphaComponent(0.6)
        plastic.lineWidth = 1.5
        plastic.zPosition = 15
        addChild(plastic)
        let dock = SKShapeNode(circleOfRadius: 15)
        dock.position = F.dock
        dock.fillColor = .black
        dock.strokeColor = Self.skyColor
        dock.lineWidth = 2
        dock.zPosition = 15.5
        addChild(dock)
    }

    /// The waterfall: the wire from under the deck's drain down to the left inlane (a ball rides it).
    private func addDrawnWaterfall() {
        let path = NatStationLayout.waterfallPath
        for side in [Self.offset(path, 9), Self.offset(path, -9)] {
            addLine(side, color: Self.wireColor, width: 1.6, z: 16)
        }
    }

    /// The field station at L1: a tent on the station's roof (the cabin and the tower come with the levels).
    private func addDrawnStation() {
        let c = NatStationLayout.stationHole
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: c.x - 58, y: 1034), CGPoint(x: c.x, y: 1076), CGPoint(x: c.x + 58, y: 1034)])
        path.closeSubpath()
        let tent = SKShapeNode(path: path)
        tent.fillColor = Self.cabinColor.withAlphaComponent(0.25)
        tent.strokeColor = Self.cabinColor.withAlphaComponent(0.85)
        tent.lineWidth = 2
        tent.zPosition = -18.7
        addChild(tent)
    }

    /// The Pond Deck, raised over the back: drawn only this round (its physics layer comes in M1 v3). Floor balls
    /// under it show through the water.
    private func addDrawnDeck() {
        typealias F = NatStationLayout
        let plan = CGMutablePath()
        plan.addLines(between: Array(F.deckPlan.dropLast()))
        plan.closeSubpath()
        let water = SKShapeNode(path: plan)
        water.fillColor = Self.waterColor.withAlphaComponent(0.24)
        water.strokeColor = .clear
        water.zPosition = 13
        addChild(water)
        for wall in F.deckWalls { addLine(wall, color: Self.deckWallColor.withAlphaComponent(0.85), width: 2.5, z: 13.5) }
        for face in F.deckHeronFaces { addLine(face, color: Self.targetColor, width: 5, z: 13.6) }
        for (pivot, side) in [(F.deckPivotLeft, CGFloat(1)), (F.deckPivotRight, CGFloat(-1))] {
            let a = F.flipperRestAngle
            let tip = CGPoint(x: pivot.x + side * F.flipperLength * cos(a), y: pivot.y - F.flipperLength * sin(a))
            addLine([pivot, tip], color: SKColor(white: 0.85, alpha: 0.7), width: 16, z: 13.6)
        }
        func disc(_ p: CGPoint, _ r: CGFloat, fill: SKColor, stroke: SKColor) {
            let node = SKShapeNode(circleOfRadius: r)
            node.position = p
            node.fillColor = fill
            node.strokeColor = stroke
            node.lineWidth = 1.5
            node.zPosition = 13.7
            addChild(node)
        }
        disc(F.deckReedHole, 15, fill: .black, stroke: Self.deckWallColor)
        for p in F.deckReedPosts { disc(p, 5, fill: SKColor(white: 0.85, alpha: 1), stroke: Self.deckWallColor) }
        for p in F.deckLilyPops {
            disc(p, F.deckLilyPopRadius, fill: Self.groveColor.withAlphaComponent(0.8), stroke: SKColor(white: 1, alpha: 0.7))
        }
        addLine(F.deckSwim, color: Self.groveColor.withAlphaComponent(0.7), width: 1.5, z: 13.6, dashed: true)
    }

    private func addAreaLabels() {
        typealias F = NatStationLayout
        let items: [(String, CGPoint, SKColor, Bool)] = [
            ("LEFT ORBIT", CGPoint(x: 46, y: 700), Self.groveColor, true),
            ("CULVERT", CGPoint(x: (F.culvertLeftX + F.culvertRightX) / 2, y: 790), Self.pondColor, false),
            ("STATION", CGPoint(x: F.centerX, y: 850), Self.cabinColor, false),
            ("BOARDWALK", CGPoint(x: F.rampCenterX, y: 770), Self.skyColor, false),
            ("RIGHT ORBIT", CGPoint(x: 550, y: 720), Self.groveColor, true),
            ("THE POND", CGPoint(x: 225, y: 1290), Self.deckWallColor, false),
            ("REED BED", CGPoint(x: 110, y: 1255), Self.deckWallColor, false),
            ("HERON", CGPoint(x: 330, y: 1215), Self.targetColor, false),
        ]
        for (text, p, color, vertical) in items {
            let label = SKLabelNode(text: text)
            label.fontName = "Menlo-Bold"
            label.fontSize = vertical ? 9 : 10
            label.fontColor = color.withAlphaComponent(0.6)
            label.verticalAlignmentMode = .center
            label.position = p
            label.zPosition = 17
            if vertical { label.zRotation = .pi / 2 }
            addChild(label)
        }
    }

    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
        let label = SKLabelNode(text: Self.buildTagText)
        label.fontName = "Menlo-Bold"
        label.fontSize = 12
        label.fontColor = SKColor(white: 1, alpha: 0.85)
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .bottom
        label.numberOfLines = 0
        label.zPosition = 50
        cameraRig.node.addChild(label)
        let back = SKShapeNode()
        back.fillColor = SKColor(white: 0, alpha: 0.6)
        back.strokeColor = .clear
        back.zPosition = 49
        cameraRig.node.addChild(back)
        buildTagBack = back
        buildTag = label
        #endif
    }

    /// Camera children use screen points, centred on the screen. Text changes at most 4 times a second.
    private func placeBuildTag() {
        guard let buildTag else { return }
        buildTag.position = CGPoint(x: -size.width / 2 + 10, y: -size.height / 2 + 10)
        let t = CACurrentMediaTime()
        let gap = t - fpsLastFrame
        fpsLastFrame = t
        if gap > 0.5 {
            fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
        } else {
            fpsFrames += 1
            fpsWorstGap = max(fpsWorstGap, gap)
            let window = t - fpsWindowStart
            if window >= 0.5 {
                fpsShown = Int((Double(fpsFrames) / window).rounded())
                fpsWorstShown = Int((fpsWorstGap * 1000).rounded())
                if fpsLow == 0 || fpsShown < fpsLow { fpsLow = fpsShown }
                fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
            }
        }
        guard gameTime - buildTagAt >= 0.25 else { return }
        buildTagAt = gameTime
        var speed = 0
        if let v = focusBall?.physicsBody?.velocity {
            speed = Int(hypot(v.dx, v.dy) / 10) * 10
        }
        let fps = fpsShown > 0 ? "\(fpsShown) fps · low \(fpsLow) · worst \(fpsWorstShown) ms\n" : ""
        let hab = [("o", "orbitL"), ("c", "culvert"), ("s", "station"), ("r", "ramp"), ("O", "orbitR")]
            .map { "\($0.0)\(shots[$0.1] ?? 0)" }.joined(separator: " ")
        let text = "\(fps)\(Self.buildTagText) · \(speed) · \(hab) · spin \(Int(spins)) · pop \(pops)"
        if buildTag.text != text {
            buildTag.text = text
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    // MARK: - Balls

    /// The ball the camera follows: the lowest one in play.
    private var focusBall: NatBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    private func removeBall(_ ball: NatBall) {
        rides.removeAll(where: { $0.ball === ball })
        for i in scoops.indices where scoops[i].held === ball { scoops[i].held = nil }
        orbitArmed.remove(ObjectIdentifier(ball))
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
    }

    private func removeAllBalls() {
        rides.removeAll()
        for i in scoops.indices { scoops[i].held = nil; scoops[i].ignored = nil }
        orbitArmed.removeAll()
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
    }

    private func placeBallOnPlunger() {
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // a tilt ends here
        let r = NatTableLayout.ballRadius
        let ball = NatBall(at: CGPoint(x: NatTableLayout.laneCenterX, y: NatTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
    }

    private func isOnPlunger(_ ball: NatBall) -> Bool {
        ball.isOnFloor && ball.position.x > NatStationLayout.laneWallX
            && ball.position.y < NatTableLayout.plungerRestTop + NatTableLayout.ballRadius * 3
    }

    private var plungerBall: NatBall? { balls.first(where: { isOnPlunger($0) }) }
    private var isBallOnPlunger: Bool { plungerBall != nil }

    /// Snaps the plunger back without a launch; a ball resting on the pulled plunger goes back on top of it (review:
    /// it would otherwise end up inside the plunger's body and be pushed through the lane floor).
    private func resetPlungerKeepingBall() {
        if plungerPull > 0, let b = plungerBall {
            b.position.y = NatTableLayout.plungerRestTop + NatTableLayout.ballRadius + 2
            b.physicsBody?.velocity = .zero
        }
        plungerPull = 0
        plunger?.position = NatTableLayout.plungerRestPosition
    }

    private func releasePlunger() {
        let power = plungerPull < 4 ? NatTableLayout.tapLaunchPower : plungerPull / NatTableLayout.plungerMaxPull
        if let body = plungerBall?.physicsBody {
            let speed = NatTableLayout.minLaunchSpeed
                + pow(power, NatTableLayout.plungePowerExponent) * (NatTableLayout.maxLaunchSpeed - NatTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
            sfx(.launch)
        }
        plunger.run(.move(to: NatTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    /// Puts a ball on a scripted ride (collisions and gravity off) from where it is along `path`.
    private func startRide(_ ball: NatBall, path: [CGPoint], speed: CGFloat, release: CGVector, hidden: Bool,
                           toDock: Bool = false) {
        ball.setLayer(.ride)
        ball.physicsBody?.velocity = .zero
        if hidden { ball.alpha = 0 }
        var cumulative: [CGFloat] = [0]
        for i in 1..<max(path.count, 1) {
            cumulative.append(cumulative[i - 1] + hypot(path[i].x - path[i - 1].x, path[i].y - path[i - 1].y))
        }
        rides.append(Ride(ball: ball, path: path, cumulative: cumulative, speed: speed, release: release, hidden: hidden,
                          toDock: toDock))
    }

    private func updateRides(_ dt: CGFloat) {
        var finished: [Int] = []
        for i in rides.indices {
            rides[i].s += rides[i].speed * dt
            let ride = rides[i]
            let s = min(ride.s, ride.total)
            var k = 1
            while k < ride.cumulative.count - 1 && ride.cumulative[k] < s { k += 1 }
            let a = ride.path[k - 1], b = ride.path[min(k, ride.path.count - 1)]
            let seg = max(ride.cumulative[min(k, ride.cumulative.count - 1)] - ride.cumulative[k - 1], 0.001)
            let f = min(max((s - ride.cumulative[k - 1]) / seg, 0), 1)
            ride.ball.position = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
            ride.ball.physicsBody?.velocity = .zero
            if ride.s >= ride.total { finished.append(i) }
        }
        for i in finished.reversed() {
            let ride = rides.remove(at: i)
            ride.ball.alpha = 1
            if ride.toDock {
                if let d = scoops.firstIndex(where: { $0.kind == .dock }), scoops[d].held == nil {
                    scoops[d].held = ride.ball             // stays on the ride layer while the dock holds it
                    scoops[d].releaseAt = gameTime + NatTableLayout.dockHold
                    ride.ball.position = scoops[d].center
                } else {
                    startDeckPassage(ride.ball)            // review: the dock is busy -> straight on (multiball later)
                }
                continue
            }
            ride.ball.setLayer(.floor)
            ride.ball.physicsBody?.velocity = ride.release
            ride.ball.previousPosition = ride.ball.position
        }
    }

    func newGame() {
        fpsLow = 0
        isAttractMode = false
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        shots = [:]
        spins = 0
        pops = 0
        game.reset()
        updateStatus()
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        plungerPull = 0
        plunger.position = NatTableLayout.plungerRestPosition
        placeBallOnPlunger()
        refreshCamera()
    }

    private func showBanner(_ text: String) {
        game.banner = text
        bannerClearAt = gameTime + NatTableLayout.bannerSeconds
    }

    private func updateStatus() {
        game.status = "FIELD STATION · BALL \(game.ball) OF \(NatTableLayout.ballsPerGame)"
    }

    /// A habitat shot (until the rules count bait): score, sound, a banner with this game's count.
    private func habitatShot(_ habitat: String, banner: String, points: Int, sound s: MonSound) {
        shots[habitat, default: 0] += 1
        game.add(points)
        sfx(s)
        showBanner("\(banner) · \(shots[habitat] ?? 0)")
    }

    private func sfx(_ s: MonSound) {
        sound.play(s, volume: Float(settings.soundVolume))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        for touch in touches {
            let p = touch.location(in: view)   // screen points: the camera moves the table
            if isBallOnPlunger, !activeTouches.values.contains(.plunger), isInPlungerZone(p, of: view) {
                activeTouches[touch] = .plunger
                plungerStartY = p.y
                plungerPull = 0
            } else {
                activeTouches[touch] = p.x < view.bounds.midX ? .left : .right
                nudge.swipeBegan(touch, at: p)
            }
        }
        updateFlippers()
    }

    private func isInPlungerZone(_ p: CGPoint, of view: UIView) -> Bool {
        let b = view.bounds
        return p.x > b.width * NatTableLayout.plungerZoneMinX && p.y > b.height * NatTableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), NatTableLayout.plungerMaxPull)
                plunger.position.y = NatTableLayout.plungerRestPosition.y - plungerPull
            case .left, .right:
                if let direction = nudge.swipeMoved(touch, to: p) { applyNudge(direction) }
            case nil:
                break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    private func endTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            nudge.swipeEnded(touch)
            if activeTouches.removeValue(forKey: touch) == .plunger {
                releasePlunger()
            }
        }
        updateFlippers()
    }

    private func updateFlippers() {
        var left = activeTouches.values.contains(.left) || padLeft
        var right = activeTouches.values.contains(.right) || padRight
        if nudge.tilted { left = false; right = false }      // tilted: dead flippers until the next ball
        if left && !leftFlipper.isPressed { sfx(.flipper) }
        if right && !rightFlipper.isPressed { sfx(.flipper) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
    }

    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { $0.isOnFloor && !isOnPlunger($0) }
        let outcome = nudge.nudge(direction, at: gameTime, balls: free.compactMap { $0.physicsBody })
        Nudge.haptic(for: outcome)
        switch outcome {
        case .ignored:
            return
        case .nudged:
            cameraRig.jolt(direction.unit, strength: Nudge.joltNudge)
        case .warning:
            cameraRig.jolt(direction.unit, strength: Nudge.joltWarning)
            cameraRig.shake(strength: 4, duration: 0.3)
            showBanner("TILT WARNING")
        case .tilt:
            cameraRig.jolt(direction.unit, strength: Nudge.joltTilt, duration: 0.35)
            cameraRig.shake(strength: 8, duration: 0.7)
            showBanner("TILT")
            updateFlippers()
        }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        resetPlungerKeepingBall()
        if leftFlipper != nil { updateFlippers() }
    }

    /// Pausing (Table 06's fix): a flipper finger still down stays held, so a cradled ball is still cradled after
    /// resume. The plunger pull and the gamepad let go.
    private func releaseNonTouchControls() {
        for (touch, kind) in activeTouches where kind == .plunger { activeTouches.removeValue(forKey: touch) }
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        resetPlungerKeepingBall()
        if leftFlipper != nil { updateFlippers() }
    }

    /// Game controller (CHOMP!'s): shoulders/triggers flip, A held or the right stick pulled down works the plunger.
    private func updateGamepad() {
        let pad = LabGamepad.shared.state
        if !pad.aDown { padAArmed = true }
        if let direction = pad.nudge { applyNudge(direction) }
        if pad.left != padLeft || pad.right != padRight {
            padLeft = pad.left
            padRight = pad.right
            updateFlippers()
        }
        let pull = padAArmed ? pad.pull : 0
        let touchPlunger = activeTouches.values.contains(.plunger)
        if isBallOnPlunger, !touchPlunger, pull > 0 || (padAArmed && pad.aDown) {
            padPulling = true
            if pad.aDown { padPullByA = true }
            padPeakPull = max(padPeakPull, pull)
            plungerPull = pull * NatTableLayout.plungerMaxPull
            plunger.position.y = NatTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            let peak = padPeakPull * NatTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = NatTableLayout.plungerRestPosition
                }
            }
        }
    }

    // MARK: - Game loop

    override func update(_ realTime: TimeInterval) {
        let step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        lastRealTime = realTime
        gameTime += step
        let now = gameTime
        if isAttractMode { return }

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        updateRides(dt)
        handBallsToSwingingFlippers()
        slingshots.forEach { $0.settle() }
        governInlanes()
        updateScoops(now)
        let onPlunger = isBallOnPlunger
        if game.ballOnPlunger != onPlunger { game.ballOnPlunger = onPlunger }

        for i in bumperNodes.indices where bumperFlashUntil[i] > 0 && now >= bumperFlashUntil[i] {
            bumperFlashUntil[i] = 0
            bumperNodes[i].fillColor = Self.bumperColor
        }
        if now - lastSpinAt > 0.15 { spinnerFlash?.strokeColor = Self.kickColor }

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

        // A drain: the last ball in play costs a ball; the next comes on the plunger.
        let drained = balls.filter { $0.isOnFloor && $0.position.y < NatStationLayout.drainLineY }
        if !drained.isEmpty {
            drained.forEach { removeBall($0) }
            cameraRig.shake(strength: 3, duration: 0.25)
            sfx(.drain)
            if balls.isEmpty, nextBallAt == nil, !game.isGameOver {
                game.ballDrained()
                showBanner(game.isGameOver ? "GAME OVER" : "BALL \(game.ball)")
                updateStatus()
                if !game.isGameOver { nextBallAt = now + 0.8 }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            placeBallOnPlunger()
        }
    }

    /// A floor ball within reach of a flipper swinging up this frame belongs to the flipper model for the physics step.
    private func handBallsToSwingingFlippers() {
        guard NatTableLayout.flipperModel else { return }
        let r = NatTableLayout.ballRadius
        for ball in balls where ball.isOnFloor {
            for f in [leftFlipper!, rightFlipper!] where f.isSwingingUp && f.reaches(ball.position, ballRadius: r) {
                ball.flipperGhostSteps = max(ball.flipperGhostSteps, 1)
            }
        }
    }

    /// Hot inlane feeds: a ball rolling down an inlane is held to InlaneGovernor.maxSpeed so a held flipper can trap it.
    private func governInlanes() {
        for ball in balls where ball.isOnFloor {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: NatTableLayout.governorGuide,
                                                 mirrorSum: NatTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    // MARK: - Scoops

    /// Catches by path (the scoop rule): a floor ball whose path this frame passed within the radius, or that is inside
    /// the scoop's catch zone (the station channel above its catch line).
    private func catchInScoops(_ ball: NatBall, from p0: CGPoint, to p: CGPoint) {
        guard ball.isOnFloor else { return }
        for i in scoops.indices where scoops[i].held == nil && scoops[i].kind != .dock {
            if scoops[i].ignored === ball, gameTime < scoops[i].ignoreUntil { continue }
            let c = scoops[i].center
            let dx = p.x - p0.x, dy = p.y - p0.y
            let t = max(0, min(1, ((c.x - p0.x) * dx + (c.y - p0.y) * dy) / max(dx * dx + dy * dy, 0.001)))
            let q = CGPoint(x: p0.x + dx * t, y: p0.y + dy * t)
            guard hypot(q.x - c.x, q.y - c.y) < scoops[i].radius || Self.inside(p, scoops[i].zone) else { continue }
            scoops[i].held = ball
            scoops[i].releaseAt = gameTime + NatTableLayout.scoopHold
            ball.setLayer(.ride)
            ball.position = c
            ball.physicsBody?.velocity = .zero
            hitHaptic.impactOccurred(intensity: 0.8)
            habitatShot("station", banner: "FIELD STATION", points: NatPoints.scoop, sound: .scoopIn)
            return
        }
    }

    private func updateScoops(_ now: TimeInterval) {
        for i in scoops.indices {
            guard let ball = scoops[i].held else { continue }
            ball.position = scoops[i].center
            ball.physicsBody?.velocity = .zero
            guard now >= scoops[i].releaseAt else { continue }
            scoops[i].held = nil
            scoops[i].ignored = ball
            scoops[i].ignoreUntil = now + NatTableLayout.scoopRecapture
            sfx(.scoopOut)
            switch scoops[i].kind {
            case .station:
                // The subway under the table to the right inlane; out heading down.
                startRide(ball, path: [scoops[i].center, NatStationLayout.inlaneReleaseRight],
                          speed: NatTableLayout.subwaySpeed,
                          release: CGVector(dx: 0, dy: -NatTableLayout.inlaneReleaseSpeed), hidden: true)
            case .dock:
                startDeckPassage(ball)
            }
        }
    }

    /// M1 v2 (no deck physics yet): from the dock down the deck's right feed, through the spillway and down the
    /// waterfall wire to the left inlane, as one scripted ride.
    private func startDeckPassage(_ ball: NatBall) {
        typealias F = NatStationLayout
        let feedEnd = CGPoint(x: 2 * 225 - (F.deckPivotLeft.x - 3.4), y: F.deckPivotLeft.y + 12.6)   // above the right deck pivot
        let path = [F.dock, feedEnd] + F.waterfallPath
        startRide(ball, path: path, speed: NatTableLayout.wireRideSpeed,
                  release: CGVector(dx: 0, dy: -NatTableLayout.inlaneReleaseSpeed), hidden: false)
    }

    // MARK: - Physics frame

    /// The solid blocks (closed outlines): a floor ball whose centre ends up inside one is put back just outside its
    /// nearest edge, with any velocity into that edge removed (CHOMP! M3 v13).
    private let solidBlocks: [[CGPoint]] = [NatStationLayout.leftDivider, NatStationLayout.station,
                                           NatStationLayout.rightDivider]

    private static func inside(_ p: CGPoint, _ closed: [CGPoint]) -> Bool {
        let poly = closed.first == closed.last ? Array(closed.dropLast()) : closed
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    private func keepOutOfSolids(_ ball: NatBall) {
        let p = ball.position
        for closed in solidBlocks where closed.count > 3 && Self.inside(p, closed) {
            let poly = Array(closed.dropLast())
            var best = CGFloat.greatestFiniteMagnitude
            var q = p
            for i in 0..<poly.count {
                let a = poly[i], b = poly[(i + 1) % poly.count]
                let dx = b.x - a.x, dy = b.y - a.y
                let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / max(dx * dx + dy * dy, 0.001)))
                let c = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
                let d = hypot(p.x - c.x, p.y - c.y)
                if d < best { best = d; q = c }
            }
            let len = max(best, 0.001)
            let n = CGVector(dx: (q.x - p.x) / len, dy: (q.y - p.y) / len)      // outward (inside → the edge)
            let r = NatTableLayout.ballRadius + 0.5
            ball.position = CGPoint(x: q.x + n.dx * r, y: q.y + n.dy * r)
            if let body = ball.physicsBody {
                let v = body.velocity
                let vn = v.dx * n.dx + v.dy * n.dy
                if vn < 0 { body.velocity = CGVector(dx: v.dx - vn * n.dx, dy: v.dy - vn * n.dy) }
            }
            return
        }
    }

    /// Which side of the launch gate's line a point is on (> 0 = above it, the playfield side).
    private static func aboveLaunchGate(_ p: CGPoint) -> Bool {
        let (a, b) = NatStationLayout.launchGate
        return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) > 0
    }

    override func didSimulatePhysics() {
        typealias F = NatStationLayout
        let r = NatTableLayout.ballRadius
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if ball.flipperGhostSteps > 0 { ball.flipperGhostSteps -= 1 }
            let p0 = ball.previousPosition
            if ball.isOnFloor {
                leftFlipper.solveSwing(ball, ballRadius: r)
                rightFlipper.solveSwing(ball, ballRadius: r)
                keepOutOfSolids(ball)
                let v = body.velocity
                let speed = hypot(v.dx, v.dy)
                if speed > NatTableLayout.maxBallSpeed {
                    let scale = NatTableLayout.maxBallSpeed / speed
                    body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
                }
                let p = ball.position
                // The launch gate is solid only for a ball on its playfield side (a plunge passes up through it).
                ball.setLaunchGateSolid(p.x > F.laneWallX - 40 && Self.aboveLaunchGate(p))
                let up = p0.y < p.y
                if p.y < 700 { orbitArmed.remove(ObjectIdentifier(ball)) }   // fell back out of the lane: not an orbit
                // LEFT ORBIT: into the lane going up.
                if up, p0.y < F.orbitLeftSwitchY, p.y >= F.orbitLeftSwitchY, p.x < F.orbitLeftInnerX {
                    habitatShot("orbitL", banner: "LEFT ORBIT", points: NatPoints.laneShot, sound: .lane)
                    orbitArmed.insert(ObjectIdentifier(ball))
                }
                // The orbit made: crossing the line along the top of the arch going right.
                let (oa, ob) = F.orbitMadeLine
                if p0.x < oa.x, p.x >= oa.x, p.y > oa.y, p.y < ob.y, p.y > 1270,
                   orbitArmed.remove(ObjectIdentifier(ball)) != nil {
                    game.add(NatPoints.orbit)
                    sfx(.orbit)
                    showBanner("ORBIT")
                }
                // CULVERT: the rollover in the lane, going up.
                if up, p0.y < F.culvertSwitchY, p.y >= F.culvertSwitchY, p.x > F.culvertLeftX, p.x < F.culvertRightX {
                    habitatShot("culvert", banner: "CULVERT", points: NatPoints.laneShot, sound: .lane)
                }
                // RIGHT ORBIT: into the spinner lane going up; the spinner counts every crossing.
                if up, p0.y < F.orbitRightSwitchY, p.y >= F.orbitRightSwitchY, p.x > F.orbitRightInnerX,
                   p.x < F.wallRightX {
                    habitatShot("orbitR", banner: "RIGHT ORBIT", points: NatPoints.laneShot, sound: .lane)
                }
                let (sa, sb) = F.spinnerLine
                if (p0.y - sa.y) * (p.y - sa.y) < 0, p.x > sa.x, p.x < sb.x {
                    let n = max(1, speed / 250)
                    spins += n
                    lastSpinAt = gameTime
                    spinnerFlash?.strokeColor = .white
                    game.add(NatPoints.spin * Int(n.rounded()))
                    sfx(.spinner)
                }
                // BOARDWALK RAMP: up the channel past the made line -> the ball rides the ramp to the dock.
                if up, p0.y < F.rampMadeY, p.y >= F.rampMadeY, abs(p.x - F.rampCenterX) < F.rampChannelHalfWidth {
                    habitatShot("ramp", banner: "BOARDWALK", points: NatPoints.ramp, sound: .ramp)
                    let rest = F.rampPath.drop(while: { $0.y <= p.y && $0.x >= F.rampCenterX - 1 })
                    startRide(ball, path: [p] + Array(rest) + [F.dock], speed: NatTableLayout.rampRideSpeed,
                              release: .zero, hidden: false, toDock: true)
                }
                catchInScoops(ball, from: p0, to: p)
            }
            ball.previousPosition = ball.position
            ball.previousVelocity = body.velocity
            ball.updateLook()
        }
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        placeBuildTag()
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        let ballish = NatPhysicsCategory.ball | NatPhysicsCategory.ghostBall
        if a.categoryBitMask & ballish != 0 {
            ballBody = a; other = b
        } else if b.categoryBitMask & ballish != 0 {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? NatBall, let node = other.node else { return }

        switch other.categoryBitMask {
        case NatPhysicsCategory.slingshot:
            if let sling = node.parent as? NatSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                game.add(NatPoints.slingshot)
                hitHaptic.impactOccurred(intensity: 0.6)
                Effects.burst(in: self, at: ballNode.position, color: Self.wallColor, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                sfx(.sling)
            }
        case NatPhysicsCategory.bumper:
            guard let i = bumperNodes.firstIndex(where: { $0 === node }) else { break }
            guard gameTime - bumperLastHit[i] > 0.06 else { break }        // one kick per collision
            bumperLastHit[i] = gameTime
            let c = node.position, p = ballNode.position
            let len = max(hypot(p.x - c.x, p.y - c.y), 0.001)
            ballBody.velocity = CGVector(dx: (p.x - c.x) / len * NatTableLayout.bumperKick,
                                         dy: (p.y - c.y) / len * NatTableLayout.bumperKick)
            bumperNodes[i].fillColor = .white                              // back in update()
            bumperFlashUntil[i] = gameTime + 0.08
            pops += 1
            game.add(NatPoints.bumper)
            hitHaptic.impactOccurred(intensity: 0.5)
            sfx(.bumper)
        default:
            break
        }
    }
}

extension NatTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}
