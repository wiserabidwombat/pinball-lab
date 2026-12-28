// Pinball Lab Table 07 (CHOMP! The Terror of Calamity Island): the table scene. Milestone 1 = grey box of the lower
// table, from Table 06's milestone-1 scene (e023ac3): walls, flippers, slings, lane switches, plunger and one-way
// launch gate, the three camera modes, 3 balls and the ball save. New: the inner tube save in the left outlane (the
// action button arms it), the inlane up-posts, the right outlane save (post + one-way gate) and the pier mini-flipper
// pocket on the right (feed lane, mini-lane switch, beach-ball bumper, buoy target). The upper table is open floor
// until milestones 2–3. Monsoon's sounds stand in until the table's own (juice milestone).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class ChompTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    private let game: ChompGameState
    private let settings: GameSettings
    private let cameraRig = ChompCameraRig()
    /// M9 v1: every sound on the shared kit player (KitSound.swift): the real machine parts (Sonniss "Pinball
    /// Machines") and CHOMP!'s own beach clips (ChompSound.swift), as Grand Tour does. Was Table 04's MonSound set.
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
    /// M3 v19b (Aaron: "lows 102 fps, 13 ms; the ball doesn't move super smooth, very subtle steps"): what the frames
    /// look like — jitter (the spread of frame-to-frame gaps), missed frames (a gap over 10.8 ms) and our CPU time per
    /// frame (update → physics → didSimulatePhysics → camera; render encoding is not included), each over 0.5 s.
    private var fpsGapSum: Double = 0
    private var fpsGapSq: Double = 0
    private var fpsMisses = 0
    private var cpuStart: CFTimeInterval = 0
    private var cpuSum: Double = 0
    private var cpuWorst: Double = 0
    private var cpuFrames = 0
    private var frameStatsShown = ""
    private var lastStep: CGFloat = 0

    private var balls: [ChompBall] = []
    private var servedBall: ChompBall?
    private var slingshots: [ChompSlingshot] = []
    private var leftFlipper: ChompFlipper!
    private var rightFlipper: ChompFlipper!
    private var plunger: SKShapeNode!
    private var launchGateFlap: SKNode?
    private var launchGateClosedAngle: CGFloat = 0
    private var isBuilt = false
    private let hitHaptic = Haptic(style: .medium)
    private let bigHaptic = Haptic(style: .heavy)

    // Milestone 1: lane switches, the inner tube, the up-posts, the outlane save and the pier pocket.
    private var rollovers: [ChompRollover] = []
    private var miniLane: ChompRollover?
    private var miniFlipper: ChompFlipper!
    private var bumper: ChompBumper?
    private var buoy: SKShapeNode?
    private var buoyLastHit: TimeInterval = -10
    /// M5 v7: inner tube saves this game (each one shortens the ACTION window; the first has a grace).
    private var innerTubeSaves = 0
    /// The inner tube (the old kickback): lit = qualified; armed for a moment by the action button.
    private var kickbackLit = true
    private var kickbackLamp: SKShapeNode?
    private var innerTubeArmedUntil: TimeInterval = -1
    private var innerTubeReadyAt: TimeInterval = 0
    /// The inlane up-posts (left, right). Raised in update(), never inside a contact callback.
    private var upPosts: [SKShapeNode] = []
    private var upPostUp = [false, false]
    private var upPostRaisePending = [false, false]
    private var upPostDropAt: [TimeInterval?] = [nil, nil]
    private var upPostsArmed = false
    private var laneOffAt: [ObjectIdentifier: TimeInterval] = [:]
    // Milestone 2 v1: the left side.
    private var spinner: ChompSpinner?
    /// M2 v5: the wave ramp (more ramps join this list later).
    private var ramps: [ChompRamp] = []
    /// M3 v1: the center ramp (rampMade tells the ramps apart).
    private weak var centerRamp: ChompRamp?
    /// M3 v10: the right ramp.
    private weak var rightRamp: ChompRamp?
    /// M3 v4: the boat's captive ball.
    private var boat: ChompCaptiveBall?
    /// M3 v9: the fishing reel's disc.
    private var reel: ChompReel?
    private var fin: ChompFin?
    /// M8 v1: Kevin's bash toy in the rowboat (up while the boat's lamp is lit).
    private var kevinToy: ChompKevinToy?
    private var boatLampLitAt: TimeInterval = -10
    private var chumBucket: SKNode?
    private var sharkTargets: [SKShapeNode] = []
    private var sharkDown = [false, false, false]
    private var sharkRelightPending = false
    private var chumLastHit: TimeInterval = -10
    private var finHitPending = false
    #if DEBUG
    /// M2 v6: the Shot Lab robot (shared ShotLab, Table 06's host pattern) and its own clock.
    fileprivate var shotLab: ShotLab?
    #endif
    /// M6 v18: a Shot Lab sweep plays rules too (a trial can light Rival Sharks); it takes the first choice like a robot
    /// instead of pausing on the card (the 12-09 inlane run sat on the shark card for 1.5 h).
    var shotLabRunning: Bool {
        #if DEBUG
        return shotLab != nil || rulesLab != nil      // M6 v21: the Rules Lab too (the choice card stalled a run)
        #else
        return false
        #endif
    }
    #if DEBUG
    fileprivate var shotLabTime: TimeInterval = 0
    /// M2 v8: the flipper fan probe (`-shotlab chomp -shotlab-scenario fanprobe`).
    fileprivate var fanProbe: ChompFanProbe?
    /// M2 v15: the pier probe's clock (nil when it isn't running).
    fileprivate var pierProbeT: Double?
    fileprivate var dropProbeT: Double?          // M3 v13: the drop probe
    fileprivate var catchProbe = false           // M4 v2: the drop probe's clock runs the catch probe
    /// M4 v1: the Play Lab (shared, PlayLab.swift; Table 06's host pattern): the run, when its next game starts.
    private var playLab: PlayLab?
    var playLabLit: Set<String>? = nil
    private var playLabNextAt: TimeInterval?
    private var playLabStarting = false
    /// The Play Lab's watchdog: where each ball was last seen moving, and when.
    private var watchSpots: [ObjectIdentifier: (CGPoint, TimeInterval)] = [:]
    #endif
    /// M4 v1: the Play Lab robot's buttons (always false outside it).
    private var robotLeft = false
    private var robotRight = false
    #if DEBUG
    private var rulesLab: RulesLab?                     // M5 v14: the Rules Lab
    private var rulesHold = false                       // it holds both flippers up (the parked balls' cradles)
    private var rulesHuntPick: ChompHunts.Shark?       // M6 v21: the Rules Lab's answer on the shark card
    private var rulesKeepChumming = false               // M5 v16: the next lit center ramp answers KEEP CHUMMING
    private var rulesJunkKeep = false                   // M6 v22: the Rules Lab keeps the junk instead of selling
    private var rulesSkillPeakHigh = false              // M6 v22: the next armed skill shot "bounced high" first
    private var rulesArmSkill: String?        // M6 v8: the skill-shot arm waits for the cannon (a loose ball used it up)
    #endif
    private var lastSpinSound: TimeInterval = 0
    private var quickshotLanes: [ChompRollover] = []
    private var bankTargets: [SKShapeNode] = []
    private var bankDown = [false, false, false]
    private var bankRelightPending = false
    // The ball save: once per player ball, on the plunger and for 10 s after launch.
    private var ballSaveUsed = false
    private var launchedAt: TimeInterval?
    /// M5 v1: the skill shot is lit from the serve until the first switch after the launch.
    private var skillShotLive = false
    /// M5 v1: the Fish Phone target flashing for skill shot 3, and the one the latest bank hit struck.
    private var skillTarget: Int?
    private var bankHitIndex: Int?
    /// M5 v1: seconds the skill shots added to this ball's save.
    private var ballSaveBonus: TimeInterval = 0
    /// M5 v1b: the served ball's highest point since the launch, while the skill shot is lit.
    private var skillPeakY: CGFloat = 0
    /// M5 v2c: a skill shot / cameo banner holds the line this long; plain shot-name banners don't cover it.
    private var bannerHoldUntil: TimeInterval = 0
    /// M5 v2: Kevin's cameos (rules in ChompCameos) and the shot lamps that show them.
    let cameos = ChompCameos()
    /// M5 v3: tourists and beach closures (Mayor Meltdown hurry-ups).
    let beaches = ChompBeaches()
    /// M5 v4: the Stink Line, the flamingos and Kevin Multiball.
    let kevin = ChompKevin()
    /// M5 v10: TOURIST TAXI (the real Rescue Multiball), started when all five beaches have closed and no other
    /// multiball runs (pending until then).
    let rescue = ChompRescue()
    private var rescuePending = false
    /// M5 v11: MISSING SUNSCREEN (the real Search Multiball); a wave of five closures gives a choice on odd waves and
    /// forces the other one on even waves.
    let search = ChompSearch()
    private var searchPending = false
    private var closureWaves = 0
    private var lastChoseSearch = false
    /// v11b: the choice waits for a ball in play, no multiball, after the skill shot (not at a drain / game over).
    private var choicePending = false
    /// M5 v12: victory combos, the reward for finishing a multiball.
    let victory = ChompVictory()
    /// M5 v13: SAY CHEESE, KEVIN! (the real final wizard mode) — lit after KMB 3, played alone.
    let wizard = ChompWizard()
    private var wizardSaveUntil: TimeInterval = -1
    private var snorkelSaveUntil: TimeInterval = -1      // M6 v5b: the Snorkel's ball save, from the moment it's collected
    private var wizardQualifies = false
    private var exclusive: Bool { modeMB || wizard.active || celebration.active || celebrationEndsGameAt != nil || hunts.multiballActive || fish.nightActive || festival.active }   // v17 / v17b
    /// M5 v17: SUPER CELEBRATION, the 6-ball finale after the wizard (its perks from the beach multiballs played).
    let celebration = ChompCelebration()
    /// M6 v1: SALTY'S KNOT SCHOOL (the real table's Quint's Challenge) — S-A-L-T at the wave ramp lights the right
    /// inlane; timed combo knots raise the bonus multiplier.
    let knots = ChompKnots()
    let combos = ChompCombos()                         // M6 v20: character combos
    /// M6 v2: RIVAL SHARKS (the real table's bounty hunts) and their bounty multiball.
    let hunts = ChompHunts()
    /// M6 v5: BEACH JUNK (the real table's gear) — collected at the right ramp, sold to Salty.
    let junk = ChompJunk()
    /// M6 v6: FISH PHONE awards (the real fish finder) and Night Search.
    let fish = ChompFishPhone()
    /// M6 v7: FEEDING FRENZY (shark tower sets start it; its points bank into the end-of-ball bonus).
    let frenzy = ChompFrenzy()
    /// M6 v9: QUICKSHOTS (mini lane → harpoon lane → the fin).
    let quick = ChompQuickshot()
    /// M6 v10: the FLIP-FLOP SMACK (the real machete). Permanent +1x: cameo jackpots + first-try captures + Night Search.
    let smack = ChompSmack()
    /// M6 v11: BISCUIT (the real Pipit) — a stick at a random beach shot on every Fish Phone bank completion.
    let biscuit = ChompBiscuit()
    /// M6 v12: SALTY'S BAIT, TACKLE & THERAPY (the real Quint's Shack) — a made wave ramp lights it at the right ramp.
    let shack = ChompShack()
    /// M6 v13: SANDCASTLE FESTIVAL FIREWORKS (the real 4th of July) — lit at the center ramp once all five cameos are played.
    let festival = ChompFestival()
    /// M6 v16: REVENGE OF KEVIN, the video mode (the table waits while it runs).
    private var video: ChompVideo?
    /// v16c: the speed physics runs at outside the video (the Play Lab's pass in DEBUG).
    private var normalPhysicsSpeed: CGFloat {
        #if DEBUG
        return playLab?.physicsSpeed ?? 1
        #else
        return 1
        #endif
    }
    private var festivalQualified: Bool {
        #if DEBUG
        if festival.debugQualified { return !festival.played }
        #endif
        return cameos.festivalLit && !festival.played
    }
    private var shackFree: [ChompShack.Award] {
        var f: [ChompShack.Award] = [.tourists, .junk, .bonus5M, .bonusX, .points5M]
        if !fish.lit, !fish.armed, !fish.nightActive { f.append(.fishPhone) }
        if quick.mult < ChompQuickshot.maxMult { f.append(.maxQuickshot) }
        if !knots.lit, !knots.running { f.append(.knot) }
        if !kickbackLit { f.append(.tube) }
        if junk.allFound { f.removeAll { $0 == .junk } }      // v12b: a junk award would open Salty's sale card on the same shot
        return f
    }
    private var smackInlaneBlink = false
    private var smackPermanent: Int { cameos.macheteBonus + game.smackBonus }
    #if DEBUG
    // M6 v17: the balance Play Lab's score tally — each frame's score change goes to the banner raised with it
    // (digits → #), "SWITCHES" when none was, the end-of-ball bonus on its own; printed per game as LAB: SCORE.
    private var scoreTally: [String: Int] = [:]
    private var scoreTallyLast = 0
    private var scoreTallyBanner: String?
    private var scoreTallyHeld = false
    private func scoreTallyFlush() {
        let delta = game.score - scoreTallyLast
        if delta > 0 {
            let key = (scoreTallyBanner ?? "SWITCHES")
                .replacingOccurrences(of: "[0-9][0-9.,]*[KMB]?", with: "#", options: .regularExpression)
            scoreTally[key, default: 0] += delta
        }
        scoreTallyLast = game.score
        scoreTallyBanner = nil
        scoreTallyHeld = false
    }
    #endif
    private var tigerShots = 0                           // M6 v15: major shots since a flip-lock (Tiger: 5 relight it)
    private var frenzyBlinking = false
    private var fishBlinking = false
    private var knotInlaneBlink = false
    private var advanceLaneBlink = false                 // M6 v3: the mini lane blinks while advance bounty is lit there
    private var rescuePlayed = false, searchPlayed = false
    static let celebrationGreen = SKColor(red: 0.25, green: 0.95, blue: 0.35, alpha: 1)
    private var canStartWizard: Bool {
        !anyMultiball && !cameos.isRunning && beaches.meltdownShot == nil && !victory.active && !festival.active   // M6 v13
            && !choicePending && !rescuePending && !searchPending          // v13b
    }
    #if DEBUG
    private var debugVictoryEveryBall = false       // `defaults write … chomp-victory -bool YES` (labs)
    #endif
    private var modeMB: Bool { rescue.active || search.active }
    private var anyMultiball: Bool { kevin.multiballActive || rescue.active || search.active || celebration.active || hunts.multiballActive || fish.nightActive }
    private var mbLaunchesPending = 0
    private var mbNextLaunchAt: TimeInterval = 0
    private var mbSaveUntil: TimeInterval = -1
    /// M5 v5: flip-lock — in a multiball, ACTION while a ball sits on the raised pier flipper keeps it raised 20 s.
    private var flipLockUntil: TimeInterval = -1
    private var flipLockUsed = false
    #if DEBUG
    private var pierCatchUntil: TimeInterval = -1           // M5 v5c: the robot holding right for a flip-lock catch
    #endif
    private var flipLocked: Bool { flipLockUntil > gameTime }
    static let flipLockSeconds: TimeInterval = 20
    static let flipLockLongSeconds: TimeInterval = 30       // M6 v2: after Mako-Moto (p: "a longer flip-lock timer")
    static let flipLockSpot = CGPoint(x: 490, y: 562)       // where a held ball rests on the raised pier flipper
    private var touristDots: [ChompShot: [SKShapeNode]] = [:]
    private var sharkHitAt: [TimeInterval] = [-1, -1, -1]
    private var shotLamps: [ChompShot: SKShapeNode] = [:]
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
    private var nextBallAt: TimeInterval?
    /// M5 v9: the end-of-ball bonus count, one line at a time in the LED strip (game.bonusText).
    private var bonusSteps: [String] = []
    private var bonusStepAt: TimeInterval = 0
    private var bonusTallyEnd: TimeInterval = 0
    private static let bonusStepSeconds: TimeInterval = 0.7
    private static let bonusShots: Set<String> = ["leftLoop", "waveRamp", "centerRamp", "rightRamp", "boat", "reel", "harpoonGate"]
    private var bannerClearAt: TimeInterval?

    /// The menu: physics stopped, whole-table camera, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            if isAttractMode { endVideoForNewGame() }          // M6 v16c: the menu closes the video
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls(); kit.stopRoll(); kit.stopLoops() }      // M9 v1 (v3: + the bed)
            #if DEBUG
            if isAttractMode { shotLab = nil }         // Menu stops the Shot Lab
            if isAttractMode { stopPlayLab(saving: true) }      // and the Play Lab (saving the games so far)
            #endif
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls(); kit.stopRoll() } else { padAArmed = false }   // M9 v1
            kit.holdLoops(isGamePaused)                         // M9 v3: the bed pauses where it is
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
    static let wallColor = ChompTableLayout.postcardArt ? SKColor(red: 0.13, green: 0.20, blue: 0.29, alpha: 1)   // M7 v2: ink navy
                                                         : SKColor(red: 0.62, green: 0.71, blue: 1.0, alpha: 1)
    static let floorColor = SKColor(red: 0.05, green: 0.07, blue: 0.14, alpha: 1)
    /// M3 v20: the plastic between the play area and the playfield's edge (dark blue, as the real plastics are blue).
    static let plasticColor = ChompTableLayout.postcardArt ? SKColor(red: 0.98, green: 0.89, blue: 0.71, alpha: 1)   // M7 v2: warm cream
                                                            : SKColor(red: 0.09, green: 0.13, blue: 0.30, alpha: 1)
    /// Orange = anything one-way (the skill's grey-box colours).
    static let oneWayColor = SKColor(red: 1.0, green: 0.62, blue: 0.24, alpha: 1)
    /// The build tag shown on screen (one place: the live readout used to carry its own stale copy, "T7 M2 v15").
    static let buildTagText = "T7 M9 v4"
    // M7 v6: with the postcard art the targets are lifeguard coral (dark = faded brick); grey box: gold / brown.
    static let bankLitColor = ChompTableLayout.postcardArt ? SKColor(red: 0.91, green: 0.39, blue: 0.29, alpha: 1)
                                                           : SKColor(red: 1.0, green: 0.84, blue: 0.36, alpha: 1)
    static let bankDarkColor = ChompTableLayout.postcardArt ? SKColor(red: 0.42, green: 0.24, blue: 0.22, alpha: 1)
                                                            : SKColor(red: 0.35, green: 0.30, blue: 0.16, alpha: 1)
    static let lampOnColor = SKColor(red: 0.45, green: 1.0, blue: 0.55, alpha: 1)
    static let lampOffColor = ChompTableLayout.postcardArt ? SKColor(red: 0.13, green: 0.20, blue: 0.29, alpha: 0.55)   // M7 v6
                                                           : SKColor(red: 0.14, green: 0.28, blue: 0.18, alpha: 0.9)

    init(game: ChompGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: ChompTableLayout.worldSize)
        hunts.takeDart = { [weak self] in self?.junk.useDart() ?? false }   // M6 v5: Lawn Darts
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
        physicsWorld.gravity = CGVector(dx: 0, dy: ChompTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        buildTable()
        ArtDimming.install(in: self, z: -19.9)   // Settings: dim the table art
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
        if shotLab != nil { return .topDown }
        #endif
        if isAttractMode { return .topDown }
        // M5 v15 (Aaron: "Multiball should go to the top down view or you lose sight of a ball or two"): the whole table
        // while any multiball runs (Kevin's, Tourist Taxi, Missing Sunscreen), as Grey Invasion / Monsoon / Cthulhu do;
        // the shared "Multiball: Full Table / Follow" setting can keep the chosen camera instead.
        if anyMultiball && settings.multiballFullTable { return .topDown }
        return settings.cameraMode
    }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        addFloor()
        addWall(points: ChompTableLayout.outerWall,
                friction: ChompTableLayout.railFriction, restitution: ChompTableLayout.railRestitution)
        addWall(points: ChompTableLayout.leftLaneGuide)
        addWall(points: ChompTableLayout.leftOutlaneWall)
        addWall(points: ChompTableLayout.leftOutlanePostRail)
        addWall(points: ChompTableLayout.rightOutlanePostRail)
        addWall(points: ChompTableLayout.rightOutlaneWall)
        addWall(points: ChompTableLayout.rightApron)
        addWall(points: ChompTableLayout.rightLaneGuide)           // M2 v16: solid (the save gate is gone, as on the real table)
        addWall(points: ChompTableLayout.pierPlastic)              // M2 v2: the pier flipper hangs from this block

        for s in [ChompTableLayout.leftSling, ChompTableLayout.rightSling] {
            let sling = ChompSlingshot(top: s.top, corner: s.corner, tip: s.tip, artBaked: false,
                                      kickFrom: ChompTableLayout.slingKickFrom, kickTo: ChompTableLayout.slingKickTo)
            addChild(sling)
            slingshots.append(sling)
        }
        hitHaptic.prepare()

        leftFlipper = ChompFlipper(side: .left, pivot: ChompTableLayout.leftFlipperPivot)
        rightFlipper = ChompFlipper(side: .right, pivot: ChompTableLayout.rightFlipperPivot)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)
        // The pier mini-flipper: on the right button, same angles and speeds as the main flippers, shorter.
        miniFlipper = ChompFlipper(side: .right, pivot: ChompTableLayout.miniFlipperPivot,
                                   length: ChompTableLayout.miniFlipperLength,
                                   pivotRadius: ChompTableLayout.miniFlipperPivotRadius,
                                   tipRadius: ChompTableLayout.miniFlipperTipRadius,
                                   restAngle: ChompTableLayout.miniFlipperRestAngle,
                                   travel: ChompTableLayout.miniFlipperTravel)
        miniFlipper.attach(to: self)

        for (i, x) in ChompTableLayout.laneRolloverXs.enumerated() {
            let lane = ChompRollover(letter: ChompTableLayout.laneLetters[i], x: x)
            addChild(lane)
            rollovers.append(lane)
        }
        let mini = ChompRollover(letter: "", x: ChompTableLayout.miniLaneSwitch.x, y: ChompTableLayout.miniLaneSwitch.y)
        addChild(mini)
        miniLane = mini
        let b = ChompBumper(at: ChompTableLayout.bumperCenter)
        addChild(b)
        bumper = b
        do {                                                         // M4 v4b: the plunge pin
            let r = ChompTableLayout.plungePinRadius
            let pin = SKShapeNode(circleOfRadius: r)
            pin.position = ChompTableLayout.plungePin
            pin.fillColor = SKColor(white: 0.6, alpha: 1)
            pin.strokeColor = SKColor(white: 1, alpha: 0.6)
            pin.lineWidth = 1
            pin.zPosition = 1
            let body = SKPhysicsBody(circleOfRadius: r)
            body.isDynamic = false
            body.restitution = ChompTableLayout.outlaneSavePostRestitution
            body.friction = 0.2
            body.categoryBitMask = ChompPhysicsCategory.wall
            body.collisionBitMask = ChompPhysicsCategory.ball
            pin.physicsBody = body
            addChild(pin)
        }
        addWall(points: ChompTableLayout.barrelEnd)                  // M4 v4c: the yellow barrel's end
        addBuoy()
        addKickbackLamp()
        addUpPosts()
        addOutlaneSave()
        addLeftSide()
        addWaveRamp()
        addCenterRamp()
        addBoat()
        kit.preload(ChompSound.clipNames)                      // M9 v1: decoded while the table builds
        kit.preloadLoops(Self.bedLoops)                        // M9 v3
        addRightRamp()
        addPlunger()
        // addLaunchGate()   // M4 v4: no gate — the plunge comes out beside the bumper and rides the right lane up
        if ChompTableLayout.flattenStaticArt { flattenStaticArt() }
    }

    /// M3 v19c: paints the shapes that never change into two sprites (ChompFlatten): the floor level — the floor, the
    /// walls (wall-category edge bodies) and the ramps' floor-level parts (shadows, feet, plastic edges) — under
    /// everything that moves or lights, and the ramps' raised parts (plastics, wires, ties, posts) at z 15: over floor
    /// balls (10), targets and the bumper, under the ramp labels (20–21), the reel (22) and ramp balls (29–30), as before.
    private func flattenStaticArt() {
        var low: [SKShapeNode] = []
        var high: [SKShapeNode] = []
        for case let n as SKShapeNode in children where n !== plunger {
            if n.zPosition <= -20 { low.append(n); continue }          // the outline (M3 v20) and the floor
            if let body = n.physicsBody, body.categoryBitMask == ChompPhysicsCategory.wall,
               !upPosts.contains(where: { $0 === n }), n.zPosition <= -5 {
                low.append(n)
            }
        }
        for ramp in ramps {
            ramp.enumerateChildNodes(withName: ".//*") { node, _ in
                guard let shape = node as? SKShapeNode else { return }
                var z = shape.zPosition
                var p = shape.parent
                while let cur = p, cur !== self { z += cur.zPosition; p = cur.parent }
                if z <= -5 { low.append(shape) } else if z >= 11 { high.append(shape) }
            }
        }
        let pixels = min(max(UITraitCollection.current.displayScale, 2), 3)
        ChompFlatten.flatten(low, in: self, spriteZ: -19.5, pixelsPerPoint: pixels)
        ChompFlatten.flatten(high, in: self, spriteZ: 15, pixelsPerPoint: pixels)
    }

    /// The playfield floor inside the outer wall.
    private func addFloor() {
        if ChompTableLayout.postcardArt {                // M7 v2: the beach-postcard floor (the whole world, 3 px/pt)
            let art = SKSpriteNode(imageNamed: "chomp_floor")
            art.size = CGSize(width: 600, height: 1360)
            art.position = CGPoint(x: 300, y: 680)
            art.zPosition = -20.5
            addChild(art)
            return
        }
        // M3 v20: the real playfield's outline (square top at y 1305); outside our play area it reads as plastic.
        let outline = SKShapeNode(rect: ChompTableLayout.playfieldRect)
        outline.fillColor = Self.plasticColor
        outline.strokeColor = Self.wallColor
        outline.lineWidth = 3
        outline.zPosition = -20.5
        addChild(outline)
        let path = CGMutablePath()
        path.addLines(between: ChompTableLayout.outerWall)
        path.closeSubpath()
        let floor = SKShapeNode(path: path)
        floor.fillColor = Self.floorColor
        floor.strokeColor = .clear
        floor.zPosition = -20
        addChild(floor)
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = ChompTableLayout.wallFriction,
                         restitution: CGFloat = ChompTableLayout.wallRestitution,
                         z: CGFloat = -19.5) {
        // M3 v13b: a closed outline (last point = first) is built as an edge LOOP. As an edge chain its closing segment
        // went missing in physics (the drop probe: a ball rested where the reel block's top edge should be; balls got
        // inside the pier block and the reel block through their closing edges).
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
        node.lineWidth = 3
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = z

        let body = closed ? SKPhysicsBody(edgeLoopFrom: path) : SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = ChompPhysicsCategory.wall
        body.collisionBitMask = ChompPhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
    }

    /// The kickback lamp over the left outlane: lit = the next ball down that outlane is fired back up.
    private func addKickbackLamp() {
        let lamp = SKShapeNode(circleOfRadius: 7)
        lamp.position = ChompTableLayout.kickbackLamp
        lamp.fillColor = Self.lampOnColor
        lamp.strokeColor = SKColor(white: 1, alpha: 0.3)
        lamp.lineWidth = 1
        lamp.zPosition = -18
        addChild(lamp)
        kickbackLamp = lamp
    }

    private func setKickbackLit(_ lit: Bool) {
        kickbackLit = lit
        kickbackLamp?.fillColor = lit ? Self.lampOnColor : Self.lampOffColor
    }

    /// The inlane up-posts. Down: a dim cap flush with the floor and no body. Up: a grey post (a wall) the ball sits on.
    private func addUpPosts() {
        for p in [ChompTableLayout.leftUpPost, ChompTableLayout.rightUpPost] {
            let post = SKShapeNode(circleOfRadius: ChompTableLayout.upPostRadius)
            post.position = p
            post.zPosition = 1
            post.lineWidth = 1.5
            addChild(post)
            upPosts.append(post)
        }
        for i in upPosts.indices { setUpPost(i, up: false) }
    }

    private func setUpPost(_ i: Int, up: Bool) {
        let post = upPosts[i]
        upPostUp[i] = up
        upPostDropAt[i] = nil
        post.removeAllActions()
        if up {
            let body = SKPhysicsBody(circleOfRadius: ChompTableLayout.upPostRadius)
            body.isDynamic = false
            body.restitution = 0.1
            body.friction = 0.2
            body.categoryBitMask = ChompPhysicsCategory.wall
            body.collisionBitMask = ChompPhysicsCategory.ball
            post.physicsBody = body
            post.fillColor = SKColor(white: 0.78, alpha: 1)
            post.strokeColor = SKColor(white: 1, alpha: 0.9)
            post.setScale(0.4)
            post.run(.scale(to: 1, duration: 0.08))
        } else {
            // Wake a ball resting on the post, or it can stay asleep in mid-air once the body under it is gone.
            let clear = ChompTableLayout.upPostRadius + ChompTableLayout.ballRadius + 2
            for b in balls where hypot(b.position.x - post.position.x, b.position.y - post.position.y) < clear {
                b.physicsBody?.isResting = false
            }
            post.physicsBody = nil
            post.fillColor = SKColor(white: 0.25, alpha: 1)
            post.strokeColor = SKColor(white: 1, alpha: 0.2)
            post.setScale(1)
        }
    }

    /// The right outlane save: a rubber post on the outer wall. M2 v16: the one-way gate in the right lane guide is gone
    /// (the real table has only the post, which saves a ball with a nudge).
    private func addOutlaneSave() {
        let r = ChompTableLayout.outlaneSavePostRadius
        let post = SKShapeNode(circleOfRadius: r)
        post.position = ChompTableLayout.outlaneSavePost
        post.fillColor = SKColor(white: 0.6, alpha: 1)
        post.strokeColor = SKColor(white: 1, alpha: 0.6)
        post.lineWidth = 1
        post.zPosition = 1
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = ChompTableLayout.outlaneSavePostRestitution
        body.friction = 0.2
        body.categoryBitMask = ChompPhysicsCategory.wall
        body.collisionBitMask = ChompPhysicsCategory.ball
        post.physicsBody = body
        addChild(post)

    }

    /// Milestone 2 v1: the harpoon lane, the left loop and tongue, the spinner, the quickshot gate and rollovers, the
    /// harpoon lane's deflector and the Fish Phone 3-bank.
    private func addLeftSide() {
        addWall(points: ChompTableLayout.harpoonInner)
        addWall(points: ChompTableLayout.tongue)
        addWall(points: ChompTableLayout.loopRight)
        addWall(points: ChompTableLayout.harpoonDeflector)
        addWall(points: ChompTableLayout.bankBackboard)

        let g = ChompTableLayout.quickshotGate
        let gate = SKShapeNode()
        let path = CGMutablePath()
        path.move(to: g.a)
        path.addLine(to: g.b)
        gate.path = path
        gate.strokeColor = Self.oneWayColor
        gate.lineWidth = 2
        gate.zPosition = -19
        let gb = SKPhysicsBody(edgeFrom: g.a, to: g.b)
        gb.friction = 0.05
        gb.restitution = 0.2
        gb.categoryBitMask = ChompPhysicsCategory.diverter
        gb.collisionBitMask = ChompPhysicsCategory.ball
        gate.physicsBody = gb
        addChild(gate)

        let s = ChompSpinner(from: ChompTableLayout.spinnerLine.a, to: ChompTableLayout.spinnerLine.b)
        addChild(s)
        spinner = s

        for p in ChompTableLayout.quickshotSwitches {
            let lane = ChompRollover(letter: "", x: p.x, y: p.y)
            addChild(lane)
            quickshotLanes.append(lane)
        }

        let size = ChompTableLayout.bankTargetSize
        for c in ChompTableLayout.bankCenters {
            let node = SKShapeNode(rectOf: size, cornerRadius: 2)
            node.position = c
            node.zRotation = (ChompTableLayout.bankNormalDegrees - 90) * .pi / 180   // the long side faces the normal
            node.strokeColor = SKColor(white: 1, alpha: 0.6)
            node.lineWidth = 1
            node.zPosition = 1
            let body = SKPhysicsBody(rectangleOf: size)
            body.isDynamic = false
            body.restitution = 0.2
            body.friction = 0.2
            body.categoryBitMask = ChompPhysicsCategory.target
            body.collisionBitMask = ChompPhysicsCategory.ball
            body.contactTestBitMask = ChompPhysicsCategory.ball
            node.physicsBody = body
            addChild(node)
            bankTargets.append(node)
        }
        resetBank()
    }

    /// The Fish Phone bank's standups: lit = still to hit, dark = hit (M2 v1 placeholder until the fish finder rules).
    private func resetBank() {
        bankDown = [false, false, false]
        for t in bankTargets { t.fillColor = Self.bankLitColor }
    }

    /// The loop's switches and the spinner, from the ball's move this frame (after physics: velocities and score only).
    private func leftSideSwitches(_ ball: ChompBall, from p0: CGPoint, to p: CGPoint) {
        guard ball.isOnFloor, let body = ball.physicsBody else { return }
        let inLoop = p.x > ChompTableLayout.tongueRightX - 4 && p.x < 151                     // the switches reach ~10 pt past their ends
        guard inLoop else { return }
        if ChompTableLayout.spinnerSwitch.crossing(from: p0, to: p) != .none {
            let v = body.velocity
            spinner?.kick(ballSpeed: hypot(v.dx, v.dy))
            labEvent("spinner")
            body.velocity = CGVector(dx: v.dx * ChompSpinner.ballSpeedKept, dy: v.dy * ChompSpinner.ballSpeedKept)
        }
        if ChompTableLayout.loopEntranceSwitch.crossing(from: p0, to: p) == .forward {
            showBanner("LEFT LOOP")
            labEvent("leftLoop")
            game.add(ChompPoints.loop)
            sfx(.orbit)
        }
    }

    /// M2 v5: the wave ramp (ChompRamp, Table 06's ramp): a plastic ramp from the mouth beside the loop up and over the
    /// top-left, then a wire down the right side onto the pier flipper's block.
    private func addWaveRamp() {
        let ramp = ChompRamp(path: ChompTableLayout.wavePath, apexDistance: ChompTableLayout.waveApexDistance,
                             mouthHalfWidth: ChompTableLayout.waveMouthHalfWidth, halfWidth: ChompTableLayout.waveHalfWidth,
                             flareLength: ChompTableLayout.waveFlareLength, postLength: 0,
                             lowLength: ChompTableLayout.waveLowLength)
        addChild(ramp)
        ramps.append(ramp)
        // M2 v11: the lane's floor walls below the ramp's entrance — the left one down to the loop's post, the right one
        // ending higher with a rounded rubber end (the staggered opening).
        addWall(points: ChompTableLayout.waveLaneLeft)
        addWall(points: ChompTableLayout.waveRightBlock)       // M2 v12: the fat rounded end
    }

    /// M3 v1: the center ramp: up the lane right of the wave ramp's block, round a U-turn and down its wire into the
    /// left inlane. Its own wire level (lowWire), drawn just under the wave ramp where they cross.
    private func addCenterRamp() {
        let ramp = ChompRamp(path: ChompTableLayout.centerPath, apexDistance: ChompTableLayout.centerApexDistance,
                             mouthHalfWidth: ChompTableLayout.centerMouthHalfWidth,
                             halfWidth: ChompTableLayout.centerHalfWidth,
                             flareLength: ChompTableLayout.centerFlareLength, postLength: 0,
                             lowLength: ChompTableLayout.centerLowLength,
                             wallCategory: ChompPhysicsCategory.lowWireWall, ballCategory: ChompPhysicsCategory.lowWireBall,
                             zShift: -1)
        addChild(ramp)
        ramps.append(ramp)
        centerRamp = ramp
        // M3 v2: the real entrance's funnel — the block's edge up to the flap, a rubber post and the wall from it.
        addWall(points: ChompTableLayout.centerJamb)
        addWall(points: ChompTableLayout.centerFunnel)
        let r = ChompTableLayout.centerPostRadius
        let post = SKShapeNode(circleOfRadius: r)
        post.position = ChompTableLayout.centerPost
        post.fillColor = SKColor(white: 0.6, alpha: 1)
        post.strokeColor = SKColor(white: 1, alpha: 0.6)
        post.lineWidth = 1
        post.zPosition = 1
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = ChompTableLayout.outlaneSavePostRestitution      // the same rubber
        body.friction = 0.2
        body.categoryBitMask = ChompPhysicsCategory.wall
        body.collisionBitMask = ChompPhysicsCategory.ball
        post.physicsBody = body
        addChild(post)
    }

    /// M3 v10: the right ramp: up the tight lane right of the reel, round a J-hook to the left and down its wire into
    /// the right inlane. Its own wire level (hookWire), drawn under the wave ramp where they cross.
    private func addRightRamp() {
        let ramp = ChompRamp(path: ChompTableLayout.rightPath, apexDistance: ChompTableLayout.rightApexDistance,
                             mouthHalfWidth: ChompTableLayout.rightMouthHalfWidth,
                             halfWidth: ChompTableLayout.rightHalfWidth,
                             flareLength: ChompTableLayout.rightFlareLength, postLength: 0,
                             lowLength: ChompTableLayout.rightLowLength,
                             riseLength: ChompTableLayout.rightApexDistance,     // M3 v12: a short climb to the hook
                             wallCategory: ChompPhysicsCategory.hookWireWall, ballCategory: ChompPhysicsCategory.hookWireBall,
                             zShift: -1)
        addChild(ramp)
        ramps.append(ramp)
        rightRamp = ramp
    }

    /// M3 v4: the boat — its housing and the captive ball in the channel up its middle.
    private func addBoat() {
        addWall(points: ChompTableLayout.boatHousing)
        addWall(points: ChompTableLayout.boatFunnelLeft)    // M5 v4d: one ball wide above the mouth
        addWall(points: ChompTableLayout.boatFunnelRight)
        addWall(points: ChompTableLayout.rampIsland)       // M3 v8: the real plastics that close the stuck-ball traps
        addWall(points: ChompTableLayout.bankWedge)
        addReel()
        addFin()
        addChumBucket()
        addSharkTower()
        let b = ChompCaptiveBall(mouth: ChompTableLayout.boatMouth, heading: .pi / 2,
                                 length: ChompTableLayout.boatChannelLength, halfWidth: ChompTableLayout.boatHalfWidth,
                                 postRadius: ChompTableLayout.boatPostRadius, lip: ChompTableLayout.boatLip)
        addChild(b)
        boat = b
        let toy = ChompKevinToy(centre: CGPoint(x: 350, y: 1095),                   // M8 v1: behind the captive ball's channel
                                window: CGRect(x: 308, y: 1046, width: 84, height: 130))
        addChild(toy)
        kevinToy = toy
        addShotLamps()
    }

    // MARK: - M5 v2: Kevin's cameos

    /// Arrow inserts below the shots the cameos light (grey-box lamps until the art).
    private func addShotLamps() {
        for (shot, spot) in ChompTableLayout.shotLampSpots {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 11, y: 0))
            path.addLine(to: CGPoint(x: -7, y: 8))
            path.addLine(to: CGPoint(x: -7, y: -8))
            path.closeSubpath()
            let lamp = SKShapeNode(path: path)
            lamp.position = spot.0
            lamp.zRotation = spot.1 * .pi / 180
            lamp.strokeColor = SKColor(white: 0, alpha: 0.5)
            lamp.lineWidth = 1
            lamp.fillColor = Self.shotLampOff
            lamp.zPosition = 0.8
            addChild(lamp)
            shotLamps[shot] = lamp
            guard ChompShot.beach.contains(shot) else { continue }
            var dots: [SKShapeNode] = []                   // M5 v3: the beach's three tourists, under its arrow
            for k in 0..<ChompBeaches.touristsPerBeach {
                let dot = SKShapeNode(circleOfRadius: 4)
                dot.position = CGPoint(x: spot.0.x + CGFloat(k - 1) * 11, y: spot.0.y - 20)
                dot.strokeColor = SKColor(white: 0, alpha: 0.5)
                dot.lineWidth = 1
                dot.fillColor = Self.shotLampOff
                dot.zPosition = 0.8
                addChild(dot)
                dots.append(dot)
            }
            touristDots[shot] = dots
        }
    }

    static let touristLit = SKColor(red: 1.0, green: 0.85, blue: 0.2, alpha: 1)
    static let touristSaved = SKColor(red: 0.3, green: 0.9, blue: 0.45, alpha: 1)
    static let meltdownRed = SKColor(red: 1.0, green: 0.2, blue: 0.2, alpha: 1)

    /// M5 v3: the tourist lamps under each beach shot (lit = yellow blinking, saved = green, closed = red).
    private func updateTouristDots(_ now: TimeInterval) {
        let slow = Int(now * LessFlashing.blink(4)) % 2 == 0, fast = Int(now * LessFlashing.blink(10)) % 2 == 0
        for (shot, dots) in touristDots {
            if rescue.active {                                       // M5 v10: saved green, waiting yellow, eaten red
                let s = rescue.saved[shot] ?? 0, w = rescue.waiting[shot] ?? 0
                for (k, dot) in dots.enumerated() {
                    let c: SKColor = k < s ? Self.touristSaved
                        : k < s + w ? (shot == rescue.sharkShot ? (fast ? Self.shotLampBlue : .white) : (slow ? Self.touristLit : Self.shotLampOff))
                        : Self.meltdownRed
                    if dot.fillColor != c { dot.fillColor = c }
                }
                continue
            }
            let saved = beaches.rescued[shot] ?? 0, lit = beaches.lit[shot] ?? 0
            for (k, dot) in dots.enumerated() {
                let c: SKColor
                if shot == beaches.meltdownShot { c = fast ? Self.meltdownRed : .white }
                else if beaches.closed.contains(shot) { c = Self.meltdownRed }
                else if k < saved { c = Self.touristSaved }
                else if k < saved + lit { c = slow ? Self.touristLit : Self.shotLampOff }
                else { c = Self.shotLampOff }
                if dot.fillColor != c { dot.fillColor = c }
            }
        }
    }

    private func applyBeaches(_ effects: [ChompBeaches.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .meltdownStarted:
                sfx(.modeStart)
                bigHaptic.impactOccurred()
            case .extraBall:
                game.ballsLeft += 1
                game.extraBallsEarned += 1
                showBanner("EXTRA BALL", hold: true)
                sfx(.extraBall)
                bigHaptic.impactOccurred()
            case .beachJunk:
                game.beachJunkLit += 1
            case .allClosed:
                beachWaveClosed()                      // M5 v10 / v11: the choice, then it starts once no other multiball runs
            }
        }
    }

    /// M5 v10: TOURIST TAXI's effects (its multiball uses the same serve / save / end machinery as Kevin's).
    private func applyRescue(_ effects: [ChompRescue.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .startMultiball(let n):
                mbLaunchesPending += max(0, n - balls.count)
                mbNextLaunchAt = gameTime + 0.5
                mbSaveUntil = gameTime + ChompRescue.saveSeconds
                sfx(.multiball)
                bigHaptic.impactOccurred()
            case .victoryCombos(let u):                          // M5 v12
                applyVictory(victory.start(untilBallEnd: u))
            case .addBall:
                if balls.count + mbLaunchesPending < ChompKevin.maxBalls {
                    mbLaunchesPending += 1
                    mbNextLaunchAt = max(mbNextLaunchAt, gameTime + 0.5)
                    sfx(.addBall)
                }
            case .multiballOver:
                mbLaunchesPending = 0
                mbSaveUntil = -1
            }
        }
    }

    /// M5 v13: the wizard mode's effects.
    private func applyWizard(_ effects: [ChompWizard.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .started(let save):
                wizardSaveUntil = gameTime + save
                sfx(.wizardStart)
                bigHaptic.impactOccurred()
            case .completed:
                sfx(.wizardComplete)
                bigHaptic.impactOccurred()
                cameraRig.shake(strength: 6, duration: 0.5)
                applyCelebration(celebration.start(rescuePlayed: rescuePlayed, searchPlayed: searchPlayed))   // M5 v17
            }
        }
        if !effects.isEmpty, !wizard.active {                // v13b: the Photo Op's blink back to the real state
            for (i, t) in sharkTargets.enumerated() { t.fillColor = sharkDown[i] ? Self.bankDarkColor : Self.bankLitColor }
        }
    }

    /// M6 v2: RIVAL SHARKS' effects (the bounty multiball uses the same serve / save / end machinery as the others).
    private func applyHunts(_ effects: [ChompHunts.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .choose(let list):
                guard let first = list.first else { break }
                var ask = !game.isRobot && !shotLabRunning   // M6 v18: the Shot Lab never waits on a card
                #if DEBUG
                if rulesLab != nil {
                    ask = false
                    if let p = rulesHuntPick, list.contains(p) { applyHunts(hunts.choose(p)); continue }   // M6 v21
                }
                #endif
                if ask {
                    game.huntChoice = list.map(\.rawValue) + (hunts.contractAvailable ? [-1] : [])   // v5b: -1 = the contract
                    isGamePaused = true
                } else {
                    applyHunts(hunts.choose(first))
                }
            case .startMultiball(let n, let save):
                mbLaunchesPending += max(0, n - balls.count)
                mbNextLaunchAt = gameTime + 0.5
                mbSaveUntil = gameTime + save
                sfx(.multiball)
                bigHaptic.impactOccurred()
            case .addBall:
                let cap = hunts.contractMultiball ? ChompHunts.contractBalls : ChompKevin.maxBalls   // M6 v4
                if balls.count + mbLaunchesPending < cap {
                    mbLaunchesPending += 1
                    mbNextLaunchAt = max(mbNextLaunchAt, gameTime + 0.5)
                    sfx(.addBall)
                }
            case .captured(let shark, let firstTry):
                if firstTry {                                   // a first-try capture: gear (Mako) or +1x Flip-Flop Smack
                    if shark == .mako { game.beachJunkLit += 1 } else { game.smackBonus += 1 }
                }
                sfx(.award)
                bigHaptic.impactOccurred()
                cameraRig.shake(strength: 6, duration: 0.5)
                celebration.bounties += 1
                applyCelebration(celebration.startRegular())   // the real table's celebration multiball
            case .multiballOver:
                mbLaunchesPending = 0
                mbSaveUntil = -1
            }
        }
    }

    /// M6 v5: the Pool Noodle (the real Barrel Hook) — Kevin Multiball would end: one more ball instead, once.
    private func poolNoodleExtends() -> Bool {
        guard kevin.multiballActive, !celebration.active, !hunts.multiballActive, !modeMB, !balls.isEmpty, nextBallAt == nil,
              junk.useNoodle() else { return false }                                 // v5b: not when the last balls drained together
        mbLaunchesPending += 1
        mbNextLaunchAt = gameTime + 0.3
        showBanner("POOL NOODLE · ONE MORE BALL", hold: true)
        sfx(.award)
        return true
    }

    /// M6 v13: the FESTIVAL's effects — its fireworks count toward SUPER CELEBRATION's jackpots.
    private func applyFestival(_ effects: [ChompFestival.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .started:
                sfx(.modeStart)
                bigHaptic.impactOccurred()
                cameraRig.shake(strength: 4, duration: 0.4)
            case .ended(let n):
                celebration.fireworks = n
                cameos.openChallenges()                         // M6 v14: the encounter challenges (v14b: a fresh boat hit lights one)
            }
        }
    }

    /// M6 v16: REVENGE OF KEVIN — the video mode starts over the frozen table.
    func startVideo() {
        guard video == nil, !game.isGameOver, !isAttractMode, celebrationEndsGameAt == nil,
              !balls.isEmpty, !exclusive, !anyMultiball else { return }   // v16c
        let v = ChompVideo()
        cameraRig.node.addChild(v)
        video = v
        physicsWorld.speed = 0
        showBanner("REVENGE OF KEVIN · THE FLIPPERS SWIM", hold: true)
        sfx(.modeStart)
        bigHaptic.impactOccurred()
    }

    private func updateVideo(_ v: ChompVideo, _ step: TimeInterval) {
        // v16c: camera children are already in screen points — only shrink to fit a small screen.
        v.setScale(min(1, (size.width - 16) / 324, (size.height - 120) / 464))
        v.position = .zero
        physicsWorld.speed = 0                                 // v16c: nothing (lab stop, menu) restarts the table under it
        let left = activeTouches.values.contains(.left) || padLeft || robotLeft
        let right = activeTouches.values.contains(.right) || padRight || robotRight
        guard let r = v.step(dt: step, left: left, right: right) else { return }
        v.removeFromParent()
        video = nil
        physicsWorld.speed = normalPhysicsSpeed
        game.add(r.award)                                      // 3000 × the video score (never smacked: no shot)
        showBanner("REVENGE OF KEVIN · VIDEO \(r.videoScore) · \(ChompCameos.millions(r.award))"
                   + (r.extraBall ? " · EXTRA BALL" : ""), hold: true)   // v16c: one banner
        #if DEBUG
        rulesLog("REVENGE OF KEVIN · VIDEO \(r.videoScore)")
        #endif
        if r.extraBall {
            game.ballsLeft += 1
            game.extraBallsEarned += 1
            sfx(.extraBall)
        }
    }

    private func endVideoForNewGame() {                       // v16c: leaves physics speed to the caller
        guard let v = video else { return }
        v.removeFromParent()
        video = nil
    }

    /// M6 v12: SALTY'S SHACK's effects — each award goes to the system it lights.
    private func applyShack(_ effects: [ChompShack.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .award(let a):
                switch a {
                case .lightHunt: applyHunts(hunts.lightFromShack())
                case .tourists:
                    for _ in 0..<Int.random(in: 1...2) {
                        applyBeaches(beaches.towerHit(Int.random(in: 0...2), modeRunning: cameos.isRunning))
                    }
                case .fishPhone: _ = fish.lightFromShack()
                case .junk: game.beachJunkLit += 1
                case .maxQuickshot: quick.maxMultiplier()
                case .knot: _ = knots.lightFromBiscuit()
                case .tube: setKickbackLit(true)
                case .bonus5M: game.ballBonus += 5_000_000
                case .bonusX: game.ballBonusX += 1
                case .points5M: break
                }
                sfx(.award)
            }
        }
    }

    /// M6 v11: BISCUIT's effects (the award goes to the system it lights).
    /// M6 v20: CHARACTER COMBOS — each finished combo pays and (the first time) raises the beaches' hurry-ups.
    private func applyCombos(_ awards: [ChompCombos.Award]) {
        for a in awards {
            game.add(a.points)
            showBanner("CHARACTER COMBO · " + a.banner, hold: true)
            if a.firstTime { beaches.comboBonus += ChompCombos.beachBonusPerCombo }
            sfx(.combo)
        }
    }

    private func applyBiscuit(_ effects: [ChompBiscuit.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .award(let a):
                switch a {
                case .smack: smack.addTemporary()
                case .junk: game.beachJunkLit += 1
                case .tube: setKickbackLit(true)
                case .knot: if !knots.lightFromBiscuit() { smack.addTemporary() }
                }
                sfx(.bark)
            }
        }
    }

    /// M6 v12b: a smacked shot's own base points (the scene adds them outside cameoEvent, so the smack adds the extra).
    static func smackBase(_ s: ChompShot) -> Int {
        switch s {
        case .leftLoop: return ChompPoints.loop
        case .waveRamp: return ChompPoints.waveRamp
        case .centerRamp: return ChompPoints.centerRamp
        case .rightRamp: return ChompPoints.rightRamp
        case .boat: return ChompPoints.boat
        case .fin: return ChompPoints.fin
        default: return 0
        }
    }

    /// M6 v10: the FLIP-FLOP SMACK's effects.
    private func applySmack(_ effects: [ChompSmack.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text, hold: true)
            }
        }
    }

    /// M6 v9: QUICKSHOTS' effects.
    private func applyQuick(_ effects: [ChompQuickshot.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .lightJunk:
                game.beachJunkLit += 1
                sfx(.award)
            case .extraBall:
                game.ballsLeft += 1
                game.extraBallsEarned += 1
                showBanner("EXTRA BALL", hold: true)
                sfx(.extraBall)
                bigHaptic.impactOccurred()
            }
        }
    }

    /// M6 v7: FEEDING FRENZY's effects — its points go to the bank, paid in every end-of-ball bonus.
    private func applyFrenzy(_ effects: [ChompFrenzy.Effect]) {
        for e in effects {
            switch e {
            case .bank(let points, let banner):
                if points > 0 { game.frenzyBank += points }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .started:
                sfx(.modeStart)
                bigHaptic.impactOccurred()
            case .targetHit:
                hunts.frenzyTargetHit()                         // the bounty's 2.5M a flashing target
                hitHaptic.impactOccurred(intensity: 0.8)
            }
        }
    }

    /// M6 v6: FISH PHONE's effects (Night Search uses the same serve / save / end machinery as the others).
    private func applyFish(_ effects: [ChompFishPhone.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .startMultiball(let n, let save):
                mbLaunchesPending += max(0, n - balls.count)
                mbNextLaunchAt = gameTime + 0.5
                mbSaveUntil = gameTime + save
                sfx(.multiball)
                bigHaptic.impactOccurred()
            case .lightJunk:
                game.beachJunkLit += 1
            case .smackPlus:
                game.smackBonus += 1                            // M6 v10
            case .startVideo:
                startVideo()                                    // M6 v16
            case .victoryCombos:
                if !balls.isEmpty { applyVictory(victory.start(untilBallEnd: true)) }   // v7b: not after both drained
            case .multiballOver:
                mbLaunchesPending = 0
                mbSaveUntil = -1
            }
        }
    }

    /// M6 v5: BEACH JUNK's effects.
    private func applyJunk(_ effects: [ChompJunk.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .collected(let piece):
                game.beachJunkLit = max(0, game.beachJunkLit - 1)
                sfx(.award)
                hitHaptic.impactOccurred(intensity: 0.8)
                if piece == .snorkel { snorkelSaveUntil = gameTime + ChompTableLayout.snorkelSaveBonus }   // v5b
            case .sellOffer(let sell, let keep):
                game.beachJunkLit = max(0, game.beachJunkLit - 1)
                var ask = !game.isRobot && !shotLabRunning   // M6 v18: the Shot Lab never waits on a card
                #if DEBUG
                if rulesLab != nil { ask = false }
                #endif
                if ask {
                    game.junkOffer = [sell, keep]
                    isGamePaused = true
                } else {
                    #if DEBUG
                    sellJunk(!rulesJunkKeep, sell: sell, keep: keep)   // M6 v22: the Rules Lab can keep
                    #else
                    sellJunk(true, sell: sell, keep: keep)   // Release: rulesJunkKeep is DEBUG-only (TestFlight fix)
                    #endif
                }
            }
        }
    }

    /// The Salty card's buttons.
    func chooseJunk(sell yes: Bool) {
        guard let o = game.junkOffer, o.count == 2 else { return }
        game.junkOffer = nil
        isGamePaused = false
        sellJunk(yes, sell: o[0], keep: o[1])
    }

    private func sellJunk(_ yes: Bool, sell: Int, keep: Int) {
        let smackMult = game.shotMultiplier                     // M6 v10: the gear cash-out isn't smacked
        game.shotMultiplier = 1
        applyJunk(junk.sell(yes, offer: (sell: sell, keep: keep)))
        game.shotMultiplier = smackMult
        if yes {
            hunts.gearSold = true                               // qualifies KEVIN: THE CONTRACT
            bigHaptic.impactOccurred()
        }
    }

    /// The rival-shark card's buttons (ChompHunts.Shark raw values).
    func chooseHunt(_ raw: Int) {
        guard game.huntChoice != nil else { return }
        game.huntChoice = nil
        isGamePaused = false
        if raw == -1 { applyHunts(hunts.chooseContract()) }                             // M6 v5b
        else if let s = ChompHunts.Shark(rawValue: raw) { applyHunts(hunts.choose(s)) }
    }

    /// M6 v1: the knot school's effects; a tied knot raises the bonus X (the game's first: this ball only).
    private func applyKnots(_ effects: [ChompKnots.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
                sfx(.lane)
            case .note(let text):
                showBanner(text)
            case .knotTied(let first):
                if first { game.ballBonusX += 1 } else { game.bonusX += 1 }
                sfx(.award)
                bigHaptic.impactOccurred()
                #if DEBUG
                rulesLog("bonusX \(game.bonusX)+\(game.ballBonusX)")
                #endif
            }
        }
    }

    /// M5 v17: SUPER CELEBRATION's effects; its end ends the game (the end-of-ball bonus one last time).
    private func applyCelebration(_ effects: [ChompCelebration.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .startMultiball(let n):
                mbLaunchesPending += max(0, n - balls.count)
                mbNextLaunchAt = gameTime + 0.5
                mbSaveUntil = gameTime + ChompCelebration.saveSeconds
                sfx(.multiball)
                bigHaptic.impactOccurred()
            case .multiballOver(let endsGame):
                mbLaunchesPending = 0
                mbSaveUntil = -1
                if endsGame { celebrationEndsGameAt = gameTime + 2.5 }   // the banner first, then the game ends (M6 v2: SUPER only)
            }
        }
    }
    private var celebrationEndsGameAt: TimeInterval?
    private var celebrationBallsPlayed: Int?

    /// M5 v17: the crew heads home — the last ball's bonus, then game over.
    private func endGameAfterCelebration(_ now: TimeInterval) {
        celebrationEndsGameAt = nil
        guard !game.isGameOver else { return }
        celebrationBallsPlayed = ChompGameState.ballsPerGame + game.extraBallsEarned - game.ballsLeft + 1   // v17b: the lab's count
        awardEndOfBallBonus(now)
        removeAllBalls()
        nextBallAt = nil
        mbLaunchesPending = 0
        mbSaveUntil = -1
        game.ballsLeft = 1
        game.ballDrained()
    }

    #if DEBUG
    /// M5 v17: the pause card's CELEBRATE button — start SUPER CELEBRATION now (perks from this game's multiballs).
    func debugStartCelebration() {
        guard !game.isGameOver, !anyMultiball, !wizard.active else { return }       // v17b: not over the wizard
        applyCelebration(celebration.start(rescuePlayed: rescuePlayed, searchPlayed: searchPlayed))
    }

    /// M5 v13: the pause card's WIZARD button — light SAY CHEESE, KEVIN! at the center ramp now.
    func debugLightWizard() {
        guard !game.isGameOver else { return }
        applyWizard(wizard.qualify())
    }
    #endif

    /// M5 v12: the victory combos' effects.
    private func applyVictory(_ effects: [ChompVictory.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            }
        }
    }

    /// M5 v11: odd waves ask (robots pick at random), even waves force the one not chosen last time.
    private func beachWaveClosed() {
        closureWaves += 1
        if closureWaves % 2 == 0 {
            let s = !lastChoseSearch                                  // v11b: name the one actually queued
            queueMultiball(search: s)
            showBanner(s ? ChompSearch.title : ChompRescue.title, hold: true)
        } else if game.isRobot || shotLabRunning {
            queueMultiball(search: Bool.random())
        } else {
            choicePending = true                                      // v11b: asked in updateCameos
        }
    }

    private func queueMultiball(search s: Bool) {
        lastChoseSearch = s
        if s { searchPending = true } else { rescuePending = true }
    }

    /// M5 v16: the wizard choice card's buttons.
    func chooseWizard(start: Bool) {
        guard game.wizardChoice else { return }
        game.wizardChoice = false
        isGamePaused = false
        if start { applyWizard(wizard.shot(.centerRamp, canStart: true)) } else { applyWizard(wizard.keepChumming()) }
    }

    /// The choice card's buttons.
    func chooseMultiball(search s: Bool) {
        guard game.multiballChoice else { return }
        game.multiballChoice = false
        queueMultiball(search: s)
        isGamePaused = false
    }

    /// M5 v11: MISSING SUNSCREEN's effects (the same multiball machinery as Kevin's and the taxi's).
    private func applySearch(_ effects: [ChompSearch.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
            case .note(let text):
                showBanner(text)
            case .startMultiball(let n):
                mbLaunchesPending += max(0, n - balls.count)
                mbNextLaunchAt = gameTime + 0.5
                mbSaveUntil = gameTime + ChompSearch.saveSeconds
                sfx(.multiball)
                bigHaptic.impactOccurred()
            case .victoryCombos(let u):                          // M5 v12
                if !(u && balls.isEmpty) { applyVictory(victory.start(untilBallEnd: u)) }   // v12b: not after the ball's lost
            case .addBall:
                if balls.count + mbLaunchesPending < ChompKevin.maxBalls {
                    mbLaunchesPending += 1
                    mbNextLaunchAt = max(mbNextLaunchAt, gameTime + 0.5)
                    sfx(.addBall)
                }
            case .multiballOver:
                mbLaunchesPending = 0
                mbSaveUntil = -1
            }
        }
    }

    #if DEBUG
    /// M5 v11: the pause card's SEARCH button (or `defaults write … chomp-search -bool YES` for every game).
    func debugStartSearch() {
        guard !game.isGameOver, !search.active else { return }
        searchPending = true
        showBanner("DEBUG · \(ChompSearch.title)", hold: true)
    }

    /// M5 v12: the pause card's VICTORY button — victory combos now, for the rest of this ball.
    func debugStartVictory() {
        guard !game.isGameOver else { return }
        applyVictory(victory.start(untilBallEnd: true))
    }

    /// M5 v11: the pause card's ALL BEACHES button — as if the fifth beach had just closed (the choice / the force).
    func debugAllBeachesClosed() {
        guard !game.isGameOver, !anyMultiball else { return }
        beachWaveClosed()
    }

    /// M5 v10: the pause card's TAXI button (or `defaults write … chomp-rescue -bool YES` for every game) — start
    /// TOURIST TAXI as soon as a ball is in play and no other multiball runs.
    func debugStartRescue() {
        guard !game.isGameOver, !rescue.active else { return }
        rescuePending = true
        lastChoseSearch = false
        showBanner("DEBUG · \(ChompRescue.title)", hold: true)
    }
    #endif

    /// M7 v3: with the postcard art the unlit lamp is a faint ink tint on its cream insert (the grey box: dim grey).
    static let shotLampOff = ChompTableLayout.postcardArt ? SKColor(red: 0.13, green: 0.20, blue: 0.29, alpha: 0.30)
                                                          : SKColor(white: 0.35, alpha: 0.35)
    static let shotLampBlue = SKColor(red: 0.25, green: 0.55, blue: 1.0, alpha: 1)
    static let shotLampFinal = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1)
    static let shotLampGold = SKColor(red: 1.0, green: 0.84, blue: 0.30, alpha: 1)

    private func lampColor(_ lamp: ChompCameos.Lamp, _ now: TimeInterval) -> SKColor? {
        let slow = Int(now * LessFlashing.blink(4)) % 2 == 0, fast = Int(now * LessFlashing.blink(10)) % 2 == 0
        switch lamp {
        case .off: return nil
        case .white: return slow ? .white : Self.shotLampOff
        case .blue: return Self.shotLampBlue
        case .blueFast: return fast ? Self.shotLampBlue : .white
        case .final: return slow ? Self.shotLampFinal : Self.shotLampBlue
        case .jackpot: return fast ? Self.shotLampGold : .white
        }
    }

    /// Every frame of play: the cameo clock (stopped while the ball waits on the plunger), the fin window, the lamps
    /// and the HUD line.
    private func updateCameos(_ dt: CGFloat, _ now: TimeInterval) {
        if !isBallOnPlunger, !balls.isEmpty {
            applyCameo(cameos.tick(dt: TimeInterval(dt), now: now))
            applyBeaches(beaches.tick(dt: TimeInterval(dt)))        // M5 v3
            applyRescue(rescue.tick(dt: TimeInterval(dt)))          // M5 v10
            applySearch(search.tick(dt: TimeInterval(dt)))          // M5 v11
            applyWizard(wizard.tick(dt: TimeInterval(dt)))          // M5 v13
            if !exclusive { applyKnots(knots.tick(dt: TimeInterval(dt))) }   // M6 v1
            hunts.tick(dt: TimeInterval(dt))                        // M6 v2: the shark regains strength
            knots.twoTries = hunts.twoKnotTries                     // M6 v15: the captured sharks' rewards
            fish.flipperPicks = hunts.flipperPicksFish
            beaches.holdBoosts = hunts.holdsBeachValues
            fish.tick(dt: TimeInterval(dt))                         // M6 v6: timed awards, count-ups
            applyFestival(festival.tick(dt: TimeInterval(dt)))      // M6 v13
            applyFrenzy(exclusive ? frenzy.end() : frenzy.tick(dt: TimeInterval(dt)))   // M6 v7
            applyQuick(exclusive ? quick.miss() : quick.tick(dt: TimeInterval(dt)))     // M6 v9
            if !exclusive { applyBiscuit(biscuit.tick(dt: TimeInterval(dt))) }           // M6 v11
            #if DEBUG
            if debugVictoryEveryBall, !victory.active, !wizard.active, !skillShotLive, let t = launchedAt, now - t > 1.5 {
                applyVictory(victory.start(untilBallEnd: true))     // M5 v12: lab testing, every ball
            }
            #endif
            if choicePending, !anyMultiball, !wizard.active, celebrationEndsGameAt == nil, !skillShotLive, !nudge.tilted, !game.isGameOver,   // v11b
               let t = launchedAt, now - t > 1.5 {
                choicePending = false
                game.multiballChoice = true
                isGamePaused = true
            }
            if rescuePending || searchPending, !anyMultiball, !wizard.active, celebrationEndsGameAt == nil, !skillShotLive, !nudge.tilted,      // v10b: after the plunge settles
               let t = launchedAt, now - t > 1.5 {
                if rescuePending {
                    rescuePending = false
                    rescuePlayed = true                                  // M5 v17: the celebration's bumper perk
                    applyRescue(rescue.start())
                } else {
                    searchPending = false
                    searchPlayed = true                                  // M5 v17: jackpots stay lit
                    applySearch(search.start())
                }
            }
        }
        // M5 v4: the red arrows move (v6: the KMB clocks; v6b: the line waits while the ball sits on the plunger)
        if !balls.isEmpty, !exclusive, !isBallOnPlunger || kevin.multiballActive { applyKevin(kevin.tick(now: now)) }   // v13: + the wizard   // v10b / v11: paused in the taxi / search
        let meltdownFlash = Int(now * LessFlashing.blink(10)) % 2 == 0
        if cameos.jackpotUntil != nil, fin?.isUp == true { cameos.startJackpotWindow(now: now) }
        for (shot, node) in shotLamps {
            // M5 v4: Kevin Multiball's lamps first, then a cameo's, then the Stink Line / flamingo / KMB-lit lamps.
            let cameoLamp = lampColor(cameos.lamp(shot), now)
            let kevinLamp = kevinColor(kevin.lamp(shot), now)
            var c = (kevin.multiballActive ? kevinLamp ?? cameoLamp : cameoLamp ?? kevinLamp) ?? Self.shotLampOff
            if modeMB {                                          // M5 v10 / v11 (v10b: no Kevin lamps)
                c = lampColor(rescue.active ? rescue.lamp(shot) : search.lamp(shot), now) ?? cameoLamp ?? Self.shotLampOff
            }
            if celebration.active {                              // M5 v17: green jackpots, the boat gold for the super
                switch celebration.lamp(shot) {
                case .green: c = Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.celebrationGreen : .white
                case .superJackpot: c = lampColor(.jackpot, now) ?? Self.shotLampOff
                case .off: c = Self.shotLampOff
                }
            }
            if hunts.multiballActive {                           // M6 v2: green awards, SHARK! gold at the boat, the final shot
                switch hunts.lamp(shot) {
                case .green: c = Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.celebrationGreen : .white
                case .shark: c = lampColor(.jackpot, now) ?? Self.shotLampOff
                case .final: c = lampColor(.final, now) ?? Self.shotLampOff
                case .start: c = .white
                case .off: c = Self.shotLampOff
                }
            } else if !exclusive, !anyMultiball, hunts.lamp(shot) == .start, cameos.lamp(shot) == .off,
                      kevin.lamp(shot) == .off {                // lit at the right ramp / the reel (v2b: single-ball only)
                c = Int(now * LessFlashing.blink(3)) % 2 == 0 ? Self.celebrationGreen : Self.shotLampOff
            }
            if !exclusive, shot == .harpoonGate, quick.lit, kevin.lamp(shot) == .off, cameos.lamp(shot) == .off {   // M6 v9
                c = Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.shotLampGold : Self.shotLampOff
            }
            if fish.nightActive {                                // M6 v6: Night Search jackpots, the boat's super
                switch fish.lamp(shot) {
                case .night: c = Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.shotLampBlue : .white
                case .nightSuper: c = lampColor(.jackpot, now) ?? Self.shotLampOff
                default: c = Self.shotLampOff
                }
            } else if fish.lamp(shot) == .cast {                 // Cast 'n' Catch count-ups
                c = Int(now * LessFlashing.blink(5)) % 2 == 0 ? Self.shotLampGold : Self.shotLampBlue
            }
            if !exclusive, !anyMultiball, shot == .rightRamp, shack.lit, cameos.lamp(shot) == .off, kevin.lamp(shot) == .off,
               hunts.lamp(shot) == .off {                                                           // M6 v12 (v12b)
                c = Int(now * LessFlashing.blink(3)) % 2 == 0 ? Self.shotLampGold : .white
            } else if !exclusive, !anyMultiball, shot == .rightRamp, game.beachJunkLit > 0, cameos.lamp(shot) == .off,
               kevin.lamp(shot) == .off, hunts.lamp(shot) == .off {                   // M6 v5: Beach Junk to collect
                c = Int(now * LessFlashing.blink(3)) % 2 == 0 ? Self.shotLampFinal : Self.shotLampOff
            }
            if !exclusive, biscuit.stick == shot, cameos.lamp(shot) == .off, kevin.lamp(shot) == .off {   // M6 v11 (v12b)
                c = Int(now * LessFlashing.blink(5)) % 2 == 0 ? Self.shotLampFinal : .white
            }
            if festival.active {                                  // M6 v13: green → orange → red as a beach nears closing
                switch festival.lamp(shot) {
                case .safe: c = Self.celebrationGreen
                case .warn: c = Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.shotLampFinal : .white
                case .danger: c = Int(now * LessFlashing.blink(10)) % 2 == 0 ? Self.meltdownRed : .white
                case .superJackpot: c = lampColor(.jackpot, now) ?? Self.shotLampOff
                case .off: c = Self.shotLampOff
                }
            } else if shot == .centerRamp, festivalQualified, canStartWizard {   // lit to start
                c = Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.celebrationGreen : .white
            }
            if wizard.active || (wizard.lit && canStartWizard && !festivalQualified) {   // M5 v13 (v14b: the festival goes first) (v13b: lit shows only when it can start)
                if let w = lampColor(wizard.lamp(shot), now) { c = w } else if wizard.active { c = Self.shotLampOff }
            }
            let modeLit = modeMB && (rescue.active ? rescue.lamp(shot) : search.lamp(shot)) != .off
            if victory.active, kevin.lamp(shot) == .off, cameos.lamp(shot) == .off, !modeLit, !fish.nightActive,
               let v = lampColor(victory.lamp(shot, now: now), now) { c = v }   // M5 v12 (v12b: lit-state test)
            if !exclusive, knots.nextTarget == shot.rawValue {                                   // M6 v1: the knot's next shot
                c = Int(now * LessFlashing.blink(6)) % 2 == 0 ? Self.shotLampGold : .white
            }
            if shot == beaches.meltdownShot { c = meltdownFlash ? Self.meltdownRed : .white }     // M5 v3
            if let show = lampShowColor(x: node.position.x, now: now) { c = show }              // M9 v2: jackpot show
            if node.fillColor != c { node.fillColor = c }
        }
        if now >= lampShowUntil, let b = shotLamps[.boat], b.fillColor != Self.shotLampOff { boatLampLitAt = now }   // M8 v1 (not the show)
        kevinToy?.set(up: now - boatLampLitAt < 0.8)
        let flamingoGlow: SKColor? = kevin.stage == .finUp && !exclusive ? (Int(now * LessFlashing.blink(4)) % 2 == 0 ? Self.flamingoPink : .white) : nil
        let finSuper = kevin.lamp(.fin) == .jackpot ? kevinColor(.jackpot, now) : nil   // M5 v6: KMB 3's fin supers
        let taxiSuper = lampColor(rescue.lamp(.fin), now) ?? lampColor(search.lamp(.fin), now)   // M5 v10 / v11
        fin?.setGlow(lampColor(wizard.lamp(.fin), now) ?? taxiSuper ?? lampColor(cameos.lamp(.fin), now) ?? finSuper ?? flamingoGlow)
        if wizard.active {                                      // M5 v13: the Photo Op's lit tower target blinks
            for (i, t) in sharkTargets.enumerated() {
                let c: SKColor = wizard.towerLit == i ? (Int(now * LessFlashing.blink(6)) % 2 == 0 ? .white : Self.bankLitColor)
                    : (sharkDown[i] ? Self.bankDarkColor : Self.bankLitColor)
                if t.fillColor != c { t.fillColor = c }
            }
        }
        updateTouristDots(now)
        if let inlane = rollovers.count > 2 ? rollovers[2] : nil, laneOffAt[ObjectIdentifier(inlane)] == nil {   // M6 v1b
            let want = (knots.lit && !exclusive || smack.laneLit || smack.armed) && Int(now * LessFlashing.blink(4)) % 2 == 0   // v12b: + the smack
            if want != knotInlaneBlink || (want && !inlane.isLit) { inlane.isLit = want; knotInlaneBlink = want }
        }
        if !wizard.active, frenzy.active || frenzyBlinking {                                      // M6 v7
            if frenzy.active {
                let on = Int(now * LessFlashing.blink(6)) % 2 == 0
                for (i, t) in sharkTargets.enumerated() {
                    t.fillColor = frenzy.flashing.contains(i) ? (on ? .white : Self.bankLitColor) : (sharkDown[i] ? Self.bankDarkColor : Self.bankLitColor)
                }
                frenzyBlinking = true
            } else {
                for (i, t) in sharkTargets.enumerated() { t.fillColor = sharkDown[i] ? Self.bankDarkColor : Self.bankLitColor }
                frenzyBlinking = false
            }
        }
        if fish.armed || fishBlinking {                                                           // M6 v6
            if fish.armed, !skillShotLive {                                                       // v7b: not over the skill shot's flash
                let on = Int(now * LessFlashing.blink(6)) % 2 == 0
                for t in bankTargets { t.fillColor = on ? .white : Self.bankLitColor }
                fishBlinking = true
            } else {
                for (i, t) in bankTargets.enumerated() { t.fillColor = bankDown[i] ? Self.bankDarkColor : Self.bankLitColor }
                fishBlinking = false
            }
        }
        if rollovers.count > 1, laneOffAt[ObjectIdentifier(rollovers[1])] == nil {               // M6 v10: the smack's lane
            let lane = rollovers[1]
            let want = (smack.laneLit || smack.armed) && Int(now * LessFlashing.blink(4)) % 2 == 0
            if want != smackInlaneBlink || (want && !lane.isLit) { lane.isLit = want; smackInlaneBlink = want }
        }
        if let lane = miniLane, laneOffAt[ObjectIdentifier(lane)] == nil {                        // M6 v3
            let want = hunts.laneAdvanceLeft > 0 && !exclusive && Int(now * LessFlashing.blink(4)) % 2 == 0
            if want != advanceLaneBlink || (want && !lane.isLit) { lane.isLit = want; advanceLaneBlink = want }
        }
        if flipLockUntil > 0, now >= flipLockUntil { endFlipLock() }        // M5 v5
        game.lockBoost = flipLocked && anyMultiball && hunts.lockedDouble ? 2 : 1   // M6 v15: Thrash
        if !skillShotLive {
            let kmb = flipLocked ? "FLIP-LOCK · \(Int((flipLockUntil - now).rounded(.up)))s · ACTION TO LET GO"
                : kevin.multiballActive ? kevin.statusText() : nil
            // v17: split into steps (one long ?? chain is too slow for the type checker)
            let flip: String? = flipLocked ? kmb : nil
            let wiz: String? = wizard.active ? wizard.statusText() : nil
            let first0: String? = celebration.statusText() ?? wiz                     // v13 / v17
            let festLine: String? = festival.statusText()                                  // M6 v13
            let huntMB: String? = hunts.multiballActive ? hunts.statusText() : fish.nightActive ? fish.statusText() : festLine   // M6 v2 / v6
            let first: String? = flip ?? huntMB ?? first0
            let middle0: String? = beaches.statusText() ?? kmb ?? victory.statusText(now: now)   // v12b
            let knotLine: String? = exclusive ? nil : knots.statusText()                         // M6 v1
            let middleK: String? = knots.nextTarget != nil ? knotLine ?? middle0 : middle0 ?? knotLine   // v1b
            let frenzyLine: String? = frenzy.statusText()                                 // M6 v7
            let quickLine: String? = exclusive ? nil : quick.statusText()                   // M6 v9
            let middleF: String? = frenzyLine ?? middleK
            let middleQ: String? = quick.running ? quickLine ?? middleF : middleF ?? quickLine
            let biscuitLine: String? = exclusive ? nil : biscuit.statusText()            // M6 v11
            let middle: String? = quick.running || knots.nextTarget != nil ? middleQ ?? biscuitLine : biscuitLine ?? middleQ   // v12b
            let modes: String? = rescue.statusText() ?? search.statusText() ?? cameos.statusText(now: now)
            let last0: String? = wizard.statusText() ?? kevin.statusText()
            let huntLine: String? = exclusive || anyMultiball ? nil : hunts.statusText()   // M6 v2
            let junkLine: String? = exclusive || anyMultiball ? nil : junk.statusText(lit: game.beachJunkLit)   // M6 v5
            let last1: String? = junkLine ?? last0
            let fishLine: String? = fish.nightActive ? nil : fish.statusText()              // M6 v6
            let last2a: String? = fishLine ?? last1
            let smackLine: String? = smack.statusText(permanent: smackPermanent)       // M6 v10
            let shackLine: String? = exclusive || anyMultiball ? nil : shack.statusText()   // M6 v12
            let last2c: String? = shackLine ?? last2a
            let last2: String? = smackLine ?? last2c
            let last: String? = huntLine ?? last2                                          // v2b: ahead of Kevin's line
            game.status = first ?? middle ?? modes ?? last
        }
    }

    static let kevinRed = SKColor(red: 1.0, green: 0.15, blue: 0.15, alpha: 1)
    static let kevinYellow = SKColor(red: 1.0, green: 0.9, blue: 0.1, alpha: 1)
    static let flamingoPink = SKColor(red: 1.0, green: 0.45, blue: 0.75, alpha: 1)

    private func kevinColor(_ lamp: ChompKevin.Lamp, _ now: TimeInterval) -> SKColor? {
        let slow = Int(now * LessFlashing.blink(4)) % 2 == 0, fast = Int(now * LessFlashing.blink(10)) % 2 == 0
        switch lamp {
        case .off: return nil
        case .red: return slow ? Self.kevinRed : Self.shotLampOff
        case .yellow: return slow ? Self.kevinYellow : Self.shotLampOff
        case .start: return fast ? Self.shotLampFinal : Self.kevinYellow
        case .jackpot: return fast ? Self.shotLampGold : Self.kevinRed
        }
    }

    private func applyKevin(_ effects: [ChompKevin.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                if points > 0 { game.add(points) }
                if let banner { showBanner(banner, hold: true) }
                // M5 v13b: a failed wizard relights when the stink line fills again (the event, not a stage).
                if let banner, banner.hasPrefix("STINK LINE FULL"), wizard.failed { applyWizard(wizard.relight()) }
                // M5 v12: a Kevin Multiball completed → victory combos for the rest of it.
                if let banner, banner.contains(" COMPLETE"), kevin.multiballActive {
                    applyVictory(victory.start(untilBallEnd: false))
                }
            case .startMultiball(let n):
                mbLaunchesPending += max(0, n - balls.count)
                mbNextLaunchAt = gameTime + 0.5
                mbSaveUntil = gameTime + ChompKevin.multiballSaveSeconds
                sfx(.multiball)
                bigHaptic.impactOccurred()
            case .addBall:                                       // M5 v5: the Stink Line refilled
                if balls.count + mbLaunchesPending < ChompKevin.maxBalls {
                    mbLaunchesPending += 1
                    mbNextLaunchAt = max(mbNextLaunchAt, gameTime + 0.5)
                    sfx(.addBall)
                }
            case .multiballOver:
                mbLaunchesPending = 0
                mbSaveUntil = -1
            }
        }
    }

    /// M5 v4: a multiball ball (or a saved one) served and launched by itself, off the pin and down to the flippers.
    private func launchExtraBall() {
        let r = ChompTableLayout.ballRadius
        let ball = ChompBall(at: CGPoint(x: ChompTableLayout.laneCenterX, y: ChompTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = CGVector(dx: 0, dy: ChompKevin.launchSpeed)
        sfx(.launch)
    }

    /// A switch, for the cameos (from labEvent).
    private func cameoEvent(_ name: String) {
        if celebrationEndsGameAt != nil { return }                 // v17b: the game is ending — nothing else scores
        if let s = ChompShot(rawValue: name), ChompShot.beach.contains(s) || s == .boat, !nudge.tilted,
           hunts.unlimitedFlipLock, flipLockUsed, !flipLocked {   // M6 v15 (v16c: the beach shots and the boat)
            tigerShots += 1
            if tigerShots >= 5 { tigerShots = 0; flipLockUsed = false; showBanner("FLIP-LOCK RELIT (TIGER)") }
        }
        if let shot = ChompShot(rawValue: name), shot != .fishPhone, shot != .harpoonGate, !nudge.tilted {   // v12b: not the bank / lane
            var mult = cameos.shotMult[shot] ?? 1                              // M6 v14: completed challenges at this shot
            if let m = smack.useOnShot(permanent: smackPermanent) {           // M6 v10
                mult *= m
                showBanner("FLIP-FLOP SMACK \(m)X · \(shot.label)")
            }
            if mult > 1 {
                game.add(Self.smackBase(shot) * (mult - 1))    // v12b: the shot's own points (v14b: before the multiplier is set,
                game.shotMultiplier = mult                     // or the extra was multiplied twice: 2X paid 3X)
            }
        }
        defer { game.shotMultiplier = 1 }
        applyKevin(kevin.switchHit())                                                       // M5 v6: The Chase counts switches
        if !exclusive, !nudge.tilted { applyKnots(knots.event(name)) }                      // M6 v1: SALT / the knot's shots
        frenzy.switchHit(name)                                                              // M6 v7
        if !exclusive, !nudge.tilted, let shot = ChompShot(rawValue: name) {                // M6 v11: Biscuit's stick
            applyBiscuit(biscuit.shot(shot, tubeLit: kickbackLit, knotLit: knots.lit || knots.running))
        }
        if !exclusive, !anyMultiball, !nudge.tilted {                                       // M6 v20: character combos
            applyCombos(combos.shot(name, now: gameTime))
            #if DEBUG
            if rulesLab != nil, ChompCombos.all.contains(where: { $0.steps.contains(name) }) {
                rulesLog(String(format: "COMBOS %@ t%.1f [%@]", name, gameTime, combos.debugProgress))
            }
            #endif
        }
        if !exclusive, !nudge.tilted {                                                      // M6 v9: quickshots
            switch name {
            case "miniLane": applyQuick(quick.miniLane(harpoonTaken: kevin.lamp(.harpoonGate) != .off))
            case "harpoonGate":
                if kevin.lamp(.harpoonGate) == .off { applyQuick(quick.harpoonLane()) }   // v12b: not over Kevin's barrel
                applySmack(smack.harpoonLane())                                           // M6 v10: relights at 4x+
            case "fin": applyQuick(quick.fin(tourists: beaches.savedTotal))
            default: break
            }
        }
        if festival.active {                                                                // M6 v13: the festival plays alone
            if !nudge.tilted { applyFestival(festival.event(name)) }
            return
        }
        if fish.nightActive {                                                               // M6 v6: Night Search plays alone
            if !nudge.tilted {
                applyFish(fish.event(name, singleBall: false))          // v7b: the timed awards still pay
                applyFish(fish.nightEvent(name))
            }
            return
        }
        if !nudge.tilted { applyFish(fish.event(name, singleBall: !anyMultiball && !exclusive)) }   // M6 v6
        if hunts.multiballActive {                                                          // M6 v2: the bounty multiball plays alone
            if !nudge.tilted {                                                              // v2b: a tilted ball captures nothing
                let tourists = beaches.lit.values.reduce(0, +)
                applyHunts(hunts.multiballEvent(name, litTourists: tourists, ballsInPlay: balls.count))   // M6 v4
            }
            return
        }
        if name == "waveRamp", !anyMultiball, !exclusive, !nudge.tilted { applyShack(shack.waveRamp()) }   // M6 v12
        let junkLitBefore = game.beachJunkLit                   // M6 v22: a shack junk award isn't collected by its own shot
        if name == "rightRamp", shack.lit, !anyMultiball, !exclusive, !nudge.tilted,
           kevin.lamp(.rightRamp) == .off, cameos.lamp(.rightRamp) == .off {               // M6 v12: Salty's Shack
            let lightsHunt = hunts.canLight
            applyShack(shack.rightRamp(huntCanLight: lightsHunt, free: shackFree))
            if lightsHunt { return }                                                        // that award takes the shot (no card on it)
        }
        if name == "rightRamp", !anyMultiball, !exclusive, !nudge.tilted,
           kevin.lamp(.rightRamp) == .off, cameos.lamp(.rightRamp) == .off {               // M6 v5: Beach Junk (v5b: not over Kevin / a cameo)
            let jfx = junk.rightRamp(lit: min(game.beachJunkLit, junkLitBefore), knots: knots.knots)
            applyJunk(jfx)
            if jfx.contains(where: { if case .sellOffer = $0 { return true }; return false }) { return }   // the card takes the shot
        }
        if !anyMultiball, !exclusive, !nudge.tilted {                                       // M6 v2: light / tasks / reel in
            let hfx = hunts.event(name)
            applyHunts(hfx)
            // v2b: the shot that opens the card or starts the bounty multiball is the hunt's alone
            let takesShot = hfx.contains { e in
                switch e { case .choose, .startMultiball: return true; default: return false }
            }
            if takesShot { return }
        }
        if name == "sharkTower" { cameos.sharkTowerHit(); return }
        if name == "bumper", celebration.active { applyCelebration(celebration.bumperHit()) }   // M5 v17: Rescue's perk
        if name == "chumBucket" {                                                           // M5 v4
            if wizard.active || celebration.active { return }                                                     // v13: the wizard plays alone
            if rescue.active { applyRescue(rescue.bucketHit()) }                                 // v10
            else if search.active { applySearch(search.bucketHit()) }                         // v11: lights the fin
            else {
                let fx = kevin.bucketHit(now: gameTime)
                applyKevin(fx)
                if !fx.isEmpty, !kevin.multiballActive, junk.useTracker() { applyKevin(kevin.bucketHit(now: gameTime)) }   // M6 v5
            }
            return
        }
        guard let shot = ChompShot(rawValue: name) else { return }
        // M5 v13: SAY CHEESE, KEVIN! — while it runs its shots are its own; lit, the center ramp starts it.
        if celebration.active { applyCelebration(celebration.shot(shot)); return }        // M5 v17
        if wizard.active { applyWizard(wizard.shot(shot, canStart: false)); return }
        if festivalQualified, shot == .centerRamp, canStartWizard {                         // M6 v13: the mini-wizard first
            applyFestival(festival.start())
            return
        }
        if wizard.lit, shot == .centerRamp, canStartWizard {
            // M5 v16: as on the real table, the player chooses — start it now or keep chumming. Robots (and the
            // Rules Lab, unless told otherwise) start it.
            var ask = !game.isRobot && !shotLabRunning   // M6 v18: the Shot Lab never waits on a card
            #if DEBUG
            if rulesLab != nil {
                ask = false
                if rulesKeepChumming { rulesKeepChumming = false; applyWizard(wizard.keepChumming()); return }
            }
            #endif
            if ask {
                game.wizardChoice = true
                isGamePaused = true
                return
            }
            applyWizard(wizard.shot(shot, canStart: true))
            if wizard.active { return }
        }
        let fx = cameos.shot(shot, now: gameTime)
        // M5 v3: a closed beach's boost (20 % of its Mayor Meltdown) on each later lit shot there.
        if let b = beaches.boost[shot], b > 0,
           fx.contains(where: { if case .score(let p, _) = $0 { return p > 0 }; return false }) { game.add(b) }
        applyCameo(fx)
        if !anyMultiball { applyBeaches(beaches.shot(shot)) }   // tourists wait out a multiball
        // M5 v4 (v6d: a fin hit pays the cameo and Kevin both); v10: during TOURIST TAXI the shots are its own
        applyVictory(victory.shot(shot, now: gameTime, boost: beaches.lastBoosts[shot] ?? 0))   // M5 v12 (v12b: first)
        if rescue.active { applyRescue(rescue.shot(shot)) }
        else if search.active { applySearch(search.shot(shot, ballsInPlay: balls.count)) }   // M5 v11
        else { applyKevin(kevin.shot(shot, now: gameTime)) }
    }

    private func applyCameo(_ effects: [ChompCameos.Effect]) {
        for e in effects {
            switch e {
            case .score(let points, let banner):
                game.add(points)
                if let banner { showBanner(banner, hold: true) }
            case .banner(let text):
                showBanner(text, hold: true)
            case .beachJunk:
                game.beachJunkLit += 1
            case .started:
                sfx(.modeStart)
                bigHaptic.impactOccurred()
            case .ended:
                break                                     // M6 v10: cameos.macheteBonus counts in smackPermanent (was overwriting game.smackBonus here)
            case .raiseFin, .dropFin:
                break                                     // updateFin follows cameos.finWanted
            }
        }
    }

    /// M3 v9: the fishing reel — the keyhole's blue blocks and the disc over its round end.
    private func addReel() {
        addWall(points: ChompTableLayout.reelLeftBlock)
        addWall(points: ChompTableLayout.reelRightBlock)
        let r = ChompReel(centre: ChompTableLayout.reelCentre, radius: ChompTableLayout.reelDiscRadius)
        addChild(r)
        reel = r
    }

    /// M3 v17: the shark tower standups (switches 45 / 47 / 48, "Tgt 1–3"): one in front of the loop / wave ramp post,
    /// two either side of the reel's keyhole mouth, each on a closed backing that slopes off (no ledge to rest on).
    private func addSharkTower() {
        for back in ChompTableLayout.sharkBacks { addWall(points: back) }
        let size = ChompTableLayout.sharkTargetSize
        for (i, c) in ChompTableLayout.sharkTargetCentres.enumerated() {
            let node = SKShapeNode(rectOf: size, cornerRadius: 2)
            node.position = c
            node.zRotation = ChompTableLayout.sharkTargetAngles[i]   // M3 v24: Tgt1 faces the right flipper
            node.strokeColor = SKColor(white: 1, alpha: 0.6)
            node.lineWidth = 1
            node.zPosition = 1
            let body = SKPhysicsBody(rectangleOf: size)
            body.isDynamic = false
            body.restitution = 0.2
            body.friction = 0.2
            body.categoryBitMask = ChompPhysicsCategory.target
            body.collisionBitMask = ChompPhysicsCategory.ball
            body.contactTestBitMask = ChompPhysicsCategory.ball
            node.physicsBody = body
            addChild(node)
            sharkTargets.append(node)
        }
        resetSharkTower()
    }

    /// Lit = still to hit, dark = hit (placeholder until the rules: all three → SHARK TOWER, then they relight).
    private func resetSharkTower() {
        sharkDown = [false, false, false]
        for t in sharkTargets { t.fillColor = Self.bankLitColor }
    }

    /// M3 v16: the chum bucket — on the Pro, a bucket hung over the rounded nose of the plastic between the ramps on a
    /// leaf switch (manual 5.27 / 5.28, switch 46 "Chum Bucket Tgt"). Ours: a round target over the block's nose, 1 pt
    /// proud of it so the ball meets the target first; it swings when hit.
    private func addChumBucket() {
        let r = ChompTableLayout.chumBucketRadius
        let node = SKNode()
        node.position = ChompTableLayout.chumBucketCentre
        node.zPosition = 2
        let bucket = SKShapeNode(circleOfRadius: r)
        bucket.fillColor = ChompTableLayout.postcardArt ? SKColor(red: 0.96, green: 0.73, blue: 0.23, alpha: 1)   // M7 v5: sunshine pail
                                                        : SKColor(red: 0.62, green: 0.64, blue: 0.68, alpha: 1)         // galvanised pail
        bucket.strokeColor = SKColor(red: 0.05, green: 0.04, blue: 0.09, alpha: 0.8)
        bucket.lineWidth = 1.5
        node.addChild(bucket)
        let inside = SKShapeNode(circleOfRadius: r - 4)
        inside.fillColor = SKColor(red: 0.55, green: 0.12, blue: 0.10, alpha: 1)          // chum
        inside.strokeColor = SKColor(white: 0.9, alpha: 0.7)
        inside.lineWidth = 1
        node.addChild(inside)
        let handle = CGMutablePath()
        handle.addArc(center: .zero, radius: r + 2, startAngle: .pi * 0.15, endAngle: .pi * 0.85, clockwise: false)
        let h = SKShapeNode(path: handle)
        h.strokeColor = SKColor(white: 0.85, alpha: 0.9)
        h.lineWidth = 1.5
        node.addChild(h)
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = 0.3
        body.friction = 0.2
        body.categoryBitMask = ChompPhysicsCategory.target
        body.collisionBitMask = ChompPhysicsCategory.ball
        body.contactTestBitMask = ChompPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        chumBucket = node
    }

    /// M3 v15: the fin — its slot in the floor and the blade that roams along it.
    private func addFin() {
        let f = ChompFin(slot: ChompTableLayout.finSlot, minS: ChompTableLayout.finMinS, maxS: ChompTableLayout.finMaxS,
                         length: ChompTableLayout.finLength, thickness: ChompTableLayout.finThickness)
        addChild(f.slotNode())
        addChild(f)
        fin = f
    }

    /// M3 v15: a hit drops the fin (placeholder: up again after finRelightTime, if no ball is over it); while up it roams.
    private func updateFin(_ dt: CGFloat, _ now: TimeInterval) {
        guard let f = fin else { return }
        if finHitPending {
            finHitPending = false
            if f.isUp {
                f.drop(at: now)
                showBanner("FIN")
                labEvent("fin")
                if junk.armCrate() { showBanner("DOG CRATE · BALL SAVE ARMED", hold: true) }   // M6 v5
                game.add(ChompPoints.fin)
                hitHaptic.impactOccurred(intensity: 0.8)
                sfx(.finHit)
            }
        }
        let floorBalls = balls.filter { $0.isOnFloor }.map { $0.position }
        // M5 v6d (Aaron: "Let's do that"): the fin comes up when anything wants it up — a cameo, a waiting flamingo or
        // KMB 3's supers; it's held down only when a cameo wants it down and nothing wants it up.
        let quickUp = quick.running && !exclusive                        // M6 v9: the quickshot's fin
        let wantUp = cameos.finWanted == true || (kevin.finWanted == true && !exclusive) || rescue.finWanted == true
            || search.finWanted == true || wizard.finWanted == true || quickUp       // v10 / v10b / v11 / v13
        let combined: Bool? = wantUp ? true : cameos.finWanted ?? search.finWanted ?? wizard.finWanted   // v13b   // v11: search holds it down till lit
        if let want = combined {   // M5 v2: a cameo raises / holds the fin down (v4: or a flamingo)
            if want, !f.isUp { f.raise(clearOf: floorBalls, ballRadius: ChompTableLayout.ballRadius) }
            if !want, f.isUp { f.drop(at: now) }
        } else if !f.isUp, now - f.droppedAt >= ChompTableLayout.finRelightTime {
            f.raise(clearOf: floorBalls, ballRadius: ChompTableLayout.ballRadius)
        }
        f.update(dt: dt, speed: ChompTableLayout.finRoamSpeed)
    }

    /// M3 v9: a floor ball crossing into the keyhole's round end kicks the reel (stronger shots, more turns).
    private func reelSwitch(_ ball: ChompBall, from p0: CGPoint, to p: CGPoint) {
        guard ball.isOnFloor, let body = ball.physicsBody,
              ChompTableLayout.reelSwitch.crossing(from: p0, to: p) == .forward else { return }
        let v = body.velocity
        reel?.kick(ballSpeed: hypot(v.dx, v.dy))
        labEvent("reel")
    }

    /// M3 v9: turns the reel; each whole turn scores.
    private func updateReel(_ dt: CGFloat, _ now: TimeInterval) {
        guard let r = reel, r.isSpinning else { return }
        let turns = r.update(dt: dt)
        guard turns > 0 else { return }
        game.add((celebration.superActive ? ChompCelebration.reelSpin : ChompPoints.reelTurn) * turns)   // v17: 250K a spin
        frenzy.spins(turns)                                                                // M6 v7: 15K a spin
        if hunts.multiballActive { hunts.multiballReelTurns(turns) }                       // M6 v2: raises the green award
        else if !anyMultiball, !exclusive, !nudge.tilted { applyHunts(hunts.reelTurns(turns)) }
        if now - lastSpinSound >= 0.05 {
            lastSpinSound = now
            sfx(.spinner)
        }
        if !r.isSpinning { showBanner("FISHING REEL \(r.spinsThisRun)") }
    }

    /// M3 v4: the captive ball reached the boat target (placeholder scoring until the rules, M4).
    private func updateBoat(_ now: TimeInterval) {
        guard let b = boat, b.reachedTop(at: now, length: ChompTableLayout.boatChannelLength) else { return }
        showBanner("BOAT")
        labEvent("boat")
        kevinToy?.bash()                                       // M8 v1
        sfx(.boat)                                             // M9 v1: a bonk on the hull
        game.add(ChompPoints.boat)
        hitHaptic.impactOccurred()
    }

    /// The ramps' switches, from the ball's move this frame (Table 06's updateRampLayer): the entry puts a floor ball on
    /// the ramp (backward = it fell back out), the made switch just past the top scores it, the exit at the end of the
    /// wire puts it back on the floor. A ramp ball found far from its channel drops to the floor (the safety net).
    private func updateRampLayer(_ ball: ChompBall, from p0: CGPoint, to p: CGPoint) {
        if ball.isOnFloor {
            if let ramp = ramps.first(where: { $0.entrySwitch.crossing(from: p0, to: p) == .forward
                                               && $0.distanceToCenterline(p) < $0.maxHalfWidth }) {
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
        if !ball.isOnFloor, ramp.distanceToCenterline(p) > ramp.maxHalfWidth + ChompTableLayout.ballRadius + 12 {
            ball.setLayer(.floor)
        }
    }

    /// M2 v5: the wave ramp is made (placeholder scoring until the rules, M4).
    private func rampMade(_ ball: ChompBall, _ ramp: ChompRamp) {
        let event: String, points: Int, banner: String
        if ramp === centerRamp {                            // M3 v1
            (event, points, banner) = ("centerRamp", ChompPoints.centerRamp, "CENTER RAMP")
        } else if ramp === rightRamp {                      // M3 v10
            (event, points, banner) = ("rightRamp", ChompPoints.rightRamp, "RIGHT RAMP")
        } else {
            (event, points, banner) = ("waveRamp", ChompPoints.waveRamp, "WAVE RAMP")
        }
        showBanner(banner)
        labEvent(event)
        game.add(points)
        hitHaptic.impactOccurred()
        sfx(.ramp)
    }

    /// Turns the spinner; each half-turn scores, with one tick sound per 50 ms.
    private func updateSpinner(_ dt: CGFloat, _ now: TimeInterval) {
        guard let s = spinner, s.isSpinning else { return }
        let spins = s.update(dt: dt)
        guard spins > 0 else { return }
        game.add(ChompPoints.spin * spins)
        if now - lastSpinSound >= 0.05 {
            lastSpinSound = now
            sfx(.spinner)
        }
    }

    /// The buoy standup above the pier pocket (category target): two quick hits light the inner tube.
    private func addBuoy() {
        let size = ChompTableLayout.buoySize
        let node = SKShapeNode(rectOf: size, cornerRadius: 2)
        node.position = ChompTableLayout.buoyCenter
        node.zRotation = (ChompTableLayout.buoyFacingDegrees - 90) * .pi / 180   // the long side faces the normal
        node.fillColor = SKColor(red: 1.0, green: 0.84, blue: 0.36, alpha: 1)
        node.strokeColor = SKColor(white: 1, alpha: 0.6)
        node.lineWidth = 1
        node.zPosition = 1
        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.restitution = 0.2
        body.friction = 0.2
        body.categoryBitMask = ChompPhysicsCategory.target
        body.collisionBitMask = ChompPhysicsCategory.ball
        body.contactTestBitMask = ChompPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        buoy = node
    }

    private func addPlunger() {
        let size = ChompTableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = ChompTableLayout.plungerRestPosition

        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = ChompPhysicsCategory.wall
        body.collisionBitMask = ChompPhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
        plunger = node
    }

    /// The launch gate across the top of the shooter lane: solid per ball, only for a ball above it moving down
    /// (a plunge going up swings the flap and passes; a ball coming back rolls off it into play).
    private func addLaunchGate() {
        let low = ChompTableLayout.gateLow, high = ChompTableLayout.gateHigh
        let node = SKNode()
        let gatePath = CGMutablePath()                          // M3 v14b: the gate is an arc (ChompTableLayout.gateArc)
        gatePath.addLines(between: ChompTableLayout.gateArc)
        let body = SKPhysicsBody(edgeChainFrom: gatePath)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = ChompPhysicsCategory.launchGate
        body.collisionBitMask = ChompPhysicsCategory.ball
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
        // M3 v14: the gate sits at the top of the reel lane: solid for a ball whose centre is on the reel-lane side of it
        // (the turn centre's side), so the plunge passes inward and nothing goes back out into the plunger lane.
        for ball in balls {
            ball.setLaunchGateSolid(isOnReelLaneSideOfGate(ball.position))
        }
    }

    /// M3 v14: which side of the gate's line a point is on (true = the reel lane's side, where the turn centre is).
    private func isOnReelLaneSideOfGate(_ p: CGPoint) -> Bool {
        let c = ChompTableLayout.turnCentre                     // M3 v14b: the gate lies on r 80, so inside = past it
        return hypot(p.x - c.x, p.y - c.y) < ChompTableLayout.turnInnerR
    }

    private func swingLaunchGate() {
        guard let flap = launchGateFlap else { return }
        sfx(.gate)
        let closed = launchGateClosedAngle
        flap.removeAction(forKey: "swing")
        let open = SKAction.rotate(toAngle: closed - 1.4, duration: 0.07, shortestUnitArc: true)
        let back = SKAction.rotate(toAngle: closed, duration: 0.55, shortestUnitArc: true)
        back.timingMode = .easeIn
        flap.run(.sequence([open, back]), withKey: "swing")
    }

    // MARK: - Lanes

    /// A lane switch rolled over (M1: plain switches; the rules milestone gives them their jobs). The mini-lane arms the
    /// up-posts as a test; an inlane with the up-posts armed raises its post to hold that ball.
    private func rollOver(_ lane: ChompRollover, at now: TimeInterval) {
        lane.isLit = true
        labEvent(lane === miniLane ? "miniLane" : "lane")
        laneOffAt[ObjectIdentifier(lane)] = now + 0.25        // a short blink; updateUpPosts puts it out
        if lane === miniLane {
            game.add(ChompPoints.miniLane)
            sfx(.lane)
            if !upPostsArmed {
                upPostsArmed = true
                if game.banner == nil { showBanner("UP-POSTS ARMED · TEST") }   // M5 v1: not over a skill shot's
            }
            return
        }
        if let i = quickshotLanes.firstIndex(where: { $0 === lane }) {
            game.add(ChompPoints.quickshotLane)
            sfx(.lane)
            if i == 2 { showBanner("HARPOON LANE") }          // the bottom one: the lane was made
            return
        }
        game.add(ChompPoints.lane)
        sfx(.lane)
        if rollovers.count > 2, lane === rollovers[2], !exclusive, !nudge.tilted { applyKnots(knots.rightInlane()) }   // M6 v1
        if rollovers.count > 2, lane === rollovers[1] || lane === rollovers[2], !nudge.tilted {   // M6 v10 (v11: either inlane)
            applySmack(smack.leftInlane(permanent: smackPermanent))
        }
        // Inlanes are rollovers 1 (left) and 2 (right).
        if let i = rollovers.firstIndex(where: { $0 === lane }), i == 1 || i == 2, upPostsArmed {
            let side = i == 1 ? 0 : 1
            if !upPostUp[side] {
                upPostsArmed = false
                upPostRaisePending[side] = true
                showBanner("UP-POST HOLD · TEST")
            }
        }
    }

    /// Raises a pending up-post once no ball overlaps it, and drops a raised one when its hold runs out.
    private func updateUpPosts(_ now: TimeInterval) {
        for lane in rollovers + quickshotLanes + [miniLane].compactMap({ $0 }) {
            if let due = laneOffAt[ObjectIdentifier(lane)], now >= due {
                lane.isLit = false
                laneOffAt[ObjectIdentifier(lane)] = nil
            }
        }
        for i in upPosts.indices {
            if upPostRaisePending[i] {
                let p = upPosts[i].position
                let clear = ChompTableLayout.upPostRadius + ChompTableLayout.ballRadius + 1
                if !balls.contains(where: { hypot($0.position.x - p.x, $0.position.y - p.y) < clear }) {
                    upPostRaisePending[i] = false
                    setUpPost(i, up: true)
                    upPostDropAt[i] = now + ChompTableLayout.upPostHoldSeconds
                }
            }
            if let due = upPostDropAt[i], now >= due { setUpPost(i, up: false) }
        }
    }

    /// The one-way gates (category diverter; M2 v16: now only the quickshot gate): solid for each ball only while it moves right.
    /// M5 v4e (Play Lab 03-10-05Z: a ball left the table at (−33, 923); wall probe: a 3,500 pt/s shot off Tgt1 into
    /// the harpoon lane went through the outer wall at x 20, and 2,500 pt/s ones sank 13 pt into it): a ball moves
    /// ~29 pt a 120 Hz step at top speed, almost a whole ball, and SpriteKit's edge chain can let its centre through.
    /// If a floor ball's centre crossed the outer wall this step, it goes back to the playfield side, one radius off
    /// the wall, with its velocity into the wall bounced (wall restitution).
    /// M5 v5d (Play Lab 13-58-20Z: a ~3,000 pt/s left-flipper shot straight up at x 321 went through the boat's
    /// channel and stuck inside the housing at (321, 1058)): the same guard for the boat — its housing, the captive
    /// ball's channel (sides and end cap) and the v4d funnel.
    private lazy var outerWallSegments: [(CGPoint, CGPoint, Int)] = {      // v10c: + the shark target's index (−1: a wall)
        let m = ChompTableLayout.boatMouth, hw = ChompTableLayout.boatHalfWidth, l = ChompTableLayout.boatChannelLength
        let channel = [CGPoint(x: m.x - hw, y: m.y), CGPoint(x: m.x - hw, y: m.y + l),
                       CGPoint(x: m.x + hw, y: m.y + l), CGPoint(x: m.x + hw, y: m.y)]
        // M5 v10c (Play Lab 12-36-16Z: a ball stopped at (500, 933) inside Tgt3; drop probe: a 3,000 pt/s shot from
        // (297, 362) at 71.5° put its centre on Tgt3's centre for a step): the shark tower targets (each rect, turned)
        // and their backings too.
        let targets: [[CGPoint]] = ChompTableLayout.sharkTargetCentres.indices.map { i in
            let c = ChompTableLayout.sharkTargetCentres[i], a = ChompTableLayout.sharkTargetAngles[i]
            let w = ChompTableLayout.sharkTargetSize.width / 2, h = ChompTableLayout.sharkTargetSize.height / 2
            let corners = [CGPoint(x: -w, y: -h), CGPoint(x: w, y: -h), CGPoint(x: w, y: h), CGPoint(x: -w, y: h), CGPoint(x: -w, y: -h)]
            return corners.map { CGPoint(x: c.x + $0.x * cos(a) - $0.y * sin(a), y: c.y + $0.x * sin(a) + $0.y * cos(a)) }
        }
        let chains = [ChompTableLayout.outerWall, ChompTableLayout.boatHousing, channel,
                      ChompTableLayout.boatFunnelLeft, ChompTableLayout.boatFunnelRight]
            + ChompTableLayout.sharkBacks
        return chains.flatMap { w in zip(w, w.dropFirst()).map { ($0, $1, -1) } }
            + targets.enumerated().flatMap { i, w in zip(w, w.dropFirst()).map { ($0, $1, i) } }
    }()

    private func keepInsideOuterWall(_ ball: ChompBall, _ body: SKPhysicsBody) {
        let p0 = ball.previousPosition, p = ball.position
        guard p0 != p else { return }
        let d = CGVector(dx: p.x - p0.x, dy: p.y - p0.y)
        guard hypot(d.dx, d.dy) < 80 else { return }              // a ball placed by a lab, not a physics step
        for (a, b, owner) in outerWallSegments {
            let e = CGVector(dx: b.x - a.x, dy: b.y - a.y)
            let den = d.dx * e.dy - d.dy * e.dx
            guard abs(den) > 1e-6 else { continue }
            let w = CGVector(dx: a.x - p0.x, dy: a.y - p0.y)
            let t = (w.dx * e.dy - w.dy * e.dx) / den          // along the ball's step
            let u = (w.dx * d.dy - w.dy * d.dx) / den          // along the wall segment
            guard t >= 0, t <= 1, u >= 0, u <= 1 else { continue }
            let len = max(hypot(e.dx, e.dy), 1e-6)
            var n = CGVector(dx: -e.dy / len, dy: e.dx / len)
            if (p0.x - a.x) * n.dx + (p0.y - a.y) * n.dy < 0 { n = CGVector(dx: -n.dx, dy: -n.dy) }   // toward where it came from
            let hit = CGPoint(x: p0.x + d.dx * t, y: p0.y + d.dy * t)
            let r = ChompTableLayout.ballRadius
            ball.position = CGPoint(x: hit.x + n.dx * (r + 0.5), y: hit.y + n.dy * (r + 0.5))
            let v = body.velocity
            let vn = v.dx * n.dx + v.dy * n.dy
            if vn < 0 {
                let k = (1 + ChompTableLayout.wallRestitution) * vn
                body.velocity = CGVector(dx: v.dx - n.dx * k, dy: v.dy - n.dy * k)
            }
            if owner >= 0 { sharkTargetHit(owner) }                  // v10c: the hit still counts
            return
        }
    }

    /// M3 v17: a shark tower standup hit (M5 v10c: also from keepInsideOuterWall, when a fast ball that would have
    /// sunk into it is put back in front of it before SpriteKit reports the contact).
    private func sharkTargetHit(_ i: Int) {
        guard gameTime - sharkLabAt[i] > 0.05 else { return }          // v10c: the guard and the contact, same hit
        sharkLabAt[i] = gameTime
        applyWizard(wizard.towerHit(i))                          // M5 v13: the Photo Op
        labEvent("sharkTower")
        if gameTime - sharkHitAt[i] > 0.3 {                // M5 v3: a tourist at a beach beside it
            sharkHitAt[i] = gameTime
            if !anyMultiball, !wizard.active, !festival.active {                    // v14b: not in the festival
                applyBeaches(beaches.towerHit(i, modeRunning: cameos.isRunning))
                if junk.useBinoculars() { applyBeaches(beaches.towerHit(i, modeRunning: cameos.isRunning)) }   // M6 v5
            }
            if !nudge.tilted { applyFrenzy(frenzy.targetHit(i)) }                     // M6 v7: a flashing target
        }
        if !sharkDown[i] {
            sharkDown[i] = true
            sharkTargets[i].fillColor = Self.bankDarkColor
            game.add(ChompPoints.sharkTarget)
            sfx(.standup)
            if !sharkDown.contains(false) {
                game.add(ChompPoints.sharkTowerComplete)
                showBanner("SHARK TOWER")
                applySearch(search.towerComplete())    // M5 v11: lights the fin in MISSING SUNSCREEN
                if !anyMultiball, !exclusive, !nudge.tilted { applyFrenzy(frenzy.towerSetComplete()) }   // M6 v7
                sharkRelightPending = true             // relit in update(), not in the contact callback
            }
        }
    }
    private var sharkLabAt: [TimeInterval] = [-1, -1, -1]

    private func updateSaveGate() {
        for ball in balls {
            ball.setSaveGateSolid((ball.physicsBody?.velocity.dx ?? 0) > 0)
        }
    }

    // MARK: - Saves

    /// Whether a ball that drains now is saved: once per player ball, while it waits on the plunger and for the first
    /// 10 s after launch.
    private var ballSaveNow: Bool {
        if gameTime < wizardSaveUntil { return true }              // M5 v13: the wizard's start
        if gameTime < snorkelSaveUntil { return true }             // M6 v5b: the Snorkel
        guard !ballSaveUsed else { return false }
        if let t = launchedAt { return gameTime - t <= ChompTableLayout.ballSaveSeconds + ballSaveBonus }
        return true
    }

    /// The inner tube (the real table's Life Ring): while lit AND armed by the action button, it fires a ball draining
    /// down the left outlane straight back up it. M5 v7 (Jaws 1.01): lit by the buoy ("light life ring") target — one hit
    /// sets it flashing, a second while it flashes lights it (no longer lit at the start of each ball); the ACTION
    /// window shortens with each save in a game; the game's first save has a grace (a ball already deep in the outlane
    /// is still saved), later ones only catch a ball at the trigger.
    private var innerTubeArmSeconds: TimeInterval {
        max(ChompTableLayout.innerTubeArmMin, ChompTableLayout.innerTubeArmSeconds - ChompTableLayout.innerTubeArmStep * Double(innerTubeSaves))
    }

    private func updateKickback() {
        let armed = gameTime <= innerTubeArmedUntil
        let qualifying = !kickbackLit && gameTime - buoyLastHit <= ChompTableLayout.buoyDoubleHitWindow
        kickbackLamp?.fillColor = !kickbackLit ? (qualifying && Int(gameTime * LessFlashing.blink(4)) % 2 == 0 ? Self.lampOnColor : Self.lampOffColor)
            : armed ? (Int(gameTime * LessFlashing.blink(16)) % 2 == 0 ? .white : Self.lampOnColor) : Self.lampOnColor
        guard kickbackLit, armed, !nudge.tilted else { return }
        let lowest = innerTubeSaves == 0 ? 0 : ChompTableLayout.kickbackTriggerY - ChompTableLayout.innerTubeLateDepth
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            let p = ball.position
            if p.x < ChompTableLayout.kickbackMaxX, p.y < ChompTableLayout.kickbackTriggerY, p.y > lowest, body.velocity.dy < 0 {
                innerTubeSaves += 1
                body.velocity = CGVector(dx: 0, dy: ChompTableLayout.kickbackSpeed)
                setKickbackLit(false)
                innerTubeArmedUntil = -1
                buoyLastHit = -10                            // relighting takes two fresh buoy hits
                game.add(ChompPoints.innerTube)
                bigHaptic.impactOccurred()
                Effects.burst(in: self, at: p, color: Self.wallColor, count: 18, speed: 240, lifetime: 0.4)
                cameraRig.shake(strength: 3, duration: 0.25)
                sfx(.kickback)
                showBanner("INNER TUBE SAVE")
                return
            }
        }
    }

    /// The action button (the view's ACTION button): arms the inner tube for a moment, once per cooldown. A press
    /// with the inner tube unlit does nothing yet (flip-lock and the wheel use it in later milestones).
    func actionPressed() {
        guard isBuilt, !isAttractMode, !isGamePaused, !game.isGameOver, video == nil else { return }   // v16c
        if flipLockAction() { return }                          // M5 v5: flip-lock first, in a multiball
        guard kickbackLit, gameTime >= innerTubeReadyAt else { return }
        innerTubeArmedUntil = gameTime + innerTubeArmSeconds                    // M5 v7: shorter after each save
        innerTubeReadyAt = gameTime + ChompTableLayout.innerTubeCooldown
        hitHaptic.impactOccurred(intensity: 0.5)
    }

    /// M5 v5 flip-lock (rulesheet: "while a ball is held at the flipper, press the action button; the mini-flipper stays
    /// raised" 20 s; once per ball; releasing early: we use a second press). Returns true if ACTION was used for it.
    private func flipLockAction() -> Bool {
        if flipLocked {                                         // a second press lets it go
            endFlipLock()
            return true
        }
        guard anyMultiball, !flipLockUsed, !nudge.tilted, miniFlipper?.isPressed == true else { return false }
        let held = balls.contains { $0.isOnFloor && hypot($0.position.x - Self.flipLockSpot.x, $0.position.y - Self.flipLockSpot.y) < 24 }
        guard held else { return false }
        let secs = hunts.longFlipLock ? Self.flipLockLongSeconds : Self.flipLockSeconds   // M6 v2: Mako's reward
        flipLockUsed = true                                                              // M6 v15: Tiger relights it (5 shots)
        tigerShots = 0
        flipLockUntil = gameTime + secs
        updateFlippers()
        showBanner("FLIP-LOCK · \(Int(secs))s", hold: true)
        hitHaptic.impactOccurred(intensity: 0.7)
        return true
    }

    private func endFlipLock() {
        guard flipLockUntil > 0 else { return }
        flipLockUntil = -1
        updateFlippers()
        showBanner("FLIP-LOCK OFF")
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
            fpsGapSum = 0; fpsGapSq = 0; fpsMisses = 0; cpuSum = 0; cpuWorst = 0; cpuFrames = 0
        } else {
            fpsFrames += 1
            fpsWorstGap = max(fpsWorstGap, gap)
            fpsGapSum += gap; fpsGapSq += gap * gap
            if gap > 0.0108 { fpsMisses += 1 }
            let window = t - fpsWindowStart
            if window >= 0.5 {
                fpsShown = Int((Double(fpsFrames) / window).rounded())
                fpsWorstShown = Int((fpsWorstGap * 1000).rounded())
                if fpsLow == 0 || fpsShown < fpsLow { fpsLow = fpsShown }
                let n = Double(max(fpsFrames, 1))
                let mean = fpsGapSum / n
                let jitter = sqrt(max(0, fpsGapSq / n - mean * mean)) * 1000
                let cpuAvg = cpuFrames > 0 ? cpuSum / Double(cpuFrames) * 1000 : 0
                frameStatsShown = String(format: "jitter %.2f ms · missed %d · cpu %.1f / %.1f ms\n",
                                         jitter, fpsMisses, cpuAvg, cpuWorst * 1000)
                fpsWindowStart = t; fpsFrames = 0; fpsWorstGap = 0
                fpsGapSum = 0; fpsGapSq = 0; fpsMisses = 0; cpuSum = 0; cpuWorst = 0; cpuFrames = 0
            }
        }
        guard gameTime - buildTagAt >= 0.25 else { return }
        buildTagAt = gameTime
        var speed = 0
        if let v = focusBall?.physicsBody?.velocity {
            speed = Int(hypot(v.dx, v.dy) / 10) * 10
        }
        let fps = fpsShown > 0 ? "\(fpsShown) fps · low \(fpsLow) · worst \(fpsWorstShown) ms\n" : ""
        var text = "\(fps)\(frameStatsShown)\(Self.buildTagText) \(effectiveCameraMode.tag) · \(speed)"
        #if DEBUG
        if let lab = playLab { text += "\n" + lab.progressText }   // M4 v1
        #endif
        if buildTag.text != text {
            buildTag.text = text
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    // MARK: - Balls

    /// The ball the camera follows: the lowest one in play.
    private var focusBall: ChompBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    private func placeBallOnPlunger() {
        wasOnPlunger = false
        launchedAt = nil
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // a tilt ends here
        let r = ChompTableLayout.ballRadius
        let ball = ChompBall(at: CGPoint(x: ChompTableLayout.laneCenterX, y: ChompTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
        servedBall = ball
        startSkillShot()
    }

    // MARK: - Skill shots (M5 v1)

    /// Lit on every serve: plunge onto the bumper (L1), into the lane above the mini flipper without touching the
    /// bumper (L2), or to the flippers and then hit the flashing Fish Phone target before any other switch (L3).
    private func startSkillShot() {
        stopSkillFlash()
        skillShotLive = true
        ballSaveBonus = 0
        skillPeakY = 0
        let lit = bankDown.indices.filter { !bankDown[$0] }
        skillTarget = lit.randomElement()
        if let i = skillTarget, i < bankTargets.count {
            let t = bankTargets[i]
            t.run(.repeatForever(.sequence([.run { t.fillColor = .white }, .wait(forDuration: LessFlashing.pick(0.15, 0.4)),
                                            .run { t.fillColor = Self.bankLitColor }, .wait(forDuration: LessFlashing.pick(0.15, 0.4))])),
                  withKey: "skillFlash")
        }
        game.status = "SKILL SHOT: BUMPER · MINI LANE · FLASHING TARGET"
    }

    private func stopSkillFlash() {
        guard let i = skillTarget, i < bankTargets.count else { return }
        bankTargets[i].removeAction(forKey: "skillFlash")
        bankTargets[i].fillColor = bankDown[i] ? Self.bankDarkColor : Self.bankLitColor
    }

    /// The first switch after the launch decides the skill shot (called from labEvent, so every switch counts).
    private func skillShotSwitch(_ name: String) {
        guard skillShotLive, launchedAt != nil else { return }
        skillShotLive = false
        let flashing = skillTarget
        stopSkillFlash()
        skillTarget = nil
        game.status = nil
        switch name {
        case "bumper" where skillPeakY < ChompTableLayout.skillBumperMaxPeakY: awardSkillShot(1, ChompPoints.skillShot1)
        case "miniLane": awardSkillShot(2, ChompPoints.skillShot2)
        case "fishPhone" where bankHitIndex != nil && bankHitIndex == flashing: awardSkillShot(3, ChompPoints.skillShot3)
        default: break
        }
    }

    private func awardSkillShot(_ level: Int, _ points: Int) {
        game.add(points)
        ballSaveBonus += ChompTableLayout.skillShotSaveBonus
        if level >= 2 { game.beachJunkLit += 1 }
        showBanner("SKILL SHOT \(level) · \(points / 1_000_000)M" + (level >= 2 ? " · BEACH JUNK LIT" : ""), hold: true)
        sfx(.skillShot)
        bigHaptic.impactOccurred()
    }

    private func removeBall(_ ball: ChompBall) {
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
        if servedBall === ball { servedBall = nil }
    }

    private func removeAllBalls() {
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
        servedBall = nil
    }

    private func isOnPlunger(_ ball: ChompBall) -> Bool {
        ball.position.x > ChompTableLayout.laneWallX
            && ball.position.y < ChompTableLayout.plungerRestTop + ChompTableLayout.ballRadius * 3
    }

    private var plungerBall: ChompBall? {
        balls.first(where: { isOnPlunger($0) })
    }

    private var isBallOnPlunger: Bool { plungerBall != nil }

    func newGame() {
        fpsLow = 0
        isAttractMode = false
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        #if DEBUG
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil                              // a new game stops the Shot Lab
        if !playLabStarting { stopPlayLab(saving: true) }   // and the Play Lab, unless it's starting its next game
        #endif
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        plunger.position = ChompTableLayout.plungerRestPosition
        rollovers.forEach { $0.isLit = false }
        setKickbackLit(false)                      // M5 v7: the buoy lights it (no longer lit at the start)
        innerTubeSaves = 0
        innerTubeArmedUntil = -1
        innerTubeReadyAt = 0
        buoyLastHit = -10
        upPostsArmed = false
        for i in upPosts.indices { upPostRaisePending[i] = false; setUpPost(i, up: false) }
        resetBank()
        resetSharkTower()
        boat?.reset()
        kevinToy?.reset(); boatLampLitAt = -10
        reel?.reset()
        fin?.reset()
        finHitPending = false
        ballSaveUsed = false
        cameos.newGame()                           // M5 v2
        beaches.newGame()                          // M5 v3
        kevin.newGame()                            // M5 v4
        rescue.newGame()                           // M5 v10
        rescuePending = false
        search.newGame()                           // M5 v11
        victory.newGame()                          // M5 v12
        wizard.newGame()                           // M5 v13
        celebration.newGame()                      // M5 v17
        knots.newGame()                            // M6 v1
        combos.newGame()                           // M6 v20
        #if DEBUG
        rulesHuntPick = nil; rulesJunkKeep = false; rulesSkillPeakHigh = false   // M6 v22: one script's answers don't leak
        cameos.debugHoldRove = false; kevin.debugHoldArrows = false
        #endif
        hunts.newGame()                            // M6 v2
        junk.newGame()                             // M6 v5
        fish.newGame()                             // M6 v6
        frenzy.newGame()                           // M6 v7
        quick.newGame()                            // M6 v9
        smack.newGame()                            // M6 v10
        biscuit.newGame()                          // M6 v11
        shack.newGame()                            // M6 v12
        festival.newGame()                         // M6 v13
        endVideoForNewGame()                       // M6 v16
        rescuePlayed = false; searchPlayed = false
        celebrationEndsGameAt = nil
        celebrationBallsPlayed = nil
        wizardSaveUntil = -1
        snorkelSaveUntil = -1
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "chomp-wizard") { applyWizard(wizard.qualify()) }   // labs: lit every game
        #endif
        #if DEBUG
        debugVictoryEveryBall = UserDefaults.standard.bool(forKey: "chomp-victory")
        #endif
        searchPending = false
        closureWaves = 0
        lastChoseSearch = false
        choicePending = false
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "chomp-rescue") { rescuePending = true }
        if UserDefaults.standard.bool(forKey: "chomp-search") { searchPending = true }
        #endif
        bonusSteps = []; bonusTallyEnd = 0         // M5 v9 (game.reset clears the counts and the text)
        #if DEBUG
        // M5 v6c: `-chomp-kmb 2` / `3` (launch argument or `defaults write … chomp-kmb`) starts every game with that KMB lit.
        let kmb = UserDefaults.standard.integer(forKey: "chomp-kmb")
        if kmb >= 1 { kevin.debugReady(level: kmb) }
        #endif
        flipLockUntil = -1                         // M5 v5
        flipLockUsed = false
        if leftFlipper != nil { updateFlippers() } // v5b: a lock from the last game doesn't hold the pier flipper up
        mbLaunchesPending = 0
        mbSaveUntil = -1
        sharkHitAt = [-1, -1, -1]
        game.reset()
        placeBallOnPlunger()
        refreshCamera()
    }

    private static let minorBanners: Set<String> = ["LEFT LOOP", "BOAT", "WAVE RAMP", "CENTER RAMP", "RIGHT RAMP", "FIN",
                                                    "FISH PHONE", "SHARK TOWER", "HARPOON LANE"]

    /// M5 v9: every switch this ball adds to the Ball Bonus (not while tilted; the spinner feeds Feeding Frenzy later).
    private func countBonus(_ name: String) {
        guard !nudge.tilted, !balls.isEmpty, name != "spinner" else { return }
        game.ballBonus += Self.bonusShots.contains(name) ? ChompPoints.bonusShot : ChompPoints.bonusSwitch
    }

    /// M5 v9: the end-of-ball bonus (Jaws 1.01): (Ball Bonus + Feeding Frenzy) × the bonus X; a tilt loses it.
    /// Added to the score straight away (not × the playfield multiplier); the count shows line by line.
    private func awardEndOfBallBonus(_ now: TimeInterval) {
        let x = game.bonusX + game.ballBonusX
        let tilted = nudge.tilted
        let total = tilted ? 0 : (game.ballBonus + game.frenzyBank) * x
        #if DEBUG
        scoreTallyFlush()                                // M6 v17: the bonus on its own line
        scoreTally["END-OF-BALL BONUS", default: 0] += total
        scoreTallyLast = game.score + total
        #endif
        game.score += total
        var steps: [String]
        if tilted {
            steps = ["TILT · NO BONUS"]
        } else {
            steps = ["BALL BONUS " + ChompCameos.millions(game.ballBonus)]
            if game.frenzyBank > 0 { steps.append("FEEDING FRENZY " + ChompCameos.millions(game.frenzyBank)) }
            if x > 1 { steps.append("BONUS \(x)X") }
            steps.append("TOTAL BONUS " + ChompCameos.millions(total))
        }
        game.ballBonus = 0
        game.ballBonusX = 0
        knots.ballEnded()                               // M6 v1: a knot in progress ends with the ball
        combos.ballEnded()                              // M6 v20
        bonusSteps = steps
        bonusStepAt = now
        bonusTallyEnd = now + Double(steps.count) * Self.bonusStepSeconds + 0.4
    }

    private func showBanner(_ text: String, hold: Bool = false) {
        if let kind = Self.jackpotKind(text) { jackpotCollected(super: kind == 2) }   // M9 v2
        #if DEBUG
        rulesLog(text)                                  // M5 v14
        if hold || scoreTallyBanner == nil || !scoreTallyHeld { scoreTallyBanner = text; scoreTallyHeld = hold }   // M6 v17
        playLab?.banner(text)
        labObjective(forBanner: text)
        #endif
        // M5 v2c: the plain shot names wait while a skill shot / cameo banner holds the line.
        if gameTime < bannerHoldUntil,
           Self.minorBanners.contains(text) || text.hasPrefix("FISHING REEL") || text.hasPrefix("TOURIST AT") { return }
        if hold { bannerHoldUntil = gameTime + ChompTableLayout.bannerHoldSeconds }
        game.banner = text
        bannerClearAt = gameTime + ChompTableLayout.bannerSeconds
    }

    // MARK: - M9 v2: jackpot sound and light show

    /// A collected jackpot's banner: "… JACKPOT … · 12M", "CAMEO JACKPOT 5M" — JACKPOT in it and an amount (M or K) as
    /// its last word, not a status line ("BOAT: …"). 2 = a super jackpot, 1 = a jackpot, nil = not a collect.
    static func jackpotKind(_ text: String) -> Int? {
        guard text.contains("JACKPOT"), !text.hasPrefix("BOAT:"), let last = text.split(separator: " ").last,
              let unit = last.last, unit == "M" || unit == "K", Double(last.dropLast()) != nil else { return nil }
        return text.contains("SUPER JACKPOT") ? 2 : 1
    }

    /// M9 v2 / v4: the shot lamps' light shows. A jackpot sweeps left to right; a mode start closes in from both sides
    /// to the middle; a multiball (and a wizard mode) strobes every arrow.
    private enum LampShow { case jackpot, superJackpot, modeStart, multiball, wizard }
    private var lampShow: LampShow = .jackpot
    private var lampShowStart: TimeInterval = -10
    private var lampShowUntil: TimeInterval = -10

    private func startLampShow(_ show: LampShow) {
        // A bigger show isn't cut short by a smaller one that lands in the middle of it.
        let rank: [LampShow: Int] = [.jackpot: 0, .modeStart: 1, .superJackpot: 2, .multiball: 3, .wizard: 4]
        if gameTime < lampShowUntil, (rank[show] ?? 0) < (rank[lampShow] ?? 0) { return }
        let length: [LampShow: TimeInterval] = [.jackpot: 0.9, .superJackpot: 1.6, .modeStart: 1.2, .multiball: 1.8,
                                                .wizard: 2.6]
        lampShow = show
        lampShowStart = gameTime
        lampShowUntil = gameTime + (length[show] ?? 1)
    }

    private func jackpotCollected(super isSuper: Bool) {
        sfx(isSuper ? .superJackpot : .jackpot)
        startLampShow(isSuper ? .superJackpot : .jackpot)
        if isSuper { cameraRig.shake(strength: 4, duration: 0.35) }
    }

    /// The show's colour for a lamp at x (nil = no show now).
    private func lampShowColor(x: CGFloat, now: TimeInterval) -> SKColor? {
        guard now < lampShowUntil else { return nil }
        let t = now - lampShowStart
        func band(_ phase: Double) -> Double { phase - phase.rounded(.down) }
        switch lampShow {
        case .jackpot:                                    // gold / white bands, left to right
            return band(t * 3.0 - Double(x) / 600) < 0.5 ? Self.shotLampGold : .white
        case .superJackpot:                               // coral / sunshine / white bands, left to right
            let f = band(t * 3.0 - Double(x) / 600)
            return f < 0.33 ? Self.meltdownRed : f < 0.66 ? Self.shotLampGold : .white
        case .modeStart:                                  // teal / white bands closing in from both sides
            let edge = abs(Double(x) - 300) / 300          // 1 at the sides, 0 in the middle
            return band(t * 2.5 + edge) < 0.5 ? Self.celebrationGreen : .white
        case .multiball:                                  // every arrow together: white, sunshine, coral
            switch Int(t * LessFlashing.blink(10, calm: 2)) % 3 { case 0: return .white; case 1: return Self.shotLampGold; default: return Self.meltdownRed }
        case .wizard:                                     // the strobe, then the sweep both ways
            if t < 1.2 { return Int(t * LessFlashing.blink(12, calm: 3)) % 2 == 0 ? .white : Self.flamingoPink }
            return band(t * 3.0 + abs(Double(x) - 300) / 300) < 0.5 ? Self.shotLampGold : Self.flamingoPink
        }
    }

    /// M9 v3: the beach bed (tools/chomp_make_bed.py, seamless 8 s loops), one layer at a time, crossfading: the busier
    /// surf and gulls in any multiball, the gentle surf otherwise; silent after game over, in the video mode and for an
    /// unwatched robot.
    private static let bedLoops = ["chomp_bed_beach", "chomp_bed_multi"]
    /// The bed's level under everything else, × the player's volume.
    private static let bedLevel: Float = 0.22

    private func updateBed(_ dt: CGFloat) {
        if soundMuted { kit.stopLoops(); return }
        let level = game.isGameOver || isAttractMode || video != nil ? 0 : Self.bedLevel * Float(settings.soundVolume)
        let layer = anyMultiball ? "chomp_bed_multi" : "chomp_bed_beach"
        for name in Self.bedLoops { kit.setLoop(name, target: name == layer ? level : 0) }
        kit.stepLoops(dt: Float(dt))
    }

    /// The robot plays silently unless watched.
    private var soundMuted: Bool {
        #if DEBUG
        return playLab != nil && playLab?.isWatching != true
        #else
        return false
        #endif
    }

    private func sfx(_ s: ChompSound) {
        switch s {                                             // M9 v4: the big moments' light shows ride their sounds
        case .modeStart: startLampShow(.modeStart)
        case .multiball: startLampShow(.multiball)
        case .wizardStart, .wizardComplete: startLampShow(.wizard)
        default: break
        }
        if soundMuted { return }
        let volume = Float(settings.soundVolume)
        if let k = s.kit { kit.play(k.sound, volume: volume * k.gain, rate: k.rate) }
        if let c = s.clip {
            kit.preload(ChompSound.clipNames)                 // no-op once loaded
            kit.play(clip: c.name, volume: volume * c.gain)
        }
    }

    /// M9 v1: the ball rolling (Grand Tour's S3) — the fastest moving floor ball (not on the plunger) sets the kit's
    /// roll loop: silent under 80 pt/s, then louder (12 → 62% of the player's volume) and higher up to 1,680 pt/s.
    private func updateRollSound(_ dt: CGFloat) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { kit.stopRoll(); return }
        #endif
        var speed: CGFloat = 0
        if video == nil, !isGamePaused {
            for b in balls where b.isOnFloor && !isOnPlunger(b) {
                if let v = b.physicsBody?.velocity { speed = max(speed, hypot(v.dx, v.dy)) }
            }
        }
        let x = Float(max(0, min(1, (speed - 80) / 1600)))
        let volume: Float = x > 0 ? (0.12 + 0.5 * x) * Float(settings.soundVolume) : 0
        kit.setRoll(volume: volume, rate: 0.75 + 0.6 * x, dt: Float(dt))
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
        return p.x > b.width * ChompTableLayout.plungerZoneMinX && p.y > b.height * ChompTableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), ChompTableLayout.plungerMaxPull)
                plunger.position.y = ChompTableLayout.plungerRestPosition.y - plungerPull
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
        #if DEBUG
        if shotLab != nil { return }               // the robot has the flippers
        #endif
        var left = activeTouches.values.contains(.left) || padLeft || robotLeft
        var right = activeTouches.values.contains(.right) || padRight || robotRight
        #if DEBUG
        if rulesHold { left = true; right = true }      // M5 v14
        #endif
        if nudge.tilted { left = false; right = false }      // tilted: dead flippers until the next ball
        if video != nil { left = false; right = false }      // M6 v16c: the flippers swim Kevin, not the table
        if left && !leftFlipper.isPressed { sfx(.flipper) }
        if right && !rightFlipper.isPressed { sfx(.flipper) }
        if !left && leftFlipper.isPressed, !soundMuted {      // M9 v1: the release, softer
            kit.play(.flipper, volume: Float(settings.soundVolume) * 0.4, rate: 0.85)
        }
        if !right && rightFlipper.isPressed, !soundMuted {
            kit.play(.flipper, volume: Float(settings.soundVolume) * 0.4, rate: 0.85)
        }
        if left && !leftFlipper.isPressed, !isAttractMode, !game.isGameOver, !anyMultiball, !exclusive {   // M6 v15: Hank
            let fx = fish.flipperPick()
            if !fx.isEmpty { applyFish(fx) }
        }
        if right && !rightFlipper.isPressed, game.beachJunkLit > 0, !junk.allFound, !isAttractMode, !game.isGameOver,
           !anyMultiball, !exclusive {                                               // M6 v5 (v5b: single-ball play)
            junk.cycle()
            showBanner("BEACH JUNK · \(junk.flashing.title)")
        }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
        miniFlipper?.isPressed = right || (flipLocked && !nudge.tilted)   // shares the right button (v5: or flip-lock)
    }

    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver, video == nil else { return }   // v16c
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
            flipLockUntil = -1                               // M5 v5b: a tilt ends a flip-lock
            updateFlippers()                                 // the flippers drop
        }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        padPullByA = false
        plungerPull = 0
        plunger?.position = ChompTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    /// Pausing (Table 06's fix, b6af018): like releaseAllControls, but a flipper finger still down stays held, so a
    /// ball cradled on a flipper is still cradled after resume. The plunger pull and the gamepad let go as before.
    private func releaseNonTouchControls() {
        for (touch, kind) in activeTouches where kind == .plunger { activeTouches.removeValue(forKey: touch) }
        padLeft = false
        padRight = false
        padPulling = false
        padPeakPull = 0
        padPullByA = false
        plungerPull = 0
        plunger?.position = ChompTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releasePlunger() {
        let maxPull = ChompTableLayout.plungerMaxPull
        let power = plungerPull < 4 ? ChompTableLayout.tapLaunchPower : plungerPull / maxPull
        if let body = plungerBall?.physicsBody {
            let speed = ChompTableLayout.minLaunchSpeed      // M4 v5: the soft end of the pull eased in
                + pow(power, ChompTableLayout.plungePowerExponent) * (ChompTableLayout.maxLaunchSpeed - ChompTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
        }
        plunger.run(.move(to: ChompTableLayout.plungerRestPosition, duration: 0.04))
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
            plungerPull = pull * ChompTableLayout.plungerMaxPull
            plunger.position.y = ChompTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            // A quick press of A (under 4 pt of pull) is a medium launch; a stick barely nudged does nothing.
            let peak = padPeakPull * ChompTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = ChompTableLayout.plungerRestPosition
                }
            }
        }
    }

    // MARK: - Game loop

    override func update(_ realTime: TimeInterval) {
        cpuStart = CACurrentMediaTime()
        #if DEBUG
        if playLab != nil { scoreTallyFlush() }          // M6 v17
        #endif
        var step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        #if DEBUG
        if let lab = playLab { step *= Double(lab.physicsSpeed) }   // M4 v1: the Play Lab's pass (120 Hz steps)
        #endif
        lastRealTime = realTime
        if let v = video, !isAttractMode {                     // M6 v16: the video mode — the table waits
            updateVideo(v, step)
            return
        }
        gameTime += step
        let now = gameTime
        #if DEBUG
        if shotLab != nil {                        // Shot Lab: the robot's frame instead of a game frame
            updateShotLab(CGFloat(step))
            return
        }
        if fanProbe != nil {                       // M2 v8: the flipper fan probe
            updateFanProbe(CGFloat(step))
            return
        }
        if dropProbeT != nil {                     // M3 v13: the drop probe
            physicsWorld.speed = 0.5
            updateDropProbe(CGFloat(step) * 0.5)
            return
        }
        if pierProbeT != nil {                     // M2 v15: the pier probe
            physicsWorld.speed = 0.5               // 120 Hz steps, as on the phone
            updatePierProbe(CGFloat(step) * 0.5)
            return
        }
        #endif
        if isAttractMode { return }

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        #if DEBUG
        updatePlayLab(now)
        updateRulesLab(now)                     // M5 v14
        #endif
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        miniFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateGates()
        updateSaveGate()
        updateUpPosts(now)
        updateSpinner(dt, now)
        updateReel(dt, now)
        updateBoat(now)
        updateRollSound(dt)                                    // M9 v1
        updateBed(dt)                                          // M9 v3
        updateFin(dt, now)
        updateCameos(dt, now)                    // M5 v2
        if bankRelightPending { bankRelightPending = false; resetBank() }
        if sharkRelightPending { sharkRelightPending = false; resetSharkTower() }

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }
        if let t = celebrationEndsGameAt, now >= t { endGameAfterCelebration(now) }   // M5 v17
        // M5 v9: the bonus count, a line every 0.7 s, cleared 0.7 s after the last.
        if !bonusSteps.isEmpty, now >= bonusStepAt {
            game.bonusText = bonusSteps.removeFirst()
            bonusStepAt = now + Self.bonusStepSeconds
        } else if bonusSteps.isEmpty, game.bonusText != nil, now >= bonusStepAt {
            game.bonusText = nil
        }

        // Launch = the frame the served ball leaves the plunger area.
        var onPlunger = false
        if let served = servedBall { onPlunger = isOnPlunger(served) }
        if wasOnPlunger && !onPlunger && servedBall != nil {
            launchedAt = now
            sfx(.launch)
        }
        wasOnPlunger = onPlunger
        if skillShotLive, launchedAt != nil, let served = servedBall { skillPeakY = max(skillPeakY, served.position.y) }
        updateKickback()

        // Drain: remove every ball off the bottom; a ball is lost only when none are left.
        let drained = balls.filter { $0.position.y < -ChompTableLayout.ballRadius * 3 }
        if !drained.isEmpty {
            drained.forEach { removeBall($0) }
            // M5 v4: Kevin Multiball's ball save serves drained balls again (launched by themselves).
            let mbSaved = anyMultiball && now < mbSaveUntil && !nudge.tilted
            if mbSaved {
                mbLaunchesPending += drained.count
                mbNextLaunchAt = max(mbNextLaunchAt, now + 0.5)
                showBanner("BALL SAVED"); sfx(.ballSave)
            }
            // v17b: SUPER CELEBRATION ending (or its last balls gone at once): no save, no new ball — the game ends now.
            if balls.isEmpty, !mbSaved, mbLaunchesPending == 0, celebration.superActive || celebrationEndsGameAt != nil {   // M6 v2
                if celebration.active { applyCelebration(celebration.multiballEnded()) }
                endGameAfterCelebration(now)
            }
            if balls.isEmpty, nextBallAt == nil, !mbSaved, mbLaunchesPending == 0, !game.isGameOver {   // v4b: not while a saved ball is owed
                let crateSave = !ballSaveNow && !nudge.tilted && junk.useCrateSave()   // M6 v5: the Dog Crate
                if crateSave { showBanner("DOG CRATE SAVE", hold: true) }
                if ballSaveNow || crateSave, !nudge.tilted {
                    if gameTime >= wizardSaveUntil { ballSaveUsed = true }   // v13b: the wizard's window doesn't use it up
                    game.ballSaved()
                    showBanner("BALL SAVED"); sfx(.ballSave)
                    bigHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else {
                    ballSaveUsed = false             // the next ball gets its own save
                    flipLockUsed = false             // M5 v5: and its own flip-lock
                    if flipLockUntil > 0 { flipLockUntil = -1; updateFlippers() }
                    cameraRig.shake(strength: 4, duration: 0.3)
                    sfx(.drain)
                    applyCameo(cameos.ballLost())    // M5 v2: a cameo ends with the ball
                    applyBeaches(beaches.ballLost()) // M5 v3: so does a Mayor Meltdown
                    applyVictory(victory.ballLost()) // M5 v12: and the victory combos
                    junk.ballEnded()                 // M6 v5: the Snorkel was for that ball
                    fish.ballLost()                  // M6 v6: the timed awards end with the ball
                    applyFrenzy(frenzy.end())        // M6 v7: so does a frenzy (its bank stays)
                    applyQuick(quick.miss())         // M6 v9: a running quickshot is missed
                    smack.ballLost()                 // M6 v10: an armed smack is lost with the ball
                    biscuit.ballLost()               // M6 v11: so is Biscuit's stick
                    applyFestival(festival.end())    // M6 v13: the festival ends with the ball (p)
                    applyWizard(wizard.ballLost())   // M5 v13: a failed wizard waits for the stink line
                    awardEndOfBallBonus(now)         // M5 v9: before ballDrained, so the high score includes it
                    game.ballDrained()
                    if !game.isGameOver {
                        nextBallAt = now + max(1.0, bonusTallyEnd - now)
                        upPostsArmed = false
                    }
                }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            placeBallOnPlunger()
        }

        // M5 v4: Kevin Multiball — serve its balls one at a time, and end it when one (or none) is left.
        if anyMultiball {                                    // M5 v10: Kevin's or TOURIST TAXI
            if mbLaunchesPending > 0, now >= mbNextLaunchAt, !isBallOnPlunger, !game.isGameOver {
                mbLaunchesPending -= 1
                mbNextLaunchAt = now + 1.0
                launchExtraBall()
            }
            // v4b: an owed (saved) ball with none in play is served first; the end comes once it's out.
            if balls.count + mbLaunchesPending <= 1, !(balls.isEmpty && mbLaunchesPending > 0), !poolNoodleExtends() {
                if celebration.active { applyCelebration(celebration.multiballEnded()) }   // M5 v17: the game ends
                else if hunts.multiballActive { applyHunts(hunts.multiballEnded()) }   // M6 v2
                else if fish.nightActive { applyFish(fish.nightEnded()) }              // M6 v6
                else if rescue.active { applyRescue(rescue.multiballEnded()) }
                else if search.active { applySearch(search.multiballEnded()) }       // M5 v11
                else {
                    wizardQualifies = kevin.level == 3                        // M5 v13: KMB 3 played → the wizard lit
                    applyKevin(kevin.multiballEnded())
                }
                applyVictory(victory.multiballEnded())                                // M5 v12
                game.lockBoost = 1                                                    // M6 v16c: Thrash's 2x ends now
                if wizardQualifies { wizardQualifies = false; applyWizard(wizard.qualify()) }   // v13b: after, so its banner shows
            }
        }

        #if DEBUG
        checkPlayLabGame(now)
        #endif
        let waiting = isBallOnPlunger
        if game.ballOnPlunger != waiting {
            game.ballOnPlunger = waiting
        }
    }

    /// T7 M2 v10: a floor ball within reach of a flipper swinging up this frame belongs to the flipper model for the
    /// physics step (ghosted from the flippers); ChompFlipper.solveSwing works out the frame afterwards.
    private func handBallsToSwingingFlippers() {
        guard ChompTableLayout.flipperModel else { return }
        let r = ChompTableLayout.ballRadius
        for ball in balls where ball.isOnFloor {
            for f in [leftFlipper!, rightFlipper!, miniFlipper!] where f.isSwingingUp && f.reaches(ball.position, ballRadius: r) {
                ball.flipperGhostSteps = max(ball.flipperGhostSteps, 1)
            }
        }
    }

    /// Hot inlane feeds: a ball rolling down an inlane is held to InlaneGovernor.maxSpeed (800 pt/s) so a held-up
    /// flipper can trap it.
    private func governInlanes() {
        for ball in balls {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: ChompTableLayout.leftLaneGuide,
                                                 mirrorSum: ChompTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    /// M3 v13: the solid plastics (closed outlines). The stuck test found balls INSIDE the pier block (after the pier
    /// flipper swung) and the reel's right block: a floor ball whose centre ends up inside one is put back just outside
    /// its nearest edge, with any velocity into that edge removed.
    private lazy var solidBlocks: [[CGPoint]] = [ChompTableLayout.pierPlastic, ChompTableLayout.reelLeftBlock,
                                                  ChompTableLayout.reelRightBlock, ChompTableLayout.rampIsland,
                                                  ChompTableLayout.bankWedge, ChompTableLayout.waveRightBlock]
                                                  + ChompTableLayout.sharkBacks + [ChompTableLayout.loopRight]

    private func keepOutOfSolids(_ ball: ChompBall) {
        let p = ball.position
        for poly in solidBlocks where poly.count > 2 {
            var inside = false
            var j = poly.count - 1
            for i in 0..<poly.count {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                j = i
            }
            guard inside else { continue }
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
            let r = ChompTableLayout.ballRadius + 0.5
            ball.position = CGPoint(x: q.x + n.dx * r, y: q.y + n.dy * r)
            if let body = ball.physicsBody {
                let v = body.velocity
                let vn = v.dx * n.dx + v.dy * n.dy
                if vn < 0 { body.velocity = CGVector(dx: v.dx - vn * n.dx, dy: v.dy - vn * n.dy) }
            }
            return
        }
    }

    override func didSimulatePhysics() {
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if ball.flipperGhostSteps > 0 { ball.flipperGhostSteps -= 1 }
            // The flip assist: a flip gives the ball its full speed on long steps too (off at 120 Hz steps).
            let r = ChompTableLayout.ballRadius
            // T7 M2 v9: the contact launch replaces the flip assist (at every step length): smooth aim along the flipper.
            // Off for now (ChompTableLayout.flipperCarry): smooth, but it narrowed the fan (Shot Lab run 4).
            if ChompTableLayout.flipperModel {
                if ball.isOnFloor {
                    leftFlipper.solveSwing(ball, ballRadius: r)
                    rightFlipper.solveSwing(ball, ballRadius: r)
                    miniFlipper.solveSwing(ball, ballRadius: r)
                }
                if ball.isOnFloor { keepOutOfSolids(ball) }          // M3 v13
            } else if ChompTableLayout.flipperCarry {
                if ball.isOnFloor {
                    leftFlipper.contactLaunch(ball, ballRadius: r)
                    rightFlipper.contactLaunch(ball, ballRadius: r)
                    miniFlipper.contactLaunch(ball, ballRadius: r)
                }
            } else {
                leftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                rightFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                miniFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
            }
            let v = body.velocity
            let speed = hypot(v.dx, v.dy)
            if speed > ChompTableLayout.maxBallSpeed {
                let scale = ChompTableLayout.maxBallSpeed / speed
                body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
            }
            // A plunge crossing the launch gate going up swings the flap (read before previousPosition moves on).
            // M3 v14: a plunge crossing into the turn through the gate (between the divider's end and the spiral's end).
            if ball.isOnFloor { keepInsideOuterWall(ball, body) }                 // M5 v4e
            let p0 = ball.previousPosition, p = ball.position
            if !isOnReelLaneSideOfGate(p0), isOnReelLaneSideOfGate(p),
               p.x > ChompTableLayout.gateHigh.x - 5, p.x < ChompTableLayout.gateLow.x + 5, p.y > ChompTableLayout.gateLow.y - 5 {
                swingLaunchGate()
            }
            leftSideSwitches(ball, from: p0, to: p)
            reelSwitch(ball, from: p0, to: p)
            // M2 v6: a ball through the quickshot gate into the harpoon lane (the pier flipper's shot), for the labs.
            let gate = ChompTableLayout.quickshotGate
            if ball.isOnFloor, p0.x >= gate.a.x, p.x < gate.a.x, p.y > gate.a.y, p.y < gate.b.y { labEvent("harpoonGate") }
            updateRampLayer(ball, from: p0, to: p)
            ball.rampHeight = ball.isOnFloor ? 0 : (ball.activeRamp?.height(at: p) ?? 0)
            ball.previousPosition = ball.position
            ball.previousVelocity = ball.physicsBody?.velocity ?? .zero
            ball.updateLook()
        }
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        if cpuStart > 0 {
            let cpu = CACurrentMediaTime() - cpuStart
            cpuSum += cpu; cpuWorst = max(cpuWorst, cpu); cpuFrames += 1
        }
        placeBuildTag()
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        let ballish = ChompPhysicsCategory.ball | ChompPhysicsCategory.ghostBall   // M2 v9: a just-launched ball too
        if a.categoryBitMask & ballish != 0 {
            ballBody = a; other = b
        } else if b.categoryBitMask & ballish != 0 {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? ChompBall, let node = other.node else { return }

        switch other.categoryBitMask {
        case ChompPhysicsCategory.slingshot:
            // The kicking face is a child of the slingshot node.
            if let sling = node.parent as? ChompSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                labEvent("sling")
                game.add(ChompPoints.slingshot)
                hitHaptic.impactOccurred(intensity: 0.6)
                Effects.burst(in: self, at: ballNode.position, color: Self.wallColor, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                sfx(.sling)
            }
        case ChompPhysicsCategory.bumper:
            if let b = node as? ChompBumper, b.hit(ball: ballBody, ballPosition: ballNode.position, at: gameTime) {
                game.add(ChompPoints.bumper)
                hitHaptic.impactOccurred(intensity: 0.7)
                sfx(.bumper)
                labEvent("bumper")                              // M4 v4e: so the plunge sweep can see skill shot L1
            }
        case ChompPhysicsCategory.target:
            // M2 v1: the Fish Phone bank (placeholder: all three → "FISH PHONE", then they relight).
            if let i = bankTargets.firstIndex(where: { $0 === node }) {
                bankHitIndex = i                              // M5 v1: the skill shot needs to know which one
                labEvent("fishPhone")
                bankHitIndex = nil
                if !bankDown[i] {
                    bankDown[i] = true
                    bankTargets[i].fillColor = Self.bankDarkColor
                    game.add(ChompPoints.bankTarget)
                    sfx(.standup)
                    if !bankDown.contains(false) {
                        game.add(ChompPoints.bankComplete)
                        showBanner("FISH PHONE")
                        if !anyMultiball, !exclusive, !nudge.tilted {
                            applySmack(smack.bankComplete(permanent: smackPermanent))   // M6 v10
                            applyBiscuit(biscuit.bankComplete())                       // M6 v11
                        }
                        if hunts.contractMultiball { applyHunts(hunts.contractBankComplete()) }   // M6 v4 (v4b: only that)
                        else if wizard.active { applyWizard(wizard.bankComplete()) }   // M5 v13: lights the center ramp
                        else if rescue.active { applyRescue(rescue.bankComplete()) }   // M5 v10: spots the shark
                        else if !search.active { applyKevin(kevin.bankComplete()) }   // M5 v6: a ready flamingo (v11: not in search)
                        bankRelightPending = true             // relit in update(), not in the contact callback
                    }
                }
                break
            }
            // M3 v17: the shark tower standups.
            if let i = sharkTargets.firstIndex(where: { $0 === node }) {
                sharkTargetHit(i)
                break
            }
            // M3 v16: the chum bucket (placeholder scoring until the rules).
            if node === chumBucket {
                guard gameTime - chumLastHit > 0.15 else { break }
                chumLastHit = gameTime
                labEvent("chumBucket")
                game.add(ChompPoints.chumBucket)
                sfx(.standup)
                node.removeAction(forKey: "swing")
                node.run(.sequence([.scale(to: 1.12, duration: 0.05), .scale(to: 1.0, duration: 0.12)]), withKey: "swing")
                break
            }
            // M3 v15: the fin drops (in update, not here).
            if node === fin { finHitPending = true; break }
            // The buoy: two hits inside the window light the inner tube.
            if node === buoy {
                let since = gameTime - buoyLastHit
                guard since > 0.15 else { break }            // the same hit chattering on the target
                labEvent("buoy")
                game.add(ChompPoints.buoy)
                sfx(.standup)
                if since <= ChompTableLayout.buoyDoubleHitWindow, !kickbackLit {
                    setKickbackLit(true)
                    showBanner("INNER TUBE LIT")
                    buoyLastHit = -10
                } else {
                    buoyLastHit = gameTime
                    if !kickbackLit { showBanner("INNER TUBE · HIT THE BUOY AGAIN") }   // M5 v7: the lamp flashes
                }
            }
        case ChompPhysicsCategory.rollover:
            if let lane = node as? ChompRollover { rollOver(lane, at: gameTime) }
        default:
            break
        }
    }
}

extension ChompTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}

extension ChompTableScene {
    /// A shot event for the labs (a no-op in play and in Release builds). M5 v1: every switch passes here, so it also
    /// decides the skill shot (in every build).
    fileprivate func labEvent(_ name: String) {
        skillShotSwitch(name)
        cameoEvent(name)                                   // M5 v2
        countBonus(name)                                   // M5 v9
        #if DEBUG
        if let t = dropProbeT, !catchProbe { print(String(format: "DROPEV %d %.2f ", Int(t / 2), t.truncatingRemainder(dividingBy: 2)) + name) }
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)                                    // M4 v1
        rulesLog("event:" + name)                                             // M5 v14
        if Self.playLabShotObjectives.contains(name) { playLab?.objective(name, now: gameTime) }
        #endif
    }
}

