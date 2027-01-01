// Pinball Lab Table 03 (Cthulhu Rising): the table scene. Milestone 1 = grey box: Grey Invasion's proven
// lower table (outer wall with both bulges, apron and centre drain, lane guides, outlane walls, slingshots
// with dead posts), the flippers, plunger and one-way launch gate, the three camera modes, 3 balls.
// Milestone 2: the lower table is a baked Blender render. Milestone 3: the grey-box top of the table (orbit,
// Candle lanes, pop bumpers, diverter, right ramp, Library and Lagoon holes, Sigil bank, upper flipper),
// mostly Grey Invasion's proven top. Built from TableScene.swift's code, trimmed.
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class CthTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    private let game: CthGameState
    private let settings: GameSettings
    private let cameraRig = CthCameraRig()
    private let sound = CthSoundPlayer()         // Table 03's own sounds (juice round 1)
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
    #if DEBUG
    /// Shot Lab robot (milestone 5, debug builds): measures shot timing windows with the real physics.
    private var shotLab: ShotLab?
    /// The lab's own clock: table time, at the pass's physics speed.
    private var shotLabTime: TimeInterval = 0
    /// This run keeps Cthulhu up and swaying (the Lagoon is then a moving target, not a hole).
    private var shotLabCthulhuUp = false
    /// Plan 2 round 16b: the Sigil bank dropped at every reset; the Ritual magnet armed (the Awakening).
    private var shotLabSigilsDown = false
    private var shotLabRitual = false
    /// Play Lab (shared, PlayLab.swift): the run, when its next game starts, and the robot's buttons.
    private var playLab: PlayLab?
    /// 2026-11-28 (Play Lab, playing with intent): what robotWanted() found lit, before its filler — PlayLabHost.playLabLit.
    var playLabLit: Set<String>? = nil
    private var playLabNextAt: TimeInterval?
    private var playLabStarting = false
    private var robotLeft = false
    private var robotRight = false
    private var rulesLab: RulesLab?
    private var rulesHold = false
    /// The slingshot test (milestone 5 round 2): throws the same balls at each sling design.
    private var slingLab: CthSlingLab?
    private var slingLabTime: TimeInterval = 0
    #endif
    private var lastStep: CGFloat = 0

    private var balls: [CthBall] = []
    private var servedBall: CthBall?
    private lazy var wallKeeper = TableWallKeeper(outerWall: CthTableLayout.outerWall, rightApron: CthTableLayout.rightApron,
                                                  laneFloorY: CthTableLayout.laneFloorY, drainY: CthTableLayout.drainEdgeY,
                                                  ballRadius: CthTableLayout.ballRadius, restitution: CthTableLayout.railRestitution)
    private var offTable: [ObjectIdentifier: TimeInterval] = [:]     // since when each ball has been off the table
    private var slingshots: [CthSlingshot] = []
    private var leftFlipper: CthFlipper!
    private var rightFlipper: CthFlipper!
    private var plunger: SKShapeNode!
    /// T3 M8 v3: the launch gate's flap (drawn; its physics is the per-ball one-way launchGate edge).
    private var launchGateFlap: SKNode?
    private var launchGateClosedAngle: CGFloat = 0
    private var isBuilt = false
    /// iPad pacing (2026-10-26): the SKRenderer host's view, the touch surface when `view` is nil (TableSKView).
    weak var hostView: UIView?
    /// Milestone 2: the lower table is a baked Blender render (cth_lower.png); false if it's missing.
    private var hasLowerArt = false
    /// Milestone 8: the upper table is baked too (cth_upper.png); then the top walls hide under it.
    private var hasUpperArt = false
    private let hitHaptic = Haptic(style: .medium)
    private let rampHaptic = Haptic(style: .medium)

    // Top of the table (milestone 3)
    private var upperFlipper: CthFlipper!
    /// Improve mode (2026-10-26): the flip-spot coach marks on the resting flippers (Settings.improveOn).
    private var coach: FlipCoach?
    /// Improve mode: the drain replay (the last 1.5 s of a lost ball's path, drawn for a few seconds).
    private var drainReplay: DrainReplay?
    /// The camera pulls back to the full table until then, so the whole replay is in view (Flying and Wide).
    private var replayCameraUntil: TimeInterval = 0
    /// Improve mode: this game's made shots by name (the shot meter on the pause card), counted while Improve is on.
    private var shotCounts: [String: Int] = [:]
    private var coachSixty = false
    private var coachRateStreak = 0
    private var ramps: [CthRamp] = []
    private var scoops: [CthScoop] = []
    private var libraryScoop: CthScoop?
    private var lagoonScoop: CthScoop?
    private var bumpers: [CthBumper] = []
    private var rollovers: [CthRollover] = []
    private var lanesResetAt: TimeInterval?
    private var orbitDiverter: SKShapeNode?
    /// T3 M8 v2: the one-way gate's flap (drawn; it swings open when a plunge goes through).
    private var topGateFlap: SKNode?
    private var topGateClosedAngle: CGFloat = 0
    private var dropTargets: [CthDropTarget] = []
    /// Balls lying still behind the Sigil targets, and since when (`freeSigilBank`).
    private var sigilBankRests: [ObjectIdentifier: TimeInterval] = [:]
    private var pendingDrops: [CthDropTarget] = []
    private var bankResetAt: TimeInterval?

    // The toys (milestone 4)
    private var spinner: CthSpinner?
    private var libraryWire: CthRamp?            // the up-kicker's wire (round 2)
    private var magnet: CthMagnet?               // round 3
    private var magnetBall: CthBall?
    private var magnetReleaseAt: TimeInterval = 0
    private var magnetArmAt: TimeInterval = 0
    private var cthulhu: CthCthulhu?             // round 4

    // Lights (milestone 6)
    private let lamps = CthLampController()
    /// General illumination (M6 v2): a black sprite on the camera that dips the whole table on a drain.
    private let dimmer = SKSpriteNode(color: .black, size: CGSize(width: 10, height: 10))
    /// iPad polish: the blurred table art behind everything (fills the sides in iPad landscape).
    private let backdrop = TableBackdrop(imageNamed: "cth_upper")
    /// The Ritual multiball (M7 v3): balls still to fire up out of the Library, when, and the ball save.
    private var multiballOn = false
    private var pendingReleases = 0
    private var nextReleaseAt: TimeInterval = 0
    private var multiballSaveUntil: TimeInterval = 0
    /// The acts (M7 v2: Research). The scene reports shots; the campaign returns events.
    private let campaign = CthCampaign()

    // Carried-over rules (milestone 7 round 1)
    private var launchedAt: TimeInterval?        // when the served ball left the plunger
    private var elderSignUsed = false            // the ball save is used up for this player ball
    private var kickbackLit = false              // lit by a full Sigil bank, one save
    private var outlaneSaveLit = false           // lit by finishing a tome (round 2), one save
    private var skillLane: Int?                  // the Candle lane with the skill-shot ring
    private var shotsThisBall = 0                // for the bonus
    private var spinsThisBall = 0
    private var bonusStart: TimeInterval?        // the bonus is counting; the next ball waits for it
    private var bonusBase = 0
    private var bonusMultiplier = 1
    private var lastSpinTickAt: TimeInterval = 0

    // Input
    private var activeTouches: [UITouch: Control] = [:]
    /// Round 8: the nudge and the tilt (shared rule in Nudge.swift); input from a flick of a flipper finger or the pad.
    private let nudge = Nudge()
    private var plungerStartY: CGFloat = 0
    private var plungerPull: CGFloat = 0
    // Game controller (LabGamepad): the flippers it holds, whether it's pulling the plunger and how far at most,
    // and whether A has been let go since the last Play / Resume (so that press doesn't also pull the plunger).
    private var padLeft = false
    private var padRight = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false
    private var padAArmed = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches never eat timers.
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var nextBallAt: TimeInterval?
    private var wasOnPlunger = false
    private var ballLaunched = false
    private var bannerClearAt: TimeInterval?

    /// The menu: physics stopped, whole-table camera, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            #if DEBUG
            if isAttractMode { shotLab = nil; stopSlingLab() }   // Menu stops the Shot Lab and the Sling Lab
            if isAttractMode { stopPlayLab(saving: true) }      // and the Play Lab (saving the games so far)
            #endif
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls(); sound.stopLoop() }
            if isAttractMode { lamps.play(.attract, at: gameTime) } else { lamps.stopShow() }
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() } else { padAArmed = false }
            sound.holdLoop(isGamePaused)                 // the Awakening drone pauses with the game
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    // Grey-box colour: sea-green walls on near-black.
    static let wallColor = SKColor(red: 0.30, green: 0.85, blue: 0.75, alpha: 1)

    init(game: CthGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: CthTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.03, green: 0.05, blue: 0.06, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: CthTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        dimmer.alpha = 0
        dimmer.zPosition = 40                      // over the table, under the debug tag
        cameraRig.node.addChild(dimmer)
        if let backdrop { cameraRig.node.addChild(backdrop) }
        buildTable()
        ArtDimming.install(in: self, z: -18.9)   // Settings: dim the table art
        addBuildTag()
        placeBallOnPlunger()
        refreshCamera()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        refreshCamera()
    }

    private var effectiveCameraMode: CameraMode {
        #if DEBUG
        if shotLab != nil || slingLab != nil { return .topDown }
        #endif
        if isAttractMode { return .topDown }
        if gameTime < replayCameraUntil { return .topDown }      // Improve: a drain replay is showing
        return multiballOn && settings.multiballFullTable ? .topDown : settings.cameraMode
    }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        dimmer.size = size
        backdrop?.fit(size)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        addFloor()
        addLowerArt()
        addUpperArt()
        addWall(points: CthTableLayout.outerWall,
                friction: CthTableLayout.railFriction, restitution: CthTableLayout.railRestitution)
        addWall(points: CthTableLayout.leftLaneGuide)
        addWall(points: CthTableLayout.leftOutlaneWall)
        addWall(points: CthTableLayout.rightOutlaneWall)
        addWall(points: CthTableLayout.rightApron)
        addWall(points: CthTableLayout.rightLaneGuide)

        buildSlings([CthTableLayout.leftSling, CthTableLayout.rightSling], artBaked: hasLowerArt)
        hitHaptic.prepare()

        leftFlipper = CthFlipper(side: .left, pivot: CthTableLayout.leftFlipperPivot)
        rightFlipper = CthFlipper(side: .right, pivot: CthTableLayout.rightFlipperPivot)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)
        upperFlipper = CthFlipper(side: .right, pivot: CthTableLayout.upperFlipperPivot,
                                  length: CthTableLayout.upperFlipperLength,
                                  pivotRadius: CthTableLayout.upperFlipperPivotRadius,
                                  tipRadius: CthTableLayout.upperFlipperTipRadius)
        upperFlipper.attach(to: self)
        buildCoach()
        // The ring just above the resting flipper tips (the heat maps' line); the exit read 25 pt above the outlane
        // walls' bottom ends, outside the lane guides = an outlane.
        let replay = DrainReplay(lossLineY: 190,
                                 exits: DrainReplay.Exits(lineY: CthTableLayout.outlaneWallBottom + 25,
                                                          leftOutlaneX: CthTableLayout.laneGuideX,
                                                          rightOutlaneX: CthTableLayout.mirrored(CGPoint(x: CthTableLayout.laneGuideX, y: 0)).x))
        replay.isHidden = true
        addChild(replay)
        drainReplay = replay
        addBlock(CthTableLayout.upperFlipperPocket, insteadOf: CthTableLayout.upperFlipperGuide)

        addPlunger()
        addGate()
        addTopOfTable()
        addLamps()
    }

    /// A dark playfield inside the outer wall, so the table reads against the background.
    private func addFloor() {
        let path = CGMutablePath()
        path.addLines(between: CthTableLayout.outerWall)
        path.closeSubpath()
        let floor = SKShapeNode(path: path)
        floor.fillColor = SKColor(red: 0.06, green: 0.10, blue: 0.11, alpha: 1)
        floor.strokeColor = .clear
        floor.zPosition = -20
        addChild(floor)
    }

    /// Milestone 2 (look development): the lower table rendered in Blender (tools/cth_render_lower.py):
    /// printed playfield, apron, cabinet, rails, wire lane guides, posts, slingshot rubbers and plastics,
    /// lit from the top left and seen at the 22° oblique angle, with the floor matching the physics exactly.
    /// It sits over the grey-box floor and wall lines (z -19), which still show on the unbuilt top half.
    private func addLowerArt() {
        guard UIImage(named: "cth_lower") != nil else { return }
        let rect = CthTableLayout.lowerArtRect
        let art = SKSpriteNode(imageNamed: "cth_lower")
        art.size = rect.size
        art.position = CGPoint(x: rect.midX, y: rect.midY)
        art.zPosition = -19
        addChild(art)
        hasLowerArt = true
    }

    private func addUpperArt() {
        guard UIImage(named: "cth_upper") != nil else { return }
        let rect = CthTableLayout.upperArtRect
        let art = SKSpriteNode(imageNamed: "cth_upper")
        art.size = rect.size
        art.position = CGPoint(x: rect.midX, y: rect.midY)
        art.zPosition = -19
        addChild(art)
        hasUpperArt = true
    }

    /// T3 M11 v6: a solid convex block, for a wall with a pocket behind it. `-override "Cth.blocks=0"` (labs) puts the thin wall
    /// back, to compare. Draws nothing: the walls are in the table art.
    private func addBlock(_ points: [CGPoint], insteadOf wall: [CGPoint]? = nil) {
        guard LabOverrides.on("Cth.blocks") else {
            if let wall { addWall(points: wall, z: 0) }
            return
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        let body = SKPhysicsBody(polygonFrom: path)
        body.isDynamic = false
        body.friction = CthTableLayout.wallFriction
        body.restitution = CthTableLayout.wallRestitution
        body.categoryBitMask = CthPhysicsCategory.wall
        body.collisionBitMask = CthPhysicsCategory.ball
        let node = SKNode()
        node.physicsBody = body
        addChild(node)
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = CthTableLayout.wallFriction,
                         restitution: CGFloat = CthTableLayout.wallRestitution,
                         z: CGFloat = -19.5, overArt: Bool = false) {
        let path = CGMutablePath()
        path.addLines(between: points)

        let node = SKShapeNode(path: path)
        node.strokeColor = Self.wallColor
        node.lineWidth = 3
        node.lineCap = .round
        node.lineJoin = .round
        // -19.5: under the baked table art, over the grey-box floor. M8: with the upper art baked, the top
        // walls (z 0 in the grey box) hide under it too.
        // overArt: a part that isn't in the baked art yet stays visible (z as given).
        node.zPosition = hasUpperArt && !overArt ? min(z, -19.5) : z
        if overArt {
            node.strokeColor = SKColor(red: 0.72, green: 0.74, blue: 0.78, alpha: 1)   // steel, until it's rendered
            node.lineWidth = 4
        }

        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = CthPhysicsCategory.wall
        body.collisionBitMask = CthPhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
    }

    private func addPlunger() {
        let size = CthTableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = CthTableLayout.plungerRestPosition
        // Milestone 2: the rendered plunger (chrome rod, black rubber tip). Its image spans x -14…14,
        // y -27…35 points around the plunger's centre (the extra height is the tip's lean).
        if UIImage(named: "cth_plunger") != nil {
            node.fillColor = .clear
            let sprite = SKSpriteNode(imageNamed: "cth_plunger")
            sprite.size = CGSize(width: 28, height: 62)
            sprite.position = CGPoint(x: 0, y: 4)
            node.addChild(sprite)
        }

        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = CthPhysicsCategory.wall
        body.collisionBitMask = CthPhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
        plunger = node
    }

    // MARK: - Lights (milestone 6)

    /// Lamp inserts: shot arrows, the three tomes, the five ritual candles, Cthulhu's three hits, and lamps
    /// over the inserts painted into the lower art (inlane and flipper arrows, kickback, save, Elder Sign).
    private func addLamps() {
        let seaGreen = SKColor(red: 0.30, green: 0.92, blue: 0.80, alpha: 1)
        let parchment = SKColor(red: 0.98, green: 0.80, blue: 0.40, alpha: 1)
        let flame = SKColor(red: 1.0, green: 0.55, blue: 0.20, alpha: 1)
        let eldritch = SKColor(red: 0.72, green: 0.42, blue: 1.0, alpha: 1)
        let brass = SKColor(red: 0.91, green: 0.76, blue: 0.35, alpha: 1)

        let upperPainted = hasUpperArt                 // M8: these inserts are painted into the art
        func add(_ lamp: CthLamp, _ name: String) {
            addChild(lamp)
            lamps.add(lamp, named: name)
        }
        for (name, spot) in CthTableLayout.shotArrows {
            add(CthLamp(.arrow(length: 24, width: 18), color: seaGreen, at: spot.0, angle: spot.1, painted: upperPainted), "arrow.\(name)")
        }
        for (i, p) in CthTableLayout.tomeLamps.enumerated() {
            add(CthLamp(.round(radius: CthTableLayout.tomeLampRadius), color: parchment, at: p, painted: upperPainted), "tome.\(i)")
        }
        for (i, p) in CthTableLayout.candleLamps.enumerated() {
            add(CthLamp(.round(radius: CthTableLayout.candleLampRadius), color: flame, at: p, painted: upperPainted), "candle.\(i)")
        }
        for (i, p) in CthTableLayout.cthulhuLamps.enumerated() {
            add(CthLamp(.round(radius: CthTableLayout.cthulhuLampRadius), color: eldritch, at: p, painted: upperPainted), "cthulhu.\(i)")
        }
        let tentacleGreen = SKColor(red: 0.40, green: 0.95, blue: 0.45, alpha: 1)
        for (i, p) in CthTableLayout.tentacleLamps.enumerated() {
            add(CthLamp(.round(radius: CthTableLayout.tentacleLampRadius), color: tentacleGreen, at: p, painted: upperPainted), "tentacle.\(i)")
        }

        // Over the painted inserts (left side; the right side mirrors). Only the light is drawn.
        let painted = hasLowerArt
        let inlane = CthTableLayout.inlaneArrowLeft, flipperArrow = CthTableLayout.flipperArrowLeft
        add(CthLamp(.arrow(length: 26, width: 16), color: brass, at: inlane, angle: .pi / 2, painted: painted),
            "inlane.left")
        add(CthLamp(.arrow(length: 26, width: 16), color: brass, at: CthTableLayout.mirrored(inlane),
                    angle: .pi / 2, painted: painted), "inlane.right")
        add(CthLamp(.arrow(length: 18, width: 11), color: brass, at: flipperArrow,
                    angle: -36 * .pi / 180, painted: painted), "flipperArrow.left")
        add(CthLamp(.arrow(length: 18, width: 11), color: brass, at: CthTableLayout.mirrored(flipperArrow),
                    angle: -.pi + 36 * .pi / 180, painted: painted), "flipperArrow.right")
        add(CthLamp(.round(radius: 9), color: SKColor(red: 1.0, green: 0.54, blue: 0.24, alpha: 1),
                    at: CthTableLayout.kickbackLamp, painted: painted), "kickback")
        add(CthLamp(.round(radius: 9), color: SKColor(red: 0.28, green: 0.88, blue: 0.78, alpha: 1),
                    at: CthTableLayout.mirrored(CthTableLayout.kickbackLamp), painted: painted), "outlaneSave")
        add(CthLamp(.star(outer: 20, inner: 8.5), color: SKColor(red: 0.49, green: 0.94, blue: 0.66, alpha: 1),
                    at: CthTableLayout.elderSign, painted: painted), "elderSign")
    }

    // MARK: - Rules (milestone 7 round 1: carried over from Grey Invasion)

    /// Every award goes through here: it's multiplied (CthGameState.add), and scoring anything before the
    /// skill-shot lane cancels the skill shot (the spinner doesn't: a plunge can spin it on the way up).
    private func award(_ points: Int, cancelsSkillShot: Bool = true) {
        if cancelsSkillShot, skillLane != nil, ballLaunched { setSkillLane(nil) }
        game.add(points)
    }

    /// Whether a ball that drains now is saved by the Elder Sign: once per player ball, while the ball
    /// waits on the plunger and for the first seconds after launch.
    /// 2026-12-04 (Play Lab, short balls on this table): **every ball starts with the kickback lit**, as on Monsoon and
    /// Grand Tour; a full Sigil bank still relights it once used. Measured, 10 games a skill: seconds per ball
    /// beginner 28 → 47, intermediate 60 → 82, advanced 88 → 122 (left-outlane drains down by about two thirds).
    /// `-override "Cth.kickbackStart=0"` is the old rule (earned only). A 20 s Elder Sign was tried too and did
    /// little; it stays at 10 (`-override "Cth.elderSign=20"` tries a value).
    private var elderSignSeconds: TimeInterval {
        TimeInterval(LabOverrides.cg("Cth.elderSign", CGFloat(CthTableLayout.elderSignSeconds)))
    }
    private var kickbackAtStart: Bool { LabOverrides.on("Cth.kickbackStart", true) }

    private var elderSignNow: Bool {
        guard !elderSignUsed else { return false }
        if let t = launchedAt { return gameTime - t <= elderSignSeconds }
        return true
    }

    /// Puts the skill-shot ring on one Candle lane (nil = none).
    private func setSkillLane(_ index: Int?) {
        skillLane = index
        for (i, lane) in rollovers.enumerated() {
            lane.isSkillTarget = (i == index)
        }
    }

    /// A lit kickback fires a ball draining down the left outlane straight back up it. One save, then a
    /// full Sigil bank must relight it.
    private func updateKickback() {
        guard kickbackLit, !nudge.tilted else { return }      // round 8b′: no kickback while tilted
        for ball in balls where ball.isOnFloor {
            guard let body = ball.physicsBody else { continue }
            let p = ball.position
            if p.x < CthTableLayout.kickbackMaxX, p.y < CthTableLayout.kickbackTriggerY, p.y > 0, body.velocity.dy < 0 {
                body.velocity = CGVector(dx: 0, dy: CthTableLayout.kickbackSpeed)
                kickbackLit = false
                rampHaptic.impactOccurred()
                CthEffects.burst(in: self, at: p, color: CthEffects.bone, count: 18, speed: 240, lifetime: 0.4)
                cameraRig.shake(strength: 3, duration: 0.25)
                sfx(.kickback)
                #if DEBUG
                playLab?.objective("kickback", now: gameTime)
                #endif
                showBanner("KICKBACK")
                return
            }
        }
    }

    private func startBonus(at now: TimeInterval) {
        bonusBase = shotsThisBall * CthTableLayout.bonusPerShot + spinsThisBall * CthTableLayout.bonusPerSpin
        if nudge.tilted { bonusBase = 0 }            // 2026-12-11 rules audit (CTH-NEG-02): a tilt forfeits the bonus
        bonusMultiplier = game.multiplier
        bonusStart = now
    }

    /// Counts the bonus up in the LED strip, shows the multiplier, adds it, then loses the ball.
    private func updateBonus(_ now: TimeInterval) {
        guard let start = bonusStart else { return }
        let t = now - start
        let counting = settings.bonusCountOn         // off in Settings: added straight away
        let countTime = counting ? CthTableLayout.bonusCountSeconds : 0
        let holdTime = counting ? CthTableLayout.bonusHoldSeconds : 0
        var text: String
        if t < countTime {
            let shown = Int(Double(bonusBase) * min(t / countTime, 1) / 10) * 10
            text = "BONUS \(shown.formatted())"
        } else {
            text = "BONUS \(bonusBase.formatted())"
            if bonusMultiplier > 1 {
                text += " × \(bonusMultiplier) = \((bonusBase * bonusMultiplier).formatted())"
            }
        }
        if counting, game.bonusText != text { game.bonusText = text }
        guard t >= countTime + holdTime else { return }

        game.add(bonusBase)                          // × the multiplier, which ballDrained then resets
        game.bonusText = nil
        bonusStart = nil
        shotsThisBall = 0
        spinsThisBall = 0
        game.ballDrained()
        if !game.isGameOver { nextBallAt = now + 0.5 }
    }

    // MARK: - The acts (milestone 7 round 2: Research)

    /// Turns campaign events into points, banners, lamp shows and sounds.
    private func handle(_ events: [CthCampaign.Event]) {
        #if DEBUG
        if shotLab != nil || slingLab != nil { return }   // the robots ignore the story
        #endif
        for event in events {
            switch event {
            case .clue(let n):
                #if DEBUG
                playLab?.objective("clue", now: gameTime)
                #endif
                showBanner("CLUE \(n) OF \(CthCampaign.cluesNeeded)")
                sfx(.clue)
            case .libraryLit:
                #if DEBUG
                playLab?.objective("libraryLit", now: gameTime)
                #endif
                showBanner("LIBRARY LIT")
                sfx(.libraryLit)
            case .tomeStarted(let i):
                #if DEBUG
                playLab?.objective("tome\(i + 1)", now: gameTime)
                #endif
                showBanner("TOME \(CthCampaign.roman[i]): \(CthCampaign.tomeNames[i])")
                lamps.play(.sweep, at: gameTime)
                cameraRig.shake(strength: 3, duration: 0.3)
                sfx(.tomeStarted)
            case .progress(let points, let banner):
                if points > 0 { award(points) }
                if let banner { showBanner(banner) }
                sfx(.page)
            case .tomeFinished(let i, let points):
                award(points)
                outlaneSaveLit = true                // a finished tome lights the outlane save
                let mystery = mysteryAward()
                #if DEBUG
                playLab?.objective("tome\(i + 1)Read", now: gameTime)
                #endif
                showBanner("\(CthCampaign.tomeShortNames[i]) READ · \(mystery)")
                lamps.play(.flash, at: gameTime)
                cameraRig.shake(strength: 6, duration: 0.4)
                rampHaptic.impactOccurred()
                sfx(.tomeFinished)
            case .tomeFailed:
                showBanner("THE PAGES CLOSE · LIBRARY TO GO ON")
                sfx(.failed)
            case .ritualLit:
                #if DEBUG
                playLab?.objective("ritualLit", now: gameTime)
                #endif
                showBanner("RITUAL LIT!")
                lamps.play(.sweep, at: gameTime)
                sfx(.ritualLit)
            case .ritualStarted:
                // The caught ball goes up the wire as usual; a second follows it out of the Library.
                multiballOn = true
                pendingReleases += 1
                nextReleaseAt = gameTime + CthTableLayout.ritualReleaseDelay
                multiballSaveUntil = gameTime + CthTableLayout.ritualBallSaveSeconds
                #if DEBUG
                playLab?.objective("ritual", now: gameTime)
                #endif
                showBanner("THE RITUAL BEGINS")
                lamps.play(.sweep, at: gameTime)
                cameraRig.shake(strength: 6, duration: 0.5)
                rampHaptic.impactOccurred()
                sfx(.ritualStarted)
            case .candleLit(let i, let points):
                award(points)
                #if DEBUG
                playLab?.objective("candle", now: gameTime)
                #endif
                showBanner("CANDLE \(min(campaign.candles.count, 5)) OF 5")
                if i < CthTableLayout.candleLamps.count {
                    CthEffects.burst(in: self, at: CthTableLayout.candleLamps[i], color: CthEffects.candle,
                                     count: 16, speed: 160, lifetime: 0.5)
                    CthEffects.embers(in: self, at: CthTableLayout.candleLamps[i], count: 16)
                }
                sfx(.candle)
            case .summoning(let points):
                award(points)
                #if DEBUG
                playLab?.objective("summoning", now: gameTime)
                #endif
                showBanner("THE SUMMONING! · \(points.formatted())")
                lamps.play(.flash, at: gameTime)
                cameraRig.shake(strength: 10, duration: 0.8)
                rampHaptic.impactOccurred()
                sfx(.summoning)
            case .ritualFaltered:
                showBanner("THE RITUAL FALTERS · RELIT")
                sfx(.failed)
            case .awakeningStarted:
                // Cthulhu rises; balls fire up out of the Library until three are in play.
                cthulhu?.regrowTentacles()
                cthulhu?.rise(at: gameTime)
                multiballOn = true
                let missing = CthTableLayout.awakeningBalls - balls.count - pendingReleases
                if missing > 0 {
                    if pendingReleases == 0 { nextReleaseAt = gameTime + CthTableLayout.ritualReleaseDelay }
                    pendingReleases += missing
                }
                multiballSaveUntil = gameTime + CthTableLayout.awakeningBallSaveSeconds
                magnetArmAt = gameTime + CthTableLayout.magnetFirstArm
                #if DEBUG
                playLab?.objective("awakening", now: gameTime)
                #endif
                showBanner("THE AWAKENING! CTHULHU RISES")
                lamps.play(.sweep, at: gameTime)
                cameraRig.shake(strength: 8, duration: 1.0)
                rampHaptic.impactOccurred()
                sfx(.awakening)
            case .tentacleHit(let i, let cut, let points):
                award(points)
                if cut {
                    cthulhu?.setTentacle(i, cut: true)
                    if let c = cthulhu {
                        CthEffects.splash(in: self, at: c.tentacleBase(i), radius: 22, rings: 2, drops: 16)
                        CthEffects.burst(in: self, at: c.tentacleBase(i), color: CthEffects.eldritch, count: 14, speed: 180, lifetime: 0.4)
                    }
                    #if DEBUG
                    playLab?.objective("tentacleCut", now: gameTime)
                    #endif
                    showBanner("TENTACLE CUT · \(campaign.tentaclesLeft) LEFT")
                    sfx(.tentacleCut)
                } else {
                    showBanner("TENTACLE HIT")
                    sfx(.tentacleHit)
                }
            case .eyeOpen:
                #if DEBUG
                playLab?.objective("eyeOpen", now: gameTime)
                #endif
                showBanner("THE EYE OPENS · STRIKE IT!")
                lamps.play(.sweep, at: gameTime)
                sfx(.eyeOpen)
            case .eyeStruck(let n, let points):
                award(points)
                #if DEBUG
                playLab?.objective("eyeStruck", now: gameTime)
                #endif
                showBanner("EYE STRUCK \(n) OF \(CthCampaign.eyeHitsNeeded)")
                if let c = cthulhu {
                    CthEffects.burst(in: self, at: CGPoint(x: c.position.x, y: c.position.y - 8), color: CthEffects.candle,
                                     count: 24, speed: 260, lifetime: 0.5)
                }
                lamps.play(.flash, at: gameTime)
                cameraRig.shake(strength: 8, duration: 0.4)
                rampHaptic.impactOccurred()
                sfx(.eyeStruck)
            case .banished(let points):
                award(points)
                cthulhu?.sink(at: gameTime)
                magnet?.setState(.off)
                #if DEBUG
                playLab?.objective("banished", now: gameTime)
                #endif
                showBanner("CTHULHU BANISHED! · CYCLE \(campaign.cycle)")
                if let c = cthulhu {
                    CthEffects.splash(in: self, at: c.position, radius: 70, rings: 5, drops: 50)
                    CthEffects.burst(in: self, at: c.position, color: CthEffects.bone, count: 40, speed: 320, lifetime: 0.8, size: 0.4)
                }
                lamps.play(.flash, at: gameTime)
                cameraRig.shake(strength: 12, duration: 1.0)
                rampHaptic.impactOccurred()
                sfx(.banished)
            case .cthulhuEscaped:
                cthulhu?.sink(at: gameTime)
                magnet?.setState(.off)
                showBanner("HE SINKS BACK · SUMMON HIM AT THE LIBRARY")
                sfx(.escaped)
            }
        }
    }

    /// Fires pending Ritual balls up out of the Library onto its wire (one at a time, 1 s apart, only while the
    /// hole is empty), and ends the multiball when one ball is left.
    private func updateMultiball(_ now: TimeInterval) {
        if pendingReleases > 0, now >= nextReleaseAt, let scoop = libraryScoop, !isHolding(scoop), let wire = libraryWire {
            let ball = CthBall(at: CthTableLayout.libraryCenter)
            addChild(ball)
            balls.append(ball)
            upKick(ball, onto: wire)
            pendingReleases -= 1
            nextReleaseAt = now + CthTableLayout.ritualReleaseDelay
        }
        if multiballOn, pendingReleases == 0, balls.count <= 1 {
            multiballOn = false
            handle(campaign.multiballEnded())
        }
    }

    /// A finished tome's mystery award: the kickback, +1 multiplier or 50,000 × cycle. Returns its name.
    private func mysteryAward() -> String {
        switch Int.random(in: 0..<3, using: &labRandom) {
        case 0 where !kickbackLit:
            kickbackLit = true
            return "KICKBACK LIT"
        case 1 where game.multiplier < CthGameState.maxMultiplier:
            game.raiseMultiplier()
            return "\(game.multiplier)X"
        default:
            let points = 50_000 * campaign.cycle
            award(points)
            return "\(points.formatted())"
        }
    }

    #if DEBUG
    /// Pause-card shortcuts (debug builds): skip ahead through the tomes, or light the Ritual.
    func debugSkipTome() { handle(campaign.debugSkip()) }
    func debugLightRitual() { handle(campaign.debugLightRitual()) }
    func debugAwaken() { handle(campaign.debugAwaken()) }
    #endif

    /// The lights dip for a moment (a lost ball): fade to half in 0.08 s, hold 0.35 s, back in 0.45 s.
    private func dimTable() {
        dimmer.removeAllActions()
        dimmer.run(.sequence([
            .fadeAlpha(to: LessFlashing.pick(0.5, 0.3), duration: LessFlashing.pick(0.08, 0.4)),
            .wait(forDuration: 0.35),
            .fadeAlpha(to: 0, duration: 0.45),
        ]))
    }

    /// Lamp states from the table's state, every frame. PLACEHOLDER until the rules milestone (7), which
    /// replaces it with the three acts: tomes = Library catches, candles = Candle-lane completions, Cthulhu
    /// lamps = hits while he's up. Lower-table lamps stay dark until kickback / ball save exist.
    private func updateLampStates() {
        // Tomes (M7 v2): read = on, open = fast blink, ready to open at the Library = blink.
        let running = campaign.runningTome
        for i in CthTableLayout.tomeLamps.indices {
            var state = CthLampState.off
            if i < campaign.tomesDone { state = .on }
            else if running == i { state = .fastBlink }
            else if i == campaign.tomesDone, campaign.phase == .libraryLit { state = .blink }
            lamps.set("tome.\(i)", state)
        }

        // Ritual candles (M7 v3): lit = on; during the Ritual the unlit ones blink.
        let ritualOn = campaign.phase == .ritual
        for (i, shot) in CthCampaign.ritualShots.enumerated() where i < CthTableLayout.candleLamps.count {
            lamps.set("candle.\(i)", campaign.candles.contains(shot) ? .on : (ritualOn ? .blink : .off))
        }

        // Carried-over rules (round 1)
        lamps.set("kickback", kickbackLit ? .on : .off)
        lamps.set("outlaneSave", outlaneSaveLit ? .on : .off)
        var elder = CthLampState.off
        if !elderSignUsed {
            if let t = launchedAt {
                let left = elderSignSeconds - (gameTime - t)
                if left > CthTableLayout.elderSignWarning { elder = .on } else if left > 0 { elder = .fastBlink }
            } else if servedBall != nil {
                elder = .on                                  // waiting on the plunger
            }
        }
        lamps.set("elderSign", elder)

        // The Awakening (M7 v4): eye lamps = eye hits (kept if he escapes), the next one blinks once the
        // tentacles are cut; tentacle lamps = 2 hits left on, 1 left blink, cut off.
        let awakening = campaign.phase == .awakening
        let eyeOpen = awakening && campaign.tentaclesLeft == 0
        for i in CthTableLayout.cthulhuLamps.indices {
            var state = CthLampState.off
            if i < campaign.eyeHits { state = .on } else if eyeOpen, i == campaign.eyeHits { state = .fastBlink }
            lamps.set("cthulhu.\(i)", state)
        }
        for (i, left) in campaign.tentacles.enumerated() where i < CthTableLayout.tentacleLamps.count {
            lamps.set("tentacle.\(i)", !awakening || left == 0 ? .off : (left >= CthCampaign.tentacleHits ? .on : .blink))
        }
        lamps.set("arrow.lagoon", eyeOpen ? .fastBlink : (awakening ? .blink : .off))

        // Sigil arrow: blinks while the kickback is out (a full bank relights it).
        lamps.set("arrow.sigil", kickbackLit ? .off : .blink)
        lamps.set("arrow.rightRamp", .off)
        lamps.set("arrow.orbit", .off)
        lamps.set("arrow.library", campaign.phase == .libraryLit || campaign.phase == .ritualLit ? .blink : .off)

        // During a tome only its goals blink (the ambient Sigil blink goes quiet).
        if let tome = running {
            lamps.set("arrow.sigil", .off)
            switch tome {
            case 0:                                   // pages: the spinner (orbit) and the ramp
                lamps.set("arrow.orbit", .blink)
                lamps.set("arrow.rightRamp", .blink)
            case 1:                                   // glyphs: the lit shots
                for shot in campaign.litShots { lamps.set("arrow.\(shot.rawValue)", .blink) }
            default:                                  // seals: the Sigil bank, then the ramp
                lamps.set(campaign.sealsBroken ? "arrow.rightRamp" : "arrow.sigil", .fastBlink)
            }
        }
        // During the Awakening's tentacles the ramp and orbit also cut (Cthulhu himself is the Lagoon arrow).
        if awakening {
            for shot in CthShot.allCases where shot != .lagoon { lamps.set("arrow.\(shot.rawValue)", .off) }
            if !eyeOpen {
                lamps.set("arrow.rightRamp", .blink)
                lamps.set("arrow.orbit", .blink)
            }
        }
        // During the Ritual only the unlit candles' shots blink.
        if ritualOn {
            for shot in CthShot.allCases { lamps.set("arrow.\(shot.rawValue)", .off) }
            for shot in CthCampaign.ritualShots where !campaign.candles.contains(shot) {
                lamps.set("arrow.\(shot.rawValue)", .blink)
            }
        }
    }

    // MARK: - Top of the table (milestone 3)

    /// Orbit (rails, funnel, diverter), Candle lanes, pop bumpers, the right ramp, the Library and Lagoon
    /// holes, the Sigil bank, and markers for the spinner and the ritual circle (they work in milestone 4).
    /// Grey box: these walls draw over the lower-table art (z 0).
    private func addTopOfTable() {
        addWall(points: CthTableLayout.orbitInnerWall,
                friction: CthTableLayout.railFriction, restitution: CthTableLayout.railRestitution, z: 0)

        for x in CthTableLayout.lanePostXs {
            addWall(points: [CGPoint(x: x, y: CthTableLayout.lanePostBottom),
                             CGPoint(x: x, y: CthTableLayout.lanePostTop)], z: 0)
        }
        for x in CthTableLayout.laneCenterXs {
            let lane = CthRollover(laneCenterX: x, painted: hasUpperArt)
            addChild(lane)
            rollovers.append(lane)
        }

        for center in CthTableLayout.bumperCenters {
            let bumper = CthBumper(at: center)
            addChild(bumper)
            bumpers.append(bumper)
        }

        // T3 M8 v2: the top-right lane (a curved wall inside the arch) and its one-way gate. The gate's physics is
        // the per-ball diverter edge (solid only for a ball moving right, round the orbit); the flap is drawn.
        addWall(points: CthTableLayout.topLaneWall, friction: CthTableLayout.railFriction,
                restitution: CthTableLayout.railRestitution, z: 0)          // M8 v4: baked into the art
        let a = CthTableLayout.topGateHinge, b = CthTableLayout.topGateEnd
        let dpath = CGMutablePath()
        dpath.addLines(between: [a, b])
        let diverter = SKShapeNode(path: dpath)
        diverter.strokeColor = .clear
        let dbody = SKPhysicsBody(edgeFrom: a, to: b)
        dbody.friction = CthTableLayout.railFriction
        dbody.restitution = CthTableLayout.railRestitution
        dbody.categoryBitMask = CthPhysicsCategory.diverter
        dbody.collisionBitMask = CthPhysicsCategory.ball
        diverter.physicsBody = dbody
        addChild(diverter)
        orbitDiverter = diverter
        // The flap: a brass blade hanging from a hinge pin on the arch, swinging left (clockwise) only.
        let (flap, closed) = makeGateFlap(hinge: a, end: b, art: "cth_gate_top", box: CthTableLayout.topGateArtBox)
        topGateFlap = flap
        topGateClosedAngle = closed

        // Art round 3 (T3 M8 v9): the rendered right ramp and Library wire, one sprite over the floor balls (z 10)
        // and under the ramp balls (z 30). With it, the ramps below build only their physics.
        var rampsBaked = false
        if let art = CthTableLayout.artSprite("cth_ramps", box: CthTableLayout.rampArtRect) {
            art.position = .zero
            art.zPosition = 20
            addChild(art)
            rampsBaked = true
        }

        // The right ramp
        let (rpath, apex) = CthTableLayout.rightRampPath()
        let ramp = CthRamp(path: rpath, apexDistance: apex,
                           mouthHalfWidth: CthTableLayout.rampMouthHalfWidth,
                           halfWidth: CthTableLayout.rampHalfWidth,
                           flareLength: CthTableLayout.rampFlareLength,
                           postLength: CthTableLayout.rampPostLength,
                           lowLength: CthTableLayout.rampLowLength, artBaked: rampsBaked)
        addChild(ramp)
        ramps.append(ramp)

        // The up-kicker's brass wire from the Library to the left inlane (milestone 4 round 2)
        let (wpath, wapex) = CthTableLayout.libraryWirePath()
        let wire = CthRamp(path: wpath, apexDistance: wapex,
                           mouthHalfWidth: CthTableLayout.rampHalfWidth,
                           halfWidth: CthTableLayout.rampHalfWidth,
                           flareLength: CthTableLayout.rampFlareLength,
                           postLength: 0, wireOnly: true,
                           endHeight: CthTableLayout.wireEndHeight, artBaked: rampsBaked)
        addChild(wire)
        ramps.append(wire)
        libraryWire = wire

        // The Library and the Lagoon
        let library = CthScoop(at: CthTableLayout.libraryCenter, ejectVelocity: CthTableLayout.libraryEject,
                               points: CthPoints.library, artBaked: hasUpperArt)
        let lagoon = CthScoop(at: CthTableLayout.lagoonCenter, ejectVelocity: CthTableLayout.lagoonEject,
                              points: CthPoints.lagoon, captureRadius: CthTableLayout.lagoonCaptureRadius,
                              artBaked: hasUpperArt)
        scoops = [library, lagoon]
        scoops.forEach { addChild($0) }
        libraryScoop = library
        lagoonScoop = lagoon

        // The Sigil bank: four drop targets, a wall behind them and a sloped cap on top
        for y in CthTableLayout.dropTargetYs {
            let target = CthDropTarget(at: CGPoint(x: CthTableLayout.dropTargetX, y: y))
            addChild(target)
            dropTargets.append(target)
        }
        addWall(points: CthTableLayout.sigilBankBackWall, z: 0)
        addBlock(CthTableLayout.sigilBankTop, insteadOf: CthTableLayout.sigilBankCap)

        // The spinner across the orbit lane (milestone 4 round 1)
        let spin = CthSpinner(from: CthTableLayout.spinnerLine.a, to: CthTableLayout.spinnerLine.b)
        addChild(spin)
        spinner = spin
        // Marker only, until a later round of milestone 4: the ritual circle + magnet.
        let ritual = SKShapeNode(circleOfRadius: CthTableLayout.ritualRadius)
        ritual.position = CthTableLayout.ritualCenter
        ritual.strokeColor = SKColor(red: 0.85, green: 0.71, blue: 0.35, alpha: 0.45)
        ritual.fillColor = .clear
        ritual.lineWidth = 1.5
        ritual.zPosition = -18
        if !hasUpperArt { addChild(ritual) }       // M8: the ritual circle is painted
        // Cthulhu, asleep under the Lagoon (milestone 4 round 4)
        let cth = CthCthulhu(at: CthTableLayout.lagoonCenter)
        addChild(cth)
        cthulhu = cth

        // The magnet under the ritual circle (milestone 4 round 3)
        let mag = CthMagnet(at: CthTableLayout.ritualCenter, radius: CthTableLayout.magnetPullRadius)
        addChild(mag)
        magnet = mag
        rampHaptic.prepare()
    }

    /// The magnet (milestone 4 round 3): pulls a passing floor ball toward the centre, grabs a slow one,
    /// holds it with a shiver, then flings it upward. Re-arms itself after a cooldown until the rules milestone.
    private func updateMagnet(_ dt: CGFloat, now: TimeInterval) {
        guard let magnet else { return }
        let c = CthTableLayout.ritualCenter
        if let held = magnetBall {
            guard let body = held.physicsBody, balls.contains(where: { $0 === held }) else {
                magnetBall = nil
                magnet.setState(.off)
                magnetArmAt = now + CthTableLayout.magnetCooldown
                return
            }
            body.velocity = .zero
            if now >= magnetReleaseAt {
                held.position = c
                body.affectedByGravity = true
                let angle = CGFloat.random(in: 40...140, using: &labRandom) * .pi / 180
                body.velocity = CGVector(dx: cos(angle) * CthTableLayout.magnetFlingSpeed,
                                         dy: sin(angle) * CthTableLayout.magnetFlingSpeed)
                magnetBall = nil
                magnet.setState(.off)
                magnetArmAt = now + CthTableLayout.magnetCooldown
                CthEffects.burst(in: self, at: c, color: CthEffects.eldritch, count: 22, speed: 260, lifetime: 0.5)
                cameraRig.shake(strength: 4, duration: 0.25)
                rampHaptic.impactOccurred()
                sfx(.magnetFling)
            } else {
                held.position = CGPoint(x: c.x + .random(in: -1.2...1.2, using: &labRandom), y: c.y + .random(in: -1.2...1.2, using: &labRandom))  // shiver
            }
            return
        }
        // The magnet works only while Cthulhu is awake in the Awakening ("his dream pulls at you").
        var dreaming = campaign.phase == .awakening
        #if DEBUG
        if shotLabRitual, shotLab != nil { dreaming = true }       // round 16b: the `ritual` Shot Lab scenario
        #endif
        if magnet.state == .off {
            if dreaming, now >= magnetArmAt { magnet.setState(.armed) }
            return
        }
        if !dreaming {
            magnet.setState(.off)
            return
        }
        for ball in balls where ball.isOnFloor && ball.heldIn == nil {
            guard let body = ball.physicsBody else { continue }
            let dx = c.x - ball.position.x, dy = c.y - ball.position.y
            let d = hypot(dx, dy)
            guard d < CthTableLayout.magnetPullRadius, d > 0.5 else { continue }
            let v = body.velocity
            if d < CthTableLayout.magnetGrabRadius, hypot(v.dx, v.dy) < CthTableLayout.magnetGrabMaxSpeed {
                magnetBall = ball
                magnetReleaseAt = now + CthTableLayout.magnetHold
                body.affectedByGravity = false
                body.velocity = .zero
                ball.position = c
                magnet.setState(.holding)
                #if DEBUG
                shotLab?.event("magnet", at: shotLabTime)          // round 16b: a trial the magnet intercepts
                #endif
                award(CthPoints.magnet)
                showBanner("THE DREAMER STIRS")
                hitHaptic.impactOccurred()
                sfx(.magnetGrab)
                return
            }
            let a = CthTableLayout.magnetPull * (1 - d / CthTableLayout.magnetPullRadius) * dt
            body.velocity = CGVector(dx: v.dx + dx / d * a, dy: v.dy + dy / d * a)
        }
    }

    /// The one-way gates, per ball: the top gate (the diverter edge) is solid for a floor ball moving right (coming
    /// round the orbit); the launch gate for a floor ball above it moving down (T3 M8 v3).
    private func updateDiverter() {
        let low = CthTableLayout.gateLow, high = CthTableLayout.gateHigh
        let gx = high.x - low.x, gy = high.y - low.y
        for ball in balls {
            let v = ball.physicsBody?.velocity ?? .zero
            ball.setDiverterSolid(ball.isOnFloor && v.dx > 0)
            let p = ball.position
            let above = gx * (p.y - low.y) - gy * (p.x - low.x) > 0          // left of low → high = above the gate
            ball.setLaunchGateSolid(ball.isOnFloor && above && v.dy < 0)
        }
    }

    /// A drawn gate flap (T3 M8 v2/v3): a brass blade from `hinge` to `end` with a hinge pin. Returns the node and
    /// its closed angle (the blade points down its local −y).
    private func makeGateFlap(hinge: CGPoint, end: CGPoint, art: String, box: CGRect) -> (SKNode, CGFloat) {
        let flap = SKNode()
        flap.position = hinge
        flap.zPosition = 2
        let closed = atan2(end.y - hinge.y, end.x - hinge.x) + .pi / 2
        // Art round 5a: the rendered gate (brass blade + chrome hinge barrel), drawn at its closed angle with the
        // lean; it's counter-rotated inside the flap so it only turns by the swing.
        if let sprite = CthTableLayout.artSprite(art, box: box) {
            sprite.zRotation = -closed
            flap.addChild(sprite)
            flap.zRotation = closed
            addChild(flap)
            return (flap, closed)
        }
        let length = hypot(end.x - hinge.x, end.y - hinge.y)
        let blade = SKShapeNode(rect: CGRect(x: -2.5, y: -length, width: 5, height: length), cornerRadius: 2)
        blade.fillColor = SKColor(red: 0.86, green: 0.66, blue: 0.30, alpha: 1)
        blade.strokeColor = SKColor(red: 0.35, green: 0.25, blue: 0.08, alpha: 1)
        blade.lineWidth = 1
        flap.addChild(blade)
        let pin = SKShapeNode(circleOfRadius: 4)
        pin.fillColor = SKColor(red: 0.85, green: 0.86, blue: 0.89, alpha: 1)
        pin.strokeColor = SKColor(red: 0.25, green: 0.26, blue: 0.30, alpha: 1)
        pin.lineWidth = 1
        flap.addChild(pin)
        flap.zRotation = closed
        addChild(flap)
        return (flap, closed)
    }

    /// A ball went through a one-way gate: the flap swings open by `by` radians (clockwise for both gates) and
    /// falls back with a little wobble.
    private func swing(_ flap: SKNode?, closedAngle: CGFloat, by angle: CGFloat) {
        guard let flap else { return }
        sfx(.gate)
        flap.removeAction(forKey: "swing")
        let open = SKAction.rotate(toAngle: closedAngle + angle, duration: 0.07, shortestUnitArc: true)
        let back = SKAction.rotate(toAngle: closedAngle, duration: 0.55, shortestUnitArc: true)
        back.timingMode = .easeIn
        let wobble = SKAction.sequence([.rotate(toAngle: closedAngle + angle * 0.07, duration: 0.08, shortestUnitArc: true),
                                        .rotate(toAngle: closedAngle, duration: 0.1, shortestUnitArc: true)])
        flap.run(.sequence([open, back, wobble]), withKey: "swing")
    }

    /// Ramp switches and orbit switches, checked against how the ball moved this frame (after physics).
    private func updateRampLayer(_ ball: CthBall) {
        let p = ball.position
        let p0 = ball.previousPosition
        ball.previousPosition = p

        if ball.layer == .floor {
            if let ramp = ramps.first(where: { $0.acceptsFloorEntry && $0.entrySwitch.crossing(from: p0, to: p) == .forward }) {
                ball.activeRamp = ramp
                ball.setLayer(.rampUp)
            } else {
                if CthTableLayout.spinnerSwitch.crossing(from: p0, to: p) != .none, let body = ball.physicsBody {
                    let v = body.velocity
                    spinner?.kick(ballSpeed: hypot(v.dx, v.dy))
                    labEvent("spinner")
                    body.velocity = CGVector(dx: v.dx * CthSpinner.ballSpeedKept, dy: v.dy * CthSpinner.ballSpeedKept)
                }
                if CthTableLayout.topGateSwitch.crossing(from: p0, to: p) == .forward {
                    swing(topGateFlap, closedAngle: topGateClosedAngle, by: -1.75)        // a plunge through the top gate
                }
                if CthTableLayout.launchGateSwitch.crossing(from: p0, to: p) == .forward {
                    swing(launchGateFlap, closedAngle: launchGateClosedAngle, by: -1.4)   // a plunge up the shooter lane
                }
                if CthTableLayout.rightOutlaneSwitch.crossing(from: p0, to: p) == .forward {
                    ball.inRightOutlane = true       // on its way down the right outlane (outlane save)
                }
                switch CthTableLayout.orbitArmSwitch.crossing(from: p0, to: p) {
                case .forward: ball.orbitArmed = true
                case .backward: ball.orbitArmed = false
                case .none: break
                }
                if ball.orbitArmed, CthTableLayout.orbitMadeSwitch.crossing(from: p0, to: p) == .forward {
                    ball.orbitArmed = false
                    award(CthPoints.orbit)
                    shotsThisBall += 1
                    labEvent("orbit")
                    rampHaptic.impactOccurred(intensity: 0.7)
                    sfx(.orbit)
                    showBanner("ORBIT")
                    handle(campaign.shotMade(.orbit))
                }
            }
            return
        }
        guard let ramp = ball.activeRamp else { ball.setLayer(.floor); return }

        switch ball.layer {
        case .floor:
            break
        case .rampUp:
            if ramp.entrySwitch.crossing(from: p0, to: p) == .backward {
                ball.setLayer(.floor)
            } else if ramp.madeSwitch.crossing(from: p0, to: p) == .forward {
                ball.setLayer(.rampDown)
                if ramp === libraryWire { break }       // the up-kicker scored at the Library
                award(CthPoints.rampShot)
                shotsThisBall += 1
                labEvent("rightRamp")
                rampHaptic.impactOccurred()
                CthEffects.burst(in: self, at: p, color: CthEffects.eldritch, count: 14, speed: 200, lifetime: 0.4)
                sfx(.ramp)
                showBanner("RAMP")
                handle(campaign.shotMade(.rightRamp))
            }
        case .rampDown:
            if ramp.exitSwitch.crossing(from: p0, to: p) == .forward {
                ball.setLayer(.floor)
            } else if ramp.madeSwitch.crossing(from: p0, to: p) == .backward {
                ball.setLayer(.rampUp)
            }
        }

        // Safety net: a ramp ball that came over the rail and past the outer wall goes back inside, on the floor. One that is
        // nowhere near the channel goes to the floor where it is, as before.
        if ball.layer != .floor, LabOverrides.on("Cth.walls"),
           let spot = ramp.leftChannel(p, ballRadius: CthTableLayout.ballRadius), dropOffRamp(ball, from: spot) {
        } else if ball.layer != .floor,
           ramp.distanceToCenterline(p) > ramp.maxHalfWidth + CthTableLayout.ballRadius + 12 {
            ball.setLayer(.floor)
        }
    }

    /// Catches a floor ball that rolls into an empty hole, holds it, then kicks it out.
    private func updateScoops(_ now: TimeInterval) {
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if let scoop = ball.heldIn {
                ball.position = scoop.position
                body.velocity = .zero
                body.angularVelocity = 0
                if now >= ball.releaseAt {
                    ball.heldIn = nil
                    ball.scoopIgnoreUntil = now + CthTableLayout.scoopRecapture
                    body.affectedByGravity = true
                    if scoop === libraryScoop, let wire = libraryWire {
                        upKick(ball, onto: wire)
                    } else {
                        body.velocity = scoop.ejectVelocity
                        sfx(.scoopOut)
                    }
                }
                continue
            }
            guard ball.isOnFloor, now >= ball.scoopIgnoreUntil else { continue }
            let v = body.velocity
            let from = CGPoint(x: ball.position.x - v.dx * lastStep, y: ball.position.y - v.dy * lastStep)
            guard let scoop = scoops.first(where: { candidate in
                candidate.catches(from: from, to: ball.position) && !isHolding(candidate)
                    && !(candidate === lagoonScoop && (cthulhu?.isUp ?? false))
            }) else { continue }
            ball.heldIn = scoop
            ball.releaseAt = now + (scoop === libraryScoop ? CthTableLayout.upKickerHold : CthTableLayout.scoopHold)
            body.affectedByGravity = false
            body.velocity = .zero
            award(scoop.points)
            shotsThisBall += 1
            labEvent(scoop === lagoonScoop ? "lagoon" : "library")
            if scoop === lagoonScoop { CthEffects.splash(in: self, at: scoop.position, radius: 24, rings: 2, drops: 14) }
            CthEffects.burst(in: self, at: scoop.position, color: scoop === lagoonScoop ? CthEffects.sea : CthEffects.brass,
                          count: 20, speed: 180, lifetime: 0.5)
            sfx(.scoopIn)
            showBanner(scoop === lagoonScoop ? "LAGOON" : "LIBRARY")
            handle(scoop === lagoonScoop ? campaign.shotMade(.lagoon) : campaign.libraryCaught())
            scoop.flash()
            rampHaptic.impactOccurred(intensity: 0.8)
        }
    }

    /// The up-kicker (milestone 4 round 2): fires a ball held in the Library straight up onto its wire, which
    /// carries it over the top and down into the left inlane.
    private func upKick(_ ball: CthBall, onto wire: CthRamp) {
        guard let body = ball.physicsBody else { return }
        let (p, h) = wire.path.sample(at: CthTableLayout.upKickerStart)
        ball.setLayer(.rampUp)
        ball.activeRamp = wire
        ball.position = p
        ball.previousPosition = p
        body.velocity = CGVector(dx: cos(h) * CthTableLayout.upKickerSpeed, dy: sin(h) * CthTableLayout.upKickerSpeed)
        CthEffects.burst(in: self, at: CthTableLayout.libraryCenter, color: CthEffects.brass, count: 18, speed: 220, lifetime: 0.4)
        cameraRig.shake(strength: 3, duration: 0.2)
        rampHaptic.impactOccurred()
        sfx(.upKick)
    }

    /// Moves Cthulhu (sway) before physics. The rules raise and sink him (the Awakening, M7 v4).
    private func updateCthulhu(_ dt: CGFloat, now: TimeInterval) {
        cthulhu?.step(dt: dt, now: now)
    }

    private func isHolding(_ scoop: CthScoop) -> Bool {
        balls.contains(where: { $0.heldIn === scoop })
    }

    /// Drops targets hit this frame; when the whole bank is down, score it and raise it after a moment.
    private func updateDropTargets(_ now: TimeInterval) {
        if !pendingDrops.isEmpty {
            pendingDrops.forEach { $0.drop() }
            pendingDrops.removeAll()
            if bankResetAt == nil, dropTargets.allSatisfy({ $0.isDown }) {
                award(CthPoints.sigilBank)
                shotsThisBall += 1
                kickbackLit = true                   // a full Sigil bank lights the kickback
                handle(campaign.sigilBankCompleted())
                #if DEBUG
                playLab?.objective("sigilsBroken", now: gameTime)
                #endif
                showBanner("SIGILS BROKEN")
                lamps.play(.flash, at: now)
                rampHaptic.impactOccurred()
                cameraRig.shake(strength: 5, duration: 0.35)
                sfx(.sigilBank)
                bankResetAt = now + CthTableLayout.dropTargetResetDelay
            }
        }
        if let due = bankResetAt, now >= due {
            bankResetAt = nil
            dropTargets.forEach { $0.raise() }
        }
    }

    /// Candle lanes: light each one; all three lit blink, clear, and score a banner.
    private func rollOver(_ lane: CthRollover, at now: TimeInterval) {
        // Skill shot: the first lane after launch decides it, hit or miss.
        if let skill = skillLane, ballLaunched {
            let hit = rollovers.indices.contains(skill) && rollovers[skill] === lane
            setSkillLane(nil)
            if hit {
                game.add(CthPoints.skillShot)
                #if DEBUG
                playLab?.objective("skillShot", now: gameTime)
                #endif
                rampHaptic.impactOccurred()
                CthEffects.burst(in: self, at: lane.position, color: CthEffects.candle, count: 30, speed: 260, lifetime: 0.7)
                sfx(.skillShot)
                cameraRig.shake(strength: 4, duration: 0.3)
                showBanner("SKILL SHOT")
            }
        }
        guard lanesResetAt == nil else { return }
        if lane.isLit {
            award(CthPoints.laneRepeat)
            return
        }
        lane.isLit = true
        award(CthPoints.laneLit)
        CthEffects.embers(in: self, at: CGPoint(x: lane.position.x, y: CthTableLayout.candleFlameY), count: 8)
        sfx(.candleLane)
        if rollovers.allSatisfy({ $0.isLit }) {
            rampHaptic.impactOccurred()
            lanesResetAt = now + 0.6
            #if DEBUG
            playLab?.objective("candlesLit", now: gameTime)
            #endif
            // All three Candle lanes: the multiplier goes up (max 5x). (The ritual candles are lit by
            // shots during the Ritual, round 3, not by these lanes.)
            if game.raiseMultiplier() {
                showBanner("\(game.multiplier)X")
                sfx(.lanesComplete)
            } else {
                showBanner("CANDLES LIT")
            }
            handle(campaign.lanesCompleted())
        }
    }

    private func updateLanes(_ now: TimeInterval) {
        guard let due = lanesResetAt else { return }
        let blinkOn = Int((due - now) * LessFlashing.blink(10)) % 2 == 0
        rollovers.forEach { $0.isLit = blinkOn }
        if now >= due {
            lanesResetAt = nil
            rollovers.forEach { $0.isLit = false }
        }
    }

    /// Lane change: each new flipper press shifts the lit lanes that way.
    private func rotateLanes(by step: Int) {
        guard lanesResetAt == nil, !rollovers.isEmpty else { return }
        let lit = rollovers.map { $0.isLit }
        let n = lit.count
        for (i, lane) in rollovers.enumerated() {
            lane.isLit = lit[((i - step) % n + n) % n]
        }
    }

    /// Scores each spin with a soft tick (at most 20 ticks a second) and shows the total when it stops.
    private func updateSpinner(_ dt: CGFloat, now: TimeInterval) {
        guard let spinner, spinner.isSpinning else { return }
        let spins = spinner.update(dt: dt)
        if spins > 0 {
            award(campaign.spinnerPoints * spins, cancelsSkillShot: false)   // a plunge can spin it on the way to the lanes
            handle(campaign.spins(spins))
            spinsThisBall += spins
            if now - lastSpinTickAt >= 0.05 {
                lastSpinTickAt = now
                sound.play(.spinner, volume: Float(settings.soundVolume) * 0.6)
            }
        }
        if !spinner.isSpinning, spinner.spinsThisRun > 0 {
            showBanner("SPINNER × \(spinner.spinsThisRun)")
        }
    }

    /// One-way gate across the top of the launch lane (T3 M8 v3, Aaron: make it "a one way spinny gate too to match"):
    /// a flap hanging from the outer wall. A plunge going up swings it open; a ball coming back down onto it (a
    /// plunge that couldn't make it round the top lane) is stopped and rolls off its low end into play. Physics: an
    /// edge solid per ball only while that ball is above it and moving down (updateDiverter); the flap is drawn.
    private func addGate() {
        let low = CthTableLayout.gateLow, high = CthTableLayout.gateHigh
        let node = SKNode()
        let body = SKPhysicsBody(edgeFrom: low, to: high)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = CthPhysicsCategory.launchGate
        body.collisionBitMask = CthPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        let (flap, closed) = makeGateFlap(hinge: high, end: low, art: "cth_gate_launch", box: CthTableLayout.launchGateArtBox)
        launchGateFlap = flap
        launchGateClosedAngle = closed
    }


    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
        let label = SKLabelNode(text: "T3 M11 v7")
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
        let layer: String
        switch focusBall?.layer ?? .floor {
        case .floor: layer = "floor"
        case .rampUp: layer = "ramp up"
        case .rampDown: layer = "wire"
        }
        var text = "\(fps)T3 M11 v7 \(effectiveCameraMode.tag) · \(layer) · \(speed)"
        #if DEBUG
        if let lab = playLab { text += "\n" + lab.progressText }
        #endif
        if buildTag.text != text {
            buildTag.text = text
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    // MARK: - Balls

    /// The ball the camera follows: the lowest one in play.
    private var focusBall: CthBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    /// Builds (or rebuilds) the two slingshots, left then right. The Sling Lab rebuilds them per design.
    private func buildSlings(_ slings: [(top: CGPoint, corner: CGPoint, tip: CGPoint)], artBaked: Bool,
                             kickFrom: CGFloat = CthTableLayout.slingKickFrom,
                             kickTo: CGFloat = CthTableLayout.slingKickTo) {
        slingshots.forEach { $0.removeFromParent() }
        slingshots.removeAll()
        for s in slings {
            let sling = CthSlingshot(top: s.top, corner: s.corner, tip: s.tip, artBaked: artBaked,
                                     kickFrom: kickFrom, kickTo: kickTo)
            addChild(sling)
            slingshots.append(sling)
        }
    }

    private func placeBallOnPlunger() {
        ballLaunched = false
        wasOnPlunger = false
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // round 8: a tilt ends here
        let r = CthTableLayout.ballRadius
        let ball = CthBall(at: CGPoint(x: CthTableLayout.laneCenterX, y: CthTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
        servedBall = ball
        launchedAt = nil
        setSkillLane(rollovers.isEmpty ? nil : Int.random(in: 0..<rollovers.count, using: &labRandom))
    }

    private func removeBall(_ ball: CthBall) {
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
        if servedBall === ball { servedBall = nil }
    }

    private func removeAllBalls() {
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
        servedBall = nil
    }

    private func isOnPlunger(_ ball: CthBall) -> Bool {
        ball.position.x > CthTableLayout.laneWallX
            && ball.position.y < CthTableLayout.plungerRestTop + CthTableLayout.ballRadius * 3
    }

    private var plungerBall: CthBall? {
        balls.first(where: { isOnPlunger($0) })
    }

    private var isBallOnPlunger: Bool { plungerBall != nil }

    /// Improve mode: this game's drains by way out, for the pause card (nil while Improve is off).
    var drainTally: [(label: String, count: Int)]? { settings.improveOn ? drainReplay?.tallyColumns : nil }

    /// Improve mode: this game's made shots, one cell per shot in the colour key (nil while Improve is off).
    var shotMeter: [(label: String, count: Int, color: SKColor)]? {
        guard settings.improveOn else { return nil }
        return ShotMeter.cells(CthCoachBands.key, counts: shotCounts)
    }

    func newGame() {
        fpsLow = 0
        drainReplay?.resetTally()
        shotCounts = [:]
        #if DEBUG
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil                              // a new game (or Menu) stops the Shot Lab
        stopSlingLab()
        if !playLabStarting { stopPlayLab(saving: true) }   // and the Play Lab, unless it's starting its next game
        #endif
        isAttractMode = false
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        sound.stopLoop()                           // no Awakening drone carried into a new game
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        plunger.position = CthTableLayout.plungerRestPosition
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        pendingDrops.removeAll()
        bankResetAt = nil
        dropTargets.forEach { $0.raise() }
        magnetBall = nil
        magnet?.setState(.off)
        magnetArmAt = 0
        cthulhu?.reset()
        cthulhu?.regrowTentacles()
        campaign.reset()
        multiballOn = false
        pendingReleases = 0
        multiballSaveUntil = 0
        launchedAt = nil
        elderSignUsed = false
        kickbackLit = kickbackAtStart
        outlaneSaveLit = false
        shotsThisBall = 0
        spinsThisBall = 0
        bonusStart = nil
        game.reset()
        placeBallOnPlunger()
        refreshCamera()
    }

    private func showBanner(_ text: String) {
        #if DEBUG
        rulesLab?.log(text)
        playLab?.banner(text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + CthTableLayout.bannerSeconds
    }

    private func sfx(_ s: CthSound) {
        #if DEBUG
        if shotLab != nil || slingLab != nil || (playLab != nil && playLab?.isWatching != true) { return }   // the robots play silently (round 20: not when watched)
        #endif
        sound.play(s, volume: Float(settings.soundVolume))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        for touch in touches {
            let p = touch.location(in: view)   // screen points: the camera moves the table
            if isBallOnPlunger,
               !activeTouches.values.contains(.plunger),
               isInPlungerZone(p, of: view) {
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
        return p.x > b.width * CthTableLayout.plungerZoneMinX && p.y > b.height * CthTableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), CthTableLayout.plungerMaxPull)
                plunger.position.y = CthTableLayout.plungerRestPosition.y - plungerPull
            case .left, .right:
                // Round 8: a quick flick of a flipper finger nudges the table.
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
        #if DEBUG
        if shotLab != nil || slingLab != nil { return }   // a lab robot has the flippers
        #endif
        var left = activeTouches.values.contains(.left) || padLeft
        var right = activeTouches.values.contains(.right) || padRight
        #if DEBUG
        left = left || robotLeft
        right = right || robotRight
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }      // round 8: tilted — dead flippers until the next ball
        if left && !leftFlipper.isPressed { rotateLanes(by: -1); sfx(.flipper) }
        if right && !rightFlipper.isPressed { rotateLanes(by: 1); sfx(.flipper) }
        if left && !leftFlipper.isPressed { coachFlip(0) }
        if right && !rightFlipper.isPressed { coachFlip(1); coachFlip(2) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
        upperFlipper?.isPressed = right
    }

    // MARK: Improve mode (2026-10-26)

    /// The flip-spot coach: the three flippers at rest with Cthulhu's Shot Lab bands (CthCoachBands).
    private func buildCoach() {
        let rest = CthTableLayout.flipperRestAngle
        let lower = { (pivot: CGPoint, pointsLeft: Bool, b120: [FlipCoach.Band], b60: [FlipCoach.Band]) in
            FlipCoach.Flipper(pivot: pivot, pointsLeft: pointsLeft, restAngle: rest,
                              length: CthTableLayout.flipperLength, pivotRadius: CthTableLayout.flipperPivotRadius,
                              tipRadius: CthTableLayout.flipperTipRadius, bands120: b120, bands60: b60)
        }
        let upper = FlipCoach.Flipper(pivot: CthTableLayout.upperFlipperPivot, pointsLeft: true, restAngle: rest,
                                      length: CthTableLayout.upperFlipperLength,
                                      pivotRadius: CthTableLayout.upperFlipperPivotRadius,
                                      tipRadius: CthTableLayout.upperFlipperTipRadius,
                                      bands120: CthCoachBands.upper120, bands60: CthCoachBands.upper60)
        let c = FlipCoach(flippers: [lower(CthTableLayout.leftFlipperPivot, false, CthCoachBands.left120, CthCoachBands.left60),
                                     lower(CthTableLayout.rightFlipperPivot, true, CthCoachBands.right120, CthCoachBands.right60),
                                     upper],
                          ballRadius: CthTableLayout.ballRadius)
        c.isHidden = true
        addChild(c)
        coach = c
    }

    /// Shown while Improve is on in a real game (not on the menu, not for the lab robots).
    private func updateCoachVisibility() {
        guard let coach else { return }
        var show = settings.improveOn && !isAttractMode
        #if DEBUG
        if playLab != nil || shotLab != nil || slingLab != nil { show = false }
        #endif
        coach.isHidden = !show
        drainReplay?.isHidden = !show
    }

    /// 60 Hz or 120 Hz bands: switches only after 30 frames in a row on the other side of 1/90 s, so one
    /// hitch (or the clamped first frame after a pause) doesn't redraw every band and wipe a flash.
    private func coachRateIsSixty(_ dt: CGFloat) -> Bool {
        if (dt > 1.0 / 90) == coachSixty { coachRateStreak = 0; return coachSixty }
        coachRateStreak += 1
        if coachRateStreak >= 30 { coachSixty.toggle(); coachRateStreak = 0 }
        return coachSixty
    }

    /// The shots whose arrows are lit right now (the coach draws those bands bright, with labels).
    private func litShots() -> Set<String> {
        Set(CthShot.allCases.filter { shot in
            switch lamps.state(of: "arrow." + shot.rawValue) {
            case .on?, .blink?, .fastBlink?: return true
            default: return false
            }
        }.map { $0.rawValue })
    }

    /// A flipper went up: the coach flashes the band the ball was in (0 left, 1 right, 2 upper).
    private func coachFlip(_ index: Int) {
        guard let coach, !coach.isHidden else { return }
        coach.flipped(flipper: index, balls: balls.filter { $0.isOnFloor && $0.heldIn == nil }.map { $0.position })
    }

    /// Round 8: a nudge, from a flick of a flipper finger or the pad. Every free floor ball gets the kick; the rule in
    /// Nudge decides the warning and the tilt (the flippers are dead until the next ball is served).
    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { $0.isOnFloor && $0.heldIn == nil && !isOnPlunger($0) }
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
            updateFlippers()                                 // the flippers drop
        }
    }

    /// 2026-11-17 (Aaron, on Table 06): a pause keeps the flipper fingers still down — lifting one while paused
    /// still ends its touch — so a ball cradled through pause → resume isn't lost. The plunger and pad let go.
    private func releaseNonTouchControls() {
        for (touch, kind) in activeTouches where kind == .plunger { activeTouches.removeValue(forKey: touch) }
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        padPullByA = false
        plungerPull = 0
        plunger?.position = CthTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        padPullByA = false
        plungerPull = 0
        plunger?.position = CthTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releasePlunger() {
        let maxPull = CthTableLayout.plungerMaxPull
        let power = plungerPull < 4 ? CthTableLayout.tapLaunchPower : plungerPull / maxPull
        if let body = plungerBall?.physicsBody {
            let speed = CthTableLayout.minLaunchSpeed
                + power * (CthTableLayout.maxLaunchSpeed - CthTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
        }
        plunger.run(.move(to: CthTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    /// Game controller, every frame of play: shoulders/triggers flip, A held or the right stick pulled down works the
    /// plunger (released = launch, with the furthest pull reached). Touches keep working alongside.
    private func updateGamepad() {
        let pad = LabGamepad.shared.state
        if !pad.aDown { padAArmed = true }
        if let direction = pad.nudge { applyNudge(direction) }    // round 8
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
            plungerPull = pull * CthTableLayout.plungerMaxPull
            plunger.position.y = CthTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            // A quick press of A (under 4 pt of pull) is a medium launch; a stick barely nudged does nothing.
            let peak = padPeakPull * CthTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = CthTableLayout.plungerRestPosition
                }
            }
        }
    }

    // MARK: - Game loop

    override func update(_ realTime: TimeInterval) {
        var step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        #if DEBUG
        if let lab = playLab { step *= Double(lab.physicsSpeed) }   // the Play Lab's pass: 120 Hz or 60 Hz steps
        #endif
        lastRealTime = realTime
        gameTime += step
        let now = gameTime
        updateCoachVisibility()
        #if DEBUG
        if shotLab != nil {                     // Shot Lab: the robot's frame instead of a game frame
            updateShotLab(CGFloat(step))
            return
        }
        if slingLab != nil {
            updateSlingLab(CGFloat(step))
            return
        }
        #endif
        if isAttractMode {
            lamps.update(time: now)                // the attract chase runs on the menu
            return
        }

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        if let coach, !coach.isHidden { coach.update(lit: litShots(), sixty: coachRateIsSixty(dt)) }
        if let drainReplay, !drainReplay.isHidden {
            drainReplay.record(balls.map { (id: ObjectIdentifier($0), position: $0.position) }, now: now)
        }
        #if DEBUG
        updatePlayLab(now)
        rulesLab?.update(now: now)
        #endif
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        upperFlipper.step(dt: dt)
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateLanes(now)
        updateDiverter()
        updateScoops(now)
        updateDropTargets(now)
        updateSpinner(dt, now: now)
        updateMagnet(dt, now: now)
        updateCthulhu(dt, now: now)
        // Juice round 2: the Awakening drone plays under the whole fight and fades out when it ends.
        sound.setLoop(target: campaign.phase == .awakening ? Float(settings.soundVolume) * CthTableLayout.awakeningDroneGain : 0)
        sound.stepLoop(dt: Float(dt))
        updateLampStates()
        lamps.update(time: now)

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

        // Launch = the frame the served ball leaves the plunger area.
        var onPlunger = false
        if let served = servedBall { onPlunger = isOnPlunger(served) }
        if wasOnPlunger && !onPlunger && servedBall != nil {
            ballLaunched = true
            launchedAt = now
            sfx(.launch)
        }
        updateKickback()
        updateBonus(now)
        let ballInPlay = ballLaunched && bonusStart == nil && !balls.isEmpty
        handle(campaign.tick(TimeInterval(dt), active: ballInPlay))
        let status = campaign.statusText
        if game.status != status { game.status = status }
        if let t = launchedAt, skillLane != nil, now - t > CthTableLayout.skillShotWindow {
            setSkillLane(nil)
        }
        wasOnPlunger = onPlunger

        // Drain: remove every ball off the bottom; a ball is lost only when none are left.
        rescueOffTable(now)
        let drained = balls.filter { $0.position.y < -CthTableLayout.ballRadius * 3 }
        if !drained.isEmpty {
            let rightOutlane = drained.contains { $0.inRightOutlane }
            if let drainReplay, !drainReplay.isHidden {
                drained.forEach { drainReplay.drained(ObjectIdentifier($0), at: $0.position) }
            }
            drained.forEach { removeBall($0) }
            if !nudge.tilted, multiballOn, now < multiballSaveUntil {   // round 8b′: a tilt ends the saves
                // Ritual ball save: each drained ball is fired back up out of the Library.
                if pendingReleases == 0 { nextReleaseAt = now + 0.5 }
                pendingReleases += drained.count
                showBanner("BALL SAVED"); sfx(.ballSave)
            }
            if balls.isEmpty, pendingReleases == 0 {
                // Improve: the last ball is gone, so pull back to the full table for its replay (never while
                // other balls are still in play or a ball save is firing one back).
                if let drainReplay, !drainReplay.isHidden { replayCameraUntil = now + 3.0 }
                setSkillLane(nil)
                if !nudge.tilted, !elderSignNow, outlaneSaveLit, rightOutlane {
                    // Outlane save: used up; the ball comes back, nothing lost.
                    outlaneSaveLit = false
                    game.ballSaved()
                    showBanner("OUTLANE SAVE"); sfx(.ballSave)
                    rampHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else if elderSignNow, !nudge.tilted {
                    // The Elder Sign protects this ball once.
                    elderSignUsed = true
                    game.ballSaved()
                    showBanner("ELDER SIGN · BALL SAVED"); sfx(.ballSave)
                    rampHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else {
                    elderSignUsed = false            // the next ball gets its own save
                    if kickbackAtStart { kickbackLit = true }
                    outlaneSaveLit = false           // the outlane save lasts for the ball it was earned on
                    dimTable()
                    cameraRig.shake(strength: 4, duration: 0.3)
                    sfx(.drain)
                    startBonus(at: now)              // the ball is lost once the bonus has counted
                }
            }
        }

        updateMultiball(now)

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            placeBallOnPlunger()
        }

        #if DEBUG
        checkPlayLabGame(now)
        #endif

        let waiting = isBallOnPlunger
        if game.ballOnPlunger != waiting {
            game.ballOnPlunger = waiting
        }
    }

    /// 2026-11-02: hot inlane feeds — a ball rolling down an inlane is held to InlaneGovernor.maxSpeed (800 pt/s) so a
    /// held-up flipper can trap it (wire returns used to reach the flipper at ~1,050). Runs in play and in the labs.
    private func governInlanes() {
        for ball in balls where ball.isOnFloor && ball.heldIn == nil {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: CthTableLayout.leftLaneGuide, mirrorSum: CthTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    /// T3 M11 v6: a ball lying still behind the Sigil targets for a second goes back in front of them, rolling away.
    private func freeSigilBank() {
        guard LabOverrides.on("Cth.bankPush") else { return }
        var resting: [ObjectIdentifier: TimeInterval] = [:]
        for ball in balls {
            guard ball.isOnFloor, ball.heldIn == nil, let body = ball.physicsBody, hypot(body.velocity.dx, body.velocity.dy) < 20,
                  CthTableLayout.sigilBankInside.contains(ball.position) else { continue }
            let since = sigilBankRests[ObjectIdentifier(ball)] ?? gameTime
            if gameTime - since < CthTableLayout.sigilBankRestSeconds {
                resting[ObjectIdentifier(ball)] = since
                continue
            }
            #if DEBUG
            print("CTH Sigil bank: ball freed from (\(Int(ball.position.x)), \(Int(ball.position.y))) at \(String(format: "%.1f", gameTime))")
            #endif
            ball.position.x = CthTableLayout.sigilBankFrontX
            body.velocity = CGVector(dx: -CthTableLayout.sigilBankPush, dy: 0)
        }
        sigilBankRests = resting
    }

    // MARK: - Keeping the ball on the table (T3 M11 v7)

    /// A fast ball that stepped through a wall goes back in front of it and bounces. Before updateRampLayer, which
    /// overwrites `previousPosition`. `-override "Cth.walls=0"` turns this, the ramps' new check and the rescue off (labs).
    private func keepOnTable(_ ball: CthBall) {
        guard ball.isOnFloor, ball.heldIn == nil, let body = ball.physicsBody, LabOverrides.on("Cth.walls"),
              let kept = wallKeeper.kept(from: ball.previousPosition, to: ball.position, velocity: body.velocity) else { return }
        #if DEBUG
        print("LAB: CTH walls: kept a ball at (\(Int(kept.position.x)), \(Int(kept.position.y))) at \(String(format: "%.1f", gameTime))")
        #endif
        ball.position = kept.position
        body.velocity = kept.velocity
    }

    /// Puts a ball that left its ramp past the outer wall back inside, on the floor. False if no wall is in between: a ball
    /// that rolls by the mouth counts as on the ramp for a moment too, and is left alone.
    private func dropOffRamp(_ ball: CthBall, from spot: CGPoint) -> Bool {
        guard let body = ball.physicsBody,
              let kept = wallKeeper.kept(from: spot, to: ball.position, velocity: body.velocity) else { return false }
        #if DEBUG
        print("LAB: CTH walls: off the ramp at (\(Int(ball.position.x)), \(Int(ball.position.y))) at \(String(format: "%.1f", gameTime))")
        #endif
        ball.setLayer(.floor)
        ball.position = kept.position
        ball.previousPosition = kept.position
        body.velocity = kept.velocity
        return true
    }

    /// The last resort: a ball off the table for half a second (or that fell past the drain out there) isn't lost. It comes
    /// back on the plunger, or out of the hole during multiball. A tilted ball drains as usual.
    private func rescueOffTable(_ now: TimeInterval) {
        guard !nudge.tilted, LabOverrides.on("Cth.walls") else { offTable.removeAll(); return }
        var out: [ObjectIdentifier: TimeInterval] = [:]
        for ball in balls where ball.heldIn == nil {
            let id = ObjectIdentifier(ball), p = ball.position
            guard wallKeeper.isOutside(p) || (offTable[id] != nil && p.y < CthTableLayout.drainEdgeY) else { continue }
            let since = offTable[id] ?? now
            guard now - since >= 0.5 || p.y < -CthTableLayout.ballRadius * 3 || !p.y.isFinite else {
                out[id] = since
                continue
            }
            #if DEBUG
            if let lab = playLab {
                lab.incident(PlayIncident(kind: "offTable", x: p.x.isFinite ? Double(p.x).rounded() : -1,
                                          y: p.y.isFinite ? Double(p.y).rounded() : -1, upper: !ball.isOnFloor,
                                          time: lab.elapsed(now: now).rounded()))
            }
            #endif
            removeBall(ball)
            if multiballOn {
                if pendingReleases == 0 { nextReleaseAt = now + 0.5 }
                pendingReleases += 1
            } else {
                game.ballSaved()
                nextBallAt = now + 0.5
            }
            showBanner("BALL RETURNED"); sfx(.ballSave)
        }
        offTable = out
    }

    override func didSimulatePhysics() {
        freeSigilBank()
        for ball in balls {
            keepOnTable(ball)
            updateRampLayer(ball)
            guard let body = ball.physicsBody else { continue }
            // T3 M11 v2: the flip assist (as on Lamplight, Monsoon and Grey Invasion), so a flip gives a floor ball its
            // full speed at 60 Hz too.
            if ball.isOnFloor, ball.heldIn == nil {
                let r = CthTableLayout.ballRadius
                leftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                rightFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                upperFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
            }
            let v = body.velocity
            let speed = hypot(v.dx, v.dy)
            let maxSpeed = ball.layer == .rampDown ? CthTableLayout.rampReturnMaxSpeed : CthTableLayout.maxBallSpeed
            if speed > maxSpeed {
                let scale = maxSpeed / speed
                body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
            }
            ball.rampHeight = ball.layer == .floor ? 0 : (ball.activeRamp?.height(at: ball.position) ?? 0)
            ball.updateLook()
        }
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        dimmer.size = size
        placeBuildTag()
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        if a.categoryBitMask == CthPhysicsCategory.ball {
            ballBody = a; other = b
        } else if b.categoryBitMask == CthPhysicsCategory.ball {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? CthBall, ballNode.isOnFloor,
              let node = other.node else { return }

        switch other.categoryBitMask {
        case CthPhysicsCategory.bumper:
            if let bumper = node as? CthBumper,
               bumper.hit(ball: ballBody, ballPosition: ballNode.position, at: gameTime) {
                award(CthPoints.bumper)
                labEvent("bumper")
                hitHaptic.impactOccurred()
                let mid = CGPoint(x: (ballNode.position.x + bumper.position.x) / 2,
                                  y: (ballNode.position.y + bumper.position.y) / 2)
                CthEffects.burst(in: self, at: mid, color: CthEffects.eldritch, count: 12, speed: 200, lifetime: 0.3)
                cameraRig.shake(strength: 2, duration: 0.15)
                sfx(.bumper)
            }

        case CthPhysicsCategory.rollover:
            if let lane = node as? CthRollover {
                rollOver(lane, at: gameTime)
                labEvent("lane")
            }

        case CthPhysicsCategory.target:
            if let target = node as? CthDropTarget, target.registerHit() {
                award(CthPoints.sigilTarget)
                labEvent("sigil")
                handle(campaign.shotMade(.sigil))
                CthEffects.burst(in: self, at: target.position, color: CthEffects.bone, count: 16, speed: 220, lifetime: 0.4)
                cameraRig.shake(strength: 2.5, duration: 0.2)
                sfx(.sigilTarget)
                pendingDrops.append(target)
                hitHaptic.impactOccurred(intensity: 0.7)
            }

        case CthPhysicsCategory.toy:
            if let toy = node as? CthCthulhu, toy.hit(at: gameTime) {
                labEvent("cthulhu")
                hitHaptic.impactOccurred()
                CthEffects.burst(in: self, at: ballNode.position, color: CthEffects.eldritch, count: 20, speed: 240, lifetime: 0.45)
                cameraRig.shake(strength: 5, duration: 0.3)
                sfx(.cthulhuHit)
                handle(campaign.cthulhuHit())          // a tentacle, or the eye (the robots ignore it)
            }

        case CthPhysicsCategory.slingshot:
            // The kicking face is a child of the slingshot node.
            if let sling = node.parent as? CthSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                award(CthPoints.slingshot)
                labEvent("sling")
                #if DEBUG
                if let lab = slingLab, let i = slingshots.firstIndex(where: { $0 === sling }) {
                    lab.kick(sling: i, ballAt: ballNode.position, now: slingLabTime)
                }
                #endif
                hitHaptic.impactOccurred(intensity: 0.6)
                CthEffects.burst(in: self, at: ballNode.position, color: CthEffects.bone, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                sfx(.sling)
            }
        default:
            break
        }
    }
}

// MARK: - Shot Lab (milestone 5, debug builds)

extension CthTableScene {
    /// A shot event for the Shot Lab; does nothing in normal play.
    fileprivate func labEvent(_ name: String) {
        // Improve mode's shot meter: counted in a real game with Improve on (the drain replay shows exactly then).
        if drainReplay?.isHidden == false { shotCounts[name, default: 0] += 1 }
        #if DEBUG
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)
        rulesLab?.log("event:" + name)
        #endif
    }

    #if DEBUG
    /// Starts the robot: it takes over the flippers and sweeps flip timings from a cradled ball on the left,
    /// right and upper flippers, at 120 Hz and 60 Hz physics steps. `cthulhuUp` keeps Cthulhu awake and
    /// swaying for the whole run (the Lagoon is then a moving target). Menu or a new game stops it.
    func debugStartShotLab(cthulhuUp: Bool, sigilsDown: Bool = false, ritual: Bool = false) {
        isAttractMode = false
        shotLabTime = 0
        shotLabCthulhuUp = cthulhuUp || ritual                  // the Ritual magnet works only with Cthulhu up
        shotLabSigilsDown = sigilsDown
        shotLabRitual = ritual
        shotLab = ShotLab(host: self)
        refreshCamera()
    }

    /// The robot's frame: only what the physics and shot detection need (no serving, drains or magnet).
    fileprivate func updateShotLab(_ realDt: CGFloat) {
        guard let lab = shotLab else { return }
        let speed = CGFloat(lab.physicsSpeed)
        physicsWorld.speed = speed
        let dt = realDt * speed
        shotLabTime += TimeInterval(dt)
        let now = shotLabTime
        lastStep = dt
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        upperFlipper.step(dt: dt)
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateDiverter()
        updateScoops(now)
        updateDropTargets(now)
        updateLanes(now)
        _ = spinner?.update(dt: dt)
        cthulhu?.step(dt: dt, now: now)
        if shotLabRitual { updateMagnet(dt, now: now) }          // round 16b
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabResetTable()
            game.banner = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()          // round 15b: launched by tools/shotlab_run.sh → quit
        }
    }
    #endif
}

#if DEBUG
// MARK: - Sling Lab (milestone 5 round 2)

extension CthTableScene: CthSlingLabHost {
    /// Starts the slingshot test: the same 160 balls thrown at each sling design (~30 min in the Simulator).
    func debugStartSlingLab() {
        isAttractMode = false
        shotLab = nil
        slingLabTime = 0
        slingLab = CthSlingLab(host: self)
        refreshCamera()
    }

    /// Stops the Sling Lab (if running) and puts the table's own slings back.
    fileprivate func stopSlingLab() {
        guard slingLab != nil else { return }
        slingLab = nil
        physicsWorld.speed = isAttractMode ? 0 : 1
        buildSlings([CthTableLayout.leftSling, CthTableLayout.rightSling], artBaked: hasLowerArt)
    }

    fileprivate func updateSlingLab(_ realDt: CGFloat) {
        guard let lab = slingLab else { return }
        let speed = CGFloat(CthSlingLab.physicsSpeed)
        physicsWorld.speed = speed
        let dt = realDt * speed
        slingLabTime += TimeInterval(dt)
        let now = slingLabTime
        lastStep = dt
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        upperFlipper.step(dt: dt)
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateDiverter()
        updateScoops(now)
        updateDropTargets(now)
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save()
            let count = lab.trials.count
            stopSlingLab()
            slingLabResetTable()
            game.banner = "SLING LAB DONE · \(count) TRIALS · \(saved)"
        }
    }

    func slingLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        pendingDrops.removeAll()
        bankResetAt = nil
        dropTargets.forEach { $0.raise() }
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        magnetBall = nil
        magnet?.setState(.off)
        cthulhu?.reset()
        leftFlipper.isPressed = false
        rightFlipper.isPressed = false
        upperFlipper.isPressed = false
    }

    /// The design's slings, drawn in grey-box plastic over the art so you can see which one is running.
    func slingLabSetSlings(_ variant: CthSlingLab.Variant) {
        buildSlings([variant.leftSling, variant.rightSling], artBaked: false,
                    kickFrom: CGFloat(variant.kickFrom), kickTo: CGFloat(variant.kickTo))
    }

    func slingLabLaunch(at point: CGPoint, velocity: CGVector) {
        let ball = CthBall(at: point)
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = velocity
    }

    var slingLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }
}

extension CthTableScene: ShotLabHost {
    var shotLabTableName: String {
        if shotLabRitual { return "Cthulhu Rising (ritual)" }
        if shotLabSigilsDown { return "Cthulhu Rising (sigils down)" }
        return shotLabCthulhuUp ? "Cthulhu Rising (Cthulhu up)" : "Cthulhu Rising"
    }

    var shotLabMajorEvents: Set<String> {
        let base: Set<String> = ["rightRamp", "orbit", "library", "lagoon", "sigil", "lane", "cthulhu"]
        return shotLabRitual ? base.union(["magnet"]) : base
    }

    /// Cthulhu's sway phase at the flip (0–1), when he's up.
    var shotLabContext: Double? { cthulhu?.swayPhase(at: shotLabTime) }

    /// Left, right and upper flippers. The cradle is just above each flipper held up (30° above
    /// horizontal): 40 pt out from the pivot on the main flippers (as in Grey Invasion), 32 on the 64-long
    /// upper flipper; the ball rolls back into the crook and settles.
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = CthTableLayout.flipperTravel - CthTableLayout.flipperRestAngle      // 30° above horizontal
        let along: CGFloat = 40, above: CGFloat = 14
        let l = CthTableLayout.leftFlipperPivot
        let left = CGPoint(x: l.x + along * cos(up) - above * sin(up), y: l.y + along * sin(up) + above * cos(up))
        let right = CGPoint(x: CthTableLayout.mirrorSum - left.x, y: left.y)
        // The upper flipper points left: raised, its arm heads up-left at 150°; "above" is 90° clockwise of that.
        let u = CthTableLayout.upperFlipperPivot
        let arm = CGFloat.pi - up
        let ua: CGFloat = 32, uh: CGFloat = 17
        let upper = CGPoint(x: u.x + ua * cos(arm) + uh * sin(arm), y: u.y + ua * sin(arm) - uh * cos(arm))
        // Round 15: the inlane and drop starts for the lower pair (the inlane is 54–88, its mirror 480–514).
        let ix = CthTableLayout.laneGuideX + 17, iy = CthTableLayout.laneGuideTop + 10
        let r = CthTableLayout.rightFlipperPivot
        return [ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                    starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "right", pivot: r, cradle: right,
                                    starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: CthTableLayout.mirrorSum - ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "upper", pivot: u, cradle: upper)]
    }

    /// Each flipper on its own (in play the upper one shares the right button; the robot aims one at a time).
    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        switch index {
        case 0: leftFlipper.isPressed = pressed
        case 1: rightFlipper.isPressed = pressed
        default: upperFlipper.isPressed = pressed
        }
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = CthBall(at: point)
        addChild(ball)
        balls.append(ball)
    }

    /// Round 15: a moving start (the inlane and drop starts).
    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    func shotLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        pendingDrops.removeAll()
        bankResetAt = nil
        dropTargets.forEach { $0.raise() }
        if shotLabSigilsDown { dropTargets.forEach { $0.drop() } }      // round 16b
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        magnetBall = nil
        magnet?.setState(.off)
        if shotLabRitual {                                              // round 16b: armed for every trial
            magnetArmAt = 0
            magnet?.setState(.armed)
        }
        if shotLabCthulhuUp {
            if cthulhu?.isAwake != true { cthulhu?.forceAwake(at: shotLabTime) }
        } else {
            cthulhu?.reset()
        }
    }

    /// T3 M5 v2: where shots cross just below the Lagoon's catch, and lower down, to place it by measurement.
    var shotLabProbes: [ShotLab.Probe] {
        let y = CthTableLayout.lagoonCenter.y - CthTableLayout.lagoonCaptureRadius - 2
        return [ShotLab.Probe(name: "lagoon", y: y), ShotLab.Probe(name: "lagoonLow", y: 960)]
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }
}
#endif

