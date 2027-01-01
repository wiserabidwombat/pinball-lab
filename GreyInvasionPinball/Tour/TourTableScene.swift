// Pinball Lab Table 06 (Orbit: Grand Tour): the table scene. Milestone 1 = grey box of the new lower table: the
// proven walls, flippers and slings of Tables 02–04, an O-R-B-T rollover in each inlane and outlane (lane change
// with the flippers; all four light the rocket post and raise the multiplier), the kickback in the left outlane, the
// pop-up rocket post between the flippers, the plunger and one-way launch gate, the three camera modes, 3 balls and
// the ball save. The upper table is open floor until milestone 3.
// Built from the Lamplight's milestone-1 scene, with Monsoon's current drawing host, nudge, flip assist and inlane
// speed limit. Monsoon's sounds stand in until the table's own (juice milestone).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class TourTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    private let game: TourGameState
    private let settings: GameSettings
    private let cameraRig = TourCameraRig()
    /// M5 v4: parallax by height (TourParallax): raised parts slide against the floor as the camera moves.
    private let parallax = TourParallax()
    /// S1–S5 (2026-12-10): every sound is on the shared kit player (KitSound.swift): the mechanical kit (KitSounds/)
    /// and the table's own space sounds (tour_sfx_*.wav, tools/tour_make_sfx.py). Monsoon's player is gone.
    private let kit = KitSoundPlayer()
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

    private var balls: [TourBall] = []
    private var servedBall: TourBall?
    private lazy var wallKeeper = TableWallKeeper(outerWall: TourTableLayout.outerWall, rightApron: TourTableLayout.rightApron,
                                                  laneFloorY: TourTableLayout.laneFloorY, drainY: TourTableLayout.drainEdgeY,
                                                  ballRadius: TourTableLayout.ballRadius, restitution: TourTableLayout.railRestitution)
    private var slingshots: [TourSlingshot] = []
    private var leftFlipper: TourFlipper!
    private var rightFlipper: TourFlipper!
    private var plunger: SKShapeNode!
    private var launchGateFlap: SKNode?
    private var launchGateClosedAngle: CGFloat = 0
    private var isBuilt = false
    private let hitHaptic = Haptic(style: .medium)
    private let bigHaptic = Haptic(style: .heavy)

    // The O-R-B-T lanes, the kickback and the rocket post (milestone 1).
    private var rollovers: [TourRollover] = []
    private var lanesResetAt: TimeInterval?
    private var kickbackLit = true
    private var kickbackLamp: TourLamp?
    private var rocketPost: SKShapeNode?
    private var rocketPostUp = false
    private var rocketPostDropAt: TimeInterval?
    private var rocketPostRaisePending = false     // raised in update(), never inside a contact callback
    // Milestone 2: the lower half's targets and scoops (placeholder scoring).
    /// The rocket pad's blast door (the bash target), the countdown lamps and the rocket toy (v10).
    private var blastDoor: TourDropTarget!
    private var blastWings: [TourDropTarget] = []
    private var countdownLeft = TourTableLayout.countdownHits
    private var countdownLampNodes: [TourLamp] = []
    private var rocketToy: SKNode!
    /// M6 v7: the rocket sprite's engine flame (shown during liftoff).
    private var rocketFlame: SKShapeNode?
    private var lastRocketHit: TimeInterval = -1
    private var sampleBank: [TourDropTarget] = []
    private var rocketStandups: [TourStandup] = []
    private var pendingDrops: [TourDropTarget] = []
    private var missionScoop: TourScoop!
    private var roverScoop: TourScoop!
    private var roverLit = false
    /// M11 r1: the bunker's trap door (its edge body, the open overlay, and whether it is open now).
    private var bunkerDoorBody: SKPhysicsBody?
    private var bunkerDoorOverlay: SKNode?
    private var bunkerDoorOpen = false
    private var countdownResetAt: TimeInterval?
    private var sampleResetAt: TimeInterval?
    private var rocketClearAt: TimeInterval?
    // Milestone 3 v1: the orbits' spinners (left, right) and the last spinner tick (one sound per 50 ms).
    private var spinners: [TourSpinner] = []
    private var lastSpinSound: TimeInterval = -1
    // Milestone 3 v2: the S-T-A-R top lanes (their own lane change and completion blink) and the bumper nest.
    private var starLanes: [TourRollover] = []
    /// T6 M11 r9: the S-T-A-R lane ringed for the skill shot (blinks fast; nil = none).
    private var skillLane: Int?
    private static let skillShotWindow: TimeInterval = 4
    private var starResetAt: TimeInterval?
    private var bumpers: [TourBumper] = []
    /// M3 v3: the plunge flap's drawn blade (solid per ball, for the served ball only).
    private var plungeFlap: SKShapeNode?
    #if DEBUG
    /// DEBUG plunge probe (`-shotlab grandtour -shotlab-scenario plungeprobe`): powers left, current power, trial time.
    fileprivate var plungeProbe: (powers: [CGFloat], power: CGFloat, t: CGFloat, logT: CGFloat, fired: Bool)?
    /// M4 v2: the R-O-C trap probe (`-shotlab-scenario roctrap`): shots at the bank and a ball dropped inside it.
    fileprivate var rocProbe: (cases: [(p: CGPoint, v: CGVector)], t: CGFloat, inside: Bool)?
    /// M4 v3: the ramp ride probe (`-shotlab-scenario rampride`): a ball released from each crater at set speeds.
    fileprivate var rideProbe: (cases: [(saturn: Bool, speed: CGFloat)], saturn: Bool, speed: CGFloat, t: CGFloat, topY: CGFloat)?
    #endif
    /// M3 v7: the Moon ramp (climbs to the raised Moon's crater, wire back down to the left inlane).
    private var moonRamp: TourRamp?
    /// M3 v14: the Saturn ramp (the Moon's mirror on the left flipper's ~72° band).
    private var saturnRamp: TourRamp?
    private var ramps: [TourRamp] { [moonRamp, saturnRamp].compactMap { $0 } }
    /// M3 v3: the top orbit gate's drawn flap (swings when a ball passes it going left).
    private var orbitGateFlap: SKShapeNode?
    // The ball save: once per player ball, on the plunger and for 10 s after launch.
    private var ballSaveUsed = false
    private var launchedAt: TimeInterval?
    private var wasOnPlunger = false

    // Input
    private var activeTouches: [UITouch: Control] = [:]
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
    private var cleanShotPrinted = -1                 // M10 r2 (DEBUG)
    /// M9 r6 (Aaron: the camera chased the ball and he missed the launch): liftoff holds play. `Pending` is set at
    /// the countdown's last hit and taken up at the next frame (after the physics has resolved that hit), then for
    /// `liftoffFreezeSeconds` the game clock, the physics and the flippers stand still while the show plays.
    private var liftoffFreezePending = false
    private var liftoffFreezeLeft: TimeInterval = 0
    private var frozenBalls: [(ball: TourBall, velocity: CGVector, spin: CGFloat)] = []
    private var frozenPhysicsSpeed: CGFloat = 1
    private let liftoffFocus = SKNode()           // what the camera looks at: between the pad and the window
    private static let liftoffFreezeSeconds: TimeInterval = 2.8
    private var liftoffFrozen: Bool { liftoffFreezeLeft > 0 }
    private var nextBallAt: TimeInterval?
    private var bannerClearAt: TimeInterval?

    #if DEBUG
    /// M2 v19: the Shot Lab robot (ShotLab.swift), as on Tables 02–05. Its own clock runs at the pass's physics speed.
    private var shotLab: ShotLab?
    private var shotLabTime: TimeInterval = 0
    /// M4 v1: the Play Lab (shared, PlayLab.swift): the run, when its next game starts.
    private var playLab: PlayLab?
    /// 2026-11-28 (Play Lab, playing with intent): what robotWanted() found lit, before its filler — PlayLabHost.playLabLit.
    var playLabLit: Set<String>? = nil
    private var playLabNextAt: TimeInterval?
    private var playLabStarting = false
    /// M4 v4: the Play Lab's watchdog — where each ball was last seen moving, and when.
    private var watchSpots: [ObjectIdentifier: (CGPoint, TimeInterval)] = [:]
    #endif
    /// The Play Lab robot's buttons (always false outside it).
    private var robotLeft = false
    private var robotRight = false
    #if DEBUG
    private var rulesLab: RulesLab?
    private var rulesHold = false
    private var rulesFreeRing = false        // Rules Lab: the skill ring's own draw, for its chance check
    #endif

    /// The menu: physics stopped, whole-table camera, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls(); kit.stopRoll(); kit.stopLoops() }
            #if DEBUG
            if isAttractMode { shotLab = nil }         // Menu stops the Shot Lab
            if isAttractMode { stopPlayLab(saving: true) }      // and the Play Lab (saving the games so far)
            #endif
            refreshCamera()
            if isAttractMode { startAttractShow() } else { stopAttractShow() }   // M7 v5
        }
    }

    var isGamePaused = false {
        didSet {
            // M8 v7b (Aaron: a ball held on a flipper was lost after pause → resume): a pause keeps the flipper
            // fingers that are still down — lifting one while paused still ends its touch — and only lets go of the
            // plunger and the gamepad.
            if isGamePaused { releaseNonTouchControls(); kit.stopRoll() } else { padAArmed = false }
            kit.holdLoops(isGamePaused)                     // S6: the bed pauses where it is
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    // Grey-box colours: cool steel-blue lines on deep-space navy.
    static let wallColor = SKColor(red: 0.62, green: 0.71, blue: 1.0, alpha: 1)
    static let floorColor = SKColor(red: 0.05, green: 0.07, blue: 0.14, alpha: 1)
    static let rocketColor = SKColor(red: 1.0, green: 0.32, blue: 0.28, alpha: 1)
    static let lampOnColor = SKColor(red: 0.45, green: 1.0, blue: 0.55, alpha: 1)
    static let lampOffColor = SKColor(red: 0.14, green: 0.28, blue: 0.18, alpha: 0.9)

    init(game: TourGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: TourTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: TourTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        buildTable()
        ArtDimming.install(in: self, z: -19.2)   // Settings: dim the table art
        addBuildTag()
        placeBallOnPlunger()
        refreshCamera()
        if isAttractMode { startAttractShow() }           // M7 v5: the menu was up before the table was built
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        refreshCamera()
    }

    private var effectiveCameraMode: CameraMode {
        #if DEBUG
        if shotLab != nil { return .topDown }
        #endif
        return isAttractMode ? .topDown : settings.cameraMode
    }

    /// M4 v6: the view reports where its score panel ends (screen points from the top); the camera keeps clear of it.
    func setHUDReserve(_ points: CGFloat) {
        guard abs(points - cameraRig.hudReserve) > 0.5 else { return }
        cameraRig.hudReserve = points
        refreshCamera()
    }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        addFloor()
        addFloorArt()
        if hasFloorArt {
            let s = TourSun()
            addChild(s)
            sun = s
        }
        addChild(flashers)
        addPlanetWindow()
        kit.preload(Self.spaceClips)                       // S4: decoded while the table builds, not mid-liftoff
        kit.preloadLoops(Self.bedLoops)                    // S6
        addWall(points: TourTableLayout.outerWall,
                friction: TourTableLayout.railFriction, restitution: TourTableLayout.railRestitution)
        addWall(points: TourTableLayout.leftLaneGuide)
        addWall(points: TourTableLayout.leftOutlaneWall)
        addWall(points: TourTableLayout.leftOutlanePostRail)
        addWall(points: TourTableLayout.rightOutlanePostRail)
        addWall(points: TourTableLayout.rightOutlaneWall)
        addWall(points: TourTableLayout.rightApron)
        addWall(points: TourTableLayout.rightLaneGuide)

        for s in [TourTableLayout.leftSling, TourTableLayout.rightSling] {
            let sling = TourSlingshot(top: s.top, corner: s.corner, tip: s.tip, artBaked: hasLowerArt,
                                      kickFrom: TourTableLayout.slingKickFrom, kickTo: TourTableLayout.slingKickTo)
            addChild(sling)
            slingshots.append(sling)
        }
        hitHaptic.prepare()

        leftFlipper = TourFlipper(side: .left, pivot: TourTableLayout.leftFlipperPivot)
        rightFlipper = TourFlipper(side: .right, pivot: TourTableLayout.rightFlipperPivot)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        for (i, x) in TourTableLayout.laneRolloverXs.enumerated() {
            let lane = TourRollover(letter: TourTableLayout.laneLetters[i], x: x)
            addChild(lane)
            rollovers.append(lane)
        }
        addLowerHalf()
        addOrbits()
        addTopLanes()
        addMoon()
        addSaturn()
        addKET()
        addPlungeFlap()
        addOrbitGate()
        addKickbackLamp()
        addRocketPost()
        addPlunger()
        addLaunchGate()
        addInsertLamps()
    }

    /// Milestone 2 (Concept C, v10): the rocket pad (blast door + Mission Control) at the back of the open centre, the ROCKET standups up the
    /// right wall, and the Mars bunker (sample bank in front of the rover scoop) on the left wall.
    private func addLowerHalf() {
        addWall(points: TourTableLayout.rocketPad)
        addWall(points: TourTableLayout.bunkerRoofFixed)
        addBunkerDoor()                                   // M11 r1: the roof's wall end opens for the rover
        addWall(points: TourTableLayout.bunkerFloor)
        // M4 v5: the bank is the solid alone (the outline is drawn, no edge chain). With both, a ball a hard shot put
        // halfway through the chain was pushed IN by the chain and OUT by the solid, and stuck there (Play Lab 19-56-14Z:
        // (47, 591), (52, 602)). The solid's faces are the outline's ('/' and roof; B is 0.1 pt off the line A–C).
        addWall(points: TourTableLayout.rocStructure, physics: false)
        addSolid(points: TourTableLayout.rocSolid)        // M4 v2: no ball can be trapped inside the bank
        addSolid(points: TourTableLayout.rocChamfer)      // 12-05: no inside corner under the R standup
        blastDoor = TourDropTarget(at: TourTableLayout.blastDoor, normal: -.pi / 2, label: "",
                                   size: TourTableLayout.blastDoorSize,
                                   color: SKColor(red: 0.72, green: 0.76, blue: 0.84, alpha: 1), art: "tour_blastdoor")
        addChild(blastDoor)
        for (i, w) in TourTableLayout.rocketWings.enumerated() {
            let wing = TourDropTarget(at: w.center, normal: w.normal, label: "", size: TourTableLayout.rocketWingSize,
                                      color: SKColor(red: 0.60, green: 0.64, blue: 0.72, alpha: 1),
                                      art: i == 0 ? "tour_wing_l" : "tour_wing_r")
            addChild(wing)
            blastWings.append(wing)
        }
        // M7 v1: the countdown inserts as lamps, numbered like the painting (1 at the bottom, 5 at the top); a hit
        // puts out the highest still lit.
        for (i, c) in TourTableLayout.countdownLamps.enumerated() {
            let lamp = TourLamp(at: c, shape: .round(radius: 7.2), color: SKColor(red: 1.0, green: 0.48, blue: 0.14,
                                alpha: 1), insert: "countdown", label: "\(i + 1)")
            addChild(lamp)
            countdownLampNodes.append(lamp)
        }
        // The rocket toy on the pad. It lifts off on the last countdown hit. M6 v7: a rendered sprite (tools/
        // tour_render_toys.py: in the table's oblique, its foot at the image centre, 6 px/pt, lit), with an engine
        // flame that burns during liftoff; the grey-box triangle if the art is missing.
        let rocket: SKNode
        if let image = UIImage(named: "tour_rocket") {
            let sprite = SKSpriteNode(texture: SKTexture(image: image))
            sprite.size = CGSize(width: image.size.width * image.scale / 6, height: image.size.height * image.scale / 6)
            if let n = UIImage(named: "tour_rocket_n") {
                sprite.normalTexture = SKTexture(image: n)
                sprite.lightingBitMask = TourLighting.spriteMask
            }
            let flame = SKShapeNode(ellipseIn: CGRect(x: -6.5, y: -32, width: 13, height: 35))
            flame.fillColor = SKColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 1)
            flame.strokeColor = .clear
            flame.blendMode = .add
            flame.alpha = 0
            flame.zPosition = -0.1
            let core = SKShapeNode(ellipseIn: CGRect(x: -3.2, y: -18, width: 6.4, height: 19))
            core.fillColor = SKColor(red: 1.0, green: 0.95, blue: 0.75, alpha: 1)
            core.strokeColor = .clear
            core.blendMode = .add
            flame.addChild(core)
            sprite.addChild(flame)
            rocketFlame = flame
            rocket = sprite
        } else {
            let rocketPath = CGMutablePath()
            rocketPath.move(to: CGPoint(x: 0, y: 36)); rocketPath.addLine(to: CGPoint(x: 11, y: -8))
            rocketPath.addLine(to: CGPoint(x: -11, y: -8)); rocketPath.closeSubpath()
            let shape = SKShapeNode(path: rocketPath)
            shape.fillColor = SKColor(red: 0.90, green: 0.92, blue: 0.96, alpha: 1)
            shape.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.2, alpha: 1)
            shape.lineWidth = 1.5
            rocket = shape
        }
        rocket.position = TourTableLayout.rocketToy
        rocket.zPosition = 25
        let rocketArt = SKNode()                   // M5 v4: parallax holder (the liftoff still moves the rocket itself)
        addChild(rocketArt)
        parallax.add(rocketArt, anchor: TourTableLayout.rocketToy, height: 30)
        rocketArt.addChild(rocket)
        rocketToy = rocket
        showCountdown()
        for (i, c) in TourTableLayout.sampleCenters.enumerated() {
            let t = TourDropTarget(at: c, normal: TourTableLayout.sampleNormal, label: "\(i + 1)",
                                   color: SKColor(red: 0.90, green: 0.42, blue: 0.29, alpha: 1), art: "tour_drop_sample",
                                   glow: SKColor(red: 1.0, green: 0.55, blue: 0.25, alpha: 1))
            addChild(t)
            sampleBank.append(t)
        }
        for (i, c) in TourTableLayout.rocketCenters.enumerated() {
            let s = TourStandup(at: c, normal: TourTableLayout.rocketNormal, label: TourTableLayout.rocketLabels[i],
                                art: "tour_standup_roc")
            addChild(s)
            rocketStandups.append(s)
        }
        missionScoop = TourScoop(at: TourTableLayout.missionScoop, ejectVelocity: TourTableLayout.missionEject,
                                 points: TourPoints.missionControl)
        roverScoop = TourScoop(at: TourTableLayout.roverScoop, ejectVelocity: TourTableLayout.roverEject,
                               points: TourPoints.rover)
        addChild(missionScoop)
        addChild(roverScoop)
    }

    /// Milestone 3 v1: the two orbit lanes' inner walls (smooth rails, like the outer wall, so a ball keeps its speed
    /// round the top) and a spinner across each lane above its mouth.
    private func addOrbits() {
        for inner in [TourTableLayout.leftOrbitInner, TourTableLayout.rightOrbitInner] {
            addWall(points: inner, friction: TourTableLayout.railFriction, restitution: TourTableLayout.railRestitution)
        }
        for line in [TourTableLayout.leftSpinnerLine, TourTableLayout.rightSpinnerLine] {
            let s = TourSpinner(from: line.a, to: line.b)
            addChild(s)
            spinners.append(s)
        }
    }

    /// Milestone 3 v2: the S-T-A-R lanes (five short posts, a rollover with its lamp in each lane) and the bumper nest.
    private func addTopLanes() {
        for x in TourTableLayout.starPostXs {
            addWall(points: [CGPoint(x: x, y: TourTableLayout.starPostBottom), CGPoint(x: x, y: TourTableLayout.starPostTop)])
        }
        for (i, x) in TourTableLayout.starLaneXs.enumerated() {
            let lane = TourRollover(letter: TourTableLayout.starLetters[i], x: x, y: TourTableLayout.starRolloverY,
                                    lampDy: TourTableLayout.starLampY - TourTableLayout.starRolloverY)
            addChild(lane)
            starLanes.append(lane)
        }
        for c in TourTableLayout.bumperCenters {
            let b = TourBumper(at: c)
            addChild(b)
            bumpers.append(b)
            parallax.add(b.art, anchor: c, height: 20)    // M5 v4: the cap slides; the body stays
        }
        #if DEBUG
        // M5 v6: launch with `-tourLights steady` (or off) to start in a lighting test mode (Simulator screenshots).
        switch UserDefaults.standard.string(forKey: "tourLights") {
        case "steady": TourLighting.mode = 1
        case "off": TourLighting.mode = 2
        default: break
        }
        applyLightingMode()
        if ProcessInfo.processInfo.arguments.contains("-tourShots") {       // M7 v3: fill the arrow ladders
            var k = 0
            let order = ["moon", "saturn", "leftOrbit", "rightOrbit", "rocket"]
            run(.sequence([.wait(forDuration: 2), .repeatForever(.sequence([.run { [weak self] in
                self?.shotMade(order[k % order.count]); k += 1
            }, .wait(forDuration: 0.4)]))]))
        }
        if ProcessInfo.processInfo.arguments.contains("-tourSun") {         // M6 v12: S-T-A-R levels 0…4, a flare
            var lit = 0
            run(.sequence([.wait(forDuration: 2), .repeatForever(.sequence([.run { [weak self] in
                lit = (lit + 1) % 5
                self?.sun?.setLevel(lit)
                if lit == 4 { self?.sun?.flare() }
            }, .wait(forDuration: 1.5)]))]))
        }
        if ProcessInfo.processInfo.arguments.contains("-tourModes") {      // M8 v1: walk the tour (start, shots)
            run(.sequence([.wait(forDuration: 3), .repeatForever(.sequence([
                .run { [weak self] in
                    guard let self else { return }
                    guard self.modes.active != nil else { self.startNextStop(); return }
                    guard let step = self.modes.debugStepName() else { return }
                    switch step.kind {
                    case "event": self.modeEvent(step.name)
                    case "spin": self.modeEvent("spin", amount: 10)
                    case "bumper": self.modeEvent("bumper", amount: 4)
                    case "reveal": if let r = self.rocketStandups.first { self.hitStandup(r) }
                    default: self.modeShot(step.name)
                    }
                }, .wait(forDuration: 2.2)]))]))
        }
        if ProcessInfo.processInfo.arguments.contains("-tourPlanets") {     // M6 v11: flip through the window's stops
            run(.sequence([.wait(forDuration: 2), .repeatForever(.sequence([
                .run { [weak self] in self?.nextTourStop() }, .wait(forDuration: 2.5)]))]))
        }
        if ProcessInfo.processInfo.arguments.contains("-tourLiftoff") {     // M6 v7c: watch the liftoff show
            run(.sequence([.wait(forDuration: 3), .repeatForever(.sequence([
                .run { [weak self] in self?.playLiftoff() }, .wait(forDuration: 9)]))]))
        }
        #endif
    }

    #if DEBUG
    /// M10 r3: `-playlab grandtour -tourCleanShot -tourPose <name>` (TourTableView) — the table posed for a How to Play
    /// goal picture (tools/tour_howto_goals.py): no ball, the rules' lamps for that goal, then the scene pauses 1.8 s
    /// later so effects have settled. Prints `TOURPOSE <name> lit <shots>` for the script's shot paths.
    func debugPose(_ name: String) {
        for b in balls { removeBall(b) }
        switch name {
        case "liftoff": break
        case "mission":
            countdownLeft = 0
            blastDoor.drop()
            showCountdown()
            updateShotArrows()
        case "saves":
            setRocketPost(up: true)
            setKickbackLit(true)
        case "lanes":
            for (i, l) in rollovers.enumerated() { l.isLit = i != 1; l.lamp?.isOn = l.isLit }
            for (i, l) in starLanes.enumerated() { l.isLit = i != 2; l.lamp?.isOn = l.isLit }
            sun?.setLevel(3)
        case "pluto":
            modes.debugLightPluto()
            startNextStop()
        case "marsrover":                                    // M11: Mars Recon's second step — samples down, rover lit
            modes.debugSkip(to: "mars")
            startNextStop()
            sampleBank.forEach { $0.drop() }
            roverLit = true
            modeEvent("samples")
            updateBunkerDoor()
            updateShotArrows()
        default:
            modes.debugSkip(to: name)
            startNextStop()
            switch name {
            case "venus": if let r = rocketStandups.first { hitStandup(r) }
            case "jupiter": modeEvent("spin", amount: 30)
            case "neptune": modeEvent("spin", amount: 40)
            case "sun":
                for shot in modes.lit.sorted().prefix(2) { modeShot(shot) }
            default: break
            }
        }
        print("TOURPOSE \(name) lit \(modes.lit.sorted().joined(separator: ","))")
        run(.sequence([.wait(forDuration: 1.8), .run { [weak self] in self?.isPaused = true }]))
    }
    #endif

    /// M3 v11: K-E-T, the second half of R-O-C-K-E-T (rocketStandups 3–5), on its backboard right of the rocket.
    private func addKET() {
        addWall(points: TourTableLayout.ketBackboard)
        for (i, c) in TourTableLayout.ketCenters.enumerated() {
            let s = TourStandup(at: c, normal: TourTableLayout.ketNormal, label: TourTableLayout.rocketLabels[3 + i],
                                art: "tour_standup_ket")
            addChild(s)
            rocketStandups.append(s)
        }
    }

    /// M3 v7: the Moon ramp (TourRamp, Monsoon's) and the raised Moon round its crater turn (grey box: a disc at the ramp's
    /// top height, drawn over the floor so floor balls pass under it, and the crater ring where the ball pauses).
    private func addMoon() {
        let ramp = TourRamp(path: TourTableLayout.moonRampPath, apexDistance: TourTableLayout.moonApexDistance,
                            mouthHalfWidth: TourTableLayout.moonMouthHalfWidth, halfWidth: TourTableLayout.moonHalfWidth,
                            flareLength: TourTableLayout.moonFlareLength, postLength: 0,
                            lowLength: TourTableLayout.moonLowLength, artBaked: hasRampArt("moon"))
        addChild(ramp)
        moonRamp = ramp
        addRampArt("moon", ramp: ramp)
        let lift = TourTableLayout.rampTopHeight * TourTableLayout.oblique
        let moon = SKShapeNode(circleOfRadius: TourTableLayout.moonRadius)
        moon.position = CGPoint(x: TourTableLayout.moonCenter.x, y: TourTableLayout.moonCenter.y + lift)
        // M5 v7 (the plan's fourth 3D trick, a tall see-through piece): the Moon is a raised CLEAR plastic playfield —
        // a faint printed lunar tint, a frosted edge, a gleam — so a floor ball rolling beneath it stays in view;
        // its shadow lies on the floor below and three chrome posts hold it up.
        moon.fillColor = SKColor(red: 0.66, green: 0.72, blue: 0.84, alpha: 0.26)
        moon.strokeColor = SKColor(red: 0.90, green: 0.95, blue: 1.0, alpha: 0.85)
        moon.lineWidth = 2.6
        let gleam = SKShapeNode(circleOfRadius: TourTableLayout.moonRadius * 0.62)
        gleam.position = CGPoint(x: -TourTableLayout.moonRadius * 0.22, y: TourTableLayout.moonRadius * 0.22)
        gleam.fillColor = SKColor(white: 1, alpha: 0.07)
        gleam.strokeColor = .clear
        moon.addChild(gleam)
        let frost = SKShapeNode(circleOfRadius: TourTableLayout.moonRadius - 4)
        frost.fillColor = .clear
        frost.strokeColor = SKColor(white: 1, alpha: 0.16)
        frost.lineWidth = 6
        moon.addChild(frost)
        let moonShadow = SKShapeNode(circleOfRadius: TourTableLayout.moonRadius)   // on the floor: no parallax
        let sh = TourTableLayout.rampTopHeight
        moonShadow.position = CGPoint(x: TourTableLayout.moonCenter.x + sh * 0.30, y: TourTableLayout.moonCenter.y - sh * 0.22)
        moonShadow.fillColor = SKColor(white: 0, alpha: 0.24)
        moonShadow.strokeColor = .clear
        moonShadow.zPosition = -17.95
        addChild(moonShadow)
        let posts = CGMutablePath()                 // chrome posts, floor to platform, seen at the table's lean
        for a in [CGFloat(1.15), 2.95, 4.75] {
            let f = CGPoint(x: TourTableLayout.moonCenter.x + cos(a) * TourTableLayout.moonRadius * 0.78,
                            y: TourTableLayout.moonCenter.y + sin(a) * TourTableLayout.moonRadius * 0.78)
            posts.move(to: f); posts.addLine(to: CGPoint(x: f.x, y: f.y + lift))
        }
        let postArt = SKNode()                      // half the platform's height: the posts span floor to top
        addChild(postArt)
        parallax.add(postArt, anchor: TourTableLayout.moonCenter, height: TourTableLayout.rampTopHeight / 2)
        // M8 v7b (Aaron: "what is the white line at the bottom of the moon?"): each post reads as a chrome cylinder —
        // a dark edge, a steel body, a darker right side and a bright left highlight — standing in a chrome foot on the
        // floor, with a collar where it meets the platform.
        let rightSide = CGMutablePath(), highlight = CGMutablePath()
        for a in [CGFloat(1.15), 2.95, 4.75] {
            let f = CGPoint(x: TourTableLayout.moonCenter.x + cos(a) * TourTableLayout.moonRadius * 0.78,
                            y: TourTableLayout.moonCenter.y + sin(a) * TourTableLayout.moonRadius * 0.78)
            rightSide.move(to: CGPoint(x: f.x + 1.1, y: f.y + 1)); rightSide.addLine(to: CGPoint(x: f.x + 1.1, y: f.y + lift - 1))
            highlight.move(to: CGPoint(x: f.x - 1.0, y: f.y + 2)); highlight.addLine(to: CGPoint(x: f.x - 1.0, y: f.y + lift - 2))
            for (rx, ry, fill, stroke, z) in [(CGFloat(6.5), CGFloat(3.0), SKColor(white: 0, alpha: 0.45), SKColor.clear, CGFloat(-17.92)),
                                             (4.6, 2.2, SKColor(red: 0.55, green: 0.58, blue: 0.64, alpha: 1),
                                              SKColor(red: 0.90, green: 0.92, blue: 0.96, alpha: 1), -17.91)] {
                let foot = SKShapeNode(ellipseOf: CGSize(width: rx * 2, height: ry * 2))   // on the floor: no parallax
                foot.position = CGPoint(x: f.x + (z < -17.915 ? 1.2 : 0), y: f.y - (z < -17.915 ? 0.8 : 0))
                foot.fillColor = fill; foot.strokeColor = stroke; foot.lineWidth = 0.8; foot.zPosition = z
                addChild(foot)
            }
            let collar = SKShapeNode(ellipseOf: CGSize(width: 7, height: 3))
            collar.position = CGPoint(x: f.x, y: f.y + lift - 1)
            collar.fillColor = SKColor(red: 0.62, green: 0.65, blue: 0.71, alpha: 1)
            collar.strokeColor = SKColor(red: 0.12, green: 0.12, blue: 0.16, alpha: 0.8)
            collar.lineWidth = 0.6; collar.zPosition = 19.34
            postArt.addChild(collar)
        }
        for (path, w, c, z) in [(posts as CGPath, CGFloat(5.6), SKColor(red: 0.04, green: 0.04, blue: 0.08, alpha: 0.75), CGFloat(19.30)),
                                (posts, 4.2, SKColor(red: 0.58, green: 0.61, blue: 0.68, alpha: 1), 19.31),
                                (rightSide, 1.6, SKColor(red: 0.30, green: 0.32, blue: 0.38, alpha: 1), 19.32),
                                (highlight, 1.1, SKColor(white: 1, alpha: 0.9), 19.33)] {
            let p = SKShapeNode(path: path)
            p.strokeColor = c; p.lineWidth = w; p.lineCap = .butt; p.zPosition = z
            postArt.addChild(p)
        }
        moon.zPosition = 19.5                      // over floor balls (z 10), under the ramp's art (20+)
        let moonArt = SKNode()                     // M5 v4: the Moon and its crater slide together (parallax)
        addChild(moonArt)
        parallax.add(moonArt, anchor: TourTableLayout.moonCenter, height: TourTableLayout.rampTopHeight)
        // M6 v8: the painted Moon (clear plastic print, its crater cup painted in) replaces the grey-box disc,
        // label and crater ring.
        if let art = planetSprite("tour_moon") {
            art.position = moon.position
            art.zPosition = moon.zPosition
            moonArt.addChild(art)
            return
        }
        moonArt.addChild(moon)
        let label = SKLabelNode(text: "MOON")
        label.fontName = "Menlo-Bold"; label.fontSize = 11
        label.fontColor = SKColor(white: 1, alpha: 0.8)
        label.position = CGPoint(x: -8, y: -20)
        moon.addChild(label)
        let (c, _) = ramp.path.sample(at: TourTableLayout.moonApexDistance + TourTableLayout.rampMadeAfterApex)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-tourDumpWalls") { print("TOURCRATER moon \(c.x),\(c.y)") }
        #endif
        let crater = SKShapeNode(circleOfRadius: 13)
        crater.position = CGPoint(x: c.x, y: c.y + lift)
        crater.fillColor = SKColor(white: 0.18, alpha: 0.9)
        crater.strokeColor = SKColor(white: 0.75, alpha: 0.9)
        crater.lineWidth = 1.5
        crater.zPosition = 19.6
        moonArt.addChild(crater)
    }

    /// M6 v9: the ramps rendered in Blender (tools/tour_render_ramps.py, from the game's own ramp geometry via
    /// -tourDumpWalls): the ramp itself at z 20 (over floor balls, under a ball riding it at 30) and what lies on the
    /// floor (its shadow, the entrance flap, the posts' feet) at z −17.95. Both images cover the same world rect
    /// (the script's RECT lines), 3 px/pt. With them in, TourRamp builds only the physics (`artBaked`).
    private static let rampArtRects: [String: CGRect] = [
        "moon": CGRect(x: 43, y: 420, width: 211, height: 601),
        "saturn": CGRect(x: 383, y: 420, width: 188, height: 592),
    ]

    private func hasRampArt(_ name: String) -> Bool {
        UIImage(named: "tour_ramp_" + name) != nil && UIImage(named: "tour_ramp_" + name + "_lo") != nil
    }

    private func addRampArt(_ name: String, ramp: TourRamp) {
        guard hasRampArt(name), let rect = Self.rampArtRects[name] else { return }
        let heightAt = Self.rampHeightField(ramp)
        for (suffix, z) in [("", CGFloat(20)), ("_lo", CGFloat(-17.95))] {
            let texture = SKTexture(imageNamed: "tour_ramp_" + name + suffix)
            texture.preload { }
            let sprite = SKSpriteNode(texture: texture, size: rect.size)
            sprite.position = CGPoint(x: rect.midX, y: rect.midY)
            sprite.zPosition = z
            addChild(sprite)
            if suffix.isEmpty { parallax.addWarped(sprite, rect: rect, heightAt: heightAt) }   // M9 r1; _lo is floor
        }
    }

    /// M9 r1: the ramp's height under a point of its picture. The picture is drawn obliquely (a point h up shows
    /// h × oblique higher), so the centreline is compared where it is drawn; nearby points are blended so the
    /// warp stays smooth, and away from the ramp the nearest point's height carries on (only clear pixels there).
    private static func rampHeightField(_ ramp: TourRamp) -> (CGPoint) -> CGFloat {
        let pts = ramp.path.points
        let hs = ramp.path.distances.map { ramp.heightAlong($0) }
        let drawn = zip(pts, hs).map { CGPoint(x: $0.x, y: $0.y + $1 * TourTableLayout.oblique) }
        return { q in
            var wSum: CGFloat = 0, hSum: CGFloat = 0
            var best = CGFloat.greatestFiniteMagnitude, bestH: CGFloat = 0
            for (i, d) in drawn.enumerated() {
                let dd = (d.x - q.x) * (d.x - q.x) + (d.y - q.y) * (d.y - q.y)
                if dd < best { best = dd; bestH = hs[i] }
                if dd < 40 * 40 { let w = 1 / (dd + 25); wSum += w; hSum += w * hs[i] }
            }
            return wSum > 0 ? hSum / wSum : bestH
        }
    }

    /// M6 v8: a painted platform (tools/tour_paint_planets.py: 6 px/pt, centred on the platform), lit by the table's
    /// lights, with its normal map if it has one (Saturn's sphere; the Moon is a flat print).
    private func planetSprite(_ name: String) -> SKSpriteNode? {
        guard let image = UIImage(named: name) else { return nil }
        let sprite = SKSpriteNode(texture: SKTexture(image: image))
        sprite.size = CGSize(width: image.size.width * image.scale / 6, height: image.size.height * image.scale / 6)
        if let n = UIImage(named: name + "_n") { sprite.normalTexture = SKTexture(image: n) }
        sprite.lightingBitMask = TourLighting.spriteMask
        return sprite
    }

    /// M3 v14: the Saturn ramp and the raised Saturn (grey box: a tan planet with a ring) round its crater turn.
    private func addSaturn() {
        let ramp = TourRamp(path: TourTableLayout.saturnRampPath, apexDistance: TourTableLayout.saturnApexDistance,
                            mouthHalfWidth: TourTableLayout.moonMouthHalfWidth, halfWidth: TourTableLayout.moonHalfWidth,
                            flareLength: TourTableLayout.moonFlareLength, postLength: 0,
                            lowLength: TourTableLayout.moonLowLength, artBaked: hasRampArt("saturn"))
        addChild(ramp)
        saturnRamp = ramp
        addRampArt("saturn", ramp: ramp)
        let lift = TourTableLayout.rampTopHeight * TourTableLayout.oblique
        let at = CGPoint(x: TourTableLayout.saturnCenter.x, y: TourTableLayout.saturnCenter.y + lift)
        let ring = SKShapeNode(ellipseOf: CGSize(width: TourTableLayout.saturnRadius * 2.7, height: TourTableLayout.saturnRadius * 0.9))
        ring.position = at
        ring.zRotation = -0.35
        ring.fillColor = .clear
        ring.strokeColor = SKColor(red: 0.95, green: 0.85, blue: 0.62, alpha: 0.85)
        ring.lineWidth = 4
        ring.zPosition = 19.55
        let saturnArt = SKNode()                   // M5 v4: Saturn, its ring and crater slide together (parallax)
        addChild(saturnArt)
        parallax.add(saturnArt, anchor: TourTableLayout.saturnCenter, height: TourTableLayout.rampTopHeight)
        // M6 v8: the painted Saturn (banded planet, ring in front below / behind above, crater cup painted in).
        if let art = planetSprite("tour_saturn") {
            art.position = at
            art.zPosition = 19.5
            saturnArt.addChild(art)
            return
        }
        saturnArt.addChild(ring)
        let planet = SKShapeNode(circleOfRadius: TourTableLayout.saturnRadius)
        planet.position = at
        planet.fillColor = SKColor(red: 0.62, green: 0.50, blue: 0.30, alpha: 0.92)
        planet.strokeColor = SKColor(red: 0.95, green: 0.85, blue: 0.62, alpha: 0.9)
        planet.lineWidth = 2
        planet.zPosition = 19.5
        saturnArt.addChild(planet)
        let label = SKLabelNode(text: "SATURN")
        label.fontName = "Menlo-Bold"; label.fontSize = 10
        label.fontColor = SKColor(white: 1, alpha: 0.8)
        label.position = CGPoint(x: 6, y: -24)
        planet.addChild(label)
        let (c, _) = ramp.path.sample(at: TourTableLayout.saturnApexDistance + TourTableLayout.rampMadeAfterApex)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-tourDumpWalls") { print("TOURCRATER saturn \(c.x),\(c.y)") }
        #endif
        let crater = SKShapeNode(circleOfRadius: 13)
        crater.position = CGPoint(x: c.x, y: c.y + lift)
        crater.fillColor = SKColor(white: 0.18, alpha: 0.9)
        crater.strokeColor = SKColor(white: 0.75, alpha: 0.9)
        crater.lineWidth = 1.5
        crater.zPosition = 19.6
        saturnArt.addChild(crater)
    }

    /// M3 v3: the plunge flap, a shallow blade hanging from the arch at the top right. Its edge is in the `diverter`
    /// category, which only the served ball (`isPlunge`) has in its collision mask; drawn bright while a plunge is up.
    private func addPlungeFlap() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-tourDumpWalls") {
            print("TOURHOOK " + TourTableLayout.plungeHook.map { "\($0.x),\($0.y)" }.joined(separator: ";"))
        }
        #endif
        let path = CGMutablePath()
        path.addLines(between: TourTableLayout.plungeHook)
        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = TourPhysicsCategory.diverter
        body.collisionBitMask = TourPhysicsCategory.ball
        let holder = SKNode()
        holder.physicsBody = body
        addChild(holder)
        let blade = SKShapeNode(path: path)
        blade.strokeColor = SKColor(white: 0.85, alpha: 1)
        blade.lineWidth = 4
        blade.lineCap = .round
        blade.zPosition = 2
        blade.alpha = 0.3
        addChild(blade)
        plungeFlap = blade
    }

    /// M3 v3: the top orbit gate (one-way: solid per ball, only for a ball moving right that isn't the plunge).
    private func addOrbitGate() {
        let a = TourTableLayout.orbitGateTop, b = TourTableLayout.orbitGateBottom
        let body = SKPhysicsBody(edgeFrom: a, to: b)
        body.friction = 0.1
        body.restitution = 0.1
        body.categoryBitMask = TourPhysicsCategory.orbitGate
        body.collisionBitMask = TourPhysicsCategory.ball
        let holder = SKNode()
        holder.physicsBody = body
        addChild(holder)
        // The drawn flap hangs from its hinge on the arch.
        let flap = SKShapeNode(rect: CGRect(x: -2.5, y: -(a.y - b.y), width: 5, height: a.y - b.y), cornerRadius: 2)
        flap.position = a
        flap.fillColor = SKColor(white: 0.82, alpha: 1)
        flap.strokeColor = SKColor(white: 0.25, alpha: 1)
        flap.lineWidth = 1
        flap.zPosition = 2
        addChild(flap)
        orbitGateFlap = flap
    }

    /// The playfield floor inside the outer wall.
    /// M6 v1: the printed playfield — the two approved floor paintings (tools/tour_floor_art.py: lower y −75…700, upper
    /// 640…1340, the upper fading into the lower over their overlap), trimmed to the outer wall, over the grey floor and
    /// under everything else (the planet window, lamps and parts draw above). The hardware stays grey box until its bake.
    private func addFloorArt() {
        // M6 v3: the lower table's Blender bake (tools/tour_bake_lower.py … game → tour_bake_art.py) — floor painting under
        // its clear coat, the cabinet, chrome walls, rails and posts, sling plastics, the R-O-C hull, the Mars bunker,
        // aprons — at z −19.4, over the grey wall lines (−19.5) it replaces; its top 30 pt fade onto the upper painting.
        // With it, the plain lower floor painting isn't drawn (it would only be overdraw underneath).
        hasLowerArt = UIImage(named: "tour_lower") != nil
        let lowerRect = CGRect(x: -40, y: -75, width: 680, height: 775)
        // M6 v4: the upper table's bake (tools/tour_bake_upper.py, from the game's own walls via -tourDumpWalls) at z −19.45,
        // under the lower bake's fading top edge and over the grey walls; the plain upper painting then isn't drawn.
        let hasUpperArt = UIImage(named: "tour_upper") != nil
        let upperRect = CGRect(x: -40, y: 640, width: 680, height: 700)
        for (name, rect, z) in [("tour_lower", lowerRect, CGFloat(-19.4)),
                                ("tour_upper", upperRect, CGFloat(-19.45)),
                                ("tour_floor_lower", lowerRect, CGFloat(-19.6)),
                                ("tour_floor_upper", upperRect, CGFloat(-19.55))] {
            if name == "tour_floor_lower" && hasLowerArt { continue }
            if name == "tour_floor_upper" && hasUpperArt { continue }
            guard UIImage(named: name) != nil else { continue }
            // M6 v2 (Aaron: iPhone low 104 with v1): the texture goes to the GPU now, not on first sight mid-play.
            let texture = SKTexture(imageNamed: name)
            texture.preload { }
            let art = SKSpriteNode(texture: texture)
            art.size = rect.size
            art.position = CGPoint(x: rect.midX, y: rect.midY)
            art.zPosition = z
            addChild(art)
            hasFloorArt = true
        }
        // M6 v2: the grey floor under the paintings only cost fill (every pixel drawn twice): gone once art is in.
        if hasFloorArt { greyFloor?.removeFromParent(); greyFloor = nil }
    }
    private var hasFloorArt = false
    /// M6 v3: the lower hardware is baked into the art (the slings then draw only their kick flash).
    private var hasLowerArt = false
    private var greyFloor: SKShapeNode?
    /// M6 v11: the window's planet is the tour's current stop; a finished R-O-C-K-E-T or a made ramp flies to the next.
    private var planetWindow: TourPlanetWindow?
    /// M6 v12: the Sun's light over the upper painting (brighter per lit S-T-A-R letter, a flare on S-T-A-R).
    private var sun: TourSun?
    /// M7 v4: GI (a veil that drops the table dark) and flashers (bursts of coloured light) for the big moments.
    private let flashers = TourFlashers()

    /// DEBUG `-tourPlanets`: steps the window through its pictures.
    private func nextTourStop() {
        guard let w = planetWindow else { return }
        w.show(w.stop + 1)
    }

    // MARK: - M8 v1: the tour loop

    private let modes = TourModes()
    /// Liftoffs this game: each one makes the next countdown one hit longer (5, 6, 7 … 9).
    private var launches = 0
    private var modeStatusSecond = -1
    /// M8 v3: the stop clock's last tick, and a ball save given when a stop's ball is kicked out of Mission Control.
    private var lastModeTick: TimeInterval = 0
    private var stopSaveUntil: TimeInterval = -1
    private static let stopSaveSeconds: TimeInterval = 6
    /// M8 v4: Moonshot — the next Moon hold is a lock; the multiball; its jackpot; its ball save.
    private var lockNextHold = false
    private var moonMultiball = false
    /// M8 v6: Sun Slingshot's 3-ball multiball.
    private var sunMultiball = false
    private var anyMultiball: Bool { moonMultiball || sunMultiball }
    /// M8 v7: combos (a different shot within comboWindow of the last), the end-of-ball bonus, the extra ball.
    private var comboLast: String?
    private var comboAt: TimeInterval = -100
    private var comboLinks = 0
    private var comboUntil: TimeInterval?
    private static let comboWindow: TimeInterval = 4
    private var planetsVisitedThisGame = 0
    private var ballShots = 0
    private var extraBallLit = false
    private var extraBallGiven = false
    private var jackpotValue = TourPoints.jackpot
    private var multiballSaveUntil: TimeInterval = -1
    private static let multiballSaveSeconds: TimeInterval = 10

    private var launchHits: Int { min(9, TourTableLayout.countdownHits + launches) }

    /// Mission Control: the next stop on the tour starts.
    private func startNextStop() {
        guard !sunMultiball else { return }                 // M8 v6: no new stop during the finale's multiball
        guard let s = modes.start(now: gameTime) else { return }
        lastModeTick = gameTime
        if s.planet != "sun" { kitClip("tour_sfx_stopStart", rate: Self.stopPitch[s.planet] ?? 1) }   // S5
        labMark("stopStarted")
        planetWindow?.show(planet: s.planet)
        planetWindow?.startEffect(for: s.planet)           // M9 r3
        switch s.kind {                                     // M8 v2: each stop says what it wants
        case .mercury: showBanner("\(s.title) · HIT BOTH LIT SHOTS")
        case .venus: showBanner("\(s.title) · HIT R-O-C-K-E-T TO SEE")
        case .mars:
            sampleBank.forEach { $0.raise() }                // a fresh bank: drop all three, then the rover
            sampleResetAt = nil
            roverLit = false
            showBanner("\(s.title) · ORBITS DROP THE SAMPLES")
        case .moonshot: showBanner("\(s.title) · SHOOT THE MOON TO LOCK")
        case .jupiter: showBanner("\(s.title) · SPIN THE ORBITS")
        case .ringRunner: showBanner("\(s.title) · 3 SATURNS · MOON KEEPS THE RING")
        case .uranus: showBanner("\(s.title) · LEFT, RIGHT, LEFT…")
        case .neptune: showBanner("\(s.title) · SPIN TO DIVE")
        case .sun: startSunMultiball()
        case .pluto: showBanner("PLUTO · BOTH ORBITS, THEN SATURN")   // M8 v9
        case .shots: showBanner("\(s.title) · \(s.need) SHOTS")
        }
        flashers.flash(s.planet == "moon" ? "moon" : s.planet == "saturn" ? "saturn" : "rocket", times: 4)
        modeStatusSecond = -1
        updateModeStatus()
        updatePlanetArc()
        updateShotArrows()
        showCountdown()
    }

    /// A shot was made: progress on the running stop, or its finish.
    private func modeShot(_ name: String) { applyMode(modes.shot(name)) }

    /// M8 v2: Mars's steps ("samples", "rover").
    private func modeEvent(_ name: String, amount: Int = 1) { applyMode(modes.event(name, amount: amount)) }

    private func applyMode(_ result: TourModes.Result) {
        switch result {
        case .none:
            return
        case .counting:                                      // M8 v5: a spin / bumper toward a step
            if let s = modes.active {                        // M9 r4
                planetWindow?.effectProgress(s.planet, made: modes.made, count: modes.count)
            }
            if case .ringRunner? = modes.active?.kind {      // M11 r4: a Moon ramp renewed the chain
                showBanner("RING SPINNING · \(modes.stepText)")
                flashers.flash("saturn", times: 2)
            }
            updateModeStatus(force: true)
        case .progress:
            game.add(TourPoints.modeShot)
            if let s = modes.active { planetWindow?.effectStep(s.planet, made: modes.made) }   // M9 r4
            if let s = modes.active { showBanner("\(s.title) · \(modes.stepText)") }
            if case .sun? = modes.active?.kind {             // M8 v6: a floor jackpot, then the super
                let v = TourPoints.sunJackpot * modes.tourNumber
                game.add(v)
                kitClip("tour_sfx_jackpot")                    // S5
                showBanner(modes.made < 4 ? "SUN JACKPOT \(v.formatted())" : "SUPER JACKPOT LIT · MISSION CONTROL")
                solarWind(waves: modes.made < 4 ? 1 : 2)        // M9 r5
                flashers.flashAll(times: 2)
                if modes.made == 4 {
                    blastDoor.drop()
                    flashers.flash("rocket", times: 8, gap: 0.18)
                }
            }
            if case .moonshot? = modes.active?.kind {        // M8 v4
                if modes.made == 1 {
                    lockNextHold = true
                    planetWindow?.ring(SKColor(white: 0.9, alpha: 1))   // M9 r3: moon dust
                    showBanner("BALL LOCKED · LOCK 2")
                } else if modes.made == 2 {
                    startMoonMultiball()
                }
            }
            updateModeStatus(force: true)
            updateShotArrows()
        case .complete(let s):
            planetWindow?.celebrate()                        // M9 r3
            let isPluto = s.planet == TourModes.pluto.planet   // M8 v9: the hidden stop's one-off award
            game.add(isPluto ? TourPoints.plutoAward : TourPoints.modeComplete * modes.tourNumber)
            bigHaptic.impactOccurred()
            flashers.giOut(for: 1.2)
            flashers.flashAll(times: 4)
            labMark(s.planet + "Visited")
            planetsVisitedThisGame += 1                      // M8 v7
            kitClip(s.planet == "sun" ? "tour_sfx_superJackpot" : "tour_sfx_visited")   // S5
            if s.planet == "sun" {                           // M8 v6: the super jackpot
                game.add(TourPoints.superJackpot * modes.tourNumber)
                sun?.flare()
                flashers.giOut(for: 2.5)
                flashers.flashAll(times: 6)
                grandFinale()                                // M9 r5
            }
            if s.planet == "moon" { showBanner("JACKPOT · MOON VISITED") }
            if modes.finishTourIfDone() {
                showBanner("SUPER JACKPOT · TOUR \(modes.tourNumber) BEGINS")
                planetWindow?.show(planet: "pluto")       // M8 v9: a glimpse of the hidden stop, lit for this ball
            } else if isPluto {
                showBanner("PLUTO STILL COUNTS · \(TourPoints.plutoAward.formatted())")
                flashers.giOut(for: 2.0)
                planetWindow?.show(planet: "earth")
            } else {
                if s.planet != "moon" { showBanner("\(s.planet.uppercased()) VISITED") }
            }
            endModeLamps()
        }
    }

    // MARK: M8 v4: Moonshot

    /// The second lock: the ball making the ramp rolls on, and the locked one comes back out of Mission Control.
    private func startMoonMultiball() {
        moonMultiball = true
        jackpotValue = TourPoints.jackpot
        multiballSaveUntil = gameTime + Self.multiballSaveSeconds
        showBanner("MOONSHOT MULTIBALL")
        planetWindow?.ring(SKColor(white: 0.95, alpha: 1))     // M9 r3
        bigHaptic.impactOccurred()
        flashers.giOut(for: 1.5)
        flashers.flash("moon", times: 6, gap: 0.15)
        serveFromMissionControl(after: 1.2)
        updateShotArrows()
    }

    /// A ball appears held in Mission Control and is kicked out like any other (through the subway to the left inlane).
    private func serveFromMissionControl(after delay: TimeInterval) {
        guard let scoop = missionScoop else { return }
        let ball = TourBall(at: scoop.position)
        addChild(ball)
        balls.append(ball)
        ball.heldIn = scoop
        ball.releaseAt = gameTime + delay
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.velocity = .zero
    }

    /// M8 v6: the finale — the ball in Mission Control plus two more out of it, a 15 s save, the Sun flares.
    private func startSunMultiball() {
        sunMultiball = true
        multiballSaveUntil = gameTime + 15
        showBanner("SUN SLINGSHOT · 3-BALL MULTIBALL")
        solarWind(waves: 2)                                 // M9 r5
        bigHaptic.impactOccurred()
        sun?.flare()
        flashers.giOut(for: 2.0)
        flashers.flashAll(times: 5)
        serveFromMissionControl(after: 2.0)
        serveFromMissionControl(after: 3.2)
    }

    private func moonJackpot() {
        let v = jackpotValue * modes.tourNumber              // M8 v6: × the tour
        game.add(v)
        showBanner("JACKPOT \(v.formatted())")
        kitClip("tour_sfx_jackpot")                          // S5
        jackpotValue += TourPoints.jackpotStep
        bigHaptic.impactOccurred()
        flashers.giOut(for: 0.8)
        flashers.flashAll(times: 2)
        labMark("jackpot")
    }

    /// Down to one ball: the multiball is over. A Moonshot still waiting for its first jackpot is lost.
    private func endMoonMultiball() {
        guard anyMultiball else { return }
        let wasSun = sunMultiball
        moonMultiball = false
        sunMultiball = false
        multiballSaveUntil = -1
        if wasSun, case .sun? = modes.active?.kind {         // M8 v6: the finale ended without its super
            _ = modes.fail()
            planetWindow?.stopEffect()                       // M9 r3
            labMark("stopDrained")
            showBanner("SUN SLINGSHOT LOST")
            kitClip("tour_sfx_lost")                         // S5
            if blastDoor.isDown, countdownResetAt == nil { blastDoor.raise() }
            endModeLamps()
        } else if case .moonshot? = modes.active?.kind {
            _ = modes.fail()
            planetWindow?.stopEffect()                       // M9 r3
            labMark("stopDrained")
            showBanner("MOONSHOT LOST")
            kitClip("tour_sfx_lost")                         // S5
            endModeLamps()
        } else {
            updateShotArrows()
        }
    }

    /// The running stop ends unvisited: its time ran out or its ball drained. It starts again at the next Mission Control.
    private func failMode(drained: Bool) {
        lockNextHold = false
        if drained, modes.plutoLit {                         // M8 v9: Pluto was lit for that ball only
            modes.plutoMissed()
            planetWindow?.show(planet: "earth")
            updateModeStatus(force: true)
        }
        guard let s = modes.fail() else { return }
        planetWindow?.stopEffect()                           // M9 r3
        labMark(drained ? "stopDrained" : "stopTimedOut")
        if !drained { showBanner("\(s.planet.uppercased()) LOST · TIME"); kitClip("tour_sfx_lost") }   // S5
        if !drained, s.planet == "sun", blastDoor.isDown, countdownResetAt == nil {   // T6 M11 r10: the Super
            blastDoor.raise()                                // Jackpot goes dark; the balls play on as a plain multiball
        }
        if s.planet == TourModes.pluto.planet { planetWindow?.show(planet: "earth") }   // M8 v9: gone till next tour
        endModeLamps()
    }

    private func endModeLamps() {
        modeStatusSecond = -1
        updateModeStatus()
        updatePlanetArc()
        updateShotArrows()
        showCountdown()
    }

    private func updateMode(_ now: TimeInterval) {
        guard modes.active != nil else { return }
        let dt = now - lastModeTick
        lastModeTick = now
        if !stopClockPaused { modes.tick(dt) }
        if modes.timeUp {
            failMode(drained: false)
            return
        }
        updateModeStatus()
    }

    /// M8 v3: the stop clock waits while no ball is in play — every ball in Mission Control, a crater hold or on the
    /// plunger (or none on the table between balls). T6 M11 r10: Moonshot's multiball pauses it, but the Sun Slingshot
    /// IS a multiball, so its 60 s runs through it (the rules audit: it used to end only by draining to one ball).
    private var stopClockPaused: Bool {
        moonMultiball || launchedAt == nil || balls.allSatisfy { $0.heldIn != nil || $0.moonReleaseAt != nil }
    }

    /// The HUD's status line: the running stop and its clock, or where Mission Control goes next.
    private func updateModeStatus(force: Bool = false) {
        if let s = modes.active {
            let left = modes.secondsLeft
            guard force || left != modeStatusSecond else { return }
            modeStatusSecond = left
            game.status = "\(s.title) · \(modes.stepText) · \(left)s"
        } else {
            let t = modes.tourNumber > 1 ? "TOUR \(modes.tourNumber) · " : ""
            let eb = extraBallLit ? "EXTRA BALL AT ROVER · " : ""   // M8 v7
            let next = modes.plutoLit ? "PLUTO LIT · MISSION CONTROL"      // M8 v9
                                      : "NEXT STOP: \(modes.nextStop.planet.uppercased())"
            game.status = "\(t)\(eb)\(next)"
        }
    }

    // MARK: - M7 v5: attract mode — the lamp show while the menu is up

    private let attractDriver = SKNode()
    private static let attractCycle: TimeInterval = 15

    /// Every lamp on the table, for the show.
    private var allLamps: [TourLamp] {
        var l: [TourLamp] = countdownLampNodes + rollovers.compactMap(\.lamp) + starLanes.compactMap(\.lamp)
        if let k = kickbackLamp { l.append(k) }
        l += Array(planetLamps.values) + Array(arrowLamps.values) + stackLamps.values.flatMap { $0 }
        return l
    }

    /// Five patterns, three seconds each, then round again: a sweep up the table, a sweep across, rings rippling out
    /// from the planet window, everything flashing, and a twinkle. The flashers pop as each pattern starts.
    private func startAttractShow() {
        let lamps = allLamps
        guard !lamps.isEmpty else { return }
        if attractDriver.parent == nil { addChild(attractDriver) }
        attractDriver.removeAllActions()
        let window = TourTableLayout.planetWindowCenter
        let ys = lamps.map(\.position.y), xs = lamps.map(\.position.x)
        let (y0, y1) = (ys.min() ?? 0, ys.max() ?? 1), (x0, x1) = (xs.min() ?? 0, xs.max() ?? 1)
        let rMax = lamps.map { hypot($0.position.x - window.x, $0.position.y - window.y) }.max() ?? 1
        let seeds = lamps.map { _ in Double.random(in: 0..<1) }
        var lastPattern = -1
        let cycle = Self.attractCycle
        attractDriver.run(.repeatForever(.customAction(withDuration: cycle) { [weak self] _, elapsed in
            guard let self else { return }
            let t = Double(elapsed)
            let pattern = min(Int(t / 3), 4)
            let f = (t - Double(pattern) * 3) / 3                   // 0…1 through the pattern
            if pattern != lastPattern {
                lastPattern = pattern
                self.flashers.flash(["rocket", "moon", "saturn", "left", "right"][pattern], times: 2)
            }
            for (i, lamp) in lamps.enumerated() {
                let p = lamp.position
                let on: Bool
                switch pattern {
                case 0:   // a band sweeping up the table, twice
                    let band = (f * 2).truncatingRemainder(dividingBy: 1)
                    on = abs((p.y - y0) / (y1 - y0) - band) < 0.12
                case 1:   // across, left to right and back
                    let band = f < 0.5 ? f * 2 : 2 - f * 2
                    on = abs((p.x - x0) / (x1 - x0) - band) < 0.14
                case 2:   // rings out of the planet window
                    let d = hypot(p.x - window.x, p.y - window.y) / rMax
                    on = abs((d - f * 3).truncatingRemainder(dividingBy: 1)) < 0.18
                case 3:   // everything, flashing
                    on = Int(f * LessFlashing.blink(12, calm: 4)) % 2 == 0
                default:  // twinkle
                    on = (f * 7 + seeds[i]).truncatingRemainder(dividingBy: 1) < 0.3
                }
                lamp.set(on ? .on : .off)
            }
        }))
    }

    /// Back to the game: every lamp shows its real state again.
    // MARK: - M9 r5: the finale's light show

    private let finaleDriver = SKNode()

    /// Solar wind: waves of light rolling down the table from the Sun — every lamp lights as the wave passes, top to
    /// bottom in 0.6 s, the flashers popping behind it; when the last wave has passed the lamps go back to the truth.
    private func solarWind(waves: Int) {
        let lamps = allLamps
        guard !lamps.isEmpty, !isAttractMode else { return }
        if finaleDriver.parent == nil { addChild(finaleDriver) }
        finaleDriver.removeAllActions()
        let ys = lamps.map(\.position.y)
        let (y0, y1) = (ys.min() ?? 0, ys.max() ?? 1)
        let sweep: CGFloat = 0.6, lit: CGFloat = 0.16, gap: CGFloat = 0.85
        let total = TimeInterval(CGFloat(waves) * gap + sweep + lit)
        for w in 0..<waves {
            finaleDriver.run(.sequence([.wait(forDuration: TimeInterval(CGFloat(w) * gap)),
                                        .run { [weak self] in self?.flashers.flash("rocket", times: 1) }]))
        }
        finaleDriver.run(.sequence([
            .customAction(withDuration: total) { _, t in
                for lamp in lamps {
                    let d = (y1 - lamp.position.y) / max(y1 - y0, 1) * sweep
                    var on = false
                    for w in 0..<waves {
                        let k = t - CGFloat(w) * gap - d
                        if k >= 0, k < lit { on = true; break }
                    }
                    lamp.set(on ? .on : .off)
                }
            },
            .run { [weak self] in self?.restoreLamps() }]))
    }

    /// Every lamp back to what the game says (after a show).
    private func restoreLamps() {
        showCountdown()
        for lane in rollovers + starLanes { lane.lamp?.isOn = lane.isLit }
        kickbackLamp?.isOn = kickbackLit
        planetLamps.values.forEach { $0.set(.off) }
        updatePlanetArc()
        arrowLamps.values.forEach { $0.set(.off) }
        stackLamps.values.flatMap { $0 }.forEach { $0.set(.off) }
        updateShotArrows()
    }

    /// The super jackpot: the Grand Tour is complete. The whole table flashes white-gold, rumbles, gold sparks fly
    /// out of Mission Control and off the Sun, and three waves of solar wind roll down; the window celebrates.
    private func grandFinale() {
        let flash = SKSpriteNode(color: SKColor(red: 1.0, green: 0.88, blue: 0.62, alpha: 1),
                                 size: CGSize(width: 4000, height: 4000))
        flash.position = cameraRig.node.position
        flash.blendMode = .add
        flash.alpha = 0
        flash.zPosition = 60
        addChild(flash)
        flash.run(LessFlashing.on ? .sequence([.fadeAlpha(to: 0.15, duration: 0.6), .fadeOut(withDuration: 1.2), .removeFromParent()])
                  : .sequence([.fadeAlpha(to: 0.75, duration: 0.06), .fadeAlpha(to: 0.2, duration: 0.25),
                             .fadeAlpha(to: 0.55, duration: 0.08), .fadeOut(withDuration: 1.2), .removeFromParent()]))
        cameraRig.shake(strength: 6, duration: 1.2)
        let gold = SKColor(red: 1.0, green: 0.8, blue: 0.3, alpha: 1)
        if let mc = missionScoop?.position {
            Effects.burst(in: self, at: mc, color: gold, count: 60, speed: 420, lifetime: 1.1)
        }
        if let s = sun?.position {
            Effects.burst(in: self, at: s, color: SKColor(red: 1.0, green: 0.6, blue: 0.2, alpha: 1), count: 50,
                          speed: 360, lifetime: 1.2)
        }
        for k in 0..<3 {
            run(.sequence([.wait(forDuration: 0.35 * Double(k)), .run { [weak self] in self?.bigHaptic.impactOccurred() }]))
        }
        solarWind(waves: 3)
    }

    private func stopAttractShow() {
        attractDriver.removeAllActions()
        guard !allLamps.isEmpty else { return }
        showCountdown()
        for lane in rollovers + starLanes { lane.lamp?.isOn = lane.isLit }
        kickbackLamp?.isOn = kickbackLit
        planetLamps.values.forEach { $0.set(.off) }
        updatePlanetArc()
        arrowLamps.values.forEach { $0.set(.off) }
        updateShotArrows()
    }

    // MARK: - M7 v1: the lamp inserts

    /// The planet arc round the window (tools/tour_floor_lower.py: nine inserts Mercury … Sun, centre (284, 300) r 135,
    /// from 158° down in steps of 17°) and the five shot arrows with their three-lamp stacks.
    private static let arcPlanets: [(name: String, color: SKColor)] = [
        ("mercury", SKColor(red: 0.80, green: 0.76, blue: 0.70, alpha: 1)), ("venus", SKColor(red: 1.0, green: 0.86, blue: 0.55, alpha: 1)),
        ("mars", SKColor(red: 1.0, green: 0.45, blue: 0.25, alpha: 1)), ("moon", SKColor(red: 0.85, green: 0.88, blue: 0.95, alpha: 1)),
        ("jupiter", SKColor(red: 1.0, green: 0.80, blue: 0.55, alpha: 1)), ("saturn", SKColor(red: 1.0, green: 0.88, blue: 0.55, alpha: 1)),
        ("uranus", SKColor(red: 0.55, green: 0.95, blue: 1.0, alpha: 1)), ("neptune", SKColor(red: 0.40, green: 0.60, blue: 1.0, alpha: 1)),
        ("sun", SKColor(red: 1.0, green: 0.72, blue: 0.25, alpha: 1)),
    ]
    private static let shotArrows: [(name: String, at: CGPoint, heading: CGFloat, color: SKColor)] = [
        ("leftOrbit", CGPoint(x: 150, y: 655), 108, SKColor(red: 0.35, green: 0.80, blue: 1.0, alpha: 1)),
        ("moon", CGPoint(x: 208, y: 655), 100, SKColor(red: 0.90, green: 0.90, blue: 1.0, alpha: 1)),
        ("rocket", CGPoint(x: 284, y: 650), 90, SKColor(red: 1.0, green: 0.50, blue: 0.18, alpha: 1)),
        ("saturn", CGPoint(x: 392, y: 640), 72, SKColor(red: 1.0, green: 0.84, blue: 0.48, alpha: 1)),
        ("rightOrbit", CGPoint(x: 452, y: 666), 66, SKColor(red: 0.35, green: 0.80, blue: 1.0, alpha: 1)),
    ]
    private var planetLamps: [String: TourLamp] = [:]
    private var arrowLamps: [String: TourLamp] = [:]
    /// Each arrow's stack, nearest the arrow first: goal (gold), jackpot (red), combo (blue).
    private var stackLamps: [String: [TourLamp]] = [:]

    private func addInsertLamps() {
        let amber = SKColor(red: 1.0, green: 0.66, blue: 0.18, alpha: 1)
        for lane in rollovers {
            let l = TourLamp(at: lane.lampPoint, shape: .round(radius: 8.5), color: amber, insert: "orbt",
                             label: lane.letter, labelColor: SKColor(red: 0.12, green: 0.05, blue: 0, alpha: 0.92))
            addChild(l)
            lane.attach(lamp: l)
        }
        for lane in starLanes {                       // no painted inserts up there: the lamp brings its own
            let l = TourLamp(at: lane.lampPoint, shape: .round(radius: 8), color: amber, insert: "star",
                             label: lane.letter, labelColor: SKColor(red: 0.12, green: 0.05, blue: 0, alpha: 0.92))
            addChild(l)
            lane.attach(lamp: l)
        }
        guard hasFloorArt else { return }
        for (i, p) in Self.arcPlanets.enumerated() {
            let a = (158 - CGFloat(i) * 17) * .pi / 180
            let at = CGPoint(x: 284 + 135 * cos(a), y: 300 + 135 * sin(a))
            let l = TourLamp(at: at, shape: .planet(radius: p.name == "sun" ? 10.5 : 8), color: p.color,
                             insert: "planet_" + p.name)
            addChild(l)
            planetLamps[p.name] = l
        }
        let stackColors = [("stack_gold", SKColor(red: 1.0, green: 0.85, blue: 0.3, alpha: 1)),
                           ("stack_red", SKColor(red: 1.0, green: 0.28, blue: 0.25, alpha: 1)),
                           ("stack_blue", SKColor(red: 0.3, green: 0.72, blue: 1.0, alpha: 1))]
        for arrow in Self.shotArrows {
            let l = TourLamp(at: arrow.at, shape: .arrow(heading: arrow.heading), color: arrow.color,
                             insert: "arrow_" + arrow.name)
            addChild(l)
            arrowLamps[arrow.name] = l
            let a = arrow.heading * .pi / 180
            stackLamps[arrow.name] = stackColors.enumerated().map { k, c in
                let f = -17 - CGFloat(k) * 11
                let s = TourLamp(at: CGPoint(x: arrow.at.x + cos(a) * f, y: arrow.at.y + sin(a) * f),
                                 shape: .round(radius: 4), color: c.1, insert: c.0)
                addChild(s)
                return s
            }
        }
        updatePlanetArc()
        updateShotArrows()
    }

    /// The tour so far on the arc: every planet visited this game lit, the one the window shows blinking. (Earth, the
    /// start, has no insert — it's the big Earth on the floor.)
    private func updatePlanetArc() {
        guard !planetLamps.isEmpty else { return }
        // M8 v1: visited stops lit, the running one blinking fast, the next one (idle) blinking.
        let running = modes.active?.planet
        let next = modes.nextStop.planet
        for (name, lamp) in planetLamps {
            if name == running { lamp.set(.blinkFast) }
            else if modes.visited.contains(name) { lamp.set(.on) }
            else if running == nil, name == next { lamp.set(.blink) }
            else { lamp.set(.off) }
        }
    }

    /// M7 v3: how often each shot has been made this game (moon, saturn, leftOrbit, rightOrbit; rocket = Mission
    /// Control entries). Drives the shot arrows and their three-lamp ladders.
    private var shotCounts: [String: Int] = [:]
    /// Ladder steps: the gold, red and blue lamps behind an arrow light at this many makes.
    private static let ladder = [1, 3, 5]

    private func shotMade(_ name: String) {
        shotCounts[name, default: 0] += 1
        if name != "rocket" { ballShots += 1 }               // M8 v7: ramps and orbits count for the bonus
        updateShotArrows()
        modeShot(name)
        comboShot(name)
    }

    /// M8 v7: a different shot within 4 s of the last links a combo: 25,000, 50,000, 100,000 … While the window is
    /// open the blue lamp under every other arrow flashes.
    private func comboShot(_ name: String) {
        let now = gameTime
        if let last = comboLast, last != name, now - comboAt <= Self.comboWindow {
            comboLinks += 1
            let v = comboLinks >= 4 ? TourPoints.comboMax : TourPoints.combo * comboLinks   // M8 v8c: 10k, 20k, 30k, then 50k
            game.add(v)
            showBanner("\(comboLinks + 1)-WAY COMBO \(v.formatted())")
            flashers.flash(name == "moon" ? "moon" : name == "saturn" ? "saturn" : name == "leftOrbit" ? "left"
                           : name == "rightOrbit" ? "right" : "rocket", times: 2)
            labMark("combo")
        } else if comboLast != name || now - comboAt > Self.comboWindow {
            comboLinks = 0
        }
        comboLast = name
        comboAt = now
        comboUntil = now + Self.comboWindow
        updateShotArrows()
    }

    private func updateCombo(_ now: TimeInterval) {
        guard let until = comboUntil, now >= until else { return }
        comboUntil = nil
        comboLinks = 0
        updateShotArrows()
    }

    /// M8 v7: the bonus for the ball just lost — planets visited this game and ramps / orbits this ball, × the
    /// multiplier (added before the drain resets it and before game over records the score).
    private func awardBonus() {
        let base = planetsVisitedThisGame * TourPoints.bonusPlanet + ballShots * TourPoints.bonusShot
        let x = game.multiplier
        ballShots = 0
        guard !nudge.tilted else { labMark("bonusTilted"); return }   // T6 M11 r7: a tilt forfeits the bonus
        guard base > 0 else { return }
        game.addRaw(base * x)
        game.bonusText = x > 1 ? "BONUS \(base.formatted()) × \(x) = \((base * x).formatted())"
                               : "BONUS \(base.formatted())"
        labMark("bonus")
    }

    private func awardExtraBall() {
        extraBallLit = false
        game.ballsLeft += 1
        kitSfx(.knocker)                                    // S2: the knocker
        showBanner("EXTRA BALL")
        bigHaptic.impactOccurred()
        flashers.giOut(for: 1.0)
        flashers.flashAll(times: 3)
        labMark("extraBall")
        updateModeStatus(force: true)
    }

    /// M7 v3 (stand-in until the rules milestone, but every lamp tells the truth):
    /// - each arrow's ladder fills as its shot is made this game: gold at 1, red at 3, blue at 5;
    /// - an arrow stays lit while its ladder still has a lamp to collect, and goes dark once it's full;
    /// - the rocket arrow blinks while the blast door is up (bash it: the countdown) and blinks FAST once it's down
    ///   (Mission Control is open — shoot the scoop).
    private func updateShotArrows() {
        guard !arrowLamps.isEmpty else { return }
        for (name, lamp) in arrowLamps {
            let made = shotCounts[name] ?? 0
            for (k, l) in (stackLamps[name] ?? []).enumerated() { l.isOn = made >= Self.ladder[k] }
            if moonMultiball, name == "moon" || name == "saturn" {   // M8 v4: jackpots
                lamp.set(.blinkFast)
            } else if modes.active != nil {                  // M8 v1: a stop is running: only its shots are lit
                lamp.set(modes.isLit(name) ? .blink : .off)
            } else if name == "rocket" {
                lamp.set(blastDoor.isDown ? .blinkFast : .blink)
            } else {
                lamp.set(made >= Self.ladder[Self.ladder.count - 1] ? .off : .on)
            }
            if comboUntil != nil, name != comboLast, let blue = stackLamps[name]?.last {   // M8 v7: combo window
                blue.set(.blinkFast)
            }
        }
    }

    /// M5 v5: the planet window (TourPlanetWindow): stars and a planet deep under the glass, each its own parallax layer.
    private func addPlanetWindow() {
        SKTexture.preload([Self.smokeTexture]) { }         // M10 r1: the liftoff's smoke, drawn while the table builds
        let w = TourPlanetWindow(center: TourTableLayout.planetWindowCenter, radius: TourTableLayout.planetWindowRadius)
        addChild(w)
        planetWindow = w
        parallax.add(w.deepLayer, anchor: w.center, height: TourTableLayout.planetWindowStarDepth)
        parallax.add(w.planetLayer, anchor: w.center, height: TourTableLayout.planetWindowPlanetDepth,
                     maxShift: TourTableLayout.planetWindowPlanetMaxShift)
    }

    private func addFloor() {
        let path = CGMutablePath()
        path.addLines(between: TourTableLayout.outerWall)
        path.closeSubpath()
        let floor = SKShapeNode(path: path)
        floor.fillColor = Self.floorColor
        floor.strokeColor = .clear
        floor.zPosition = -20
        addChild(floor)
        greyFloor = floor
    }

    /// M4 v2: an invisible solid (a static convex polygon, counter-clockwise) behind a wall outline: a ball that a hard
    /// shot puts through the outline's thin edge is pushed back out instead of being trapped inside.
    /// 12-05: a floor ball whose centre has got closer to the R-O-C bank than a ball can sit (into a standup or the
    /// chamfer) is put back just in front of it, and loses the part of its velocity going into the bank. Only near the
    /// face (out −15…26, along 40…170): a ball pinned behind a standup, inside the solid, comes out in front too.
    /// M11 r6 (2026-12-10; Play Lab offTable at (631, 997), 3 in 480 games 12-08 and 1 in the 12-10 health run): a fast
    /// floor ball moves more than its radius in one 1/120 s step (1,680 pt/s = 14 pt), so a centre that lands past a thin
    /// wall line is pushed out the far side. Reproduced (`-shotlab-scenario roctrap -escapeProbe`): a shot off the rocket's
    /// right wing goes through the right orbit's rail at y ~956, then through the right wall at y ~982, off the table.
    /// After each step a floor ball whose centre is past the left or right side wall (below the arch) is put back inside
    /// it and sent back the way it came, slower — the R-O-C keep-out's idea, no solid to fight the edge chain.
    private func keepInsideSideWalls(_ ball: TourBall, _ body: SKPhysicsBody) {
        let p = ball.position
        guard p.y > TourTableLayout.laneFloorY, p.y < TourTableLayout.archStartY else { return }
        let r = TourTableLayout.ballRadius
        let maxX = TourTableLayout.rightWallX - r, minX = TourTableLayout.leftWallX + r
        if p.x > maxX + 1 {
            ball.position.x = maxX - 0.5
            body.velocity.dx = -abs(body.velocity.dx) * 0.4
        } else if p.x < minX - 1 {
            ball.position.x = minX + 0.5
            body.velocity.dx = abs(body.velocity.dx) * 0.4
        } else {
            return
        }
        ball.previousPosition = ball.position
        #if DEBUG
        print(String(format: "SIDEKEEP %.0f %.0f", p.x, p.y))
        #endif
    }

    /// M11 r12 (Shot Lab's wall test: hard shots went out through the top arch): the check Tables 02, 03 and 04 have. A floor
    /// ball whose centre crossed the outer wall or the right apron in this step goes back in front of it and bounces. After
    /// keepInsideSideWalls, which handles the straight side walls as before. `-override "Tour.walls=0"` turns it off (labs).
    private func keepOnTable(_ ball: TourBall, _ body: SKPhysicsBody) {
        guard ball.heldIn == nil, ball.moonReleaseAt == nil, LabOverrides.on("Tour.walls"),
              let kept = wallKeeper.kept(from: ball.previousPosition, to: ball.position, velocity: body.velocity) else { return }
        #if DEBUG
        print("LAB: TOUR walls: kept a ball at (\(Int(kept.position.x)), \(Int(kept.position.y)))")
        #endif
        ball.position = kept.position
        body.velocity = kept.velocity
    }

    private func keepOutOfRocBank(_ ball: TourBall, _ body: SKPhysicsBody) {
        let o = TourTableLayout.rocFaceOrigin, u = TourTableLayout.rocFaceAlong, n = TourTableLayout.rocFaceOut
        let p = ball.position
        let a = (p.x - o.x) * u.dx + (p.y - o.y) * u.dy
        let d = (p.x - o.x) * n.dx + (p.y - o.y) * n.dy
        guard a > 40, a < 170, d > -15, d < 26 else { return }
        let m = TourTableLayout.rocMinOut(along: a)
        // A fast ball overlaps a little on the step it hits (the solver bounces it next step): leave those alone. Act
        // on a slow ball that is still overlapping (the pinned one had speed 0), or any ball whose centre is behind
        // the face or inside a standup.
        let v0 = body.velocity
        let slow = hypot(v0.dx, v0.dy) < 400
        let deep = d < 0 || (a >= 75 && a <= 157 && d < 6)
        guard d < m - 1, slow || deep else { return }
        let push = m + 0.3 - d
        ball.position = CGPoint(x: p.x + n.dx * push, y: p.y + n.dy * push)
        let v = body.velocity
        let vn = v.dx * n.dx + v.dy * n.dy
        if vn < 0 { body.velocity = CGVector(dx: v.dx - vn * n.dx, dy: v.dy - vn * n.dy) }
        #if DEBUG
        print(String(format: "ROCKEEP %.1f %.1f along %.1f out %.1f → %.1f", p.x, p.y, a, d, m + 0.3))
        #endif
    }

    private func addSolid(points: [CGPoint]) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        let node = SKNode()
        let body = SKPhysicsBody(polygonFrom: path)
        body.isDynamic = false
        body.friction = TourTableLayout.wallFriction
        body.restitution = TourTableLayout.wallRestitution
        body.categoryBitMask = TourPhysicsCategory.wall
        body.collisionBitMask = TourPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = TourTableLayout.wallFriction,
                         restitution: CGFloat = TourTableLayout.wallRestitution,
                         z: CGFloat = -19.5, physics: Bool = true) {
        let path = CGMutablePath()
        path.addLines(between: points)
        #if DEBUG
        // M6 v4: `-tourDumpWalls` prints every wall for the Blender bake (tools/tour_bake_upper.py reads the console).
        if ProcessInfo.processInfo.arguments.contains("-tourDumpWalls") {
            print("TOURWALL \(physics ? 1 : 0) " + points.map { "\($0.x),\($0.y)" }.joined(separator: ";"))
        }
        #endif

        let node = SKShapeNode(path: path)
        node.strokeColor = Self.wallColor
        node.lineWidth = 3
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = z

        if physics {
            let body = SKPhysicsBody(edgeChainFrom: path)
            body.friction = friction
            body.restitution = restitution
            body.categoryBitMask = TourPhysicsCategory.wall
            body.collisionBitMask = TourPhysicsCategory.ball
            node.physicsBody = body
        }

        addChild(node)
    }

    /// The kickback lamp over the left outlane: lit = the next ball down that outlane is fired back up.
    private func addKickbackLamp() {
        let lamp = TourLamp(at: TourTableLayout.kickbackLamp, shape: .round(radius: 8),
                            color: SKColor(red: 1.0, green: 0.22, blue: 0.16, alpha: 1), insert: "kickback")
        addChild(lamp)
        lamp.isOn = kickbackLit
        kickbackLamp = lamp
    }

    private func setKickbackLit(_ lit: Bool) {
        kickbackLit = lit
        kickbackLamp?.isOn = lit
    }

    /// The pop-up rocket post between the flipper tips. Down: a dim cap flush with the floor and no body. Up: a red
    /// post with a rubber bounce (category `bumper`, so the ball reports the hit).
    private func addRocketPost() {
        let r = TourTableLayout.rocketPostRadius
        let post = SKShapeNode(circleOfRadius: r)
        post.position = TourTableLayout.rocketPost
        post.zPosition = 1
        post.lineWidth = 2
        post.name = "rocketPost"
        addChild(post)
        rocketPost = post
        setRocketPost(up: false)
    }

    private func setRocketPost(up: Bool) {
        guard let post = rocketPost else { return }
        rocketPostUp = up
        rocketPostDropAt = nil
        post.removeAllActions()
        if up {
            let r = TourTableLayout.rocketPostRadius
            let body = SKPhysicsBody(circleOfRadius: r)
            body.isDynamic = false
            body.restitution = TourTableLayout.rocketPostRestitution
            body.friction = 0.2
            body.categoryBitMask = TourPhysicsCategory.bumper
            body.collisionBitMask = TourPhysicsCategory.ball
            post.physicsBody = body
            post.fillColor = Self.rocketColor
            post.strokeColor = SKColor(white: 1, alpha: 0.85)
            post.setScale(0.4)
            post.run(.scale(to: 1, duration: 0.12))
        } else {
            post.physicsBody = nil
            post.fillColor = SKColor(red: 0.30, green: 0.10, blue: 0.10, alpha: 1)
            post.strokeColor = SKColor(white: 1, alpha: 0.2)
            post.setScale(1)
        }
    }

    private func addPlunger() {
        let size = TourTableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = TourTableLayout.plungerRestPosition

        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = TourPhysicsCategory.wall
        body.collisionBitMask = TourPhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
        plunger = node
    }

    /// The launch gate across the top of the shooter lane: solid per ball, only for a ball above it moving down
    /// (a plunge going up swings the flap and passes; a ball coming back rolls off it into play).
    private func addLaunchGate() {
        let low = TourTableLayout.gateLow, high = TourTableLayout.gateHigh
        let node = SKNode()
        let body = SKPhysicsBody(edgeFrom: low, to: high)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = TourPhysicsCategory.launchGate
        body.collisionBitMask = TourPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)

        let flap = SKNode()
        flap.position = high
        flap.zPosition = 2
        let closed = atan2(low.y - high.y, low.x - high.x) + .pi / 2
        let length = hypot(low.x - high.x, low.y - high.y)
        let blade = SKShapeNode(rect: CGRect(x: -2.5, y: -length, width: 5, height: length), cornerRadius: 2)
        blade.fillColor = SKColor(white: 0.82, alpha: 1)
        blade.strokeColor = SKColor(white: 0.25, alpha: 1)
        blade.lineWidth = 1
        flap.addChild(blade)
        let pin = SKShapeNode(circleOfRadius: 4)
        pin.fillColor = SKColor(white: 0.9, alpha: 1)
        pin.strokeColor = SKColor(white: 0.25, alpha: 1)
        pin.lineWidth = 1
        flap.addChild(pin)
        flap.zRotation = closed
        addChild(flap)
        launchGateFlap = flap
        launchGateClosedAngle = closed
    }

    /// The launch gate, per ball: solid for a ball above it moving down; a ball crossing it going up swings it.
    private func updateGates() {
        let low = TourTableLayout.gateLow, high = TourTableLayout.gateHigh
        let gx = high.x - low.x, gy = high.y - low.y
        var plungeUp = false
        for ball in balls {
            let v = ball.physicsBody?.velocity ?? .zero
            let p = ball.position
            let above = gx * (p.y - low.y) - gy * (p.x - low.x) > 0
            ball.setLaunchGateSolid(above && v.dy < 0)
            // M3 v3: the plunge flap is closed for the served ball until it is in play below the top.
            if ball.isPlunge, p.y < TourTableLayout.plungeClearsBelowY, p.x < TourTableLayout.laneWallX { ball.isPlunge = false }
            ball.setPlungeFlapSolid(ball.isPlunge)
            // M11 r1: while the bunker's trap door is open (rover lit) the top gate stays open too, so a left orbit
            // loops round and comes down the right lane onto the roof, through the door into the rover.
            ball.setOrbitGateSolid(v.dx > 0 && !ball.isPlunge && !bunkerDoorOpen)
            if ball.isPlunge && !isOnPlunger(ball) { plungeUp = true }
        }
        plungeFlap?.alpha = plungeUp ? 1 : 0.3
    }

    private func swingLaunchGate() {
        guard let flap = launchGateFlap else { return }
        kitSfx(.rollover, gain: 0.45, rate: 0.8)            // S2: the gate flap
        let closed = launchGateClosedAngle
        flap.removeAction(forKey: "swing")
        let open = SKAction.rotate(toAngle: closed - 1.4, duration: 0.07, shortestUnitArc: true)
        let back = SKAction.rotate(toAngle: closed, duration: 0.55, shortestUnitArc: true)
        back.timingMode = .easeIn
        flap.run(.sequence([open, back]), withKey: "swing")
    }

    // MARK: - The O-R-B-T lanes

    /// A lane rolled over: it lights; all four light the rocket post and raise the multiplier, then blink and clear.
    private func rollOver(_ lane: TourRollover, at now: TimeInterval) {
        guard lanesResetAt == nil else { return }
        if lane.isLit {
            game.add(TourPoints.laneRepeat)
            return
        }
        lane.isLit = true
        game.add(TourPoints.laneLit)
        kitSfx(.rollover)
        guard rollovers.allSatisfy({ $0.isLit }) else { return }
        game.add(TourPoints.lanesComplete)
        bigHaptic.impactOccurred()
        lanesResetAt = now + 0.6
        kitClip("tour_sfx_lanes")
        let raised = game.raiseMultiplier()
        if !rocketPostUp {
            rocketPostUp = true
            rocketPostRaisePending = true
            showBanner(raised ? "ORBT · ROCKET POST UP · \(game.multiplier)X" : "ORBT · ROCKET POST UP")
        } else {
            showBanner(raised ? "ORBT · \(game.multiplier)X" : "ORBT")
        }
    }

    private func updateLanes(_ now: TimeInterval) {
        if let skill = skillLane {                            // T6 M11 r9
            if let t = launchedAt, now - t > Self.skillShotWindow { setSkillLane(nil) }
            else if starLanes.indices.contains(skill) { starLanes[skill].lamp?.set(.blinkFast) }
        }
        if let due = lanesResetAt {
            let blinkOn = Int((due - now) * LessFlashing.blink(10)) % 2 == 0
            rollovers.forEach { $0.isLit = blinkOn }
            if now >= due {
                lanesResetAt = nil
                rollovers.forEach { $0.isLit = false }
            }
        }
        if let due = starResetAt {
            let blinkOn = Int((due - now) * LessFlashing.blink(10)) % 2 == 0
            starLanes.forEach { $0.isLit = blinkOn }
            if now >= due {
                starResetAt = nil
                starLanes.forEach { $0.isLit = false }
                sun?.setLevel(0)
            }
        }
    }

    /// M3 v2: a S-T-A-R lane rolled over: it lights; all four score and blink, then clear (placeholder rules).
    private func starOver(_ lane: TourRollover, at now: TimeInterval) {
        guard starResetAt == nil else { return }
        if lane.isLit {
            game.add(TourPoints.starRepeat)
            return
        }
        lane.isLit = true
        game.add(TourPoints.starLit)
        kitSfx(.rollover)
        sun?.setLevel(starLanes.filter { $0.isLit }.count)
        guard starLanes.allSatisfy({ $0.isLit }) else { return }
        sun?.flare()
        game.add(TourPoints.starComplete)
        bigHaptic.impactOccurred()
        kitClip("tour_sfx_lanes")
        starResetAt = now + 0.6
        let raised = game.raiseMultiplier()                  // T6 M11 r11 (Aaron): S-T-A-R raises it too, like O-R-B-T
        showBanner(raised ? "S-T-A-R · \(game.multiplier)X" : "S-T-A-R")
        flashers.giOut(for: 0.5, depth: 0.4)
    }

    /// Lane change: each new flipper press shifts the lit lanes that way.
    private func rotateLanes(by step: Int) {
        if lanesResetAt == nil { Self.rotate(rollovers, by: step) }
        if starResetAt == nil { Self.rotate(starLanes, by: step) }     // M3 v2: the top lanes change too
        if let s = skillLane, launchedAt == nil, !starLanes.isEmpty {   // T6 M11 r9: and the skill ring
            let n = starLanes.count
            setSkillLane(((s + step) % n + n) % n)
        }
    }

    /// T6 M11 r9: the skill shot. Every ball served to the plunger rings one S-T-A-R lane (it blinks fast) and the
    /// flippers move the ring (lane change). A plunge from ~64% up always drops into R, so: steer the ring onto R,
    /// then plunge. The first top lane after the launch decides it, hit or miss; 10,000 for the ringed one.
    private func setSkillLane(_ index: Int?) {
        if let old = skillLane, starLanes.indices.contains(old) { starLanes[old].lamp?.isOn = starLanes[old].isLit }
        skillLane = index
        if let i = index, starLanes.indices.contains(i) { starLanes[i].lamp?.set(.blinkFast) }
    }

    private func checkSkillShot(_ lane: TourRollover) {
        guard let skill = skillLane, launchedAt != nil else { return }
        setSkillLane(nil)
        guard starLanes.indices.contains(skill), starLanes[skill] === lane else { return }
        game.add(TourPoints.skillShot)
        showBanner("SKILL SHOT")
        labMark("skillShot")
        bigHaptic.impactOccurred()
        flashers.flashAll(times: 2)
    }

    private static func rotate(_ lanes: [TourRollover], by step: Int) {
        guard !lanes.isEmpty else { return }
        let lit = lanes.map { $0.isLit }
        let n = lit.count
        for (i, lane) in lanes.enumerated() {
            lane.isLit = lit[((i - step) % n + n) % n]
        }
    }

    // MARK: - Targets and scoops (milestone 2, placeholder rules)

    /// Drops hit this frame (marked in the contact callback), then whether a bank is complete.
    private func updateTargets(_ now: TimeInterval) {
        if !pendingDrops.isEmpty {
            // Only the bank that was hit this frame can complete (a full bank waiting for its scoop doesn't re-award).
            let hitSample = pendingDrops.contains { d in sampleBank.contains { $0 === d } }
            for t in pendingDrops {
                if t === blastDoor || blastWings.contains(where: { $0 === t }) {
                    rocketHit(now, on: t)
                    continue
                }
                t.drop()
                labEvent("sample")
                game.add(TourPoints.sampleDrop)
                hitHaptic.impactOccurred(intensity: 0.7)
                kitSfx(.drop)                               // S2: the sample drop targets
            }
            pendingDrops.removeAll()
            if hitSample, sampleBank.allSatisfy({ $0.isDown }), !roverLit, sampleResetAt == nil {
                roverLit = true
                game.add(TourPoints.samplesComplete)
                bigHaptic.impactOccurred()
                showBanner("SAMPLES COLLECTED · ROVER OPEN")
                flashers.flash("right", times: 3)
                modeEvent("samples")                       // M8 v2: Mars Recon's first step
            }
        }
        if let due = countdownResetAt, now >= due {
            countdownResetAt = nil
            blastDoor.raise()
            kitSfx(.bankReset, gain: 0.8)                   // S2
            updateShotArrows()
            countdownLeft = launchHits                      // M8 v1: 5, 6, 7 … 9
            showCountdown()
        }
        if let due = sampleResetAt, now >= due {
            sampleResetAt = nil
            sampleBank.forEach { $0.raise() }
            kitSfx(.bankReset, gain: 0.8)                   // S2
        }
        if let due = rocketClearAt, now >= due {
            rocketClearAt = nil
            rocketStandups.forEach { $0.isLit = false }
        }
    }

    /// A ball hit the rocket pad's blast door: one count off the countdown (the door stays up). On the last hit the
    /// rocket lifts off, the door drops and Mission Control behind it is open until the kick-out.
    private func rocketHit(_ now: TimeInterval, on target: TourDropTarget) {
        target.clearHit()                          // a bash target: ready for the next hit (the wings never drop)
        guard now - lastRocketHit > 0.25, countdownResetAt == nil, !blastDoor.isDown else { return }
        lastRocketHit = now
        labEvent("rocket")
        hitHaptic.impactOccurred(intensity: 0.7)
        kitSfx(.standup, rate: 0.9)                         // S2: the blast door, a heavier standup
        if modes.active != nil {                           // M8 v1: no countdown while a stop is running
            game.add(TourPoints.rocketRepeat)
            modeShot("rocket")                             // M8 v2: the door is the rocket shot (Venus)
            return
        }
        countdownLeft = max(0, countdownLeft - 1)
        showCountdown()
        if countdownLeft > 0 {
            game.add(TourPoints.countdownDrop)
            showBanner("T-MINUS \(countdownLeft)")
            return
        }
        game.add(TourPoints.countdownComplete)
        bigHaptic.impactOccurred()
        launches += 1
        showBanner("LIFTOFF · MISSION CONTROL OPEN")
        flashers.giOut(for: 2.6)                           // the table goes dark for the launch
        flashers.flash("rocket", times: 10, gap: 0.22)
        blastDoor.drop()
        updateShotArrows()
        liftoffFreezePending = true                         // M9 r6: hold play to watch it
        playLiftoff()
    }

    /// M9 r6: every ball stops where it is with its speed and spin saved; the physics stands still.
    private func beginLiftoffFreeze() {
        liftoffFreezePending = false
        #if DEBUG
        if rulesLab != nil { return }                                                                // Rules Lab doesn't stall on the freeze
        if playLab != nil, !ProcessInfo.processInfo.arguments.contains("-tourLabFreeze") { return }   // the robot isn't held
        #endif
        guard !isAttractMode, !game.isGameOver else { return }
        frozenBalls = balls.compactMap { b in
            b.physicsBody.map { (ball: b, velocity: $0.velocity, spin: $0.angularVelocity) }
        }
        frozenPhysicsSpeed = physicsWorld.speed
        physicsWorld.speed = 0
        // r6b (Aaron: "scroll up to the top of the screen so you can see the full launch"): the camera goes all the
        // way up (the target is clamped to the table's top), so the pad and the rocket's whole climb are in view.
        liftoffFocus.position = CGPoint(x: TourTableLayout.rocketToy.x, y: TourTableLayout.worldSize.height + 1000)
        liftoffFreezeLeft = Self.liftoffFreezeSeconds
        #if DEBUG
        for f in frozenBalls { print("LIFTOFF FREEZE begin \(f.ball.position) v \(f.velocity)") }
        #endif
    }

    /// M9 r6: play carries on exactly as it was; the flippers take whatever is held now.
    private func endLiftoffFreeze() {
        liftoffFreezeLeft = 0
        liftoffFreezePending = false
        guard !frozenBalls.isEmpty || physicsWorld.speed == 0 else { return }
        physicsWorld.speed = frozenPhysicsSpeed
        for f in frozenBalls where balls.contains(where: { $0 === f.ball }) {
            f.ball.physicsBody?.velocity = f.velocity
            f.ball.physicsBody?.angularVelocity = f.spin
        }
        #if DEBUG
        for f in frozenBalls { print("LIFTOFF FREEZE end \(f.ball.position) v \(f.ball.physicsBody?.velocity ?? .zero)") }
        #endif
        frozenBalls = []
        if leftFlipper != nil { updateFlippers() }
    }

    /// The liftoff show: sparks, flame, smoke and the climb (M6 v7–v7c). DEBUG: `-tourLiftoff` plays it 3 s after
    /// the table builds, and every 9 s after that.
    private func playLiftoff() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-tourLiftoff") {
            flashers.giOut(for: 2.6); flashers.flash("rocket", times: 10, gap: 0.22)
        }
        #endif
        Effects.burst(in: self, at: TourTableLayout.rocketToy, color: SKColor(red: 1, green: 0.6, blue: 0.2, alpha: 1),
                      count: 30, speed: 260, lifetime: 0.7)
        rocketToy.removeAllActions()
        rocketToy.position = TourTableLayout.rocketToy
        if let flame = rocketFlame {
            flame.removeAllActions()
            flame.alpha = 0.95
            flame.run(.sequence([
                .repeat(.sequence([.scaleY(to: 1.25, duration: 0.05), .scaleY(to: 0.85, duration: 0.05)]), count: 30),
                .fadeOut(withDuration: 0.1), .scaleY(to: 1, duration: 0)]))
        }
        launchSmoke()
        liftoffJuice()                                     // M9 r2
        kitClip("tour_sfx_liftoff")                        // S4: ignition, roar, crackle, going away (4.2 s)
        // M6 v7b (Aaron: "the launch slower"): a slow, accelerating climb over 3 s, fading in its last second.
        let climb = SKAction.moveBy(x: 0, y: 300, duration: 3.0)
        climb.timingMode = .easeIn
        rocketToy.run(.sequence([
            .group([climb, .sequence([.wait(forDuration: 2.0), .fadeOut(withDuration: 1.0)])]),
            .wait(forDuration: 1.2),
            .run { [weak self] in self?.rocketToy.position = TourTableLayout.rocketToy },
            .fadeIn(withDuration: 0.4)]))
    }

    /// M6 v7c (Aaron: "smoke like a real launch … spilled out onto the table"): an exhaust trail left behind the
    /// climbing rocket, and a ground cloud that billows out of the pad and rolls down over the playfield (under the
    /// ball, z 8), growing and thinning over ~4 s.
    private func launchSmoke() {
        let texture = Self.smokeTexture
        let grey = SKColor(red: 0.80, green: 0.81, blue: 0.84, alpha: 1)
        // the trail: from the nozzle, particles stay in the scene where they were born
        if let rocket = rocketToy {
            let trail = SKEmitterNode()
            trail.particleTexture = texture
            trail.particleBirthRate = 50
            trail.particleLifetime = 1.8
            trail.particleLifetimeRange = 0.6
            trail.emissionAngle = -.pi / 2
            trail.emissionAngleRange = 0.7
            trail.particleSpeed = 35
            trail.particleSpeedRange = 20
            trail.particlePositionRange = CGVector(dx: 6, dy: 2)
            trail.particleSize = CGSize(width: 16, height: 16)
            trail.particleScale = 0.7
            trail.particleScaleSpeed = 1.1
            trail.particleRotationRange = .pi * 2
            trail.particleRotationSpeed = 0.4
            trail.particleColorBlendFactor = 1
            trail.particleColorSequence = SKKeyframeSequence(
                keyframeValues: [SKColor(red: 1.0, green: 0.78, blue: 0.48, alpha: 1), grey, grey],
                times: [0, 0.25, 1])
            trail.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0, 0.6, 0.3, 0] as [NSNumber],
                                                             times: [0, 0.1, 0.5, 1])
            trail.position = CGPoint(x: 0, y: -6)
            trail.targetNode = self
            trail.particleZPosition = 24
            rocket.addChild(trail)
            trail.run(.sequence([.wait(forDuration: 3.0), .run { trail.particleBirthRate = 0 },
                                 .wait(forDuration: 2.6), .removeFromParent()]))
        }
        // the ground cloud: out of the pad in every direction, most of it rolling down the table toward the flippers
        let cloud = SKEmitterNode()
        cloud.particleTexture = texture
        cloud.particleBirthRate = 80
        cloud.numParticlesToEmit = 130
        cloud.particleLifetime = 4.0
        cloud.particleLifetimeRange = 1.2
        cloud.emissionAngle = -.pi / 2
        cloud.emissionAngleRange = .pi * 1.1
        cloud.particleSpeed = 55
        cloud.particleSpeedRange = 35
        cloud.yAcceleration = -6                        // a little downhill drift
        cloud.particlePositionRange = CGVector(dx: 30, dy: 12)
        cloud.particleSize = CGSize(width: 26, height: 26)
        cloud.particleScale = 0.8
        cloud.particleScaleRange = 0.3
        cloud.particleScaleSpeed = 0.7
        cloud.particleRotationRange = .pi * 2
        cloud.particleRotationSpeed = 0.25
        cloud.particleColorBlendFactor = 1
        cloud.particleColor = grey
        cloud.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0, 0.42, 0.28, 0] as [NSNumber],
                                                         times: [0, 0.12, 0.55, 1])
        cloud.position = CGPoint(x: TourTableLayout.rocketToy.x, y: TourTableLayout.rocketToy.y - 6)
        cloud.zPosition = 8
        addChild(cloud)
        cloud.run(.sequence([.wait(forDuration: 7.5), .removeFromParent()]))
    }

    /// M9 r2: the launch felt in the hand and seen round the pad — the table rumbles (a long shake that dies away
    /// and a run of fading haptic taps), the engine's light flickers orange on the darkened table round the pad,
    /// and in the planet window a ship lifts off and climbs away out of the glass.
    private func liftoffJuice() {
        cameraRig.shake(strength: 3.5, duration: 2.4)
        removeAction(forKey: "liftoffRumble")
        var taps: [SKAction] = []
        for i in 0..<16 {
            let k = CGFloat(i) / 16
            taps.append(.run { [weak self] in self?.hitHaptic.impactOccurred(intensity: 0.95 - 0.75 * k) })
            taps.append(.wait(forDuration: 0.09 + 0.05 * k))
        }
        run(.sequence(taps), withKey: "liftoffRumble")
        let glow = SKSpriteNode(texture: Self.smokeTexture, size: CGSize(width: 170, height: 150))
        glow.blendMode = .add
        glow.color = SKColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 1)
        glow.colorBlendFactor = 1
        glow.position = CGPoint(x: TourTableLayout.rocketToy.x, y: TourTableLayout.rocketToy.y - 14)
        glow.zPosition = 7                                 // on the darkened table, under the smoke (8) and balls
        glow.alpha = 0
        addChild(glow)
        let life: CGFloat = 2.8
        glow.run(.sequence([
            .customAction(withDuration: TimeInterval(life)) { node, t in
                let rise = min(1, t / 0.15), fall = t > 1.6 ? max(0, (life - t) / (life - 1.6)) : 1
                let flicker = LessFlashing.on ? 0.78 : 0.78 + 0.22 * sin(t * 53) * sin(t * 31 + 1)
                node.alpha = 0.9 * rise * fall * flicker
                node.setScale(1 + 0.25 * t / life)
            },
            .removeFromParent()]))
        planetWindow?.launch()
    }

    /// A soft round puff for the launch smoke (drawn once).
    private static let smokeTexture: SKTexture = {
        let size = CGSize(width: 64, height: 64)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.55).cgColor,
                          UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                             endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
        return SKTexture(image: image)
    }()

    private func showCountdown() {
        for (i, lamp) in countdownLampNodes.enumerated() {
            lamp.isOn = modes.active == nil && i + 1 <= countdownLeft   // M7 v1: lamp i reads i + 1 (M8: dark in a mode)
        }
    }

    private func hitStandup(_ s: TourStandup) {
        guard s.hit(at: gameTime) else { return }
        let index = rocketStandups.firstIndex(where: { $0 === s }) ?? 0
        // M3 v11: K-E-T or R-O-C; v12: K-E-T by letter in the Shot Lab (Aaron: "still not able to hit the K")
        labEvent(index >= 3 ? "ket" + TourTableLayout.rocketLabels[index] : "roc")
        kitSfx(.standup)
        hitHaptic.impactOccurred(intensity: 0.5)
        if modes.reveal() != nil {                         // M8 v2: Venus — the clouds part over one shot
            showBanner("VENUS VEIL · SHOT REVEALED")
            planetWindow?.venusReveal()                    // M9 r3
            flashers.flash("left", times: 1)
            updateShotArrows()
            updateModeStatus(force: true)
        }
        guard rocketClearAt == nil else { return }
        if s.isLit {
            game.add(TourPoints.rocketRepeat)
            return
        }
        s.isLit = true
        game.add(TourPoints.rocketLetter)
        guard rocketStandups.allSatisfy({ $0.isLit }) else { return }
        game.add(TourPoints.rocketComplete)
        bigHaptic.impactOccurred()
        showBanner(TourTableLayout.rocketLabels.prefix(rocketStandups.count).joined(separator: "-"))
        if !extraBallGiven {                                 // M8 v7: once a game, the rover lights for an extra ball
            extraBallGiven = true
            extraBallLit = true
            run(.sequence([.wait(forDuration: 1.2), .run { [weak self] in
                self?.showBanner("EXTRA BALL LIT · SHOOT THE ROVER")
                self?.flashers.flash("right", times: 4)
                self?.updateModeStatus(force: true)
            }]))
        }
        flashers.giOut(for: 1.0)
        flashers.flashAll(times: 3)
        rocketClearAt = gameTime + 1.0
    }

    /// M11 r1: the trap door at the wall end of the bunker roof. Closed it is a wall like the rest of the roof (the baked
    /// art draws it); open, it lets no ball touch it and shows a dark slot with a pulsing orange edge over the bake.
    private func addBunkerDoor() {
        let points = TourTableLayout.bunkerDoor
        let path = CGMutablePath()
        path.addLines(between: points)
        let door = SKShapeNode(path: path)
        door.strokeColor = Self.wallColor
        door.lineWidth = 3
        door.lineCap = .round
        door.zPosition = -19.5
        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = TourTableLayout.wallFriction
        body.restitution = TourTableLayout.wallRestitution
        body.categoryBitMask = TourPhysicsCategory.wall
        body.collisionBitMask = TourPhysicsCategory.ball
        door.physicsBody = body
        addChild(door)
        bunkerDoorBody = body

        let overlay = SKNode()
        overlay.zPosition = -19.3                          // over the lower bake (−19.4), under the parts
        let slot = SKShapeNode(path: path)
        slot.strokeColor = SKColor(white: 0.03, alpha: 0.92)
        slot.lineWidth = 9
        slot.lineCap = .round
        overlay.addChild(slot)
        let edge = SKShapeNode(path: path)
        edge.strokeColor = SKColor(red: 1.0, green: 0.50, blue: 0.22, alpha: 1)
        edge.lineWidth = 2.5
        edge.glowWidth = 3
        edge.lineCap = .round
        edge.run(.repeatForever(.sequence([.fadeAlpha(to: 0.35, duration: 0.35), .fadeAlpha(to: 1, duration: 0.35)])))
        overlay.addChild(edge)
        overlay.isHidden = true
        addChild(overlay)
        bunkerDoorOverlay = overlay
    }

    /// Opens the door while the rover is lit (Mars Recon's rover, or the extra ball) and closes it otherwise. A ball that
    /// drops through is inside the bunker, where the rover hole catches it.
    private func updateBunkerDoor() {
        let open = roverLit || extraBallLit
        guard open != bunkerDoorOpen else { return }
        bunkerDoorOpen = open
        bunkerDoorBody?.categoryBitMask = open ? 0 : TourPhysicsCategory.wall
        bunkerDoorBody?.collisionBitMask = open ? 0 : TourPhysicsCategory.ball
        bunkerDoorOverlay?.isHidden = !open
        kitSfx(.gear, gain: open ? 1 : 0.6, rate: open ? 1 : 0.85)   // S2: the trap door's motor
        #if DEBUG
        print("MARSDOOR \(open ? "open" : "closed")")
        #endif
    }

    /// Catches a ball that rolls into an empty hole, holds it, then kicks it out (Table 04's pattern).
    private func updateScoops(_ now: TimeInterval) {
        updateBunkerDoor()                                 // M11 r1
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if let scoop = ball.heldIn {
                ball.position = scoop.position
                body.velocity = .zero
                body.angularVelocity = 0
                if now >= ball.releaseAt {
                    ball.heldIn = nil
                    ball.scoopIgnoreUntil = now + TourTableLayout.scoopRecapture
                    body.affectedByGravity = true
                    body.velocity = scoop.ejectVelocity
                    kitSfx(.kickout)
                    // The kick-out clears the bank in front (no score), and the bank comes back up once the ball is
                    // through it: the eject would otherwise hit the standing drops from behind.
                    if scoop === missionScoop {
                        // Out through the subway at the top of the left inlane; the countdown resets behind it.
                        ball.position = TourTableLayout.missionSubwayExit
                        ball.previousPosition = ball.position
                        if blastDoor.isDown { countdownResetAt = now + TourTableLayout.bankResetDelay }   // M8 v4: not for a served ball
                        if modes.active != nil { stopSaveUntil = now + Self.stopSaveSeconds }   // M8 v3
                    } else if scoop === roverScoop {
                        sampleBank.filter { !$0.isDown }.forEach { $0.drop() }
                        sampleResetAt = now + TourTableLayout.bankResetDelay
                    }
                }
                continue
            }
            guard ball.isOnFloor, now >= ball.scoopIgnoreUntil else { continue }
            let v = body.velocity
            let from = CGPoint(x: ball.position.x - v.dx * lastStep, y: ball.position.y - v.dy * lastStep)
            // Caught by its path past the hole, or anywhere inside the bay / bunker (so no ball can rest in there).
            let p = ball.position
            guard let scoop = [missionScoop!, roverScoop!].first(where: { candidate in
                let inside = candidate === missionScoop ? TourTableLayout.inMissionBay(p) : TourTableLayout.inBunker(p)
                return (candidate.catches(from: from, to: p) || inside)
                    && !balls.contains(where: { $0.heldIn === candidate })
            }) else { continue }
            ball.heldIn = scoop
            ball.releaseAt = now + TourTableLayout.scoopHold
            body.affectedByGravity = false
            body.velocity = .zero
            scoop.flash()
            kitSfx(.holeIn)
            hitHaptic.impactOccurred(intensity: 0.8)
            Effects.burst(in: self, at: scoop.position, color: Self.wallColor, count: 20, speed: 180, lifetime: 0.5)
            labEvent(scoop === missionScoop ? "missionControl" : "rover")
            if scoop === roverScoop, extraBallLit { awardExtraBall() }   // M8 v7
            if scoop === missionScoop {
                shotMade("rocket")
                game.add(TourPoints.missionControl)
                showBanner("MISSION CONTROL")
                kitClip("tour_sfx_mission")                    // S5: radio chatter
                flashers.flash("rocket", times: 3)
                startNextStop()                            // M8 v1: the tour's next stop
            } else if roverLit {
                roverLit = false
                game.add(TourPoints.roverHome)
                showBanner("ROVER HOME · SAMPLES SAFE")
                modeEvent("rover")                         // M8 v2: Mars Recon's finish
            } else {
                game.add(TourPoints.rover)
                showBanner("ROVER")
            }
        }
    }

    // MARK: - Orbits and spinners (milestone 3 v1, placeholder scoring)

    /// The orbits' arm and made switches and the spinners, from the ball's move this frame (after physics; velocities and
    /// score only, as in a contact callback).
    private func orbitSwitches(_ ball: TourBall, from p0: CGPoint, to p: CGPoint) {
        guard let body = ball.physicsBody else { return }
        // The switches reach ~10 pt past their ends (TourSwitch's slack): count only a ball inside that lane, so a plunge
        // beside the lane wall or a ball grazing an inner wall's outside never arms or spins anything.
        let inLeftLane = p.x < 60
        let inRightLane = p.x > 504 && p.x < TourTableLayout.laneWallX
        for (i, sw) in [TourTableLayout.leftSpinnerSwitch, TourTableLayout.rightSpinnerSwitch].enumerated()
            where i < spinners.count && (i == 0 ? inLeftLane : inRightLane) && sw.crossing(from: p0, to: p) != .none {
            let v = body.velocity
            spinners[i].kick(ballSpeed: hypot(v.dx, v.dy))
            body.velocity = CGVector(dx: v.dx * TourSpinner.ballSpeedKept, dy: v.dy * TourSpinner.ballSpeedKept)
            labEvent("spinner")
        }
        // Table time: the Shot Lab runs physics at its pass's speed, so it keeps its own clock.
        var now = gameTime
        #if DEBUG
        if shotLab != nil { now = shotLabTime }
        #endif
        switch inLeftLane ? TourTableLayout.leftOrbitArm.crossing(from: p0, to: p) : .none {
        case .forward: ball.leftOrbitArmed = true; ball.leftOrbitArmedAt = now
        case .backward: ball.leftOrbitArmed = false
        case .none: break
        }
        switch inRightLane ? TourTableLayout.rightOrbitArm.crossing(from: p0, to: p) : .none {
        case .forward: ball.rightOrbitArmed = true; ball.rightOrbitArmedAt = now
        case .backward: ball.rightOrbitArmed = false
        case .none: break
        }
        let within = TourTableLayout.orbitMadeWithin
        switch TourTableLayout.orbitMade.crossing(from: p0, to: p) {
        case .forward where ball.leftOrbitArmed && now - ball.leftOrbitArmedAt < within:
            ball.leftOrbitArmed = false
            orbitMade("leftOrbit", banner: "LEFT ORBIT")
        case .backward where ball.rightOrbitArmed && now - ball.rightOrbitArmedAt < within:
            ball.rightOrbitArmed = false
            orbitMade("rightOrbit", banner: "RIGHT ORBIT")
        default:
            break
        }
    }

    /// M3 v7: the Moon ramp's switches, from the ball's move this frame (Monsoon's updateRampLayer, one ramp): the entry
    /// puts a floor ball on the ramp (backward = it fell back out), the made switch just past the crater scores the Moon
    /// and pauses the ball there, the exit puts it back on the floor above the left inlane. A ramp ball found far from the
    /// channel drops to the floor (the safety net).
    private func updateRampLayer(_ ball: TourBall, from p0: CGPoint, to p: CGPoint) {
        if ball.isOnFloor {
            // Review fix: the switch line's slack reaches past the mouth; only a ball inside the mouth goes up.
            if let ramp = ramps.first(where: { $0.entrySwitch.crossing(from: p0, to: p) == .forward
                                               && $0.distanceToCenterline(p) < TourTableLayout.moonMouthHalfWidth }) {
                ball.activeRamp = ramp
                ball.setLayer(.rampUp)
            }
            return
        }
        guard let ramp = ball.activeRamp else { ball.setLayer(.floor); return }
        switch ball.layer {
        case .floor:
            return
        case .rampUp:
            if ramp.entrySwitch.crossing(from: p0, to: p) == .backward {
                ball.setLayer(.floor)
            } else if ramp.madeSwitch.crossing(from: p0, to: p) == .forward {
                ball.setLayer(.rampDown)
                rampMade(ball, ramp)
            }
        case .rampDown:
            if ramp.exitSwitch.crossing(from: p0, to: p) == .forward {
                ball.setLayer(.floor)
            } else if ramp.madeSwitch.crossing(from: p0, to: p) == .backward {
                ball.setLayer(.rampUp)
            }
        }
        if !ball.isOnFloor, ramp.distanceToCenterline(p) > ramp.maxHalfWidth + TourTableLayout.ballRadius + 12 {
            ball.setLayer(.floor)
        }
    }

    /// Table time (the Shot Lab keeps its own clock).
    private var tableNow: TimeInterval {
        #if DEBUG
        if shotLab != nil || plungeProbe != nil || rocProbe != nil || rideProbe != nil { return shotLabTime }
        #endif
        return gameTime
    }

    /// M3 v7 / v14: the Moon or Saturn is made: score, then the ball pauses in its crater (placeholder for the locks).
    private func rampMade(_ ball: TourBall, _ ramp: TourRamp) {
        let saturn = ramp === saturnRamp
        labEvent(saturn ? "saturn" : "moon")
        game.add(saturn ? TourPoints.saturn : TourPoints.moon)
        hitHaptic.impactOccurred()
        kitClip("tour_sfx_ramp", gain: 0.8)
        showBanner(saturn ? "SATURN" : "MOON")
        flashers.flash(saturn ? "saturn" : "moon", times: 2)
        if moonMultiball { moonJackpot() }                   // M8 v4
        shotMade(saturn ? "saturn" : "moon")
        ball.holdReleaseHeading = saturn ? TourTableLayout.saturnReleaseHeading : TourTableLayout.moonReleaseHeading
        ball.holdReleaseSpeed = saturn ? TourTableLayout.saturnReleaseSpeed : TourTableLayout.moonReleaseSpeed
        ball.moonReleaseAt = tableNow + TourTableLayout.moonHold
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.velocity = .zero
        // M9 r1b (Aaron: the ball didn't sit in Saturn's cup): the made switch catches the ball wherever it crosses —
        // pressed to the turn's outer wall, a frame past the line — so it settles into the painted cup (the centreline
        // at the switch, where tools/tour_paint_planets.py put CRATER_MOON / CRATER_SATURN).
        let apex = saturn ? TourTableLayout.saturnApexDistance : TourTableLayout.moonApexDistance
        let (cup, _) = ramp.path.sample(at: apex + TourTableLayout.rampMadeAfterApex)
        #if DEBUG
        print("TOURCUP \(saturn ? "saturn" : "moon") ball \(ball.position) cup \(cup) off \(hypot(ball.position.x - cup.x, ball.position.y - cup.y))")
        #endif
        ball.position = cup
        if lockNextHold, !saturn {                           // M8 v4: Moonshot's first lock
            lockNextHold = false
            ball.lockOnRelease = true
        }
    }

    /// Holds paused balls still in the crater; on time, rolls each on down the wire (along the path past the crater).
    private func updateMoonHolds(_ now: TimeInterval) {
        guard !ramps.isEmpty else { return }
        for ball in balls {
            guard let due = ball.moonReleaseAt, let body = ball.physicsBody else { continue }
            if now < due {
                body.velocity = .zero
                continue
            }
            ball.moonReleaseAt = nil
            if ball.lockOnRelease {                          // M8 v4: into lunar orbit; a new ball to the plunger
                Effects.burst(in: self, at: ball.position, color: SKColor(white: 0.9, alpha: 1), count: 24, speed: 120,
                              lifetime: 0.6)
                removeBall(ball)
                placeBallOnPlunger()
                continue
            }
            body.affectedByGravity = true
            // The exact tangent at the crater (the path's sample gives the next point's heading, ~7° into the turn).
            let h = ball.holdReleaseHeading
            let v = ball.holdReleaseSpeed
            body.velocity = CGVector(dx: cos(h) * v, dy: sin(h) * v)
        }
    }

    private func orbitMade(_ event: String, banner: String) {
        labEvent(event)
        shotMade(event)
        game.add(TourPoints.orbit)
        hitHaptic.impactOccurred(intensity: 0.7)
        kitClip("tour_sfx_orbit", gain: 0.8)
        // M11 r2: during Mars Recon's samples step an orbit drops the next standing sample (scored and counted as a
        // sample hit by updateTargets, next frame, so the bank completes and opens the rover as before).
        if modes.active?.planet == "mars", modes.made == 0, !roverLit, sampleResetAt == nil,
           let next = sampleBank.first(where: { !$0.isDown }), next.registerHit() {
            pendingDrops.append(next)
            let n = sampleBank.filter { $0.isDown }.count + 1
            showBanner(n < sampleBank.count ? "SAMPLE \(n)/\(sampleBank.count)" : banner)
            flashers.flash("right", times: 2)
            return
        }
        showBanner(banner)
    }

    /// Turns the spinners; each half-turn scores, with one tick sound per 50 ms.
    private func updateSpinners(_ dt: CGFloat, _ now: TimeInterval) {
        for s in spinners where s.isSpinning {
            let spins = s.update(dt: dt)
            guard spins > 0 else { continue }
            game.add(TourPoints.spin * spins)
            modeEvent("spin", amount: spins)                     // M8 v5: Jupiter / Neptune
            if now - lastSpinSound >= 0.05 {
                lastSpinSound = now
                kitSfx(.spinner, gain: 0.8)
            }
        }
    }

    // MARK: - Saves

    /// Whether a ball that drains now is saved: once per player ball, while it waits on the plunger and for the first
    /// 10 s after launch.
    private var ballSaveNow: Bool {
        guard !ballSaveUsed else { return false }
        if let t = launchedAt { return gameTime - t <= TourTableLayout.ballSaveSeconds }
        return true
    }

    /// A lit kickback fires a ball draining down the left outlane straight back up it. Lit at the start of every ball.
    private func updateKickback() {
        guard kickbackLit, !nudge.tilted else { return }
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            let p = ball.position
            if p.x < TourTableLayout.kickbackMaxX, p.y < TourTableLayout.kickbackTriggerY, p.y > 0, body.velocity.dy < 0 {
                // From the lane centre, so it meets the R-O-C '/' where the sim says it turns into the table.
                ball.position.x = TourTableLayout.kickbackLaneX
                body.velocity = CGVector(dx: 0, dy: TourTableLayout.kickbackSpeed)
                setKickbackLit(false)
                bigHaptic.impactOccurred()
                Effects.burst(in: self, at: p, color: Self.wallColor, count: 18, speed: 240, lifetime: 0.4)
                cameraRig.shake(strength: 3, duration: 0.25)
                kitSfx(.kickout)                            // S2: the kickback's solenoid
                showBanner("KICKBACK")
                flashers.flash("left", times: 2)
                return
            }
        }
    }

    /// The raised rocket post drops a moment after it saves a ball.
    private func updateRocketPost(_ now: TimeInterval) {
        if rocketPostRaisePending { rocketPostRaisePending = false; setRocketPost(up: true) }
        if let due = rocketPostDropAt, now >= due { setRocketPost(up: false) }
    }

    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
        let label = SKLabelNode(text: "T6 M11 r12")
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
        #if DEBUG
        if TourTableView.cleanShot {                        // M10 r2: How to Play pictures — no tag; the camera's mapping
            buildTag.isHidden = true
            let c = cameraRig.node.position
            if Int(gameTime * 2) != cleanShotPrinted {
                cleanShotPrinted = Int(gameTime * 2)
                print("TOURMAP cam \(c.x) \(c.y) scale \(cameraRig.node.xScale) view \(size.width) \(size.height)")
            }
        }
        #endif
        let t = CACurrentMediaTime()
        let gap = t - fpsLastFrame
        fpsLastFrame = t
        if gap > 0.5 {
            fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
        } else {
            fpsFrames += 1
            fpsWorstGap = max(fpsWorstGap, gap)
            #if DEBUG
            if gap > 0.035 { print("HITCH \(Int(gap * 1000)) ms · \(game.banner ?? "-") · \(game.status ?? "-")") }   // M10 r1
            #endif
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
        var text = "\(fps)T6 M10 r5 \(effectiveCameraMode.tag) · \(speed)"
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
    private var focusBall: TourBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    private func placeBallOnPlunger() {
        wasOnPlunger = false
        launchedAt = nil
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // a tilt ends here
        game.tilted = false                                  // T6 M11 r8: scoring back on
        setSkillLane(nil)                                    // T6 M11 r9: a new ring for every served ball
        if !isAttractMode, starResetAt == nil, !starLanes.isEmpty {
            var ring = Int.random(in: 0..<starLanes.count, using: &labRandom)
            #if DEBUG
            if rulesLab != nil, !rulesFreeRing { ring = starLanes.count - 1 }   // Rules Lab: on R, where a straight plunge lands
            #endif
            setSkillLane(ring)
        }
        let r = TourTableLayout.ballRadius
        let ball = TourBall(at: CGPoint(x: TourTableLayout.laneCenterX, y: TourTableLayout.plungerRestTop + r + 2))
        ball.isPlunge = true                       // M3 v3: the plunge flap is closed for it
        addChild(ball)
        balls.append(ball)
        servedBall = ball
    }

    private func removeBall(_ ball: TourBall) {
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
        if servedBall === ball { servedBall = nil }
    }

    private func removeAllBalls() {
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
        servedBall = nil
    }

    private func isOnPlunger(_ ball: TourBall) -> Bool {
        ball.position.x > TourTableLayout.laneWallX
            && ball.position.y < TourTableLayout.plungerRestTop + TourTableLayout.ballRadius * 3
    }

    private var plungerBall: TourBall? {
        balls.first(where: { isOnPlunger($0) })
    }

    private var isBallOnPlunger: Bool { plungerBall != nil }

    func newGame() {
        if liftoffFrozen || liftoffFreezePending { endLiftoffFreeze() }   // M9 r6
        planetWindow?.show(0, animated: false)             // M6 v11: every game's tour starts at Earth
        modes.reset()                                      // M8 v1
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tourStartAt"), i + 1 < args.count { modes.debugSkip(to: args[i + 1]) }
        if args.contains("-tourPluto") { modes.debugLightPluto() }     // M8 v9
        #endif
        stopSaveUntil = -1
        lockNextHold = false                               // M8 v4
        comboLast = nil; comboLinks = 0; comboUntil = nil    // M8 v7
        planetsVisitedThisGame = 0; ballShots = 0
        extraBallLit = false; extraBallGiven = false
        moonMultiball = false
        sunMultiball = false
        multiballSaveUntil = -1
        launches = 0
        updatePlanetArc()
        shotCounts.removeAll()                             // M7 v3: the ladders start empty
        updateShotArrows()
        fpsLow = 0
        #if DEBUG
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil                              // a new game stops the Shot Lab
        if !playLabStarting { stopPlayLab(saving: true) }   // and the Play Lab, unless it's starting its next game
        #endif
        isAttractMode = false
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        plunger.position = TourTableLayout.plungerRestPosition
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        starResetAt = nil
        setSkillLane(nil)                                    // T6 M11 r9
        starLanes.forEach { $0.isLit = false }
        sun?.setLevel(0)
        setKickbackLit(true)
        pendingDrops.removeAll()
        blastDoor.raise()
        updateShotArrows()
        countdownLeft = TourTableLayout.countdownHits
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-tourLabFreeze") { countdownLeft = 1 }   // M9 r6 test: liftoff soon
        #endif
        showCountdown()
        lastRocketHit = -1
        sampleBank.forEach { $0.raise() }
        rocketStandups.forEach { $0.isLit = false }
        roverLit = false
        countdownResetAt = nil
        sampleResetAt = nil
        rocketClearAt = nil
        rocketPostRaisePending = false
        setRocketPost(up: false)
        ballSaveUsed = false
        game.reset()
        modeStatusSecond = -1
        updateModeStatus()
        placeBallOnPlunger()
        refreshCamera()
    }

    private func showBanner(_ text: String) {
        #if DEBUG
        rulesLab?.log(text)
        playLab?.banner(text)
        labObjective(forBanner: text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + TourTableLayout.bannerSeconds
    }

    /// S3: the ball rolling — the fastest ball on the floor and moving (not cradled, held in a hole or crater, on a ramp
    /// or the plunger) sets the loop: silent under 80 pt/s, then louder (12 → 62% of the player's volume) and higher
    /// (0.75 → 1.35) up to 1,680 pt/s.
    private func updateRollSound(_ dt: CGFloat) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { kit.stopRoll(); return }
        #endif
        var speed: CGFloat = 0
        for b in balls where b.isOnFloor && b.heldIn == nil && b.moonReleaseAt == nil && !isOnPlunger(b) {
            if let v = b.physicsBody?.velocity { speed = max(speed, hypot(v.dx, v.dy)) }
        }
        let x = Float(max(0, min(1, (speed - 80) / 1600)))
        let volume: Float = x > 0 ? (0.12 + 0.5 * x) * Float(settings.soundVolume) : 0
        kit.setRoll(volume: volume, rate: 0.75 + 0.6 * x, dt: Float(dt))
    }

    /// S4: Grand Tour's own space sounds (tools/tour_make_sfx.py), decoded once on the kit player.
    private static let spaceClips = ["tour_sfx_liftoff", "tour_sfx_mission", "tour_sfx_stopStart", "tour_sfx_visited",
                                     "tour_sfx_lost", "tour_sfx_jackpot", "tour_sfx_superJackpot", "tour_sfx_ramp",
                                     "tour_sfx_orbit", "tour_sfx_lanes", "tour_sfx_ballSave", "tour_sfx_drain"]
    /// S5: each stop's start stinger at its own pitch (inner planets higher, the giants lower, the Sun and Pluto bright).
    private static let stopPitch: [String: Float] = [
        "mercury": 1.12, "venus": 1.06, "mars": 1.0, "moon": 0.94, "jupiter": 0.84, "saturn": 0.89,
        "uranus": 0.97, "neptune": 0.8, "sun": 1.2, "pluto": 1.26]

    /// S6: the background bed (tools/tour_make_sfx.py, seamless 8 s loops): one layer at a time, crossfading.
    private static let bedLoops = ["tour_bed_idle", "tour_bed_stop", "tour_bed_multi"]
    /// The bed's level under everything else, × the player's volume.
    private static let bedLevel: Float = 0.22

    /// S6: multiball (Moonshot, the Sun) → the driving layer; a stop running → the darker ticking one; otherwise the
    /// airy idle pad. Silent after game over and for an unwatched robot.
    private func updateBed(_ dt: CGFloat) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { kit.stopLoops(); return }
        #endif
        let level = game.isGameOver ? 0 : Self.bedLevel * Float(settings.soundVolume)
        let layer = anyMultiball ? "tour_bed_multi" : (modes.active != nil ? "tour_bed_stop" : "tour_bed_idle")
        for name in Self.bedLoops { kit.setLoop(name, target: name == layer ? level : 0) }
        kit.stepLoops(dt: Float(dt))
    }

    /// S4: one of the table's own clips, like kitSfx.
    private func kitClip(_ name: String, gain: Float = 1, rate: Float = 1) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { return }
        #endif
        kit.preload(Self.spaceClips)                       // no-op once loaded
        kit.play(clip: name, volume: Float(settings.soundVolume) * gain, rate: rate)
    }

    /// S1: a kit sound at the player's volume × `gain`, `rate` < 1 lower (silent for an unwatched robot, like sfx).
    private func kitSfx(_ s: KitSound, gain: Float = 1, rate: Float = 1) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { return }
        #endif
        kit.play(s, volume: Float(settings.soundVolume) * gain, rate: rate)
    }


    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        #if DEBUG
        if shotLab != nil { return }               // the robot has the flippers
        #endif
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
        return p.x > b.width * TourTableLayout.plungerZoneMinX && p.y > b.height * TourTableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), TourTableLayout.plungerMaxPull)
                plunger.position.y = TourTableLayout.plungerRestPosition.y - plungerPull
            case .left, .right:
                // A quick flick of a flipper finger nudges the table.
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
        guard !liftoffFrozen else { return }              // M9 r6: presses do nothing; a held flipper stays up
        var left = activeTouches.values.contains(.left) || padLeft || robotLeft
        var right = activeTouches.values.contains(.right) || padRight || robotRight
        #if DEBUG
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }      // tilted: dead flippers until the next ball
        if left && !leftFlipper.isPressed { rotateLanes(by: -1); kitSfx(.flipper) }
        if right && !rightFlipper.isPressed { rotateLanes(by: 1); kitSfx(.flipper) }
        if !left && leftFlipper.isPressed { kitSfx(.flipper, gain: 0.4, rate: 0.85) }   // S1: the release, softer
        if !right && rightFlipper.isPressed { kitSfx(.flipper, gain: 0.4, rate: 0.85) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
    }

    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver, !liftoffFrozen else { return }   // M9 r6
        let free = balls.filter { !isOnPlunger($0) }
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
            game.tilted = true                               // T6 M11 r8: nothing scores until the next ball
            updateFlippers()                                 // the flippers drop
        }
    }

    private func releaseNonTouchControls() {
        for (touch, kind) in activeTouches where kind == .plunger { activeTouches.removeValue(forKey: touch) }
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        padPullByA = false
        plungerPull = 0
        plunger?.position = TourTableLayout.plungerRestPosition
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
        plunger?.position = TourTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releasePlunger() {
        let maxPull = TourTableLayout.plungerMaxPull
        let power = plungerPull < 4 ? TourTableLayout.tapLaunchPower : plungerPull / maxPull
        if let body = plungerBall?.physicsBody {
            let speed = TourTableLayout.minLaunchSpeed
                + power * (TourTableLayout.maxLaunchSpeed - TourTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
        }
        plunger.run(.move(to: TourTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    /// Game controller, every frame of play: shoulders/triggers flip, A held or the right stick pulled down works the
    /// plunger (released = launch, with the furthest pull reached). Touches keep working alongside.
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
            plungerPull = pull * TourTableLayout.plungerMaxPull
            plunger.position.y = TourTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            // A quick press of A (under 4 pt of pull) is a medium launch; a stick barely nudged does nothing.
            let peak = padPeakPull * TourTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = TourTableLayout.plungerRestPosition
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
        if liftoffFreezePending { beginLiftoffFreeze() }   // M9 r6
        if liftoffFrozen {
            kit.stopRoll()                                  // S3: the ball is held, so is its sound
            liftoffFreezeLeft -= step
            lastStep = CGFloat(step)                 // the camera still eases and its shake still dies away
            if liftoffFreezeLeft <= 0 { endLiftoffFreeze() }
            return
        }
        gameTime += step
        let now = gameTime
        #if DEBUG
        if shotLab != nil {                        // Shot Lab: the robot's frame instead of a game frame
            updateShotLab(CGFloat(step))
            return
        }
        if rocProbe != nil {
            updateRocProbe(CGFloat(step))
            return
        }
        if rideProbe != nil {
            updateRideProbe(CGFloat(step))
            return
        }
        if plungeProbe != nil {                    // plunge probe: fires plunges at set powers and logs the ball
            updatePlungeProbe(CGFloat(step))
            return
        }
        #endif
        if isAttractMode { return }

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        #if DEBUG
        updatePlayLab(now)
        rulesLab?.update(now: now)
        #endif
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateGates()
        updateLanes(now)
        updateRocketPost(now)
        updateTargets(now)
        updateScoops(now)
        updateSpinners(dt, now)
        updateMoonHolds(now)
        updateMode(now)
        updateCombo(now)
        updateRollSound(dt)                                 // S3
        updateBed(dt)                                       // S6

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

        // Launch = the frame the served ball leaves the plunger area.
        var onPlunger = false
        if let served = servedBall { onPlunger = isOnPlunger(served) }
        if wasOnPlunger && !onPlunger && servedBall != nil {
            launchedAt = now
            kitSfx(.plungerRelease)
        }
        wasOnPlunger = onPlunger
        updateKickback()

        // Drain: remove every ball off the bottom; a ball is lost only when none are left.
        let drained = balls.filter { $0.position.y < -TourTableLayout.ballRadius * 3 }
        if !drained.isEmpty {
            drained.forEach { removeBall($0) }
            if anyMultiball {                                // M8 v4: Moonshot's save, then down to one ball = over
                if now < multiballSaveUntil {
                    drained.forEach { _ in serveFromMissionControl(after: 0.8) }
                    showBanner("BALL SAVED")
                } else if balls.count <= 1 {
                    endMoonMultiball()
                }
            }
            if balls.isEmpty, nextBallAt == nil {
                let stopSave = now < stopSaveUntil                // M8 v3: a stop's start has its own save
                if ballSaveNow || stopSave, !nudge.tilted {
                    if stopSave { stopSaveUntil = -1 } else { ballSaveUsed = true }
                    game.ballSaved()
                    showBanner("BALL SAVED"); kitClip("tour_sfx_ballSave")
                    bigHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else {
                    ballSaveUsed = false             // the next ball gets its own save
                    cameraRig.shake(strength: 4, duration: 0.3)
                    kitClip("tour_sfx_drain")
                    failMode(drained: true)          // M8 v1: a drained stop restarts at the next Mission Control
                    awardBonus()                     // M8 v7
                    game.ballDrained()
                    if !game.isGameOver {
                        nextBallAt = now + (game.bonusText == nil ? 1.0 : 2.5)
                        setKickbackLit(true)         // every ball starts with the kickback lit
                    }
                }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            game.bonusText = nil                     // M8 v7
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

    /// Hot inlane feeds: a ball rolling down an inlane is held to InlaneGovernor.maxSpeed (800 pt/s) so a held-up
    /// flipper can trap it.
    private func governInlanes() {
        for ball in balls {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: TourTableLayout.leftLaneGuide,
                                                 mirrorSum: TourTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    override func didSimulatePhysics() {
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            // The flip assist: a flip gives the ball its full speed on long steps too (off at 120 Hz steps).
            let r = TourTableLayout.ballRadius
            leftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
            rightFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
            if ball.isOnFloor { keepOutOfRocBank(ball, body) }   // 12-05: the R-O-C wedge
            if ball.isOnFloor { keepInsideSideWalls(ball, body) }   // M11 r6: the launch-gate escape
            if ball.isOnFloor { keepOnTable(ball, body) }   // M11 r12: the top arch and the aprons
            let v = body.velocity
            let speed = hypot(v.dx, v.dy)
            if speed > TourTableLayout.maxBallSpeed {
                let scale = TourTableLayout.maxBallSpeed / speed
                body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
            }
            // A plunge crossing the launch gate going up swings the flap (read before previousPosition moves on).
            let low = TourTableLayout.gateLow, high = TourTableLayout.gateHigh
            let gx = high.x - low.x, gy = high.y - low.y
            let p0 = ball.previousPosition, p = ball.position
            let wasAbove = gx * (p0.y - low.y) - gy * (p0.x - low.x) > 0
            let above = gx * (p.y - low.y) - gy * (p.x - low.x) > 0
            updateRampLayer(ball, from: p0, to: p)       // M3 v7: the Moon ramp
            ball.rampHeight = ball.isOnFloor ? 0 : (ball.activeRamp?.height(at: p) ?? 0)
            if ball.isOnFloor, !wasAbove, above, body.velocity.dy > 0, p.x > low.x, p.x < high.x { swingLaunchGate() }
            // Floor switches count floor balls only (the Moon's wire runs over the left orbit lane).
            if ball.isOnFloor { orbitSwitches(ball, from: p0, to: p) }
            // M3 v3: a ball passing the top orbit gate going left (a right-orbit loop, a plunge) swings its flap.
            let gx0 = TourTableLayout.orbitGateTop.x
            if ball.isOnFloor, p0.x >= gx0, p.x < gx0, p.y > TourTableLayout.orbitGateBottom.y, let flap = orbitGateFlap,
               flap.action(forKey: "swing") == nil {
                flap.run(.sequence([.rotate(toAngle: -1.3, duration: 0.07, shortestUnitArc: true),
                                    .rotate(toAngle: 0, duration: 0.5, shortestUnitArc: true)]), withKey: "swing")
            }
            ball.previousPosition = ball.position
            ball.updateLook()
        }
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: liftoffFrozen ? liftoffFocus : focusBall, mode: effectiveCameraMode,
                         dt: lastStep)                // M9 r6: the launch, not the ball, while liftoff holds play
        // M5 v4: parallax. Raised parts slide with the camera; a floor ball by its own height, a ball held in a crater by
        // the Moon's, a ball riding a ramp by the ramp's height under it (M9 r1: the ramp pictures bend with it).
        // Balls ease so nothing jumps.
        let cam = cameraRig.node.position
        parallax.update(camera: cam)
        for ball in balls {
            let h: CGFloat = ball.isOnFloor ? TourTableLayout.ballRadius
                : (ball.moonReleaseAt != nil ? TourTableLayout.ballRadius + TourTableLayout.rampTopHeight
                                             : TourTableLayout.ballRadius + ball.rampHeight)
            let goal = parallax.shift(at: ball.position, height: h, camera: cam)
            ball.parallaxShift = CGPoint(x: ball.parallaxShift.x + (goal.x - ball.parallaxShift.x) * 0.35,
                                         y: ball.parallaxShift.y + (goal.y - ball.parallaxShift.y) * 0.35)
        }
        placeBuildTag()
    }

    #if DEBUG
    /// M5 v6: the pause card's lighting button cycles flash → steady → off (look and frame-rate test).
    func debugCycleLighting() -> String {
        TourLighting.mode = (TourLighting.mode + 1) % 3
        applyLightingMode()
        return Self.lightingLabel
    }
    static var lightingLabel: String { ["Lights: flash", "Lights: steady", "Lights: off"][TourLighting.mode] }
    #endif

    /// M5 v6: applies TourLighting.mode to every bumper and ball.
    private func applyLightingMode() {
        for b in bumpers { b.applyLightingMode() }
        for ball in balls { ball.visual.lightingBitMask = TourLighting.spriteMask }
    }

    #if DEBUG
    /// M5 v4: the pause card's parallax button cycles off → ×1 → ×2, to judge the look and the frame rate.
    func debugCycleParallax() -> String {
        parallax.strength = parallax.strength >= 2 ? 0 : parallax.strength + 1
        return parallax.strength == 0 ? "Parallax: off" : "Parallax: ×\(Int(parallax.strength))"
    }
    #endif

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        if a.categoryBitMask == TourPhysicsCategory.ball {
            ballBody = a; other = b
        } else if b.categoryBitMask == TourPhysicsCategory.ball {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? TourBall, let node = other.node else { return }

        switch other.categoryBitMask {
        case TourPhysicsCategory.slingshot:
            // The kicking face is a child of the slingshot node.
            if let sling = node.parent as? TourSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                labEvent("sling")
                game.add(TourPoints.slingshot)
                hitHaptic.impactOccurred(intensity: 0.6)
                Effects.burst(in: self, at: ballNode.position, color: Self.wallColor, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                kitSfx(.sling)
            }
        case TourPhysicsCategory.bumper:
            // The raised rocket post saved a ball: it scores, flashes and drops a moment later.
            if let bumper = node as? TourBumper,
               bumper.hit(ball: ballBody, ballPosition: ballNode.position, at: gameTime) {
                labEvent("bumper")
                game.add(TourPoints.bumper)
                modeEvent("bumper")                              // M8 v5: Neptune
                hitHaptic.impactOccurred(intensity: 0.8)
                kitSfx(.bumper)
            } else if node === rocketPost, rocketPostUp, rocketPostDropAt == nil {
                rocketPostDropAt = gameTime + TourTableLayout.rocketPostDropDelay
                game.add(TourPoints.rocketPost)
                bigHaptic.impactOccurred()
                Effects.burst(in: self, at: TourTableLayout.rocketPost, color: Self.rocketColor, count: 16,
                              speed: 200, lifetime: 0.35)
                kitClip("tour_sfx_ballSave")
                showBanner("ROCKET POST SAVE")
            }
        case TourPhysicsCategory.target:
            // The plate carrying the body is a child of the target node.
            if let drop = node.parent as? TourDropTarget {
                if drop.registerHit() { pendingDrops.append(drop) }
            } else if let standup = node.parent as? TourStandup {
                hitStandup(standup)
            }
        case TourPhysicsCategory.rollover:
            if let lane = node as? TourRollover {
                if starLanes.contains(where: { $0 === lane }) {
                    labEvent("star")
                    checkSkillShot(lane)                     // T6 M11 r9
                    starOver(lane, at: gameTime)
                } else {
                    labEvent("lane")
                    rollOver(lane, at: gameTime)
                }
            }
        default:
            break
        }
    }
}

extension TourTableScene {
    /// M8: a Play Lab objective that isn't a banner (stops started, visited, lost). A no-op in Release builds (it sat
    /// inside the DEBUG block until 2026-12-10, so Release builds didn't compile since M8).
    fileprivate func labMark(_ name: String) {
        #if DEBUG
        playLab?.objective(name, now: gameTime)
        #endif
    }

    /// A shot event for the labs (a no-op in play and in Release builds).
    fileprivate func labEvent(_ name: String) {
        #if DEBUG
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)
        rulesLab?.log("event:" + name)
        #endif
    }
}

#if DEBUG
extension TourTableScene {
    /// Starts the robot: it takes over the flippers and sweeps flip timings from a cradled ball on each flipper at
    /// 120 Hz and 60 Hz physics steps (~25 min in the Simulator). Menu or a new game stops it.
    func debugStartShotLab() {
        stopPlayLab(saving: true)
        isAttractMode = false
        removeAllBalls()                           // M3 v7 review: no ball left mid Moon hold on the game clock
        shotLabTime = 0
        shotLab = ShotLab(host: self)
        refreshCamera()
    }

    /// DEBUG: fires a plunge at each power (0.40 … 1.00) at 120 Hz steps (physics speed 0.5 at the Simulator's 60 fps)
    /// and prints the ball every 1/30 s as `PROBE power t x y vx vy`, 4 s a plunge; then quits. Read with
    /// `xcrun simctl launch --console-pty`.
    func debugPlungeProbe() {
        isAttractMode = false
        removeAllBalls()
        placeBallOnPlunger()
        plungeProbe = (powers: stride(from: 0.4, through: 1.0001, by: 0.1).map { CGFloat($0) }, power: 0, t: 0, logT: 0, fired: false)
    }

    /// DEBUG (M4 v2): fires balls at the R-O-C bank like the Play Lab's trapping flips (from (200, 370), 2,000–3,000
    /// pt/s at 115–135°) and drops one inside its outline; prints `ROC i x y IN/out trapped?` after 2 s each, then quits.
    func debugRocProbe() {
        isAttractMode = false
        removeAllBalls()
        var cases: [(p: CGPoint, v: CGVector)] = [(CGPoint(x: 30, y: 575), .zero), (CGPoint(x: 40, y: 640), .zero)]
        for speed in stride(from: 2000.0, through: 3400.0, by: 350.0) {
            for deg in stride(from: 110.0, through: 140.0, by: 2.0) {
                let a = CGFloat(deg) * .pi / 180
                cases.append((CGPoint(x: 200, y: 370), CGVector(dx: cos(a) * CGFloat(speed), dy: sin(a) * CGFloat(speed))))
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-rocAim") {   // 12-05: the Play Lab's (55, 600) wedge
            cases = []
            for o in [CGPoint(x: 271, y: 273), CGPoint(x: 300, y: 240)] {
                for speed in stride(from: 1800.0, through: 3200.0, by: 350.0) {
                    for deg in stride(from: 116.0, through: 132.0, by: 1.0) {
                        let a = CGFloat(deg) * .pi / 180
                        cases.append((o, CGVector(dx: cos(a) * CGFloat(speed), dy: sin(a) * CGFloat(speed))))
                    }
                }
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-rocWedge") {  // 12-05: a ball left in the wedge, still
            cases = [(CGPoint(x: 54, y: 600), .zero), (CGPoint(x: 55, y: 600), .zero), (CGPoint(x: 52, y: 602), .zero),
                     (CGPoint(x: 47, y: 591), .zero), (CGPoint(x: 54, y: 600), CGVector(dx: -720, dy: 1080))]
        }
        if ProcessInfo.processInfo.arguments.contains("-escapeProbe") {   // M11 r6: the (631, 997) launch-gate escape (any ESCAPE line = a ball left the table)
            cases = [(CGPoint(x: 247, y: 772), CGVector(dx: 1341, dy: 1692)),
                     (CGPoint(x: 392.3, y: 907.4), CGVector(dx: 1682, dy: 775)),
                     (CGPoint(x: 450, y: 850), CGVector(dx: 1600, dy: 0)),
                     (CGPoint(x: 450, y: 950), CGVector(dx: 1600, dy: 0)),
                     (CGPoint(x: 450, y: 950), CGVector(dx: 600, dy: 0))]
            for speed in stride(from: 1200.0, through: 2400.0, by: 300.0) {
                for deg in stride(from: 10.0, through: 40.0, by: 5.0) {
                    let a = CGFloat(deg) * .pi / 180
                    cases.append((CGPoint(x: 392, y: 907), CGVector(dx: cos(a) * CGFloat(speed), dy: sin(a) * CGFloat(speed))))
                }
            }
        }
        rocProbe = (cases: cases, t: 99, inside: false)
    }

    /// DEBUG (M4 v3): releases a ball from the Moon's and Saturn's craters (on the way down, as after the hold) at 240…640
    /// pt/s and prints `RIDE moon|saturn speed EXIT|BACK x y t` — EXIT = left the wire at its end (the inlane), BACK = fell
    /// back down the climb to the mouth. Then quits.
    func debugRideProbe() {
        isAttractMode = false
        removeAllBalls()
        var cases: [(saturn: Bool, speed: CGFloat)] = []
        for saturn in [false, true] { for v in stride(from: 240.0, through: 640.0, by: 40.0) { cases.append((saturn, CGFloat(v))) } }
        rideProbe = (cases: cases, saturn: false, speed: 0, t: 99, topY: 0)
    }

    fileprivate func updateRideProbe(_ realDt: CGFloat) {
        guard var probe = rideProbe else { return }
        physicsWorld.speed = 0.5
        let dt = realDt * 0.5
        shotLabTime += TimeInterval(dt)
        lastStep = dt
        leftFlipper.step(dt: dt); rightFlipper.step(dt: dt)
        updateGates(); updateLanes(shotLabTime)
        probe.t += dt
        let ball = balls.first
        if let b = ball { probe.topY = max(probe.topY, b.position.y) }
        if let b = ball, b.isOnFloor || probe.t > 5 {
            let exit = b.position.y < 520
            print(String(format: "RIDE %@ %.0f %@ %.0f %.0f %.2f top %.0f", probe.saturn ? "saturn" : "moon", probe.speed,
                         exit ? "EXIT" : (b.isOnFloor ? "BACK" : "STUCK"), b.position.x, b.position.y, probe.t, probe.topY))
            removeAllBalls()
        }
        if balls.isEmpty {
            guard !probe.cases.isEmpty else { print("RIDE done"); exit(0) }
            let c = probe.cases.removeFirst()
            guard let ramp = c.saturn ? saturnRamp : moonRamp else { return }
            let d = (c.saturn ? TourTableLayout.saturnApexDistance : TourTableLayout.moonApexDistance) + TourTableLayout.rampMadeAfterApex
            let (p, _) = ramp.path.sample(at: d)
            let h = c.saturn ? TourTableLayout.saturnReleaseHeading : TourTableLayout.moonReleaseHeading
            shotLabPlaceBall(at: p, velocity: CGVector(dx: cos(h) * c.speed, dy: sin(h) * c.speed))
            if let b = balls.last { b.activeRamp = ramp; b.setLayer(.rampDown) }
            probe.saturn = c.saturn; probe.speed = c.speed; probe.t = 0; probe.topY = p.y
        }
        rideProbe = probe
    }

    private static func inRocOutline(_ p: CGPoint) -> Bool {
        let a = CGPoint(x: 20, y: 530), c = CGPoint(x: 86.3, y: 672.3), d = CGPoint(x: 20, y: 714.3)
        func side(_ u: CGPoint, _ v: CGPoint) -> CGFloat { (v.x - u.x) * (p.y - u.y) - (v.y - u.y) * (p.x - u.x) }
        return p.x > 20 && side(a, c) > 0 && side(c, d) > 0
    }

    fileprivate func updateRocProbe(_ realDt: CGFloat) {
        guard var probe = rocProbe else { return }
        physicsWorld.speed = 0.5
        let dt = realDt * 0.5
        shotLabTime += TimeInterval(dt)
        lastStep = dt
        leftFlipper.step(dt: dt); rightFlipper.step(dt: dt)
        updateGates(); updateLanes(shotLabTime); updateTargets(shotLabTime)
        probe.t += dt
        if let b = balls.first, Self.inRocOutline(b.position) { probe.inside = true }
        if ProcessInfo.processInfo.arguments.contains("-escapeProbe"), let b = balls.first,
           b.position.x > 584 || b.position.y > 1295 {
            print(String(format: "ESCAPE case %d at %.0f %.0f", probe.cases.count, b.position.x, b.position.y))
        }
        if probe.t > 2 {
            if let b = balls.first {
                let n = probe.cases.count
                let v = b.physicsBody?.velocity ?? .zero
                let still = hypot(v.dx, v.dy) < 5 && b.position.y > 100
                print(String(format: "ROC %d %.0f %.0f %@ %@", n, b.position.x, b.position.y,
                             probe.inside ? "wentIN" : "out",
                             Self.inRocOutline(b.position) ? "TRAPPED" : (still ? "STILL" : "free")))
            }
            removeAllBalls()
            guard !probe.cases.isEmpty else { print("ROC done"); exit(0) }
            let c = probe.cases.removeFirst()
            shotLabPlaceBall(at: c.p, velocity: c.v)
            probe.t = 0; probe.inside = false
        }
        rocProbe = probe
    }

    fileprivate func updatePlungeProbe(_ realDt: CGFloat) {
        guard var probe = plungeProbe else { return }
        physicsWorld.speed = 0.5
        let dt = realDt * 0.5
        shotLabTime += TimeInterval(dt)
        let now = shotLabTime
        lastStep = dt
        leftFlipper.step(dt: dt); rightFlipper.step(dt: dt)
        updateGates(); updateLanes(now); updateSpinners(dt, now); updateMoonHolds(now)
        probe.t += dt
        if !probe.fired, probe.t > 0.5 {
            guard !probe.powers.isEmpty else { print("PROBE done"); exit(0) }
            probe.power = probe.powers.removeFirst()
            plungerPull = probe.power * TourTableLayout.plungerMaxPull
            releasePlunger()
            probe.fired = true; probe.t = 0; probe.logT = 0
            print("PROBE fire \(probe.power)")
        } else if probe.fired {
            if probe.t >= probe.logT, let b = servedBall, let v = b.physicsBody?.velocity {
                print(String(format: "PROBE %.1f %.3f %.0f %.0f %.0f %.0f %@", probe.power, probe.t, b.position.x, b.position.y,
                             v.dx, v.dy, b.isPlunge ? "P" : "-"))
                probe.logT += 1.0 / 30
            }
            if probe.t > 4 {
                removeAllBalls(); placeBallOnPlunger()
                probe.fired = false; probe.t = 0
            }
        }
        plungeProbe = probe
    }

    /// The robot's frame: only what the physics and shot detection need (no serving, drains, saves or banners).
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
        slingshots.forEach { $0.settle() }
        governInlanes()
        updateGates()
        updateLanes(now)
        updateTargets(now)
        updateScoops(now)
        updateSpinners(dt, now)
        updateMoonHolds(now)
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabResetTable()
            game.banner = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()          // launched by tools/shotlab_run.sh grandtour → quit
        }
    }
}

extension TourTableScene: ShotLabHost {
    var shotLabTableName: String { "Grand Tour" }

    /// The shots a player aims for end a trial; slings and lanes are noted only.
    var shotLabMajorEvents: Set<String> {
        let base: Set<String> = ["rocket", "missionControl", "rover", "sample", "roc", "leftOrbit", "rightOrbit", "moon", "saturn", "ketK", "ketE", "ketT"]
        // M11 r1: with the rover lit an orbit is the way INTO the rover (through the bunker's trap door), so in the
        // `rover` scenario a made orbit doesn't end the trial: it ends at the rover, or wherever the ball goes next.
        // M11 r2: likewise in `mars`, where an orbit drops a sample (the "sample" event comes the next frame).
        return ShotLab.launchScenario == "rover" || ShotLab.launchScenario == "mars"
            ? base.subtracting(["leftOrbit", "rightOrbit"]) : base
    }

    /// Left and right flippers, cradled as on the other tables: 40 pt out and 14 above the raised flipper.
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = TourTableLayout.flipperTravel - TourTableLayout.flipperRestAngle      // 30° above horizontal
        let along: CGFloat = 40, above: CGFloat = 14
        let l = TourTableLayout.leftFlipperPivot
        let left = CGPoint(x: l.x + along * cos(up) - above * sin(up), y: l.y + along * sin(up) + above * cos(up))
        let right = CGPoint(x: TourTableLayout.mirrorSum - left.x, y: left.y)
        let ix = TourTableLayout.laneGuideX + 17, iy = TourTableLayout.laneGuideTop + 10
        let r = TourTableLayout.rightFlipperPivot
        return [ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                    starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "right", pivot: r, cradle: right,
                                    starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: TourTableLayout.mirrorSum - ix, inlaneTopY: iy))]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        if index == 0 { leftFlipper.isPressed = pressed } else { rightFlipper.isPressed = pressed }
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = TourBall(at: point)
        addChild(ball)
        balls.append(ball)
    }

    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    /// Every ball gone, targets up, the countdown back to 5, no saves lit, scoops empty.
    func shotLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        starResetAt = nil
        starLanes.forEach { $0.isLit = false }
        sun?.setLevel(0)
        pendingDrops.removeAll()
        blastDoor.raise()
        countdownLeft = TourTableLayout.countdownHits
        showCountdown()
        lastRocketHit = -1
        sampleBank.forEach { $0.raise() }
        rocketStandups.forEach { $0.isLit = false }
        roverLit = false
        countdownResetAt = nil
        sampleResetAt = nil
        rocketClearAt = nil
        rocketPostRaisePending = false
        setRocketPost(up: false)
        setKickbackLit(false)
        // 2026-12-09 (Play Lab, lab only): `-shotlab-scenario rover` measures the rover hole as Mars Recon's second
        // step has it — the sample bank down and the rover lit. (`mars` is the bank up with the longer sweep below.)
        if ShotLab.launchScenario == "rover" {
            sampleBank.forEach { $0.drop() }
            roverLit = true
        }
        // M11 r2 (lab only, Aaron 12-09): `mars` measures Mars Recon's samples step, so every trial starts with Mars
        // Recon freshly running (bank up, orbits lit).
        if ShotLab.launchScenario == "mars" {
            if modes.active != nil { _ = modes.fail() }
            modes.debugSkip(to: "mars")
            startNextStop()
        }
    }

    /// 2026-12-09 (Play Lab, lab only): the Mars scenarios sweep later flips than the standard 0.20–0.58 s. The sample
    /// bank was only ever hit at the very end of that range (0.558–0.567 s), so its window was cut off and the robots
    /// had no flip for the samples or the rover: nobody finished Mars Recon in 240 baseline games.
    var shotLabCradleDelays: ClosedRange<Double> {
        ShotLab.launchScenario == "mars" || ShotLab.launchScenario == "rover" ? 0.20...0.80
            : ShotLab.minDelay...ShotLab.maxDelay
    }

    /// Where shots cross just below the rocket's hull and at the shot line (the ramp mouths' height).
    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "hull", y: TourTableLayout.blastDoor.y - 30),
         ShotLab.Probe(name: "shotLine", y: 600)]
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }
}
#endif

