import SpriteKit
import UIKit
import CoreGraphics
import Foundation

/// The full grey-box table (milestone 4): walls, flippers (two main + the upper one), plunger
/// and one-way launch gate, both ramps, the lower table (inlanes, outlanes, slingshots,
/// kickback), the top (orbit, diverter, U-F-O lanes, saucer bumpers), both scoops and the
/// fighter bank, seen through a Flying, Wide or Top-Down camera.
///
/// Milestone 5: any number of balls can be in play. Each `Ball` carries its own state (layer,
/// ramp, scoop hold); every system below loops over `balls`. A ball is only lost when the
/// last one in play drains.
///
/// The scene uses .resizeFill, so `size` is the view in points and the camera
/// decides which part of the world is on screen.
final class TableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    private let game: GameState
    private let settings: GameSettings
    private let cameraRig = CameraRig()
    /// iPad (2026-11-02, as Cthulhu's 10-26): a blurred, darkened copy of the table art beside the table on wide screens.
    private let backdrop = TableBackdrop(imageNamed: "playfield")
    /// Table text that grows with the camera zoom (M10 v5).
    private let tableLabels = TableLabels()
    private var buildTag: SKLabelNode?
    /// When two balls came to rest together at an inlane's bend (true: the right one), see `freeInlaneJams`.
    private var inlaneStillSince: [Bool: TimeInterval] = [:]
    /// Balls lying still behind the fighter targets, and since when (`freeFighterBank`).
    private var fighterBankRests: [ObjectIdentifier: TimeInterval] = [:]
    /// M10 v9 (Aaron: the tag was hard to read over the GREY INVASION art): a dark box behind it.
    private var buildTagBack: SKShapeNode?
    /// M10 v3: the tag's text is redrawn at most 4 times a second (a label re-renders on every text change).
    private var buildTagAt: TimeInterval = 0
    /// Frame-rate counter for the debug tag (M10 round 3): real frames counted between tag updates,
    /// the longest single frame in that window, and the lowest frame rate seen this game.
    private var fpsWindowStart: CFTimeInterval = 0
    private var fpsLastFrame: CFTimeInterval = 0
    private var fpsFrames = 0
    private var fpsWorstGap: CFTimeInterval = 0
    private var fpsShown = 0
    private var fpsWorstShown = 0
    private var fpsLow = 0
    #if DEBUG
    /// Shot Lab robot (M10 v12, debug builds): measures shot timing windows with the real physics.
    private var shotLab: ShotLab?
    /// The lab's own clock: table time, which runs at the pass speed (lab.physicsSpeed) while it aims (M10 v13–v14).
    private var shotLabTime: TimeInterval = 0
    /// Plan 2 round 16a: the `bankdown` scenario — the fighter bank is dropped at every trial's reset.
    private var shotLabBankDown = false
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
    private var rulesMarkedBalls = 0             // ballsLeft at the last .act("markBalls")
    #endif
    private var lastStep: CGFloat = 0
    /// Every ball in play (milestone 5). Per-ball state lives on `Ball`.
    private var balls: [Ball] = []
    /// The ball most recently put on the plunger; the launch gate follows this one.
    private var servedBall: Ball?
    private lazy var wallKeeper = TableWallKeeper(outerWall: TableLayout.outerWall, rightApron: TableLayout.rightApron,
                                                  laneFloorY: TableLayout.laneFloorY, drainY: TableLayout.drainEdgeY,
                                                  ballRadius: TableLayout.ballRadius, restitution: TableLayout.railRestitution)
    private var offTable: [ObjectIdentifier: TimeInterval] = [:]     // since when each ball has been off the table

    private var ramps: [Ramp] = []               // Tractor Beam (right), Defense Cannon (left)
    private var scoops: [Scoop] = []             // Hangar, Abduction
    private var abductionScoop: Scoop?
    private var tractorBeam: Ramp?

    // Lamps (milestone 6)
    private let lamps = LampController()
    /// Darkens the whole screen for a moment on a drain ("general illumination" dip).
    private let dimmer = SKSpriteNode(color: .black, size: CGSize(width: 10, height: 10))

    /// The menu's attract mode (M6 round 2): physics stopped, whole-table camera, lamp chase.
    /// The scene keeps running (unlike a pause) so the lamps can animate behind the menu.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            #if DEBUG
            if isAttractMode { shotLab = nil }        // Menu stops the Shot Lab
            if isAttractMode { stopPlayLab(saving: true) }   // and the Play Lab (saving the games so far)
            #endif
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode {
                releaseAllControls()
                lamps.play(.attract, at: gameTime)
            } else {
                lamps.stopShow()
            }
            refreshCamera()
        }
    }
    private var shipsDown = 0                    // drop targets hit this ball, for the Ships Down ladder
    // End-of-ball bonus (M7 round 5): ships × 1,000 + ramps × 500, × the multiplier
    private var shipsThisBall = 0                // uncapped (the ladder shows 10)
    private var rampsThisBall = 0
    private var bonusStart: TimeInterval?        // counting while set; the next ball waits for it
    private var bonusBase = 0
    private var bonusMultiplier = 1

    // Rules (milestone 7 round 1)
    private var launchedAt: TimeInterval?        // when the served ball left the plunger
    private var shieldsUsed = false              // Shields Up saves once per player ball
    private var skillLane: Int?                  // index into rollovers with the pulsing ring
    private var lastShotAt: TimeInterval?        // last ramp or orbit made, for combos
    private var bannerClearAt: TimeInterval?
    private let campaign = Campaign()            // waves (M7 round 2)
    private let invaders = InvaderLayer()        // M8 art round 4: scouts, abductor, Mothership (visual only)
    private let sound = SoundPlayer()            // M9 round 2: sound effects
    private var outlaneSaveLit = false           // right outlane save, lit by clearing a wave (M7 v5)

    // Ball lock + multiball (milestone 5 round 2)
    private var lockedBalls = 0                  // balls abducted so far toward multiball
    private var multiballActive = false
    private var mothershipMultiball = false       // M7 round 4: this multiball is the Mothership finale
    private var releaseScoop: Scoop?              // where multiball balls come out (Abduction or Hangar)
    private var multiballSaveUntil: TimeInterval = 0   // drained balls come back until then
    private var bumpers: [Bumper] = []            // the Mothership's shield generators, by index
    /// Abduction multiball (locks + Tractor Beam jackpot), as opposed to the Mothership's.
    private var abductionMultiball: Bool { multiballActive && !mothershipMultiball }
    private var pendingReleases = 0              // locked balls still to come out of the scoop
    private var nextReleaseAt: TimeInterval = 0
    private let bigHaptic = Haptic(style: .heavy)

    // Fighter bank (milestone 4 round 4a)
    private var dropTargets: [DropTarget] = []
    private var pendingDrops: [DropTarget] = []   // hit in a contact callback, dropped in update
    private var bankResetAt: TimeInterval?
    private let rampHaptic = Haptic(style: .medium)

    // Lower table (milestone 4 round 1)
    private var slingshots: [Slingshot] = []
    private var kickbackLit = false
    private let hitHaptic = Haptic(style: .medium)

    // Top of the table (milestone 4 round 2)
    private var rollovers: [Rollover] = []
    private var lanesResetAt: TimeInterval?       // set while the completed lanes blink
    private var orbitDiverter: SKShapeNode!
    private var leftFlipper: Flipper!
    private var rightFlipper: Flipper!
    private var upperFlipper: Flipper!            // right side, on the right button
    /// Improve mode (2026-10-26): the flip-spot coach marks on the resting lower flippers (Settings.improveOn).
    private var coach: FlipCoach?
    /// Improve mode: the drain replay (a lost ball's last stretch, with its way out), and the camera pull-back for it.
    private var drainReplay: DrainReplay?
    private var replayCameraUntil: TimeInterval = 0
    /// Improve mode: this game's made shots by name (the shot meter on the pause card), counted while Improve is on.
    private var shotCounts: [String: Int] = [:]
    private var coachSixty = false
    private var coachRateStreak = 0
    private var plunger: SKShapeNode!
    private var gate: SKShapeNode!
    private var gateClosed = false
    private var isBuilt = false
    /// iPad pacing (2026-10-26): the SKRenderer host's view, the touch surface when `view` is nil (TableSKView).
    weak var hostView: UIView?

    // Input
    private var activeTouches: [UITouch: Control] = [:]
    /// Round 8: the nudge and the tilt (shared rule in Nudge.swift); input from a flick of a flipper finger or the pad.
    private let nudge = Nudge()
    private var plungerStartY: CGFloat = 0     // screen points (UIKit, y grows downward)
    private var plungerPull: CGFloat = 0
    // Game controller (LabGamepad): the flippers it holds, whether it's pulling the plunger and how far at most,
    // and whether A has been let go since the last Play / Resume (so that press doesn't also pull the plunger).
    private var padLeft = false
    private var padRight = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false
    private var padAArmed = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches
    // never eat into timers.
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var nextBallAt: TimeInterval?
    private var wasOnPlunger = false
    private var ballLaunched = false

    // Pause. SpriteKit un-pauses a scene by itself when the app returns to the
    // foreground, so isPaused is pinned to true while the game is paused.
    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() } else { padAArmed = false }
            isPaused = isGamePaused
            lastRealTime = nil   // don't count the paused gap as a frame
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    private static let wallColor = SKColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1)

    init(game: GameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: TableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.05, green: 0.05, blue: 0.09, alpha: 1)   // night sky round the cabinet art
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: TableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        dimmer.alpha = 0
        dimmer.zPosition = 40                     // over the table, under the debug tag
        cameraRig.node.addChild(dimmer)
        if let backdrop { cameraRig.node.addChild(backdrop) }
        buildTable()
        ArtDimming.install(in: self, z: -19)   // Settings: dim the table art
        addBuildTag()
        placeBallOnPlunger()
        refreshCamera()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        refreshCamera()
    }

    /// The camera mode in use right now: the player's choice, except during multiball with the
    /// full-table setting on, when it's Top-Down. The rig eases between framings by itself
    /// (follow rate 6), so switching in and out of multiball is a smooth zoom, not a cut.
    private var effectiveCameraMode: CameraMode {
        if isAttractMode { return .topDown }
        #if DEBUG
        if shotLab != nil { return .topDown }
        #endif
        if multiballActive && settings.multiballFullTable { return .topDown }
        if gameTime < replayCameraUntil { return .topDown }      // Improve: a drain replay is showing
        return settings.cameraMode
    }

    /// Jumps the camera straight to its framing (start of a game, a mode change while paused,
    /// a size change). Safe to call before the table is built.
    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        dimmer.size = size
        backdrop?.fit(size)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        addPlayfieldArt()
        addChild(tableLabels)
        addChild(invaders)
        addWall(points: TableLayout.outerWall,
                friction: TableLayout.railFriction, restitution: TableLayout.railRestitution)
        addWall(points: TableLayout.leftLaneGuide)
        addWall(points: TableLayout.kickbackLaneWall)   // M7 v4: keeps the left outlane narrow down to the kickback
        addWall(points: TableLayout.rightOutlaneWall)   // M7 v6: the same on the right
        addWall(points: TableLayout.rightApron)         // M7 v6: apron slope + right side of the drain chute
        addWall(points: TableLayout.rightLaneGuide)
        addLowerTable()
        addTopOfTable()

        leftFlipper = Flipper(side: .left, pivot: TableLayout.leftFlipperPivot)
        rightFlipper = Flipper(side: .right, pivot: TableLayout.rightFlipperPivot)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)
        upperFlipper = Flipper(side: .right, pivot: TableLayout.upperFlipperPivot,
                               length: TableLayout.upperFlipperLength,
                               pivotRadius: TableLayout.upperFlipperPivotRadius,
                               tipRadius: TableLayout.upperFlipperTipRadius)
        upperFlipper.attach(to: self)
        buildCoach()
        // The ring just above the resting flipper tips (the heat maps' line); the exit read 25 pt above the outlane
        // walls' bottom ends, outside the lane guides = an outlane.
        let replay = DrainReplay(lossLineY: 190,
                                 exits: DrainReplay.Exits(lineY: TableLayout.outlaneWallBottom + 25,
                                                          leftOutlaneX: TableLayout.laneGuideX,
                                                          rightOutlaneX: TableLayout.mirrored(CGPoint(x: TableLayout.laneGuideX, y: 0)).x))
        replay.isHidden = true
        addChild(replay)
        drainReplay = replay
        addBlock(TableLayout.upperFlipperPocket, insteadOf: TableLayout.upperFlipperGuide)

        addPlunger()
        addGate()

        for (path, apex) in [TableLayout.tractorBeamPath(), TableLayout.defenseCannonPath()] {
            let ramp = Ramp(path: path, apexDistance: apex,
                            mouthHalfWidth: TableLayout.rampMouthHalfWidth,
                            halfWidth: TableLayout.rampHalfWidth,
                            flareLength: TableLayout.rampFlareLength,
                            postLength: TableLayout.rampPostLength)
            addChild(ramp)
            ramps.append(ramp)
        }
        tractorBeam = ramps.first
        // M8 art round 2: the ramps' names on their plastic (as in the concept)
        // (M10 v5: live labels that grow with the camera zoom, so they read in Top-Down)
        if let first = ramps.first {
            tableLabels.addRampLabel("TRACTOR BEAM", to: first, at: CGPoint(x: 420, y: 760), degrees: 70.9)
        }
        if let last = ramps.last {
            tableLabels.addRampLabel("DEFENSE CANNON", to: last, at: CGPoint(x: 172, y: 770), degrees: -70.9)
        }
        rampHaptic.prepare()

        scoops = [
            Scoop(at: TableLayout.hangarCenter, ejectVelocity: TableLayout.hangarEject, points: Points.hangar),
            Scoop(at: TableLayout.abductionCenter, ejectVelocity: TableLayout.abductionEject, points: Points.abduction),
        ]
        scoops.forEach { addChild($0) }
        abductionScoop = scoops.last

        bigHaptic.prepare()

        // Fighter bank: four drop targets with a wall behind and a sloped cap on top
        for y in TableLayout.dropTargetYs {
            let target = DropTarget(at: CGPoint(x: TableLayout.dropTargetX, y: y))
            addChild(target)
            dropTargets.append(target)
        }
        addWall(points: TableLayout.fighterBankBackWall)
        addBlock(TableLayout.fighterBankTop, insteadOf: TableLayout.fighterBankCap)

        addLamps()
    }

    /// Milestone 8 art round 1: the baked playfield (scenery, apron, cabinet, labels and every
    /// fixed rail), drawn by tools/art_playfield.py from the same coordinates as TableLayout.
    /// It sits under everything; lamps (z -1) and all moving parts are drawn on top in code.
    private func addPlayfieldArt() {
        let art = SKSpriteNode(imageNamed: "playfield")
        art.size = TableLayout.playfieldArtRect.size
        art.position = CGPoint(x: TableLayout.playfieldArtRect.midX, y: TableLayout.playfieldArtRect.midY)
        art.zPosition = -20
        addChild(art)
    }

    // MARK: - Lamps

    private func addLamp(_ lamp: Lamp, _ name: String) {
        addChild(lamp)
        lamps.add(lamp, named: name)
    }

    /// Every lamp insert on the table (positions in TableLayout "Lamp inserts").
    private func addLamps() {
        let green = SKColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1)
        let teal = SKColor(red: 0.25, green: 0.90, blue: 0.85, alpha: 1)
        let orange = SKColor(red: 1.0, green: 0.55, blue: 0.25, alpha: 1)
        let red = SKColor(red: 1.0, green: 0.35, blue: 0.30, alpha: 1)
        let blue = SKColor(red: 0.30, green: 0.60, blue: 1.0, alpha: 1)
        let yellow = SKColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 1)
        let purple = SKColor(red: 0.70, green: 0.45, blue: 1.0, alpha: 1)
        let arrowColors: [String: SKColor] = [
            "rightRamp": green, "leftRamp": green, "orbit": teal,
            "hangar": orange, "abduction": orange, "bank": red,
        ]
        let arrowShape = Lamp.Shape.arrow(length: TableLayout.arrowLength, width: TableLayout.arrowWidth)
        for a in TableLayout.shotArrows {
            addLamp(Lamp(arrowShape, color: arrowColors[a.name] ?? green, at: a.at, angle: a.degrees * .pi / 180),
                    "arrow.\(a.name)")
        }
        for (i, p) in TableLayout.earthDefenseLamps.enumerated() {
            addLamp(Lamp(.round(radius: TableLayout.earthDefenseRadius), color: blue, at: p), "defense.\(i)")
        }
        for (i, p) in TableLayout.shipsDownLamps.enumerated() {
            addLamp(Lamp(.round(radius: TableLayout.shipsDownRadius), color: yellow, at: p), "ships.\(i)")
        }
        for (i, p) in TableLayout.lockLampCenters.enumerated() {
            addLamp(Lamp(.round(radius: TableLayout.lockLampRadius), color: green, at: p), "lock.\(i)")
        }
        addLamp(Lamp(.bar(size: TableLayout.shieldsUpSize), color: purple, at: TableLayout.shieldsUpCenter), "shieldsUp")
        addLamp(Lamp(.bar(size: TableLayout.kickbackLampSize), color: orange, at: TableLayout.kickbackLampCenter), "kickback")
        addLamp(Lamp(.bar(size: TableLayout.kickbackLampSize), color: teal, at: TableLayout.outlaneSaveLampCenter), "outlaneSave")
        addLamp(Lamp(.round(radius: TableLayout.extraBallRadius), color: red, at: TableLayout.extraBallCenter), "extraBall")
    }

    /// Lamp states from what the rules know so far. The waves (milestone 7) will drive the
    /// left ramp, orbit and Hangar arrows, the Earth Defense meter, Shields Up and Extra Ball;
    /// until then those stay dark.
    private func updateLampStates() {
        lamps.set("arrow.rightRamp", abductionMultiball ? .fastBlink : .off)   // jackpot during multiball
        // M7 v10: while a wave runs, only its targets blink (playtest: the last scout was hard to
        // find among the lock / kickback / combo blinks).
        let waveOn = campaign.phase == .running
        lamps.set("arrow.abduction", multiballActive || waveOn ? .off : .blink)   // a lock is lit
        lamps.set("arrow.bank", kickbackLit || waveOn ? .off : .blink)            // the bank relights the kickback
        lamps.set("kickback", kickbackLit ? .on : .off)
        lamps.set("outlaneSave", outlaneSaveLit ? .on : .off)
        for i in 0..<TableLayout.locksForMultiball {
            let state: LampState
            if abductionMultiball {
                state = .fastBlink
            } else if i < lockedBalls {
                state = .on
            } else if i == lockedBalls {
                state = .blink                                              // the next lock
            } else {
                state = .off
            }
            lamps.set("lock.\(i)", state)
        }
        for i in 0..<TableLayout.shipsDownLamps.count {
            lamps.set("ships.\(i)", i < shipsDown ? .on : .off)
        }

        // M7 v1: during a combo window the ramps and the orbit fast-blink (shoot one now = double).
        let comboOn = !waveOn && (lastShotAt.map { gameTime - $0 <= TableLayout.comboWindow } ?? false)
        lamps.set("arrow.leftRamp", comboOn ? .fastBlink : .off)
        lamps.set("arrow.orbit", comboOn ? .fastBlink : .off)
        if comboOn { lamps.set("arrow.rightRamp", .fastBlink) }

        // M7 round 2: the campaign. Hangar blinks while it's lit to start a wave; each scout
        // still up blinks its shot's arrow (the Tractor Beam jackpot in multiball wins).
        lamps.set("arrow.hangar", campaign.phase == .ready || campaign.extraBallLit ? .blink : .off)
        lamps.set("extraBall", campaign.extraBallLit ? .blink : .off)
        for (i, bumper) in bumpers.enumerated() {          // Mothership shield rings (nil = hidden)
            bumper.setShield(hitsLeft: campaign.shieldHits.indices.contains(i) ? campaign.shieldHits[i] : nil)
        }
        if campaign.wantsFighterBank { lamps.set("arrow.bank", .fastBlink) }   // Wave 2 goal
        for shot in campaign.litShots {
            if shot == .rightRamp && abductionMultiball { continue }
            lamps.set("arrow.\(shot.rawValue)", .blink)
        }
        // Earth Defense meter: cleared waves on; the current wave blinks when lit, fast while on.
        for i in 0..<TableLayout.earthDefenseLamps.count {
            var state = LampState.off
            if i < campaign.wavesCleared {
                state = .on
            } else if i == campaign.wavesCleared {
                if campaign.phase == .running {
                    state = .fastBlink
                } else if campaign.phase == .ready {
                    state = .blink
                }
            }
            lamps.set("defense.\(i)", state)
        }

        // Shields Up: on while armed, fast-blinks for the last seconds, off once used or over.
        var shields = LampState.off
        if !shieldsUsed {
            if let t = launchedAt {
                let left = TableLayout.shieldsUpSeconds - (gameTime - t)
                if left > TableLayout.shieldsUpWarning {
                    shields = .on
                } else if left > 0 {
                    shields = .fastBlink
                }
            } else if servedBall != nil {
                shields = .on                                               // waiting on the plunger
            }
        }
        lamps.set("shieldsUp", shields)
    }

    // MARK: - Rules (milestone 7 round 1)

    /// Every award goes through here: it's multiplied (GameState.add), and scoring anything
    /// before the skill-shot lane cancels the skill shot.
    private func award(_ points: Int) {
        if skillLane != nil { setSkillLane(nil) }
        game.add(points)
    }

    /// A short message in the HUD.
    private func showBanner(_ text: String) {
        #if DEBUG
        rulesLab?.log(text)
        playLab?.banner(text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + TableLayout.bannerSeconds
    }

    /// Whether a ball that drains now is saved: once per player ball, while the ball waits on
    /// the plunger and for the first seconds after launch.
    private var shieldsUpNow: Bool {
        guard !shieldsUsed else { return false }
        if let t = launchedAt { return gameTime - t <= TableLayout.shieldsUpSeconds }
        return true
    }

    /// Puts the skill-shot ring on one lane (nil = none).
    private func setSkillLane(_ index: Int?) {
        skillLane = index
        for (i, lane) in rollovers.enumerated() {
            lane.isSkillTarget = (i == index)
        }
    }

    /// A ramp or orbit was made: base points, doubled when it comes within the combo window
    /// of the last one.
    private func shotMade(_ points: Int, at now: TimeInterval) -> Bool {
        let combo = lastShotAt.map { now - $0 <= TableLayout.comboWindow } ?? false
        lastShotAt = now
        award(combo ? points * 2 : points)
        return combo
    }

    /// Orbit shot (the ball crossed the orbit switch going up).
    private func orbitMade(at now: TimeInterval) {
        let combo = shotMade(Points.orbit, at: now)
        rampHaptic.impactOccurred(intensity: 0.7)
        sfx(.orbit)
        if combo {
            #if DEBUG
            playLab?.objective("combo", now: gameTime)
            #endif
            showBanner("COMBO")
        }
        handle(campaign.shotMade(.orbit, canStart: false))
    }

    // MARK: - End-of-ball bonus (M7 round 5)

    /// A ship shot down: the Ships Down ladder (max 10 lamps) and the bonus count (uncapped).
    private func addShipDown() {
        shipsDown = min(shipsDown + 1, TableLayout.shipsDownLamps.count)
        shipsThisBall += 1
    }

    private func startBonus(at now: TimeInterval) {
        bonusBase = shipsThisBall * TableLayout.bonusPerShip + rampsThisBall * TableLayout.bonusPerRamp
        if nudge.tilted { bonusBase = 0 }            // 2026-12-11 rules audit (GI-NEG-01): a tilt forfeits the bonus
        bonusMultiplier = game.multiplier
        bonusStart = now
        setSkillLane(nil)
    }

    /// Counts the bonus up in the LED strip, shows the multiplier, adds it, then loses the ball.
    private func updateBonus(_ now: TimeInterval) {
        guard let start = bonusStart else { return }
        let t = now - start
        // M10: with the bonus count turned off in Settings, the bonus is added straight away.
        let counting = settings.bonusCountOn
        let countTime = counting ? TableLayout.bonusCountSeconds : 0
        let holdTime = counting ? TableLayout.bonusHoldSeconds : 0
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

        game.add(bonusBase)                          // × the multiplier, which the drain then resets
        game.bonusText = nil
        bonusStart = nil
        shipsDown = 0
        shipsThisBall = 0
        rampsThisBall = 0
        game.ballDrained()
        if !game.isGameOver {
            nextBallAt = now + 0.5
        }
    }

    #if DEBUG
    /// Pause-menu shortcuts for testing the campaign (debug builds only).
    func debugSkipWave() {
        campaign.debugSkipWave()
        showBanner("DEBUG: HANGAR LIT")
    }

    func debugLightMothership() {
        campaign.debugLightMothership()
        showBanner("DEBUG: MOTHERSHIP LIT")
    }

    /// Shot Lab: the robot takes over the flippers and sweeps flip timings from a cradled ball on
    /// each flipper. Progress shows on the status line; Menu or a new game stops it.
    func debugStartShotLab(bankDown: Bool = false) {
        isAttractMode = false
        shotLabTime = 0
        shotLabBankDown = bankDown
        shotLab = ShotLab(host: self)
        refreshCamera()
    }

    /// The robot's frame: only what the physics and shot detection need (no rules, drains or serving).
    private func updateShotLab(_ realDt: CGFloat, now realNow: TimeInterval) {
        guard let lab = shotLab else { return }
        // Slow motion while aiming (M10 v13): the physics, the flippers and the lab clock all run at
        // the same fraction of real time, so a 60 fps frame is ~4 ms of table time.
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
        lamps.update(time: now)
        if lab.update(now: now) {
            game.status = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabResetTable()
            game.status = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()          // round 15b: launched by tools/shotlab_run.sh → quit
        }
    }
    #endif

    /// A shot event for the Shot Lab (debug builds); does nothing in normal play.
    private func labEvent(_ name: String) {
        // Improve mode's shot meter: counted in a real game with Improve on (the drain replay shows exactly then),
        // under the colour key's names ("fighter" → "bank").
        if drainReplay?.isHidden == false {
            let aliases: [String: String] = ["fighter": "bank"]
            shotCounts[aliases[name] ?? name, default: 0] += 1
        }
        #if DEBUG
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)
        rulesLab?.log("event:" + name)
        #endif
    }

    // MARK: - Juice (milestone 9)

    /// A spark burst in the scene (Effects.burst) at a world point.
    private func fx(_ at: CGPoint, _ color: SKColor, count: Int = 14, speed: CGFloat = 220,
                    life: CGFloat = 0.35, size: CGFloat = 0.3) {
        Effects.burst(in: self, at: at, color: color, count: count, speed: speed, lifetime: life, size: size)
    }

    /// Plays a sound effect (missing files are skipped).
    private func sfx(_ s: Sound) {
        #if DEBUG
        if shotLab != nil || (playLab != nil && playLab?.isWatching != true) { return }   // the robots play silently (round 20: not when watched)
        #endif
        sound.play(s, volume: Float(settings.soundVolume))   // M10: the settings volume
    }

    /// Where a burst with no natural spot goes: the ball the camera follows, else mid-table.
    private var fxFocus: CGPoint { focusBall?.position ?? CGPoint(x: 284, y: 600) }

    /// Awards, banners and lamp shows for whatever the campaign reports.
    private func handle(_ event: Campaign.Event) {
        switch event {
        case .none:
            break
        case .waveLit:
            #if DEBUG
            playLab?.objective("hangarLit", now: gameTime)
            #endif
            showBanner("HANGAR LIT")
            bigHaptic.impactOccurred()
        case .waveStarted(let wave):
            sfx(wave == 4 ? .mothership : .waveStart)
            if wave == 4 {
                #if DEBUG
                playLab?.objective("mothership", now: gameTime)
                #endif
                showBanner("MOTHERSHIP!")
                dimTable()                               // the lights dip as it arrives
                startMothership(at: gameTime)
            } else {
                #if DEBUG
                if wave == 1 { playLab?.objective("wave1", now: gameTime) }
                #endif
                showBanner("WAVE \(wave): \(Campaign.name(of: wave))")
            }
            lamps.play(.sweep, at: gameTime)
            bigHaptic.impactOccurred()
        case .progress(let points, let banner, let shipDown):
            award(points)
            if shipDown { addShipDown() }
            if !banner.isEmpty {
                #if DEBUG
                if banner == "CORE OPEN! SHOOT A RAMP" { playLab?.objective("coreOpen", now: gameTime) }
                #endif
                showBanner(banner)
            }
            switch banner {
            case "SCOUT DOWN": sfx(.scoutDown)
            case "COW SAVED": sfx(.cowSaved)
            case "": break
            default: sfx(.multiplier)                     // CORE OPEN, SHOOT THE DEFENSE CANNON…
            }
            hitHaptic.impactOccurred()
        case .waveCleared(let wave, let points):
            award(points)                                // includes the clear / destroy bonus
            sfx(wave == 4 ? .mothershipBoom : .waveCleared)
            addShipDown()
            #if DEBUG
            playLab?.objective(wave == 4 ? "mothershipDestroyed" : "wave\(wave)Cleared", now: gameTime)
            #endif
            showBanner(wave == 4 ? "MOTHERSHIP DESTROYED! INVASION \(campaign.invasion)" : "WAVE \(wave) CLEARED")
            if wave == 4 {
                invaders.mothershipBlowsUp()
                fx(CGPoint(x: 284, y: 1238), Effects.alienGreen, count: 80, speed: 420, life: 1.0, size: 0.5)
                fx(CGPoint(x: 284, y: 1238), Effects.gold, count: 40, speed: 300, life: 0.9, size: 0.4)
                cameraRig.shake(strength: 12, duration: 0.7)
            } else {
                fx(fxFocus, Effects.gold, count: 40, speed: 320, life: 0.8, size: 0.4)
                cameraRig.shake(strength: 6, duration: 0.4)
            }
            outlaneSaveLit = true                    // reward: the right outlane saves one drain
            lamps.play(.flash, at: gameTime)
            bigHaptic.impactOccurred()
        case .waveFailed(let wave):
            showBanner(wave == 4 ? "MOTHERSHIP ESCAPED" : "SCOUTS ESCAPED")
            if wave == 1 { invaders.scoutsEscape() }     // the scouts fly off instead of being shot down
        case .coreHit(let points, let hitsLeft):
            award(points)
            invaders.mothershipHit()
            sfx(.coreHit)
            fx(CGPoint(x: 284, y: 1226), Effects.alienGreen, count: 40, speed: 300, life: 0.7, size: 0.4)
            cameraRig.shake(strength: 8, duration: 0.45)
            #if DEBUG
            playLab?.objective("coreHit", now: gameTime)
            #endif
            showBanner("CORE HIT! \(hitsLeft) TO GO")
            lamps.play(.flash, at: gameTime)
            bigHaptic.impactOccurred()
        case .cowAbducted:
            showBanner("COW ABDUCTED!")                // goofy, not fatal: the next abductor comes
            invaders.cowTaken()
            sfx(.cowTaken)
            hitHaptic.impactOccurred(intensity: 0.5)
        case .extraBall:
            game.awardExtraBall()
            sfx(.extraBall)
            fx(TableLayout.hangarCenter, Effects.gold, count: 40, speed: 300, life: 0.8, size: 0.4)
            cameraRig.shake(strength: 5, duration: 0.35)
            #if DEBUG
            playLab?.objective("extraBall", now: gameTime)
            #endif
            showBanner("EXTRA BALL")
            lamps.play(.flash, at: gameTime)
            bigHaptic.impactOccurred()
        }
    }

    private func updateRules(_ now: TimeInterval) {
        if let t = launchedAt, skillLane != nil, now - t > TableLayout.skillShotWindow {
            setSkillLane(nil)
        }
        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }
        let status = campaign.statusText             // changes about once a second at most
        if game.status != status { game.status = status }
    }

    /// Slingshots above each flipper and the kickback lamp in the left outlane.
    private func addLowerTable() {
        for s in [TableLayout.leftSling, TableLayout.rightSling] {
            let sling = Slingshot(top: s.top, corner: s.corner, tip: s.tip)
            addChild(sling)
            slingshots.append(sling)
        }

        setKickback(lit: false)
        hitHaptic.prepare()
    }

    /// Orbit inner wall, U-F-O lane posts and sensors, and the saucer bumpers.
    private func addTopOfTable() {
        addWall(points: TableLayout.orbitInnerWall,
                friction: TableLayout.railFriction, restitution: TableLayout.railRestitution)

        for x in TableLayout.lanePostXs {
            addWall(points: [CGPoint(x: x, y: TableLayout.lanePostBottom),
                             CGPoint(x: x, y: TableLayout.lanePostTop)])
        }
        for x in TableLayout.laneCenterXs {
            let lane = Rollover(laneCenterX: x)
            addChild(lane)
            rollovers.append(lane)
        }

        for center in TableLayout.bumperCenters {
            let bumper = Bumper(at: center)
            addChild(bumper)
            bumpers.append(bumper)
        }

        // One-way orbit diverter (solid only while the ball moves right)
        let a = TableLayout.orbitDiverterTop, b = TableLayout.orbitDiverterBottom
        let path = CGMutablePath()
        path.addLines(between: [a, b])
        let node = SKShapeNode(path: path)
        node.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.25, alpha: 1)
        node.lineWidth = 4
        node.lineCap = .round
        let body = SKPhysicsBody(edgeFrom: a, to: b)
        body.friction = TableLayout.railFriction
        body.restitution = TableLayout.railRestitution
        body.categoryBitMask = PhysicsCategory.diverter
        body.collisionBitMask = PhysicsCategory.ball
        node.physicsBody = body
        node.alpha = 0.35
        addChild(node)
        orbitDiverter = node
    }

    /// The diverter is solid for each floor ball moving right (coming round the orbit) and
    /// open for a ball moving left (a plunge along the top), per ball, through that ball's
    /// collision mask. Drawn bright while it's solid for any ball. Runs in update.
    private func updateDiverter() {
        var anySolid = false
        for ball in balls {
            let movingRight = ball.isOnFloor && (ball.physicsBody?.velocity.dx ?? 0) > 0
            ball.setDiverterSolid(movingRight)
            if movingRight { anySolid = true }
        }
        orbitDiverter?.alpha = anySolid ? 1 : 0.35
    }

    /// The kickback lamp follows kickbackLit (updateLampStates).
    private func setKickback(lit: Bool) {
        kickbackLit = lit
    }

    /// A lit kickback fires a ball that is draining down the left outlane straight back up it.
    /// One save, then it must be relit, even in multiball.
    private func updateKickback() {
        guard kickbackLit, !nudge.tilted else { return }      // round 8b′: no kickback while tilted
        for ball in balls where ball.isOnFloor {
            guard let body = ball.physicsBody else { continue }
            let p = ball.position
            if p.x < TableLayout.kickbackMaxX, p.y < TableLayout.kickbackTriggerY, p.y > 0, body.velocity.dy < 0 {
                body.velocity = CGVector(dx: 0, dy: TableLayout.kickbackSpeed)
                setKickback(lit: false)              // used up until it's lit again
                rampHaptic.impactOccurred()
                fx(p, Effects.orange, count: 18, speed: 240)
                cameraRig.shake(strength: 3, duration: 0.25)
                sfx(.kickback)
                return
            }
        }
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = TableLayout.wallFriction,
                         restitution: CGFloat = TableLayout.wallRestitution) {
        let path = CGMutablePath()
        path.addLines(between: points)

        let node = SKShapeNode(path: path)
        // M8 art round 1: the rails are painted into the playfield art; this node keeps only the
        // physics (a clear stroke draws nothing).
        node.strokeColor = .clear
        node.lineWidth = 4
        node.lineCap = .round
        node.lineJoin = .round
        node.glowWidth = 0

        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = PhysicsCategory.wall
        body.collisionBitMask = PhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
    }

    /// Lab v10: a solid convex block, for a wall with a pocket behind it. `-override "Gi.blocks=0"` (labs) puts the thin wall
    /// back, to compare. Draws nothing: the rails are in the playfield art.
    private func addBlock(_ points: [CGPoint], insteadOf wall: [CGPoint]? = nil) {
        guard LabOverrides.on("Gi.blocks") else {
            if let wall { addWall(points: wall) }
            return
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        let body = SKPhysicsBody(polygonFrom: path)
        body.isDynamic = false
        body.friction = TableLayout.wallFriction
        body.restitution = TableLayout.wallRestitution
        body.categoryBitMask = PhysicsCategory.wall
        body.collisionBitMask = PhysicsCategory.ball
        let node = SKNode()
        node.physicsBody = body
        addChild(node)
    }

    private func addPlunger() {
        let size = TableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = TableLayout.plungerRestPosition

        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.wall
        body.collisionBitMask = PhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
        plunger = node
    }

    /// One-way gate across the top of the launch lane.
    private func addGate() {
        let path = CGMutablePath()
        path.addLines(between: [TableLayout.gateLow, TableLayout.gateHigh])
        let node = SKShapeNode(path: path)
        node.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.25, alpha: 1)
        node.lineWidth = 4
        node.lineCap = .round
        node.glowWidth = 2
        let body = SKPhysicsBody(edgeFrom: TableLayout.gateLow, to: TableLayout.gateHigh)
        body.friction = 0.05
        body.restitution = 0.2
        body.collisionBitMask = PhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
        gate = node
        setGate(closed: false)
    }

    private func setGate(closed: Bool) {
        gateClosed = closed
        gate?.physicsBody?.categoryBitMask = closed ? PhysicsCategory.wall : PhysicsCategory.none
        gate?.alpha = closed ? 1 : 0.2
    }

    /// Close the gate once the launched ball is fully past it (above it, or out in the playfield).
    private func updateGate() {
        guard !gateClosed, ballLaunched, let ball = servedBall else { return }
        let r = TableLayout.ballRadius
        let p = ball.position
        if p.y > TableLayout.gateHigh.y + r + 2 || p.x < TableLayout.laneWallX - r {
            setGate(closed: true)
        }
    }

    /// Debug-only build tag, so it's clear the phone runs the newest build.
    /// It rides on the camera, so it stays in the bottom-left corner of the screen.
    private func addBuildTag() {
        #if DEBUG
        let label = SKLabelNode(text: "Lab v5")
        label.fontName = "Menlo-Bold"
        label.fontSize = 12
        label.fontColor = SKColor(white: 1, alpha: 0.85)
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .bottom
        label.numberOfLines = 0                    // M10 v8: the frame-rate line sits above the tag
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

    /// Camera children use screen points, centred on the screen.
    private func placeBuildTag() {
        guard let buildTag else { return }
        buildTag.position = CGPoint(x: -size.width / 2 + 10, y: -size.height / 2 + 10)
        // Frame-rate counter (real time, not game time)
        let t = CACurrentMediaTime()
        let gap = t - fpsLastFrame
        fpsLastFrame = t
        if gap > 0.5 {                             // first frame, or back from pause: start a fresh window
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
        let shown = focusBall
        let layer: String
        switch shown?.layer ?? .floor {
        case .floor: layer = "floor"
        case .rampUp: layer = "ramp up"
        case .rampDown: layer = "wire"
        }
        var speed = 0                              // ball speed, to tune flipper power
        if let v = shown?.physicsBody?.velocity {
            speed = Int(hypot(v.dx, v.dy) / 10) * 10
        }
        let count = balls.count > 1 ? " · \(balls.count) balls" : ""
        let mb = multiballActive ? " · MULTIBALL" : " · locks \(lockedBalls)"
        // Two lines: the frame rate on top, the build tag underneath.
        let fps = fpsShown > 0 ? "\(fpsShown) fps · low \(fpsLow) · worst \(fpsWorstShown) ms\n" : ""
        var text = "\(fps)Lab v12 \(effectiveCameraMode.tag) · \(layer) · \(speed)\(count)\(mb)"
        #if DEBUG
        if let lab = playLab { text += "\n" + lab.progressText }
        #endif
        if buildTag.text != text {
            buildTag.text = text
            // Box behind the text, 4 pt of padding (label frames are in the camera's screen points)
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }

    // MARK: - Balls

    /// The ball the camera follows and the debug tag describes: the lowest one in play,
    /// since that's the one about to need the flippers. (The multiball camera comes in round 3.)
    private var focusBall: Ball? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    /// Checks one ball's ramp switches against how it moved this frame.
    /// Runs after physics (not in a contact callback), so changing the mask is safe.
    private func updateRampLayer(_ ball: Ball) {
        let p = ball.position
        let p0 = ball.previousPosition
        ball.previousPosition = p

        if ball.layer == .floor {
            // On the floor: did the ball just go in at either ramp's mouth?
            if let ramp = ramps.first(where: { $0.entrySwitch.crossing(from: p0, to: p) == .forward }) {
                ball.activeRamp = ramp
                ball.setLayer(.rampUp)
            } else {
                // Orbit: armed going up the lane, made coming round the top (M7 v2).
                switch TableLayout.orbitArmSwitch.crossing(from: p0, to: p) {
                case .forward: ball.orbitArmed = true
                case .backward: ball.orbitArmed = false      // fell back down the lane
                case .none: break
                }
                if ball.orbitArmed, TableLayout.orbitMadeSwitch.crossing(from: p0, to: p) == .forward {
                    ball.orbitArmed = false
                    orbitMade(at: gameTime)
                    labEvent("orbit")
                }
                // Right outlane (M7 v6): this ball is on its way down the right outlane to the drain.
                if TableLayout.rightOutlaneSwitch.crossing(from: p0, to: p) == .forward {
                    ball.inRightOutlane = true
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
                ball.setLayer(.floor)                  // didn't make it: rolled back out the mouth
            } else if ramp.madeSwitch.crossing(from: p0, to: p) == .forward {
                ball.setLayer(.rampDown)
                labEvent(ramp === tractorBeam ? "rightRamp" : "leftRamp")
                let combo = shotMade(Points.rampShot, at: gameTime)
                rampsThisBall += 1
                rampHaptic.impactOccurred()
                fx(p, Effects.alienGreen, count: 14, speed: 200, life: 0.4)
                sfx(.ramp)
                if abductionMultiball, ramp === tractorBeam {
                    award(Points.abductionJackpot)       // the Tractor Beam is the jackpot during multiball
                    bigHaptic.impactOccurred()
                    fx(p, Effects.gold, count: 40, speed: 340, life: 0.8, size: 0.4)
                    cameraRig.shake(strength: 8, duration: 0.45)
                    sfx(.jackpot)
                    lamps.play(.flash, at: gameTime)
                    #if DEBUG
                    playLab?.objective("jackpot", now: gameTime)
                    #endif
                    showBanner("JACKPOT")
                } else if combo {
                    #if DEBUG
                    playLab?.objective("combo", now: gameTime)
                    #endif
                    showBanner("COMBO")
                }
                handle(campaign.shotMade(ramp === tractorBeam ? .rightRamp : .leftRamp, canStart: false))
            }
        case .rampDown:
            if ramp.exitSwitch.crossing(from: p0, to: p) == .forward {
                ball.setLayer(.floor)                  // off the wire into an inlane
            } else if ramp.madeSwitch.crossing(from: p0, to: p) == .backward {
                ball.setLayer(.rampUp)                 // slid back over the top turn
            }
        }

        // Safety net: a ramp ball that came over the rail and past the outer wall goes back inside, on the floor. One that is
        // nowhere near the channel goes to the floor where it is, as before.
        if ball.layer != .floor, LabOverrides.on("Gi.walls"),
           let spot = ramp.leftChannel(p, ballRadius: TableLayout.ballRadius), dropOffRamp(ball, from: spot) {
        } else if ball.layer != .floor,
           ramp.distanceToCenterline(p) > ramp.maxHalfWidth + TableLayout.ballRadius + 12 {
            ball.setLayer(.floor)
        }
    }

    /// Catches a floor ball that rolls into an empty scoop, holds it, then kicks it out.
    /// Runs in update (moving and freezing a ball is structural, never done in a contact).
    private func updateScoops(_ now: TimeInterval) {
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            if let scoop = ball.heldIn {
                ball.position = scoop.position
                body.velocity = .zero
                body.angularVelocity = 0
                if now >= ball.releaseAt {
                    ball.heldIn = nil
                    ball.scoopIgnoreUntil = now + TableLayout.scoopRecapture
                    body.affectedByGravity = true
                    // M7 round 3: a ball caught while Wave 3 was on saves a cow and never locks.
                    let canLock = scoop === abductionScoop && !multiballActive && !ball.lockBlocked
                    ball.lockBlocked = false
                    if canLock, lockedBalls < TableLayout.locksForMultiball - 1 {
                        lockBall(ball, at: now)          // abducted: locked, and a new ball is served
                    } else {
                        if canLock {
                            startMultiball(at: now)      // the third abduction releases the others
                        }
                        body.velocity = scoop.ejectVelocity
                        sfx(.scoopOut)
                    }
                }
                continue
            }
            guard ball.isOnFloor, now >= ball.scoopIgnoreUntil else { continue }
            // Where the ball was a step ago (its velocity × the last step), so a fast ball can't
            // jump over the hole between frames (M10 v4).
            let v = body.velocity
            let from = CGPoint(x: ball.position.x - v.dx * lastStep, y: ball.position.y - v.dy * lastStep)
            guard let scoop = scoops.first(where: { candidate in
                candidate.catches(from: from, to: ball.position) && !isHolding(candidate)
            }) else { continue }
            ball.heldIn = scoop
            ball.releaseAt = now + TableLayout.scoopHold
            labEvent(scoop === abductionScoop ? "abduction" : "hangar")
            body.affectedByGravity = false
            body.velocity = .zero
            award(scoop.points)
            fx(scoop.position, scoop === abductionScoop ? Effects.alienGreen : Effects.orange, count: 20, speed: 180, life: 0.5)
            sfx(.scoopIn)
            if scoop === abductionScoop { ball.lockBlocked = campaign.abductorsActive }
            handle(campaign.shotMade(scoop === abductionScoop ? .abduction : .hangar,
                                     canStart: !multiballActive))
            scoop.flash()
            rampHaptic.impactOccurred(intensity: 0.8)
        }
    }

    // MARK: - Ball lock + multiball

    /// The Abduction scoop takes the ball away: it floats up and fades, a lock lamp lights,
    /// and (since it was the only ball) a new one is served to the plunger.
    private func lockBall(_ ball: Ball, at now: TimeInterval) {
        lockedBalls += 1
        award(Points.ballLocked)
        fx(TableLayout.abductionCenter, Effects.beamWhite, count: 24, speed: 160, life: 0.6)
        sfx(.lock)
        #if DEBUG
        playLab?.objective("lock", now: gameTime)
        #endif
        showBanner("BALL LOCKED")
        bigHaptic.impactOccurred()
        abductionScoop?.flash()

        balls.removeAll(where: { $0 === ball })
        if servedBall === ball { servedBall = nil }
        ball.physicsBody = nil
        ball.run(.sequence([
            .group([
                .moveBy(x: 0, y: 40, duration: 0.5),
                .scale(to: 0.3, duration: 0.5),
                .fadeOut(withDuration: 0.5),
            ]),
            .removeFromParent(),
        ]))
        if balls.isEmpty {
            nextBallAt = now + TableLayout.lockServeDelay
        }
    }

    /// Third abduction: this ball kicks out and the locked balls follow it out of the scoop.
    private func startMultiball(at now: TimeInterval) {
        multiballActive = true
        releaseScoop = abductionScoop
        pendingReleases = lockedBalls
        lockedBalls = 0
        nextReleaseAt = now + TableLayout.multiballReleaseInterval
        award(Points.multiballStart)
        cameraRig.shake(strength: 6, duration: 0.4)
        sfx(.multiball)
        #if DEBUG
        playLab?.objective("multiball", now: gameTime)
        #endif
        showBanner("MULTIBALL")
        lamps.play(.sweep, at: now)
        bigHaptic.impactOccurred()
    }

    /// The Mothership finale (M7 round 4): a second ball comes out of the Hangar, and for the
    /// first seconds any drained ball comes back out of it too.
    private func startMothership(at now: TimeInterval) {
        multiballActive = true
        mothershipMultiball = true
        releaseScoop = scoops.first                       // the Hangar
        pendingReleases += TableLayout.mothershipExtraBalls
        nextReleaseAt = now + TableLayout.multiballReleaseInterval
        multiballSaveUntil = now + TableLayout.mothershipBallSaveSeconds
    }

    /// Releases balls one at a time from the release scoop, and ends multiball when one ball
    /// is left. A Mothership that isn't destroyed by then escapes.
    private func updateMultiball(_ now: TimeInterval) {
        guard multiballActive else { return }
        if pendingReleases > 0, now >= nextReleaseAt, let scoop = releaseScoop ?? abductionScoop, !isHolding(scoop) {
            let ball = Ball(at: scoop.position)
            ball.scoopIgnoreUntil = now + TableLayout.scoopRecapture
            addChild(ball)
            balls.append(ball)
            ball.physicsBody?.velocity = scoop.ejectVelocity
            scoop.flash()
            pendingReleases -= 1
            nextReleaseAt = now + TableLayout.multiballReleaseInterval
        }
        if pendingReleases == 0, balls.count <= 1 {
            multiballActive = false
            multiballSaveUntil = 0
            if mothershipMultiball {
                mothershipMultiball = false
                handle(campaign.mothershipEscaped())     // .none if it was destroyed
            }
        }
    }

    /// A short dip in the table's lighting when a ball is lost.
    private func dimTable() {
        dimmer.removeAllActions()
        dimmer.run(.sequence([
            .fadeAlpha(to: LessFlashing.pick(0.5, 0.3), duration: LessFlashing.pick(0.08, 0.4)),
            .wait(forDuration: 0.35),
            .fadeAlpha(to: 0, duration: 0.45),
        ]))
    }

    /// Whether some ball is already sitting in this scoop.
    private func isHolding(_ scoop: Scoop) -> Bool {
        balls.contains(where: { $0.heldIn === scoop })
    }

    /// Drops targets that were hit this frame; when the whole bank is down, award the bonus,
    /// light the kickback and raise the bank again after a moment.
    private func updateDropTargets(_ now: TimeInterval) {
        if !pendingDrops.isEmpty {
            pendingDrops.forEach { $0.drop() }
            pendingDrops.removeAll()
            if bankResetAt == nil, dropTargets.allSatisfy({ $0.isDown }) {
                award(Points.fighterBank)
                setKickback(lit: true)
                #if DEBUG
                playLab?.objective("kickbackLit", now: gameTime)
                #endif
                showBanner("KICKBACK LIT")
                handle(campaign.fighterBankCompleted())   // Wave 2: on to the Defense Cannon
                rampHaptic.impactOccurred()
                for t in dropTargets { fx(t.position, Effects.fighterRed, count: 24, speed: 260, life: 0.6) }
                cameraRig.shake(strength: 6, duration: 0.4)
                sfx(.bank)
                bankResetAt = now + TableLayout.dropTargetResetDelay
            }
        }
        if let due = bankResetAt, now >= due {
            bankResetAt = nil
            dropTargets.forEach { $0.raise() }
        }
    }

    /// Puts a new ball on the plunger and opens the launch gate for it.
    private func placeBallOnPlunger() {
        setGate(closed: false)
        ballLaunched = false
        wasOnPlunger = false
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // round 8: a tilt ends here
        launchedAt = nil
        if !rollovers.isEmpty {
            setSkillLane(Int.random(in: 0..<rollovers.count, using: &labRandom))   // skill shot: plunge into the ringed lane
        }
        let r = TableLayout.ballRadius
        let ball = Ball(at: CGPoint(x: TableLayout.laneCenterX, y: TableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
        servedBall = ball
    }

    private func removeBall(_ ball: Ball) {
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
        if servedBall === ball { servedBall = nil }
    }

    private func removeAllBalls() {
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
        servedBall = nil
    }

    /// True while this ball is sitting in the plunger lane waiting to launch.
    private func isOnPlunger(_ ball: Ball) -> Bool {
        ball.position.x > TableLayout.laneWallX
            && ball.position.y < TableLayout.plungerRestTop + TableLayout.ballRadius * 3
    }

    /// The ball waiting on the plunger, if any.
    private var plungerBall: Ball? {
        balls.first(where: { isOnPlunger($0) })
    }

    private var isBallOnPlunger: Bool { plungerBall != nil }

    /// Improve mode: this game's drains by way out, for the pause card (nil while Improve is off).
    var drainTally: [(label: String, count: Int)]? { settings.improveOn ? drainReplay?.tallyColumns : nil }

    /// Improve mode: this game's made shots, one cell per shot in the colour key (nil while Improve is off).
    var shotMeter: [(label: String, count: Int, color: SKColor)]? {
        guard settings.improveOn else { return nil }
        return ShotMeter.cells(GiCoachBands.key, counts: shotCounts)
    }

    func newGame() {
        drainReplay?.resetTally()
        shotCounts = [:]
        fpsLow = 0                                 // the frame-rate counter's "low" is per game
        #if DEBUG
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil                              // a new game (or Menu) stops the Shot Lab
        if !playLabStarting { stopPlayLab(saving: true) }   // and the Play Lab, unless it's starting its next game
        #endif
        isAttractMode = false
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        removeAllBalls()
        nextBallAt = nil
        plunger.position = TableLayout.plungerRestPosition
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        pendingDrops.removeAll()
        bankResetAt = nil
        dropTargets.forEach { $0.raise() }
        setKickback(lit: false)                  // a new game earns its kickback from the fighter bank
        lockedBalls = 0
        multiballActive = false
        mothershipMultiball = false
        multiballSaveUntil = 0
        releaseScoop = nil
        pendingReleases = 0
        shipsDown = 0
        shipsThisBall = 0
        rampsThisBall = 0
        bonusStart = nil
        shieldsUsed = false
        lastShotAt = nil
        bannerClearAt = nil
        outlaneSaveLit = false
        campaign.reset()                        // the campaign restarts at Wave 1 every game
        invaders.reset()
        game.reset()
        placeBallOnPlunger()
        refreshCamera()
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

    /// Bottom-right of the screen, where the plunger sits in both camera modes.
    private func isInPlungerZone(_ p: CGPoint, of view: UIView) -> Bool {
        let b = view.bounds
        return p.x > b.width * TableLayout.plungerZoneMinX && p.y > b.height * TableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                // Screen points dragged down → world points at the current zoom, so the plunger tracks the finger.
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), TableLayout.plungerMaxPull)
                plunger.position.y = TableLayout.plungerRestPosition.y - plungerPull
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
        if shotLab != nil { return }               // the Shot Lab robot is flipping
        #endif
        var left = activeTouches.values.contains(.left) || padLeft
        var right = activeTouches.values.contains(.right) || padRight
        #if DEBUG
        left = left || robotLeft
        right = right || robotRight
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }      // round 8: tilted — dead flippers until the next ball
        // Lane change: each new flipper press shifts the lit U-F-O lanes that way.
        if left && !leftFlipper.isPressed { rotateLanes(by: -1); sfx(.flipper) }
        if right && !rightFlipper.isPressed { rotateLanes(by: 1); sfx(.flipper) }
        if left && !leftFlipper.isPressed { coachFlip(0) }
        if right && !rightFlipper.isPressed { coachFlip(1) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
        upperFlipper?.isPressed = right
    }

    /// Shifts which lanes are lit: -1 = one lane left, +1 = one lane right (wrapping).
    private func rotateLanes(by step: Int) {
        guard lanesResetAt == nil, !rollovers.isEmpty else { return }
        let lit = rollovers.map { $0.isLit }
        let n = lit.count
        for (i, lane) in rollovers.enumerated() {
            lane.isLit = lit[((i - step) % n + n) % n]
        }
    }

    private func rollOver(_ lane: Rollover, at now: TimeInterval) {
        // Skill shot: the first lane after launch decides it, hit or miss.
        if let skill = skillLane, ballLaunched {
            let hit = rollovers.indices.contains(skill) && rollovers[skill] === lane
            setSkillLane(nil)
            if hit {
                game.add(Points.skillShot)
                bigHaptic.impactOccurred()
                fx(lane.position, Effects.gold, count: 30, speed: 260, life: 0.7, size: 0.35)
                sfx(.skillShot)
                cameraRig.shake(strength: 4, duration: 0.3)
                #if DEBUG
                playLab?.objective("skillShot", now: gameTime)
                #endif
                showBanner("SKILL SHOT")
            }
        }
        guard lanesResetAt == nil else { return }   // lanes are blinking "complete"
        if lane.isLit {
            award(Points.laneRepeat)
            return
        }
        lane.isLit = true
        award(Points.laneLit)
        sfx(.rollover)
        if rollovers.allSatisfy({ $0.isLit }) {
            // All three lit: blink, clear, and raise the multiplier (max 5x).
            rampHaptic.impactOccurred()
            lanesResetAt = now + 0.6
            if game.raiseMultiplier() {
                showBanner("\(game.multiplier)X")
                sfx(.multiplier)
            }
            handle(campaign.lanesCompleted())        // also lights the Hangar for the next wave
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

    /// Drops every held touch: flippers fall, the plunger returns without firing.
    // MARK: Improve mode (2026-10-26)

    /// The flip-spot coach: the two lower flippers at rest with GI's Shot Lab bands (GiCoachBands). The upper flipper
    /// has no Shot Lab sweep, so no marks.
    private func buildCoach() {
        let rest = TableLayout.flipperRestAngle
        let lower = { (pivot: CGPoint, pointsLeft: Bool, b120: [FlipCoach.Band], b60: [FlipCoach.Band]) in
            FlipCoach.Flipper(pivot: pivot, pointsLeft: pointsLeft, restAngle: rest,
                              length: TableLayout.flipperLength, pivotRadius: TableLayout.flipperPivotRadius,
                              tipRadius: TableLayout.flipperTipRadius, bands120: b120, bands60: b60)
        }
        let c = FlipCoach(flippers: [lower(TableLayout.leftFlipperPivot, false, GiCoachBands.left120, GiCoachBands.left60),
                                     lower(TableLayout.rightFlipperPivot, true, GiCoachBands.right120, GiCoachBands.right60)],
                          ballRadius: TableLayout.ballRadius)
        c.isHidden = true
        addChild(c)
        coach = c
    }

    /// Shown while Improve is on in a real game (not on the menu, not for the lab robots).
    private func updateCoachVisibility() {
        guard let coach else { return }
        var show = settings.improveOn && !isAttractMode
        #if DEBUG
        if playLab != nil || shotLab != nil { show = false }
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

    /// The lit arrows, by lamp name ("bank" is the fighter bank).
    private func litShots() -> Set<String> {
        Set(["hangar", "rightRamp", "leftRamp", "orbit", "abduction", "bank"].filter { name in
            switch lamps.state(of: "arrow." + name) {
            case .on?, .blink?, .fastBlink?: return true
            default: return false
            }
        })
    }

    /// A flipper went up: the coach flashes the band the ball was in (0 left, 1 right).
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
        plunger?.position = TableLayout.plungerRestPosition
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
        plunger?.position = TableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releasePlunger() {
        let maxPull = TableLayout.plungerMaxPull
        let power = plungerPull < 4 ? TableLayout.tapLaunchPower : plungerPull / maxPull

        if let body = plungerBall?.physicsBody {
            let speed = TableLayout.minLaunchSpeed
                + power * (TableLayout.maxLaunchSpeed - TableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
        }
        plunger.run(.move(to: TableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    /// Game controller, every frame of play (Pinball Lab, as on Table 03): shoulders/triggers flip, A held or the
    /// right stick pulled down works the plunger (released = launch, with the furthest pull reached). Touches keep working.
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
            plungerPull = pull * TableLayout.plungerMaxPull
            plunger.position.y = TableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            // A quick press of A (under 4 pt of pull) is a medium launch; a stick barely nudged does nothing.
            let peak = padPeakPull * TableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = TableLayout.plungerRestPosition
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
            updateShotLab(CGFloat(step), now: now)
            return
        }
        #endif
        if isAttractMode {                      // menu: only the lamps run
            lamps.update(time: now)
            return
        }

        // Drive the flippers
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
        updateKickback()
        updateLanes(gameTime)
        updateDiverter()
        updateScoops(gameTime)
        updateMultiball(gameTime)
        updateDropTargets(gameTime)
        updateRules(gameTime)
        updateBonus(gameTime)
        handle(campaign.tick(step, active: ballLaunched && launchedAt != nil && !balls.isEmpty))
        invaders.sync(with: campaign)
        updateLampStates()
        lamps.update(time: gameTime)

        // Launch = the frame the served ball leaves the plunger area. Starts the Shields Up
        // and skill-shot clocks.
        var onPlunger = false
        if let served = servedBall { onPlunger = isOnPlunger(served) }
        if wasOnPlunger && !onPlunger && servedBall != nil {
            ballLaunched = true
            launchedAt = now
            sfx(.launch)
        }
        wasOnPlunger = onPlunger
        updateGate()

        // Drain check: remove every ball that has gone off the bottom. The player only loses
        // a ball when the last one in play is gone.
        rescueOffTable(now)
        let drained = balls.filter { $0.position.y < -TableLayout.ballRadius * 3 }
        if !drained.isEmpty {
            let rightOutlane = drained.contains { $0.inRightOutlane }
            if let drainReplay, !drainReplay.isHidden {
                drained.forEach { drainReplay.drained(ObjectIdentifier($0), at: $0.position) }
            }
            drained.forEach { removeBall($0) }
            if !nudge.tilted, multiballActive, now < multiballSaveUntil {   // round 8b′: a tilt ends the saves
                // Mothership ball save: each drained ball comes back out of the Hangar.
                if pendingReleases == 0 { nextReleaseAt = now + 0.5 }
                pendingReleases += drained.count
                showBanner("BALL SAVED"); sfx(.ballSave)
            }
            if balls.isEmpty, pendingReleases == 0 {
                // Improve: the last ball is gone, so pull back to the full table for its replay (never while
                // other balls are still in play or a ball save is firing one back).
                if let drainReplay, !drainReplay.isHidden { replayCameraUntil = now + 3.0 }
                setSkillLane(nil)
                lastShotAt = nil
                if !nudge.tilted, !shieldsUpNow, outlaneSaveLit, rightOutlane {
                    // Right outlane save (M7 v5): used up; the ball comes back, nothing lost.
                    outlaneSaveLit = false
                    game.ballSaved()
                    showBanner("OUTLANE SAVE"); sfx(.ballSave)
                    bigHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else if shieldsUpNow, !nudge.tilted {
                    // Shields Up: this ball comes back once, nothing lost.
                    shieldsUsed = true
                    game.ballSaved()
                    showBanner("BALL SAVED"); sfx(.ballSave)
                    bigHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else {
                    shieldsUsed = false              // the next ball gets its own save
                    outlaneSaveLit = false           // the outlane save lasts for the ball it was earned on
                    dimTable()
                    startBonus(at: now)              // the ball is lost once the bonus has counted
                    cameraRig.shake(strength: 4, duration: 0.3)
                    sfx(.drain)
                }
            }
        }

        // Short pause, then serve the next ball
        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            placeBallOnPlunger()
        }

        #if DEBUG
        checkPlayLabGame(now)
        #endif

        // Keep the HUD hint in sync (only write when it changes)
        let waiting = isBallOnPlunger
        if game.ballOnPlunger != waiting {
            game.ballOnPlunger = waiting
        }
    }

    /// 2026-11-02: hot inlane feeds — a ball rolling down an inlane is held to InlaneGovernor.maxSpeed (800 pt/s) so a
    /// held-up flipper can trap it (wire returns used to reach the flipper at ~1,050). Runs in play and in the labs.
    private func governInlanes() {
        for ball in balls where ball.isOnFloor {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: TableLayout.leftLaneGuide, mirrorSum: TableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    // MARK: - Keeping the ball on the table (Lab v12)

    /// A fast ball that stepped through a wall goes back in front of it and bounces. Before updateRampLayer, which
    /// overwrites `previousPosition`. `-override "Gi.walls=0"` turns this, the ramps' new check and the rescue off (labs).
    private func keepOnTable(_ ball: Ball) {
        guard ball.isOnFloor, ball.heldIn == nil, let body = ball.physicsBody, LabOverrides.on("Gi.walls"),
              let kept = wallKeeper.kept(from: ball.previousPosition, to: ball.position, velocity: body.velocity) else { return }
        #if DEBUG
        print("LAB: GI walls: kept a ball at (\(Int(kept.position.x)), \(Int(kept.position.y))) at \(String(format: "%.1f", gameTime))")
        #endif
        ball.position = kept.position
        body.velocity = kept.velocity
    }

    /// Puts a ball that left its ramp past the outer wall back inside, on the floor. False if no wall is in between: a ball
    /// that rolls by the mouth counts as on the ramp for a moment too, and is left alone.
    private func dropOffRamp(_ ball: Ball, from spot: CGPoint) -> Bool {
        guard let body = ball.physicsBody,
              let kept = wallKeeper.kept(from: spot, to: ball.position, velocity: body.velocity) else { return false }
        #if DEBUG
        print("LAB: GI walls: off the ramp at (\(Int(ball.position.x)), \(Int(ball.position.y))) at \(String(format: "%.1f", gameTime))")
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
        guard !nudge.tilted, LabOverrides.on("Gi.walls") else { offTable.removeAll(); return }
        var out: [ObjectIdentifier: TimeInterval] = [:]
        for ball in balls where ball.heldIn == nil {
            let id = ObjectIdentifier(ball), p = ball.position
            guard wallKeeper.isOutside(p) || (offTable[id] != nil && p.y < TableLayout.drainEdgeY) else { continue }
            let since = offTable[id] ?? now
            guard now - since >= 0.5 || p.y < -TableLayout.ballRadius * 3 || !p.y.isFinite else {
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
            if multiballActive {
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
        if LabOverrides.on("Gi.blocks") { freeInlaneJams() }
        if LabOverrides.on("Gi.bankPush") { freeFighterBank() }
        for ball in balls {
            keepOnTable(ball)
            updateRampLayer(ball)
            guard let body = ball.physicsBody else { continue }
            // Lab v7: the flip assist (as on Monsoon and Lamplight), so a flip gives a floor ball its full speed at 60 Hz too.
            if ball.isOnFloor, ball.heldIn == nil {
                let r = TableLayout.ballRadius
                leftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                rightFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                upperFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
            }
            let v = body.velocity
            let speed = hypot(v.dx, v.dy)
            let maxSpeed = ball.layer == .rampDown ? TableLayout.rampReturnMaxSpeed : TableLayout.maxBallSpeed
            if speed > maxSpeed {
                let scale = maxSpeed / speed
                body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
            }
            ball.updateLook()                            // M8: highlight + shadow stay put as it rolls
        }
    }

    /// Lab v10: two or more balls still for a second at the bend of an inlane are jammed (`TableLayout.inlaneJamZone`): all but
    /// the lowest get a push back up the lane, and the lowest rolls out to the flipper.
    private func freeInlaneJams() {
        for right in [false, true] {
            let still = balls.filter { ball in
                guard ball.isOnFloor, ball.heldIn == nil, let v = ball.physicsBody?.velocity, hypot(v.dx, v.dy) < 20 else { return false }
                return TableLayout.inlaneJamZone.contains(right ? TableLayout.mirrored(ball.position) : ball.position)
            }
            guard still.count > 1 else { inlaneStillSince[right] = nil; continue }
            guard let since = inlaneStillSince[right] else { inlaneStillSince[right] = gameTime; continue }
            guard gameTime - since >= TableLayout.inlaneJamSeconds else { continue }
            inlaneStillSince[right] = nil
            for ball in still.sorted(by: { $0.position.y < $1.position.y }).dropFirst() {
                ball.physicsBody?.velocity = CGVector(dx: 0, dy: TableLayout.inlaneJamPush)
            }
            #if DEBUG
            print("GI inlane jam freed: \(right ? "right" : "left"), \(still.count) balls, at \(String(format: "%.1f", gameTime))")
            #endif
        }
    }

    /// Lab v11: a ball lying still behind the fighter targets for a second goes back in front of them, rolling away.
    private func freeFighterBank() {
        var resting: [ObjectIdentifier: TimeInterval] = [:]
        for ball in balls {
            guard ball.isOnFloor, ball.heldIn == nil, let body = ball.physicsBody, hypot(body.velocity.dx, body.velocity.dy) < 20,
                  TableLayout.fighterBankInside.contains(ball.position) else { continue }
            let since = fighterBankRests[ObjectIdentifier(ball)] ?? gameTime
            if gameTime - since < TableLayout.fighterBankRestSeconds {
                resting[ObjectIdentifier(ball)] = since
                continue
            }
            #if DEBUG
            print("GI fighter bank: ball freed from (\(Int(ball.position.x)), \(Int(ball.position.y))) at \(String(format: "%.1f", gameTime))")
            #endif
            ball.position.x = TableLayout.fighterBankFrontX
            body.velocity = CGVector(dx: -TableLayout.fighterBankPush, dy: 0)
        }
        fighterBankRests = resting
    }

    /// The camera moves last, after physics, so it frames where the ball is this frame.
    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        tableLabels.fit(cameraScale: cameraRig.node.xScale)
        dimmer.size = size
        placeBuildTag()
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        if a.categoryBitMask == PhysicsCategory.ball {
            ballBody = a; other = b
        } else if b.categoryBitMask == PhysicsCategory.ball {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? Ball, ballNode.isOnFloor,
              let node = other.node else { return }

        switch other.categoryBitMask {
        case PhysicsCategory.bumper:
            if let bumper = node as? Bumper,
               bumper.hit(ball: ballBody, ballPosition: ballNode.position, at: gameTime) {
                award(Points.bumper)
                hitHaptic.impactOccurred()
                let mid = CGPoint(x: (ballNode.position.x + bumper.position.x) / 2, y: (ballNode.position.y + bumper.position.y) / 2)
                fx(mid, Effects.gold, count: 12, speed: 200, life: 0.3)
                cameraRig.shake(strength: 2, duration: 0.15)
                sfx(.bumper)
                if let index = bumpers.firstIndex(where: { $0 === bumper }) {
                    handle(campaign.bumperHit(index))     // Mothership shields (M7 round 4)
                }
                labEvent("bumper")
            }

        case PhysicsCategory.rollover:
            if let lane = node as? Rollover {
                rollOver(lane, at: gameTime)
                labEvent("lane")
            }

        case PhysicsCategory.target:
            if let target = node as? DropTarget, target.registerHit() {
                award(Points.dropTarget)
                addShipDown()
                fx(target.position, Effects.fighterRed, count: 16, speed: 220, life: 0.4)
                cameraRig.shake(strength: 2.5, duration: 0.2)
                sfx(.dropTarget)
                pendingDrops.append(target)
                labEvent("fighter")
                hitHaptic.impactOccurred(intensity: 0.7)
            }

        case PhysicsCategory.slingshot:
            // The kicking face is a child of the Slingshot node.
            if let sling = node.parent as? Slingshot, sling.hit(ball: ballBody, at: gameTime) {
                award(Points.slingshot)
                hitHaptic.impactOccurred(intensity: 0.6)
                fx(ballNode.position, Effects.orange, count: 8, speed: 160, life: 0.25, size: 0.22)
                sfx(.sling)
                labEvent("sling")
            }
        default:
            break
        }
    }
}

extension TableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        // SpriteKit calls this on the main thread during the frame.
        MainActor.assumeIsolated {
            handleContact(contact)
        }
    }
}

#if DEBUG
// MARK: - Shot Lab host (M10 v12)

extension TableScene: ShotLabHost {
    var shotLabTableName: String { shotLabBankDown && shotLab != nil ? "Grey Invasion (bank down)" : "Grey Invasion" }

    /// Left and right flippers. The cradle point is just above each flipper held up (30° above
    /// horizontal), 40 pt out from the pivot; the ball rolls back into the crook and settles.
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = TableLayout.flipperTravel - TableLayout.flipperRestAngle      // 30° above horizontal
        let along: CGFloat = 40, above: CGFloat = 14
        let l = TableLayout.leftFlipperPivot
        let left = CGPoint(x: l.x + along * cos(up) - above * sin(up), y: l.y + along * sin(up) + above * cos(up))
        let right = CGPoint(x: TableLayout.mirrorSum - left.x, y: left.y)
        // Round 15: the inlane and drop starts for the lower pair (the inlane is 54–88, its mirror 480–514).
        let ix = TableLayout.laneGuideX + 17, iy = TableLayout.laneGuideTop + 10
        let r = TableLayout.rightFlipperPivot
        return [ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                    starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "right", pivot: r, cradle: right,
                                    starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: TableLayout.mirrorSum - ix, inlaneTopY: iy))]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        if index == 0 {
            leftFlipper.isPressed = pressed
        } else {
            rightFlipper.isPressed = pressed
            upperFlipper?.isPressed = pressed                  // the upper flipper is on the right button
        }
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = Ball(at: point)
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
        pendingReleases = 0
        multiballActive = false
        mothershipMultiball = false
        nextBallAt = nil
        pendingDrops.removeAll()
        bankResetAt = nil
        dropTargets.forEach { $0.raise() }
        if shotLabBankDown, shotLab != nil { dropTargets.forEach { $0.drop() } }   // round 16a: the bank-down sweep
        lanesResetAt = nil
        rollovers.forEach { $0.isLit = false }
        setKickback(lit: false)
    }

    /// Just below the Hangar's catch circle (v4: where do near misses pass?).
    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "hangar", y: TableLayout.hangarCenter.y - TableLayout.scoopCaptureRadius - 2)]
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }
}
#endif

// MARK: - Play Lab host (debug builds)

#if DEBUG
extension TableScene: PlayLabHost {
    var playLabTableName: String { shotLabTableName }
    var playLabBallRadius: CGFloat { TableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }

    /// The invasion as the How to Play tells it: light the Hangar, three waves, the Mothership; plus the side goals.
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "hangarLit", text: "Light the Hangar (all three U-F-O lanes, or 3 ramps)"),
         PlayObjective(name: "wave1", text: "Start Wave 1 (shoot the lit Hangar)"),
         PlayObjective(name: "wave1Cleared", text: "Clear Wave 1 · Scout Saucers (2 lit shots in 30 s)"),
         PlayObjective(name: "wave2Cleared", text: "Clear Wave 2 · Fighter Squadron (the bank, then the Defense Cannon)"),
         PlayObjective(name: "wave3Cleared", text: "Clear Wave 3 · Abductors (save 3 cows: the Abduction scoop or the right ramp)"),
         PlayObjective(name: "mothership", text: "Start the Mothership finale"),
         PlayObjective(name: "coreOpen", text: "Knock out all three shield generators"),
         PlayObjective(name: "coreHit", text: "Hit the core (a ramp while it's open)"),
         PlayObjective(name: "mothershipDestroyed", text: "Destroy the Mothership (3 core hits)"),
         PlayObjective(name: "extraBall", text: "Collect the Extra Ball at the Hangar"),
         PlayObjective(name: "lock", text: "Lock a ball in the Abduction scoop"),
         PlayObjective(name: "multiball", text: "Start Abduction multiball (3 locks)"),
         PlayObjective(name: "jackpot", text: "Tractor Beam jackpot in multiball"),
         PlayObjective(name: "kickbackLit", text: "Light the kickback (the whole fighter bank)"),
         PlayObjective(name: "skillShot", text: "Plunge into the ringed U-F-O lane"),
         PlayObjective(name: "combo", text: "Two ramps or orbits within 3 s")]
    }

    /// Flip delays = the middle of each shot's window in the Shot Lab. Lab v8: the flip assist is 60 Hz only, so the
    /// 120 Hz delays are back to the pre-assist run (Shot Lab run 5, 2026-10-11 16-07, Hangar at y 650) and the 60 Hz ones
    /// are from the post-assist run (shotlab-grey-invasion-2026-10-22T23-38-45Z). The right flipper's abduction stays out
    /// at both rates (a 2-trial band on a same-side shot: 7/75 and 5/49 in Play Lab runs).
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = TableLayout.flipperRestAngle
        // shots60: the 60 Hz pass's windows (16.7 ms steps, same run).
        return [PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: TableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: false, cradle: specs[0].cradle, rightButton: false, upper: false,
                                 shots: PlayLabWindows.shots(table: "Grey Invasion", flipper: "left", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Grey Invasion", flipper: "left", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Grey Invasion", flipper: "left", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Grey Invasion", flipper: "left", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Grey Invasion", flipper: "left", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Grey Invasion", flipper: "left", sixty: true)),
                PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: TableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: specs[1].cradle, rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "Grey Invasion", flipper: "right", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "Grey Invasion", flipper: "right", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "Grey Invasion", flipper: "right", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "Grey Invasion", flipper: "right", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "Grey Invasion", flipper: "right", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "Grey Invasion", flipper: "right", sixty: true))]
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
            multiballActive = false
            mothershipMultiball = false
        }
        return ["wavesCleared": campaign.wavesCleared, "invasion": campaign.invasion, "locks": lockedBalls]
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
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: b.layer != .floor,
                               isHeld: b.heldIn != nil, onPlunger: isOnPlunger(b), id: ObjectIdentifier(b).hashValue)
        }, wanted: robotWanted(), lanes: lanesResetAt == nil && !rollovers.isEmpty
            ? PlayRobotView.Lanes(xs: rollovers.map { $0.position.x }, y: rollovers[0].position.y, lit: rollovers.map { $0.isLit })
            : nil,
           skillPlunge: PlayLabWindows.skillPlunge(table: "Grey Invasion", lane: skillLane, sixty: lab.robot?.pass == .hz60))
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge { applyNudge(direction) }       // round 8b: the robot nudges
        if cmd.left != robotLeft || cmd.right != robotRight {
            robotLeft = cmd.left
            robotRight = cmd.right
            updateFlippers()
        }
        if let power = cmd.plunge, isBallOnPlunger {
            plungerPull = power * TableLayout.plungerMaxPull
            releasePlunger()
        }
    }

    /// The shots the table wants, most wanted first: what the arrows say (fast-blink before blink), then the
    /// shots worth taking anyway.
    /// 2026-11-30 (Play Lab, playing with intent, step 2 — lab only): what the table is asking for, most important
    /// first. A running wave's targets; else the Hangar when it is lit (Extra Ball, start the wave) or the ramps that
    /// light it; then the lock and the kickback relight, which only blink between waves.
    var playLabGoals: [PlayGoal]? {
        var g: [PlayGoal] = []
        if abductionMultiball { g.append(PlayGoal(name: "jackpot", shots: ["rightRamp"])) }
        if campaign.phase == .running {
            if campaign.wantsFighterBank { g.append(PlayGoal(name: "wave2Fighters", shots: ["fighter"])) }
            let lit = Shot.allCases.filter { campaign.litShots.contains($0) }.map(\.rawValue)
            if !lit.isEmpty {
                let name = campaign.mothershipActive ? (campaign.coreOpen ? "mothershipCore" : "mothershipShields")
                    : "wave\(campaign.wave)"
                g.append(PlayGoal(name: name, shots: lit))
            }
        } else {
            if campaign.extraBallLit { g.append(PlayGoal(name: "extraBall", shots: ["hangar"])) }
            if campaign.phase == .ready {
                g.append(PlayGoal(name: "startWave", shots: ["hangar"]))
            } else {
                g.append(PlayGoal(name: "lightHangar", shots: ["rightRamp", "leftRamp"]))
            }
            if !multiballActive { g.append(PlayGoal(name: "lock", shots: ["abduction"])) }
            if !kickbackLit { g.append(PlayGoal(name: "kickback", shots: ["fighter"])) }
        }
        return g
    }

    private func robotWanted() -> [String] {
        let arrows: [(lamp: String, shot: String)] = [("arrow.hangar", "hangar"), ("arrow.rightRamp", "rightRamp"),
                                                      ("arrow.leftRamp", "leftRamp"), ("arrow.orbit", "orbit"),
                                                      ("arrow.abduction", "abduction"), ("arrow.bank", "fighter")]
        var w: [String] = []
        w += arrows.filter { lamps.state(of: $0.lamp) == .fastBlink }.map(\.shot)
        w += arrows.filter { lamps.state(of: $0.lamp) == .blink }.map(\.shot)
        playLabLit = Set(w)        // lit / asked for right now; what follows is filler
        w += ["hangar", "rightRamp", "leftRamp", "orbit", "abduction", "fighter"]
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
        lab.endGame(score: game.score, ballsPlayed: GameState.ballsPerGame - game.ballsLeft + (over ? 0 : 1),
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

extension TableScene: RulesLabHost {
    static let rulesScripts: [String: [RulesStep]] = {
        let cal: [(String, String)] = [
            ("hangar", "hangar"), ("abduction", "abduction"),
            ("rightRamp", "rightRamp"), ("leftRamp", "leftRamp"),
            ("fighter0", "fighter"), ("fighter1", "fighter"), ("fighter2", "fighter"), ("fighter3", "fighter"),
            ("orbit", "orbit"),
            ("lane0", "lane"), ("lane1", "lane"), ("lane2", "lane"),
            ("bumper", "bumper")
        ]
        // 2026-12-10 rules audit: every rule in docs/rules/greyinvasion.md is asserted here with exact values from
        // Campaign / Points / TableLayout. Score checks .markScore right before the scoring shot; the cannon ball is
        // parked by the .expect that sees the award, so the only extra points are the shot's own switch. A .wait(3.2)
        // before a ramp/orbit check keeps it out of the 3 s combo window (a combo doubles the ramp's 2,500).
        let noCombo: RulesStep = .wait(3.2)
        let rampsToLight: [RulesStep] = [.shot("leftRamp"), .shot("rightRamp"), .shot("leftRamp"), .expect("HANGAR LIT")]
        let fighters: [RulesStep] = [.shot("fighter0"), .shot("fighter1"), .shot("fighter2"), .shot("fighter3")]
        let lanes: [RulesStep] = [.shot("lane0"), .shot("lane1"), .shot("lane2")]
        // Knock the shields down to the last generator hit with Hangar shots (skipped once 1 hit is left, since a
        // stray bumper hit also counts), then the last one opens the core: 25,000 core open + 1,000 Hangar.
        func shieldsToCore(_ inv: Int) -> [RulesStep] {
            var s: [RulesStep] = []
            for _ in 0..<9 { s += [.shot("shieldHangar"), .expect("event:hangar")] }
            s += [.assertValue("shieldsLeft", 1...1), .assertFlag("coreOpen", false),
                  .markScore, .shot("hangar"), .expect("CORE OPEN! SHOOT A RAMP"),
                  .assertScoreRange((25_000 * inv + 1_000)...(25_000 * inv + 1_300)),
                  .assertFlag("coreOpen", true), noCombo]
            return s
        }
        // GI-SAV-03 "once per game": clear Wave 2 (and collect its Extra Ball) in Invasion 1 first.
        var mship: [RulesStep] = [.act("clearSkill")] + rampsToLight
            + [.shot("hangar"), .expect("WAVE 1: SCOUT SAUCERS"), .act("skipWave"), .expect("DEBUG: HANGAR LIT"),
               .shot("hangar"), .expect("WAVE 2: FIGHTER SQUADRON")] + fighters
            + [.expect("SHOOT THE DEFENSE CANNON"), .shot("leftRamp"), .expect("WAVE 2 CLEARED"),
               .assertFlag("extraBallLit", true), .shot("hangar"), .expect("EXTRA BALL"), .assertFlag("extraBallLit", false)]
        mship += [.act("mothership"), .expect("DEBUG: MOTHERSHIP LIT"),
                                  .assertFlag("wizardLit", true),
                                  .shot("hangar"), .expect("MOTHERSHIP!"),
                                  .wait(1.5), .assertBalls(2...2), .assertFlag("wizardActive", true),
                                  .assertValue("shieldsLeft", 9...9),            // 3 generators × 3 hits
                                  // GI-WIZ-02: a saucer bumper knocks a generator down too (and pays 100 + 1,000).
                                  .shot("bumper"), .expect("event:bumper"), .assertValue("shieldsLeft", 0...8),
                                  // A shield shot (orbit) hits the strongest generator.
                                  noCombo, .shot("orbit"), .expect("event:orbit"), .assertValue("shieldsLeft", 0...7)]
        mship += shieldsToCore(1)
        // GI-WIZ-03: core hit = 250,000 + the ramp's 2,500, and the shields come back up.
        mship += [.markScore, .shot("rightRamp"), .expect("CORE HIT! 2 TO GO"), .assertScoreRange(252_500...252_800),
                  .assertValue("coreHits", 1...1), .assertValue("shieldsLeft", 9...9), .assertFlag("coreOpen", false),
                  .shot("leftRamp"), .forbid("CORE HIT", 1.5)]               // a ramp with the shields up is no core hit
        mship += shieldsToCore(1)
        mship += [.markScore, .shot("leftRamp"), .expect("CORE HIT! 1 TO GO"), .assertScoreRange(252_500...252_800),
                  .assertValue("shieldsLeft", 9...9)]
        mship += shieldsToCore(1)
        // Third core hit: 250,000 + 1,000,000 destroy + 2,500 ramp; Invasion 2 starts back at Wave 1.
        mship += [.markScore, .shot("rightRamp"), .expect("MOTHERSHIP DESTROYED! INVASION 2"),
                  .assertScoreRange(1_252_500...1_252_800),
                  .assertValue("invasion", 2...2), .assertValue("wave", 1...1), .assertFlag("wizardActive", false),
                  // Invasion 2: campaign awards × 2. End the Mothership multiball (one ball drains), then take
                  // Wave 2 again: (10,000 cannon + 2 × 25,000 clear) × 2 + 2,500 ramp. The Extra Ball is once a game.
                  .act("drainOne"), .wait(1.0), .assertBalls(1...1), .act("clearSkill")]
        mship += rampsToLight + [.shot("hangar"), .expect("WAVE 1: SCOUT SAUCERS"),
                  .act("skipWave"), .expect("DEBUG: HANGAR LIT"), .assertValue("wave", 2...2),
                  .shot("hangar"), .expect("WAVE 2: FIGHTER SQUADRON")]
        mship += fighters + [.expect("SHOOT THE DEFENSE CANNON"), noCombo,
                  .markScore, .shot("leftRamp"), .expect("WAVE 2 CLEARED"), .assertScoreRange(122_500...122_800),
                  .assertFlag("extraBallLit", false)]

        var waves: [RulesStep] = [.act("clearSkill")]
        // GI-MOD-01 Wave 1: 2 random lit shots, 30 s; each hit 5,000 + 250 × whole seconds left (+ the shot's own
        // 1,000–2,500); the second also pays the 25,000 clear bonus.
        waves += rampsToLight + [.shot("hangar"), .expect("WAVE 1: SCOUT SAUCERS"),
                  .assertValue("litShots", 2...2), .assertValue("waveSeconds", 29...30),
                  noCombo, .assertValue("scoutValue", 11_000...11_750),   // 26–28 s left after the waits
                  .markScore, .shot("waveLit"), .expect("SCOUT DOWN"), .assertScoreRange(11_500...14_250),
                  .assertValue("litShots", 1...1),
                  noCombo, .markScore, .shot("waveLit"), .expect("WAVE 1 CLEARED"),
                  // scout 5,000 + 250 × (20…26 s) + 25,000 clear + shot 1,000…2,500
                  .assertScoreRange(36_000...39_000), .assertFlag("hangarLit", false)]
        // GI-MOD-03 Wave 2 (untimed): the Defense Cannon isn't lit until the whole fighter bank is down.
        waves += rampsToLight + [.shot("hangar"), .expect("WAVE 2: FIGHTER SQUADRON"),
                  .shot("fighter0"), .shot("fighter1"), .shot("fighter2"),
                  .shot("leftRamp"), .forbid("WAVE 2 CLEARED", 1.5),
                  .forbid("ESCAPED", 32),                                   // no clock on Wave 2
                  // GI-SAV-02 on the way: the last fighter pays 250 + 5,000 bank and lights the kickback.
                  .markScore, .shot("fighter3"), .expect("SHOOT THE DEFENSE CANNON"), .expect("KICKBACK LIT"),
                  .assertScoreRange(5_250...5_400), .assertFlag("kickbackLit", true),
                  noCombo, .markScore, .shot("leftRamp"), .expect("WAVE 2 CLEARED"),
                  .assertScoreRange(62_500...62_800),                       // 10,000 + 2 × 25,000 + 2,500 ramp
                  .assertFlag("extraBallLit", true)]
        // GI-SAV-03: with the Hangar lit for Wave 3, the Hangar collects the Extra Ball first.
        waves += rampsToLight + [.act("markBalls"), .shot("hangar"), .expect("EXTRA BALL"), .forbid("WAVE 3", 1.0),
                  .assertFlag("extraBallLit", false), .assertValue("ballsGained", 1...1), .assertFlag("hangarLit", true),
                  .shot("hangar"), .expect("WAVE 3: ABDUCTORS")]
        // GI-MOD-04 Wave 3: the scoop saves a cow (7,500 + 1,500 scoop) and never locks; 20 s per cow.
        waves += [.markScore, .shot("abduction"), .forbid("BALL LOCKED", 2.0), .expect("COW SAVED"),
                  .assertScoreRange(9_000...9_300), .assertValue("locks", 0...0), .assertValue("cowsSaved", 1...1),
                  .forbid("COW ABDUCTED", 17.0), .expect("COW ABDUCTED"),     // the next abductor's 20 s run out
                  .assertValue("cowsSaved", 1...1),
                  noCombo, .markScore, .shot("rightRamp"), .expect("COW SAVED"), .assertScoreRange(10_000...10_300),
                  noCombo, .markScore, .shot("rightRamp"), .expect("WAVE 3 CLEARED"),
                  .assertScoreRange(85_000...85_300),                       // 7,500 + 3 × 25,000 + 2,500 ramp
                  .assertValue("wave", 4...4)]

        return [
            "calibrate": cal.flatMap { [.wait(0.5), .shot($0.0), .expect("event:" + $0.1)] },
            // GI-PRG-01: 3 ramps light the Hangar, 2 don't.
            "hangarRamps": [.act("clearSkill"), .shot("leftRamp"), .shot("rightRamp"), .forbid("HANGAR LIT", 1.5),
                            .assertFlag("hangarLit", false), .shot("leftRamp"), .expect("HANGAR LIT"),
                            .assertFlag("hangarLit", true)],
            // GI-PRG-02: the three U-F-O lanes light the Hangar at once (and raise the multiplier).
            "hangarLanes": [.act("clearSkill"), .shot("lane0"), .shot("lane1"), .forbid("HANGAR LIT", 1.5),
                            .assertFlag("hangarLit", false), .shot("lane2"), .expect("HANGAR LIT"), .expect("2X"),
                            .assertFlag("hangarLit", true), .assertMultiplier(2)],
            // GI-BON-01: +1X per completed U-F-O lanes set, capped at 5X, back to 1X when the ball is lost.
            // GI-SAV-02: the fighter bank pays 4 × 250 + 5,000 and lights the kickback.
            "lanes": [.act("clearSkill"), .assertMultiplier(1),
                      .markScore, .shot("lane0"), .expect("event:lane"), .assertScoreRange(500...600)]
                     + [.shot("lane1"), .shot("lane2"), .expect("2X"), .assertMultiplier(2)]
                     + lanes + [.expect("3X"), .assertMultiplier(3)]
                     + lanes + [.expect("4X"), .assertMultiplier(4)]
                     + lanes + [.expect("5X"), .assertMultiplier(5)]
                     + lanes + [.forbid("6X", 1.5), .assertMultiplier(5)]
                     + [.markScore, .shot("lane0"), .expect("event:lane"), .assertScoreRange(2_500...3_000)]  // 500 × 5
                     + [.act("multiplier1")]
                     + (0..<3).flatMap { i -> [RulesStep] in
                         [.markScore, .shot("fighter\(i)"), .expect("event:fighter"), .assertScoreRange(250...300)] }
                     + [.markScore, .shot("fighter3"), .expect("KICKBACK LIT"), .assertFlag("kickbackLit", true),
                        .assertScoreRange(5_250...5_300)]                   // 250 + 5,000 bank
                     + [.act("multiplier5"), .act("expireSave"), .act("markBalls"), .drain, .wait(3.0),
                        .assertMultiplier(1), .assertValue("ballsGained", -1...(-1))],
            "waves": waves,
            // GI-MOD-02: the real 30 s Wave 1 clock runs out: the scouts escape, the Hangar stays lit, and the
            // Hangar restarts Wave 1.
            "waveTimeout": [.act("clearSkill")] + rampsToLight
                           + [.shot("hangar"), .expect("WAVE 1: SCOUT SAUCERS"),
                              .forbid("SCOUTS ESCAPED", 27.5), .expect("SCOUTS ESCAPED"),
                              .assertFlag("hangarLit", true), .assertValue("wave", 1...1), .assertValue("litShots", 0...0),
                              .shot("hangar"), .expect("WAVE 1: SCOUT SAUCERS"), .assertValue("litShots", 2...2)],
            "mothership": mship,
            // GI-WIZ-04: one ball draining (after the 15 s Mothership ball save) ends it: it escapes, the Hangar
            // relights for the Mothership, and the core hits made so far are kept.
            "mothershipEscape": [.act("clearSkill"), .act("mothership"), .expect("DEBUG: MOTHERSHIP LIT"),
                                 .shot("hangar"), .expect("MOTHERSHIP!"), .wait(1.5), .assertBalls(2...2)]
                                + shieldsToCore(1)
                                + [.shot("rightRamp"), .expect("CORE HIT! 2 TO GO"), .assertValue("coreHits", 1...1),
                                   .wait(14), .act("drainOne"), .forbid("BALL SAVED", 1.0), .expect("MOTHERSHIP ESCAPED"),
                                   .assertFlag("wizardActive", false), .assertFlag("wizardLit", true),
                                   .assertFlag("hangarLit", true), .assertValue("coreHits", 1...1),
                                   .shot("hangar"), .expect("MOTHERSHIP!"), .assertValue("coreHits", 1...1)],
            // GI-MB-01 / GI-MB-02: 3 locks (5,000 + 1,500 scoop each; the third starts multiball, 10,000 + 1,500),
            // the Tractor Beam is the 50,000 jackpot only during Abduction Multiball.
            "multiball": [.act("clearSkill"), .shot("rightRamp"), .forbid("JACKPOT", 1.5), noCombo,
                          .markScore, .shot("abduction"), .expect("BALL LOCKED"), .assertScoreRange(6_500...6_700),
                          .assertValue("locks", 1...1),
                          .wait(1.0), .markScore, .shot("abduction"), .expect("BALL LOCKED"),
                          .assertScoreRange(6_500...6_700), .assertValue("locks", 2...2),
                          .wait(1.0), .markScore, .shot("abduction"), .expect("MULTIBALL"),
                          .assertScoreRange(11_500...11_700),
                          .wait(1.5), .assertBalls(2...4), .assertFlag("multiball", true), .assertValue("locks", 0...0),
                          .markScore, .shot("rightRamp"), .expect("JACKPOT"),
                          .assertScoreRange(52_500...52_800)],               // 50,000 + 2,500 ramp
            // GI-SKL-01 and GI-MOD-01, the draws: each U-F-O lane is ringed as often, and so is each pair of Wave 1's shots.
            "chance": [.assertRate("skillLane", seed: 2, trials: 3_000, chances: ["0": 1.0 / 3, "1": 1.0 / 3, "2": 1.0 / 3]),
                       .assertRate("scouts", seed: 2, trials: 20_000, chances: RulesLab.evenPairs(Shot.allCases.map(\.rawValue)))],
            // GI-SKL-01: the ringed lane right after launch is 10,000 (+ the 500 lane); any other lane is no skill shot.
            "skillShot": [.act("armSkill"), .markScore, .shot("lane0"), .expect("SKILL SHOT"),
                          .assertScoreRange(10_500...10_700),
                          .act("armSkill"), .shot("lane1"), .forbid("SKILL SHOT", 1.5)],
            // GI-BON-02: bonus = ships × 1,000 + ramps × 500, × the multiplier, then the ball is lost.
            "bonus": [.act("clearSkill"), .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("2X"),
                      .shot("leftRamp"), noCombo, .shot("rightRamp"), .expect("event:rightRamp"),
                      .act("expireSave"), .act("markBalls"), .markScore, .drain, .wait(3.0),
                      .assertScoreRange(2_000...2_000),                     // 2 ramps × 500 × 2X
                      .assertValue("ballsGained", -1...(-1)), .assertMultiplier(1)],
            // GI-SAV-01: Shields Up saves a drain in the first 10 s after launch (ballsLeft and multiplier kept);
            // after 10 s the ball is lost.
            "saves": [.act("clearSkill"), .shot("orbit"), .wait(11), .act("markBalls"), .drain,
                      .forbid("BALL SAVED", 2.0), .wait(1.5), .assertValue("ballsGained", -1...(-1)),
                      .shot("orbit"), .expect("event:orbit"), .act("multiplier3"),   // a lit multiplier to keep
                      .act("markBalls"), .drain, .expect("BALL SAVED"), .wait(1.5),
                      .assertValue("ballsGained", 0...0), .assertMultiplier(3)],
            // GI-NEG-01: 3 nudges tilt; the flippers go dead and the drain pays no bonus (and isn't saved).
            "tilt": [.act("clearSkill"), .shot("leftRamp"), noCombo, .shot("rightRamp"), .expect("event:rightRamp"),
                     .assertValue("flippersUp", 2...2),
                     .nudge(.left), .nudge(.right), .nudge(.up), .expect("TILT"), .assertFlag("tilted", true),
                     .assertValue("flippersUp", 0...0),
                     .act("markBalls"), .markScore, .drain, .forbid("BALL SAVED", 1.5), .wait(2.5),
                     .assertScoreRange(0...0), .assertValue("ballsGained", -1...(-1))],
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
        if kickbackLit { f.insert("kickbackLit") }
        if multiballActive { f.insert("multiball") }
        if campaign.phase == .ready { f.insert("hangarLit") }
        if campaign.phase == .ready && campaign.wave == 4 { f.insert("wizardLit") }
        if campaign.mothershipActive { f.insert("wizardActive") }
        if campaign.coreOpen { f.insert("coreOpen") }
        if campaign.extraBallLit { f.insert("extraBallLit") }
        if nudge.tilted { f.insert("tilted") }
        if game.isGameOver { f.insert("gameOver") }
        return f
    }
    /// Chance rules (`.assertRate`): each go runs the table's own code.
    func rulesLabTrial(_ name: String) -> String? {
        switch name {
        case "skillLane":                                       // a served ball's ring
            removeAllBalls(); placeBallOnPlunger()
            return skillLane.map(String.init) ?? "none"
        case "scouts":                                          // Wave 1's two lit shots
            let c = Campaign()
            c.debugSkipWave()
            _ = c.shotMade(.hangar, canStart: true)
            return c.litShots.map(\.rawValue).sorted().joined(separator: "+")
        default: return nil
        }
    }

    func rulesLabValue(_ key: String) -> Int? {
        switch key {
        case "ballsLeft": return game.ballsLeft
        case "ballsGained": return game.ballsLeft - rulesMarkedBalls   // since .act("markBalls")
        case "locks": return lockedBalls
        case "wave": return campaign.wave
        case "invasion": return campaign.invasion
        case "litShots": return campaign.litShots.count
        case "waveSeconds": return Int(campaign.timeLeft.rounded(.up))
        case "scoutValue":
            return Campaign.scoutBasePoints + Int(campaign.timeLeft.rounded(.down)) * Campaign.scoutPointsPerSecond
        case "cowsSaved": return campaign.cowsSaved
        case "shieldsLeft": return campaign.shieldHits.reduce(0, +)
        case "coreHits": return campaign.coreHits
        case "flippersUp": return (leftFlipper.isPressed ? 1 : 0) + (rightFlipper.isPressed ? 1 : 0)
        default: return nil
        }
    }
    func rulesLabShouldSkipShot(_ name: String) -> Bool {
        // Shield shots stop one hit short of opening the core, so the script can measure the core-open award.
        name == "shieldHangar" && campaign.shieldHits.reduce(0, +) <= 1
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: $0.layer != .floor, isHeld: $0.heldIn != nil,
                               onPlunger: isOnPlunger($0), id: ObjectIdentifier($0).hashValue)
        }
    }
    func rulesLabPlunge(power: CGFloat) -> Bool {
        guard isBallOnPlunger else { return false }
        plungerPull = power * TableLayout.plungerMaxPull
        releasePlunger()
        return true
    }
    func rulesLabDrain() {
        for b in balls {
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 280, y: -TableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    func rulesLabResetForNextScript() { newGame() }

    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        let climb = atan2(CGFloat(260), CGFloat(90))
        switch name {
        case "hangar":
            let c = TableLayout.hangarCenter
            return (CGPoint(x: c.x, y: c.y - 50), CGVector(dx: 0, dy: 600))
        case "abduction":
            let c = TableLayout.abductionCenter
            return (CGPoint(x: c.x, y: c.y - 50), CGVector(dx: 0, dy: 600))
        case "rightRamp":
            let m = TableLayout.rampMouth
            return (CGPoint(x: m.x - 25 * cos(climb), y: m.y - 25 * sin(climb)),
                    CGVector(dx: 1800 * cos(climb), dy: 1800 * sin(climb)))
        case "leftRamp":
            let m = TableLayout.leftRampMouth, h = CGFloat.pi - climb
            return (CGPoint(x: m.x - 25 * cos(h), y: m.y - 25 * sin(h)),
                    CGVector(dx: 1800 * cos(h), dy: 1800 * sin(h)))
        case "fighter0", "fighter1", "fighter2", "fighter3":
            let i = Int(String(name.last!))!
            return (CGPoint(x: TableLayout.dropTargetX - 50, y: TableLayout.dropTargetYs[i]),
                    CGVector(dx: 1400, dy: 0))
        case "orbit":
            return (CGPoint(x: 39, y: 900), CGVector(dx: 0, dy: 2200))
        case "lane0", "lane1", "lane2":
            let i = Int(String(name.last!))!
            return (CGPoint(x: TableLayout.laneCenterXs[i], y: TableLayout.laneSensorY + 35),
                    CGVector(dx: 0, dy: -900))
        case "bumper":
            let c = TableLayout.bumperCenters[0]
            return (CGPoint(x: c.x, y: c.y + 55), CGVector(dx: 0, dy: -1200))
        case "shieldHangar":
            return rulesLabCannon("hangar")
        case "waveLit":
            guard let shot = campaign.litShots.first else { return nil }
            return rulesLabCannon(shot.rawValue)
        default: return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let old = balls.first(where: { !isOnPlunger($0) }) ?? balls.first
        let wasServed = (old != nil && servedBall === old)
        if let old { removeBall(old) }
        let ball = Ball(at: point)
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
                let fresh = Ball(at: spots[i])
                addChild(fresh)
                balls.append(fresh)
                if wasServed { servedBall = fresh }
            } else {
                b.position = CGPoint(x: 120 + CGFloat(i) * 40, y: TableLayout.worldSize.height - 20)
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
        case "skipWave": debugSkipWave()
        case "mothership": debugLightMothership()
        case "armSkill": ballLaunched = true; setSkillLane(0)
        case "expireSave": shieldsUsed = true; outlaneSaveLit = false
        case "expireWave": handle(campaign.tick(35, active: true))
        case "escapeMothership": handle(campaign.mothershipEscaped())
        case "clearSkill": setSkillLane(nil)                 // no random skill lane under the first cannon shot
        case "multiplier1": game.multiplier = 1
        case "multiplier3": game.multiplier = 3
        case "multiplier5": game.multiplier = 5
        case "markBalls": rulesMarkedBalls = game.ballsLeft
        case "drainOne":                                     // one ball falls past the flippers (a real drain)
            if let b = balls.first(where: { !isOnPlunger($0) }) {
                b.physicsBody?.isDynamic = true
                b.position = CGPoint(x: 280, y: -TableLayout.ballRadius * 4)
                b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
            }
        default: print("RULES unknown act \(action)")
        }
    }
}
#endif