extension CthTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated {
            handleContact(contact)
        }
    }
}

// MARK: - Play Lab host (debug builds)

#if DEBUG
extension CthTableScene: PlayLabHost {
    var playLabTableName: String { "Cthulhu Rising" }
    var playLabBallRadius: CGFloat { CthTableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }

    /// The three acts as the How to Play tells them, plus the saves and the side goals.
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "clue", text: "Find a clue (ramp, orbit, Lagoon, all three Candle lanes, or the Sigil bank)"),
         PlayObjective(name: "libraryLit", text: "Two clues light the Library"),
         PlayObjective(name: "tome1", text: "Open Tome I · Necronomicon at the lit Library"),
         PlayObjective(name: "tome1Read", text: "Read Tome I (40 pages in 50 s: spinner spins, ramps ×10)"),
         PlayObjective(name: "tome2", text: "Open Tome II · Pnakotic Manuscripts"),
         PlayObjective(name: "tome2Read", text: "Read Tome II (two lit shots within 30 s)"),
         PlayObjective(name: "tome3", text: "Open Tome III · Sea Captain's Log"),
         PlayObjective(name: "tome3Read", text: "Read Tome III (clear the Sigil bank, then the ramp)"),
         PlayObjective(name: "ritualLit", text: "All three tomes read: the Library lights the Ritual"),
         PlayObjective(name: "ritual", text: "Start the Ritual (2-ball multiball)"),
         PlayObjective(name: "candle", text: "Light a Ritual candle (orbit, ramp, Library, Lagoon, a Sigil target)"),
         PlayObjective(name: "summoning", text: "The Summoning: all five candles"),
         PlayObjective(name: "awakening", text: "The Awakening: Cthulhu rises (3-ball multiball)"),
         PlayObjective(name: "tentacleCut", text: "Cut a tentacle (Cthulhu, the ramp or the orbit)"),
         PlayObjective(name: "eyeOpen", text: "All four tentacles cut: the eye opens"),
         PlayObjective(name: "eyeStruck", text: "Strike the eye (hit Cthulhu)"),
         PlayObjective(name: "banished", text: "Banish Cthulhu (three eye hits)"),
         PlayObjective(name: "candlesLit", text: "Finish all three Candle lanes (+1X)"),
         PlayObjective(name: "sigilsBroken", text: "Clear the Sigil bank"),
         PlayObjective(name: "kickback", text: "Light the kickback"),
         PlayObjective(name: "skillShot", text: "Plunge into the lit Candle lane")]
    }

    /// Flip delays = the middle of each shot's window in the Shot Lab. T3 M11 v3: the flip assist is 60 Hz only, so the
    /// 120 Hz delays are back to the pre-assist runs of 2026-10-13 (16-18 Cthulhu down, 16-59 Cthulhu up: his sway makes
    /// the Lagoon line the "cthulhu" shot) and the 60 Hz ones are from the post-assist run
    /// (shotlab-cthulhu-rising-2026-10-23T02-38-40Z; the "cthulhu" ones are still 10-13's). Candle-lane flips aren't aimed.
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = CthTableLayout.flipperRestAngle
        return [PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: CthTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: false, cradle: specs[0].cradle, rightButton: false, upper: false,
                                 shots: PlayLabWindows.shots(table: "Cthulhu Rising", flipper: "left", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Cthulhu Rising", flipper: "left", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Cthulhu Rising", flipper: "left", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Cthulhu Rising", flipper: "left", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Cthulhu Rising", flipper: "left", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Cthulhu Rising", flipper: "left", sixty: true)),
                PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: CthTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: specs[1].cradle, rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "Cthulhu Rising", flipper: "right", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Cthulhu Rising", flipper: "right", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Cthulhu Rising", flipper: "right", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Cthulhu Rising", flipper: "right", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Cthulhu Rising", flipper: "right", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Cthulhu Rising", flipper: "right", sixty: true)),
                PlayRobotFlipper(name: "upper", pivot: specs[2].pivot, length: CthTableLayout.upperFlipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: specs[2].cradle, rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "Cthulhu Rising", flipper: "upper", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Cthulhu Rising", flipper: "upper", sixty: true))]
    }

    func playLabStartGame(variant: Int) -> String {
        game.isRobot = true
        playLabStarting = true
        newGame()
        playLabStarting = false
        physicsWorld.speed = playLab?.physicsSpeed ?? 1
        return ""
    }

    func playLabEndGame() -> [String: Int] {
        if !game.isGameOver {
            removeAllBalls()
            nextBallAt = nil
            pendingReleases = 0
            magnetBall = nil
            magnet?.setState(.off)
        }
        return ["clues": campaign.clues, "tomes": campaign.tomesDone, "candles": campaign.candles.count,
                "cycle": campaign.cycle]
    }

    func playLabStop() {
        game.isRobot = false
    }

    /// Starts the Play Lab (robot players at four skills, 120 Hz and 60 Hz passes, or as the launch arguments say).
    /// Menu or a new game stops it, saving the games played so far.
    func debugStartPlayLab() {
        shotLab = nil
        stopSlingLab()
        stopPlayLab(saving: true)
        isAttractMode = false
        let lab = PlayLab(host: self)
        playLab = lab
        lab.beginGame(now: gameTime)
    }

    /// Everything the robot needs to know this frame, and its buttons and plunger applied.
    fileprivate func updatePlayLab(_ now: TimeInterval) {
        guard let lab = playLab else { return }
        if game.isGameOver || playLabNextAt != nil {
            if robotLeft || robotRight { robotLeft = false; robotRight = false; updateFlippers() }
            return
        }
        let view = PlayRobotView(now: now, balls: balls.map { b in
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: b.layer != .floor,
                               isHeld: b.heldIn != nil || b === magnetBall, onPlunger: isOnPlunger(b),
                               id: ObjectIdentifier(b).hashValue)
        }, wanted: robotWanted(), lanes: lanesResetAt == nil && !rollovers.isEmpty
            ? PlayRobotView.Lanes(xs: rollovers.map { $0.position.x }, y: rollovers[0].position.y, lit: rollovers.map { $0.isLit })
            : nil,
           skillPlunge: PlayLabWindows.skillPlunge(table: "Cthulhu Rising", lane: skillLane, sixty: lab.robot?.pass == .hz60))
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge { applyNudge(direction) }       // round 8b: the robot nudges
        if cmd.left != robotLeft || cmd.right != robotRight {
            robotLeft = cmd.left
            robotRight = cmd.right
            updateFlippers()
        }
        if let power = cmd.plunge, isBallOnPlunger {
            plungerPull = power * CthTableLayout.plungerMaxPull
            releasePlunger()
        }
    }

    /// The shots the table wants, most wanted first: Cthulhu while he's up, then what the arrows say (fast-blink
    /// before blink), then the shots worth taking anyway.
    /// 2026-11-30 (Play Lab, playing with intent, step 2 — lab only): what the table is asking for, most important
    /// first (PlayLabHost.playLabGoals). The finale, the Ritual's unlit candles, a running tome's own shots, the
    /// Library when it is lit, else the shots that earn clues; the kickback relight only outside all of those.
    var playLabGoals: [PlayGoal]? {
        var g: [PlayGoal] = []
        var busy = true
        if campaign.phase == .awakening {
            if campaign.tentaclesLeft == 0 {
                g.append(PlayGoal(name: "eye", shots: ["cthulhu", "lagoon"]))
            } else {
                g.append(PlayGoal(name: "tentacles",
                                  shots: (cthulhu?.isAwake == true ? ["cthulhu"] : []) + ["rightRamp", "orbit", "lagoon"]))
            }
        } else if campaign.phase == .ritual {
            g.append(PlayGoal(name: "ritual",
                              shots: CthCampaign.ritualShots.filter { !campaign.candles.contains($0) }.map(\.rawValue)))
        } else if let tome = campaign.runningTome {
            switch tome {
            case 0: g.append(PlayGoal(name: "tome1Pages", shots: ["orbit", "rightRamp"]))
            case 1: g.append(PlayGoal(name: "tome2Glyphs", shots: campaign.litShots.map(\.rawValue)))
            default: g.append(PlayGoal(name: "tome3Seals", shots: [campaign.sealsBroken ? "rightRamp" : "sigil"]))
            }
        } else if campaign.phase == .libraryLit {
            g.append(PlayGoal(name: "openTome", shots: ["library"])); busy = false
        } else if campaign.phase == .ritualLit {
            g.append(PlayGoal(name: "startRitual", shots: ["library"])); busy = false
        } else {
            g.append(PlayGoal(name: "clues", shots: ["rightRamp", "orbit", "lagoon", "sigil"])); busy = false
        }
        if !busy, !kickbackLit { g.append(PlayGoal(name: "kickback", shots: ["sigil"])) }
        return g.filter { !$0.shots.isEmpty }
    }

    private func robotWanted() -> [String] {
        let arrows = ["rightRamp", "orbit", "library", "lagoon", "sigil"]
        var w: [String] = []
        if cthulhu?.isAwake == true { w.append("cthulhu") }
        w += arrows.filter { lamps.state(of: "arrow." + $0) == .fastBlink }
        w += arrows.filter { lamps.state(of: "arrow." + $0) == .blink }
        playLabLit = Set(w)        // lit / asked for right now; what follows is filler
        // Run 1: with no arrow lit the expert made the Library 82 times in a row and never earned the next clue.
        // Clues come from the ramp, the orbit, the Lagoon, the Candle lanes or the Sigil bank, never the Library;
        // the Library is the shot once it is lit (its arrow blinks then).
        if campaign.phase == .research {
            w += ["rightRamp", "orbit", "lagoon", "sigil", "library"]
        } else if campaign.runningTome == 1 {
            // T3 M11 v4 (sweep 2026-10-23): in Tome II only the lit glyphs count, and the Library kickout comes back to
            // the same flipper, so when that flipper had no lit glyph the robot looped on the Library (10–14 in a row)
            // until the 30 s ran out (4 of 10 Tome II games). With no lit glyph in reach it shoots something that moves
            // the ball round the table instead; a lit Library glyph still comes first through its blinking arrow.
            w += ["rightRamp", "orbit", "sigil", "lagoon"]
        } else {
            w += ["library", "rightRamp", "orbit", "lagoon", "sigil"]
        }
        return w
    }



    /// At game over (or after the cap) the game is recorded; the next one starts 2 s later.
    fileprivate func checkPlayLabGame(_ now: TimeInterval) {
        guard let lab = playLab else { return }
        if let due = playLabNextAt {
            if now >= due {
                playLabNextAt = nil
                if lab.isDone { finishPlayLab() } else { lab.beginGame(now: now) }
            }
            return
        }
        guard lab.current != nil, game.isGameOver || lab.isTimeUp(now: now) else { return }
        let over = game.isGameOver
        lab.endGame(score: game.score, ballsPlayed: CthGameState.ballsPerGame - game.ballsLeft + (over ? 0 : 1),
                    endedBy: over ? "gameOver" : "time", now: now)
        physicsWorld.speed = lab.physicsSpeed
        playLabNextAt = now + 2
    }

    private func finishPlayLab() {
        guard let lab = playLab else { return }
        let saved = lab.save()
        let count = lab.games.count
        stopPlayLab(saving: false)
        newGame()
        game.banner = "PLAY LAB DONE · \(count) GAMES · \(saved)"
        bannerClearAt = nil
        PlayLab.quitIfLaunchedForLab()
    }

    fileprivate func stopPlayLab(saving: Bool) {
        guard let lab = playLab else { return }
        playLab = nil
        lab.stop(saving: saving)
        playLabNextAt = nil
        robotLeft = false
        robotRight = false
        if leftFlipper != nil { updateFlippers() }
        physicsWorld.speed = isAttractMode ? 0 : 1
    }
}