extension TourTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}

#if DEBUG
// MARK: - M4 v1: the Play Lab host (Monsoon's pattern). Robot players at four skills, 120 Hz and 60 Hz passes; the
// report says what a player meets and which shots get made. No rules yet, so the objectives are the M1–M3 banners.
extension TourTableScene: PlayLabHost {
    var playLabTableName: String { "Grand Tour" }
    var playLabBallRadius: CGFloat { TourTableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "orbt", text: "Light O-R-B-T in the lanes (rocket post up, +1X)"),
         PlayObjective(name: "multiplier", text: "Reach 2X or more"),
         PlayObjective(name: "star", text: "Light S-T-A-R in the top lanes"),
         PlayObjective(name: "countdown", text: "Hit the rocket's blast door (T-minus)"),
         PlayObjective(name: "liftoff", text: "Count down to liftoff (Mission Control opens)"),
         PlayObjective(name: "missionControl", text: "Shoot Mission Control after liftoff"),
         PlayObjective(name: "rocketWord", text: "Light R-O-C-K-E-T (both banks)"),
         PlayObjective(name: "moon", text: "Make the Moon ramp"),
         PlayObjective(name: "saturn", text: "Make the Saturn ramp"),
         PlayObjective(name: "leftOrbit", text: "Make the left orbit"),
         PlayObjective(name: "rightOrbit", text: "Make the right orbit"),
         PlayObjective(name: "samples", text: "Collect the three Mars samples (rover opens)"),
         PlayObjective(name: "rover", text: "Shoot the rover"),
         PlayObjective(name: "kickback", text: "Use the kickback"),
         PlayObjective(name: "rocketPostSave", text: "The rocket post saves a ball"),
         PlayObjective(name: "ballSaved", text: "The ball save saves a ball"),
         PlayObjective(name: "stopStarted", text: "Start a tour stop at Mission Control"),
         PlayObjective(name: "mercuryVisited", text: "Finish Mercury Dash"),
         PlayObjective(name: "venusVisited", text: "Finish Venus Veil"),
         PlayObjective(name: "marsVisited", text: "Finish Mars Recon"),
         PlayObjective(name: "moonVisited", text: "Finish Moonshot (first multiball jackpot)"),
         PlayObjective(name: "jackpot", text: "Score a Moonshot jackpot"),
         PlayObjective(name: "jupiterVisited", text: "Finish Jupiter Storm"),
         PlayObjective(name: "saturnVisited", text: "Finish Ring Runner"),
         PlayObjective(name: "uranusVisited", text: "Finish Uranus Roll"),
         PlayObjective(name: "neptuneVisited", text: "Finish Neptune Deep"),
         PlayObjective(name: "sunVisited", text: "Super jackpot: finish the Grand Tour"),
         PlayObjective(name: "combo", text: "Make a combo (two different shots within 4 s)"),
         PlayObjective(name: "extraBall", text: "Collect the extra ball at the rover"),
         PlayObjective(name: "bonus", text: "Score an end-of-ball bonus"),
         PlayObjective(name: "stopTimedOut", text: "A stop runs out of time"),
         PlayObjective(name: "stopDrained", text: "A stop ends with a drain")]
    }

    /// Flip delays = the middle of each Shot Lab window (cradle): 120 Hz from shotlab-grand-tour-2026-11-09T14-12-00Z
    /// (left, v14) and 13-15-52Z (right, v12; nothing on the right moved since), 60 Hz from the same runs. At 60 Hz the
    /// left flipper's K-E-T band lands on T and Saturn has no window.
    /// M4 v7: inlane feeds from shotlab-grand-tour-inlane-2026-11-10T00-46-43Z (604 trials): the shot a flip makes with the
    /// ball this far (pt) from the pivot, bands of 3+ trials in 4 pt bins. From the inlane the right flipper's Moon band is
    /// wide (24–51 pt at 120 Hz — why the Moon is made ~2.4× as often as Saturn); Saturn has only a 2-trial band at 120 Hz.
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = TourTableLayout.flipperRestAngle
        return [PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: TourTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: false, cradle: specs[0].cradle, rightButton: false, upper: false,
                                 shots: PlayLabWindows.shots(table: "Grand Tour", flipper: "left", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Grand Tour", flipper: "left", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Grand Tour", flipper: "left", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Grand Tour", flipper: "left", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Grand Tour", flipper: "left", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Grand Tour", flipper: "left", sixty: true)),
                PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: TourTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: specs[1].cradle, rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "Grand Tour", flipper: "right", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Grand Tour", flipper: "right", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Grand Tour", flipper: "right", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Grand Tour", flipper: "right", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Grand Tour", flipper: "right", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Grand Tour", flipper: "right", sixty: true))]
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
        }
        var x = ["countdownLeft": countdownLeft, "rocketLit": rocketStandups.filter { $0.isLit }.count,
                 "tourNumber": modes.tourNumber, "planetsVisited": planetsVisitedThisGame]
        for (k, v) in game.bySource {                       // M8 v8: points by source, for the balance round
            x["pts_" + (k.split(separator: "(").first.map(String.init) ?? k), default: 0] += v
        }
        return x
    }

    func playLabStop() {
        game.isRobot = false
    }

    /// Starts the Play Lab (robot players at four skills, 120 Hz and 60 Hz passes, or as the launch arguments say).
    /// Menu or a new game stops it, saving the games played so far.
    func debugStartPlayLab() {
        shotLab = nil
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
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: !b.isOnFloor,
                               isHeld: b.heldIn != nil || b.moonReleaseAt != nil, onPlunger: isOnPlunger(b),
                               id: ObjectIdentifier(b).hashValue)
        }, wanted: robotWanted(), lanes: starResetAt == nil && !starLanes.isEmpty
            ? PlayRobotView.Lanes(xs: starLanes.map { $0.position.x }, y: starLanes[0].position.y, lit: starLanes.map { $0.isLit })
            : nil)
        runWatchdog(now, lab)
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge { applyNudge(direction) }
        if cmd.left != robotLeft || cmd.right != robotRight {
            robotLeft = cmd.left
            robotRight = cmd.right
            updateFlippers()
        }
        if let power = cmd.plunge, isBallOnPlunger {
            plungerPull = power * TourTableLayout.plungerMaxPull
            releasePlunger()
        }
    }

    /// M4 v4 (the R-O-C trap went unreported: Table 06 had no watchdog): a ball off the table, or one that hasn't moved 4 pt
    /// in 5 s while not held (scoop, crater), on the plunger or cradled, is recorded as an incident and served again
    /// (no ball lost), as on the Lamplight.
    private func runWatchdog(_ now: TimeInterval, _ lab: PlayLab) {
        let w = TourTableLayout.worldSize
        for ball in balls {
            let id = ObjectIdentifier(ball)
            let p = ball.position
            if !p.x.isFinite || !p.y.isFinite || p.x < -30 || p.x > w.width + 30 || p.y > w.height + 30 {
                watchdogRescue("offTable", ball, now, lab)
                continue
            }
            if ball.heldIn != nil || ball.moonReleaseAt != nil || isOnPlunger(ball) || isCradled(ball) || p.y < 0 {
                watchSpots[id] = (p, now)
                continue
            }
            if let spot = watchSpots[id], hypot(p.x - spot.0.x, p.y - spot.0.y) < 4 {
                if now - spot.1 > 5 { watchdogRescue("stuck", ball, now, lab) }
            } else {
                watchSpots[id] = (p, now)
            }
        }
    }

    /// A ball resting on a raised flipper is being held on purpose.
    private func isCradled(_ ball: TourBall) -> Bool {
        let specs = shotLabFlippers
        for (i, pressed) in [leftFlipper.isPressed, rightFlipper.isPressed].enumerated() where pressed {
            if hypot(ball.position.x - specs[i].cradle.x, ball.position.y - specs[i].cradle.y) < 30 { return true }
        }
        return false
    }

    private func watchdogRescue(_ kind: String, _ ball: TourBall, _ now: TimeInterval, _ lab: PlayLab) {
        let p = ball.position
        let x = p.x.isFinite ? Double(p.x) : -1, y = p.y.isFinite ? Double(p.y) : -1
        lab.incident(PlayIncident(kind: kind, x: x.rounded(), y: y.rounded(), upper: !ball.isOnFloor,
                                  time: lab.elapsed(now: now).rounded()))
        watchSpots[ObjectIdentifier(ball)] = nil
        removeBall(ball)
        if balls.isEmpty, nextBallAt == nil { nextBallAt = now + 0.5 }      // served again, no ball lost
        showBanner("WATCHDOG · \(kind == "stuck" ? "STUCK BALL" : "BALL OFF THE TABLE") AT \(Int(x)), \(Int(y))")
    }

    /// The shots the table wants, most wanted first (no arrows until the rules): unlit R-O-C-K-E-T letters, the two
    /// ramps, the rocket (the countdown / Mission Control), then the orbits.
    /// 2026-11-30 (Play Lab, playing with intent, step 2 — lab only): what the table is asking for, most important
    /// first (PlayLabHost.playLabGoals). A running stop's (or multiball's) lit shots; with no stop
    /// running, the rocket — the countdown, lift-off and Mission Control are how the next stop starts; then the
    /// R-O-C-K-E-T standups still dark.
    var playLabGoals: [PlayGoal]? {
        var g: [PlayGoal] = []
        if modes.active != nil || anyMultiball {
            var s = TourModes.arrowShots.filter { modes.isLit($0) }
            if case .venus? = modes.active?.kind, modes.lit.isEmpty { s += ["roc", "ketK", "ketE", "ketT"] }
            if modes.wantsOrbits { s += ["leftOrbit", "rightOrbit"] }
            if !s.isEmpty { g.append(PlayGoal(name: "stop." + (modes.active.map { "\($0.planet)" } ?? "multiball"), shots: s)) }
        } else {
            g.append(PlayGoal(name: "liftoff", shots: ["rocket"]))
        }
        let lit = rocketStandups.map { $0.isLit }
        if lit.count >= 6 {
            var s: [String] = lit[0..<3].contains(false) ? ["roc"] : []
            for (i, name) in ["ketK", "ketE", "ketT"].enumerated() where !lit[3 + i] { s.append(name) }
            if !s.isEmpty { g.append(PlayGoal(name: "rocketWord", shots: s)) }
        }
        return g
    }

    private func robotWanted() -> [String] {
        var w: [String] = []
        // M8 v2: a running stop's lit shots come first; Venus with nothing revealed wants the R-O-C-K-E-T standups.
        if modes.active != nil {
            w += TourModes.arrowShots.filter { modes.isLit($0) }
            if case .venus? = modes.active?.kind, modes.lit.isEmpty { w += ["roc", "ketK", "ketE", "ketT"] }
            if modes.wantsOrbits { w += ["leftOrbit", "rightOrbit"] }                 // M8 v5
        }
        let lit = rocketStandups.map { $0.isLit }
        if lit.count >= 6 {
            if lit[0..<3].contains(false) { w.append("roc") }
            for (i, name) in ["ketK", "ketE", "ketT"].enumerated() where !lit[3 + i] { w.append(name) }
        }
        playLabLit = Set(w)        // lit / asked for right now; what follows is filler
        w += ["moon", "saturn", "rocket", "leftOrbit", "rightOrbit", "roc", "ketK", "ketE", "ketT"]
        return w
    }


    /// Banners double as the objective record: the first of each per game is what the report shows.
    fileprivate func labObjective(forBanner text: String) {
        guard let lab = playLab else { return }
        let name: String?
        switch text {
        case "S-T-A-R": name = "star"
        case "LIFTOFF · MISSION CONTROL OPEN": name = "liftoff"
        case "MISSION CONTROL": name = "missionControl"
        case "R-O-C-K-E-T": name = "rocketWord"
        case "MOON": name = "moon"
        case "SATURN": name = "saturn"
        case "LEFT ORBIT": name = "leftOrbit"
        case "RIGHT ORBIT": name = "rightOrbit"
        case "SAMPLES COLLECTED · ROVER OPEN": name = "samples"
        case "ROVER", "ROVER HOME · SAMPLES SAFE": name = "rover"
        case "KICKBACK": name = "kickback"
        case "ROCKET POST SAVE": name = "rocketPostSave"
        case "BALL SAVED": name = "ballSaved"
        default:
            if text.hasPrefix("T-MINUS") { name = "countdown" }
            else if text.hasPrefix("ORBT") { name = "orbt" }
            else { name = nil }
        }
        if let name { lab.objective(name, now: gameTime) }
        if text.hasPrefix("ORBT"), game.multiplier >= 2 { lab.objective("multiplier", now: gameTime) }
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
        lab.endGame(score: game.score, ballsPlayed: TourGameState.ballsPerGame - game.ballsLeft + (over ? 0 : 1),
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
        watchSpots.removeAll()
        robotLeft = false
        robotRight = false
        if leftFlipper != nil { updateFlippers() }
        physicsWorld.speed = isAttractMode ? 0 : 1
    }
}