#if DEBUG
// MARK: - M2 v6: the Shot Lab host (Table 06's pattern). The robot sweeps flip timings from the left, right and pier
// flippers and records the first shot each flip makes. Run in the Simulator: tools/shotlab_run.sh chomp
extension ChompTableScene: ShotLabHost {
    var shotLabTableName: String { "Chomp" }

    /// The shots a player aims for end a trial; slings, lanes, the spinner and the bumper are noted only.
    // M3 v23: "sharkTower" is minor (like the fin): a graze off Tgt1 no longer ends a trial before the ball reaches the loop.
    var shotLabMajorEvents: Set<String> { ["leftLoop", "waveRamp", "centerRamp", "rightRamp", "boat", "reel", "chumBucket", "harpoonGate", "fishPhone", "buoy"] }

    /// M2 v15: real gravity (v14) rolls the cradled ball down the flipper more slowly — the right flipper's shots moved
    /// to 0.51–0.58 s, the end of the shared 0.20–0.58 sweep — so CHOMP! sweeps to 0.85 s.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...0.85 }

    /// Left and right flippers cradled as on the other tables (40 pt out, above the raised flipper by the ball's
    /// radius + 5); the pier flipper's ball dropped onto its block with it held up (it settles at ~(490, 562),
    /// tools/chomp_pier_sim.py).
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = ChompTableLayout.flipperTravel - ChompTableLayout.flipperRestAngle
        let along: CGFloat = 40, above: CGFloat = ChompTableLayout.ballRadius + 5
        let l = ChompTableLayout.leftFlipperPivot
        let left = CGPoint(x: l.x + along * cos(up) - above * sin(up), y: l.y + along * sin(up) + above * cos(up))
        let right = CGPoint(x: ChompTableLayout.mirrorSum - left.x, y: left.y)
        let ix = ChompTableLayout.laneGuideX + 25, iy = ChompTableLayout.laneGuideTop + 10     // the inlane's centre
        let r = ChompTableLayout.rightFlipperPivot
        return [ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                    starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "right", pivot: r, cradle: right,
                                    starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true,
                                                                inlaneX: ChompTableLayout.mirrorSum - ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "pier", pivot: ChompTableLayout.miniFlipperPivot, cradle: CGPoint(x: 500, y: 600))]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        switch index {
        case 0: leftFlipper.isPressed = pressed
        case 1: rightFlipper.isPressed = pressed
        default: miniFlipper.isPressed = pressed
        }
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = ChompBall(at: point)
        addChild(ball)
        balls.append(ball)
    }

    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    /// Every ball gone, the bank up, the up-posts down, nothing armed.
    func shotLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        resetBank()
        resetSharkTower()
        sharkRelightPending = false
        boat?.reset()
        kevinToy?.reset(); boatLampLitAt = -10
        fin?.reset()
        finHitPending = false
        bankRelightPending = false
        setUpPost(0, up: false)
        setUpPost(1, up: false)
        upPostsArmed = false
        upPostRaisePending = [false, false]
        buoyLastHit = -10
        innerTubeArmedUntil = -1
    }

    /// Where shots cross the mouths' height (the loop and the wave ramp at y ~885) and the lower shot line.
    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "mouths", y: 860), ShotLab.Probe(name: "shotLine", y: 600)]
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }

    func shotLabValidScatterDrop(_ p: CGPoint) -> Bool {
        if p.x > ChompTableLayout.laneWallX - ChompTableLayout.ballRadius || p.y < 140 { return false }
        let slings: [[CGPoint]] = [ChompTableLayout.leftSling, ChompTableLayout.rightSling].map { [$0.top, $0.corner, $0.tip] }
        for poly in solidBlocks + slings + [ChompTableLayout.boatHousing] where poly.count > 2 {
            var inside = false
            var j = poly.count - 1
            for i in 0..<poly.count {
                let a = poly[i], b = poly[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                j = i
            }
            if inside { return false }
        }
        return true
    }

    func debugStartShotLab() {
        stopPlayLab(saving: true)                  // M4 v1 review: a Shot Lab started mid Play Lab ends that run first
        isAttractMode = false
        removeAllBalls()
        shotLabTime = 0
        shotLab = ShotLab(host: self)
        refreshCamera()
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
        miniFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        slingshots.forEach { $0.settle() }
        governInlanes()
        updateGates()
        updateSaveGate()
        updateSpinner(dt, now)
        updateReel(dt, now)
        updateBoat(now)
        updateFin(dt, now)
        if bankRelightPending { bankRelightPending = false; resetBank() }
        if sharkRelightPending { sharkRelightPending = false; resetSharkTower() }
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabResetTable()
            game.banner = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()          // launched by tools/shotlab_run.sh chomp → quit
        }
    }
}
#endif