extension CthTableScene: RulesLabHost {
    /// Rules Lab scripts (docs/rules/cthulhu.md). Score checks: `.markScore` … `.assertScoreRange` where the shot is
    /// deterministic, or `.act("mark:<shot>")` … `.assertValue("net", …)` where it isn't: `net` = score since the mark
    /// ÷ the playfield multiplier, less the spinner's points for every spin since the mark (the orbit's spinner keeps
    /// turning after the ball is parked, a variable count) and less the marked shot's own base points — i.e. exactly
    /// the rule's award. A met `.expect` parks the balls on the held flippers at once, so a cannon ball picks up
    /// nothing after its scoring switch. Tome finishes add a random mystery award (kickback / +1X / 50,000 × cycle);
    /// `.act("maxMultiplier")` (5X, kickback lit) makes it always the 50,000 × cycle, so those checks are exact too.
    static let rulesScripts: [String: [RulesStep]] = {
        let cal: [(String, String)] = [
            ("library", "library"), ("rightRamp", "rightRamp"),
            ("sigil0", "sigil"), ("sigil1", "sigil"), ("sigil2", "sigil"), ("sigil3", "sigil"),
            ("orbit", "orbit"), ("lagoon", "lagoon"),
            ("lane0", "lane"), ("lane1", "lane"), ("lane2", "lane"),
            ("bumper", "bumper")
        ]
        func lane(_ i: Int) -> [RulesStep] { [.shot("lane\(i)"), .expect("event:lane")] }
        let lanes: [RulesStep] = lane(0) + lane(1) + lane(2)
        func sigil(_ i: Int) -> [RulesStep] { [.shot("sigil\(i)"), .expect("event:sigil")] }
        /// Research: two major shots light the Library (then let the spinner stop before the next score check).
        let lightLibrary: [RulesStep] = [.shot("orbit"), .expect("CLUE 1 OF 2"), .shot("rightRamp"),
                                         .expect("LIBRARY LIT"), .wait(3)]
        func ramp(_ banner: String) -> [RulesStep] { [.shot("rightRamp"), .expect(banner)] }
        func net(_ shot: String, _ banner: String, _ value: Int, settle: TimeInterval = 0) -> [RulesStep] {
            [.act("mark:" + shot), .shot(shot), .expect(banner)] + (settle > 0 ? [.wait(settle)] : [])
                + [.assertValue("net", value...value)]
        }
        return [
            "calibrate": cal.flatMap { [.wait(0.5), .shot($0.0), .expect("event:" + $0.1)] },

            // CTH-SKL-01: the lit skill lane = 10,000 (+500 for lighting the lane); any other first lane = no skill shot.
            "skillShot": [.markScore, .shot("skillLane"), .expect("SKILL SHOT"), .assertScoreRange(10_500...10_500),
                          .drain, .expect("ELDER SIGN · BALL SAVED"), .wait(1.5), .assertValue("skillLane", 0...2),
                          .markScore, .shot("skillMiss"), .expect("event:lane"), .forbid("SKILL SHOT", 1.0),
                          .assertScoreRange(500...500), .assertValue("skillLane", -1 ... -1)],

            // CTH-NEG-01, CTH-PRG-01 (bank + lanes), CTH-BON-01, CTH-SAV-02 (the bank lights the kickback: see kickback)
            "lanesAndSigils": [.act("noSkill"), .assertMultiplier(1), .assertValue("clues", 0...0),
                               .markScore] + sigil(0) + [.forbid("CLUE", 1.0), .assertScoreRange(250...250),
                               .assertValue("clues", 0...0)] + sigil(1) + sigil(2)
                               + [.forbid("CLUE", 1.0), .assertValue("clues", 0...0),
                               .markScore, .shot("sigil3"), .expect("SIGILS BROKEN"), .expect("CLUE 1 OF 2"),
                               .assertScoreRange(5_250...5_250), .assertValue("clues", 1...1),
                               .markScore] + lane(0) + [.assertScoreRange(500...500)] + lane(1) + lane(2)
                               + [.expect("2X"), .expect("LIBRARY LIT"), .assertScoreRange(1_500...1_500),
                               .assertMultiplier(2), .assertFlag("libraryLit", true),
                               // lit lane 500, the same lane again 50 (× 2X)
                               .markScore] + lane(0) + lane(0) + [.assertScoreRange(1_100...1_100)]
                               + lane(1) + lane(2) + [.expect("3X"), .assertMultiplier(3)]
                               + lanes + [.expect("4X"), .assertMultiplier(4)]
                               + lanes + [.expect("5X"), .assertMultiplier(5)]
                               + lanes + [.expect("CANDLES LIT"), .forbid("6X", 0.5), .assertMultiplier(5),
                               // the Elder Sign is long over: the drain loses the ball and the multiplier
                               .drain, .wait(4), .assertValue("ballsLeft", 2...2), .assertMultiplier(1)],

            // CTH-PRG-01 (two major shots), CTH-MOD-01, CTH-MOD-02, CTH-MOD-03
            "tomes": [.act("noSkill"),
                      .shot("orbit"), .expect("CLUE 1 OF 2"), .assertFlag("libraryLit", false), .assertValue("clues", 1...1),
                      .shot("rightRamp"), .expect("LIBRARY LIT"), .assertValue("clues", 2...2),
                      .shot("lagoon"), .expect("event:lagoon"), .forbid("CLUE", 1.0),       // no clues once it's lit
                      .act("maxMultiplier"), .assertMultiplier(5), .wait(2),
                      // Tome I: 50 s, 40 pages; a spin = 1 page at 500, a ramp = 10 pages; +25,000
                      .shot("library"), .expect("TOME I: NECRONOMICON"), .assertValue("tomeTenths", 480...500),
                      .assertValue("pages", 0...0)]
                      // (a gentle orbit: the 2,200 cannon spins it 60+ times, which alone reads the tome; 1,100 ≈ 28)
                      + net("orbit@1100", "event:orbit", 0, settle: 4)
                      + [.assertValue("spinsSinceMark", 1...29), .assertValue("pagesLessSpins", 0...0),
                         .assertFlag("libraryLit", false), .assertValue("phase", 2...2)]
                      + net("rightRamp", "+10 PAGES", 0) + [.assertValue("pagesSinceMark", 10...10)]
                      + net("rightRamp", "NECRONOMICON READ", 25_000 + 50_000)
                      + [.assertValue("tomesDone", 1...1), .assertValue("phase", 0...0), .assertValue("clues", 0...0)]
                      // Tome II: 30 s, two random lit glyph shots, 5,000 each; +50,000
                      + lightLibrary
                      + [.shot("library"), .expect("TOME II: PNAKOTIC MANUSCRIPTS"), .assertValue("tomeTenths", 280...300),
                         .assertValue("glyphsLeft", 2...2),
                         .shot("tomeUnlit"), .expect("event:"), .forbid("GLYPH", 1.0), .forbid("READ", 0.1),
                         .assertValue("glyphsLeft", 2...2), .wait(1)]
                      + net("tomeLit", "GLYPH DECIPHERED", 5_000, settle: 3) + [.assertValue("glyphsLeft", 1...1)]
                      + [.shot("tomeLit"), .expect("PNAKOTIC READ"), .assertValue("tomesDone", 2...2),
                         .wait(3)]                         // (its points: tome2Finish)
                      // Tome III: untimed; four seals (+5,000), then the ramp; +75,000 and the Ritual is lit
                      // (the lagoon is the first clue this time: every major shot counts)
                      + [.shot("lagoon"), .expect("CLUE 1 OF 2"), .assertValue("clues", 1...1),
                         .shot("rightRamp"), .expect("LIBRARY LIT"), .wait(3)]
                      + [.shot("library"), .expect("TOME III: SEA CAPTAIN'S LOG"), .assertValue("tomeTenths", 0...0),
                         .shot("rightRamp"), .expect("event:rightRamp"), .forbid("READ", 1.0),    // seals first
                         .forbid("PAGES CLOSE", 55), .assertValue("phase", 4...4),               // no clock
                         .act("raiseSigils"),               // the ramp ball sometimes knocks one down on its way
                         .markScore] + sigil(0) + sigil(1) + sigil(2) + [.forbid("SEALS", 0.5),
                         .shot("sigil3"), .expect("SEALS BROKEN · SHOOT THE RAMP"),
                         .assertScoreRange(55_000...55_000)]                 // (4 × 250 + 5,000 bank + 5,000 seals) × 5X
                      + net("rightRamp", "CAPTAIN'S LOG READ", 75_000 + 50_000)
                      + [.expect("RITUAL LIT!"), .assertFlag("ritualLit", true), .assertValue("tomesDone", 3...3)],

            // CTH-MOD-01..03: a finished tome also pays a random mystery award, exactly one of: the kickback lit,
            // +1X, or 50,000 × cycle. Fresh table (1X, kickback dark): Tome I pays 25,000, then the mystery.
            "tomeMystery": [.act("noSkill"), .act("skipTome"), .act("kickbackOff"), .assertFlag("kickbackLit", false), .assertMultiplier(1),
                            .act("mark:none"), .markScore, .act("skipTome"), .expect("NECRONOMICON READ · "),
                            .assertScoreRange(25_000...75_000), .assertValue("mysteryKinds", 1...1)],

            // CTH-MOD-01, each award in turn: the seeds draw the kickback, the multiplier and the points.
            "tomeAwards": [.act("noSkill"), .act("kickbackOff"), .act("skipTome"), .markScore,
                           .seed(119), .act("skipTome"), .expect("NECRONOMICON READ · KICKBACK LIT"),
                           .assertScoreRange(25_000...25_000), .assertFlag("kickbackLit", true), .assertMultiplier(1),
                           .act("kickbackOff"), .act("skipTome"), .markScore,
                           .seed(232), .act("skipTome"), .expect("PNAKOTIC READ · 2X"),
                           .assertScoreRange(50_000...50_000), .assertFlag("kickbackLit", false), .assertMultiplier(2),
                           .act("skipTome"), .markScore,
                           .seed(89), .act("skipTome"), .expect("CAPTAIN'S LOG READ · 50,000"),
                           .assertScoreRange(250_000...250_000),       // (75,000 + 50,000) × 2X
                           .assertFlag("kickbackLit", false), .assertMultiplier(2)],
            // CTH-SKL-01, CTH-MOD-01 and CTH-MOD-02, the draws: each lane, each award (always the points in place of
            // one that can't be given) and each pair of glyph shots as often as the others.
            "chance": [.assertRate("skillLane", seed: 2, trials: 3_000, chances: ["0": 1.0 / 3, "1": 1.0 / 3, "2": 1.0 / 3]),
                       .assertRate("mystery", seed: 2, trials: 10_000, chances: ["KICKBACK LIT": 1.0 / 3, "2X": 1.0 / 3, "50,000": 1.0 / 3]),
                       .assertRate("mysteryKickbackLit", seed: 2, trials: 10_000, chances: ["2X": 1.0 / 3, "50,000": 2.0 / 3]),
                       .assertRate("mysteryAt5X", seed: 2, trials: 10_000, chances: ["KICKBACK LIT": 1.0 / 3, "50,000": 2.0 / 3]),
                       .assertRate("mysteryBoth", seed: 2, trials: 1_000, chances: ["50,000": 1]),
                       .assertRate("glyphs", seed: 2, trials: 20_000, chances: RulesLab.evenPairs(CthCampaign.glyphPool.map(\.rawValue)))],

            // CTH-MOD-02: the finishing glyph's points (5,000 glyph + 50,000 tome; + the forced 50,000 mystery)
            "tome2Finish": [.act("noSkill"), .act("skipTome"), .act("skipTome"), .assertValue("tomesDone", 1...1),
                            .wait(1)] + lightLibrary
                            + [.act("maxMultiplier"), .assertMultiplier(5),
                               .shot("library"), .expect("TOME II: PNAKOTIC MANUSCRIPTS"), .wait(1)]
                            + net("tomeLit", "GLYPH DECIPHERED", 5_000, settle: 3)
                            + net("tomeLit", "PNAKOTIC READ", 5_000 + 50_000 + 50_000, settle: 3),

            // CTH-MOD-04 (and the tome clocks of CTH-MOD-01/02 in real time)
            "tomeRetries": [.act("noSkill")] + lightLibrary
                      + [.shot("library"), .expect("TOME I: NECRONOMICON"),
                         .shot("rightRamp"), .expect("+10 PAGES"), .assertValue("pages", 10...10),
                         // the clock runs while the ball sits on a held flipper…
                         .act("markTimer"), .wait(5), .assertValue("timerDropTenths", 48...52),
                         // …and stops from the drain (bonus) until the next ball is launched
                         .drain, .wait(1), .assertValue("ballsLeft", 2...3), .act("markTimer"), .wait(5),
                         .assertValue("timerDropTenths", 0...0), .assertValue("ballsLeft", 2...2),
                         .shot("lagoon"), .expect("event:lagoon"), .act("markTimer"), .wait(5),
                         .assertValue("timerDropTenths", 48...52),
                         .assertValue("tomeTenths", 340...390), .forbid("PAGES CLOSE", 33),
                         .assertValue("tomeTenths", 1...39), .expect("THE PAGES CLOSE"),
                         .assertFlag("libraryLit", true), .assertValue("pages", 10...10), .assertValue("tomesDone", 0...0),
                         .shot("library"), .expect("TOME I: NECRONOMICON"), .assertValue("tomeTenths", 480...500),
                         .assertValue("pages", 10...10)]
                      + ramp("+10 PAGES") + ramp("+10 PAGES") + ramp("NECRONOMICON READ")
                      + lightLibrary
                      + [.shot("library"), .expect("TOME II: PNAKOTIC MANUSCRIPTS"),
                         .shot("tomeLit"), .expect("GLYPH DECIPHERED"), .assertValue("glyphsLeft", 1...1),
                         .assertValue("tomeTenths", 250...295), .forbid("PAGES CLOSE", 25),
                         .assertValue("tomeTenths", 1...39), .expect("THE PAGES CLOSE"),
                         .assertFlag("libraryLit", true), .assertValue("glyphsLeft", 1...1),
                         .shot("library"), .expect("TOME II: PNAKOTIC MANUSCRIPTS"), .assertValue("tomeTenths", 280...300),
                         .assertValue("glyphsLeft", 1...1),
                         .shot("tomeLit"), .expect("PNAKOTIC READ"), .assertValue("tomesDone", 2...2)],

            // CTH-MB-01, CTH-MB-02, CTH-WIZ-01 (five candles)
            "ritual": [.act("noSkill"),
                       .shot("library"), .expect("event:library"), .forbid("RITUAL", 1.0),     // not lit: no Ritual
                       .assertFlag("ritualActive", false),
                       .act("lightRitual"), .expect("RITUAL LIT!"), .assertFlag("ritualLit", true),
                       .shot("library"), .expect("THE RITUAL BEGINS"), .assertFlag("ritualActive", true),
                       .wait(2), .assertBalls(2...2)]
                       + net("orbit", "CANDLE 1 OF 5", 10_000, settle: 3)
                       + [.shot("orbit"), .expect("event:orbit"), .forbid("CANDLE", 1.0), .assertValue("candles", 1...1),
                          .wait(2)]
                       + net("rightRamp", "CANDLE 2 OF 5", 10_000)
                       + net("library", "CANDLE 3 OF 5", 10_000)
                       + net("lagoon", "CANDLE 4 OF 5", 10_000)
                       + [.act("mark:sigil"), .shot("sigil"), .expect("CANDLE 5 OF 5"), .expect("THE SUMMONING! · 100,000"),
                          .expect("THE AWAKENING! CTHULHU RISES"), .assertValue("net", 110_000...110_000),
                          .assertFlag("wizardActive", true), .wait(3), .assertBalls(3...3)],

            // CTH-WIZ-02, CTH-WIZ-03 (and Cycle 2: awards × cycle)
            "awakening": [.act("noSkill"), .act("awaken"), .expect("THE AWAKENING! CTHULHU RISES"),
                          .wait(3), .assertBalls(3...3), .assertFlag("wizardActive", true),
                          .assertValue("tentaclesLeft", 4...4),
                          .shot("library"), .expect("event:library"), .forbid("TENTACLE", 1.0),
                          .shot("sigil"), .expect("event:sigil"), .forbid("TENTACLE", 1.0),
                          .assertValue("tentaclesLeft", 4...4)]
                          + net("rightRamp", "TENTACLE CUT · 3 LEFT", 30_000)
                          + net("orbit", "TENTACLE CUT · 2 LEFT", 30_000, settle: 3)
                          + net("cthulhu", "TENTACLE CUT · 1 LEFT", 30_000)
                          + [.assertFlag("eyeOpen", false)]
                          + net("rightRamp", "TENTACLE CUT · 0 LEFT", 30_000)
                          + [.expect("THE EYE OPENS"), .assertFlag("eyeOpen", true),
                             .shot("rightRamp"), .expect("event:rightRamp"), .forbid("EYE STRUCK", 1.0),
                             .assertValue("eyeHits", 0...0)]
                          + net("cthulhu", "EYE STRUCK 1 OF 3", 250_000)
                          + net("cthulhu", "EYE STRUCK 2 OF 3", 250_000)
                          + net("cthulhu", "CTHULHU BANISHED! · CYCLE 2", 250_000 + 1_000_000)
                          + [.assertValue("cycle", 2...2), .assertValue("phase", 0...0), .assertValue("eyeHits", 0...0),
                             .assertValue("candles", 0...0), .assertValue("tentaclesLeft", 4...4),
                             .wait(2), .shot("rightRamp"), .expect("CLUE 1 OF 2"), .shot("rightRamp"),
                             .expect("LIBRARY LIT"), .act("maxMultiplier"),
                             .shot("library"), .expect("TOME I: NECRONOMICON")]
                          + ramp("+10 PAGES") + ramp("+10 PAGES") + ramp("+10 PAGES")
                          + net("rightRamp", "NECRONOMICON READ", (25_000 + 50_000) * 2),

            // CTH-MB-03, CTH-WIZ-04, CTH-WIZ-01 (re-entering the Library with five candles)
            "retriesAndEscapes": [.act("noSkill"), .act("lightRitual"), .expect("RITUAL LIT!"),
                                  .shot("library"), .expect("THE RITUAL BEGINS"), .wait(2), .assertBalls(2...2),
                                  .shot("orbit"), .expect("CANDLE 1 OF 5"), .shot("rightRamp"), .expect("CANDLE 2 OF 5"),
                                  .wait(9),                                  // the Ritual's 10 s ball save is over
                                  .act("drainOne"), .expect("THE RITUAL FALTERS · RELIT"), .assertBalls(1...1),
                                  .assertFlag("ritualLit", true), .assertValue("candles", 2...2),
                                  .shot("library"), .expect("THE RITUAL BEGINS"), .assertValue("candles", 2...2),
                                  .shot("orbit"), .expect("event:orbit"), .forbid("CANDLE", 1.0),   // already lit
                                  .shot("library"), .expect("CANDLE 3 OF 5"), .shot("lagoon"), .expect("CANDLE 4 OF 5"),
                                  .shot("sigil"), .expect("THE AWAKENING! CTHULHU RISES"), .wait(3), .assertBalls(3...3)]
                                  + ramp("TENTACLE CUT · 3 LEFT") + ramp("TENTACLE CUT · 2 LEFT")
                                  + ramp("TENTACLE CUT · 1 LEFT") + ramp("THE EYE OPENS")
                                  + [.shot("cthulhu"), .expect("EYE STRUCK 1 OF 3"),
                                     .wait(22),                              // the Awakening's 25 s ball save is over
                                     .act("drainOne"), .forbid("SINKS", 1.0), .assertBalls(2...2),
                                     .act("drainOne"), .expect("HE SINKS BACK"), .assertBalls(1...1),
                                     .assertFlag("ritualLit", true), .assertValue("tentaclesLeft", 4...4),
                                     .assertValue("candles", 5...5), .assertValue("eyeHits", 1...1),
                                     // (he needs his 1 s to sink first: see the report's table finding on WIZ-01)
                                     .wait(2),
                                     .shot("library"), .expect("THE AWAKENING! CTHULHU RISES"), .assertFlag("wizardActive", true),
                                     .assertValue("eyeHits", 1...1), .wait(3), .assertBalls(3...3)]
                                  + ramp("TENTACLE CUT · 3 LEFT") + ramp("TENTACLE CUT · 2 LEFT")
                                  + ramp("TENTACLE CUT · 1 LEFT") + ramp("THE EYE OPENS")
                                  + [.shot("cthulhu"), .expect("EYE STRUCK 2 OF 3"),
                                     .shot("cthulhu"), .expect("CTHULHU BANISHED! · CYCLE 2"), .assertValue("cycle", 2...2)],

            // CTH-SAV-01
            "savesAndTilt": [.act("noSkill")] + lanes + [.expect("2X"), .assertMultiplier(2),
                             // early drain: saved, no ball lost, multiplier kept
                             .drain, .expect("ELDER SIGN · BALL SAVED"), .wait(1.5), .assertValue("ballsLeft", 3...3),
                             .assertMultiplier(2),
                             // used up: the next drain on this ball is lost
                             .shot("rightRamp"), .expect("event:rightRamp"), .drain, .forbid("BALL SAVED", 4.0),
                             .assertValue("ballsLeft", 2...2), .assertMultiplier(1),
                             // a new ball's save lasts 10 s from launch
                             .shot("rightRamp"), .expect("event:rightRamp"), .wait(11), .drain, .forbid("BALL SAVED", 4.0),
                             .assertValue("ballsLeft", 1...1)],

            // CTH-NEG-02: tilt = dead flippers, no end-of-ball bonus
            "tilt": [.act("noSkill"),
                             .shot("lagoon"), .expect("event:lagoon"), .shot("rightRamp"), .expect("event:rightRamp"),
                             .wait(1), .assertValue("bonusBase", 2_000...2_000), .assertValue("flippersUp", 1...1),
                             .markScore, .nudge(.left), .assertFlag("tilted", false), .nudge(.right),
                             .expect("TILT WARNING"), .assertFlag("tilted", false), .nudge(.up),
                             .assertFlag("tilted", true), .assertValue("flippersUp", 0...0),
                             .drain, .wait(4), .assertValue("ballsLeft", 2...2), .assertScoreRange(0...0)],

            // CTH-SAV-02 (kickback; the outlane save)
            "kickback": [.act("noSkill"), .assertFlag("kickbackLit", true),
                         .shot("leftOutlane"), .expect("KICKBACK"), .assertFlag("kickbackLit", false),
                         .shot("leftOutlane"), .forbid("KICKBACK", 1.3), .expect("BALL SAVED"),
                         .wait(1.5), .assertValue("ballsLeft", 3...3)]
                         + sigil(0) + sigil(1) + sigil(2)
                         + [.shot("sigil3"), .expect("SIGILS BROKEN"), .assertFlag("kickbackLit", true),
                            .shot("leftOutlane"), .expect("KICKBACK"), .assertFlag("kickbackLit", false),
                            .act("skipTome"), .act("skipTome"), .assertValue("outlaneSaveLit", 1...1),
                            .shot("rightOutlane"), .expect("OUTLANE SAVE"), .wait(1.5), .assertValue("ballsLeft", 3...3),
                            .assertValue("outlaneSaveLit", 0...0),
                            .shot("rightOutlane"), .forbid("SAVE", 4.0), .assertValue("ballsLeft", 2...2)],
        ]
    }()