extension TourTableScene: RulesLabHost {
    static let rulesScripts: [String: [RulesStep]] = {
        let cal: [(String, String)] = [
            ("rocket", "rocket"), ("roc0", "roc"), ("sample0", "sample"),
            ("ketK", "ketK"), ("ketE", "ketE"), ("ketT", "ketT"),
            ("moon", "moon"), ("saturn", "saturn"),
            ("leftOrbit", "leftOrbit"), ("rightOrbit", "rightOrbit"),
            ("bumper", "bumper")
        ]
        // Rules audit (2026-12-10): every rule of docs/rules/grandtour.md asserted by value. Score windows are the
        // rule's value plus the shot's own base points; the slack is only what a cannon ball can really pick up:
        //   door / standup / drop / ramp shots: a sling or two on the way back (10 each) → +40;
        //   orbits: the spinner keeps turning (20 a half-turn, ≤ ~60 half-turns from a cannon orbit) → +orbitSpin.
        // A .wait(4.2) before a value check keeps the 4 s combo window shut (combos are asserted in `combos`).
        let s = 40, orbitSpin = 1_200
        // Each door hit is parked at once (its rebound would otherwise drain and cost a ball).
        func hits(_ n: Int) -> [RulesStep] { (0..<n).flatMap { _ in [RulesStep.shot("rocket"), .expect("event:rocket")] } }
        func liftoff(_ n: Int) -> [RulesStep] { hits(n) + [.expect("LIFTOFF · MISSION CONTROL OPEN")] }
        // Into Mission Control; the ball is kicked out 1 s after the catch, then parked on the held flippers.
        func mc(_ title: String) -> [RulesStep] { [.shot("rocket"), .expect(title), .wait(1.4), .act("park")] }
        func reach(_ skip: String?, _ title: String, hits n: Int = 5) -> [RulesStep] {
            (skip.map { [RulesStep.act($0)] } ?? []) + liftoff(n) + mc(title)
        }
        let rampDone: [RulesStep] = [.wait(0.9), .act("park")]       // the ball sits 0.8 s in its crater, then goes
        let gap: RulesStep = .wait(4.2)                                // > the 4 s combo window
        // GT-MOD-08 + each stop's clock, in real time: it waits while the ball is held in Mission Control, then runs
        // with the ball cradled on a held flipper; at 0 the stop is lost (unvisited) and the same stop comes back.
        func timeout(_ skip: String?, _ title: String, _ planet: String, _ n: Int, index: Int) -> [RulesStep] {
            (skip.map { [RulesStep.act($0)] } ?? []) + liftoff(5) + [
                .shot("rocket"), .expect(title),
                .wait(0.6), .assertValue("stopTenths", (n * 10 - 1)...(n * 10)),     // held in Mission Control: no tick
                .wait(0.8), .act("park"),
                .wait(5.0), .assertValue("stopSeconds", (n - 6)...(n - 4)),          // ~5.4 s run since the kick-out
                .assertValue("stopClockRunning", 1...1),
                .forbid("LOST", TimeInterval(n - 7)),
                .expect("\(planet.uppercased()) LOST · TIME"),
                .assertFlag("modeActive", false), .assertValue("nextStop", index...index),
                .assertValue("tour", 1...1),
            ] + liftoff(6) + [.shot("rocket"), .expect(title), .assertFlag("stop:\(planet)", true)]
        }
        // Sun Slingshot by real shots (skip to it), through the super jackpot; leaves 3 balls and Pluto lit.
        let sunRun: [RulesStep] = [.act("skipToSun")] + liftoff(5) + [
            .shot("rocket"), .expect("SUN SLINGSHOT · 3-BALL MULTIBALL"), .wait(4.5), .act("park"),
            .shot("leftOrbit"), .expect("SUN JACKPOT"), gap, .shot("moon"), .expect("SUN JACKPOT"),
            .wait(0.9), .act("park"), gap, .shot("saturn"), .expect("SUN JACKPOT"), .wait(0.9), .act("park"), gap, .shot("rightOrbit"), .expect("SUPER JACKPOT LIT"), gap,
            .shot("rocket"), .expect("SUPER JACKPOT · TOUR 2 BEGINS"), .assertFlag("plutoLit", true),
            .wait(1.4), .act("drainExtras"), .wait(0.6), .assertFlag("multiball", false), .act("park"),
        ]
        return [
            "calibrate": cal.flatMap { [.wait(0.5), .shot($0.0), .expect("event:" + $0.1)] },
            // GT-PRG-01: 5 door hits (500 each, T-MINUS 4…1), the 5th lifts off (5,000) and drops the door; Mission
            // Control (10,000) is open behind it. 4 hits must not lift off.
            "liftoff": [.assertValue("countdown", 5...5), .assertFlag("missionOpen", false),
                        .markScore, .shot("rocket"), .expect("T-MINUS 4"), .assertScoreRange(500...(500 + s)),
                        .shot("rocket"), .expect("T-MINUS 3"), .shot("rocket"), .expect("T-MINUS 2"),
                        .shot("rocket"), .expect("T-MINUS 1"), .forbid("LIFTOFF", 1.0),
                        .assertFlag("missionOpen", false), .assertValue("countdown", 1...1),
                        .markScore, .shot("rocket"), .expect("LIFTOFF · MISSION CONTROL OPEN"),
                        .assertScoreRange(5_000...(5_000 + s)), .assertFlag("missionOpen", true),
                        .assertValue("countdown", 0...0),
                        .markScore, .shot("rocket"), .expect("MISSION CONTROL"), .expect("MERCURY DASH"),
                        .assertScoreRange(10_000...(10_000 + s)),
                        .wait(2.2), .assertFlag("missionOpen", false), .assertValue("countdown", 6...6)],
            // GT-PRG-02: 750 a drop, the bank 3,000 and the rover lit; rover lit 15,000 (then unlit), unlit 2,000.
            "samples": [.markScore, .shot("sample0"), .expect("event:sample"), .assertScoreRange(750...(750 + s)),
                        .assertValue("samplesDown", 1...1), .assertFlag("roverLit", false),
                        .shot("sample1"), .expect("event:sample"), .wait(1.0),
                        .markScore, .shot("sample2"), .expect("SAMPLES COLLECTED · ROVER OPEN"),
                        .assertScoreRange(3_750...(3_750 + s)), .assertFlag("roverLit", true),
                        .assertFlag("bunkerDoorOpen", true),
                        .wait(1.6), .markScore, .shot("rover"), .expect("ROVER HOME · SAMPLES SAFE"),
                        .assertScoreRange(15_000...(15_000 + s)), .assertFlag("roverLit", false),
                        .wait(2.5), .assertValue("samplesDown", 0...0), .assertFlag("bunkerDoorOpen", false)],
            // GT-PRG-03: 250 a letter, 50 a repeat, the word 10,000 and the perk (extra ball lit, once a game).
            "rocketWord": [.markScore, .shot("roc0"), .expect("event:roc"), .assertScoreRange(250...(250 + s)),
                           .wait(0.5), .markScore, .shot("roc0"), .expect("event:roc"), .assertScoreRange(50...(50 + s)),
                           .shot("roc1"), .shot("roc2"), .shot("ketK"), .shot("ketE"), .expect("event:ketE"),
                           .assertValue("rocketLit", 5...5), .wait(0.5),
                           .markScore, .shot("ketT"), .expect("R-O-C-K-E-T"), .assertScoreRange(10_250...(10_250 + s)),
                           .expect("EXTRA BALL LIT"), .assertFlag("extraBallLit", true),
                           .wait(1.0), .assertValue("rocketLit", 0...0),
                           .shot("roc0"), .shot("roc1"), .shot("roc2"), .shot("ketK"), .shot("ketE"), .shot("ketT"),
                           .expect("R-O-C-K-E-T"), .forbid("EXTRA BALL LIT", 2.0)],
            // GT-MOD-01: one lit shot a side; unlit shots don't count; 25,000 a lit shot; both → 250,000 × tour.
            "mercury": reach(nil, "MERCURY DASH · HIT BOTH LIT SHOTS") + [
                        .assertFlag("stop:mercury", true), .assertValue("stopSeconds", 29...30),
                        .assertValue("litLeft", 1...1), .assertValue("litRight", 1...1),
                        .shot("tourUnlit"), .forbid("MERCURY DASH ·", 1.5), .assertValue("stopMade", 0...0),
                        gap, .markScore, .shot("tourLit"), .expect("MERCURY DASH · 1/2"),
                        .assertScoreRange(30_000...(32_500 + orbitSpin)), .assertValue("stopMade", 1...1),
                        .assertValue("litCount", 1...1),
                        ] + rampDone + [
                        gap, .markScore, .shot("tourLit"), .expect("MERCURY VISITED"),
                        .assertScoreRange(255_000...(257_500 + orbitSpin)),
                        .assertFlag("modeActive", false), .assertValue("visited", 1...1),
                        .assertValue("nextStop", 1...1)],
            // GT-MOD-02: three hidden shots; an unrevealed shot doesn't count; each R-O-C-K-E-T hit reveals one.
            "venus": reach("skipToVenus", "VENUS VEIL · HIT R-O-C-K-E-T TO SEE") + [
                      .assertFlag("stop:venus", true), .assertValue("stopSeconds", 39...40),
                      .assertValue("litCount", 0...0), .assertValue("hiddenCount", 3...3),
                      .shot("leftOrbit"), .expect("event:leftOrbit"), .forbid("VENUS VEIL · 1/3", 1.0),
                      .assertValue("stopMade", 0...0),
                      .shot("roc0"), .expect("SHOT REVEALED"), .assertValue("litCount", 1...1),
                      .assertValue("hiddenCount", 2...2),
                      gap, .markScore, .shot("tourLit"), .expect("VENUS VEIL · 1/3"),
                      .assertScoreRange(25_050...(32_500 + orbitSpin)),     // + the shot: door 50 … ramp 7,500
                      ] + rampDone + [
                      .shot("roc1"), .expect("SHOT REVEALED"), gap, .shot("tourLit"), .expect("VENUS VEIL · 2/3"),
                      ] + rampDone + [
                      .shot("roc2"), .expect("SHOT REVEALED"), .assertValue("hiddenCount", 0...0), gap,
                      .markScore, .shot("tourLit"), .expect("VENUS VISITED"),
                      .assertScoreRange(250_050...(257_500 + orbitSpin)), .assertValue("nextStop", 2...2)],
            // GT-MOD-03: each made orbit (both lit) drops the next sample (5,000 + 750); the 3rd completes the bank
            // (3,000 + 25,000) and lights the rover with the bunker's trap door open; the left orbit loops into it
            // (5,000 + 15,000 + 250,000).
            "marsOrbits": reach("skipToMars", "MARS RECON · ORBITS DROP THE SAMPLES") + [
                           .assertFlag("stop:mars", true), .assertValue("stopSeconds", 44...45),
                           .assertValue("litCount", 2...2), .assertFlag("bunkerDoorOpen", false),
                           gap, .markScore, .shot("leftOrbit"), .expect("SAMPLE 1/3"), .expect("event:sample"),
                           .assertScoreRange(5_750...(5_750 + orbitSpin)),
                           gap, .markScore, .shot("rightOrbit"), .expect("SAMPLE 2/3"), .expect("event:sample"),
                           .assertScoreRange(5_750...(5_750 + orbitSpin)),
                           gap, .markScore, .shot("leftOrbit"), .expect("SAMPLES COLLECTED"),
                           .expect("MARS RECON · ROVER · LEFT ORBIT"),
                           .assertScoreRange(33_750...(33_750 + orbitSpin)),
                           .assertFlag("roverLit", true), .assertFlag("bunkerDoorOpen", true),
                           .assertValue("litCount", 1...1),
                           gap, .markScore, .shot("leftOrbit"), .expect("MARS VISITED"),
                           .assertScoreRange(270_000...(270_000 + orbitSpin)),
                           .wait(0.5), .assertFlag("roverLit", false), .assertFlag("bunkerDoorOpen", false)],
            // GT-MOD-03 by the sample targets themselves, then the rover hole.
            "marsTargets": reach("skipToMars", "MARS RECON") + [
                            .shot("sample0"), .shot("sample1"), .shot("sample2"), .expect("SAMPLES COLLECTED"),
                            .assertValue("stopMade", 1...1), .wait(1.0),
                            .markScore, .shot("rover"), .expect("MARS VISITED"),
                            .assertScoreRange(265_000...(265_000 + s))],
            // GT-MB-01: Saturn doesn't lock; 2 Moon locks (25,000 + 7,500 each), the 2nd starts a 2-ball multiball
            // whose clock stands still; the first jackpot (150,000 + the 250,000 visit + 7,500) on either ramp, the
            // next one 50,000 more.
            "moonshot": reach("skipToMoon", "MOONSHOT · SHOOT THE MOON TO LOCK") + [
                         .assertFlag("stop:moon", true), .assertValue("stopSeconds", 44...45),
                         .assertValue("stopClockRunning", 1...1),
                         .shot("saturn"), .expect("event:saturn"), .forbid("BALL LOCKED", 1.2),
                         .assertValue("stopMade", 0...0), .wait(0.6),
                         gap, .markScore, .shot("moon"), .expect("BALL LOCKED · LOCK 2"),
                         .assertScoreRange(32_500...(32_500 + s)), .wait(1.0), .assertBalls(1...1),
                         gap, .markScore, .shot("moon"), .expect("MOONSHOT MULTIBALL"),
                         .assertScoreRange(32_500...(32_500 + s)),
                         .wait(2.6), .assertBalls(2...2), .assertFlag("multiball", true),
                         .assertValue("stopClockRunning", 0...0), .act("park"),
                         gap, .act("park"), .markScore, .shot("saturn"), .expect("JACKPOT 150,000"),
                         .expect("JACKPOT · MOON VISITED"), .assertScoreRange(407_500...(407_500 + s)),
                         .assertFlag("modeActive", false), .assertValue("jackpot", 200_000...200_000),
                         ] + rampDone + [
                         gap, .act("park"), .markScore, .shot("moon"), .expect("JACKPOT 200,000"),
                         .assertScoreRange(207_500...(207_500 + s)),
                         ] + rampDone + [
                         .act("expireBallSave"), .act("drainExtras"), .wait(0.5), .assertFlag("multiball", false),
                         .assertBalls(1...1)],
            // GT-MOD-04: 40 real spins (orbits); a ramp before the storm does nothing; then a ramp visits Jupiter.
            "jupiter": reach("skipToJupiter", "JUPITER STORM · SPIN THE ORBITS") + [
                        .assertFlag("stop:jupiter", true), .assertValue("stopSeconds", 39...40),
                        .shot("moon"), .expect("event:moon"), .forbid("JUPITER", 1.0), .assertValue("stopMade", 0...0),
                        ] + rampDone + [
                        .shot("leftOrbitSoft"), .expect("event:spinner"), .wait(2.5),
                        .assertValue("stopCount", 1...39), .assertValue("stopMade", 0...0),
                        .shot("leftOrbit"), .expect("event:leftOrbit"), .expect("JUPITER STORM · SHOOT A RAMP"),
                        .wait(2.5), .assertValue("stopMade", 1...1), .assertValue("stopCount", 0...0),
                        gap, .markScore, .shot("saturn"), .expect("JUPITER VISITED"),
                        .assertScoreRange(257_500...(257_500 + s))],
            // GT-MOD-07: bumpers before the dive don't count; 60 real spins, then 10 real bumper hits.
            "neptune": reach("skipToNeptune", "NEPTUNE DEEP · SPIN TO DIVE") + [
                        .assertFlag("stop:neptune", true), .assertValue("stopSeconds", 49...50),
                        .shot("bumper"), .expect("event:bumper"), .wait(1.0), .assertValue("stopCount", 0...0),
                        .shot("leftOrbitSoft"), .expect("event:spinner"), .wait(2.5),
                        .assertValue("stopCount", 1...59), .assertValue("stopMade", 0...0),
                        .shot("leftOrbit"), .expect("event:leftOrbit"), .wait(2.5),
                        .shot("rightOrbit"), .expect("event:rightOrbit"), .wait(2.5),
                        .shot("leftOrbit"), .expect("event:leftOrbit"), .wait(2.5),
                        .shot("rightOrbit"), .expect("event:rightOrbit"), .wait(2.5),
                        .assertValue("stopMade", 1...1), .assertValue("stopCount", 0...0),
                        ] + (1...9).flatMap { n in [RulesStep.shot("bumper"), .expect("event:bumper"),
                                                    .assertValue("stopCount", n...n)] } + [
                        .assertFlag("modeActive", true),
                        .markScore, .shot("bumper"), .expect("NEPTUNE VISITED"),          // the 10th: 100 + 250,000
                        .assertScoreRange(250_100...(250_100 + s)),
                        .assertValue("visited", 8...8), .assertFlag("modeActive", false)],
            // GT-MOD-05: a Moon before the chain does nothing; Saturn 1/3 (25,000 + 7,500) starts an 8 s chain that
            // lapses to 0; a Moon renews it (RING SPINNING) without counting; 3 chained Saturns visit.
            "ringMoon": reach("skipToSaturn", "RING RUNNER · 3 SATURNS · MOON KEEPS THE RING") + [
                         .assertFlag("stop:saturn", true), .assertValue("stopSeconds", 44...45),
                         .shot("moon"), .expect("event:moon"), .forbid("RING SPINNING", 1.0),
                         .assertValue("stopMade", 0...0), .wait(0.2),
                         gap, .markScore, .shot("saturn"), .expect("RING RUNNER · SATURN 1/3"),
                         .assertScoreRange(32_500...(32_500 + s)), .assertValue("chainTenths", 70...80),
                         ] + rampDone + [
                         .wait(8.6), .assertValue("stopMade", 0...0),                  // the chain lapsed
                         .shot("saturn"), .expect("RING RUNNER · SATURN 1/3"),         // starts again at 1
                         ] + rampDone + [
                         .wait(4.5), .shot("moon"), .expect("RING SPINNING · SATURN 1/3"),
                         .assertValue("stopMade", 1...1), .assertValue("chainTenths", 70...80),
                         ] + rampDone + [
                         .wait(4.5), .shot("saturn"), .expect("RING RUNNER · SATURN 2/3"),   // ~10 s after the 1st
                         ] + rampDone + [
                         .markScore, .shot("saturn"), .expect("SATURN VISITED"),
                         .assertScoreRange(257_500...(257_500 + s))],
            // GT-MOD-06: 5 lit shots; the same side again (unlit) doesn't count; the lit side swaps after each make.
            "uranus": reach("skipToUranus", "URANUS ROLL · LEFT, RIGHT, LEFT…") + [
                       .assertFlag("stop:uranus", true), .assertValue("stopSeconds", 39...40),
                       .assertValue("litCount", 2...2),
                       .shot("tourUnlit"), .forbid("URANUS ROLL ·", 1.2), .assertValue("stopMade", 0...0),
                       gap, .markScore, .shot("tourLit"), .expect("URANUS ROLL · 1/5"),
                       .assertScoreRange(30_000...(32_500 + orbitSpin)),
                       ] + rampDone + [
                       .shot("tourUnlit"), .forbid("URANUS ROLL · 2/5", 1.2), .assertValue("stopMade", 1...1),
                       ] + rampDone + [
                       .shot("tourLit"), .expect("URANUS ROLL · 2/5")] + rampDone + [
                       .shot("tourLit"), .expect("URANUS ROLL · 3/5")] + rampDone + [
                       .shot("tourLit"), .expect("URANUS ROLL · 4/5")] + rampDone + [gap,
                       .markScore, .shot("tourLit"), .expect("URANUS VISITED"),
                       .assertScoreRange(255_000...(257_500 + orbitSpin))],
            // GT-WIZ-01: 3 balls; 4 floor jackpots (250,000 × tour + 25,000 + the shot) drop the door; the super at
            // Mission Control (1,000,000 × tour + the 250,000 visit + 10,000) finishes tour 1.
            "sun": [.act("skipToSun")] + liftoff(5) + [
                    .shot("rocket"), .expect("SUN SLINGSHOT · 3-BALL MULTIBALL"), .assertFlag("wizardActive", true),
                    .assertValue("stopSeconds", 59...60), .wait(4.5), .assertBalls(3...3), .act("park"),
                    .markScore, .shot("leftOrbit"), .expect("SUN JACKPOT 250,000"),
                    .assertScoreRange(280_000...(280_000 + orbitSpin)), .assertFlag("missionOpen", false),
                    gap, .markScore, .shot("moon"), .expect("SUN JACKPOT 250,000"),
                    .assertScoreRange(282_500...(282_500 + s))] + rampDone + [
                    gap, .markScore, .shot("saturn"), .expect("SUN JACKPOT 250,000"),
                    .assertScoreRange(282_500...(282_500 + s))] + rampDone + [
                    gap, .markScore, .shot("rightOrbit"), .expect("SUPER JACKPOT LIT · MISSION CONTROL"),
                    .assertScoreRange(280_000...(280_000 + orbitSpin)), .assertFlag("missionOpen", true),
                    gap, .markScore, .shot("rocket"), .expect("SUPER JACKPOT · TOUR 2 BEGINS"),
                    .assertScoreRange(1_260_000...(1_260_000 + s)), .assertValue("tour", 2...2),
                    .assertValue("visited", 0...0), .assertFlag("plutoLit", true), .assertFlag("modeActive", false)],
            // GT-SUN timer: the 60 s clock should run (and run out) like every other stop's.
            "sunTimer": [.act("skipToSun")] + liftoff(5) + [
                         .shot("rocket"), .expect("SUN SLINGSHOT"), .wait(4.5), .act("park"),
                         .wait(5.0), .assertValue("stopSeconds", 50...56), .assertValue("stopClockRunning", 1...1),
                         .forbid("LOST", 49), .expect("SUN LOST · TIME")],   // the clock waits ~2 s while the balls leave MC
            // GT-WIZ-02: Pluto lit by a real tour; Saturn first doesn't count; both orbits then Saturn: 2,500,000 once
            // (not × the tour), not on the ring; then the next stop is tour 2's Mercury, worth 250,000 × 2.
            "pluto": sunRun + liftoff(6) + mc("PLUTO · BOTH ORBITS, THEN SATURN") + [
                      .assertFlag("stop:pluto", true), .assertFlag("plutoLit", false),
                      .assertValue("stopSeconds", 29...30),
                      .shot("saturn"), .expect("event:saturn"), .forbid("PLUTO ·", 1.0), .assertValue("stopMade", 0...0),
                      ] + rampDone + [
                      gap, .shot("leftOrbit"), .expect("PLUTO · ORBITS 1/2"),
                      gap, .shot("rightOrbit"), .expect("PLUTO · SATURN"),
                      gap, .markScore, .shot("saturn"), .expect("PLUTO STILL COUNTS · 2,500,000"),
                      .assertScoreRange(2_507_500...(2_507_500 + s)), .assertValue("tour", 2...2),
                      .assertValue("visited", 0...0), .assertFlag("plutoLit", false),
                      ] + rampDone + liftoff(7) + mc("MERCURY DASH") + [
                      gap, .shot("tourLit"), .expect("MERCURY DASH · 1/2")] + rampDone + [
                      gap, .markScore, .shot("tourLit"), .expect("MERCURY VISITED"),
                      .assertScoreRange(505_000...(507_500 + orbitSpin))],
            // GT-WIZ-02: lost on drain if unplayed — the next Mission Control is tour 2's first ring stop.
            "plutoDrain": sunRun + [
                           .act("expireBallSave"), .drain, .wait(3.0), .assertFlag("plutoLit", false),
                           .assertValue("ballsLeft", 2...2),
                           ] + liftoff(6) + [.shot("rocket"), .expect("MERCURY DASH"), .assertFlag("stop:mercury", true),
                           .assertValue("tour", 2...2)],
            // GT-WIZ-02: Pluto's 30 s (setup: Pluto lit by the debug action; its clock runs for real), then gone.
            "plutoTimer": liftoff(5) + [.act("lightPluto")] + mc("PLUTO · BOTH ORBITS") + [
                           .assertValue("stopSeconds", 29...30), .wait(5.0), .assertValue("stopSeconds", 23...26),
                           .forbid("LOST", 22), .expect("PLUTO LOST · TIME"), .assertFlag("plutoLit", false),
                           ] + liftoff(6) + [.shot("rocket"), .expect("MERCURY DASH")],
            "timeoutMercury": timeout(nil, "MERCURY DASH", "mercury", 30, index: 0),
            "timeoutVenus": timeout("skipToVenus", "VENUS VEIL", "venus", 40, index: 1),
            "timeoutMars": timeout("skipToMars", "MARS RECON", "mars", 45, index: 2),
            "timeoutMoon": timeout("skipToMoon", "MOONSHOT", "moon", 45, index: 3),
            "timeoutJupiter": timeout("skipToJupiter", "JUPITER STORM", "jupiter", 40, index: 4),
            "timeoutSaturn": timeout("skipToSaturn", "RING RUNNER", "saturn", 45, index: 5),
            "timeoutUranus": timeout("skipToUranus", "URANUS ROLL", "uranus", 40, index: 6),
            "timeoutNeptune": timeout("skipToNeptune", "NEPTUNE DEEP", "neptune", 50, index: 7),
            // GT-MOD-08: a drain ends the stop unvisited (no ball save left); the same stop is next.
            "stopRetry": reach(nil, "MERCURY DASH") + [
                          .assertFlag("modeActive", true), .act("expireBallSave"), .drain, .wait(1.5),
                          .assertFlag("modeActive", false), .assertValue("ballsLeft", 2...2),
                          .assertValue("visited", 0...0), .assertValue("nextStop", 0...0), .wait(1.0),
                          ] + liftoff(6) + [.shot("rocket"), .expect("MERCURY DASH"), .assertFlag("stop:mercury", true)],
            // GT-BON-01: O-R-B-T 500 a lane (× the multiplier); all four 5,000 and +1X up to 6X (capped); a drain
            // resets it to 1X.
            "orbt": [.assertMultiplier(1),
                     .markScore, .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                     .shot("orbt2"), .expect("event:lane"), .assertScoreRange(1_500...(1_500 + s)),
                     .markScore, .shot("orbt3"), .expect("ORBT · ROCKET POST UP · 2X"),
                     .assertScoreRange(5_500...(5_500 + s)), .assertMultiplier(2),
                     .wait(0.8), .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                     .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("ORBT · 3X"), .assertMultiplier(3),
                     .wait(0.8), .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                     .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("ORBT · 4X"), .assertMultiplier(4),
                     .wait(0.8), .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                     .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("ORBT · 5X"), .assertMultiplier(5),
                     .wait(0.8), .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                     .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("ORBT · 6X"), .assertMultiplier(6),
                     .wait(0.8), .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                     .shot("orbt2"), .expect("event:lane"), .markScore, .shot("orbt3"), .expect("ORBT"),
                     .forbid("7X", 0.5), .assertMultiplier(6),
                     .assertScoreRange(33_000...(33_000 + 6 * s)),                   // (500 + 5,000) × 6
                     .act("expireBallSave"), .drain, .wait(1.5), .assertMultiplier(1)],
            // GT-BON-01: a different shot within 4 s links a combo: 10,000, 20,000, 30,000, then 50,000 a link; the
            // same shot twice or a shot after 4 s doesn't.
            "combos": [.wait(0.4), .markScore, .shot("moon"), .expect("event:moon"), .assertScoreRange(7_500...(7_500 + s)),
                       ] + rampDone + [
                       .markScore, .shot("saturn"), .expect("2-WAY COMBO 10,000"),
                       .assertScoreRange(17_500...(17_500 + s)),
                       ] + rampDone + [
                       .markScore, .shot("leftOrbit"), .expect("3-WAY COMBO 20,000"),
                       .assertScoreRange(25_000...(25_000 + orbitSpin)),
                       .shot("rightOrbit"), .expect("4-WAY COMBO 30,000"),
                       .shot("moon"), .expect("5-WAY COMBO 50,000"), ] + rampDone + [
                       .markScore, .shot("saturn"), .expect("6-WAY COMBO 50,000"),
                       .assertScoreRange(57_500...(57_500 + s)),
                       ] + rampDone + [
                       .markScore, .shot("saturn"), .expect("event:saturn"), .forbid("COMBO", 1.0),   // same shot
                       .assertScoreRange(7_500...(7_500 + s)),
                       ] + rampDone + [
                       .wait(4.5), .markScore, .shot("moon"), .expect("event:moon"), .forbid("COMBO", 1.0),   // too late
                       .assertScoreRange(7_500...(7_500 + s))],
            // GT-SKL-01: a plunge into a top (S-T-A-R) lane (0.75 power drops off the arch into the lanes): the lane
            // lights (advances the bank) and a skill shot is awarded.
            // The Rules Lab serves the ring on R, where a 0.75 plunge drops: ringed lane = 10,000 + the lane's 500.
            "skillShot": [.wait(0.4), .assertValue("skillLane", 3...3), .markScore, .plunge(0.75), .expect("event:star"),
                          .assertValue("starLit", 1...1), .expect("SKILL SHOT"), .assertScoreRange(10_500...(10_500 + s))],
            // A lane change (one flipper press) before the plunge moves the ring off R: the plunge into R is no skill shot.
            "skillMiss": [.wait(0.4), .act("laneChangeLeft"), .assertValue("skillLane", 0...2), .markScore,
                          .plunge(0.75), .expect("event:star"), .forbid("SKILL", 2.0),
                          .assertScoreRange(500...(500 + s)), .assertFlag("skillRing", false)],
            // GT-BON-01 (Aaron 2026-12-11): S-T-A-R completion raises the multiplier too (500 + 5,000 complete), and it
            // stacks with O-R-B-T.
            "starMultiplier": [.wait(0.4), .assertMultiplier(1),
                               .shot("star0"), .expect("event:star"), .shot("star1"), .expect("event:star"),
                               .shot("star2"), .expect("event:star"),
                               .markScore, .shot("star3"), .expect("S-T-A-R · 2X"), .assertMultiplier(2),
                               .assertScoreRange(5_500...(5_500 + s)),
                               .wait(0.8), .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                               .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("3X"), .assertMultiplier(3)],
            // GT-SAV-01: the ball save (10 s, once a ball): saved, then the next drain is lost; a drain after 10 s is lost.
            "ballSave": [.wait(0.4), .shot("leftOrbit"), .expect("event:leftOrbit"), .drain, .expect("BALL SAVED"),
                         .assertValue("ballsLeft", 3...3), .wait(1.5),
                         .shot("leftOrbit"), .expect("event:leftOrbit"), .drain, .forbid("BALL SAVED", 1.0),
                         .assertValue("ballsLeft", 2...2), .wait(2.5),
                         .shot("leftOrbit"), .expect("event:leftOrbit"), .wait(10.5),
                         .drain, .forbid("BALL SAVED", 1.0), .assertValue("ballsLeft", 1...1)],
            // GT-SAV-01: the rocket post (lit by O-R-B-T) catches a centre drain once (+1,000 × 2X), then drops.
            "rocketPost": [.assertFlag("rocketPostUp", false),
                           .shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                           .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("ROCKET POST UP"),
                           .wait(0.5), .assertFlag("rocketPostUp", true),
                           .markScore, .shot("centerDrain"), .expect("ROCKET POST SAVE"),
                           .assertScoreRange(2_000...(2_000 + 2 * s)),
                           .wait(1.0), .assertFlag("rocketPostUp", false),
                           .shot("centerDrain"), .forbid("ROCKET POST SAVE", 1.5)],
            // GT-NEG-01: three nudges tilt: dead flippers, no ball save, no end-of-ball bonus; the next ball is clean.
            // GT-SKL-01, GT-MOD-01, GT-MOD-02 and GT-MOD-06, the draws: the ring's lane, Mercury's shot on each side,
            // Venus's three hidden shots and Uranus's first side.
            "chance": [.assertRate("skillLane", seed: 2, trials: 3_000, chances: ["0": 0.25, "1": 0.25, "2": 0.25, "3": 0.25]),
                       .assertRate("mercury", seed: 2, trials: 10_000, chances: [
                           "leftOrbit+saturn": 0.25, "leftOrbit+rightOrbit": 0.25, "moon+saturn": 0.25, "moon+rightOrbit": 0.25]),
                       .assertRate("venus", seed: 2, trials: 20_000, chances: RulesLab.evenGroups(TourModes.arrowShots, of: 3)),
                       .assertRate("uranus", seed: 2, trials: 10_000, chances: ["leftOrbit+moon": 0.5, "rightOrbit+saturn": 0.5])],
            "tilt": [.wait(0.4), .shot("moon"), .expect("event:moon")] + rampDone + [
                     .shot("leftOrbit"), .expect("event:leftOrbit"), .wait(2.0), .assertValue("ballShots", 2...2),
                     .nudge(.left), .nudge(.right), .expect("TILT WARNING"), .assertFlag("tilted", false),
                     .nudge(.up), .assertFlag("tilted", true), .assertFlag("flippersUp", false),
                     .markScore, .drain, .forbid("BALL SAVED", 1.0), .assertScoreRange(0...0),   // a tilted ball scores nothing
                     .assertValue("ballsLeft", 2...2),
                     .wait(2.5), .assertFlag("tilted", false), .assertFlag("flippersUp", true)],
            // GT-SAV-02: the lit kickback fires once and goes dark (a save doesn't relight it); a lost ball relights it.
            "kickback": [.assertFlag("kickbackLit", true),
                         .shot("leftOutlane"), .expect("KICKBACK"), .assertFlag("kickbackLit", false),
                         .wait(1.0), .shot("leftOutlane"), .expect("BALL SAVED"), .forbid("KICKBACK", 0.5),
                         .assertFlag("kickbackLit", false), .assertValue("ballsLeft", 3...3), .wait(1.5),
                         .shot("leftOutlane"), .forbid("BALL SAVED", 1.5), .assertValue("ballsLeft", 2...2),
                         .assertFlag("kickbackLit", true)],
            // GT-SAV-02: R-O-C-K-E-T lights the extra ball at the rover: ballsLeft + 1 (once a game).
            "extraBall": [.shot("roc0"), .shot("roc1"), .shot("roc2"), .shot("ketK"), .shot("ketE"), .shot("ketT"),
                          .expect("EXTRA BALL LIT"), .assertFlag("bunkerDoorOpen", true), .assertValue("ballsLeft", 3...3),
                          // the rover (unlit: 2,000) by the left orbit (5,000) through the open trap door
                          .wait(0.5), .markScore, .shot("leftOrbit"), .expect("EXTRA BALL"), .expect("ROVER"),
                          .forbid("ROVER HOME", 0.3), .assertValue("ballsLeft", 4...4),
                          .assertFlag("extraBallLit", false), .assertScoreRange(7_000...(7_000 + orbitSpin)),
                          .wait(1.5), .assertFlag("bunkerDoorOpen", false)],
            // GT-BON-02: (25,000 × planets this game + 1,000 × ramps/orbits this ball) × the multiplier; the shots
            // and the multiplier reset with the ball, the planets don't.
            "bonus": [.shot("orbt0"), .expect("event:lane"), .shot("orbt1"), .expect("event:lane"),
                      .shot("orbt2"), .expect("event:lane"), .shot("orbt3"), .expect("2X"), .assertMultiplier(2),
                      ] + reach(nil, "MERCURY DASH") + [
                      .shot("tourLit"), .expect("MERCURY DASH · 1/2")] + rampDone + [
                      .shot("tourLit"), .expect("MERCURY VISITED")] + rampDone + [
                      .wait(2.0), .assertValue("planets", 1...1), .assertValue("ballShots", 2...2),
                      .act("expireBallSave"), .markScore, .drain, .wait(0.5),
                      .assertScoreRange(54_000...(54_000 + 2 * s)),                   // (25,000 + 2 × 1,000) × 2 (+ slings × 2X)
                      .wait(2.5), .assertMultiplier(1), .assertValue("ballShots", 0...0),
                      .shot("moon"), .expect("event:moon")] + rampDone + [
                      .act("expireBallSave"), .markScore, .drain, .wait(0.5),
                      .assertScoreRange(26_000...(26_000 + s))],                      // 25,000 + 1 × 1,000
        ]
    }()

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
        if ballSaveNow { f.insert("ballSave") }
        if kickbackLit { f.insert("kickbackLit") }
        if balls.count > 1 { f.insert("multiball") }
        if let active = modes.active {
            f.insert("modeActive")
            f.insert("stop:\(active.planet)")
            if active.planet == "sun" { f.insert("wizardActive") }
        }
        if modes.plutoLit { f.insert("plutoLit") }
        if nudge.tilted { f.insert("tilted") }
        if skillLane != nil { f.insert("skillRing") }
        if game.isGameOver { f.insert("gameOver") }
        // Rules audit (2026-12-10)
        if roverLit { f.insert("roverLit") }
        if extraBallLit { f.insert("extraBallLit") }
        if blastDoor.isDown { f.insert("missionOpen") }
        if rocketPostUp { f.insert("rocketPostUp") }
        if bunkerDoorOpen { f.insert("bunkerDoorOpen") }
        if leftFlipper.isPressed && rightFlipper.isPressed { f.insert("flippersUp") }
        return f
    }
    /// Rules audit (2026-12-10): the table state the scripts check with `.assertValue`.
    /// Chance rules (`.assertRate`): each go runs the table's own code.
    func rulesLabTrial(_ name: String) -> String? {
        switch name {
        case "skillLane":                                       // a served ball's ring (S-T-A-R)
            rulesFreeRing = true
            defer { rulesFreeRing = false }
            removeAllBalls(); placeBallOnPlunger()
            return skillLane.map(String.init) ?? "none"
        case "mercury", "venus", "uranus":                      // the shots a stop picks
            let m = TourModes()
            m.debugSkip(to: name)
            _ = m.start(now: 0)
            while m.reveal() != nil {}
            return m.lit.sorted().joined(separator: "+")
        default: return nil
        }
    }

    func rulesLabValue(_ key: String) -> Int? {
        let order = TourModes.tour.map(\.planet) + [TourModes.pluto.planet]
        switch key {
        case "ballsLeft": return game.ballsLeft
        case "multiplier": return game.multiplier
        case "tour": return modes.tourNumber
        case "visited": return modes.visited.count
        case "nextStop": return order.firstIndex(of: modes.nextStop.planet)
        case "stopIndex": return modes.active.flatMap { a in order.firstIndex(of: a.planet) } ?? -1
        case "stopSeconds": return modes.active == nil ? -1 : modes.secondsLeft
        case "stopTenths": return modes.active == nil ? -1 : Int(modes.timeLeft * 10)
        case "stopMade": return modes.made
        case "stopCount": return modes.count
        case "chainTenths": return Int(modes.chainLeft * 10)
        case "stopClockRunning": return modes.active != nil && !stopClockPaused ? 1 : 0
        case "litCount": return modes.lit.count
        case "litLeft": return modes.lit.intersection(TourModes.leftShots).count
        case "litRight": return modes.lit.intersection(TourModes.rightShots).count
        case "hiddenCount":                                  // Venus: the shots not yet revealed
            guard case .venus? = modes.active?.kind, let s = modes.active else { return 0 }
            return s.need - modes.made - modes.lit.count
        case "countdown": return countdownLeft
        case "ballShots": return ballShots
        case "planets": return planetsVisitedThisGame
        case "comboLinks": return comboLinks
        case "jackpot": return jackpotValue
        case "samplesDown": return sampleBank.filter { $0.isDown }.count
        case "rocketLit": return rocketStandups.filter { $0.isLit }.count
        case "lanesLit": return rollovers.filter { $0.isLit }.count
        case "starLit": return starLanes.filter { $0.isLit }.count
        case "skillLane": return skillLane ?? -1
        default: return nil
        }
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: !$0.isOnFloor, isHeld: $0.heldIn != nil || $0.moonReleaseAt != nil,
                               onPlunger: isOnPlunger($0), id: ObjectIdentifier($0).hashValue)
        }
    }
    func rulesLabPlunge(power: CGFloat) -> Bool {
        guard isBallOnPlunger else { return false }
        plungerPull = power * TourTableLayout.plungerMaxPull
        releasePlunger()
        return true
    }
    func rulesLabDrain() {
        for b in balls {
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 280, y: -TourTableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    func rulesLabResetForNextScript() { newGame() }

    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        func at(_ c: CGPoint, normal a: CGFloat, back: CGFloat = 50, speed: CGFloat = 1400) -> (CGPoint, CGVector) {
            (CGPoint(x: c.x + back * cos(a), y: c.y + back * sin(a)),
             CGVector(dx: -speed * cos(a), dy: -speed * sin(a)))
        }
        switch name {
        case "rocket":
            let c = TourTableLayout.blastDoor
            return (CGPoint(x: c.x, y: c.y - 50), CGVector(dx: 0, dy: 1400))
        case "roc0", "roc1", "roc2":
            let i = Int(String(name.last!))!
            return at(TourTableLayout.rocketCenters[i], normal: TourTableLayout.rocketNormal)
        case "sample0", "sample1", "sample2":
            let i = Int(String(name.last!))!
            return at(TourTableLayout.sampleCenters[i], normal: TourTableLayout.sampleNormal)
        case "ketK":
            return at(TourTableLayout.ketCenters[0], normal: TourTableLayout.ketNormal)
        case "ketE":
            return at(TourTableLayout.ketCenters[1], normal: TourTableLayout.ketNormal)
        case "ketT":
            return at(TourTableLayout.ketCenters[2], normal: TourTableLayout.ketNormal)
        case "moon":
            let m = TourTableLayout.moonMouth, h: CGFloat = 100 * .pi / 180
            return (CGPoint(x: m.x - 25 * cos(h), y: m.y - 25 * sin(h)),
                    CGVector(dx: 1800 * cos(h), dy: 1800 * sin(h)))
        case "saturn":
            let m = TourTableLayout.saturnMouth, h: CGFloat = 72 * .pi / 180
            return (CGPoint(x: m.x - 25 * cos(h), y: m.y - 25 * sin(h)),
                    CGVector(dx: 1800 * cos(h), dy: 1800 * sin(h)))
        case "leftOrbitSoft":                                // rules audit: a weak left orbit (fewer spins)
            return (CGPoint(x: 40, y: 920), CGVector(dx: 0, dy: 1100))
        case "leftOrbit":
            return (CGPoint(x: 40, y: 920), CGVector(dx: 0, dy: 2200))
        case "rightOrbit":
            return (CGPoint(x: 526, y: 760), CGVector(dx: 0, dy: 2200))
        case "bumper":
            let c = TourTableLayout.bumperCenters[0]
            return (CGPoint(x: c.x, y: c.y + 50), CGVector(dx: 0, dy: -1200))
        case "rover":
            let c = TourTableLayout.roverScoop
            return (CGPoint(x: c.x - 50, y: c.y), CGVector(dx: 1200, dy: 0))
        case "orbt0", "orbt1", "orbt2", "orbt3":
            let i = Int(String(name.last!))!
            return (CGPoint(x: TourTableLayout.laneRolloverXs[i], y: TourTableLayout.laneRolloverY + 45),
                    CGVector(dx: 0, dy: -900))
        case "leftOutlane":
            return (CGPoint(x: TourTableLayout.kickbackLaneX, y: TourTableLayout.kickbackTriggerY + 25),
                    CGVector(dx: 0, dy: -600))
        case "tourLit":
            guard let shot = modes.lit.sorted().first else { return nil }
            return rulesLabCannon(shot)
        case "tourUnlit":                                    // rules audit: a floor shot that isn't lit
            guard let shot = TourModes.floorShots.subtracting(modes.lit).sorted().first else { return nil }
            return rulesLabCannon(shot)
        case "star0", "star1", "star2", "star3":             // rules audit: a ball dropped into an S-T-A-R lane
            let i = Int(String(name.last!))!
            return (CGPoint(x: TourTableLayout.starLaneXs[i], y: TourTableLayout.starRolloverY + 40),
                    CGVector(dx: 0, dy: -600))
        case "centerDrain":                                  // rules audit: straight down the middle onto the post
            let c = TourTableLayout.rocketPost
            return (CGPoint(x: c.x, y: c.y + 90), CGVector(dx: 0, dy: -500))
        default: return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let old = balls.first(where: { !isOnPlunger($0) }) ?? balls.first
        let wasServed = (old != nil && servedBall === old)
        if let old { removeBall(old) }
        let ball = TourBall(at: point)
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = velocity
        if wasServed { servedBall = ball }
        return true
    }

    func rulesLabParkBalls() {
        let spots = shotLabFlippers.prefix(2).map(\.cradle)
        for (i, b) in balls.enumerated() where !isOnPlunger(b) && b.heldIn == nil && b.moonReleaseAt == nil {
            let wasServed = (servedBall === b)
            if i < spots.count {
                removeBall(b)
                let fresh = TourBall(at: spots[i])
                addChild(fresh)
                balls.append(fresh)
                if wasServed { servedBall = fresh }
            } else {
                b.position = CGPoint(x: 120 + CGFloat(i) * 40, y: TourTableLayout.worldSize.height - 20)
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
        case "skipToVenus": modes.debugSkip(to: "venus")
        case "skipToMars": modes.debugSkip(to: "mars")
        case "skipToMoon": modes.debugSkip(to: "moon")
        case "skipToJupiter": modes.debugSkip(to: "jupiter")
        case "skipToSaturn": modes.debugSkip(to: "saturn")
        case "skipToUranus": modes.debugSkip(to: "uranus")
        case "skipToNeptune": modes.debugSkip(to: "neptune")
        case "skipToSun": modes.debugSkip(to: "sun")
        case "lightPluto": modes.debugLightPluto()
        case "addSpins": modeEvent("spin", amount: 65)
        case "addBumpers": modeEvent("bumper", amount: 10)
        case "expireBallSave": ballSaveUsed = true; launchedAt = gameTime - 30; stopSaveUntil = -1
        // Rules audit (2026-12-10), setup only: park the balls now (on the held flippers); drop every ball but one
        // below the drain line (the real drain code ends the multiball).
        case "park": rulesLabParkBalls()
        case "laneChangeLeft": rotateLanes(by: -1)          // what one left-flipper press does to the lanes
        case "drainExtras":
            let keep = balls.first(where: { $0.heldIn == nil && $0.moonReleaseAt == nil }) ?? balls.first
            for b in balls where b !== keep {
                b.heldIn = nil; b.moonReleaseAt = nil
                b.physicsBody?.isDynamic = true
                b.physicsBody?.affectedByGravity = true
                b.position = CGPoint(x: 280, y: -TourTableLayout.ballRadius * 4)
                b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
            }
        default: print("RULES unknown act \(action)")
        }
    }
}
#endif