#if DEBUG
// MARK: - M2 v8: the flipper fan probe. Shot Lab's cradle sweep only sees the ball where it happens to be at each frame,
// and run 2 found a 101° → 106° jump between two neighbouring frames (ball 48.8 → 50.4 pt along the right flipper).
// This places the ball on the resting right flipper at fine steps along it (0.25 pt), rolling toward the tip, flips
// on the next frame and prints the launch: `FAN pass along speed degrees launchSpeed`. Then the app quits.
struct ChompFanProbe {
    var trials: [(along: CGFloat, roll: CGFloat)] = []
    var passes: [CGFloat] = [0.5, 1.0]            // physics speed at the Simulator's 60 fps: 120 Hz, then 60 Hz steps
    var pass = 0
    var i = 0
    var stage = 0
    var t: TimeInterval = 0
    var flipPoint = CGPoint.zero
}

extension ChompTableScene {
    func debugFanProbe() {
        isAttractMode = false
        removeAllBalls()
        var p = ChompFanProbe()
        for roll in [250, 400] as [CGFloat] {
            for k in 0...160 { p.trials.append((30 + CGFloat(k) * 0.25, roll)) }
        }
        fanProbe = p
        ChompFlipper.debugLog = true
        refreshCamera()
        print("FAN start \(p.trials.count) trials x \(p.passes.count) passes")
    }