    /// `.act("mark:<shot>")` state for the `net` value (and `.act("markTimer")` for `timerDropTenths`).
    private static var rulesMark = (score: 0, spins: 0, multiplier: 1, spinPoints: 100, base: 0, pages: 0)
    private static var rulesMarkTimer: TimeInterval = 0

    /// A shot's own points (CthPoints), for the `net` value.
    private func rulesLabBase(_ shot: String) -> Int {
        switch shot {
        case "rightRamp": return CthPoints.rampShot
        case "orbit",
             _ where shot.hasPrefix("orbit@"): return CthPoints.orbit
        case "library": return CthPoints.library
        case "lagoon": return CthPoints.lagoon
        case "sigil", "sigil0", "sigil1", "sigil2", "sigil3": return CthPoints.sigilTarget
        case "lane0", "lane1", "lane2": return CthPoints.laneLit
        case "tomeLit": return rulesLabBase(campaign.litShots.first?.rawValue ?? "")
        default: return 0                                               // cthulhu: no points of his own
        }
    }

    /// Chance rules (`.assertRate`): each go runs the table's own code.
    func rulesLabTrial(_ name: String) -> String? {
        switch name {
        case "skillLane":                                       // a served ball's ring
            removeAllBalls(); placeBallOnPlunger()
            return skillLane.map(String.init) ?? "none"
        case "glyphs":                                          // Tome II's two lit shots
            let c = CthCampaign()
            for _ in 0..<3 { _ = c.debugSkip() }                 // Library lit, Tome I read, Library lit
            _ = c.libraryCaught()
            return c.litShots.map(\.rawValue).sorted().joined(separator: "+")
        case "mystery", "mysteryKickbackLit", "mysteryAt5X", "mysteryBoth":
            kickbackLit = name == "mysteryKickbackLit" || name == "mysteryBoth"
            game.multiplier = name == "mysteryAt5X" || name == "mysteryBoth" ? CthGameState.maxMultiplier : 1
            return mysteryAward()
        default: return nil
        }
    }

    func rulesLabValue(_ key: String) -> Int? {
        switch key {
        case "ballsLeft": return game.ballsLeft
        case "multiplier": return game.multiplier
        case "mysteryKinds":                                    // which mystery awards paid since the mark (want 1)
            let d = game.score - Self.rulesMark.score
            guard d == 25_000 || d == 75_000 else { return -1 }
            return (kickbackLit ? 1 : 0) + (game.multiplier - Self.rulesMark.multiplier) + (d == 75_000 ? 1 : 0)
        case "clues": return campaign.clues
        case "tomesDone": return campaign.tomesDone
        case "cycle": return campaign.cycle
        case "pages": return campaign.pagesTurned
        case "tomeTenths": return Int((campaign.timeLeft * 10).rounded())
        case "glyphsLeft": return campaign.litShots.count
        case "candles": return campaign.candles.count
        case "tentaclesLeft": return campaign.tentaclesLeft
        case "eyeHits": return campaign.eyeHits
        case "kickbackLit": return kickbackLit ? 1 : 0
        case "outlaneSaveLit": return outlaneSaveLit ? 1 : 0
        case "skillLane": return skillLane ?? -1
        case "flippersUp": return leftFlipper.isPressed && rightFlipper.isPressed ? 1 : 0
        case "bonusBase": return shotsThisBall * CthTableLayout.bonusPerShot + spinsThisBall * CthTableLayout.bonusPerSpin
        case "phase":
            switch campaign.phase {
            case .research: return 0
            case .libraryLit: return 1
            case .tome(let i): return 2 + i
            case .ritualLit: return 5
            case .ritual: return 6
            case .awakening: return 7
            }
        case "spinsSinceMark": return spinsThisBall - Self.rulesMark.spins
        case "pagesSinceMark": return campaign.pagesTurned - Self.rulesMark.pages
        case "pagesLessSpins": return campaign.pagesTurned - (spinsThisBall - Self.rulesMark.spins)
        case "net":
            let m = Self.rulesMark
            guard game.multiplier == m.multiplier else { return -999_999_999 }   // the multiplier changed: not comparable
            let delta = game.score - m.score
            guard delta % m.multiplier == 0 else { return -888_888_888 }
            return delta / m.multiplier - m.spinPoints * (spinsThisBall - m.spins) - m.base
        case "timerDropTenths": return Int(((Self.rulesMarkTimer - campaign.timeLeft) * 10).rounded())
        default: return nil
        }
    }