    /// Where the ball sits on the resting right flipper `along` pt from the pivot (touching the top face).
    private func fanBallPoint(along: CGFloat) -> (point: CGPoint, down: CGVector) {
        let piv = ChompTableLayout.rightFlipperPivot
        let a = ChompTableLayout.flipperRestAngle
        let d = CGVector(dx: -cos(a), dy: -sin(a))                   // along the arm, toward the tip
        let n = CGVector(dx: d.dy, dy: -d.dx)                        // the top face's normal (up)
        let r0 = ChompTableLayout.flipperPivotRadius, r1 = ChompTableLayout.flipperTipRadius
        let half = r0 + (r1 - r0) * along / ChompTableLayout.flipperLength
        let off = half + ChompTableLayout.ballRadius + 0.5
        return (CGPoint(x: piv.x + along * d.dx + off * n.dx, y: piv.y + along * d.dy + off * n.dy), d)
    }

    fileprivate func updateFanProbe(_ realDt: CGFloat) {
        guard var p = fanProbe else { return }
        let speed = p.passes[p.pass]
        physicsWorld.speed = speed
        let dt = realDt * speed
        p.t += TimeInterval(dt)
        lastStep = dt
        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        miniFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        slingshots.forEach { $0.settle() }
        switch p.stage {
        case 0:                                                      // flipper down and settled, then place the ball
            removeAllBalls()
            rightFlipper.isPressed = false
            if p.t >= 0.3 {
                let tr = p.trials[p.i]
                let (pt, d) = fanBallPoint(along: tr.along)
                let ball = ChompBall(at: pt)
                addChild(ball)
                balls.append(ball)
                ball.physicsBody?.velocity = CGVector(dx: d.dx * tr.roll, dy: d.dy * tr.roll)
                p.stage = 1; p.t = 0
            }
        case 1:                                                      // flip on the next frame
            rightFlipper.isPressed = true
            p.flipPoint = balls.first?.position ?? .zero
            p.stage = 2; p.t = 0
        default:                                                     // the launch: the first 60 pt off the flipper
            guard let b = balls.first else { p.stage = 0; p.t = 0; break }
            let piv0 = ChompTableLayout.rightFlipperPivot
            let reach = ChompTableLayout.flipperLength + ChompTableLayout.flipperPivotRadius + ChompTableLayout.ballRadius + 20
            // M2 v10: the launch is the ball's direction once it's out of the flipper's reach (it can ride the face).
            if hypot(b.position.x - piv0.x, b.position.y - piv0.y) >= reach || p.t > 0.6 {
                let v = b.physicsBody?.velocity ?? .zero
                let dx = v.dx, dy = v.dy
                let tr = p.trials[p.i]
                let piv = ChompTableLayout.rightFlipperPivot
                let a = ChompTableLayout.flipperRestAngle
                let along = (p.flipPoint.x - piv.x) * -cos(a) + (p.flipPoint.y - piv.y) * -sin(a)
                // M3 v23: + where the ball is as it leaves the flipper's reach (x y), to extend each shot to the loop.
                print(String(format: "FAN %.1f %.2f %.0f %.2f %.0f %.2f %.1f %.1f", Double(speed), Double(tr.along), Double(tr.roll),
                             Double(atan2(dy, dx) * 180 / .pi), Double(hypot(v.dx, v.dy)), Double(along),
                             Double(b.position.x), Double(b.position.y)))
                rightFlipper.isPressed = false
                p.stage = 0; p.t = 0; p.i += 1
                if p.i >= p.trials.count {
                    p.i = 0; p.pass += 1
                    if p.pass >= p.passes.count {
                        print("FAN done")
                        fanProbe = nil
                        physicsWorld.speed = 1
                        removeAllBalls()
                        ShotLab.quitIfLaunchedForLab()
                        return
                    }
                }
            }
        }
        fanProbe = p
    }
}
#endif

#if DEBUG
// MARK: - M2 v15: the pier probe (`-shotlab chomp -shotlab-scenario pierprobe`). Shot Lab run 11 (gravity −6.0) found the
// pier's dropped ball sitting at ~(503, 563), inside the plastic's outline, never reaching the flipper. This replays the
// sweep's set-up — the pier flipper raised, a ball dropped at (500, 600), held 1.2 s, the flipper let down — and prints
// `PIER t phase x y vx vy` every 50 ms, then quits.
extension ChompTableScene {
    func debugPierProbe() {
        isAttractMode = false
        removeAllBalls()
        pierProbeT = 0
        miniFlipper.isPressed = true
        print("PIER start gravity \(physicsWorld.gravity.dy)")
    }

    fileprivate func updatePierProbe(_ dt: CGFloat) {
        guard let t0 = pierProbeT else { return }
        let t = t0 + Double(dt)
        pierProbeT = t
        leftFlipper.step(dt: dt); rightFlipper.step(dt: dt); miniFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        if t0 < 0.3, t >= 0.3 { shotLabPlaceBall(at: CGPoint(x: 500, y: 600)) }
        if t0 < 1.5, t >= 1.5 { miniFlipper.isPressed = false }
        if Int(t0 / 0.05) != Int(t / 0.05), let b = balls.first {
            let v = b.physicsBody?.velocity ?? .zero
            print(String(format: "PIER %.2f %@ %.1f %.1f %.0f %.0f flip %.1f", t, t < 1.5 ? "held" : "down",
                         Double(b.position.x), Double(b.position.y), Double(v.dx), Double(v.dy),
                         Double(miniFlipper.zRotation * 180 / .pi)))
        }
        if t > 3.0 { print("PIER done"); pierProbeT = nil; ShotLab.quitIfLaunchedForLab() }
    }

    // MARK: M3 v13: the drop probe (`-shotlab chomp -shotlab-scenario dropprobe`): replays stuck-test drops that ended
    // at (505.7, 1150.5) and prints `DROP i t x y vx vy layer` every 0.1 s, 8 s each.
    private static let probeDrops: [(CGPoint, CGVector)] = [
        (CGPoint(x: 528, y: 983), CGVector(dx: 1022, dy: 2575)), (CGPoint(x: 533, y: 983), CGVector(dx: 1022, dy: 2575)),
        (CGPoint(x: 522, y: 983), CGVector(dx: 1022, dy: 2575)), (CGPoint(x: 528, y: 983), CGVector(dx: 700, dy: 2600)),
        (CGPoint(x: 567, y: 600), CGVector(dx: 0, dy: 1500)), (CGPoint(x: 567, y: 600), CGVector(dx: 0, dy: 1800)),
        (CGPoint(x: 567, y: 600), CGVector(dx: 0, dy: 2200)),
        // M3 v22: loop balls in the channel going up, round the U-turn and down the harpoon lane.
        (CGPoint(x: 88, y: 990), CGVector(dx: -150, dy: 900)), (CGPoint(x: 88, y: 990), CGVector(dx: -250, dy: 1400)),
        (CGPoint(x: 88, y: 990), CGVector(dx: -350, dy: 2000))]
        // M5 v1: plunges from the plunger's top at 1,040 → 2,300 pt/s in 30s (the whole pull), drops 10…, to see which
        // first switch each one makes (DROPEV lines) for the skill shot.
        + stride(from: 1040, through: 2300, by: 30).map { (CGPoint(x: 568, y: 140), CGVector(dx: 0, dy: CGFloat($0))) }
        // M5 wall probe (Play Lab 03-10-05Z: a ball left the table at (-33, 923)): the reconstructed right-flipper shot
        // ((264, 404) at 107.7°, 3,000 / 3,300 / 3,500 pt/s), then a fan from in front of Tgt1 at the harpoon lane's
        // outer wall (x 20) between the quickshot gate's ends, 2,500 and 3,500 pt/s.
        + [3000, 3300, 3500].map { (v: CGFloat) in
            let a = 107.7 * CGFloat.pi / 180
            return (CGPoint(x: 264, y: 404), CGVector(dx: v * cos(a), dy: v * sin(a))) }
        + stride(from: 140, through: 175, by: 5).flatMap { (deg: Int) in
            [2500, 3500].map { (v: CGFloat) in
                let a = CGFloat(deg) * CGFloat.pi / 180
                return (CGPoint(x: 150, y: 790), CGVector(dx: v * cos(a), dy: v * sin(a))) } }
        // M5 v5d: straight-up shots at the boat's left post / funnel (Play Lab 13-58-20Z stuck at (321, 1058)).
        + stride(from: 316, through: 330, by: 2).flatMap { (x: Int) in
            [2500, 3200].map { (v: CGFloat) in (CGPoint(x: CGFloat(x), y: 900), CGVector(dx: -20, dy: v)) } }
        // M5 v10c: fast shots into Tgt3's face (Play Lab 12-36-16Z: a ball stopped at (500, 933) after (297, 362) → Tgt3).
        + stride(from: 69.5, through: 71.5, by: 0.5).flatMap { (deg: Double) in
            [3000, 3300, 3500].map { (v: CGFloat) in
                let a = CGFloat(deg) * CGFloat.pi / 180
                return (CGPoint(x: 297, y: 362), CGVector(dx: v * cos(a), dy: v * sin(a))) } }