    func debugStartRulesLab(_ script: String) {
        isAttractMode = false
        guard let lab = RulesLab.make(host: self, scripts: Self.rulesScripts, requested: script) else { exit(1) }
        rulesLab = lab
    }

    var rulesLabBallCount: Int { balls.count }
    var rulesLabScore: Int { game.score }
    var rulesLabMultiplier: Int { game.multiplier }
    var rulesLabFlags: Set<String> {
        var f: Set<String> = []
        if kickbackLit { f.insert("kickbackLit") }
        if balls.count > 1 || campaign.phase == .ritual || campaign.phase == .awakening { f.insert("multiball") }
        if campaign.phase == .libraryLit { f.insert("libraryLit") }
        if campaign.phase == .ritualLit { f.insert("ritualLit") }
        if campaign.phase == .ritual { f.insert("ritualActive") }
        if campaign.phase == .awakening { f.insert("wizardActive") }
        if campaign.phase == .awakening && campaign.tentaclesLeft == 0 { f.insert("eyeOpen") }
        if nudge.tilted { f.insert("tilted") }
        if game.isGameOver { f.insert("gameOver") }
        return f
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: $0.layer != .floor, isHeld: $0.heldIn != nil || $0 === magnetBall,
                               onPlunger: isOnPlunger($0), id: ObjectIdentifier($0).hashValue)
        }
    }
    func rulesLabPlunge(power: CGFloat) -> Bool {
        guard isBallOnPlunger else { return false }
        plungerPull = power * CthTableLayout.plungerMaxPull
        releasePlunger()
        return true
    }
    func rulesLabDrain() {
        for b in balls {
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 280, y: -CthTableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    func rulesLabResetForNextScript() { newGame() }

    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        switch name {
        case "library":
            let c = CthTableLayout.libraryCenter
            return (CGPoint(x: c.x, y: c.y - 50), CGVector(dx: 0, dy: 600))
        case "rightRamp":
            let m = CthTableLayout.rampMouth
            let h = atan2(CGFloat(260), CGFloat(90))
            return (CGPoint(x: m.x - 25 * cos(h), y: m.y - 25 * sin(h)),
                    CGVector(dx: 1800 * cos(h), dy: 1800 * sin(h)))
        case "sigil0", "sigil1", "sigil2", "sigil3":
            let i = Int(String(name.last!))!
            return (CGPoint(x: CthTableLayout.dropTargetX - 50, y: CthTableLayout.dropTargetYs[i]),
                    CGVector(dx: 1400, dy: 0))
        case "orbit":
            return (CGPoint(x: 39, y: 900), CGVector(dx: 0, dy: 2200))
        case let n where n.hasPrefix("orbit@"):         // the orbit at a chosen speed (a gentler spinner)
            guard let speed = Double(n.dropFirst(6)) else { return nil }
            return (CGPoint(x: 39, y: 900), CGVector(dx: 0, dy: speed))
        case "lagoon":
            let c = CthTableLayout.lagoonCenter
            return (CGPoint(x: c.x, y: c.y - 45), CGVector(dx: 0, dy: 600))
        case "cthulhu":
            let c = cthulhu?.position ?? CthTableLayout.lagoonCenter
            return (CGPoint(x: c.x, y: c.y - 45), CGVector(dx: 0, dy: 1400))
        case "lane0", "lane1", "lane2":
            let i = Int(String(name.last!))!
            return (CGPoint(x: CthTableLayout.laneCenterXs[i], y: CthTableLayout.laneSensorY + 35),
                    CGVector(dx: 0, dy: -900))
        case "bumper":
            let c = CthTableLayout.bumperCenters[0]
            return (CGPoint(x: c.x, y: c.y + 55), CGVector(dx: 0, dy: -1200))
        case "tomeLit":
            guard let shot = campaign.litShots.first else { return nil }
            return rulesLabCannon(shot.rawValue)
        case "tomeUnlit":                       // a Tome II shot that isn't lit (deterministic ones first)
            let order: [CthShot] = [.rightRamp, .lagoon, .library, .orbit, .sigil]
            guard let shot = order.first(where: { !campaign.litShots.contains($0) }) else { return nil }
            return rulesLabCannon(shot.rawValue)
        case "sigil":                           // the first Sigil target still standing
            guard let i = dropTargets.firstIndex(where: { !$0.isDown }) else { return nil }
            return rulesLabCannon("sigil\(i)")
        case "skillLane":                       // the lane with the skill-shot ring
            guard let i = skillLane else { return nil }
            return rulesLabCannon("lane\(i)")
        case "skillMiss":                       // a lane that is neither the skill lane nor already lit
            guard let i = rollovers.indices.first(where: { $0 != skillLane && !rollovers[$0].isLit }) else { return nil }
            return rulesLabCannon("lane\(i)")
        case "leftOutlane":                     // straight down the left outlane (the kickback's trigger)
            return (CGPoint(x: (CthTableLayout.leftWallX + CthTableLayout.laneGuideX) / 2, y: 300), CGVector(dx: 0, dy: -1200))
        case "rightOutlane":                    // straight down the right outlane, across its switch
            return (CGPoint(x: CthTableLayout.mirrorSum - (CthTableLayout.leftWallX + CthTableLayout.laneGuideX) / 2, y: 300),
                    CGVector(dx: 0, dy: -1200))
        default: return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let old = balls.first(where: { !isOnPlunger($0) }) ?? balls.first
        let wasServed = (old != nil && servedBall === old)
        if let old { removeBall(old) }
        let ball = CthBall(at: point)
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = velocity
        if wasServed { servedBall = ball }
        return true
    }

    func rulesLabParkBalls() {
        let spots = shotLabFlippers.prefix(2).map(\.cradle)
        for (i, b) in balls.enumerated() where !isOnPlunger(b) {
            let wasServed = (servedBall === b)
            if i < spots.count {
                removeBall(b)
                let fresh = CthBall(at: spots[i])
                addChild(fresh)
                balls.append(fresh)
                if wasServed { servedBall = fresh }
            } else {
                b.position = CGPoint(x: 120 + CGFloat(i) * 40, y: CthTableLayout.worldSize.height - 20)
                b.physicsBody?.velocity = .zero
                b.physicsBody?.isDynamic = false
            }
        }
    }

    func rulesLabSetHold(_ hold: Bool) {
        if rulesHold != hold { rulesHold = hold; updateFlippers() }
    }

    func rulesLabAct(_ action: String) {
        switch action {
        case "skipTome": debugSkipTome()
        case "lightRitual": debugLightRitual()
        case "awaken": debugAwaken()
        case "armSkill": ballLaunched = true; setSkillLane(0)
        case "expireTome": handle(campaign.tick(55, active: true))
        case "endMultiball": handle(campaign.multiballEnded())
        // Setup / measuring only (the rules under test still run on real shots, drains and clocks):
        case "kickbackOff": kickbackLit = false              // the tome mystery can then light it
        case "raiseSigils": bankResetAt = nil; dropTargets.forEach { $0.raise() }
        case "noSkill": setSkillLane(nil)                       // no skill-shot ring on the served ball
        case "maxMultiplier":                                   // 5X + kickback lit: the tome mystery is always points
            while game.raiseMultiplier() {}
            kickbackLit = true
        case "markTimer": Self.rulesMarkTimer = campaign.timeLeft
        case "drainOne":                                        // one ball (not all) drops below the drain line
            guard let b = balls.last else { break }
            b.heldIn = nil
            b.physicsBody?.isDynamic = true
            b.physicsBody?.affectedByGravity = true
            b.position = CGPoint(x: 280, y: -CthTableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        case let a where a.hasPrefix("mark:"):
            let shot = String(a.dropFirst(5))
            Self.rulesMark = (game.score, spinsThisBall, game.multiplier, campaign.spinnerPoints, rulesLabBase(shot),
                              campaign.pagesTurned)
        default: print("RULES unknown act \(action)")
        }
    }
}
#endif