    func debugDropProbe() {
        isAttractMode = false
        removeAllBalls()
        dropProbeT = 0
        catchProbe = false
        print("DROP start")
    }

    // MARK: M4 v2: the catch probe (`-shotlab chomp -shotlab-scenario catchprobe`): the right flipper held up the whole
    // time (a Play Lab catch), balls dropped onto it from above and fed down the right inlane; prints `CATCH i t x y vx vy`
    // every 0.05 s, 2.5 s each — where a held flipper settles a 30 pt ball (the robot's cradle test is 26 pt).
    private static var catchDrops: [(CGPoint, CGVector)] {
        var d: [(CGPoint, CGVector)] = []
        for x in stride(from: CGFloat(300), through: 390, by: 15) {
            for vy in [-300, -800, -1400] as [CGFloat] { d.append((CGPoint(x: x, y: 330), CGVector(dx: 0, dy: vy))) }
        }
        let ix = ChompTableLayout.mirrorSum - (ChompTableLayout.laneGuideX + 25), iy = ChompTableLayout.laneGuideTop + 10
        for v in [300, 600, 900, 1200] as [CGFloat] {
            d.append((CGPoint(x: ix, y: iy), CGVector(dx: -v * 0.45, dy: -v * 0.89)))
        }
        return d
    }

    func debugCatchProbe() {
        isAttractMode = false
        removeAllBalls()
        dropProbeT = 0
        catchProbe = true
        print("CATCH start \(Self.catchDrops.count) drops")
    }

    fileprivate func updateDropProbe(_ dt: CGFloat) {
        guard let t0 = dropProbeT else { return }
        let t = t0 + Double(dt)
        dropProbeT = t
        let span = catchProbe ? 2.5 : 2.0
        let i = Int(t / span), i0 = Int(t0 / span)
        updateGates()                              // (the gate is per ball; update() is skipped while probing)
        let drops = catchProbe ? Self.catchDrops : Self.probeDrops
        if i >= drops.count { print(catchProbe ? "CATCH done" : "DROP done"); dropProbeT = nil; ShotLab.quitIfLaunchedForLab(); return }
        if catchProbe {                            // M4 v2: the right flipper held up, as the robot holds it to catch
            rightFlipper.isPressed = true
            leftFlipper.step(dt: dt); rightFlipper.step(dt: dt); miniFlipper.step(dt: dt)
            handBallsToSwingingFlippers()
            if Int(t0 / 0.05) != Int(t / 0.05) || i != i0, let b = balls.first {
                let v = b.physicsBody?.velocity ?? .zero
                print(String(format: "CATCH %d %.2f %.1f %.1f %.0f %.0f", i, t.truncatingRemainder(dividingBy: span),
                             Double(b.position.x), Double(b.position.y), Double(v.dx), Double(v.dy)))
            }
            if i != i0 || t0 == 0 {
                removeAllBalls()
                shotLabPlaceBall(at: drops[i].0, velocity: drops[i].1)
            }
            return
        }
        if i != i0 || t0 == 0 {
            removeAllBalls()
            shotLabPlaceBall(at: drops[i].0, velocity: drops[i].1)
        }
        if Int(t0 / 0.01) != Int(t / 0.01), let b = balls.first {
            let v = b.physicsBody?.velocity ?? .zero
            print(String(format: "DROP %d %.2f %.1f %.1f %.0f %.0f %@ cat %u mask %u", i, t.truncatingRemainder(dividingBy: 2),
                         Double(b.position.x), Double(b.position.y), Double(v.dx), Double(v.dy), "\(b.layer)",
                         b.physicsBody?.categoryBitMask ?? 0, b.physicsBody?.collisionBitMask ?? 0))
        }
    }
}
#endif

#if DEBUG
// MARK: - M4 v1: the Play Lab host (Table 06's pattern). Robot players at four skills play whole games on the grey box.
// No rules yet, so the objectives are the shots and the M2–M3 placeholder banners; the report's job here is drains,
// stuck balls and which shots get made before the layout is locked.
extension ChompTableScene: PlayLabHost {
    var playLabTableName: String { "Chomp" }
    var playLabBallRadius: CGFloat { ChompTableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }

    /// Shot events that count as objectives the first time each game (labEvent reports them).
    static let playLabShotObjectives: Set<String> = ["leftLoop", "waveRamp", "centerRamp", "rightRamp", "boat", "reel",
                                                      "fin", "chumBucket", "harpoonGate", "buoy"]

    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "centerRamp", text: "Make the center ramp"),
         PlayObjective(name: "boat", text: "Hit the boat's captive ball"),
         PlayObjective(name: "chumBucket", text: "Hit the chum bucket"),
         PlayObjective(name: "waveRamp", text: "Make the wave ramp"),
         PlayObjective(name: "rightRamp", text: "Make the right ramp"),
         PlayObjective(name: "reel", text: "Spin the fishing reel"),
         PlayObjective(name: "leftLoop", text: "Make the left loop"),
         PlayObjective(name: "harpoonGate", text: "Shoot through the harpoon gate"),
         PlayObjective(name: "harpoonLane", text: "Come down the harpoon lane"),
         PlayObjective(name: "fin", text: "Drop the fin"),
         PlayObjective(name: "buoy", text: "Hit the buoy"),
         PlayObjective(name: "fishPhoneBank", text: "Complete the Fish Phone bank"),
         PlayObjective(name: "sharkTowerSet", text: "Complete the shark tower"),
         PlayObjective(name: "innerTubeLit", text: "Light the inner tube (buoy)"),
         PlayObjective(name: "innerTubeSave", text: "The inner tube saves a ball"),
         PlayObjective(name: "ballSaved", text: "The ball save saves a ball"),
         PlayObjective(name: "tilt", text: "Tilt"),
         PlayObjective(name: "skillShot1", text: "Skill shot 1: plunge onto the bumper"),
         PlayObjective(name: "skillShot2", text: "Skill shot 2: plunge into the lane above the mini flipper"),
         PlayObjective(name: "skillShot3", text: "Skill shot 3: the flashing Fish Phone target first"),
         PlayObjective(name: "cameoLit", text: "Light a cameo at the boat"),
         PlayObjective(name: "cameoStarted", text: "Start one of Kevin's cameos"),
         PlayObjective(name: "cameoJackpot", text: "Collect a cameo jackpot at the fin"),
         PlayObjective(name: "cameoBackup", text: "Collect a backup jackpot at the boat"),
         PlayObjective(name: "touristSaved", text: "Save a tourist"),
         PlayObjective(name: "meltdownStarted", text: "Start a Mayor Meltdown (3 tourists at a beach)"),
         PlayObjective(name: "beachClosed", text: "Collect a Mayor Meltdown (close a beach)"),
         PlayObjective(name: "extraBall", text: "Save 8 tourists: extra ball"),
         PlayObjective(name: "stinkLineFull", text: "Fill the Stink Line"),
         PlayObjective(name: "flamingo", text: "Harpoon a flamingo at the fin"),
         PlayObjective(name: "kmbStarted", text: "Start Kevin Multiball"),
         PlayObjective(name: "kmbJackpot", text: "Collect a Kevin jackpot"),
         PlayObjective(name: "flipLock", text: "Flip-lock a ball on the pier flipper"),
         PlayObjective(name: "addABall", text: "Refill the Stink Line in a multiball: add-a-ball"),
         PlayObjective(name: "readyFlamingo", text: "Complete the bank for a ready flamingo (2nd+)"),
         PlayObjective(name: "kmbSuper", text: "Collect a KMB 2 / 3 super jackpot"),
         PlayObjective(name: "taxiStarted", text: "Start Tourist Taxi (all five beaches closed)"),
         PlayObjective(name: "taxiJackpot", text: "Collect a Tourist Taxi jackpot"),
         PlayObjective(name: "taxiSuper", text: "Collect a Tourist Taxi super jackpot"),
         PlayObjective(name: "searchStarted", text: "Start Missing Sunscreen"),
         PlayObjective(name: "searchFinJackpot", text: "Collect a Missing Sunscreen fin jackpot"),
         PlayObjective(name: "searchSharkJackpot", text: "Collect a shark jackpot at the boat"),
         PlayObjective(name: "searchComplete", text: "Finish Missing Sunscreen (five shark jackpots)"),
         PlayObjective(name: "victoryStarted", text: "Earn victory combos (finish a multiball)"),
         PlayObjective(name: "victoryJackpot", text: "Collect a victory combo"),
         PlayObjective(name: "wizardStarted", text: "Start Say Cheese, Kevin!"),
         PlayObjective(name: "wizardHurryUp", text: "Collect a wizard phase hurry-up"),
         PlayObjective(name: "wizardComplete", text: "Finish Say Cheese, Kevin!"),
         // M6 (rules depth)
         PlayObjective(name: "knotLit", text: "Spell S-A-L-T: light Salty's Knot School"),
         PlayObjective(name: "knotTied", text: "Tie a knot (bonus +1X)"),
         PlayObjective(name: "characterCombo", text: "Shoot a character combo"),
         PlayObjective(name: "huntLit", text: "Light a rival shark hunt"),
         PlayObjective(name: "huntStarted", text: "Start a rival shark hunt"),
         PlayObjective(name: "huntFound", text: "Finish a hunt's tasks (shoot the reel)"),
         PlayObjective(name: "huntMultiball", text: "Start a bounty multiball"),
         PlayObjective(name: "advanceBounty", text: "Collect an advance bounty"),
         PlayObjective(name: "sharkCaptured", text: "Capture a rival shark"),
         PlayObjective(name: "celebrationMB", text: "Start a celebration multiball"),
         PlayObjective(name: "contractLit", text: "Light Kevin: The Contract"),
         PlayObjective(name: "contractStarted", text: "Start Kevin: The Contract"),
         PlayObjective(name: "contractCollect", text: "Collect a contract bounty at the harpoon lane"),
         PlayObjective(name: "junkCollected", text: "Collect Beach Junk at the right ramp"),
         PlayObjective(name: "junkSold", text: "Sell all six Beach Junk to Salty"),
         PlayObjective(name: "fishLit", text: "Light the Fish Phone (left bank)"),
         PlayObjective(name: "fishCollected", text: "Collect a Fish Phone award"),
         PlayObjective(name: "nightSearch", text: "Start Night Search"),
         PlayObjective(name: "nightJackpot", text: "Collect a Night Search jackpot"),
         PlayObjective(name: "frenzyStarted", text: "Start a Feeding Frenzy"),
         PlayObjective(name: "frenzyHit", text: "Bank a Feeding Frenzy target"),
         PlayObjective(name: "quickshotLit", text: "Light a quickshot (mini lane)"),
         PlayObjective(name: "quickshot", text: "Collect a quickshot (harpoon lane, then the fin)"),
         PlayObjective(name: "smackLit", text: "Light the Flip-Flop Smack (Fish Phone bank)"),
         PlayObjective(name: "smackUsed", text: "Smack a shot (an inlane, then a shot)"),
         PlayObjective(name: "biscuitStick", text: "Biscuit's stick is thrown (Fish Phone bank)"),
         PlayObjective(name: "biscuitFetch", text: "Biscuit fetches the stick"),
         PlayObjective(name: "shackLit", text: "Light Salty's Shack (wave ramp)"),
         PlayObjective(name: "shackAward", text: "Collect a Salty's Shack award (right ramp)"),
         PlayObjective(name: "festivalStarted", text: "Start the Sandcastle Festival (all five cameos)"),
         PlayObjective(name: "festivalSuper", text: "Collect a Festival super jackpot"),
         PlayObjective(name: "challengeStarted", text: "Start a cameo challenge (after the festival)"),
         PlayObjective(name: "challengeComplete", text: "Complete a cameo challenge"),
         PlayObjective(name: "flipLockRelit", text: "Relight flip-lock with five shots (after Tiger)"),
         PlayObjective(name: "knotRetry", text: "Get a second try at a slipped knot (after Thrash)"),
         PlayObjective(name: "videoMode", text: "Play Revenge of Kevin (the Fish Phone's video award)")]
    }

    /// Flip delays = the middle of each Shot Lab window, 120 Hz (the default pass; the 60 Hz pass now only models the
    /// SKView fallback): left from shotlab-chomp-2026-11-20T23-19-22Z (v21; the left flipper's shots haven't moved
    /// since), right from 2026-11-21T15-13-32Z (v24). Bands of 3+ trials only (the right ramp, reel and loop are 1–2
    /// trial slivers from the cradle). Inlane feeds from shotlab-chomp-inlane-2026-11-21T15-38-42Z, 4 pt bins, 3+.
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = ChompTableLayout.flipperRestAngle
        // M4 v2 (catch probe, build/t7_catchprobe_v2.txt): a 30 pt ball on the held-up flipper settles at (382, 252) —
        // 24–27 pt from the Shot Lab's drop point, on the edge of the robot's 26 pt "caught" test (run 1: ~0 catches).
        // The robot's cradle is where the ball really rests (the Shot Lab's trials also start from there: 1.2 s settle).
        let rightRest = CGPoint(x: 382, y: 252)
        let leftRest = CGPoint(x: ChompTableLayout.mirrorSum - rightRest.x, y: rightRest.y)
        return [PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: ChompTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: false, cradle: leftRest, rightButton: false, upper: false,
                                 shots: PlayLabWindows.shots(table: "Chomp", flipper: "left", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Chomp", flipper: "left", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Chomp", flipper: "left", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Chomp", flipper: "left", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Chomp", flipper: "left", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Chomp", flipper: "left", sixty: true)),
                PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: ChompTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: rightRest, rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "Chomp", flipper: "right", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Chomp", flipper: "right", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Chomp", flipper: "right", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Chomp", flipper: "right", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Chomp", flipper: "right", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Chomp", flipper: "right", sixty: true)),
                // M6 v18: the pier (mini) flipper as a third robot flipper on the right button (Cthulhu's upper-flipper
                // pattern): the held ball rests at (490, 562); its Shot Lab windows reach the wave ramp and harpoon.
                PlayRobotFlipper(name: "pier", pivot: ChompTableLayout.miniFlipperPivot, length: ChompTableLayout.miniFlipperLength,
                                 restAngle: ChompTableLayout.miniFlipperRestAngle, pointsLeft: true,
                                 cradle: CGPoint(x: 490, y: 562), rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "Chomp", flipper: "pier", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Chomp", flipper: "pier", sixty: true))]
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
        mbLaunchesPending = 0; mbSaveUntil = -1; celebrationEndsGameAt = nil   // v17b: no multiball serving between games
        return ["fishPhoneDown": bankDown.filter { $0 }.count, "sharkDown": sharkDown.filter { $0 }.count]
    }

    func playLabStop() {
        game.isRobot = false
    }

    /// Starts the Play Lab (robot players at four skills, 120 Hz, or as the launch arguments say). Menu or a new game
    /// stops it, saving the games played so far.
    /// M5 v6c: the pause card's KMB 2 / KMB 3 buttons — light that Kevin Multiball now (a start shot begins it).
    func debugReadyKMB(_ level: Int) {
        guard !game.isGameOver, !anyMultiball else { return }
        kevin.debugReady(level: level)
        showBanner("DEBUG · \(kevin.title) LIT", hold: true)
    }

    func debugStartPlayLab() {
        shotLab = nil
        stopPlayLab(saving: true)
        isAttractMode = false
        let lab = PlayLab(host: self)
        playLab = lab
        lab.beginGame(now: gameTime)
    }

    /// Everything the robot needs to know this frame, and its buttons and plunger applied.
    /// M5 v5c: the robot's ACTION button (Aaron: "add an action button logic to Play Lab"; in the CHOMP! host, so the
    /// shared PlayLab.swift is untouched). Beginners never press it; intermediates use the inner tube; advanced and
    /// experts also flip-lock in Kevin Multiball:
    /// - inner tube: lit and ready, a floor ball falling down the left outlane will reach the kicker's trigger within
    ///   the 0.6 s armed window → ACTION;
    /// - flip-lock: in the multiball, not used this ball, a floor ball rolling down onto the pier block → hold right
    ///   (up to 1.5 s) so the pier flipper catches it; once it rests at the held spot → ACTION.
    func playLabAction(view: PlayRobotView, skill: PlaySkill, now: TimeInterval) {
        guard skill != .beginner, !nudge.tilted else { pierCatchUntil = -1; return }
        let elapsed = playLab?.elapsed(now: now) ?? now
        let floor = balls.filter { $0.isOnFloor && !isOnPlunger($0) }
        if kickbackLit, !flipLocked, gameTime >= innerTubeReadyAt, gameTime > innerTubeArmedUntil {   // (a press would end a lock)
            for b in floor {
                let p = b.position, vy = b.physicsBody?.velocity.dy ?? 0
                guard p.x < ChompTableLayout.kickbackMaxX, vy < -50 else { continue }
                let toTrigger = p.y - ChompTableLayout.kickbackTriggerY
                if toTrigger > 0, toTrigger < -vy * 0.4 {
                    print(String(format: "LAB: RACTION %.3f innerTube | %.0f %.0f %.0f", elapsed, p.x, p.y, vy))
                    actionPressed()
                    break
                }
            }
        }
        guard skill == .advanced || skill == .expert, anyMultiball, !flipLockUsed, !flipLocked else {
            pierCatchUntil = -1
            return
        }
        if pierCatchUntil < now, floor.contains(where: { b in
            let p = b.position, vy = b.physicsBody?.velocity.dy ?? 0
            return p.x > 470 && p.x < 548 && p.y > 570 && p.y < 720 && vy < 0
        }) {
            pierCatchUntil = now + 1.5
        }
        if pierCatchUntil >= now, miniFlipper?.isPressed == true, floor.contains(where: { b in
            let v = b.physicsBody?.velocity ?? .zero
            return hypot(b.position.x - Self.flipLockSpot.x, b.position.y - Self.flipLockSpot.y) < 24 && hypot(v.dx, v.dy) < 120
        }) {
            print(String(format: "LAB: RACTION %.3f flipLock", elapsed))
            if flipLockAction() { pierCatchUntil = -1 }
        }
        // If all floor balls ended up stacked on the Flip-Locked pier flipper, release Flip-Lock to keep playing.
        if flipLocked, !floor.isEmpty, floor.allSatisfy({ b in
            let v = b.physicsBody?.velocity ?? .zero
            return hypot(b.position.x - Self.flipLockSpot.x, b.position.y - Self.flipLockSpot.y) < 62 && hypot(v.dx, v.dy) < 40
        }) {
            _ = flipLockAction()
        }
    }

    fileprivate func updatePlayLab(_ now: TimeInterval) {
        guard let lab = playLab else { return }
        if game.isGameOver || playLabNextAt != nil {
            if robotLeft || robotRight { robotLeft = false; robotRight = false; updateFlippers() }
            return
        }
        let view = PlayRobotView(now: now, balls: balls.map { b in
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: !b.isOnFloor,
                               isHeld: false, onPlunger: isOnPlunger(b), id: ObjectIdentifier(b).hashValue)
        }, wanted: robotWanted(),
           skillPlunge: skillShotLive ? PlayLabWindows.skillPlunge(table: "Chomp", lane: "skillShot", sixty: lab.robot?.pass == .hz60) : nil)
        runWatchdog(now, lab)
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge { applyNudge(direction) }
        let cmdRight = cmd.right || pierCatchUntil >= now              // a pier catch for a flip-lock holds right
        if cmd.left != robotLeft || cmdRight != robotRight {
            // M4 v6: log each robot press with the lower balls, to match against the report's drains.
            if (cmd.left && !robotLeft) || (cmdRight && !robotRight) {
                let side = cmd.left && !robotLeft ? (cmdRight && !robotRight ? "both" : "left") : "right"
                let lows = view.balls.filter { !$0.onPlunger && $0.position.y < 480 }.map {
                    String(format: "%.0f %.0f %.0f %.0f", $0.position.x, $0.position.y, $0.velocity.dx, $0.velocity.dy)
                }
                print(String(format: "LAB: RFLIP %.3f ", lab.elapsed(now: now)) + side + " | " + lows.joined(separator: " | "))
            }
            robotLeft = cmd.left
            robotRight = cmdRight
            updateFlippers()
        }
        if let power = cmd.plunge, isBallOnPlunger {
            plungerPull = power * ChompTableLayout.plungerMaxPull
            releasePlunger()
        }
    }

    /// A ball off the table, or one that hasn't moved 4 pt in 5 s while not on the plunger or cradled (incl. the pier
    /// flipper held up), is recorded as an incident and served again (no ball lost).
    private func runWatchdog(_ now: TimeInterval, _ lab: PlayLab) {
        let w = ChompTableLayout.worldSize
        for ball in balls {
            let id = ObjectIdentifier(ball)
            let p = ball.position
            if !p.x.isFinite || !p.y.isFinite || p.x < -30 || p.x > w.width + 30 || p.y > w.height + 30 {
                watchdogRescue("offTable", ball, now, lab)
                continue
            }
            if isOnPlunger(ball) || isCradled(ball) || p.y < 0 {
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

    /// A ball resting on a raised flipper (left, right or the pier) is being held on purpose.
    private func isCradled(_ ball: ChompBall) -> Bool {
        let specs = shotLabFlippers
        for (i, pressed) in [leftFlipper.isPressed, rightFlipper.isPressed, miniFlipper.isPressed].enumerated()
            where pressed && i < specs.count {
            // M4 v1 review: the pier's Shot Lab "cradle" (500, 600) is its drop point; a held ball rests at ~(490, 562).
            // During Flip-Lock, a second ball can briefly stack ~30 pt above the first (~500, 591).
            let c = i == 2 ? CGPoint(x: 490, y: 562) : specs[i].cradle
            let radius: CGFloat = (i == 2 && flipLocked) ? 62 : 30
            if hypot(ball.position.x - c.x, ball.position.y - c.y) < radius { return true }
        }
        return false
    }

    private func watchdogRescue(_ kind: String, _ ball: ChompBall, _ now: TimeInterval, _ lab: PlayLab) {
        let p = ball.position
        let x = p.x.isFinite ? Double(p.x) : -1, y = p.y.isFinite ? Double(p.y) : -1
        lab.incident(PlayIncident(kind: kind, x: x.rounded(), y: y.rounded(), upper: !ball.isOnFloor,
                                  time: lab.elapsed(now: now).rounded()))
        watchSpots[ObjectIdentifier(ball)] = nil
        removeBall(ball)
        if balls.isEmpty, nextBallAt == nil { nextBallAt = now + 0.5 }      // served again, no ball lost
        showBanner("WATCHDOG · \(kind == "stuck" ? "STUCK BALL" : "BALL OFF THE TABLE") AT \(Int(x)), \(Int(y))")
    }

    /// The shots the table wants, most wanted first (no lamps until the rules): unlit Fish Phone / shark tower
    /// targets, then the shots in the order a player learns them.
    var playLabGoals: [PlayGoal]? {
        var g: [PlayGoal] = []
        if celebration.active {
            let lit = ChompShot.allCases.filter { celebration.lamp($0) != .off }.map(\.rawValue)
            if !lit.isEmpty { g.append(PlayGoal(name: "celebration", shots: lit)) }
            return g
        }
        if hunts.multiballActive {
            let lit = ChompShot.allCases.filter { hunts.lamp($0) != .off }.map(\.rawValue)
            if !lit.isEmpty { g.append(PlayGoal(name: "huntMultiball", shots: lit)) }
            return g
        }
        if wizard.active {
            if wizard.towerLit != nil { g.append(PlayGoal(name: "wizardTower", shots: ["sharkTower"])) }
            let lit = ChompShot.allCases.filter { wizard.lamp($0) != .off }.map(\.rawValue)
            if !lit.isEmpty { g.append(PlayGoal(name: "wizard", shots: lit)) }
            return g
        }
        if rescue.active {
            let lit = ChompShot.allCases.filter { rescue.lamp($0) != .off }.map(\.rawValue)
            if !lit.isEmpty { g.append(PlayGoal(name: "taxi", shots: lit)) }
            return g
        }
        if search.active {
            if search.phase == .fin && !search.finLit { g.append(PlayGoal(name: "searchLightFin", shots: ["chumBucket"])) }
            let lit = ChompShot.allCases.filter { search.lamp($0) != .off }.map(\.rawValue)
            if !lit.isEmpty { g.append(PlayGoal(name: "search", shots: lit)) }
            return g
        }
        if wizard.lit && canStartWizard { g.append(PlayGoal(name: "startWizard", shots: ["centerRamp"])) }
        if let m = beaches.meltdownShot { g.append(PlayGoal(name: "meltdown", shots: [m.rawValue])) }
        if cameos.isRunning {
            let lit = ChompShot.allCases.filter { cameos.lamp($0) != .off }.map(\.rawValue)
            if !lit.isEmpty { g.append(PlayGoal(name: "cameo", shots: lit)) }
        }
        if !exclusive {
            if kevin.multiballActive {
                let lit = ChompShot.allCases.filter { kevin.lamp($0) != .off }.map(\.rawValue)
                if !lit.isEmpty { g.append(PlayGoal(name: "kmb", shots: lit)) }
            } else {
                let startShots = ChompShot.allCases.filter { kevin.lamp($0) == .start }.map(\.rawValue)
                if !startShots.isEmpty { g.append(PlayGoal(name: "startKmb", shots: startShots)) }
                if kevin.stage == .finUp { g.append(PlayGoal(name: "flamingo", shots: ["fin"])) }
                if kevin.stage == .idle || (kevin.stage == .line && kevin.level < 3) {
                    g.append(PlayGoal(name: "stinkLine", shots: ["chumBucket"]))
                }
            }
        }
        let tourists = ChompShot.beach.filter { (beaches.lit[$0] ?? 0) > 0 }.map(\.rawValue)
        if !tourists.isEmpty { g.append(PlayGoal(name: "tourists", shots: tourists)) }
        if !cameos.isRunning { g.append(PlayGoal(name: "startCameo", shots: ["boat"])) }
        if bankDown.contains(false) { g.append(PlayGoal(name: "fishPhone", shots: ["fishPhone"])) }
        if sharkDown.contains(false) { g.append(PlayGoal(name: "sharkTower", shots: ["sharkTower"])) }
        return g
    }

    private func robotWanted() -> [String] {
        var w: [String] = []
        // M5 v10: TOURIST TAXI's boat / fin, the shark, then the tourists.
        for lamp in [ChompCameos.Lamp.jackpot, .blueFast, .white, .final] {     // v11: + MISSING SUNSCREEN's
            for s in ChompShot.allCases where (rescue.lamp(s) == lamp || search.lamp(s) == lamp || wizard.lamp(s) == lamp)
                && !w.contains(s.rawValue) {
                w.append(s.rawValue)
            }
        }
        if search.active, search.phase == .fin, !search.finLit { w.insert("chumBucket", at: 0) }   // v11: light the fin
        if festival.active {                                              // M6 v13: the closest-to-closing beaches first
            if festival.superLit { w.append("boat") }
            for lamp in [ChompFestival.Lamp.danger, .warn, .safe] {
                for s in ChompShot.beach where festival.lamp(s) == lamp && !w.contains(s.rawValue) { w.append(s.rawValue) }
            }
        }
        // M6 v8: the bounty / contract multiball (final, SHARK!, green), Night Search (super, jackpots)
        for lamp in [ChompHunts.Lamp.final, .shark, .green] {
            for s in ChompShot.allCases where hunts.multiballActive && hunts.lamp(s) == lamp && !w.contains(s.rawValue) { w.append(s.rawValue) }
        }
        for lamp in [ChompFishPhone.Lamp.nightSuper, .night] {
            for s in ChompShot.allCases where fish.lamp(s) == lamp && !w.contains(s.rawValue) { w.append(s.rawValue) }
        }
        if victory.active { for s in ChompShot.beach where !w.contains(s.rawValue) { w.append(s.rawValue) } }   // v12
        // M5 v2: the cameos first — lit shots, then the boat (lights / boosts them).
        for lamp in [ChompCameos.Lamp.jackpot, .final, .blueFast, .blue, .white] {
            for s in ChompShot.allCases where cameos.lamp(s) == lamp && !w.contains(s.rawValue) { w.append(s.rawValue) }
        }
        // M5 v3: a Mayor Meltdown shot first of all, then beaches with tourists waiting.
        if let m = beaches.meltdownShot { w.insert(m.rawValue, at: 0) }
        for s in ChompShot.beach where (beaches.lit[s] ?? 0) > 0 && !w.contains(s.rawValue) { w.append(s.rawValue) }
        // M5 v4: Kevin's lit shots (jackpot, start, red, yellow), the fin for a flamingo, the bucket for the line.
        if wizard.active, wizard.towerLit != nil { w.insert("sharkTower", at: 0) }   // v13b: the Photo Op's lit tower
        if !exclusive {                                                   // v11b / v13b: not during the taxi / search / wizard
            for lamp in [ChompKevin.Lamp.jackpot, .start, .red, .yellow] {
                for s in ChompShot.allCases where kevin.lamp(s) == lamp && !w.contains(s.rawValue) { w.append(s.rawValue) }
            }
            if kevin.stage == .finUp, !w.contains("fin") { w.insert("fin", at: 0) }
            if kevin.stage == .idle || (kevin.stage == .line && kevin.level < 3), !w.contains("chumBucket") { w.append("chumBucket") }
        }
        if !exclusive, !anyMultiball {                                    // M6 v8: rules depth, single-ball play
            if frenzy.active { w.insert("sharkTower", at: 0) }            // the flashing tower targets
            if quick.running { w.insert("fin", at: 0) }                   // M6 v9: the quickshot's fin
            if let st = biscuit.stick, !w.contains(st.rawValue) { w.insert(st.rawValue, at: 0) }   // M6 v11
            else if quick.lit, !w.contains("harpoonGate") { w.append("harpoonGate") }
            if fish.armed { w.insert("fishPhone", at: 0) }                // the flashing bank collects the award
            if let k = knots.nextTarget, !w.contains(k) { w.insert(k, at: 0) }   // the knot's next shot
            if let c = combos.furthest(now: gameTime), !w.contains(c.next) { w.append(c.next) }   // M6 v20
            for s in ChompShot.allCases where (hunts.lamp(s) == .start || fish.lamp(s) == .cast) && !w.contains(s.rawValue) {
                w.append(s.rawValue)                                      // a lit hunt / the reel in; count-ups
            }
            if game.beachJunkLit > 0 || shack.lit, !w.contains("rightRamp") { w.append("rightRamp") }   // M6 v12: + the shack
            if hunts.stage == .hunting, !w.contains("rightRamp") { w.append("rightRamp") }   // ramps count for most hunts
        }
        if !cameos.isRunning, !w.contains("boat") { w.append("boat") }
        if bankDown.contains(false) { w.append("fishPhone") }
        if sharkDown.contains(false) { w.append("sharkTower") }
        playLabLit = Set(w)
        w += ["centerRamp", "boat", "chumBucket", "harpoonGate", "buoy", "fishPhone", "sharkTower"]
        return w
    }

    /// Placeholder banners double as objectives: the first of each per game is what the report shows.
    fileprivate func labObjective(forBanner text: String) {
        guard let lab = playLab else { return }
        let name: String?
        switch text {
        case "FISH PHONE": name = "fishPhoneBank"
        case "SHARK TOWER": name = "sharkTowerSet"
        case "HARPOON LANE": name = "harpoonLane"
        case "INNER TUBE LIT": name = "innerTubeLit"
        case "INNER TUBE SAVE": name = "innerTubeSave"
        case "BALL SAVED": name = "ballSaved"
        case "TILT": name = "tilt"
        case _ where text.hasPrefix("SKILL SHOT 1"): name = "skillShot1"
        case _ where text.hasPrefix("SKILL SHOT 2"): name = "skillShot2"
        case _ where text.hasPrefix("SKILL SHOT 3"): name = "skillShot3"
        case "CAMEO LIT": name = "cameoLit"
        case _ where ChompCameos.Kind.allCases.contains(where: { $0.title == text }): name = "cameoStarted"
        case _ where text.hasPrefix("CAMEO JACKPOT"): name = "cameoJackpot"
        case _ where text.hasPrefix("BACKUP JACKPOT"): name = "cameoBackup"
        case _ where text.hasPrefix("TOURIST SAVED") || text.contains("TOURISTS SAVED"): name = "touristSaved"
        case _ where text.hasPrefix("MAYOR MELTDOWN ·"): name = "meltdownStarted"
        case _ where text.hasPrefix("BEACH CLOSED"): name = "beachClosed"
        case "EXTRA BALL": name = "extraBall"
        case _ where text.hasPrefix("FLIP-LOCK ·"): name = "flipLock"
        case "ADD-A-BALL": name = "addABall"
        case _ where text.hasPrefix("STINK LINE FULL"): name = "stinkLineFull"
        case _ where text.hasPrefix("CHARACTER COMBO"): name = "characterCombo"   // M6 v20
        case _ where text.hasPrefix("FLAMINGO ") && text.contains("/"): name = "flamingo"
        case _ where ChompKevin.titles.contains(text): name = "kmbStarted"
        case _ where text.hasPrefix("SUPER JACKPOT ·") || text.contains("FIN SUPER JACKPOT ·"): name = "kmbSuper"
        case _ where text.hasPrefix("KEVIN JACKPOT") || text.contains(" COMPLETE · ") || text.hasPrefix("CHASE JACKPOT")
            || (text.hasPrefix("BOAT JACKPOT ") && text.dropFirst(13).first?.isNumber == true): name = "kmbJackpot"
        case _ where text.hasPrefix("FLAMINGO READY"): name = "readyFlamingo"
        case _ where text.hasPrefix("TOURIST TAXI · SAVE"): name = "taxiStarted"
        case _ where text.hasPrefix("TAXI JACKPOT") || text.hasPrefix("SHARK CHASED OFF"): name = "taxiJackpot"
        case _ where text.hasPrefix("TAXI SUPER JACKPOT"): name = "taxiSuper"
        case _ where text.hasPrefix("MISSING SUNSCREEN · SHOOT"): name = "searchStarted"
        case _ where text.hasPrefix("FIN JACKPOT "): name = "searchFinJackpot"
        case _ where text.hasPrefix("SHARK JACKPOT "): name = "searchSharkJackpot"
        case _ where text.hasPrefix("SHARK ESCAPED"): name = "searchComplete"
        case _ where text.hasPrefix("VICTORY COMBOS · SHOOT"): name = "victoryStarted"
        case _ where text.hasPrefix("SAY CHEESE, KEVIN! · "): name = "wizardStarted"
        case _ where text.hasPrefix("HURRY-UP ") && text.contains("M ·"): name = "wizardHurryUp"
        case _ where text.hasPrefix("KEVIN SAID CHEESE"): name = "wizardComplete"
        case _ where text.hasPrefix("VICTORY JACKPOT") || text.hasPrefix("VICTORY COMBO "): name = "victoryJackpot"
        // M6 (rules depth)
        case _ where text.hasPrefix(ChompKnots.title + " LIT"): name = "knotLit"
        case _ where text.hasPrefix("KNOT ") && text.contains(" TIED"): name = "knotTied"
        case _ where text.hasPrefix("RIVAL SHARK LIT"): name = "huntLit"
        case _ where text.hasPrefix("BOUNTY · "): name = "huntStarted"
        case _ where text.contains(" FOUND · SHOOT THE REEL"): name = "huntFound"
        case _ where text.hasPrefix("REEL IN ") && text.hasSuffix("-BALL"): name = "huntMultiball"
        case _ where text.hasPrefix("ADVANCE BOUNTY · +"): name = "advanceBounty"
        case _ where text.contains(" CAPTURED · BOUNTY"): name = "sharkCaptured"
        case _ where text.hasPrefix("CELEBRATION MULTIBALL"): name = "celebrationMB"
        case _ where text.hasPrefix(ChompHunts.contractTitle + " LIT"): name = "contractLit"
        case _ where text.hasPrefix(ChompHunts.contractTitle + " · ") && text.hasSuffix("-BALL"): name = "contractStarted"
        case _ where text.hasPrefix("CONTRACT COLLECT"): name = "contractCollect"
        case _ where text.hasPrefix("BEACH JUNK · ") && text.components(separatedBy: " · ").count >= 3: name = "junkCollected"
        case _ where text.hasPrefix("SOLD TO SALTY"): name = "junkSold"
        case _ where text.hasPrefix("FISH PHONE LIT"): name = "fishLit"
        case _ where text.hasPrefix("FISH PHONE COLLECTED"): name = "fishCollected"
        case _ where text.hasPrefix("NIGHT SEARCH · ") && text.contains("-BALL"): name = "nightSearch"
        case _ where text.hasPrefix("NIGHT SEARCH JACKPOT"): name = "nightJackpot"
        case _ where text.hasPrefix("FEEDING FRENZY!"): name = "frenzyStarted"
        case _ where text.hasPrefix("FRENZY ") && text.contains("BANKED"): name = "frenzyHit"
        case _ where text.hasPrefix("QUICKSHOT LIT"): name = "quickshotLit"
        case _ where text.hasPrefix("BISCUIT'S STICK"): name = "biscuitStick"
        case _ where text.hasPrefix("SALTY'S SHACK LIT"): name = "shackLit"
        case _ where text.hasPrefix(ChompFestival.title + " ·"): name = "festivalStarted"
        case _ where text.hasPrefix("FESTIVAL SUPER JACKPOT ·"): name = "festivalSuper"
        case _ where text.hasPrefix("CHALLENGE · "): name = "challengeStarted"
        case _ where text.hasPrefix("CHALLENGE COMPLETE"): name = "challengeComplete"
        case _ where text.hasPrefix("FLIP-LOCK RELIT"): name = "flipLockRelit"
        case _ where text.contains("ONE MORE TRY"): name = "knotRetry"
        case _ where text.hasPrefix("REVENGE OF KEVIN · VIDEO"): name = "videoMode"
        case _ where text.hasPrefix("SALTY'S BAIT, TACKLE & THERAPY"): name = "shackAward"
        case _ where text.hasPrefix("GOOD BOY, BISCUIT!"): name = "biscuitFetch"
        case _ where text.hasPrefix("FLIP-FLOP SMACK ") && text.contains("X LIT"): name = "smackLit"
        case _ where text.hasPrefix("FLIP-FLOP SMACK ") && !text.contains("LIT") && !text.contains("RELIT"): name = "smackUsed"
        case _ where text.hasPrefix("QUICKSHOT ") && text.first(where: { $0.isNumber }) != nil && !text.contains("FIN") && !text.contains("MISSED"): name = "quickshot"
        default: name = nil
        }
        if let name { lab.objective(name, now: gameTime) }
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
        scoreTallyFlush()                                                    // M6 v17: LAB: SCORE <skill> <score> {tally}
        if let data = try? JSONSerialization.data(withJSONObject: scoreTally, options: [.sortedKeys]),
           let json = String(data: data, encoding: .utf8) {
            print("LAB: SCORE \(lab.robot?.skill.rawValue ?? "?") \(game.score) \(json)")
        }
        scoreTally = [:]
        lab.endGame(score: game.score, ballsPlayed: celebrationBallsPlayed   // v17b: a celebration ended it early
                        ?? ChompGameState.ballsPerGame + game.extraBallsEarned - game.ballsLeft + (over ? 0 : 1),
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
#endif

#if DEBUG
// MARK: - M5 v14: the Rules Lab (`-ruleslab chomp -ruleslab-script <name>`, tools: build/t7_ruleslab.sh). Uses
// shared RulesLab.swift via RulesLabHost.
extension ChompTableScene {
    static let rulesScripts: [String: [RulesStep]] = {
        var s: [String: [RulesStep]] = [:]
        // Each cannon shot makes its switch.
        let cal: [(String, String)] = [("waveRamp", "waveRamp"), ("centerRamp", "centerRamp"), ("boat", "boat"), ("reel", "reel"),
                          ("rightRamp", "rightRamp"), ("leftLoop", "leftLoop"), ("harpoonGate", "harpoonGate"),
                          ("fishPhone0", "fishPhone"), ("fishPhone1", "fishPhone"), ("fishPhone2", "fishPhone"),
                          ("chumBucket", "chumBucket"), ("sharkTower0", "sharkTower"), ("sharkTower1", "sharkTower"),
                          ("sharkTower2", "sharkTower"), ("buoy", "buoy"), ("bumper", "bumper"), ("fin", "fin")]
        s["calibrate"] = cal.flatMap { c -> [RulesStep] in [.wait(0.6), .shot(c.0), .expect("event:" + c.1)] }
        // SAY CHEESE, KEVIN! end to end.
        var w: [RulesStep] = [.act("lightWizard"), .expect("SAY CHEESE, KEVIN! LIT"),
                              .shot("centerRamp"), .expect("SAY CHEESE, KEVIN! · SALTY"),
                              .shot("centerRamp"), .expect("BAD DAY 1/6"),
                              .shot("boat"), .expect("BAD DAY 2/6"), .shot("rightRamp"), .expect("BAD DAY 3/6"),
                              .shot("boat"), .expect("BAD DAY 4/6"), .shot("waveRamp"), .expect("BAD DAY 5/6"),
                              .shot("boat"), .expect("HURRY-UP · RIGHT RAMP"),
                              .shot("rightRamp"), .expect("CLASH ON THE CROW'S NEST"),
                              .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("CENTER RAMP LIT"),
                              .shot("centerRamp"), .expect("KEVIN'S UP"),
                              .shot("boat"), .expect("BASH 1/3"), .shot("boat"), .expect("BASH 2/3"),
                              .shot("boat"), .expect("HURRY-UP · LOOP"),
                              .shot("leftLoop"), .expect("THE PHOTO OP")]
        for i in 1...3 {
            w += [.wait(0.5), .shot("fin"), .expect("SNAP \(i)/4"), .shot("towerLit"), .expect("TOWER · HIT THE FIN")]
        }
        w += [.wait(0.5), .shot("fin"), .expect("FINISH HIM"), .shot("boat"), .expect("KEVIN SAID CHEESE")]
        s["wizard"] = w
        // M5 v16: KEEP CHUMMING at the lit center ramp, then a full stink line relights it (KMB 1's line: the first
        // bucket hit starts it, three more fill it).
        // M5 v17: SUPER CELEBRATION — jackpots 250K + 75K each, the super at the boat once two are out, Rescue's bumper perk.
        s["celebration"] = [.markScore, .act("rescuePlayed"), .act("celebration"), .expect("SUPER CELEBRATION · BUMPERS 10M"),
                            .wait(6), .assertBalls(2...6),                // the five extra balls served and frozen first
                            // M6 v20: no exact values — a served ball sometimes scores a jackpot during the wait,
                            // which moves every value one step (flaked 2 of ~6 health runs).
                            .shot("waveRamp"), .expect("CELEBRATION JACKPOT ·"),
                            .shot("centerRamp"), .expect("CELEBRATION JACKPOT ·"),
                            .shot("boat"), .expect("SUPER JACKPOT ·"),
                            .shot("bumper"), .expect("event:bumper"),
                            .shot("leftLoop"), .expect("CELEBRATION JACKPOT"),
                            .assertScoreDelta(1_500_000)]   // jackpots + super jackpot
        // M6 v1: SALTY'S KNOT SCHOOL — SALT lights the right inlane, the inlane starts a knot (a random sequence: the
        // cannon aims at whatever's next), the first knot is +1X this ball, the second +1X for the game, the third slips.
        let salt: [RulesStep] = [.shot("waveRamp"), .shot("waveRamp"), .shot("waveRamp"), .shot("waveRamp"),
                                 .expect("SALTY'S KNOT SCHOOL LIT")]
        let tie: [RulesStep] = [.shot("knotNext"), .shot("knotNext"), .shot("knotNext"), .shot("knotNext")]
        s["knots"] = salt + [.shot("rightInlane"), .expect("KNOT 1 ·")] + tie + [.expect("KNOT 1 TIED"), .expect("bonusX 1+1")]
            + salt + [.shot("rightInlane"), .expect("KNOT 2 ·")] + tie + [.expect("KNOT 2 TIED"), .expect("bonusX 2+1")]
            + salt + [.shot("rightInlane"), .expect("KNOT 3 ·"), .wait(8), .expect("KNOT SLIPPED")]
        // M6 v2: RIVAL SHARKS — the right ramp lights and starts a hunt (the lab picks Mako-Moto), its ramps / bumper /
        // bucket count, the spins are finished by an act, the reel starts the 2-ball bounty multiball; green shots light
        // SHARK!, three boat hits weaken it to the final shot, the reel hooks it, the boat captures it, celebration starts.
        // M6 v3: advance bounty — a reel shot lights the chum bucket, a shark tower target the mini lane; each adds 2.5M.
        s["advance"] = [.shot("rightRamp"), .expect("RIVAL SHARK LIT"), .shot("rightRamp"), .expect("BOUNTY · MAKO-MOTO"),
                        .shot("reel"), .expect("ADVANCE BOUNTY LIT · CHUM BUCKET"),
                        .shot("chumBucket"), .expect("ADVANCE BOUNTY · +2.5M · TOTAL 2.5M"),
                        .shot("sharkTower0"), .expect("ADVANCE BOUNTY LIT · MINI LANE"),
                        .shot("miniLane"), .expect("TOTAL 5M")]
        // M6 v4: KEVIN: THE CONTRACT — all four sharks caught: the right ramp lights it, starts it (no objectives), the reel
        // starts 6 balls; beach shots raise it, three boat hits light the harpoon lane, the harpoon lane collects.
        s["contract"] = [.act("huntCaptureAll"), .shot("rightRamp"), .expect("KEVIN: THE CONTRACT LIT"),
                         .shot("rightRamp"), .expect("KEVIN: THE CONTRACT · SHOOT THE REEL"),
                         .shot("reel"), .expect("KEVIN: THE CONTRACT · 6-BALL"), .wait(6),
                         .shot("waveRamp"), .expect("CONTRACT RAISED · 2M"),
                         .shot("boat"), .expect("KEVIN 1/3"), .shot("boat"), .expect("KEVIN 2/3"),
                         .shot("boat"), .expect("HARPOON LANE LIT"), .shot("harpoonGate"), .expect("CONTRACT COLLECT")]
        // M6 v5: BEACH JUNK — seven lit: six right ramps collect the pieces in cycle order, the seventh sells all six to Salty.
        s["junk"] = [.act("junkLit7"),
                     .shot("rightRamp"), .expect("BEACH JUNK · BIRD-WATCHING BINOCULARS"),
                     .shot("rightRamp"), .expect("BEACH JUNK · SNORKEL"),
                     .shot("rightRamp"), .expect("BEACH JUNK · FITNESS TRACKER"),
                     .shot("rightRamp"), .expect("BEACH JUNK · POOL NOODLE"),
                     .shot("rightRamp"), .expect("BEACH JUNK · DOG CRATE"),
                     .shot("rightRamp"), .expect("ALL SIX FOUND"),
                     .shot("rightRamp"), .expect("SOLD TO SALTY · 375M")]
        // M6 v6: FISH PHONE — three bank hits light it, the mini lane arms it, a bank target collects (Super Buoys first);
        // four more hits, the Super Inner Tube at the buoy; then Night Search's first jackpot.
        s["fishphone"] = [.shot("fishPhone0"), .expect("FISH PHONE 1/3"), .shot("fishPhone1"), .expect("FISH PHONE 2/3"),
                          .shot("fishPhone2"), .expect("FISH PHONE LIT"),
                          .shot("miniLane"), .expect("HIT A FLASHING TARGET"),        // the cannon's ball may clip the bumper (it picks)
                          .shot("fishPhone0"), .expect("FISH PHONE COLLECTED"),
                          .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .shot("fishPhone0"),
                          .expect("FISH PHONE LIT"),
                          .shot("miniLane"), .expect("HIT A FLASHING TARGET"),
                          .act("fishPickTube"), .shot("fishPhone1"), .expect("FISH PHONE COLLECTED · SUPER INNER TUBE"),
                          .shot("buoy"), .expect("SUPER INNER TUBE · 10M"),
                          .act("fishNight"), .expect("NIGHT SEARCH · 2-BALL"), .wait(3),
                          .shot("waveRamp"), .expect("NIGHT SEARCH JACKPOT 1")]
        // M6 v7: FEEDING FRENZY — two shark tower sets start it; flashing targets bank 1x, then 2x; it times out.
        s["frenzy"] = [.shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .expect("FEEDING FRENZY 1/2"),
                       .wait(1), .shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .expect("FEEDING FRENZY!"),
                       .shot("sharkTower0"), .expect("BANKED"), .shot("centerRamp"), .shot("sharkTower1"), .expect("BANKED"),
                       .wait(16), .expect("FEEDING FRENZY OVER")]
        // M6 v9: QUICKSHOTS — the mini lane lights the harpoon lane; harpoon lane then the fin = quickshot 1 (3M, Beach Junk
        // lit); the second pays 2x; three = an extra ball.
        s["quickshot"] = [.shot("miniLane"), .expect("QUICKSHOT LIT"), .shot("harpoonGate"), .expect("QUICKSHOT · HIT THE FIN"),
                          .shot("fin"), .expect("QUICKSHOT 1 · 3M"),
                          .shot("miniLane"), .expect("QUICKSHOT LIT"), .shot("harpoonGate"), .expect("2X"),
                          .shot("fin"), .expect("QUICKSHOT 2 · 6M"),
                          .shot("miniLane"), .expect("QUICKSHOT LIT"), .shot("harpoonGate"), .expect("3X"),
                          .shot("fin"), .expect("EXTRA BALL")]
        // M6 v10: FLIP-FLOP SMACK — the Fish Phone bank lights it at the left inlane, the inlane arms it, the next shot is 2x.
        s["smack"] = [.shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("FLIP-FLOP SMACK 2X LIT"),
                      .shot("leftInlane"), .expect("SMACK 2X · NEXT SHOT"),
                      .shot("centerRamp"), .expect("FLIP-FLOP SMACK 2X · CENTER RAMP")]
        // M6 v11: BISCUIT — a bank completion throws the stick; fetching it pays 5M and the first award (+1x smack);
        // the second fetch pays 10M and lights Beach Junk.
        s["biscuit"] = [.act("biscuitWave"), .shot("waveRamp"), .expect("GOOD BOY, BISCUIT! · 5M · +1X FLIP-FLOP SMACK"),
                        .act("biscuitWave"), .shot("waveRamp"), .expect("GOOD BOY, BISCUIT! · 10M · BEACH JUNK LIT"),
                        .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("BISCUIT'S STICK")]
        // M6 v12: SALTY'S SHACK — a wave ramp lights it; with no hunt lit the right ramp's award lights one; lit again, the
        // next right ramp gives another award (and the hunt stays lit for the ramp after).
        s["shack"] = [.shot("waveRamp"), .expect("SALTY'S SHACK LIT"),
                      .shot("rightRamp"), .expect("SALTY'S BAIT, TACKLE & THERAPY · RIVAL SHARK LIT"),
                      .shot("waveRamp"), .expect("SALTY'S SHACK LIT"),
                      .shot("rightRamp"), .expect("SALTY'S BAIT, TACKLE & THERAPY ·")]
        // M6 v13: SANDCASTLE FESTIVAL — qualified, the center ramp starts it; beach shots and the bank are fireworks; the 25th
        // lights the boat's super; the harpoon lane resets the timers; left alone every beach closes and it ends.
        s["festival"] = [.act("festivalQualify"), .shot("centerRamp"), .expect("SANDCASTLE FESTIVAL FIREWORKS · KEEP"),
                         .shot("waveRamp"), .expect("FIREWORK 1"), .shot("leftLoop"), .expect("FIREWORK 2"),
                         .shot("fishPhone0"), .expect("FIREWORK 3"),
                         .act("festivalFireworks24"), .shot("rightRamp"), .expect("FESTIVAL SUPER JACKPOT LIT"),
                         .shot("boat"), .expect("FESTIVAL SUPER JACKPOT ·"),
                         .shot("harpoonGate"), .expect("FESTIVAL TIMERS RESET"),
                         .wait(36), .expect("FESTIVAL OVER")]
        // M6 v14: ENCOUNTER CHALLENGES — after the festival: the boat lights one, a beach shot starts it (2x, 30 s); Kiddie
        // Pool Incident (the reel): three reel awards finish it → the reel's shot multiplier 2X.
        s["challenge"] = [.act("openChallenges"), .shot("boat"), .expect("CAMEO CHALLENGE LIT"),
                          .shot("reel"), .expect("CHALLENGE · KIDDIE POOL INCIDENT · 2X"),
                          .shot("reel"), .shot("reel"), .shot("reel"), .expect("CHALLENGE COMPLETE ·")]
        // M6 v20: CHARACTER COMBOS — loop → right ramp → center ramp (Grandma) 5M; wave ramp → harpoon lane (Biscuit)
        // 10M; each first one +250K to the beaches' hurry-ups.
        s["combos"] = [.wait(0.4), .shot("leftLoop"), .shot("rightRamp"), .expect("event:rightRamp"), .shot("centerRamp"),
                       .expect("GRANDMA'S MIDNIGHT DIP · 5M"),
                       .shot("waveRamp"), .shot("harpoonGate"), .expect("BISCUIT'S BIG ESCAPE · 10M"),
                       // M6 v21: all seven, each value +5M, then the beaches' bonus (7 × 250K)
                       .shot("rightRamp"), .expect("event:rightRamp"), .shot("centerRamp"), .shot("reel"), .expect("event:reel"), .shot("harpoonGate"), .expect("FINCH ON A RAFT · 15M"),
                       .shot("centerRamp"), .shot("rightRamp"), .expect("event:rightRamp"), .shot("leftLoop"), .expect("THE CHIEF'S FLOATIES · 20M"),
                       .shot("centerRamp"), .shot("rightRamp"), .expect("event:rightRamp"), .shot("chumBucket"), .expect("THE GOAT · 25M"),
                       .shot("reel"), .expect("event:reel"), .shot("harpoonGate"), .shot("buoy"), .expect("THE MAYOR'S PHOTO OP · 30M"),
                       .shot("reel"), .expect("event:reel"), .shot("harpoonGate"), .shot("boat"), .expect("SALTY'S TALL TALE · 35M"),
                       .act("check:comboBonus1750K"), .expect("CHECK comboBonus1750K OK"),
                       // too slow: more than 5 s between steps
                       .shot("reel"), .expect("event:reel"), .wait(5.5), .shot("harpoonGate"), .shot("buoy"), .forbid("PHOTO OP", 2)]
        // M6 v22: CAMEOS — each of the five from its start shot to the fin jackpot (or a backup), boosts, a time-out.
        let next10: [RulesStep] = Array(repeating: .shot("cameoNext"), count: 10)
        s["cameoSkinny"] = [.wait(0.4), .shot("boat"), .expect("CAMEO LIT"), .shot("leftLoop"), .expect("SKINNY DIP PANIC"),
                            .act("cameoHoldRove")] + next10
            + [.act("check:cameoJackpotLit"), .expect("CHECK cameoJackpotLit OK"), .shot("fin"), .expect("CAMEO JACKPOT")]
        s["cameoFlamingo"] = [.wait(0.4), .shot("boat"), .expect("CAMEO LIT"), .shot("waveRamp"), .expect("FLAMINGO FLOAT STAMPEDE")]
            + next10 + next10
            + [.act("check:cameoJackpotLit"), .expect("CHECK cameoJackpotLit OK"),
               .wait(17), .expect("FIN MISSED · BACKUP AT THE BOAT"), .shot("boat"), .expect("BACKUP JACKPOT")]
        s["cameoScars"] = [.wait(0.4), .shot("boat"), .expect("CAMEO LIT"), .shot("centerRamp"), .expect("SCAR COMPARISON NIGHT"),
                           .shot("sharkTower0"), .act("check:scars3750K"), .expect("CHECK scars3750K OK")] + next10
            + [.act("check:cameoJackpotLit"), .expect("CHECK cameoJackpotLit OK"),
               .act("expireBallSave"), .drain, .expect("BACKUP AT THE BOAT")]
        s["cameoPond"] = [.wait(0.4), .shot("boat"), .expect("CAMEO LIT"), .shot("reel"), .expect("KIDDIE POOL INCIDENT"),
                          .shot("waveRamp"), .shot("reel"), .expect("REEL AWARD 2.1M"),
                          .shot("harpoonGate"), .expect("HARPOONED · 2.1M"),
                          .shot("reel"), .shot("reel"), .expect("KIDDIE POOL INCIDENT DONE")]
        s["cameoRaft"] = [.wait(0.4), .shot("boat"), .expect("CAMEO LIT"), .shot("rightRamp"), .expect("POOL NOODLE RAFT"),
                          // (wave ramp to raise the fin: a 2nd right ramp would open the rival shark card instead)
                          .shot("waveRamp"), .shot("centerRamp"), .shot("fin"), .expect("FIN AWARD 10M"),
                          .shot("waveRamp"), .shot("harpoonGate"), .shot("fin"), .expect("FIN AWARD 28M"),
                          .shot("waveRamp"), .shot("leftLoop"), .shot("fin"), .expect("FIN AWARD 27M"),
                          .expect("POOL NOODLE RAFT DONE")]
        s["cameoBoostTime"] = [.wait(0.4), .shot("boat"), .expect("CAMEO LIT"), .shot("centerRamp"), .expect("SCAR COMPARISON NIGHT"),
                               .shot("boat"), .expect("BOOST · +15 SECONDS"), .shot("boat"), .expect("BOOST · 5M + BEACH JUNK"),
                               .shot("boat"), .expect("BOOST · 2X SCORING"),
                               .wait(62), .expect("SCAR COMPARISON NIGHT · TIME")]
        // M6 v22: KEVIN MULTIBALL 1–3 in full, and a later (ready barrel) flamingo.
        let red3: [RulesStep] = [.shot("kevinRed"), .shot("kevinRed"), .shot("kevinRed")]
        s["kmb1Full"] = [.wait(0.4), .act("kmb1"), .shot("centerRamp"), .expect("REEL HIM IN-ISH!"), .wait(2.5)]
            + red3 + [.expect("JACKPOT LIT"), .shot("kevinRed"), .expect("JACKPOT 2X"), .shot("kevinRed"), .expect("JACKPOT 3X"),
                      .shot("kevinRed"), .expect("JACKPOT 3X"), .shot("kevinJackpot"), .expect("KEVIN JACKPOT 1")]
            + red3 + [.shot("kevinJackpot"), .expect("KEVIN JACKPOT 2")] + red3 + [.shot("kevinJackpot"), .expect("KEVIN JACKPOT 3")]
            + red3 + [.shot("kevinJackpot"), .expect("KEVIN JACKPOT 4")]
            + red3 + [.shot("kevinJackpot"), .expect("REEL HIM IN-ISH! COMPLETE")]
            + [.shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .expect("ADD-A-BALL"),
               .act("mbToOne"), .expect("REEL HIM IN-ISH! OVER"), .act("check:kevinLevel2"), .expect("CHECK kevinLevel2 OK")]
        s["kmb2Full"] = [.wait(0.4), .act("kmb2"), .shot("centerRamp"), .expect("THE CHASE"), .wait(2.5),
                         .act("kevinSwitches:25"), .expect("JACKPOTS LIT"),
                         .shot("kevinJackpot"), .expect("CHASE JACKPOT"), .shot("kevinJackpot"), .shot("kevinJackpot"),
                         .shot("kevinJackpot"), .shot("kevinJackpot"), .expect("THE CHASE (IS ON, SORT OF) COMPLETE"),
                         .act("kevinSwitches:90"), .expect("BOAT SUPER JACKPOT LIT"),
                         .shot("boat"), .expect("SUPER JACKPOT · 20M"), .wait(11), .expect("SUPER JACKPOT OVER")]
        s["kmb3Full"] = [.wait(0.4), .act("kmb3"), .shot("centerRamp"), .expect("DOG CRATE DIVE"), .wait(2.5),
                         .shot("kevinRed"), .expect("BOAT JACKPOT ·"), .shot("boat"), .expect("BOAT JACKPOT 1 ·"),
                         .wait(31), .expect("BOAT JACKPOT TIMED OUT · AGAIN"),
                         .shot("boat"), .expect("BOAT JACKPOT 2 ·"), .shot("boat"), .expect("FIN SUPER LIT"),
                         .shot("fin"), .expect("DOG CRATE DIVE COMPLETE · FIN SUPER JACKPOT · 50M"),
                         .shot("fin"), .expect("FIN SUPER JACKPOT · 100M")]
        s["kevinBarrel"] = [.wait(0.4), .act("kevinLevel2"), .act("kevinHoldArrows"),
                            .shot("chumBucket"), .shot("chumBucket"), .expect("STINK LINE · CHASE THE RED ARROWS"),
                            .shot("kevinRed"), .act("check:kevinLine1"), .expect("CHECK kevinLine1 OK"),
                            .shot("chumBucket"), .shot("chumBucket"), .expect("READY FLAMINGO AT THE FISH PHONE"),
                            .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("FLAMINGO READY"),
                            .shot("leftLoop"), .expect("FIN UP · HIT IT"), .shot("fin"), .expect("FLAMINGO 1/2")]
        // M6 v22: TOURIST TAXI in full — the shark eats one, a 1X/2X/3X run at one beach, chasing the shark off, the bank
        // spotting it, add-a-ball, all 15 → the boat → fin supers that rise, the supers' time-out → victory combos.
        let taxiAll: [RulesStep] = Array(repeating: .shot("taxiAny"), count: 16)
        s["taxiFull"] = [.wait(0.4), .shot("centerRamp"), .wait(1.6), .act("taxi"), .expect("TOURIST TAXI"), .wait(3),
                         .wait(9), .expect("TOURIST EATEN AT THE"),
                         .shot("taxiWhite"), .expect("TAXI JACKPOT 1X"),
                         .shot("taxiShark"), .expect("SHARK CHASED OFF"),
                         .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("SHARK CHASED OFF"),
                         .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"),
                         .shot("chumBucket"), .expect("ADD-A-BALL")]
            + taxiAll + [.act("check:taxiBoat"), .expect("CHECK taxiBoat OK"),
                         .shot("boat"), .expect("SUPER JACKPOTS · HIT THE FIN"),
                         .shot("fin"), .expect("TAXI SUPER JACKPOT · 10M"), .shot("fin"), .expect("TAXI SUPER JACKPOT · 12M"),
                         .wait(31), .expect("SUPER JACKPOTS OVER"), .expect("VICTORY")]
        // M6 v22: MISSING SUNSCREEN in full — orange arrows (multiplier, add-a-ball), the bucket and the tower set light the
        // fin, five fin jackpots, five shark jackpots → complete → victory; then the shark phase timing out and a drain-out.
        s["searchFull"] = [.wait(0.4), .shot("centerRamp"), .wait(1.6), .act("search"), .expect("MISSING SUNSCREEN"), .wait(3),
                           .shot("leftLoop"), .expect("SHARK MULTIPLIER 2X"), .shot("waveRamp"), .shot("centerRamp"), .shot("reel"),
                           .shot("rightRamp"), .expect("ADD-A-BALL"),
                           .shot("chumBucket"), .expect("CHUM IN · FIN LIT"), .shot("fin"), .expect("FIN JACKPOT 1 · 5M"),
                           .shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .expect("SHARK TOWER · FIN LIT"),
                           .shot("fin"), .expect("FIN JACKPOT 2 · 7M"),
                           .shot("chumBucket"), .shot("fin"), .shot("chumBucket"), .shot("fin"),
                           .shot("chumBucket"), .shot("fin"), .expect("SHARK SPOTTED · SHOOT THE BOAT"),
                           .shot("boat"), .expect("SHARK JACKPOT 1"), .shot("boat"), .shot("boat"), .shot("boat"),
                           .shot("boat"), .expect("MISSING SUNSCREEN COMPLETE"), .expect("VICTORY")]
        s["searchTimeout"] = [.wait(0.4), .shot("centerRamp"), .wait(1.6), .act("search"), .expect("MISSING SUNSCREEN"), .wait(3),
                              .act("searchToShark"), .wait(61), .expect("THE SHARK GOT AWAY"),
                              .act("mbToOne"), .expect("MISSING SUNSCREEN OVER"), .expect("VICTORY")]
        // M6 v22: the choice — the 2nd wave plays the other multiball (both played after two waves)
        s["choiceAlternate"] = [.wait(0.4), .shot("centerRamp"), .wait(1.6), .act("allBeaches"), .wait(4),
                                .act("mbToOne"), .wait(2), .act("allBeaches"), .wait(4),
                                .act("check:bothPlayed"), .expect("CHECK bothPlayed OK")]
        // M6 v22: victory combos chaining; the wizard failing and relighting; the celebration's Search perk and massive super
        s["victoryChain"] = [.wait(0.4), .shot("centerRamp"), .wait(1.6), .act("victory"), .expect("VICTORY"),
                             .shot("leftLoop"), .expect("VICTORY JACKPOT"), .shot("waveRamp"), .expect("VICTORY COMBO 2")]
        s["wizardFail"] = [.act("lightWizard"), .expect("SAY CHEESE, KEVIN! LIT"), .shot("centerRamp"), .expect("SAY CHEESE, KEVIN! ·"),
                           .wait(61), .expect("KEVIN GOT AWAY"),
                           .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"),
                           .expect("SAY CHEESE, KEVIN! RELIT")]
        s["celebrationPerks"] = [.markScore, .act("searchPlayed"), .act("celebration"), .expect("JACKPOTS STAY LIT"), .wait(6),
                                 .shot("leftLoop"), .expect("CELEBRATION JACKPOT"), .shot("leftLoop"), .expect("CELEBRATION JACKPOT")]
        s["celebrationMassive"] = [.markScore, .act("celebration"), .expect("SUPER CELEBRATION"), .wait(6),
                                   .shot("leftLoop"), .shot("waveRamp"), .shot("centerRamp"), .shot("reel"), .shot("rightRamp"),
                                   .expect("MASSIVE SUPER JACKPOT LIT"), .shot("boat"), .expect("MASSIVE SUPER JACKPOT ·")]
        // M6 v22 batch 4: skill shot refusals; Beach Junk pieces, darts, keep; Fish Phone awards and Night Search; the
        // shack's awards; the smack's harpoon relight; quickshot miss; frenzy rounds; festival worn out / reopen; video; tube.
        s["skillRefusals"] = [.act("armSkill1"), .act("skillPeakHigh"), .shot("bumper"), .forbid("SKILL SHOT 1", 1.5),
                              .act("armSkill1"), .shot("centerRamp"), .shot("bumper"), .forbid("SKILL SHOT", 1.5),
                              .act("armSkill1"), .shot("bumper"), .expect("SKILL SHOT 1 · 5M"),
                              .act("check:saveBonus5"), .expect("CHECK saveBonus5 OK")]
        // (each collect names its piece first: the Rules Lab's held flippers can cycle the flashing piece)
        s["junkPieces"] = [.wait(0.4), .act("junkLit7"), .act("junkFlash:binoculars"), .shot("rightRamp"), .expect("BIRD-WATCHING BINOCULARS"),
                           .shot("sharkTower0"), .act("check:twoTourists"), .expect("CHECK twoTourists OK"),
                           .act("junkFlash:snorkel"), .shot("rightRamp"), .expect("SNORKEL"), .act("expireBallSave"), .drain, .expect("BALL SAVED"), .wait(1.5),
                           .act("junkFlash:tracker"), .shot("rightRamp"), .expect("FITNESS TRACKER"),
                           .shot("chumBucket"), .act("check:kevinLine1"), .expect("CHECK kevinLine1 OK"),
                           .act("junkFlash:noodle"), .shot("rightRamp"), .expect("POOL NOODLE"),
                           .act("junkFlash:crate"), .shot("rightRamp"), .expect("DOG CRATE"),
                           .shot("fin"), .expect("DOG CRATE · BALL SAVE ARMED"),
                           .act("expireBallSave"), .drain, .expect("DOG CRATE SAVE"), .wait(1.5),
                           .act("kmb1"), .shot("centerRamp"), .expect("REEL HIM IN-ISH!"), .wait(2.5),
                           .act("mbToOne"), .expect("POOL NOODLE · ONE MORE BALL")]
        s["junkDarts"] = [.wait(0.4), .act("junkLit7"), .act("junkFlash:darts"), .shot("rightRamp"), .expect("LAWN DARTS"),
                          .shot("rightRamp"), .expect("BOUNTY · MAKO-MOTO"), .shot("waveRamp"), .expect("RAMPS 1")]
        s["junkKeep"] = [.wait(0.4), .act("junkLit7"), .act("junkAll"), .act("junkKeep"), .shot("rightRamp"),
                         .expect("KEEPING THE JUNK · 15M")]
        s["fishAwards"] = [.wait(0.4), .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("FISH PHONE LIT"),
                           .shot("bumper"), .expect("FISH PHONE ·"),
                           .shot("miniLane"), .expect("HIT A FLASHING TARGET"), .shot("centerRamp"), .expect("FISH PHONE CANCELLED"),
                           .shot("miniLane"), .expect("HIT A FLASHING TARGET"),
                           .act("fishPick:buoys"), .shot("fishPhone1"), .expect("SUPER BUOYS · SLINGS FROM 100K"),
                           .shot("slingL"), .expect("event:sling"),        // parked at once, so nothing else breaks the chain
                           .shot("slingL"), .expect("SUPER BUOYS · 2X"),
                           .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .shot("fishPhone0"), .expect("FISH PHONE LIT"),
                           .shot("miniLane"), .expect("HIT A FLASHING TARGET"),
                           .act("fishPick:cast"), .shot("fishPhone1"), .expect("CAST 'N' CATCH · CENTER & RIGHT RAMPS"),
                           .wait(2), .shot("centerRamp"), .expect("CAST 'N' CATCH · CENTER RAMP ·"),
                           .act("fishAllButNight"), .act("fishNight"), .expect("ALL FIVE · SUPER CAST 'N' CATCH LIT"), .wait(3),
                           .shot("leftLoop"), .shot("waveRamp"), .shot("centerRamp"), .shot("reel"), .expect("BEACH JUNK LIT"),
                           .shot("rightRamp"), .shot("leftLoop"), .shot("waveRamp"), .shot("centerRamp"),
                           .expect("SHARK SUPER JACKPOTS · THE BOAT"),
                           .shot("boat"), .expect("NIGHT SEARCH SUPER JACKPOT")]
        let shackVisit: (String, String, String?) -> [RulesStep] = { pick, title, check in
            [.shot("waveRamp"), .expect("SALTY'S SHACK LIT"), .act("shackPick:" + pick), .shot("rightRamp"), .expect(title)]
                + (check.map { [.act("check:" + $0), .expect("CHECK \($0) OK")] } ?? [])
        }
        s["shackAwards"] = [.wait(0.4), .shot("waveRamp"), .expect("SALTY'S SHACK LIT"), .shot("rightRamp"), .expect("RIVAL SHARK LIT")]
            // (the knot before the 4th wave ramp: four wave ramps spell SALT and light the knot school themselves)
            + shackVisit("tourists", "TOURISTS ON THE BEACH", nil) + shackVisit("knot", "· KNOT SCHOOL LIT", "knotLit")
            + shackVisit("fishPhone", "· FISH PHONE LIT", "fishLit")
            + shackVisit("junk", "· BEACH JUNK LIT", "junkLit") + shackVisit("maxQuickshot", "QUICKSHOT 7X", "quick7")
            + shackVisit("tube", "· INNER TUBE LIT", "tubeLit")
            + shackVisit("bonus5M", "+5M BONUS", "bonus5M") + shackVisit("bonusX", "+1X BONUS", "bonusX1")
            + shackVisit("points5M", "THERAPY · 5M", nil)
        s["smackRelight"] = [.wait(0.4), .act("smackPerm2"), .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),
                             .expect("FLIP-FLOP SMACK 4X LIT"), .shot("leftInlane"), .expect("SMACK 4X · NEXT SHOT"),
                             .shot("centerRamp"), .expect("FLIP-FLOP SMACK 4X"), .shot("harpoonGate"), .expect("FLIP-FLOP SMACK RELIT")]
        s["quickMiss"] = [.shot("miniLane"), .expect("QUICKSHOT LIT"), .shot("harpoonGate"), .expect("QUICKSHOT · HIT THE FIN"),
                          .wait(7), .expect("QUICKSHOT MISSED · BACK TO 1X")]
        s["frenzyMore"] = [.shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .expect("FEEDING FRENZY 1/2"),
                           .wait(1), .shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .expect("FEEDING FRENZY!"),
                           .shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .shot("sharkTower0"),
                           .act("check:frenzyRound1"), .expect("CHECK frenzyRound1 OK"),
                           .wait(21), .expect("FEEDING FRENZY OVER"),
                           .shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"), .expect("FEEDING FRENZY 1/5")]
        s["festivalMore"] = [.act("festivalQualify"), .shot("centerRamp"), .expect("SANDCASTLE FESTIVAL FIREWORKS · KEEP"),
                             .shot("leftLoop"), .shot("leftLoop"), .shot("leftLoop"), .shot("leftLoop"), .expect("WORN OUT"),
                             .shot("waveRamp"), .expect("FIREWORK"),                     // another beach: the loop counts again
                             .wait(23), .expect("CLOSED"),
                             .act("festivalFireworks24"), .shot("fishPhone0"), .expect("FESTIVAL SUPER JACKPOT LIT"),
                             .shot("boat"), .expect("REOPENED")]
        s["videoAward"] = [.wait(0.4), .act("videoEnd"),
                           .expect("REVENGE OF KEVIN · VIDEO 1234"), .expect("EXTRA BALL"),
                           .act("check:extraBallEarned"), .expect("CHECK extraBallEarned OK")]
        s["tubeSaves"] = [.wait(0.4), .shot("buoy"), .shot("buoy"), .expect("INNER TUBE LIT"),
                          .act("outlaneDeep"), .action, .expect("INNER TUBE SAVE"),                  // the first save's grace
                          .act("check:tubeWindow05"), .expect("CHECK tubeWindow05 OK"), .wait(2.5),
                          .shot("buoy"), .shot("buoy"), .expect("INNER TUBE LIT"), .wait(2.5),
                          .act("outlaneDeep"), .action, .forbid("INNER TUBE SAVE", 1),               // later: too deep
                          .wait(2.5), .act("outlaneTrigger"), .action, .expect("INNER TUBE SAVE")]
        // M6 v21: no combos in a multiball
        s["combosMultiball"] = [.act("taxi"), .expect("TOURIST TAXI"), .wait(1.5),
                                .shot("leftLoop"), .shot("rightRamp"), .shot("centerRamp"), .forbid("GRANDMA", 2)]
        // M6 v21: the other three sharks' tasks; Thrash gets away and is hunted again (half the tasks)
        // (Hank caught first, so the revisit's bounty — × captured, one less than a first try's — is told apart: 10M, not 20M)
        s["huntThrash"] = [.act("hankCaptured"), .act("huntPick:thrash"), .shot("rightRamp"), .expect("RIVAL SHARK LIT"),
                           .shot("rightRamp"), .expect("BOUNTY · THRASH"),
                           .shot("waveRamp"), .shot("centerRamp"), .shot("waveRamp"), .shot("centerRamp"),
                           .shot("waveRamp"), .shot("centerRamp"), .expect("RAMPS DONE"),
                           .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),   // (a target can count twice: no DONE check)
                           .shot("boat"), .shot("boat"), .shot("boat"), .shot("boat"), .shot("boat"), .expect("BOAT DONE"),
                           .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"),
                           .expect("THRASH FOUND"), .shot("reel"), .expect("REEL IN THRASH!"), .wait(3),
                           .act("mbToOne"), .expect("THRASH GOT AWAY"),
                           .shot("rightRamp"), .expect("BOUNTY · THRASH (AGAIN)"),
                           // v22: the revisit to the capture — no first-try reward this time
                           .shot("waveRamp"), .shot("centerRamp"), .shot("waveRamp"), .shot("centerRamp"),
                           .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),
                           .shot("boat"), .shot("boat"), .shot("boat"),
                           .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"),   // (FOUND can come early: extra shots)
                           .shot("reel"), .expect("REEL IN THRASH!"), .wait(3),
                           .shot("waveRamp"), .expect("SHARK! LIT"), .shot("boat"), .expect("%"),
                           .shot("centerRamp"), .expect("SHARK! LIT"), .shot("boat"), .expect("%"),
                           .shot("rightRamp"), .expect("SHARK! LIT"), .shot("boat"), .expect("%"),
                           .shot("leftLoop"), .expect("SHARK! LIT"), .shot("boat"), .expect("FINAL SHOT"),
                           .shot("reel"), .expect("HOOKED"), .shot("boat"), .expect("THRASH CAPTURED · BOUNTY 10M"),
                           .act("check:smackNone"), .expect("CHECK smackNone OK")]
        s["huntHank"] = [.act("huntPick:hank"), .shot("rightRamp"), .expect("RIVAL SHARK LIT"),
                         .shot("rightRamp"), .expect("BOUNTY · HANK HAMMERHEAD"), .act("huntSpins"),
                         .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),
                         .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),   // (a target can count twice: no DONE check)
                         .shot("bumper"), .shot("bumper"), .shot("bumper"), .shot("bumper"), .expect("BUMPER DONE"),
                         .shot("miniLane"), .shot("miniLane"), .shot("miniLane"),   // the cannon's ball can clip the bumper first
                         .act("huntStatus"), .expect("HANK HAMMERHEAD FOUND")]
        s["huntTiger"] = [.act("huntPick:tiger"), .shot("rightRamp"), .expect("RIVAL SHARK LIT"),
                          .shot("rightRamp"), .expect("BOUNTY · TIGER"),
                          .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),
                          .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"),   // (a target can count twice: no DONE check)
                          .shot("bumper"), .shot("bumper"), .shot("bumper"), .shot("bumper"), .shot("bumper"),
                          .shot("miniLane"), .shot("miniLane"), .shot("miniLane"), .shot("miniLane"),
                          .shot("boat"), .shot("boat"), .shot("boat"), .shot("boat"), .shot("boat"),
                          .shot("boat"), .shot("boat"), .shot("boat"), .shot("boat"), .shot("boat"),
                          .expect("TIGER FOUND")]
        // M6 v21: Hank's rewards (the left flipper picks the Fish Phone award; boosts kept through the reset);
        // Thrash's 2x while flip-locked in a multiball; without Hank the boosts go with the reset.
        s["rewardsHank"] = [.act("hankCaptured"), .wait(0.3),
                            .shot("fishPhone0"), .shot("fishPhone1"), .shot("fishPhone2"), .expect("FISH PHONE LIT"),
                            .act("hankPick"), .expect("FISH PHONE ·"),
                            .act("beachBoost"), .act("beachFifth"), .expect("ALL BEACHES CLOSED"),
                            .act("check:boostKept"), .expect("CHECK boostKept OK")]
        s["beachReset"] = [.wait(0.3), .act("beachBoost"), .act("beachFifth"), .expect("ALL BEACHES CLOSED"),
                           .act("check:boostCleared"), .expect("CHECK boostCleared OK")]
        s["rewardsThrash"] = [.wait(0.4), .shot("centerRamp"), .wait(1.6), .act("thrashCaptured"), .act("taxi"), .expect("TOURIST TAXI"), .wait(1.5),
                              .act("placeOnPier"), .action, .expect("FLIP-LOCK · 20s"), .wait(0.2),
                              .act("check:lockBoost2"), .expect("CHECK lockBoost2 OK"),
                              .action, .expect("FLIP-LOCK OFF"), .wait(0.2),
                              .act("check:lockBoost1"), .expect("CHECK lockBoost1 OK")]
        // M6 v21: tourists → Mayor Meltdown → BEACH CLOSED (real shots); the next one runs out; 8 saved → extra ball
        s["meltdown"] = [.wait(0.4),
                         .shot("sharkTower0"), .shot("beachLit"), .shot("sharkTower0"), .shot("beachLit"),
                         .shot("sharkTower0"), .shot("beachLit"), .shot("sharkTower0"), .shot("beachLit"),
                         .shot("sharkTower0"), .shot("beachLit"), .expect("MAYOR MELTDOWN ·"),
                         .shot("sharkTower0"), .expect("TOURIST AT THE CENTER RAMP"),   // v22: the full beaches' last tourist waits
                         .shot("beachLit"), .expect("BEACH CLOSED ·"),
                         .shot("sharkTower0"), .shot("beachLit"), .expect("MAYOR MELTDOWN ·"),
                         .wait(21), .expect("MAYOR MELTDOWN OVER"),
                         .shot("sharkTower0"), .shot("beachLit"), .shot("sharkTower0"), .shot("beachLit"),
                         .expect("EXTRA BALL")]
        // M6 v15: the captured sharks' rewards — Thrash: a slipped knot gets one more try; Tiger: five shots relight flip-lock.
        s["rewards"] = [.act("thrashCaptured"),
                        .shot("waveRamp"), .shot("waveRamp"), .shot("waveRamp"), .shot("waveRamp"), .expect("SALTY'S KNOT SCHOOL LIT"),
                        .shot("rightInlane"), .expect("KNOT 1 ·"), .shot("knotNext"), .wait(13),
                        .expect("ONE MORE TRY"), .shot("rightInlane"), .expect("KNOT 1 ·"),
                        .act("tigerCaptured"), .act("taxi"), .expect("TOURIST TAXI"), .wait(1.5),
                        .act("placeOnPier"), .action, .expect("FLIP-LOCK · 20s"), .action, .expect("FLIP-LOCK OFF"),
                        .shot("centerRamp"), .shot("leftLoop"), .shot("centerRamp"), .shot("leftLoop"), .shot("centerRamp"),
                        .expect("FLIP-LOCK RELIT")]
        // M6 v16: REVENGE OF KEVIN — the table waits 30 s of video, then pays 3000 × the video score.
        s["video"] = [.act("videoStart"), .expect("REVENGE OF KEVIN · VIDEO")]
        s["hunt"] = [.shot("rightRamp"), .expect("RIVAL SHARK LIT"), .shot("rightRamp"), .expect("BOUNTY · MAKO-MOTO"),
                     .shot("waveRamp"), .expect("RAMPS 2"), .shot("centerRamp"), .expect("RAMPS 1"),
                     .shot("rightRamp"), .expect("RAMPS DONE"),
                     .shot("bumper"), .expect("BUMPER DONE"), .shot("chumBucket"), .shot("chumBucket"), .expect("BUCKET DONE"),
                     .act("huntSpins"), .expect("MAKO-MOTO FOUND"), .shot("reel"), .expect("REEL IN MAKO-MOTO!"),
                     .wait(3),
                     .shot("waveRamp"), .expect("SHARK! LIT"), .shot("boat"), .expect("MAKO-MOTO 65%"),
                     .shot("centerRamp"), .expect("SHARK! LIT"), .shot("boat"), .expect("%"),
                     .shot("rightRamp"), .expect("SHARK! LIT"), .shot("boat"), .expect("%"),        // it regains 2 %/s
                     .shot("leftLoop"), .expect("SHARK! LIT"), .shot("boat"), .expect("FINAL SHOT"),
                     .shot("reel"), .expect("HOOKED"), .shot("boat"), .expect("MAKO-MOTO CAPTURED · BOUNTY"),
                     .expect("CELEBRATION MULTIBALL"), .shot("waveRamp"), .expect("CELEBRATION JACKPOT"),
                     .act("check:junkLit"), .expect("CHECK junkLit OK")]   // v22: a first-try Mako lights Beach Junk
        s["chumming"] = [.act("lightWizard"), .expect("SAY CHEESE, KEVIN! LIT"), .act("keepChumming"),
                         .shot("centerRamp"), .expect("KEEP CHUMMING"),
                         .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"),
                         .expect("SAY CHEESE, KEVIN! RELIT"),
                         .shot("centerRamp"), .expect("SAY CHEESE, KEVIN! · SALTY")]
        s["cameo"] = [.markScore, .shot("boat"), .expect("CAMEO LIT"),
                      .shot("boat"), .expect("event:boat"), .assertScoreDelta(5_000_000)]
        s["kmb"] = [.markScore,
                    .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"), .shot("chumBucket"),
                    .expect("STINK LINE FULL"),
                    .shot("centerRamp"), .wait(0.5),
                    .shot("fin"), .expect("FLAMINGO 1/1 · KEVIN MULTIBALL LIT"),
                    .shot("centerRamp"), .expect("REEL HIM IN-ISH!"),
                    .wait(2.5), .assertBalls(2...4), .assertFlag("multiball", true),
                    .assertScoreDelta(3_000_000)]   // M6 v19: stink line 250K + 50K a step, flamingo 1M (was 5M)
        s["taxi"] = [.markScore, .wait(0.4), .shot("centerRamp"), .wait(1.6),
                     .act("taxi"), .expect("TOURIST TAXI"),
                     .wait(3.0), .assertBalls(2...4), .assertFlag("multiball", true), .assertFlag("exclusive", true)]
        s["search"] = [.markScore, .wait(0.4), .shot("centerRamp"), .wait(1.6),
                       .act("search"), .expect("MISSING SUNSCREEN"),
                       .wait(3.0), .assertBalls(2...4), .assertFlag("multiball", true), .assertFlag("exclusive", true)]
        s["skillShots"] = [.markScore, .act("armSkill1"), .shot("bumper"), .expect("SKILL SHOT 1 · 5M"),
                           .wait(1.6), .act("armSkill2"), .shot("miniLane"), .expect("SKILL SHOT 2 · 10M"),
                           .wait(1.6), .act("armSkill3"), .shot("fishPhone1"), .expect("SKILL SHOT 3 · 15M"),
                           .assertScoreDelta(30_000_000)]
        s["touristsAndFlipLock"] = [.wait(0.4),
                                    .shot("sharkTower0"), .shot("sharkTower1"), .shot("sharkTower2"),
                                    .shot("beachLit"), .expect("TOURIST"),
                                    .act("taxi"), .expect("TOURIST TAXI"), .wait(1.5),
                                    .act("placeOnPier"), .action, .expect("FLIP-LOCK · 20s")]
        s["victoryAndBonus"] = [.markScore, .wait(0.4), .shot("centerRamp"), .expect("event:centerRamp"),
                                .act("victory"), .expect("VICTORY"),
                                .act("expireBallSave"), .drain, .wait(1.5),
                                .assertScoreDelta(750_000)]
        s["innerTubeAndTilt"] = [.wait(0.4), .shot("buoy"), .expect("INNER TUBE · HIT THE BUOY AGAIN"),
                                 .shot("buoy"), .expect("INNER TUBE LIT"), .assertFlag("kickbackLit", true),
                                 .action, .drain, .expect("BALL SAVED"),
                                 .wait(1.2), .shot("centerRamp"),
                                 .nudge(.left), .nudge(.right), .nudge(.up),
                                 .expect("TILT"), .assertFlag("tilted", true)]
        return s
    }()

    /// The cannon: where a fresh ball starts and how fast it goes for each named shot.
    func rulesCannon(_ name: String) -> (CGPoint, CGVector)? {
        func at(_ c: CGPoint, normal n: CGVector, back: CGFloat = 60, speed: CGFloat = 1500) -> (CGPoint, CGVector) {
            (CGPoint(x: c.x + n.dx * back, y: c.y + n.dy * back), CGVector(dx: -n.dx * speed, dy: -n.dy * speed))
        }
        switch name {
        case "waveRamp": return (CGPoint(x: ChompTableLayout.waveMouth.x, y: 930), CGVector(dx: 0, dy: 2200))
        case "centerRamp": return (CGPoint(x: ChompTableLayout.centerMouth.x, y: 930), CGVector(dx: 0, dy: 2200))
        case "boat": return (CGPoint(x: ChompTableLayout.boatMouth.x, y: 935), CGVector(dx: 0, dy: 2000))   // above the fin's slot
        case "reel": return (CGPoint(x: 455, y: 950), CGVector(dx: 0, dy: 2200))
        case "rightRamp": return (CGPoint(x: 528, y: 983), CGVector(dx: 1022, dy: 2575))     // the drop probe's proven line
        case "leftLoop": return (CGPoint(x: 88, y: 990), CGVector(dx: -250, dy: 1400))       // the drop probe's loop ball
        case "harpoonGate": return (CGPoint(x: 100, y: 880), CGVector(dx: -1500, dy: 0))
        case "fishPhone0", "fishPhone1", "fishPhone2":
            let i = Int(String(name.last!))!, a = ChompTableLayout.bankNormalDegrees * .pi / 180
            return at(ChompTableLayout.bankCenters[i], normal: CGVector(dx: cos(a), dy: sin(a)))
        case "chumBucket": return (CGPoint(x: ChompTableLayout.chumBucketCentre.x, y: 880), CGVector(dx: 0, dy: 1500))
        case "sharkTower0", "sharkTower1", "sharkTower2", "towerLit":
            let i = name == "towerLit" ? (wizard.towerLit ?? 0) : Int(String(name.last!))!
            let a = ChompTableLayout.sharkTargetAngles[i]
            return at(ChompTableLayout.sharkTargetCentres[i], normal: CGVector(dx: sin(a), dy: -cos(a)))
        case "buoy":
            let a = ChompTableLayout.buoyFacingDegrees * .pi / 180
            return at(ChompTableLayout.buoyCenter, normal: CGVector(dx: cos(a), dy: sin(a)))
        case "bumper": return (CGPoint(x: ChompTableLayout.bumperCenter.x, y: ChompTableLayout.bumperCenter.y + 64),
                               CGVector(dx: 0, dy: -1200))                  // from above (the buoy sits below-left)
        case "miniLane":
            let c = ChompTableLayout.miniLaneSwitch
            // M6 v8: (530, 662) overlapped the bumper (29 pt apart, 37 needed) — the bumper or the lane fired first by luck
            return (CGPoint(x: c.x + 1, y: c.y - 5), CGVector(dx: 0, dy: -800))
        case "beachLit":
            let s = beaches.meltdownShot ?? ChompShot.beach.first { (beaches.lit[$0] ?? 0) > 0 }
            return s.flatMap { rulesCannon($0.rawValue) }
        case "leftInlane":                                          // M6 v10: rolls down over the left inlane switch
            return (CGPoint(x: ChompTableLayout.laneRolloverXs[1], y: ChompTableLayout.laneRolloverY + 70), CGVector(dx: 0, dy: -400))
        case "rightInlane":                                         // M6 v1: rolls down over the right inlane switch
            return (CGPoint(x: ChompTableLayout.laneRolloverXs[2], y: ChompTableLayout.laneRolloverY + 70), CGVector(dx: 0, dy: -400))
        case "knotNext":
            guard let n = knots.nextTarget else { return nil }
            return rulesCannon(n)
        case "kevinRed", "kevinJackpot":                            // M6 v22: Kevin's lit red / jackpot shot
            guard let n = kevin.debugShot(name == "kevinRed" ? .red : .jackpot) else { return nil }
            return rulesCannon(n == .fishPhone ? "fishPhone1" : n.rawValue)
        case "taxiAny", "taxiWhite":                                // M6 v22: TOURIST TAXI's shark (any) or a white shot
            guard rescue.active, rescue.phase == .rescue else { return nil }
            let open = ChompShot.beach.filter { (rescue.waiting[$0] ?? 0) > 0 }
            let pick = name == "taxiAny" ? (rescue.sharkShot.flatMap { open.contains($0) ? $0 : nil } ?? open.first)
                                         : open.first { $0 != rescue.sharkShot }
            return pick.flatMap { rulesCannon($0.rawValue) }
        case "slingL":                                              // M6 v22: onto the left sling's face
            return (CGPoint(x: 200, y: 420), CGVector(dx: -500, dy: -450))
        case "taxiShark":
            guard let s = rescue.sharkShot, (rescue.waiting[s] ?? 0) > 0 else { return nil }
            return rulesCannon(s.rawValue)
        case "cameoNext":                                           // M6 v22: the running cameo's next lit shot
            guard let n = cameos.debugNextShot else { return nil }
            return rulesCannon(n == .fishPhone ? "fishPhone1" : n.rawValue)
        case "fin":
            guard let f = fin else { return nil }
            return (CGPoint(x: f.position.x, y: f.position.y - 70), CGVector(dx: 0, dy: 1500))
        default: return nil
        }
    }

    func debugStartRulesLab(_ script: String) {
        guard let lab = RulesLab.make(host: self, scripts: Self.rulesScripts, requested: script) else { exit(1) }
        rulesLab = lab
    }

    /// A fresh ball at `p` with velocity `v` in place of `old` (or added); keeps the served-ball link for the skill shot.
    private func rulesPlaceBall(replacing old: ChompBall?, at p: CGPoint, velocity v: CGVector) {
        let wasServed = old != nil && servedBall === old
        if let old { removeBall(old) }
        let ball = ChompBall(at: p)
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = v
        if wasServed { servedBall = ball }
    }

    /// The parked spots: the right cradle (right held), the left cradle (left held), the pier flipper.
    private func rulesPark() {
        let spots = [CGPoint(x: 382, y: 252), CGPoint(x: 186, y: 252), CGPoint(x: 490, y: 562)]
        for (i, b) in balls.enumerated() where !isOnPlunger(b) {
            if i < spots.count {
                rulesPlaceBall(replacing: b, at: spots[i], velocity: .zero)
            } else if b.physicsBody?.isDynamic == true {
                // M5 v17: more balls than cradles (SUPER CELEBRATION's six): frozen above the table so they still count
                // as balls in play but can't cross the cannon's lines.
                b.position = CGPoint(x: 120 + CGFloat(i) * 40, y: ChompTableLayout.worldSize.height - 20)
                b.physicsBody?.velocity = .zero
                b.physicsBody?.isDynamic = false
            }
        }
    }

    func rulesLog(_ entry: String) { rulesLab?.log(entry) }

    func updateRulesLab(_ now: TimeInterval) {
        rulesLab?.update(now: now)
    }
}

extension ChompTableScene: RulesLabHost {
    var rulesLabBallCount: Int { balls.count }
    var rulesLabScore: Int { game.score }
    var rulesLabMultiplier: Int { game.multiplier }
    var rulesLabFlags: Set<String> {
        var f: Set<String> = []
        if ballSaveNow { f.insert("ballSave") }
        if kickbackLit { f.insert("kickbackLit") }
        if anyMultiball { f.insert("multiball") }
        if exclusive { f.insert("exclusive") }
        if wizard.lit { f.insert("wizardLit") }
        if wizard.active { f.insert("wizardActive") }
        if celebration.active { f.insert("celebrationActive") }
        if flipLocked { f.insert("flipLocked") }
        if hunts.multiballActive { f.insert("huntMultiball") }
        if knots.lit { f.insert("knotLit") }
        if nudge.tilted { f.insert("tilted") }
        if game.isGameOver { f.insert("gameOver") }
        return f
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: !$0.isOnFloor, isHeld: false, onPlunger: isOnPlunger($0),
                               id: ObjectIdentifier($0).hashValue)
        }
    }
    func rulesLabPlunge(power: CGFloat) -> Bool {
        guard isBallOnPlunger else { return false }
        plungerPull = power * ChompTableLayout.plungerMaxPull
        releasePlunger()
        return true
    }
    func rulesLabDrain() {
        for b in balls {
            b.setLayer(.floor)
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 284, y: -ChompTableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabAction() { actionPressed() }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    func rulesLabResetForNextScript() {
        rulesKeepChumming = false
        newGame()
    }
    var rulesLabIsFinUp: Bool { fin?.isUp == true }
    var rulesLabFinDebugInfo: String {
        let fp = fin?.position ?? .zero
        let near = balls.map { String(format: "(%.0f,%.0f %@)", $0.position.x, $0.position.y, $0.isOnFloor ? "floor" : "ramp") }
        return "wanted \(String(describing: wizard.finWanted)), fin at (\(Int(fp.x)), \(Int(fp.y))), balls \(near.joined(separator: " "))"
    }
    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? { rulesCannon(name) }
    func rulesLabShouldSkipShot(_ name: String) -> Bool {
        (name == "knotNext" && knots.nextTarget == nil) || (name == "cameoNext" && cameos.debugNextShot == nil)   // M6 v22
            || (name == "taxiAny" && !(rescue.active && rescue.phase == .rescue))
    }
    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let ball = balls.first(where: { !isOnPlunger($0) }) ?? balls.first
        if let arm = rulesArmSkill {                                      // M6 v8: arm now — nothing can use it up first
            rulesArmSkill = nil
            launchedAt = gameTime; skillShotLive = true
            if arm == "armSkill1" { skillPeakY = 0 }
            if arm == "armSkill3" { skillTarget = 1 }
            if rulesSkillPeakHigh { rulesSkillPeakHigh = false; skillPeakY = 900 }   // M6 v22
        }
        rulesPlaceBall(replacing: ball, at: point, velocity: velocity)
        return true
    }
    func rulesLabParkBalls() { rulesPark() }
    func rulesLabSetHold(_ hold: Bool) {
        if rulesHold != hold { rulesHold = hold; updateFlippers() }
    }
    /// M6 v21: named state checks for the Rules Lab (`.act("check:<name>")`, then `.expect("CHECK <name> OK")`).
    private func rulesCheck(_ n: String) -> Bool? {
        switch n {
        case "comboBonus1750K": return beaches.comboBonus == 1_750_000
        case "lockBoost2": return game.lockBoost == 2
        case "lockBoost1": return game.lockBoost == 1
        case "boostKept": return (beaches.boost[.waveRamp] ?? 0) > 0
        case "boostCleared": return beaches.boost.isEmpty
        case "cameoJackpotLit": return cameos.jackpotUntil != nil
        case "kevinLine1": return kevin.debugLineCount == 1
        case "kevinLevel2": return kevin.level == 2
        case "taxiBoat": return rescue.phase == .boat
        case "bothPlayed": return rescuePlayed && searchPlayed
        case "twoTourists": return beaches.lit.values.reduce(0, +) == 2
        case "junkLit": return game.beachJunkLit >= 1
        case "fishLit": return fish.lit
        case "quick7": return quick.mult == 7
        case "knotLit": return knots.lit || knots.running   // (the right ramp's wire can roll the lit inlane at once)
        case "tubeLit": return kickbackLit
        case "bonus5M": return game.ballBonus >= 5_000_000
        case "bonusX1": return game.ballBonusX >= 1
        case "extraBallEarned": return game.extraBallsEarned >= 1
        case "saveBonus5": return ballSaveBonus == 5
        case "tubeWindow05": return abs(innerTubeArmSeconds - 0.5) < 0.001
        case "smackNone": return game.smackBonus == 0
        case "frenzyRound1": return frenzy.debugHits == 1
        case "scars3750K": return cameos.debugScarValue == 3_750_000
        default: return nil
        }
    }

    func rulesLabAct(_ a: String) {
        switch a {
        case "lightWizard": debugLightWizard()
        case "taxi": debugStartRescue()
        case "search": debugStartSearch()
        case "victory": debugStartVictory()
        case "allBeaches": debugAllBeachesClosed()
        case "kmb1", "kmb2", "kmb3": debugReadyKMB(Int(String(a.last!))!)
        case "keepChumming": rulesKeepChumming = true                       // M5 v16
        case "huntSpins": applyHunts(hunts.debugFinishSpins())              // M6 v2
        case "huntCaptureAll": hunts.debugCaptureAll()                      // M6 v4
        case "junkLit7": game.beachJunkLit = 7                               // M6 v5
        case "fishNight": applyFish(fish.debugStartNight())                  // M6 v6
        case "biscuitWave": biscuit.debugThrow(.waveRamp)                    // M6 v11: the stick at a known shot
        case "festivalQualify": festival.debugQualified = true               // M6 v13
        case "festivalFireworks24": festival.debugFireworks(24)              // M6 v13
        case "openChallenges": cameos.debugOpenChallenges()                  // M6 v14
        case "thrashCaptured": hunts.debugCapture(.thrash)                   // M6 v15
        case "videoStart": startVideo()                                      // M6 v16
        case "tigerCaptured": hunts.debugCapture(.tiger)                     // M6 v15
        case "fishPickTube": fish.debugPick(.superTube)                      // M6 v6b
        case "celebration":
            if let b = plungerBall { rulesPlaceBall(replacing: b, at: CGPoint(x: 382, y: 252), velocity: .zero) }
            debugStartCelebration()                         // M5 v17
        case "searchPlayed": searchPlayed = true                            // M5 v17: the perk, for a script
        case "rescuePlayed": rescuePlayed = true
        case "armSkill1", "armSkill2", "armSkill3": rulesArmSkill = a          // M6 v8: armed as the next shot fires
        case "placeOnPier":
            if let b = balls.first { rulesPlaceBall(replacing: b, at: Self.flipLockSpot, velocity: .zero) }
        case "expireBallSave": ballSaveUsed = true; launchedAt = gameTime - 30
        // M6 v21: branch coverage
        case _ where a.hasPrefix("huntPick:"):
            let n = String(a.dropFirst(9))
            rulesHuntPick = ChompHunts.Shark.allCases.first { "\($0)" == n }
        case "hankCaptured": hunts.debugCapture(.hank)
        case "cameoHoldRove": cameos.debugHoldRove = true
        case "kevinHoldArrows": kevin.debugHoldArrows = true
        case "kevinLevel2": kevin.debugLevelIdle(2)
        case "searchToShark": search.debugToShark()
        // M6 v22: batch 4
        case "junkKeep": rulesJunkKeep = true
        case "junkAll": junk.debugFindAll()
        case _ where a.hasPrefix("junkFlash:"):                     // the piece the next right ramp collects
            let n = String(a.dropFirst(10))
            if let p = ChompJunk.Piece.allCases.first(where: { "\($0)" == n }) { junk.debugFlash(p) }
        case "skillPeakHigh": rulesSkillPeakHigh = true
        case "smackPerm2": game.smackBonus = 2
        case "videoEnd":                                   // start and end at once (the Rules Lab waits out a running video)
            startVideo(); video?.debugEnd(score: 1234, extraBall: true)
        case "fishAllButNight": fish.debugCollectAllBut(.nightSearch)
        case "fishPick:buoys": fish.debugPick(.superBuoys)
        case "fishPick:cast": fish.debugPick(.castCatch)
        case _ where a.hasPrefix("shackPick:"):
            let n = String(a.dropFirst(10))
            shack.debugPick = ChompShack.Award.allCases.first { "\($0)" == n }
        case "outlaneDeep", "outlaneTrigger":                      // a ball falling down the left outlane
            if let b = balls.first {
                rulesPlaceBall(replacing: b, at: CGPoint(x: 40, y: a == "outlaneDeep" ? 150 : 220), velocity: CGVector(dx: 0, dy: -150))
            }
        case _ where a.hasPrefix("kevinSwitches:"):                 // The Chase counts every switch: n at once
            for _ in 0..<(Int(a.dropFirst(14)) ?? 0) { applyKevin(kevin.switchHit()) }
        case "huntStatus": rulesLog("HUNT " + (hunts.statusText() ?? "-"))
        case "hankPick": if hunts.flipperPicksFish { applyFish(fish.flipperPick()) }   // the left flipper's pick (Hank)
        case "mbToOne":                                     // the multiball drains to one ball, no save
            mbLaunchesPending = 0; mbSaveUntil = -1
            for b in balls.dropFirst() { removeBall(b) }
        case "beachBoost": beaches.debugBoost(.waveRamp, 1_000_000)
        case "beachFifth": applyBeaches(beaches.debugFifthClose())
        case _ where a.hasPrefix("check:"):                 // logs "CHECK <name> OK|FAIL" for an .expect
            let n = String(a.dropFirst(6))
            let ok = rulesCheck(n)
            rulesLog("CHECK \(n) " + (ok == true ? "OK" : ok == false ? "FAIL" : "UNKNOWN"))
        default: print("RULES unknown act \(a)")
        }
    }
}
#endif
