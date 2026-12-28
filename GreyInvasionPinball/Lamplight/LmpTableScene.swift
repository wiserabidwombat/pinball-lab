// Pinball Lab Table 05 (The Lamplight): the table scene. Milestone 1 = grey box of the NEW lower table (Aaron chose
// "center post + one outlane"): flippers 11 pt farther apart with a rubber center post between their tips, the left
// side closed (a deflector off the left wall feeds the left inlane), one outlane on the right; slingshots, plunger,
// the one-way launch gate flap, the three camera modes, 3 balls.
// Milestone 2: the upper table in grey box: the loop pair (with combos), the upper flipper low on the left (removed in M6 v6), the
// bookshelf bank and the fireplace hole behind it, the kettle scoop and its spinner, the mail slot (soft shots only),
// three teacup bumpers. Placeholder points and banners until the rules milestone.
// Milestone 3 round 1: the loft (a raised mini-playfield with its own flipper on the right button and the window
// seat), the ramp up to it from the left flipper, and the chute that drops a drained loft ball into the left lane.
// Round 2: the dumbwaiter from the kettle and the full plunge through the hatch.
// Milestone 4: the cat on her shelf at the top right: walks, naps, swats balls back down, purrs when hit.
// Milestone 5: the Shot Lab robot (debug builds) from the left, right, upper and loft flippers.
// Milestone 6 round 1: finds. Knocking down the whole bookshelf, the fireplace, the window seat and waking the cat each
// find a book (LmpShop: rarity, pity, saved at once); a loop combo or a full plunge makes it a lucky evening.
// T5 M8 v16 (economy): the bank completed lights the fireplace's find (one per bank, the reading lamp's open fireplace
// too), the window seat finds once per ball, the cat as before; Festival Night finds on every fireplace and window seat.
// Round 3: the cat roams between the perches you own; each perch changes its shot a little (LmpPerch.effect).
// Milestone 7 round 1: lamps. Arrows light the shots that are worth something right now (the open fireplace, the
// kettle when the dumbwaiter is lit, the other loop during a combo, the ramp on a lucky evening, the window seat when
// the cat's there); the lucky star; six shop lamps that come on through the evening as the table warms and dims.
// Milestone 8 round 1: requests. A regular comes in (LmpRegulars) and asks for a book, a cup of tea, a favor or a chat;
// the arrows fast-blink on the shots it needs, in order. Finishing pays points, a tip and friendship (saved).
// Built from MonTableScene.swift's code, trimmed. Monsoon's sounds stand in until the table's own (juice milestone).
import SpriteKit
import UIKit
import CoreGraphics
import Foundation

final class LmpTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    private let game: LmpGameState
    private let settings: GameSettings
    private let cameraRig = LmpCameraRig()
    /// iPad (2026-11-02, as Cthulhu's 10-26): a blurred, darkened copy of the table art beside the table on wide screens.
    private let backdrop = TableBackdrop(imageNamed: "lmp_upper")
    private let sound = LmpSoundPlayer()          // T5 M9 v41: the Lamplight's own sound set (was Monsoon's)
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

    private var balls: [LmpBall] = []
    private var servedBall: LmpBall?
    private var slingshots: [LmpSlingshot] = []
    private var leftFlipper: LmpFlipper!
    private var rightFlipper: LmpFlipper!
    private var plunger: SKShapeNode!
    private var centerPost: SKShapeNode?
    private var centerPostHitAt: TimeInterval = -1
    private var bumpers: [LmpBumper] = []
    private var bookTargets: [LmpDropTarget] = []
    private var pendingDrops: [LmpDropTarget] = []
    private var bankResetAt: TimeInterval?
    private var scoops: [LmpScoop] = []
    private var fireplace: LmpScoop!
    private var kettle: LmpScoop!
    private var mailSlot: LmpScoop!
    private var spinner: LmpSpinner?
    private var lastSpinTickAt: TimeInterval = 0
    private var loftFlipper: LmpFlipper!
    /// Improve mode (2026-10-26): the flip-spot coach marks on the resting flippers (Settings.improveOn).
    private var coach: FlipCoach?
    /// Improve mode: the drain replay (a lost ball's last stretch, with its way out), and the camera pull-back for it.
    private var drainReplay: DrainReplay?
    private var replayCameraUntil: TimeInterval = 0
    /// Improve mode: this game's made shots by name (the shot meter on the pause card), counted while Improve is on.
    private var shotCounts: [String: Int] = [:]
    private var coachSixty = false
    private var coachRateStreak = 0
    private var cat: LmpCat!
    private var catRoamAt: TimeInterval = 0
    private let lamps = LmpLampController()
    /// When tonight's first ball was served (for the evening's lamps and dimming).
    private var eveningStart: TimeInterval = 0
    private var eveningDim: SKSpriteNode?
    /// M8: the request in progress, and when the next regular comes in.
    private var request: LmpRequest?
    private var lastRegular: LmpRegular?
    private var nextRequestAt: TimeInterval?
    private var visitorClearAt: TimeInterval?
    /// M8 round 2: the Evening Rush. Balls still to be plunged in for you, when the next goes, and the ball save
    /// (infinite until the first Rush ball is in).
    private var rushActive = false
    private var rushBallsToServe = 0
    private var rushLaunchAt: TimeInterval = 0
    private var rushSaveUntil: TimeInterval = 0
    /// M8 round 5: Festival Night. Lit (the fireplace starts it) once the season's goal is met; while it lasts the Rush's
    /// machinery runs it (rushActive is true too). In winter the visitor comes in first.
    private var festivalLit = false
    private var festivalActive = false
    private var visitorDue = false
    /// M8 round 3: tonight's cozy pieces (read at the start of the evening), the clock's ball save (armed for each new
    /// ball until it's plunged), the ladder's pending drop, and the icons on the cozy-spot lamps.
    private var cozy: Set<LmpCozy> = []
    private var cozySlots: [LmpCozy] = []
    private var ballSaveUntil: TimeInterval = 0
    private var ballSaveArmed = false
    private var ladderDropAt: TimeInterval?
    private var ladderDropped = false
    /// T5 M8 v11: the cat flap in the right outlane, lit at the start of each ball, one save.
    private var catFlapLit = false
    /// T5 M8 v20: when the rocking chair last relit the cat flap (its lamp flashes for a moment).
    private var rockingChairActedAt: TimeInterval = -100
    /// T5 M8 v26: this ball's tally for the end-of-ball bonus, and when the armchair last kept the multiplier.
    private var ballFinds = 0
    private var ballRegulars = 0
    private var ballLoops = 0
    private var armchairActedAt: TimeInterval = -100
    /// Nothing replaces the bonus banner until then.
    private var bonusBannerUntil: TimeInterval = -100
    /// T5 M8 v16: the fireplace has a book waiting (lit by completing the bank; the next fireplace finds it).
    private var fireplaceFindLit = false
    private var cozyIcons: [SKSpriteNode] = []
    /// T5 M9 v19: where each cozy spot's piece stands on the hearth (its rendered sprite is the child).
    private var cozyPieceNodes: [SKNode] = []
    /// T5 M9 v20: the bookshelf's genre sections and how many spines each shows.
    private var shelfSections: [SKNode] = []
    private var shelfShown: [Int] = []
    /// T5 M9 v25: tonight's season on the mantel and in the loft window's light.
    private var seasonMantel: SKNode?
    private var seasonWindow: SKNode?
    /// T5 M9 v26: Festival Night's string lights (nil when the festival isn't on).
    private var festivalLights: SKNode?
    /// T5 M9 v34: the fire in the fireplace (nil without the art).
    private var fireSprite: SKSpriteNode?
    private var fireGlow: SKSpriteNode?
    private var fireSparks: SKEmitterNode?
    private var fireFlareUntil: TimeInterval = 0
    private lazy var bulbGlow: SKTexture = {
        let size = CGSize(width: 32, height: 32)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(white: 1, alpha: 0.9).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                                 endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
            }
        }
        return SKTexture(image: image)
    }()
    /// T5 M9 round 2: the fixed table is the baked art (lmp_lower / lmp_upper); the grey-box floor and walls hide under it.
    private var hasTableArt = false
    #if DEBUG
    /// Milestone 5: the Shot Lab robot (debug builds) and its clock.
    private var shotLab: ShotLab?
    /// Shot Lab scenario (round 4b): trials start with the bookshelf down, to measure the fireplace.
    private var shotLabBooksDown = false
    /// Plan 2 round 16c: where the reset puts the cat (`catmantel`, `catkettle`); she's held still while the lab runs.
    private var shotLabCatPerch: LmpPerch = .shelf
    /// Play Lab (shared, PlayLab.swift): the run, and when its next game starts.
    private var playLab: PlayLab?
    /// 2026-11-28 (Play Lab, playing with intent): what robotWanted() found lit, before its filler — PlayLabHost.playLabLit.
    var playLabLit: Set<String>? = nil
    private var playLabNextAt: TimeInterval?
    private var playLabStarting = false
    /// The watchdog: where each ball last moved and when, holds already reported, and what it caught in your games.
    private var watchSpots: [ObjectIdentifier: (CGPoint, TimeInterval)] = [:]
    private var watchHeld: Set<ObjectIdentifier> = []
    private var watchLog: [PlayIncident] = []
    private var shotLabTime: TimeInterval = 0
    #endif
    private var windowSeat: LmpScoop!
    /// M3 round 2: the kettle sends every other ball up the dumbwaiter (the rules milestone will decide when it's lit).
    private var dumbwaiterLit = true
    private var lastLoopAt: TimeInterval = -100
    private var loopCombo = 0
    private var launchGateFlap: SKNode?
    private var launchGateClosedAngle: CGFloat = 0
    private var topGateFlap: SKNode?                 // T5 M9 v10
    private var topGateClosedAngle: CGFloat = 0
    private var isBuilt = false
    /// iPad pacing (2026-10-26): the SKRenderer host's view, the touch surface when `view` is nil (TableSKView).
    weak var hostView: UIView?
    private let hitHaptic = Haptic(style: .medium)

    // Input
    private var activeTouches: [UITouch: Control] = [:]
    /// Round 8: the nudge and the tilt (shared rule in Nudge.swift); input from a flick of a flipper finger or the pad.
    private let nudge = Nudge()
    private var plungerStartY: CGFloat = 0
    private var plungerPull: CGFloat = 0
    // Game controller (LabGamepad): the flippers it holds, whether it's pulling the plunger and how far at most,
    // and whether A has been let go since the last Play / Resume (so that press doesn't also pull the plunger).
    private var padLeft = false
    /// The Play Lab robot's buttons (debug builds; always false otherwise).
    private var robotLeft = false
    private var robotRight = false
    #if DEBUG
    private var rulesLab: RulesLab?
    private var rulesHold = false
    #endif
    private var padRight = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false
    private var padAArmed = false

    // Game clock: advances by the clamped frame time only, so pauses and hitches never eat timers.
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var nextBallAt: TimeInterval?
    private var bannerClearAt: TimeInterval?
    private var findToastClearAt: TimeInterval?

    /// The menu: physics stopped, whole-table camera, touches ignored.
    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode {
                releaseAllControls()
                sound.stopLoops()                      // T5 M9 v42: no fire or rain on the menu
                lamps.play(.attract, at: gameTime)     // M7: the menu's light chase
                eveningDim?.alpha = 0
            }
            #if DEBUG
            if isAttractMode { shotLab = nil }         // Menu stops the Shot Lab
            if isAttractMode { stopPlayLab(saving: true) }   // and the Play Lab (saving the evenings so far)
            #endif
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() } else { padAArmed = false }
            sound.holdLoops(isGamePaused)              // T5 M9 v42: the fire and the rain pause with the game
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    // Grey-box colours: warm lamp-brass lines on dark wood.
    static let wallColor = SKColor(red: 0.90, green: 0.76, blue: 0.52, alpha: 1)
    static let floorColor = SKColor(red: 0.14, green: 0.11, blue: 0.09, alpha: 1)
    static let closedColor = SKColor(red: 0.09, green: 0.07, blue: 0.06, alpha: 1)
    static let rubberColor = SKColor(red: 0.95, green: 0.93, blue: 0.88, alpha: 1)

    init(game: LmpGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: LmpTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: LmpTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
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
        if shotLab != nil { return .topDown }
        #endif
        // T5 M9 v22 (Aaron: multiball should go to the top-down view, otherwise you can't see all the balls): with two
        // or more balls on the table (the Evening Rush, Festival Night) the camera eases out to the whole table, and
        // back to the player's setting when it's down to one.
        if isAttractMode || balls.count > 1 { return .topDown }
        if gameTime < replayCameraUntil { return .topDown }      // Improve: a drain replay is showing
        return settings.cameraMode
    }

    private var isLabRunning: Bool {
        #if DEBUG
        return shotLab != nil
        #else
        return false
        #endif
    }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        backdrop?.fit(size)
        placeBuildTag()
    }

    // MARK: - Table

    private func buildTable() {
        addFloor()
        addTableArt()
        addWall(points: LmpTableLayout.outerWall,
                friction: LmpTableLayout.railFriction, restitution: LmpTableLayout.railRestitution)
        addWall(points: LmpTableLayout.leftInlaneWall)
        addWall(points: LmpTableLayout.rightLaneGuide)
        addWall(points: LmpTableLayout.rightOutlaneWall)
        addWall(points: LmpTableLayout.rightApron)

        for s in [LmpTableLayout.leftSling, LmpTableLayout.rightSling] {
            let sling = LmpSlingshot(top: s.top, corner: s.corner, tip: s.tip, artBaked: hasTableArt,
                                     kickFrom: LmpTableLayout.slingKickFrom, kickTo: LmpTableLayout.slingKickTo)
            addChild(sling)
            slingshots.append(sling)
        }
        hitHaptic.prepare()

        leftFlipper = LmpFlipper(side: .left, pivot: LmpTableLayout.leftFlipperPivot)
        rightFlipper = LmpFlipper(side: .right, pivot: LmpTableLayout.rightFlipperPivot)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)

        addCenterPost()
        addPlunger()
        addLaunchGate()
        addUpperTable()
        addLoft()
        addCat()
        addLamps()
    }

    /// Milestone 7: shot arrows, the lucky star, the shop lamps, and the warm dim over the whole table.
    private func addLamps() {
        let warm = SKColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 1)
        for (name, spot) in LmpTableLayout.shotArrows {
            let lamp = LmpLamp(.arrow(length: LmpTableLayout.arrowLength, width: LmpTableLayout.arrowWidth),
                               color: warm, at: spot.0, angle: spot.1)
            if name == "windowSeat" {                                // over the loft's floor
                lamp.zPosition = 18
                lamp.position.y += LmpTableLayout.loftLift            // T5 M9 v3: on the raised loft
            }
            addChild(lamp)
            lamps.add(lamp, named: name)
        }
        let mail = LmpLamp(.round(radius: LmpTableLayout.mailLampRadius), color: warm,
                           at: LmpTableLayout.mailSlotCenter)
        mail.zPosition = -2                                        // a ring of light round the slot
        addChild(mail)
        lamps.add(mail, named: "mail")
        let lucky = LmpLamp(.star(outer: 11, inner: 5), color: SKColor(red: 0.55, green: 0.85, blue: 0.55, alpha: 1),
                            at: LmpTableLayout.luckyLamp)
        addChild(lucky)
        lamps.add(lucky, named: "lucky")
        // T5 M8 v11: the cat flap's lamp in the right outlane.
        let flap = LmpLamp(.round(radius: 8), color: SKColor(red: 0.55, green: 0.85, blue: 0.55, alpha: 1),
                           at: LmpTableLayout.catFlapLamp)
        addChild(flap)
        lamps.add(flap, named: "catFlap")
        for (i, p) in LmpTableLayout.shopLamps.enumerated() {
            let lamp = LmpLamp(.round(radius: 7), color: warm, at: p)
            addChild(lamp)
            lamps.add(lamp, named: "shop\(i)")
        }
        // M8 round 3: one lamp per cozy spot, with the piece's icon on it.
        for (i, p) in LmpTableLayout.cozyLamps.enumerated() {
            let lamp = LmpLamp(.round(radius: LmpTableLayout.cozyLampRadius),
                               color: SKColor(red: 0.98, green: 0.62, blue: 0.38, alpha: 1), at: p)
            addChild(lamp)
            lamps.add(lamp, named: "cozy\(i)")
            let icon = SKSpriteNode()
            icon.size = CGSize(width: 12, height: 12)
            icon.zPosition = 1
            icon.isHidden = true
            lamp.addChild(icon)
            cozyIcons.append(icon)
            if i < LmpTableLayout.cozyPieceSpots.count {        // T5 M9 v19: the piece itself, on the hearth
                let spot = SKNode()
                spot.position = LmpTableLayout.cozyPieceSpots[i]
                spot.zPosition = -18                             // over the table art (−19), under everything else
                addChild(spot)
                cozyPieceNodes.append(spot)
            }
        }
        let dim = SKSpriteNode(color: SKColor(red: 0.20, green: 0.09, blue: 0.02, alpha: 1),
                               size: CGSize(width: LmpTableLayout.worldSize.width + 400,
                                            height: LmpTableLayout.worldSize.height + 400))
        dim.anchorPoint = .zero
        dim.position = CGPoint(x: -200, y: -200)
        dim.zPosition = 40
        dim.alpha = 0
        addChild(dim)
        eveningDim = dim
        lamps.play(.attract, at: gameTime)
    }

    /// Which lamps are lit, from the table's state (no rules yet: just what's worth shooting right now).
    private func updateLamps(_ now: TimeInterval) {
        let bankDown = bookTargets.allSatisfy { $0.isDown }
        lamps.set("fireplace", bankDown ? .fastBlink : .off)
        lamps.set("kettle", dumbwaiterLit ? .blink : .off)
        let comboOpen = now - lastLoopAt <= LmpTableLayout.loopComboWindow
        lamps.set("leftLoop", comboOpen ? .fastBlink : .off)
        lamps.set("rightLoop", comboOpen ? .fastBlink : .off)
        lamps.set("ramp", game.lucky ? .blink : .off)
        lamps.set("windowSeat", cat.perch == .windowSeat ? .blink : (balls.contains { $0.isUpper && $0.windowSeatCatches == 0 } ? .on : .off))
        lamps.set("lucky", game.lucky ? .on : .off)
        lamps.set("catFlap", catFlapLit ? .on : .off)
        lamps.set("mail", .off)
        // M8 round 3: a placed piece's lamp is lit, and flashes while it's acting.
        for (i, piece) in cozySlots.enumerated() {
            let acting: Bool
            switch piece {
            case .clock: acting = now < ballSaveUntil
            case .ladder: acting = ladderDropAt != nil
            case .teapot: acting = balls.contains { $0.heldIn === kettle }
            case .shopBell: acting = request == nil && nextRequestAt != nil
            case .readingLamp: acting = false
            case .rockingChair: acting = now - rockingChairActedAt < 2
            case .windowSeat: acting = game.lucky
            case .catBed: acting = cat.mode == .nap
            case .armchair: acting = now - armchairActedAt < 3
            }
            lamps.set("cozy\(i)", acting ? .fastBlink : .on)
        }
        for i in cozySlots.count..<LmpTableLayout.cozyLamps.count { lamps.set("cozy\(i)", .off) }
        // M8: the request's next shot fast-blinks.
        if let step = request?.step {
            for name in Self.requestLamps(for: step) { lamps.set(name, .fastBlink) }
        }
        // M8 round 5: a lit festival waits in the fireplace; during the festival every shot is lit.
        if festivalLit, !rushActive, lamps.state(of: "fireplace") != .fastBlink {
            lamps.set("fireplace", bankDown ? .fastBlink : .blink)    // the bank first, then the open fireplace
        }
        if festivalActive {
            for name in ["fireplace", "leftLoop", "rightLoop", "ramp", "kettle", "mail", "windowSeat"] {
                lamps.set(name, .fastBlink)
            }
        }
        // The evening: one more shop lamp every sixth of an evening, and the warm dim deepening toward closing.
        let evening = max(0, now - eveningStart) / LmpTableLayout.eveningSeconds
        let lit = min(LmpTableLayout.shopLamps.count, 1 + Int(evening * Double(LmpTableLayout.shopLamps.count)))
        for i in 0..<LmpTableLayout.shopLamps.count { lamps.set("shop\(i)", rushActive ? .fastBlink : (i < lit ? .on : .off)) }
        eveningDim?.alpha = LmpTableLayout.eveningDimMax * CGFloat(min(evening, 1))
        lamps.update(time: now)
    }

    /// Milestone 4: the cat and her shelf (the shelf is only drawn; she is the solid part).
    private func addCat() {
        let r = LmpTableLayout.catRadius
        let shelf = SKShapeNode(rect: CGRect(x: LmpTableLayout.catMinX - r * 1.8, y: LmpTableLayout.catShelfY - r - 6,
                                             width: LmpTableLayout.catMaxX - LmpTableLayout.catMinX + r * 3.6,
                                             height: 5), cornerRadius: 2)
        shelf.fillColor = SKColor(red: 0.55, green: 0.38, blue: 0.22, alpha: 1)
        shelf.strokeColor = .clear
        shelf.zPosition = 11
        addChild(shelf)
        // T5 M9 v20: the rendered bookshelf replaces the drawn plank; its books sit under the balls (z 10) and the cat (12).
        if let art = LmpTableLayout.artSprite("lmp_shelf", box: LmpTableLayout.shelfArtBox) {
            shelf.isHidden = true
            art.position = CGPoint(x: LmpTableLayout.catHomeX, y: LmpTableLayout.catShelfY)
            art.zPosition = 8.9
            addChild(art)
            for g in LmpShop.genres.indices {
                let section = SKNode()
                section.position = CGPoint(x: LmpTableLayout.shelfSectionX0 + LmpTableLayout.shelfSectionWidth * CGFloat(g),
                                           y: LmpTableLayout.catShelfY)
                section.zPosition = 9
                addChild(section)
                shelfSections.append(section)
                shelfShown.append(-1)
            }
        }
        let c = LmpCat(at: LmpTableLayout.catHomeX)
        addChild(c)
        cat = c
    }

    /// Moves the cat, and lets her swat any floor ball that comes within reach while she's awake.
    private func updateCat(_ dt: CGFloat, now: TimeInterval) {
        #if DEBUG
        let heldStill = shotLab != nil      // round 16c: the Shot Lab keeps her where the reset put her (repeatable)
        #else
        let heldStill = false
        #endif
        if !heldStill { cat.update(dt: dt, now: now) }
        // M6 round 3: now and then she wanders to another perch you own.
        if !isLabRunning, now >= catRoamAt {
            catRoamAt = now + Double.random(in: LmpTableLayout.catRoamSeconds, using: &labRandom)
            let others = LmpShop.shared.ownedPerches.filter { $0 != cat.perch }
            if let next = others.randomElement(using: &labRandom) {
                cat.move(to: next)
                game.catPerch = next
                showBanner("THE CAT MOVES \(next.spot.uppercased())")
            }
        }
        for ball in balls where !ball.isUpper && ball.ride == nil && ball.heldIn == nil {
            guard let body = ball.physicsBody, cat.trySwat(ballAt: ball.position, now: now) else { continue }
            let dir: CGFloat = ball.position.x >= cat.position.x ? 1 : -1
            body.velocity = CGVector(dx: dir * LmpTableLayout.catSwatSpeedX, dy: LmpTableLayout.catSwatSpeedY)
            game.add(LmpTableLayout.catSwatPoints)
            showBanner("SWAT!")
            shotEvent("catSwat")
            sfx(.catSwat)
            hitHaptic.impactOccurred(intensity: 0.6)
            break
        }
    }

    /// Milestone 3: the loft, its ramp, the chute and the block under it.
    private func addLoft() {
        // The block under the loft (floor layer).
        addWall(points: LmpTableLayout.loftBlock)
        for post in LmpTableLayout.rampMouthPosts { addWall(points: post) }
        addWall(points: LmpTableLayout.rampEntryBlock)    // T5 M9 v30: the ramp's closed entry stops floor balls

        // The loft's floor, drawn over the floor layer.
        let floorPath = CGMutablePath()
        floorPath.addLines(between: LmpTableLayout.loftFloor)
        floorPath.closeSubpath()
        let loftFloor = SKShapeNode(path: floorPath)
        loftFloor.fillColor = SKColor(red: 0.30, green: 0.21, blue: 0.14, alpha: 1)
        loftFloor.strokeColor = .clear
        loftFloor.zPosition = 15
        if !hasTableArt { addChild(loftFloor) }       // T5 M9 v2: the loft's rug is in the baked art

        // The ramp: a translucent strip between its rails (floor balls show through underneath).
        let left = LmpTableLayout.rampRail(side: LmpTableLayout.rampHalfWidth)
        let right = LmpTableLayout.rampRail(side: -LmpTableLayout.rampHalfWidth)
        // T5 M9 v3: drawn climbing from the floor at its mouth to the raised loft (each point lifted by its height);
        // the physics rails stay flat underneath, undrawn, and these lifted lines stand in for them.
        // T5 M9 v6: with the table art, the rendered brass wire ramp (lmp_ramp) replaces the strip and the lines.
        let rampArt = hasTableArt ? LmpTableLayout.artSprite("lmp_ramp", box: CGRect(origin: .zero,
                                                             size: LmpTableLayout.rampArtRect.size)) : nil
        if let rampArt {
            rampArt.position = LmpTableLayout.rampArtRect.origin
            rampArt.zPosition = 16
            addChild(rampArt)
        }
        func lifted(_ pts: [CGPoint]) -> [CGPoint] {
            pts.map { CGPoint(x: $0.x, y: $0.y + LmpTableLayout.upperHeight(at: $0) * LmpTableLayout.oblique) }
        }
        let stripPath = CGMutablePath()
        stripPath.addLines(between: lifted(left) + lifted(right).reversed())
        stripPath.closeSubpath()
        let strip = SKShapeNode(path: stripPath)
        strip.fillColor = SKColor(red: 0.55, green: 0.80, blue: 0.85, alpha: 0.22)
        strip.strokeColor = .clear
        strip.zPosition = 16
        if rampArt == nil { addChild(strip) }
        for rail in [left, right] where rampArt == nil {
            let railPath = CGMutablePath()
            railPath.addLines(between: lifted(rail))
            let line = SKShapeNode(path: railPath)
            line.strokeColor = SKColor(red: 0.62, green: 0.86, blue: 0.92, alpha: 1)
            line.lineWidth = 2.5
            line.lineCap = .round
            line.lineJoin = .round
            line.zPosition = 17
            addChild(line)
        }

        // T5 M5 v6 (Shot Lab run 4: 60 Hz ramp shots got onto the ramp but ran out of speed in the turn, ~590 pt/s
        // at y 1000): the ramp's rails are low-friction rails like the outer wall, so the ball loses less speed
        // pressing the outside rail round the turn.
        for rail in [left, right] {
            addWall(points: rail, friction: LmpTableLayout.railFriction, restitution: LmpTableLayout.railRestitution,
                    category: LmpPhysicsCategory.rampWall, z: 17, drawn: false)
        }
        for wall in LmpTableLayout.loftWalls {
            addWall(points: wall, category: LmpPhysicsCategory.rampWall, z: 17, drawn: !hasTableArt)   // baked rails
        }
        // T5 M9 v12: the left wall on the upper layer too, beside the chute (see leftWallUpperGuard). Not drawn.
        addWall(points: LmpTableLayout.leftWallUpperGuard, category: LmpPhysicsCategory.rampWall, z: 17, drawn: false)

        loftFlipper = LmpFlipper(side: .right, pivot: LmpTableLayout.loftFlipperPivot,
                                 length: LmpTableLayout.loftFlipperLength,
                                 pivotRadius: LmpTableLayout.loftFlipperPivotRadius,
                                 tipRadius: LmpTableLayout.loftFlipperTipRadius)
        loftFlipper.zPosition = 20
        loftFlipper.attach(to: self)
        loftFlipper.drawnLift = LmpTableLayout.loftLift                  // T5 M9 v3: on the raised loft
        buildCoach()
        // The ring just above the resting flipper tips (the heat maps' line); the exit read 25 pt above the outlane
        // wall's bottom end. The Lamplight has no left outlane (a deflector feeds the left inlane), so the left edge
        // is off the table: a ball can only be read as RIGHT OUTLANE or CENTRE.
        let replay = DrainReplay(lossLineY: 190,
                                 exits: DrainReplay.Exits(lineY: LmpTableLayout.outlaneWallBottom + 25,
                                                          leftOutlaneX: -1000,
                                                          rightOutlaneX: LmpTableLayout.mirrored(CGPoint(x: LmpTableLayout.laneGuideX, y: 0)).x))
        replay.isHidden = true
        addChild(replay)
        drainReplay = replay
        loftFlipper.physicsBody?.categoryBitMask = LmpPhysicsCategory.loftFlipper
        loftFlipper.physicsBody?.collisionBitMask = LmpPhysicsCategory.rampBall

        windowSeat = LmpScoop(at: LmpTableLayout.windowSeatCenter, ejectVelocity: LmpTableLayout.windowSeatEject,
                              points: LmpTableLayout.windowSeatPoints, captureRadius: LmpTableLayout.windowSeatCapture,
                              artBaked: hasTableArt)
        windowSeat.zPosition = 18
        // T5 M9 v3: drawn on the raised loft; the node (which catches by distance from its position) stays put.
        for child in windowSeat.children { child.position.y += LmpTableLayout.loftLift }
        addChild(windowSeat)
        scoops.append(windowSeat)
    }

    /// Milestone 2: the loop pair, the upper flipper, the bookshelf bank and fireplace, the kettle and its spinner,
    /// the mail slot and the bumpers.
    private func addUpperTable() {
        // T5 M5 v4: the orbit lanes' inner walls are rails too (low friction, like the outer wall), so a loop
        // loses less speed rubbing them (Shot Lab: 60 Hz left loops reached y 1000 just short of the speed to go over).
        addWall(points: LmpTableLayout.leftOrbitWall,
                friction: LmpTableLayout.railFriction, restitution: LmpTableLayout.railRestitution)
        addWall(points: LmpTableLayout.rightOrbitWall,
                friction: LmpTableLayout.railFriction, restitution: LmpTableLayout.railRestitution)
        addWall(points: LmpTableLayout.alcoveWall)
        addWall(points: LmpTableLayout.kettleLaneWall)
        addOrbitDeflector()
        addTopGate()

        for (i, c) in LmpTableLayout.bookTargetCenters.enumerated() {
            let t = LmpDropTarget(at: c, book: i)                         // T5 M9 v8: four coloured books
            addChild(t)
            bookTargets.append(t)
        }

        fireplace = LmpScoop(at: LmpTableLayout.fireplaceCenter, ejectVelocity: LmpTableLayout.fireplaceEject,
                             points: LmpTableLayout.fireplacePoints, artBaked: hasTableArt)
        kettle = LmpScoop(at: LmpTableLayout.kettleCenter, ejectVelocity: LmpTableLayout.kettleEject,
                          points: LmpTableLayout.kettlePoints, artBaked: hasTableArt)
        mailSlot = LmpScoop(at: LmpTableLayout.mailSlotCenter, ejectVelocity: LmpTableLayout.mailEject,
                            points: LmpTableLayout.mailPoints, captureRadius: LmpTableLayout.mailCaptureRadius,
                            artBaked: hasTableArt)                 // T5 M9 v13: the holes are in the baked art
        mailSlot.setScale(0.8)
        scoops = [fireplace, kettle, mailSlot]
        scoops.forEach { addChild($0) }

        let line = LmpTableLayout.kettleSpinnerLine
        let sp = LmpSpinner(from: line.a, to: line.b)
        addChild(sp)
        spinner = sp

        for c in LmpTableLayout.bumperCenters {
            let b = LmpBumper(at: c)
            addChild(b)
            bumpers.append(b)
        }
    }

    /// The one-way deflector across the right orbit's mouth: solid per ball (see updateGates), drawn as a thin rail.
    private func addOrbitDeflector() {
        let low = LmpTableLayout.rightDeflectorLow, high = LmpTableLayout.rightDeflectorHigh
        let path = CGMutablePath()
        path.move(to: low)
        path.addLine(to: high)
        let node = SKShapeNode(path: path)
        node.strokeColor = Self.wallColor.withAlphaComponent(0.55)
        node.lineWidth = 2
        node.lineCap = .round
        node.zPosition = -19.5
        let body = SKPhysicsBody(edgeFrom: low, to: high)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = LmpPhysicsCategory.orbitDeflector
        body.collisionBitMask = LmpPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)
    }

    /// T5 M9 v10: the one-way gate at the top of the right orbit (solid per ball, see updateGates), a brass flap hung
    /// from the arch like the launch gate's.
    private func addTopGate() {
        let low = LmpTableLayout.topGateLow, high = LmpTableLayout.topGateHigh
        let node = SKNode()
        let body = SKPhysicsBody(edgeFrom: low, to: high)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = LmpPhysicsCategory.topGate
        body.collisionBitMask = LmpPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)

        let flap = SKNode()
        flap.position = high
        flap.zPosition = 2
        let closed = atan2(low.y - high.y, low.x - high.x) + .pi / 2
        let length = hypot(low.x - high.x, low.y - high.y)
        let blade = SKShapeNode(rect: CGRect(x: -2.5, y: -length, width: 5, height: length), cornerRadius: 2)
        blade.fillColor = SKColor(red: 0.85, green: 0.70, blue: 0.42, alpha: 1)
        blade.strokeColor = SKColor(white: 0.25, alpha: 1)
        blade.lineWidth = 1
        flap.addChild(blade)
        let pin = SKShapeNode(circleOfRadius: 4)
        pin.fillColor = SKColor(white: 0.88, alpha: 1)
        pin.strokeColor = SKColor(white: 0.25, alpha: 1)
        pin.lineWidth = 1
        flap.addChild(pin)
        flap.zRotation = closed
        addChild(flap)
        topGateFlap = flap
        topGateClosedAngle = closed
    }

    /// The playfield floor inside the outer wall, and the closed pocket on the left drawn darker.
    private func addFloor() {
        let path = CGMutablePath()
        path.addLines(between: LmpTableLayout.outerWall)
        path.closeSubpath()
        let floor = SKShapeNode(path: path)
        floor.fillColor = Self.floorColor
        floor.strokeColor = .clear
        floor.zPosition = -20
        addChild(floor)

        let pocketPath = CGMutablePath()
        pocketPath.addLines(between: LmpTableLayout.leftClosedPocket)
        pocketPath.closeSubpath()
        let pocket = SKShapeNode(path: pocketPath)
        pocket.fillColor = Self.closedColor
        pocket.strokeColor = .clear
        pocket.zPosition = -19.8
        addChild(pocket)
    }

    /// T5 M9 round 2: the fixed table rendered in Blender, in two images at z -19 (Table 03's split). The grey-box floor
    /// (z -20) and every floor wall line (z -19.5) sit underneath it; the ramp, loft flipper and all moving parts draw
    /// on top as before. Missing images = the grey box, as before.
    private func addTableArt() {
        guard UIImage(named: "lmp_lower") != nil, UIImage(named: "lmp_upper") != nil else { return }
        for (name, rect) in [("lmp_lower", LmpTableLayout.lowerArtRect), ("lmp_upper", LmpTableLayout.upperArtRect)] {
            let art = SKSpriteNode(imageNamed: name)
            art.size = rect.size
            art.position = CGPoint(x: rect.midX, y: rect.midY)
            art.zPosition = -19
            addChild(art)
        }
        hasTableArt = true
        addFire()                                                 // T5 M9 v34
        addAmbience()                                             // T5 M9 v40
    }

    /// T5 M9 v40 (bookstore round 6): steam curling up from the teacup bumpers and the cup on the counter, dust motes
    /// in the wall sconces' light, and the window-sill candle's flicker. Particles stay in the world (targetNode) so
    /// the steam emitters' slow sway draws a curl.
    private func addAmbience() {
        for (i, p) in LmpTableLayout.steamSpots.enumerated() {
            let bumper = i < LmpTableLayout.bumperCenters.count
            let steam = SKEmitterNode()
            steam.particleTexture = bulbGlow
            steam.particleBirthRate = bumper ? 2.2 : 1.6
            steam.particleLifetime = 2.6
            steam.particleLifetimeRange = 0.8
            steam.particlePositionRange = CGVector(dx: bumper ? 16 : 6, dy: 3)
            steam.emissionAngle = .pi / 2
            steam.emissionAngleRange = 0.35
            steam.particleSpeed = 11
            steam.particleSpeedRange = 4
            steam.yAcceleration = 2
            steam.particleSize = CGSize(width: 10, height: 10)
            steam.particleScale = bumper ? 0.9 : 0.6
            steam.particleScaleSpeed = 0.45
            steam.particleColor = .white
            steam.particleColorBlendFactor = 1
            steam.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0.0, 0.16, 0.1, 0.0],
                                                             times: [0, 0.2, 0.6, 1] as [NSNumber])
            steam.particleBlendMode = .alpha
            steam.position = p
            steam.zPosition = bumper ? 13 : -16.8
            steam.targetNode = self
            addChild(steam)
            let sway = CGFloat.random(in: 2.5...4)
            let t = TimeInterval.random(in: 1.4...2.0)
            steam.run(.repeatForever(.sequence([.moveBy(x: sway, y: 0, duration: t),
                                                .moveBy(x: -2 * sway, y: 0, duration: 2 * t),
                                                .moveBy(x: sway, y: 0, duration: t)])))
            steam.advanceSimulationTime(3)
        }
        for p in LmpTableLayout.dustMoteSpots {
            let motes = SKEmitterNode()
            motes.particleTexture = bulbGlow
            motes.particleBirthRate = 1.4
            motes.particleLifetime = 6
            motes.particleLifetimeRange = 2
            motes.particlePositionRange = CGVector(dx: 70, dy: 70)
            motes.emissionAngleRange = .pi * 2
            motes.particleSpeed = 3
            motes.particleSpeedRange = 3
            motes.yAcceleration = -0.6
            motes.particleSize = CGSize(width: 3, height: 3)
            motes.particleScaleRange = 0.5
            motes.particleColor = UIColor(red: 1, green: 0.85, blue: 0.55, alpha: 1)
            motes.particleColorBlendFactor = 1
            motes.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0.0, 0.55, 0.55, 0.0],
                                                             times: [0, 0.25, 0.75, 1] as [NSNumber])
            motes.particleBlendMode = .add
            motes.position = p
            motes.zPosition = 14
            addChild(motes)
            motes.advanceSimulationTime(6)
        }
        let candle = SKSpriteNode(texture: bulbGlow, size: CGSize(width: 26, height: 26))
        candle.position = LmpTableLayout.sillCandleFlame
        candle.color = UIColor(red: 1, green: 0.62, blue: 0.25, alpha: 1)
        candle.colorBlendFactor = 1
        candle.blendMode = .add
        candle.alpha = 0.5
        candle.zPosition = -17
        addChild(candle)
        flickerCandle(candle)
    }

    /// The sill candle: a new brightness and size every 0.05–0.15 s.
    private func flickerCandle(_ glow: SKSpriteNode) {
        let a = CGFloat.random(in: 0.35...0.65)
        let s = CGFloat.random(in: 0.88...1.1)
        let t = TimeInterval.random(in: 0.05...0.15)
        glow.run(.group([.fadeAlpha(to: a, duration: t), .scale(to: s, duration: t)])) { [weak self, weak glow] in
            guard let glow = glow else { return }
            self?.flickerCandle(glow)
        }
    }

    /// T5 M9 v34 (Aaron: "make the fire animated"): the flames are 24 looping frames on the baked logs (additive, over
    /// the table art, under the fire screen), a warm glow over the firebox and hearth flickers, and a few sparks drift
    /// up. The fireplace catching a ball makes it flare.
    private func addFire() {
        let names = (0..<LmpTableLayout.fireFrames).map { "lmp_fire_\($0)" }
        guard names.allSatisfy({ UIImage(named: $0) != nil }),
              let fire = LmpTableLayout.artSprite(names[0], box: LmpTableLayout.fireArtBox) else { return }
        let frames = names.map { SKTexture(imageNamed: $0) }
        let anchor = LmpTableLayout.fireAnchor
        fire.position = anchor
        fire.zPosition = -17
        fire.blendMode = .add
        fire.run(.repeatForever(.animate(with: frames, timePerFrame: LmpTableLayout.fireFrameSeconds)))
        addChild(fire)
        fireSprite = fire

        let glow = SKSpriteNode(texture: bulbGlow, size: CGSize(width: 150, height: 120))
        glow.position = CGPoint(x: anchor.x, y: anchor.y + 4)
        glow.color = UIColor(red: 1, green: 0.5, blue: 0.15, alpha: 1)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.alpha = 0.3
        glow.zPosition = -17.5
        addChild(glow)
        fireGlow = glow
        flickerFireGlow()

        let sparks = SKEmitterNode()
        sparks.particleTexture = bulbGlow
        sparks.particleBirthRate = 5
        sparks.particleLifetime = 1.1
        sparks.particleLifetimeRange = 0.5
        sparks.particlePositionRange = CGVector(dx: 50, dy: 6)
        sparks.emissionAngle = .pi / 2
        sparks.emissionAngleRange = 0.5
        sparks.particleSpeed = 34
        sparks.particleSpeedRange = 16
        sparks.particleSize = CGSize(width: 4, height: 4)
        sparks.particleScaleRange = 0.4
        sparks.particleScaleSpeed = -0.5
        sparks.particleColor = UIColor(red: 1, green: 0.62, blue: 0.2, alpha: 1)
        sparks.particleColorBlendFactor = 1
        sparks.particleAlphaSpeed = -0.8
        sparks.particleBlendMode = .add
        sparks.position = CGPoint(x: anchor.x, y: anchor.y + 6)
        sparks.zPosition = -16.5
        addChild(sparks)
        fireSparks = sparks
    }

    /// The glow's flicker: a new brightness and size every 0.06–0.18 s (brighter while the fire flares).
    private func flickerFireGlow() {
        guard let glow = fireGlow else { return }
        let flaring = CACurrentMediaTime() < fireFlareUntil
        let a = flaring ? CGFloat.random(in: 0.6...0.85) : CGFloat.random(in: 0.22...0.42)
        let s = flaring ? CGFloat.random(in: 1.15...1.3) : CGFloat.random(in: 0.94...1.06)
        let t = TimeInterval.random(in: 0.06...0.18)
        glow.run(.group([.fadeAlpha(to: a, duration: t), .scale(to: s, duration: t)])) { [weak self] in
            self?.flickerFireGlow()
        }
    }

    /// The fireplace caught a ball: the flames leap, the glow brightens and a shower of sparks goes up.
    private func flareFire() {
        guard let fire = fireSprite else { return }
        fireFlareUntil = CACurrentMediaTime() + 0.9
        fire.removeAction(forKey: "flare")
        fire.run(.sequence([.scaleY(to: 1.45, duration: 0.12), .scaleY(to: 1, duration: 0.9)]), withKey: "flare")
        fireSparks?.particleBirthRate = 60
        fire.run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.fireSparks?.particleBirthRate = 5 }]),
                 withKey: "sparks")
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = LmpTableLayout.wallFriction,
                         restitution: CGFloat = LmpTableLayout.wallRestitution,
                         category: UInt32 = LmpPhysicsCategory.wall,
                         z: CGFloat = -19.5,
                         drawn: Bool = true) {
        let path = CGMutablePath()
        path.addLines(between: points)

        let node = SKShapeNode(path: path)
        node.strokeColor = Self.wallColor
        node.lineWidth = 3
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = z

        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = category
        body.collisionBitMask = category == LmpPhysicsCategory.rampWall ? LmpPhysicsCategory.rampBall
            : LmpPhysicsCategory.ball
        node.physicsBody = body
        if category == LmpPhysicsCategory.rampWall {
            node.strokeColor = SKColor(red: 0.62, green: 0.86, blue: 0.92, alpha: 1)   // grey box: loft and ramp rails
            node.lineWidth = 2.5
        }
        if !drawn { node.strokeColor = .clear }     // T5 M9 v2: the wall is in the baked art

        addChild(node)
    }

    /// The rubber center post between the flipper tips. Its own category (`bumper`, so the ball reports a contact)
    /// with a lively rubber bounce; it scores a little and gives a soft knock.
    private func addCenterPost() {
        let r = LmpTableLayout.centerPostRadius
        let post = SKShapeNode(circleOfRadius: r)
        post.fillColor = hasTableArt ? .clear : Self.rubberColor       // T5 M9 v2: the post is in the baked art
        post.strokeColor = hasTableArt ? .clear : Self.wallColor
        post.lineWidth = 2
        post.position = LmpTableLayout.centerPost
        post.zPosition = 1
        post.name = "centerPost"
        let body = SKPhysicsBody(circleOfRadius: r)
        body.isDynamic = false
        body.restitution = LmpTableLayout.centerPostRestitution
        body.friction = 0.2
        body.categoryBitMask = LmpPhysicsCategory.bumper
        body.collisionBitMask = LmpPhysicsCategory.ball
        post.physicsBody = body
        addChild(post)
        centerPost = post
    }

    /// T5 M8 v23/v24: the center post's kick. Only a ball that was DROPPING STEEPLY onto the post (its velocity before
    /// this step: down faster than centerPostKickMinDrop, within ~27° of vertical) is sent toward the side it is on,
    /// angled up, so it lands on that flipper — a near-vertical drop
    /// used to clip the post's shoulder and fall through the gap beside it. A dead-centre drop goes the way it was
    /// drifting. Every other touch is the post's plain rubber bounce.
    private func kickOffCenterPost(_ ball: LmpBall, body: SKPhysicsBody) {
        let vin = ball.velocityBeforeStep
        guard -vin.dy > LmpTableLayout.centerPostKickMinDrop,
              abs(vin.dx) <= LmpTableLayout.centerPostKickMaxSlant * -vin.dy else { return }
        // T5 M8 v25: no "above the post's middle" test — at 60 Hz the contact arrives a step late, after the ball has
        // already slid below the post's centre (run 21: five identical 60 Hz drains went through unkicked). A ball
        // falling this steeply came from above anyway.
        let dx = ball.position.x - LmpTableLayout.centerPost.x
        var side: CGFloat = dx < 0 ? -1 : 1
        if abs(dx) < 2 { side = vin.dx < 0 ? -1 : 1 }
        let speed = min(max(hypot(vin.dx, vin.dy) * LmpTableLayout.centerPostKickScale,
                            LmpTableLayout.centerPostKickMin), LmpTableLayout.centerPostKickMax)
        let a = LmpTableLayout.centerPostKickAngle
        body.velocity = CGVector(dx: side * cos(a) * speed, dy: sin(a) * speed)
        ball.velocityBeforeStep = .zero     // one kick per drop: a second contact in the same step is a plain bounce
    }

    private func addPlunger() {
        let size = LmpTableLayout.plungerSize
        let node = SKShapeNode(rectOf: size, cornerRadius: 4)
        node.fillColor = SKColor(white: 0.65, alpha: 1)
        node.strokeColor = .clear
        node.position = LmpTableLayout.plungerRestPosition
        // T5 M9 v14: the rendered plunger, when the table art is in.
        if hasTableArt, let art = LmpTableLayout.artSprite("lmp_plunger", box: LmpTableLayout.plungerArtBox) {
            node.fillColor = .clear
            node.addChild(art)
        }

        let body = SKPhysicsBody(rectangleOf: size)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = LmpPhysicsCategory.wall
        body.collisionBitMask = LmpPhysicsCategory.ball
        node.physicsBody = body

        addChild(node)
        plunger = node
    }

    /// The launch gate across the top of the shooter lane: solid per ball, only for a ball above it moving down
    /// (a plunge going up swings the flap and passes; a ball coming back rolls off it into play).
    private func addLaunchGate() {
        let low = LmpTableLayout.gateLow, high = LmpTableLayout.gateHigh
        let node = SKNode()
        let body = SKPhysicsBody(edgeFrom: low, to: high)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = LmpPhysicsCategory.launchGate
        body.collisionBitMask = LmpPhysicsCategory.ball
        node.physicsBody = body
        addChild(node)

        let flap = SKNode()
        flap.position = high
        flap.zPosition = 2
        let closed = atan2(low.y - high.y, low.x - high.x) + .pi / 2
        let length = hypot(low.x - high.x, low.y - high.y)
        let blade = SKShapeNode(rect: CGRect(x: -2.5, y: -length, width: 5, height: length), cornerRadius: 2)
        blade.fillColor = SKColor(red: 0.85, green: 0.70, blue: 0.42, alpha: 1)
        blade.strokeColor = SKColor(white: 0.25, alpha: 1)
        blade.lineWidth = 1
        flap.addChild(blade)
        let pin = SKShapeNode(circleOfRadius: 4)
        pin.fillColor = SKColor(white: 0.88, alpha: 1)
        pin.strokeColor = SKColor(white: 0.25, alpha: 1)
        pin.lineWidth = 1
        flap.addChild(pin)
        flap.zRotation = closed
        addChild(flap)
        launchGateFlap = flap
        launchGateClosedAngle = closed
    }

    /// The launch gate, per ball: solid for a floor ball above it moving down; a ball crossing it going up swings it.
    private func updateGates() {
        let low = LmpTableLayout.gateLow, high = LmpTableLayout.gateHigh
        let gx = high.x - low.x, gy = high.y - low.y
        for ball in balls {
            let v = ball.physicsBody?.velocity ?? .zero
            let p = ball.position
            let above = gx * (p.y - low.y) - gy * (p.x - low.x) > 0
            ball.setLaunchGateSolid(above && v.dy < 0)
            // T5 M9 v11: previousPosition equals position here (it's set at the end of didSimulatePhysics), so the
            // flap never swung; the ball now remembers which side it was on at the last gate update.
            if !ball.aboveLaunchGate, above, v.dy > 0, p.x > low.x - 12, p.x < high.x + 12 { swingLaunchGate() }
            ball.aboveLaunchGate = above
            // The right orbit's deflector: the same rule.
            let dl = LmpTableLayout.rightDeflectorLow, dh = LmpTableLayout.rightDeflectorHigh
            let dAbove = (dh.x - dl.x) * (p.y - dl.y) - (dh.y - dl.y) * (p.x - dl.x) > 0
            ball.setOrbitDeflectorSolid(dAbove && v.dy < LmpTableLayout.deflectorClimbSpeed)
            // T5 M9 v10: the top gate: solid for a ball west of it unless it's moving left (over from the right lane).
            let tl = LmpTableLayout.topGateLow, th = LmpTableLayout.topGateHigh
            let tWest = (th.x - tl.x) * (p.y - tl.y) - (th.y - tl.y) * (p.x - tl.x) > 0
            ball.setTopGateSolid(tWest && v.dx > -LmpTableLayout.topGatePassSpeed)
            if tWest, !ball.westOfTopGate, v.dx < 0, p.y > tl.y - 10, p.x > th.x - 30 { swingTopGate() }
            ball.westOfTopGate = tWest
        }
    }

    private func swingTopGate() {
        guard let flap = topGateFlap else { return }
        sfx(.gate)
        let closed = topGateClosedAngle
        flap.removeAction(forKey: "swing")
        let open = SKAction.rotate(toAngle: closed - 1.2, duration: 0.07, shortestUnitArc: true)   // v21: swings west
        let back = SKAction.rotate(toAngle: closed, duration: 0.55, shortestUnitArc: true)
        back.timingMode = .easeIn
        flap.run(.sequence([open, back]), withKey: "swing")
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

    // MARK: - Build tag (debug builds)

    private func addBuildTag() {
        #if DEBUG
        let label = SKLabelNode(text: "T5 M9 v46")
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
        var text = "\(fps)T5 M9 v45 \(effectiveCameraMode.tag) · \(speed)"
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
    private var focusBall: LmpBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    @discardableResult
    private func placeBallOnPlunger() -> LmpBall {
        if nudge.tilted { nudge.newBall(); updateFlippers() } else { nudge.newBall() }   // round 8: a tilt ends here
        let r = LmpTableLayout.ballRadius
        let ball = LmpBall(at: CGPoint(x: LmpTableLayout.laneCenterX, y: LmpTableLayout.plungerRestTop + r + 2))
        addChild(ball)
        balls.append(ball)
        servedBall = ball
        return ball
    }

    private func removeBall(_ ball: LmpBall) {
        ball.removeFromParent()
        balls.removeAll(where: { $0 === ball })
        if servedBall === ball { servedBall = nil }
        #if DEBUG
        watchSpots[ObjectIdentifier(ball)] = nil
        watchHeld.remove(ObjectIdentifier(ball))
        #endif
    }

    private func removeAllBalls() {
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
        servedBall = nil
    }

    private func isOnPlunger(_ ball: LmpBall) -> Bool {
        ball.position.x > LmpTableLayout.laneWallX
            && ball.position.y < LmpTableLayout.plungerRestTop + LmpTableLayout.ballRadius * 3
    }

    private var plungerBall: LmpBall? {
        balls.first(where: { isOnPlunger($0) })
    }

    private var isBallOnPlunger: Bool { plungerBall != nil }

    /// Improve mode: this game's drains by way out, for the pause card (nil while Improve is off).
    var drainTally: [(label: String, count: Int)]? { settings.improveOn ? drainReplay?.tallyColumns : nil }

    /// Improve mode: this game's made shots, one cell per shot in the colour key (nil while Improve is off).
    var shotMeter: [(label: String, count: Int, color: SKColor)]? {
        guard settings.improveOn else { return nil }
        return ShotMeter.cells(LmpCoachBands.key, counts: shotCounts)
    }

    func newGame() {
        drainReplay?.resetTally()
        shotCounts = [:]
        #if DEBUG
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil                              // a new game stops the Shot Lab
        if !playLabStarting { stopPlayLab(saving: true) }   // and the Play Lab, unless it's starting its next evening
        watchSpots.removeAll()
        watchHeld.removeAll()
        watchLog.removeAll()
        #endif
        fpsLow = 0
        isAttractMode = false
        padAArmed = false                          // the A press that started the game isn't a plunger pull
        removeAllBalls()
        nextBallAt = nil
        bannerClearAt = nil
        plunger.position = LmpTableLayout.plungerRestPosition
        bookTargets.forEach { $0.raise() }
        pendingDrops.removeAll()
        bankResetAt = nil
        fireplaceFindLit = false
        loopCombo = 0
        lastLoopAt = -100
        ballFinds = 0
        ballRegulars = 0
        ballLoops = 0
        armchairActedAt = -100
        bonusBannerUntil = -100
        cat.reset()
        game.reset()
        // M6 round 3: she starts the evening on any perch you own.
        let start = LmpShop.shared.ownedPerches.randomElement(using: &labRandom) ?? .shelf
        cat.move(to: start, animated: false)
        game.catPerch = start
        catRoamAt = gameTime + Double.random(in: LmpTableLayout.catRoamSeconds, using: &labRandom)
        lamps.stopShow()
        eveningStart = gameTime
        request = nil
        setUpCozy()
        // M8 round 4: tonight's season, on the LED strip until the first regular comes in.
        game.seasonLine = LmpShop.shared.seasonLine
        game.status = game.seasonLine
        // M8 round 5: the season's festival, if it's lit (on the LED strip instead of the season).
        festivalLit = LmpShop.shared.festivalLit
        festivalActive = false
        setFestivalLights(false)                                  // T5 M9 v26
        visitorDue = false
        game.festivalLine = LmpShop.shared.festivalLine
        if festivalLit { game.status = "Festival Night · the \(LmpShop.shared.season.festival) · shoot the fireplace" }
        nextRequestAt = gameTime + LmpTableLayout.firstRequestDelay * requestDelayScale
        rushActive = false
        rushBallsToServe = 0
        rushSaveUntil = 0
        placeBallOnPlunger()
        startOfBall()
        refreshCamera()
    }

    private func showBanner(_ text: String) {
        if gameTime < bonusBannerUntil { return }       // T5 M8 v26: the bonus banner stays up
        #if DEBUG
        rulesLab?.log(text)
        playLab?.banner(text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + LmpTableLayout.bannerSeconds
    }

    /// T5 M9 v42 (juice round 2): the fire crackles and the rain taps the window under the whole evening, at the sound
    /// slider's volume × their gains; silent for robots and the labs.
    private func updateAmbience(_ dt: Float) {
        var quiet = isLabRunning
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { quiet = true }   // round 20: not when watched
        #endif
        let v = quiet ? 0 : Float(settings.soundVolume)
        sound.setLoop(.fire, target: v * LmpTableLayout.fireLoopGain)
        sound.setLoop(.rain, target: v * LmpTableLayout.rainLoopGain)
        sound.stepLoops(dt: dt)
    }

    private func sfx(_ s: LmpSound) {
        if isLabRunning { return }                 // the robot plays silently
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { return }   // and so do the Play Lab's players (round 20: not when watched)
        #endif
        sound.play(s, volume: Float(settings.soundVolume))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode, !isLabRunning else { return }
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
        return p.x > b.width * LmpTableLayout.plungerZoneMinX && p.y > b.height * LmpTableLayout.plungerZoneMinY
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), LmpTableLayout.plungerMaxPull)
                plunger.position.y = LmpTableLayout.plungerRestPosition.y - plungerPull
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
        var left = activeTouches.values.contains(.left) || padLeft || robotLeft
        var right = activeTouches.values.contains(.right) || padRight || robotRight
        #if DEBUG
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }      // round 8: tilted — dead flippers until the next ball
        if left && !leftFlipper.isPressed { sfx(.flipper) }
        if right && !rightFlipper.isPressed { sfx(.flipper) }
        if left && !leftFlipper.isPressed { coachFlip(0) }
        if right && !rightFlipper.isPressed { coachFlip(1); coachFlip(2) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
        loftFlipper?.isPressed = right
    }

    // MARK: Improve mode (2026-10-26)

    /// The flip-spot coach: the three flippers at rest with the Lamplight's Shot Lab bands (LmpCoachBands). The loft
    /// flipper's marks draw lifted with its picture and over the loft art.
    private func buildCoach() {
        let rest = LmpTableLayout.flipperRestAngle
        let lower = { (pivot: CGPoint, pointsLeft: Bool, b120: [FlipCoach.Band], b60: [FlipCoach.Band]) in
            FlipCoach.Flipper(pivot: pivot, pointsLeft: pointsLeft, restAngle: rest,
                              length: LmpTableLayout.flipperLength, pivotRadius: LmpTableLayout.flipperPivotRadius,
                              tipRadius: LmpTableLayout.flipperTipRadius, bands120: b120, bands60: b60)
        }
        let loft = FlipCoach.Flipper(pivot: LmpTableLayout.loftFlipperPivot, pointsLeft: true, restAngle: rest,
                                     length: LmpTableLayout.loftFlipperLength,
                                     pivotRadius: LmpTableLayout.loftFlipperPivotRadius,
                                     tipRadius: LmpTableLayout.loftFlipperTipRadius,
                                     bands120: LmpCoachBands.loft120, bands60: LmpCoachBands.loft60,
                                     drawnLift: LmpTableLayout.loftLift, zOffset: 16)   // 5 + 16: over the loft flipper (20)
        let c = FlipCoach(flippers: [lower(LmpTableLayout.leftFlipperPivot, false, LmpCoachBands.left120, LmpCoachBands.left60),
                                     lower(LmpTableLayout.rightFlipperPivot, true, LmpCoachBands.right120, LmpCoachBands.right60),
                                     loft],
                          ballRadius: LmpTableLayout.ballRadius)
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

    /// The lit shots by lamp name. The fireplace lamp lights the book bank while it's up and the fireplace once it's down
    /// (LmpCoachBands draws both over the same spot).
    private func litShots() -> Set<String> {
        func isLit(_ name: String) -> Bool {
            switch lamps.state(of: name) {
            case .on?, .blink?, .fastBlink?: return true
            default: return false
            }
        }
        var lit = Set(["leftLoop", "rightLoop", "ramp", "kettle", "mail", "windowSeat"].filter(isLit))
        if isLit("fireplace") { lit.insert(bookTargets.allSatisfy({ $0.isDown }) ? "fireplace" : "bookTarget") }
        return lit
    }

    /// A flipper went up: the coach flashes the band the ball was in (0 left, 1 right on the floor; 2 the loft).
    private func coachFlip(_ index: Int) {
        guard let coach, !coach.isHidden else { return }
        let onLoft = index == 2
        coach.flipped(flipper: index, balls: balls.filter { $0.isUpper == onLoft && $0.heldIn == nil }.map { $0.position })
    }

    /// Round 8: a nudge, from a flick of a flipper finger or the pad. Every free floor ball gets the kick; the rule in
    /// Nudge decides the warning and the tilt (the flippers are dead until the next ball is served).
    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { !$0.isUpper && $0.ride == nil && $0.heldIn == nil && !isOnPlunger($0) }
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
        plunger?.position = LmpTableLayout.plungerRestPosition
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
        plunger?.position = LmpTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releasePlunger() {
        let maxPull = LmpTableLayout.plungerMaxPull
        let power = plungerPull < 4 ? LmpTableLayout.tapLaunchPower : plungerPull / maxPull
        if let ball = plungerBall, let body = ball.physicsBody {
            if ballSaveArmed, has(.clock) { ballSaveUntil = gameTime + LmpTableLayout.clockSaveSeconds }
            ballSaveArmed = false
            ball.launched = true
            ball.launchPower = power
            let speed = LmpTableLayout.minLaunchSpeed
                + power * (LmpTableLayout.maxLaunchSpeed - LmpTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
            sfx(.launch)
        }
        plunger.run(.move(to: LmpTableLayout.plungerRestPosition, duration: 0.04))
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
            plungerPull = pull * LmpTableLayout.plungerMaxPull
            plunger.position.y = LmpTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            // A quick press of A (under 4 pt of pull) is a medium launch; a stick barely nudged does nothing.
            let peak = padPeakPull * LmpTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0
            padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = LmpTableLayout.plungerRestPosition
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
        if shotLab != nil {                        // Shot Lab: the robot's frame instead of a game frame
            sound.stopLoops()                      // T5 M9 v42: no ambience under the Shot Lab
            updateShotLab(CGFloat(step))
            return
        }
        #endif
        if isAttractMode {
            lamps.update(time: now)                // the attract chase runs on the menu
            return
        }

        let dt = CGFloat(step)
        lastStep = dt
        updateAmbience(Float(step))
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
        loftFlipper.step(dt: dt)
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateGates()
        updateBank(now)
        updateScoops(now)
        updateRides(now)
        updateCat(dt, now: now)
        updateSpinner(dt, now: now)
        updateLamps(now)

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }
        updateRequests(now)
        updateRush(now)
        if let due = visitorClearAt, now >= due {
            visitorClearAt = nil
            game.visitor = nil
        }
        if let due = findToastClearAt, now >= due {
            findToastClearAt = nil
            game.findToast = nil
        }

        // Drain: remove every ball off the bottom; a ball is lost only when none are left.
        let drained = balls.filter { $0.position.y < -LmpTableLayout.ballRadius * 3 }
        if !drained.isEmpty {
            if let drainReplay, !drainReplay.isHidden {
                drained.forEach { drainReplay.drained(ObjectIdentifier($0), at: $0.position) }
            }
            drained.forEach { removeBall($0) }
            if !nudge.tilted, rushActive, now < rushSaveUntil {   // round 8b′: a tilt ends the saves
                // M8 round 2: the Rush's ball save puts them straight back in.
                rushBallsToServe += drained.count
                showBanner("SAVED · BALL BACK IN")
            } else if rushActive, balls.count + rushBallsToServe <= 1 {
                endRush()
            } else if !rushActive, now < ballSaveUntil, !nudge.tilted {
                // M8 round 3: the grandfather clock's save at the start of a ball (once per ball).
                ballSaveUntil = 0
                rushBallsToServe += drained.count
                rushLaunchAt = now + 0.6
                showBanner("GRANDFATHER CLOCK · BALL SAVED")
                sfx(.ballSave)                         // T5 M9 v41
            }
            if balls.isEmpty, rushBallsToServe == 0, nextBallAt == nil {
                // Improve: the last ball is gone, so pull back to the full table for its replay (never while
                // other balls are still in play or a ball save is putting one back).
                if let drainReplay, !drainReplay.isHidden { replayCameraUntil = now + 3.0 }
                cameraRig.shake(strength: 4, duration: 0.3)
                sfx(.drain)
                let bonusShown = payBonus()                // T5 M8 v26: before the ball count (and the best evening)
                game.ballDrained()
                if !game.isGameOver {
                    nextBallAt = now + (bonusShown ? LmpTableLayout.bonusBannerSeconds : 1.0)
                } else {
                    // M8 round 5: a festival still lit on the season's last evening is gone tomorrow.
                    if festivalLit, LmpShop.shared.eveningOfSeason == LmpSeason.eveningsPerSeason {
                        game.festivalLine = "The \(LmpShop.shared.season.festival) slipped by · next year"
                    }
                    LmpShop.shared.endEvening(score: game.score)
                    catFlapLit = false
                    #if DEBUG
                    saveWatchLog()
                    #endif
                }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            placeBallOnPlunger()
            startOfBall()
        }

        #if DEBUG
        runWatchdog(now)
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
        for ball in balls where !ball.isUpper && ball.ride == nil && ball.heldIn == nil {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: [CGPoint(x: LmpTableLayout.laneGuideX, y: LmpTableLayout.laneGuideTop), CGPoint(x: LmpTableLayout.laneGuideX, y: LmpTableLayout.laneGuideBend), LmpTableLayout.leftGuideEnd], mirrorSum: LmpTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    override func didSimulatePhysics() {
        loftFlipper?.liftDrawing()                                        // T5 M9 v3: its picture on the raised loft
        let line = LmpTableLayout.rightOutlaneLine
        for ball in balls {
            guard let body = ball.physicsBody else { continue }
            // T5 M8 v12: a flip gives the ball its full speed at 60 Hz too (the loft flipper for loft balls).
            if ball.ride == nil, ball.heldIn == nil {
                let r = LmpTableLayout.ballRadius
                if ball.isUpper {
                    loftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                } else {
                    leftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                    rightFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                }
            }
            let v = body.velocity
            let speed = hypot(v.dx, v.dy)
            if speed > LmpTableLayout.maxBallSpeed {
                let scale = LmpTableLayout.maxBallSpeed / speed
                body.velocity = CGVector(dx: v.dx * scale, dy: v.dy * scale)
            }
            ball.velocityBeforeStep = body.velocity      // T5 M8 v24: for the center post's steep-drop test
            // The right outlane: crossing its line going down marks the ball (the cat-flap save comes with the rules).
            let p0 = ball.previousPosition, p = ball.position
            if ball.ride != nil {
                // carried by the scene: no switches
            } else if ball.isUpper {
                updateUpperBall(ball, from: p0, to: p)
            } else {
                // T5 M8 v17: a floor ball found outside the side walls goes back inside (and the Play Lab hears where it
                // was the frame before, to find how it got out).
                if p.y > LmpTableLayout.apronTopY, p.y < LmpTableLayout.archStartY,
                   p.x < LmpTableLayout.leftWallX - 2 || p.x > LmpTableLayout.rightWallX + 2 {
                    rescueFromWall(ball, from: p0)
                }
                if p0.y >= line.a.y, p.y < line.a.y, p.x > line.a.x, p.x < line.b.x {
                    ball.inRightOutlane = true
                    if catFlapLit, !isLabRunning { catFlapSave(ball) }
                }
                if ball.launched, p.y < LmpTableLayout.launchedClearY, p.x < LmpTableLayout.laneWallX { ball.launched = false }
                let loop = LmpTableLayout.loopSwitch.crossing(from: p0, to: p)
                if loop != .none { madeLoop(ball, rightToLeft: loop == .forward) }
                if LmpTableLayout.kettleSpinnerSwitch.crossing(from: p0, to: p) != .none, let sp = spinner {
                    let v = body.velocity
                    sp.kick(ballSpeed: hypot(v.dx, v.dy))
                    shotEvent("spinner")
                    body.velocity = CGVector(dx: v.dx * LmpSpinner.ballSpeedKept, dy: v.dy * LmpSpinner.ballSpeedKept)
                }
                // Into the ramp's mouth: up onto the upper layer.
                // T5 M9 v30: or found inside the ramp's closed entry going up (see LmpTableLayout.rampEntryArea).
                if ball.heldIn == nil,
                   LmpTableLayout.rampEntrySwitch.crossing(from: p0, to: p) == .forward
                    || (body.velocity.dy > 0 && LmpTableLayout.rampEntryArea.contains(p)) {
                    ball.setUpper(true)
                }
            }
            ball.previousPosition = p
            ball.height = surfaceHeight(of: ball)
            ball.updateLook()
        }
    }

    /// T5 M8 v17 (Play Lab: a slow ball leaving the loft's chute was seen at (-59, 794), past the left wall in a single
    /// frame, even after v14's contact refresh): puts a floor ball that got outside a side wall back just inside it,
    /// moving gently inward. In debug builds it's reported as a "wallRescue" incident at the point it was the frame
    /// before, so the next run shows where balls get out.
    private func rescueFromWall(_ ball: LmpBall, from p0: CGPoint) {
        guard let body = ball.physicsBody else { return }
        let r = LmpTableLayout.ballRadius
        let left = ball.position.x < LmpTableLayout.playfieldCenterX
        ball.position = CGPoint(x: left ? LmpTableLayout.leftWallX + r + 2 : LmpTableLayout.rightWallX - r - 2,
                                y: ball.position.y)
        let v = body.velocity
        body.velocity = CGVector(dx: (left ? 1 : -1) * abs(v.dx) * 0.3, dy: v.dy)
        #if DEBUG
        recordIncident(PlayIncident(kind: "wallRescue", x: Double(p0.x).rounded(), y: Double(p0.y).rounded(),
                                    upper: ball.isUpper, time: (gameTime - eveningStart).rounded()))
        #endif
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        placeBuildTag()
    }

    // MARK: - Finds (milestone 6)

    /// Finds a book (saved at once) and shows it under the score. The robot never finds anything.
    private func awardFind(from source: LmpFindSource) {
        if isLabRunning { return }
        let find = LmpShop.shared.find(from: source, lucky: game.lucky, festival: festivalActive,
                                       treasureBoost: has(.windowSeat) && game.lucky)
        game.findsTonight += 1
        if source == .loft { game.loftFindsTonight += 1 }        // plan 2 round 19
        ballFinds += 1
        labObjective("find")
        if find.isNew { game.newTonight += 1; refreshShelf() }
        game.findToast = find
        findToastClearAt = gameTime + LmpTableLayout.findToastSeconds
        sfx(find.book.rarity >= .rare ? .rareFind : .find)
    }

    // MARK: - Requests (milestone 8)

    /// The arrows that show a request step.
    private static func requestLamps(for step: LmpRequestStep) -> [String] {
        switch step {
        case .bookshelf: return ["fireplace"]
        case .loop: return ["leftLoop", "rightLoop"]
        case .ramp, .loft: return ["ramp"]
        case .kettle: return ["kettle"]
        case .mail: return ["mail"]
        }
    }

    /// A regular comes in when it's time (one at a time).
    private func updateRequests(_ now: TimeInterval) {
        guard request == nil, !game.isGameOver, let due = nextRequestAt, now >= due else { return }
        nextRequestAt = nil
        let r = visitorDue ? LmpRegulars.request(from: LmpRegulars.winterVisitor)
            : LmpRegulars.next(after: lastRegular, winter: LmpShop.shared.season == .winter)
        visitorDue = false
        request = r
        lastRegular = r.regular
        showBanner("\(r.regular.name.uppercased()) COMES IN")
        game.status = statusText(r)
        game.visitor = r                                   // their card under the score
        visitorClearAt = now + LmpTableLayout.visitorCardSeconds
        sfx(.regular)
    }

    /// A shot was made: if it's the request's next step, move on; the last step finishes it.
    private func requestEvent(_ step: LmpRequestStep) {
        guard !isLabRunning, var r = request, r.step == step else { return }
        r.stepIndex += 1
        if r.isDone {
            request = nil
            game.requestsTonight += 1
            labObjective("request")
            // T5 M8 v26: each regular helped counts toward the bonus and raises its multiplier.
            ballRegulars += 1
            if game.bonusX < LmpTableLayout.bonusMaxX {
                game.bonusX += 1
                if game.bonusX == 3 { labObjective("bonus3x") }
            }
            game.add(LmpTableLayout.requestPoints * (rushActive ? 2 : 1))
            let level = LmpShop.shared.finishRequest(for: r.regular)
            game.festivalLine = LmpShop.shared.festivalLine
            // M8 round 5: the season's goal met tonight lights its festival.
            let nowLit = !festivalLit && !festivalActive && LmpShop.shared.festivalLit
            if nowLit { festivalLit = true }
            // T5 M8 v20: the rocking chair relights the cat flap.
            let chairRelit = has(.rockingChair) && !catFlapLit
            if chairRelit {
                catFlapLit = true
                rockingChairActedAt = gameTime
            }
            showBanner("THANK YOU! · \(r.regular.name.uppercased()) · "
                       + (nowLit ? "FESTIVAL NIGHT IS LIT"
                                 : chairRelit ? "ROCKING CHAIR · CAT FLAP LIT"
                                              : "FRIENDSHIP \(level)" + (rushActive ? " · ×2" : "")))
            sfx(.thankYou)
            if !rushActive, game.requestsTonight % LmpTableLayout.rushEvery == 0 { startRush() }
            game.status = statusText(nil)
            nextRequestAt = gameTime + (rushActive ? LmpTableLayout.rushRequestDelay
                                                   : LmpTableLayout.nextRequestDelay * requestDelayScale)
        } else {
            request = r
            game.status = statusText(r)
            sfx(.regular)
        }
    }

    /// The LED strip's bottom row: the request in progress, with the Rush in front while it lasts.
    private func statusText(_ r: LmpRequest?) -> String? {
        guard rushActive else { return r?.status }
        let head = festivalActive ? LmpShop.shared.season.festival.uppercased() : "RUSH"
        return head + " ×2 · " + (r?.status ?? "the next regular's on the way")
    }

    // MARK: - End-of-ball bonus (T5 M8 v26)

    /// A ball is really lost: pays this ball's tally times the multiplier, then the multiplier goes back to 1X unless the
    /// armchair keeps it. Returns whether a banner went up (the next ball waits for it).
    private func payBonus() -> Bool {
        // 2026-12-11 rules audit (LMP-NEG-01): a tilted ball forfeits its bonus.
        let base = nudge.tilted ? 0 : ballFinds * LmpTableLayout.bonusPerFind + ballRegulars * LmpTableLayout.bonusPerRegular
            + ballLoops * LmpTableLayout.bonusPerLoop
        ballFinds = 0
        ballRegulars = 0
        ballLoops = 0
        let x = game.bonusX
        let kept = has(.armchair) && x > 1 && game.ballsLeft > 1     // not on the evening's last ball
        if kept { armchairActedAt = gameTime } else { game.bonusX = 1 }
        var text: String
        if base > 0 {
            game.add(base * x)
            text = x > 1 ? "BONUS \(base.formatted()) × \(x) = \((base * x).formatted())" : "BONUS \(base.formatted())"
            if kept { text += " · ARMCHAIR KEEPS \(x)X" }
        } else if kept {
            text = "ARMCHAIR · \(x)X KEPT"
        } else {
            return false
        }
        showBanner(text)
        bannerClearAt = gameTime + LmpTableLayout.bonusBannerSeconds
        bonusBannerUntil = gameTime + LmpTableLayout.bonusBannerSeconds
        return true
    }

    // MARK: - Cozy spots (milestone 8 round 3)

    /// Whether a cozy piece is in a spot tonight (never for the Shot Lab robot).
    private func has(_ piece: LmpCozy) -> Bool { !isLabRunning && cozy.contains(piece) }

    /// The shop bell brings regulars in twice as fast.
    private var requestDelayScale: Double { has(.shopBell) ? 0.5 : 1 }

    /// Reads tonight's cozy spots and puts each piece's icon on its lamp.
    private func setUpCozy() {
        let placed = LmpShop.shared.placedCozy
        cozy = Set(placed)
        cozySlots = Array(placed.prefix(LmpTableLayout.cozyLamps.count))
        cat.napsMore = has(.catBed)                    // T5 M8 v21: the cat bed
        game.cozy = placed
        ballSaveUntil = 0
        ballSaveArmed = false
        ladderDropAt = nil
        ladderDropped = false
        for (i, icon) in cozyIcons.enumerated() {
            if i < cozySlots.count,
               let image = UIImage(systemName: cozySlots[i].symbol)?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                icon.texture = SKTexture(image: image)
                icon.isHidden = false
            } else {
                icon.isHidden = true
            }
        }
        refreshShelf()                                            // T5 M9 v20
        refreshSeasonArt()                                        // T5 M9 v25
        for (i, spot) in cozyPieceNodes.enumerated() {           // T5 M9 v19: tonight's pieces on the hearth
            spot.removeAllChildren()
            if i < cozySlots.count,
               let art = LmpTableLayout.artSprite("lmp_cozy_\(cozySlots[i].rawValue)", box: LmpTableLayout.cozyArtBox) {
                spot.addChild(art)
            }
        }
    }

    /// T5 M9 v25: the season's decoration on the mantel (under the balls and the cat) and its light in the loft window.
    private func refreshSeasonArt() {
        let season = "\(LmpShop.shared.season)"
        seasonMantel?.removeFromParent(); seasonMantel = nil
        seasonWindow?.removeFromParent(); seasonWindow = nil
        if let m = LmpTableLayout.artSprite("lmp_season_mantel_\(season)", box: LmpTableLayout.seasonMantelArtBox) {
            m.position = LmpTableLayout.seasonMantelAnchor
            m.zPosition = 9
            addChild(m)
            seasonMantel = m
        }
        let r = LmpTableLayout.seasonWindowRect
        if UIImage(named: "lmp_season_window_\(season)") != nil {
            let w = SKSpriteNode(imageNamed: "lmp_season_window_\(season)")
            w.anchorPoint = .zero
            w.size = r.size
            w.position = CGPoint(x: r.minX, y: r.minY + LmpTableLayout.loftLift)
            w.zPosition = -18
            addChild(w)
            seasonWindow = w
        }
    }

    /// T5 M9 v20: each genre's section shows one spine per quarter of its books found (rounded up, so the first book
    /// shows), and the sixth, gilt-labelled spine when the genre is complete.
    private func refreshShelf() {
        let shop = LmpShop.shared
        let n = LmpTableLayout.shelfSpinesPerSection
        for (g, section) in shelfSections.enumerated() where g < LmpShop.genres.count {
            let titles = LmpShop.books.filter { $0.genre == LmpShop.genres[g].name }
            let owned = titles.filter { shop.owns($0) }.count
            let spines = owned >= titles.count ? n
                : Int((Double(owned * (n - 1)) / Double(max(titles.count, 1))).rounded(.up))
            if shelfShown[g] == spines { continue }
            shelfShown[g] = spines
            section.removeAllChildren()
            if spines > 0,
               let art = LmpTableLayout.artSprite("lmp_shelf_\(g)_\(spines)", box: LmpTableLayout.shelfSectionArtBox) {
                section.addChild(art)
            }
        }
    }

    /// A new ball on the plunger: the clock's save is armed for its plunge, and the reading lamp opens the fireplace.
    private func startOfBall() {
        catFlapLit = true
        ballSaveArmed = true
        ballSaveUntil = 0
        if has(.readingLamp), !bookTargets.allSatisfy({ $0.isDown }) {
            bookTargets.forEach { $0.drop() }
            pendingDrops.removeAll()
            fireplaceFindLit = true
            showBanner("READING LAMP · FIREPLACE OPEN")
        }
    }

    // MARK: - The Evening Rush (milestone 8 round 2)

    /// Enough requests done: the door opens, a second ball is plunged in for you and requests pay double.
    private func startRush() {
        rushActive = true
        game.rushesTonight += 1
        labObjective("rush")
        rushBallsToServe = 1
        rushLaunchAt = gameTime + LmpTableLayout.rushLaunchDelay
        rushSaveUntil = .infinity                      // the save starts when the Rush ball goes in
        showBanner("THE EVENING RUSH · REQUESTS PAY DOUBLE")
        lamps.play(.sweep, at: gameTime)
        sfx(.rush)
    }

    /// Plunges the Rush's balls in one at a time (waiting while a ball sits on the plunger).
    private func updateRush(_ now: TimeInterval) {
        guard rushBallsToServe > 0, now >= rushLaunchAt, !isBallOnPlunger else { return }
        rushBallsToServe -= 1
        rushLaunchAt = now + 0.8
        if rushSaveUntil == .infinity {
            rushSaveUntil = now + (festivalActive ? LmpTableLayout.festivalSaveSeconds : LmpTableLayout.rushSaveSeconds)
                + (has(.clock) ? LmpTableLayout.clockRushBonus : 0)
        }
        let ball = placeBallOnPlunger()
        ball.launched = true
        let speed = LmpTableLayout.minLaunchSpeed
            + LmpTableLayout.rushLaunchPower * (LmpTableLayout.maxLaunchSpeed - LmpTableLayout.minLaunchSpeed)
        ball.physicsBody?.velocity = CGVector(dx: 0, dy: speed)
        plunger.run(.sequence([.moveBy(x: 0, y: -14, duration: 0.05), .move(to: LmpTableLayout.plungerRestPosition, duration: 0.04)]))
        sfx(.launch)
    }

    /// Back to one ball: the Rush is over (requests pay as usual again).
    private func endRush() {
        rushActive = false
        rushSaveUntil = 0
        if festivalActive {
            festivalActive = false
            setFestivalLights(false)                              // T5 M9 v26
            showBanner("WHAT A NIGHT · FESTIVAL NIGHT IS OVER")
        } else {
            showBanner("THE RUSH IS OVER")
        }
        game.status = statusText(request)
    }

    // MARK: - Festival Night (milestone 8 round 5)

    /// The lit festival's fireplace shot: the whole village comes in. Up to three balls (the others plunged in for you),
    /// a longer save, every shot lit, requests ×2, the rarest finds. In winter the visitor is the next to come in.
    private func startFestival() {
        festivalLit = false
        festivalActive = true
        rushActive = true
        let season = LmpShop.shared.season
        setFestivalLights(true)                                   // T5 M9 v26
        LmpShop.shared.holdFestival()
        game.festivalTonight = season.festival
        game.festivalLine = LmpShop.shared.festivalLine
        labObjective("festival")
        rushBallsToServe = max(0, LmpTableLayout.festivalBalls - balls.count)
        rushLaunchAt = gameTime + LmpTableLayout.rushLaunchDelay
        rushSaveUntil = .infinity                      // the save starts when the first festival ball goes in
        if season == .winter, request?.regular != LmpRegulars.winterVisitor, lastRegular != LmpRegulars.winterVisitor {
            visitorDue = true
            if request == nil { nextRequestAt = min(nextRequestAt ?? .infinity, gameTime + LmpTableLayout.rushRequestDelay) }
        }
        showBanner("THE \(season.festival.uppercased()) · THE WHOLE VILLAGE IS HERE")
        game.status = statusText(request)
        lamps.play(.sweep, at: gameTime)
        sfx(.festival)
    }

    /// T5 M9 v26: Festival Night's string lights: strands across the shop above everything on the table (over the
    /// evening's dimming too), bulbs in the season's colours twinkling out of step; they fade in and out with the festival.
    private func setFestivalLights(_ on: Bool) {
        if !on {
            guard let lights = festivalLights else { return }
            festivalLights = nil
            lights.run(.sequence([.fadeOut(withDuration: 0.8), .removeFromParent()]))
            return
        }
        guard festivalLights == nil else { return }
        let colors: [SKColor]
        var bulbRadius: CGFloat = 2.6
        switch LmpShop.shared.season {
        case .spring: colors = [SKColor(red: 1.0, green: 0.62, blue: 0.78, alpha: 1), SKColor(white: 1, alpha: 1),
                                SKColor(red: 0.75, green: 0.95, blue: 0.65, alpha: 1)]
        case .summer: colors = [SKColor(red: 1.0, green: 0.55, blue: 0.20, alpha: 1), SKColor(red: 0.95, green: 0.25, blue: 0.20, alpha: 1),
                                SKColor(red: 1.0, green: 0.85, blue: 0.30, alpha: 1)]
            bulbRadius = 3.6                                      // paper lanterns for Midsummer
        case .autumn: colors = [SKColor(red: 1.0, green: 0.70, blue: 0.25, alpha: 1), SKColor(red: 1.0, green: 0.50, blue: 0.12, alpha: 1),
                                SKColor(red: 1.0, green: 0.86, blue: 0.50, alpha: 1)]
        case .winter: colors = [SKColor(white: 1, alpha: 1), SKColor(red: 1.0, green: 0.25, blue: 0.25, alpha: 1),
                                SKColor(red: 0.35, green: 0.90, blue: 0.45, alpha: 1), SKColor(red: 0.45, green: 0.65, blue: 1.0, alpha: 1)]
        }
        let node = SKNode()
        node.zPosition = 41                                       // over the dimming (40)
        node.alpha = 0
        var k = 0
        for strand in LmpTableLayout.festivalStrands {
            let a = strand.a, b = strand.b
            let c = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - 2 * strand.sag)
            let path = CGMutablePath()
            path.move(to: a)
            path.addQuadCurve(to: b, control: c)
            let wire = SKShapeNode(path: path)
            wire.strokeColor = SKColor(white: 0.10, alpha: 0.9)
            wire.lineWidth = 1.2
            node.addChild(wire)
            let n = max(2, Int(hypot(b.x - a.x, b.y - a.y) / LmpTableLayout.festivalBulbSpacing))
            for i in 1..<n {
                let t = CGFloat(i) / CGFloat(n), u = 1 - t
                let p = CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x,
                                y: u * u * a.y + 2 * u * t * c.y + t * t * b.y - bulbRadius)
                let color = colors[k % colors.count]
                k += 1
                let glow = SKSpriteNode(texture: bulbGlow, size: CGSize(width: bulbRadius * 7, height: bulbRadius * 7))
                glow.color = color
                glow.colorBlendFactor = 1
                glow.blendMode = .add
                glow.position = p
                node.addChild(glow)
                let bulb = SKShapeNode(circleOfRadius: bulbRadius)
                bulb.fillColor = color
                bulb.strokeColor = SKColor(white: 0.15, alpha: 0.8)
                bulb.lineWidth = 0.6
                bulb.position = p
                node.addChild(bulb)
                let low = SKAction.fadeAlpha(to: 0.35, duration: Double.random(in: 0.5...1.1))
                let high = SKAction.fadeAlpha(to: 1.0, duration: Double.random(in: 0.5...1.1))
                glow.run(.sequence([.wait(forDuration: Double.random(in: 0...1.2)), .repeatForever(.sequence([low, high]))]))
            }
        }
        addChild(node)
        node.run(.fadeIn(withDuration: 0.6))
        festivalLights = node
    }

    /// During the festival every lit shot pays a little extra.
    private func festivalShot() {
        guard festivalActive, !isLabRunning else { return }
        game.add(LmpTableLayout.festivalShotPoints)
    }

    /// A loop combo or a full plunge: better odds on rare books for the rest of the evening.
    private func makeLucky() {
        guard !game.lucky, !isLabRunning else { return }
        game.lucky = true
        labObjective("luckyEvening")
        showBanner("LUCKY EVENING")
    }

    // MARK: - The loft (milestone 3)

    /// Carries a ball along a straight line onto the loft (no collisions on the way), then lets it go.
    /// T5 M9 v3: how high the surface under a ball is, for drawing it (the raised loft, the ramp, the chute). Both
    /// rides (the hatch and the dumbwaiter) end on the loft, so a riding ball rises as it goes.
    private func surfaceHeight(of ball: LmpBall) -> CGFloat {
        if let ride = ball.ride {
            return LmpTableLayout.loftHeight * CGFloat(min(max((gameTime - ride.start) / ride.duration, 0), 1))
        }
        return ball.isUpper ? LmpTableLayout.upperHeight(at: ball.position) : 0
    }

    private func startRide(_ ball: LmpBall, to end: CGPoint, seconds: TimeInterval, exit: CGVector) {
        ball.setUpper(true)
        var start = gameTime
        #if DEBUG
        if shotLab != nil { start = shotLabTime }  // T5 M9 v46: updateRides runs on the lab's clock there; the ball sat in the kettle
        #endif
        ball.ride = (from: ball.position, to: end, start: start, duration: seconds, exit: exit)
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.velocity = .zero
    }

    private func updateRides(_ now: TimeInterval) {
        for ball in balls {
            guard let ride = ball.ride, let body = ball.physicsBody else { continue }
            let t = CGFloat(min(max((now - ride.start) / ride.duration, 0), 1))
            let e = t * t * (3 - 2 * t)                       // ease in and out
            ball.position = CGPoint(x: ride.from.x + (ride.to.x - ride.from.x) * e,
                                    y: ride.from.y + (ride.to.y - ride.from.y) * e)
            body.velocity = .zero
            if t >= 1 {
                ball.ride = nil
                ball.previousPosition = ball.position
                body.affectedByGravity = true
                body.velocity = ride.exit
            }
        }
    }

    /// A ball on the ramp or the loft: made the ramp, rolled back out of its mouth, or drained off the loft down the
    /// chute into the left lane. Safety net: an upper ball that ends up below the ramp's mouth goes back to the floor.
    private func updateUpperBall(_ ball: LmpBall, from p0: CGPoint, to p: CGPoint) {
        if LmpTableLayout.rampMadeSwitch.crossing(from: p0, to: p) == .forward {
            game.add(LmpTableLayout.rampPoints)
            festivalShot()
            shotEvent("ramp")
            labObjective("loft")
            requestEvent(.ramp)
            requestEvent(.loft)
            showBanner("UP TO THE LOFT")
            sfx(.ramp)
            hitHaptic.impactOccurred(intensity: 0.7)
        }
        // Safety nets (T5 M6 v2): below the ramp's mouth, right of the ramp, or above the ramp's turn right of the
        // loft are all places no ramp or loft ball can be; put such a ball back on the floor.
        let outside = p.y < LmpTableLayout.rampMouth.y - 40
            || p.x > LmpTableLayout.rampMouthRightX + 30
            || (p.x > LmpTableLayout.loftRightX + 5 && p.y > LmpTableLayout.loftDoorTop + 25)
            // T5 M8 v9 (Play Lab: two balls flew off the left side at (-30, 834) and (-33, 846)): an upper ball left
            // of the loft's left wall is in the left lane, with no upper-layer wall between it and the edge of the
            // table. It happens when a ball leaves the loft over the left end of its slope, above the exit switch.
            // The loft never reaches left of x 72, so anything left of the lane's inner wall goes back on the floor.
            || p.x < LmpTableLayout.leftOrbitInnerX - LmpTableLayout.ballRadius - 1
        // T5 M8 v18: a ball out of speed on the ramp's flat top run rolls on into the loft.
        if p.x > LmpTableLayout.loftRightX, p.x < LmpTableLayout.rampTopEastX,
           abs(p.y - LmpTableLayout.rampCenterline[LmpTableLayout.rampCenterline.count - 1].y) < LmpTableLayout.rampHalfWidth + 4,
           let body = ball.physicsBody, hypot(body.velocity.dx, body.velocity.dy) < LmpTableLayout.rampTopNudgeSpeed * 0.5 {
            body.velocity = CGVector(dx: -LmpTableLayout.rampTopNudgeSpeed, dy: 0)
        }
        if LmpTableLayout.rampEntrySwitch.crossing(from: p0, to: p) == .backward
            || LmpTableLayout.loftExitSwitch.crossing(from: p0, to: p) == .forward
            || outside {
            ball.setUpper(false)
        }
    }

    // MARK: - Upper table (milestone 2)

    /// Over the top of the arch. A plunged ball's first trip doesn't count; a loop within a few seconds of the last
    /// one is a combo.
    private func madeLoop(_ ball: LmpBall, rightToLeft: Bool) {
        if ball.launched {
            // M3 round 2: a full plunge drops through the hatch into the loft.
            if rightToLeft, ball.launchPower >= LmpTableLayout.fullPlungePower {     // T5 M8 v22: by the pull
                ball.launched = false
                startRide(ball, to: LmpTableLayout.loftHatch, seconds: LmpTableLayout.loftHatchSeconds,
                          exit: LmpTableLayout.loftHatchExitVelocity)
                game.add(LmpTableLayout.fullPlungePoints)
                labObjective("loft")
                showBanner("FULL PLUNGE · THE LOFT")
                requestEvent(.loft)
                sfx(.loftPlunge)
                makeLucky()
            }
            return
        }
        if gameTime - lastLoopAt <= LmpTableLayout.loopComboWindow {
            loopCombo += 1
            labObjective("loopCombo")
            game.add(LmpTableLayout.loopPoints + LmpTableLayout.loopComboPoints * loopCombo)
            showBanner("LOOP COMBO × \(loopCombo + 1)")
            makeLucky()
        } else {
            loopCombo = 0
            game.add(LmpTableLayout.loopPoints)
            showBanner(rightToLeft ? "LEFT LOOP" : "RIGHT LOOP")
        }
        lastLoopAt = gameTime
        ballLoops += 1
        festivalShot()
        shotEvent(rightToLeft ? "rightLoop" : "leftLoop")   // named for the lane the ball went up
        requestEvent(.loop)
        sfx(.orbit)
        hitHaptic.impactOccurred(intensity: 0.5)
    }

    /// Drops the book targets hit this frame; once all four are down the fireplace is open. After a ball has been
    /// in the fireplace, the bank comes back up as soon as no ball is inside the alcove.
    private func updateBank(_ now: TimeInterval) {
        if !pendingDrops.isEmpty {
            pendingDrops.forEach { $0.drop() }
            pendingDrops.removeAll()
            if bookTargets.allSatisfy({ $0.isDown }) {
                game.add(LmpTableLayout.bankCompletePoints)
                labObjective("fireplaceOpen")
                showBanner(ladderDropped ? "LIBRARY LADDER · FIREPLACE OPEN" : "FIREPLACE OPEN")
                ladderDropped = false
                sfx(.fireplaceOpen)
                fireplaceFindLit = true                // the book behind the bank: the fireplace finds it
                requestEvent(.bookshelf)
            }
        }
        // M8 round 3: the library ladder brings the last book down.
        let up = bookTargets.filter { !$0.isDown }
        if has(.ladder), up.count == 1, bookTargets.count > 1 {
            if ladderDropAt == nil { ladderDropAt = now + LmpTableLayout.ladderDelay }
            if let due = ladderDropAt, now >= due, let last = up.first {
                ladderDropAt = nil
                if last.registerHit() {
                    ladderDropped = true
                    pendingDrops.append(last)
                }
            }
        } else {
            ladderDropAt = nil
        }
        if let due = bankResetAt, now >= due, !balls.contains(where: { isInAlcove($0.position) }) {
            bankResetAt = nil
            bookTargets.forEach { $0.raise() }
        }
    }

    /// T5 M8 v11: inside the alcove above the bank's line (only reachable through a dropped book or the open bank).
    private func isDeepInAlcove(_ p: CGPoint) -> Bool {
        let r = LmpTableLayout.ballRadius
        guard p.x > LmpTableLayout.alcoveLeftX + r, p.x < LmpTableLayout.alcoveRightX - r,
              p.y > LmpTableLayout.alcoveCatchBottomY else { return false }
        // T5 M9 v43 (Aaron: balls bouncing off the teacups dropped into the fireplace): under the gabled roof, not just
        // under its peak. The old test was the box up to the peak (y 872), which took in the two triangles OUTSIDE the
        // roof's slopes, so a ball rolling down the outside of the roof was caught by the fireplace.
        let cx = (LmpTableLayout.alcoveLeftX + LmpTableLayout.alcoveRightX) / 2
        let half = (LmpTableLayout.alcoveRightX - LmpTableLayout.alcoveLeftX) / 2
        let roofY = LmpTableLayout.alcoveTopY + LmpTableLayout.alcoveRoofPeak * (1 - abs(p.x - cx) / half)
        let slope = LmpTableLayout.alcoveRoofPeak / half
        return p.y < roofY - r * (1 + slope * slope).squareRoot()      // the ball's edge under the roof line
    }

    /// T5 M9 v29: the cat flap is a real kickback: it fires a ball draining down the right outlane straight back up the
    /// lane (was a scripted ride into the right inlane, T5 M8 v11).
    private func catFlapSave(_ ball: LmpBall) {
        guard ball.ride == nil, let body = ball.physicsBody else { return }
        catFlapLit = false
        ball.inRightOutlane = false
        ball.position.x = LmpTableLayout.catFlapKickX
        body.angularVelocity = 0
        body.velocity = CGVector(dx: 0, dy: LmpTableLayout.catFlapKickSpeed)
        showBanner("CAT FLAP · SAVED")
        sfx(.catFlap)
    }

    private func isInAlcove(_ p: CGPoint) -> Bool {
        let r = LmpTableLayout.ballRadius
        return p.x > LmpTableLayout.alcoveLeftX - r && p.x < LmpTableLayout.alcoveRightX + r
            && p.y > LmpTableLayout.alcoveBottomY - r * 2 && p.y < LmpTableLayout.alcoveTopY
    }

    /// Catches a ball that rolls into an empty hole, holds it, then kicks it out (Table 04's pattern). The mail slot
    /// only takes a soft shot.
    private func updateScoops(_ now: TimeInterval) {
        for ball in balls {
            guard let body = ball.physicsBody, ball.ride == nil else { continue }
            if let scoop = ball.heldIn {
                ball.position = scoop.position
                body.velocity = .zero
                body.angularVelocity = 0
                if now >= ball.releaseAt {
                    ball.heldIn = nil
                    ball.scoopIgnoreUntil = now + LmpTableLayout.scoopRecapture
                    if scoop === kettle, dumbwaiterLit {
                        dumbwaiterLit = false
                        startRide(ball, to: LmpTableLayout.dumbwaiterExit, seconds: LmpTableLayout.dumbwaiterSeconds,
                                  exit: LmpTableLayout.dumbwaiterExitVelocity)
                        game.add(LmpTableLayout.dumbwaiterPoints)
                        labObjective("loft")
                        showBanner("DUMBWAITER")
                        requestEvent(.loft)
                        sfx(.dumbwaiter)
                        continue
                    }
                    if scoop === kettle { dumbwaiterLit = true }
                    body.affectedByGravity = true
                    body.velocity = scoop === windowSeat && ball.windowSeatCatches > 1
                        ? LmpTableLayout.windowSeatDownEject : scoop.ejectVelocity
                    sfx(.scoopOut)
                    if scoop === fireplace { bankResetAt = now + LmpTableLayout.bankResetDelay }
                }
                continue
            }
            guard now >= ball.scoopIgnoreUntil else { continue }
            let onLoft = ball.isUpper
            let v = body.velocity
            let from = CGPoint(x: ball.position.x - v.dx * lastStep, y: ball.position.y - v.dy * lastStep)
            guard let scoop = scoops.first(where: { candidate in
                (candidate === windowSeat) == onLoft
                    && (candidate.catches(from: from, to: ball.position)
                        || (candidate === fireplace && !onLoft && isDeepInAlcove(ball.position)))
                    && !balls.contains(where: { $0.heldIn === candidate })
            }) else { continue }
            if scoop === mailSlot, hypot(v.dx, v.dy) > LmpTableLayout.mailMaxSpeed { continue }
            ball.heldIn = scoop
            ball.releaseAt = now + LmpTableLayout.scoopHold * (scoop === kettle && has(.teapot) ? 0.5 : 1)
            body.affectedByGravity = false
            body.velocity = .zero
            // T5 M8 v7: one window seat per loft visit; a second one sends the ball back downstairs.
            if scoop === windowSeat {
                ball.windowSeatCatches += 1
                if ball.windowSeatCatches > 1 {
                    game.add(LmpTableLayout.windowSeatRepeatPoints)
                    shotEvent("windowSeatRepeat")
                    scoop.flash()
                    sfx(.scoopIn)
                    showBanner("WINDOW SEAT · BACK DOWNSTAIRS")
                    continue
                }
            }
            game.add(scoop.points)
            festivalShot()
            if scoop === kettle, cat.perch == .kettle, !isLabRunning {
                game.add(scoop.points)                 // her perch: the kettle scores double
            }
            shotEvent(scoop === fireplace ? "fireplace" : scoop === kettle ? "kettle"
                      : scoop === windowSeat ? "windowSeat" : "mail")
            if scoop !== kettle {
                labObjective(scoop === fireplace ? "fireplace" : scoop === windowSeat ? "windowSeat" : "mail")
            }
            Effects.burst(in: self, at: scoop.position, color: Self.wallColor, count: 20, speed: 180, lifetime: 0.5)
            sfx(scoop === fireplace ? .fireplace : .scoopIn)
            if scoop === fireplace { flareFire() }                // T5 M9 v34
            showBanner(scoop === fireplace ? "FIREPLACE" : scoop === kettle ? "KETTLE"
                       : scoop === windowSeat ? "WINDOW SEAT" : "MAIL POSTED")
            scoop.flash()
            hitHaptic.impactOccurred(intensity: 0.8)
            // T5 M8 v16: one fireplace find per completed bank, one window-seat find per ball (every one at the festival).
            if scoop === fireplace, fireplaceFindLit || festivalActive {
                fireplaceFindLit = false
                awardFind(from: .shelf)
            }
            let windowSeatFinds = scoop === windowSeat && (!ball.windowSeatFound || festivalActive)
            if windowSeatFinds {
                ball.windowSeatFound = true
                awardFind(from: .loft)
            }
            // M8 round 5: the lit festival starts in the fireplace (after an Evening Rush, if one is going).
            if scoop === fireplace, festivalLit, !rushActive, !isLabRunning { startFestival() }
            if scoop === kettle { requestEvent(.kettle) } else if scoop === mailSlot { requestEvent(.mail) }
            if windowSeatFinds, cat.perch == .windowSeat {
                awardFind(from: .loft)                 // her perch: an extra book
                showBanner("THE CAT FOUND ONE TOO")
            } else if scoop === kettle, cat.perch == .kettle {
                showBanner("KETTLE × 2 · THE CAT'S BASKET")
            }
        }
    }

    /// Scores each spin with a soft tick (at most 20 ticks a second) and shows the total when it stops.
    private func updateSpinner(_ dt: CGFloat, now: TimeInterval) {
        guard let spinner, spinner.isSpinning else { return }
        let spins = spinner.update(dt: dt)
        if spins > 0 {
            game.add(LmpTableLayout.spinnerPoints * spins)
            if now - lastSpinTickAt >= 0.05 {
                lastSpinTickAt = now
                sound.play(.spinner, volume: Float(settings.soundVolume) * 0.6)
            }
        }
        if !spinner.isSpinning, spinner.spinsThisRun > 0 {
            showBanner("TEAPOT × \(spinner.spinsThisRun)")
        }
    }

    // MARK: - Contacts

    /// Only velocities, score and feedback change here; anything structural waits for update().
    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        if a.categoryBitMask == LmpPhysicsCategory.ball {
            ballBody = a; other = b
        } else if b.categoryBitMask == LmpPhysicsCategory.ball {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ballNode = ballBody.node as? LmpBall, let node = other.node else { return }

        switch other.categoryBitMask {
        case LmpPhysicsCategory.slingshot:
            // The kicking face is a child of the slingshot node.
            if let sling = node.parent as? LmpSlingshot, sling.hit(ball: ballBody, at: gameTime) {
                game.add(LmpTableLayout.slingPoints)
                shotEvent("sling")
                hitHaptic.impactOccurred(intensity: 0.6)
                Effects.burst(in: self, at: ballNode.position, color: Self.wallColor, count: 8,
                              speed: 160, lifetime: 0.25, size: 0.22)
                sfx(.sling)
            }
        case LmpPhysicsCategory.toy:
            if node === cat {
                #if DEBUG
                shotLab?.event("catHit", at: shotLabTime)             // round 16c: the Shot Lab only
                #endif
                switch cat.ballHit(now: gameTime) {
                case .woke:
                    game.add(LmpTableLayout.catWakePoints)
                    shotEvent("cat")
                    labObjective("cat")
                    sfx(.catWake)
                    // T5 M8 v21: sometimes she brings you a gift instead of a book (twice as often with the cat bed).
                    if !isLabRunning, let gift = LmpShop.shared.catGift(bed: has(.catBed)) {
                        labObjective("catGift")
                        ballFinds += 1
                        game.findToast = gift
                        findToastClearAt = gameTime + LmpTableLayout.findToastSeconds
                        showBanner(gift.isNew ? "MRRP! · A GIFT FROM THE CAT" : "MRRP! · ANOTHER GIFT")
                        if gift.isNew { sfx(.catGift) }
                    } else {
                        showBanner("MRRP?!")
                        awardFind(from: .cat)
                    }
                case .petted:
                    game.add(LmpTableLayout.catPetPoints)
                    shotEvent("cat")
                    showBanner("PURR")
                    sfx(.catPet)
                case .none:
                    break
                }
            }
        case LmpPhysicsCategory.target:
            if let t = node as? LmpDropTarget, t.registerHit() {
                pendingDrops.append(t)
                game.add(LmpTableLayout.bookTargetPoints)
                shotEvent("bookTarget")
                hitHaptic.impactOccurred(intensity: 0.6)
                sfx(.screenPanel)
            }
        case LmpPhysicsCategory.bumper:
            if let bumper = node as? LmpBumper {
                if bumper.hit(ball: ballBody, ballPosition: ballNode.position, at: gameTime) {
                    game.add(LmpTableLayout.bumperPoints)
                    shotEvent("bumper")
                    hitHaptic.impactOccurred(intensity: 0.7)
                    sfx(.teacup)
                }
            } else if node === centerPost {
                kickOffCenterPost(ballNode, body: ballBody)      // T5 M8 v24: steep drops only
                if gameTime - centerPostHitAt > 0.15 {
                    centerPostHitAt = gameTime
                    game.add(LmpTableLayout.centerPostPoints)
                    shotEvent("post")
                    hitHaptic.impactOccurred(intensity: 0.5)
                    sfx(.post)
                    centerPost?.run(.sequence([.scale(to: 1.25, duration: 0.04), .scale(to: 1, duration: 0.12)]))
                }
            }
        default:
            break
        }
    }
}

// MARK: - Shot Lab (milestone 5, debug builds)

extension LmpTableScene {
    /// A shot event for the Shot Lab; does nothing in normal play.
    fileprivate func shotEvent(_ name: String) {
        // Improve mode's shot meter: counted in a real game with Improve on (the drain replay shows exactly then).
        if drainReplay?.isHidden == false { shotCounts[name, default: 0] += 1 }
        #if DEBUG
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)
        rulesLab?.log("event:" + name)
        #endif
    }

    /// One of the table's objectives (playLabObjectives) happened; for the Play Lab's record, nothing in play.
    fileprivate func labObjective(_ name: String) {
        #if DEBUG
        playLab?.objective(name, now: gameTime)
        #endif
    }

    #if DEBUG
    /// Starts the robot: it takes over the flippers and sweeps flip timings from a cradled ball on the left, right,
    /// upper and loft flippers, at 120 Hz and 60 Hz physics steps (768 trials, ~40 min in the Simulator). Results go to
    /// ShotLab/ on the Mac. Menu or a new game stops it.
    /// `booksDown` (Play Lab round 4b): every trial starts with the bookshelf bank down, so the sweep measures the
    /// fireplace (a hole behind the alcove the bank normally covers); the results file says "(books down)".
    func debugStartShotLab(booksDown: Bool = false, catPerch: LmpPerch = .shelf) {
        stopPlayLab(saving: true)                  // the Play Lab and the Shot Lab never run together
        isAttractMode = false
        shotLabTime = 0
        shotLabBooksDown = booksDown
        shotLabCatPerch = catPerch
        shotLab = ShotLab(host: self)
        refreshCamera()
    }

    /// The robot's frame: only what the physics and shot detection need (no serving, drains or banners).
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
        loftFlipper.step(dt: dt)
        slingshots.forEach { $0.settle() }
        governInlanes()                          // the inlane speed limit (2026-11-02)
        updateGates()
        updateBank(now)
        updateScoops(now)
        updateRides(now)
        updateCat(dt, now: now)
        updateSpinner(dt, now: now)
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabBooksDown = false
            shotLabCatPerch = .shelf
            shotLabResetTable()
            game.banner = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()
        }
    }
    #endif
}

#if DEBUG
extension LmpTableScene: ShotLabHost {
    var shotLabTableName: String {
        guard shotLab != nil else { return "The Lamplight" }
        if shotLabCatPerch != .shelf { return "The Lamplight (cat \(shotLabCatPerch.spot))" }
        return shotLabBooksDown ? "The Lamplight (books down)" : "The Lamplight"
    }

    /// The shots a player aims for end a trial; bumpers, slings, the post, the spinner and the cat's swats are
    /// noted only.
    var shotLabMajorEvents: Set<String> {
        let base: Set<String> = ["leftLoop", "rightLoop", "ramp", "kettle", "mail", "fireplace", "bookTarget", "windowSeat", "cat"]
        return shotLabCatPerch == .shelf ? base : base.union(["catHit"])   // round 16c: a blocked shot reads "catHit"
    }

    /// Cradles as on Tables 02–04: 40 pt out and 14 above the raised main flippers; on the shorter upper (64) and
    /// loft (56) flippers, half their length out and 17 above. (M6 v6: no upper flipper.) The
    /// loft flipper right-handed (points left).
    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = LmpTableLayout.flipperTravel - LmpTableLayout.flipperRestAngle      // 30° above horizontal
        func cradle(_ pivot: CGPoint, along: CGFloat, above: CGFloat, pointsLeft: Bool) -> CGPoint {
            let s: CGFloat = pointsLeft ? -1 : 1                 // the raised flipper's direction, mirrored
            let d = CGVector(dx: s * cos(up), dy: sin(up))       // along the flipper
            let n = CGVector(dx: -s * sin(up), dy: cos(up))      // up off its top face
            return CGPoint(x: pivot.x + along * d.dx + above * n.dx, y: pivot.y + along * d.dy + above * n.dy)
        }
        let l = LmpTableLayout.leftFlipperPivot, r = LmpTableLayout.rightFlipperPivot
        let lf = LmpTableLayout.loftFlipperPivot
        // T5 M6 v6: no upper flipper any more.
        // Round 15: the inlane and drop starts for the lower pair (the left inlane is fed by the deflector, the right
        // one by the right wire; both run 54–88 / 480–514 like the other tables).
        let ix = LmpTableLayout.laneGuideX + 17, iy = LmpTableLayout.laneGuideTop + 10
        return [ShotLab.FlipperSpec(name: "left", pivot: l, cradle: cradle(l, along: 40, above: 14, pointsLeft: false),
                                    starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "right", pivot: r, cradle: cradle(r, along: 40, above: 14, pointsLeft: true),
                                    starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: LmpTableLayout.mirrorSum - ix, inlaneTopY: iy)),
                ShotLab.FlipperSpec(name: "loft", pivot: lf,
                                    cradle: cradle(lf, along: LmpTableLayout.loftFlipperLength / 2, above: 17,
                                                   pointsLeft: true))]
    }

    /// Each flipper on its own (in play the loft one shares the right button).
    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        switch index {
        case 0: leftFlipper.isPressed = pressed
        case 1: rightFlipper.isPressed = pressed
        default: loftFlipper.isPressed = pressed
        }
    }

    /// The loft flipper's cradle is up on the loft: that ball starts on the upper layer.
    func shotLabPlaceBall(at point: CGPoint) {
        let ball = LmpBall(at: point)
        addChild(ball)
        balls.append(ball)
        if point.y > LmpTableLayout.loftBottomY, point.x < LmpTableLayout.loftRightX { ball.setUpper(true) }
    }

    /// Round 15: a moving start (the inlane and drop starts; floor balls only).
    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    func shotLabResetTable() {
        removeAllBalls()
        nextBallAt = nil
        bookTargets.forEach { $0.raise() }
        if shotLabBooksDown, shotLab != nil { bookTargets.forEach { $0.drop() } }   // the fireplace sweep: the alcove is open
        pendingDrops.removeAll()
        bankResetAt = nil
        cat.reset()
        if shotLab != nil, shotLabCatPerch != .shelf { cat.move(to: shotLabCatPerch, animated: false) }   // round 16c
    }

    /// T5 M5 v3: where every flip's ball first crosses these heights going up (x, heading, speed), to map the
    /// misses: the slings' tops, the mail slot, the orbit / ramp / kettle mouths, and the top of the bumpers.
    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "y450", y: 450), ShotLab.Probe(name: "y625", y: 625),
         ShotLab.Probe(name: "y800", y: 800), ShotLab.Probe(name: "y1000", y: 1000)]
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }
}
#endif

extension LmpTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}

// MARK: - Play Lab and watchdog (debug builds)

#if DEBUG
extension LmpTableScene: PlayLabHost {
    var playLabTableName: String { shotLabTableName }
    var playLabBallRadius: CGFloat { LmpTableLayout.ballRadius }

    /// The table's goals as the How to Play will describe them (reported with labObjective as they happen).
    var playLabObjectives: [PlayObjective] {
        [PlayObjective(name: "request", text: "Finish a regular's request (the shots on their card, in order)"),
         PlayObjective(name: "rush", text: "Finish 3 requests in an evening to start the Evening Rush (2 balls, requests ×2)"),
         PlayObjective(name: "fireplaceOpen", text: "Knock down the four fire-screen panels to open the fireplace"),
         PlayObjective(name: "fireplace", text: "Shoot the open fireplace"),
         PlayObjective(name: "find", text: "Find a book (the fireplace after the bank, the window seat once a ball, or waking the cat)"),
         PlayObjective(name: "loft", text: "Reach the loft (the ramp, the dumbwaiter or a full plunge)"),
         PlayObjective(name: "windowSeat", text: "Shoot the window seat from the loft flipper"),
         PlayObjective(name: "loopCombo", text: "Make two loops within 5 s"),
         PlayObjective(name: "luckyEvening", text: "A loop combo or a full plunge: better odds on rare books"),
         PlayObjective(name: "mail", text: "Post a letter in the mail slot"),
         PlayObjective(name: "cat", text: "Wake the napping cat"),
         PlayObjective(name: "catGift", text: "Wake the cat and get a gift (twice as likely with the cat bed)"),
         PlayObjective(name: "bonus3x", text: "Reach a 3X bonus multiplier (each regular helped on a ball adds 1X)"),
         PlayObjective(name: "festival", text: "Help 9 regulars in a season (or reach its last evening), then shoot the fireplace: Festival Night, 3 balls, every shot lit")]
    }

    /// The robot's flippers: the Shot Lab's cradles, and the flip delay (from dropping a cradled flipper) at the middle
    /// of each shot's window in the Shot Lab runs at 120 Hz.
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = LmpTableLayout.flipperRestAngle
        // shots60 (Play Lab round 4b): the 60 Hz pass's windows from the Shot Lab run of 2026-10-17T02-41 — they differ
        // from the 120 Hz ones, and some shots have none at 60 Hz from a cradle (the ramp from the left, the left loop
        // from the right); those are left out so the robot doesn't aim at them on that pass and the report says so.
        // "fireplace": the books-down sweep of 2026-10-18T11-23 — a narrow pair of windows (0.301–0.314 / 0.376–0.381 at
        // 120 Hz, 0.319–0.330 at 60 Hz) from both flippers; the robot uses the first.
        return [PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: LmpTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: false, cradle: specs[0].cradle, rightButton: false, upper: false,
                                 // T5 M8 v13: centres from the Shot Lab sweep after the flip assist (2026-10-18T19-35)
                                 // 2026-10-26: mail 0.486 → 0.467 (120 Hz) and 0.445 → 0.450 (60 Hz), the mail hits in the
                                 // 10-26 Shot Labs (2026-10-26T15-20 and the books-down 16-23); 0.486 was 19 ms late, the
                                 // robot's "1/18 mail aims" at 120 Hz.
                                 shots: PlayLabWindows.shots(table: "The Lamplight", flipper: "left", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "The Lamplight", flipper: "left", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "The Lamplight", flipper: "left", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "The Lamplight", flipper: "left", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "The Lamplight", flipper: "left", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "The Lamplight", flipper: "left", sixty: true)),
                PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: LmpTableLayout.flipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: specs[1].cradle, rightButton: true, upper: false,
                                 shots: PlayLabWindows.shots(table: "The Lamplight", flipper: "right", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "The Lamplight", flipper: "right", sixty: true),
                                 inlane: PlayLabWindows.inlane(table: "The Lamplight", flipper: "right", sixty: false),
                                 inlane60: PlayLabWindows.inlane(table: "The Lamplight", flipper: "right", sixty: true),
                                 passDelay: PlayLabWindows.passDelay(table: "The Lamplight", flipper: "right", sixty: false),
                                 passDelay60: PlayLabWindows.passDelay(table: "The Lamplight", flipper: "right", sixty: true)),
                PlayRobotFlipper(name: "loft", pivot: specs[2].pivot, length: LmpTableLayout.loftFlipperLength, restAngle: rest,
                                 pointsLeft: true, cradle: specs[2].cradle, rightButton: true, upper: true,
                                 shots: PlayLabWindows.shots(table: "The Lamplight", flipper: "loft", sixty: false),
                                 shots60: PlayLabWindows.shots(table: "The Lamplight", flipper: "loft", sixty: true))]
    }

    /// The cozy pieces rotate: 3 of them per game, a different three each time (one rotation per piece).
    var playLabVariantCount: Int { LmpCozy.allCases.count }

    func playLabStartGame(variant: Int) -> String {
        let pieces = LmpCozy.allCases
        let cozy = (0..<3).map { pieces[(variant + $0) % pieces.count] }
        LmpShop.shared.setSandboxCozy(cozy)
        game.isRobot = true
        playLabStarting = true
        newGame()
        playLabStarting = false
        physicsWorld.speed = playLab?.physicsSpeed ?? 1
        return cozy.map(\.rawValue).joined(separator: ",")
    }

    func playLabEndGame() -> [String: Int] {
        if !game.isGameOver {
            removeAllBalls()
            nextBallAt = nil
            rushBallsToServe = 0
        }
        return ["requests": game.requestsTonight, "rushes": game.rushesTonight,
                "finds": game.findsTonight, "newBooks": game.newTonight, "loftFinds": game.loftFindsTonight]
    }

    func playLabStop() {
        LmpShop.shared.endSandbox()
        game.isRobot = false
    }

    /// Starts the Play Lab: robot players at four skills, two games each at 120 Hz and 60 Hz steps (or as the
    /// launch arguments say), with the shop sandboxed. Menu or a new game stops it (saving the games played so far).
    func debugStartPlayLab() {
        shotLab = nil
        stopPlayLab(saving: true)                  // a run already going is saved first
        LmpShop.shared.beginSandbox()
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
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero, isUpper: b.isUpper,
                               isHeld: b.heldIn != nil || b.ride != nil, onPlunger: isOnPlunger(b),
                               id: ObjectIdentifier(b).hashValue)
        }, wanted: robotWanted())
        guard let cmd = lab.frame(view) else { return }
        if let direction = cmd.nudge { applyNudge(direction) }       // round 8b: the robot nudges
        if cmd.left != robotLeft || cmd.right != robotRight {
            robotLeft = cmd.left
            robotRight = cmd.right
            updateFlippers()
        }
        if let power = cmd.plunge, isBallOnPlunger {
            plungerPull = power * LmpTableLayout.plungerMaxPull
            releasePlunger()
        }
    }

    /// 2026-11-30 (Play Lab, playing with intent, step 2 — lab only): what the table is asking for, most important
    /// first (PlayLabHost.playLabGoals). The Lamplight asks for one thing at a time: the guest's
    /// request and its next step.
    var playLabGoals: [PlayGoal]? {
        guard let step = request?.step else { return [] }
        let shots: [String]
        switch step {
        case .bookshelf: shots = ["bookTarget"]
        case .loop: shots = ["leftLoop", "rightLoop"]
        case .ramp: shots = ["ramp"]
        case .kettle: shots = ["kettle"]
        case .mail: shots = ["mail"]
        case .loft: shots = dumbwaiterLit ? ["ramp", "kettle"] : ["ramp"]
        }
        return [PlayGoal(name: "request." + String(describing: step), shots: shots)]
    }

    /// The shots the table wants, most wanted first: the request's next step, then what the lamps say (a
    /// fast-blinking arrow before a blinking one), then the shots worth taking anyway.
    private func robotWanted() -> [String] {
        var w: [String] = []
        if let step = request?.step {
            switch step {
            case .bookshelf: w += ["bookTarget"]
            case .loop: w += ["leftLoop", "rightLoop"]
            case .ramp: w += ["ramp"]
            case .kettle: w += ["kettle"]
            case .mail: w += ["mail"]
            case .loft: w += dumbwaiterLit ? ["ramp", "kettle"] : ["ramp"]
            }
        }
        let shots = ["fireplace", "leftLoop", "rightLoop", "ramp", "kettle", "mail", "windowSeat"]
        w += shots.filter { lamps.state(of: $0) == .fastBlink }
        w += shots.filter { lamps.state(of: $0) == .blink }
        playLabLit = Set(w)        // lit / asked for right now; what follows is filler
        w += ["windowSeat", "bookTarget", "ramp"]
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
        lab.endGame(score: game.score,
                    ballsPlayed: LmpTableLayout.ballsPerGame - game.ballsLeft + (over ? 0 : 1),
                    endedBy: over ? "gameOver" : "time", now: now)
        physicsWorld.speed = lab.physicsSpeed      // the next game's pass, so the 2 s wait runs at its rate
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

    /// Stops the Play Lab and puts your shop back.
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

    // MARK: Watchdog

    /// Every frame of play: a ball off the table, a ball that hasn't moved 4 pt in 5 s (not held, riding, on the
    /// plunger or cradled), or a hole that never let go. Stuck and lost balls are put back on the plunger and
    /// plunged for you, with a banner giving where it was.
    fileprivate func runWatchdog(_ now: TimeInterval) {
        let w = LmpTableLayout.worldSize
        for ball in balls {
            let id = ObjectIdentifier(ball)
            let p = ball.position
            if !p.x.isFinite || !p.y.isFinite || p.x < -30 || p.x > w.width + 30 || p.y > w.height + 30 {
                watchdogRescue("offTable", ball, now)
                continue
            }
            if ball.heldIn != nil {
                if now > ball.releaseAt + 3, !watchHeld.contains(id) {
                    watchHeld.insert(id)
                    recordIncident(PlayIncident(kind: "heldTooLong", x: Double(p.x), y: Double(p.y), upper: ball.isUpper,
                                               time: (now - eveningStart).rounded()))
                }
                watchSpots[id] = (p, now)
                continue
            }
            watchHeld.remove(id)
            if ball.ride != nil || isOnPlunger(ball) || isCradled(ball) || p.y < 0 {
                watchSpots[id] = (p, now)
                continue
            }
            if let spot = watchSpots[id], hypot(p.x - spot.0.x, p.y - spot.0.y) < 4 {
                if now - spot.1 > 5 { watchdogRescue("stuck", ball, now) }
            } else {
                watchSpots[id] = (p, now)
            }
        }
    }

    /// A ball resting on a raised flipper is being held on purpose.
    private func isCradled(_ ball: LmpBall) -> Bool {
        let specs = shotLabFlippers
        let raised = [leftFlipper.isPressed, rightFlipper.isPressed, loftFlipper.isPressed]
        for (i, spec) in specs.enumerated() where i < raised.count && raised[i] {
            if hypot(ball.position.x - spec.cradle.x, ball.position.y - spec.cradle.y) < 30 { return true }
        }
        return false
    }

    private func watchdogRescue(_ kind: String, _ ball: LmpBall, _ now: TimeInterval) {
        let p = ball.position
        let x = p.x.isFinite ? Double(p.x) : -1, y = p.y.isFinite ? Double(p.y) : -1
        recordIncident(PlayIncident(kind: kind, x: x.rounded(), y: y.rounded(), upper: ball.isUpper,
                                   time: (now - eveningStart).rounded()))
        watchSpots[ObjectIdentifier(ball)] = nil
        removeBall(ball)
        rushBallsToServe += 1
        rushLaunchAt = now + 0.5
        showBanner("WATCHDOG · \(kind == "stuck" ? "STUCK BALL" : "BALL OFF THE TABLE") AT \(Int(x)), \(Int(y))")
    }

    private func recordIncident(_ incident: PlayIncident) {
        if let lab = playLab { lab.incident(incident) } else { watchLog.append(incident) }
    }

    /// Your own evening's watchdog catches, if any (in the Simulator they land in ShotLab/ on the Mac).
    fileprivate func saveWatchLog() {
        guard playLab == nil, !watchLog.isEmpty else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        _ = LabFiles.write(watchLog, prefix: "watchdog", table: shotLabTableName, stamp: stamp)
        watchLog.removeAll()
    }
}

extension LmpTableScene: RulesLabHost {
    static let rulesScripts: [String: [RulesStep]] = {
        let cal: [(String, String)] = [
            ("book0", "bookTarget"), ("book1", "bookTarget"), ("book2", "bookTarget"), ("book3", "bookTarget"),
            ("fireplace", "fireplace"), ("kettle", "kettle"), ("mail", "mail"),
            ("ramp", "ramp"), ("leftLoop", "leftLoop"), ("rightLoop", "rightLoop"),
            ("windowSeat", "windowSeat")
        ]
        // Every script starts on a fresh sandboxed shop (rulesLabFreshTable): no cozy pieces, the cat on her shelf and not
        // roaming, no regular waiting (requests are set up with the req* acts, then made with real shots). Points are
        // plain game.add (the Lamplight has no playfield multiplier). A score check is taken at the .expect of the shot's
        // own banner/event: the RulesLab parks every ball the moment it matches, so the cannon ball has no time to pick
        // up incidental points first.
        let bank: [RulesStep] = [.shot("book0"), .shot("book1"), .shot("book2"), .shot("book3"), .expect("FIREPLACE OPEN")]
        /// The cat by the kettle, asleep (seed 2412: she sits about 4–5 s, then naps 4 s or more), hit with `seed` for the draws.
        func wakeCat(_ seed: UInt64) -> [RulesStep] {
            [.seed(2412), .act("catKettle"), .wait(5.6), .assertValue("catNapping", 1...1),
             .markScore, .seed(seed), .shot("cat")]
        }
        /// What a find turns out to be, from its rarity weights: a season's treasure first, 12% of the time.
        func finds(_ w: [Double]) -> [String: Double] {
            let names = ["common", "uncommon", "rare", "veryRare", "ultraRare"], all = w.reduce(0, +)
            return Dictionary(uniqueKeysWithValues: zip(names, w.map { 0.88 * $0 / all }) + [("treasure", 0.12)])
        }
        return [
            "calibrate": cal.flatMap { [.wait(0.5), .shot($0.0), .expect("event:" + $0.1)] },
            // LMP-PRG-01: three of four panels keep the fireplace shut; the fourth opens it (100 + bank 1,000); the
            // fireplace scoop pays 2,500 and collects the find behind the bank (one per bank: a second visit finds none).
            "fireplace": [.shot("book0"), .expect("event:bookTarget"),
                          .shot("book1"), .expect("event:bookTarget"),
                          .shot("book2"), .expect("event:bookTarget"),
                          .forbid("FIREPLACE OPEN", 1.2), .assertValue("booksDown", 3...3),
                          .assertValue("fireplaceOpen", 0...0),
                          .markScore, .shot("book3"), .expect("FIREPLACE OPEN"),
                          .assertScoreRange(1_100...1_100),          // panel 100 + bank complete 1,000
                          .assertValue("fireplaceOpen", 1...1), .assertValue("findsTonight", 0...0),
                          .markScore, .shot("fireplace"), .expect("event:fireplace"), .expect("FIREPLACE"),
                          .assertScoreRange(2_500...2_500),          // the fireplace scoop
                          .assertValue("findsTonight", 1...1),
                          .shot("fireplace"), .expect("event:fireplace"), .assertValue("findsTonight", 1...1)],
            // LMP-BON-01: loops more than 5 s apart are no combo (500 each, not lucky); within 5 s it's LOOP COMBO × 2
            // (500 + 1,000) and a lucky evening; the next one × 3 (500 + 2,000).
            "loopCombo": [.markScore, .shot("leftLoop"), .expect("event:leftLoop"),
                          .assertScoreRange(500...500),
                          .wait(5.5),                                // past the 5 s combo window
                          .markScore, .shot("rightLoop"), .expect("event:rightLoop"),
                          .assertScoreRange(500...500), .forbid("LOOP COMBO", 1.0), .assertFlag("lucky", false),
                          .markScore, .shot("leftLoop"), .expect("LOOP COMBO × 2"), .expect("LUCKY EVENING"),
                          .assertScoreRange(1_500...1_500), .assertFlag("lucky", true),
                          .markScore, .shot("rightLoop"), .expect("LOOP COMBO × 3"),
                          .assertScoreRange(2_500...2_500)],
            // LMP-MOD-06: the ramp to the loft (1,000), then the window seat from the loft: 5,000 and a loft find.
            "loft": [.markScore, .shot("ramp"), .expect("UP TO THE LOFT"), .assertScoreRange(1_000...1_000),
                     .assertValue("loftFindsTonight", 0...0),
                     .markScore, .shot("windowSeat"), .expect("event:windowSeat"), .expect("WINDOW SEAT"),
                     .assertScoreRange(5_000...5_000),
                     .assertValue("loftFindsTonight", 1...1), .assertValue("findsTonight", 1...1)],
            // LMP-MOD-01…04, LMP-BON-02: each kind of request made by its own shots, in order; each pays 5,000 (×2 in the
            // Rush) and a tip and raises the bonus multiplier 1X, capped at 5X; the drain pays the bonus × the multiplier
            // and puts it back to 1X.
            "requests": [.assertMultiplier(1), .assertValue("tips", 0...0),
                         // Favor: the mail slot.
                         .act("reqFavor"), .markScore, .shot("mail"), .expect("THANK YOU!"),
                         .assertScoreRange(7_000...7_000),           // mail 2,000 + request 5,000
                         .assertMultiplier(2), .assertValue("requestsTonight", 1...1), .assertValue("tips", 1...1),
                         // Chat: up to the loft.
                         .act("reqChat"), .markScore, .shot("ramp"), .expect("THANK YOU!"),
                         .assertScoreRange(6_000...6_000),           // ramp 1,000 + request 5,000
                         .assertMultiplier(3), .assertValue("tips", 2...2), .forbid("EVENING RUSH", 1.0),
                         // Tea: the kettle first is out of order and doesn't count; the ramp then the kettle does.
                         .act("reqTea"), .shot("kettle"), .expect("event:kettle"), .forbid("THANK YOU", 1.2),
                         .assertValue("requestStep", 0...0), .assertMultiplier(3),
                         .shot("ramp"), .expect("UP TO THE LOFT"), .assertValue("requestStep", 1...1),
                         .forbid("THANK YOU", 0.5),
                         .wait(4.0), .assertValue("spinnerSpinning", 0...0),   // the first kettle's spinner has stopped
                         .markScore, .shot("kettle"), .expect("THANK YOU!"),
                         // kettle 1,500 + request 5,000, plus the kettle lane's own spinner (20 a spin): the 1,400 pt/s
                         // cannon ball spins it ~17 turns/s, ~11 spins before the kettle catches it (≤ 300 allowed)
                         .assertScoreRange(6_500...6_800),
                         .assertMultiplier(4),
                         // Book: the fire screen, then a loop (in the Rush the 3rd request started: ×2).
                         .act("reqBook"), .shot("leftLoop"), .expect("event:leftLoop"),
                         .assertValue("requestStep", 0...0),          // a loop first is out of order
                         .act("reqBook")] + bank + [
                         .assertValue("requestStep", 1...1),
                         .wait(5.5),                                 // no loop combo on the request's loop
                         .markScore, .shot("leftLoop"), .expect("THANK YOU!"),
                         .assertScoreRange(10_500...10_500),         // loop 500 + request 5,000 × 2 (Rush)
                         .assertMultiplier(5), .assertValue("tips", 4...4),
                         // The cap: a 5th request leaves it at 5X.
                         .act("reqFavor"), .markScore, .shot("mail"), .expect("THANK YOU!"),
                         .assertScoreRange(12_000...12_000),         // mail 2,000 + request 5,000 × 2 (Rush)
                         .assertMultiplier(5), .assertValue("requestsTonight", 5...5),
                         // The drain: bonus (5 regulars × 3,000 + 2 loops × 500) × 5X, then back to 1X.
                         .assertValue("ballRegulars", 5...5), .assertValue("ballLoops", 2...2),
                         .assertValue("ballFinds", 0...0),
                         .act("noRequests"), .wait(1.0), .assertValue("rushSaveLeft", 0...0),
                         .markScore, .drain, .expect("BONUS 16,000 × 5 = 80,000"),
                         .assertScoreRange(80_000...80_000),
                         .assertMultiplier(1), .assertValue("ballsLeft", 2...2)],
            // LMP-MB-01 (and the Rush's ball save, LMP-SAV-01): two requests are no Rush; the third starts it — a 2nd
            // ball, rushesTonight 1, requests ×2; a drain inside its 10 s save comes back without costing a ball; once
            // the save has run out (real time) a drain back to one ball ends the Rush and costs the ball.
            "rushAndFestival": [
                         .act("reqFavor"), .shot("mail"), .expect("THANK YOU!"),
                         .act("reqFavor"), .shot("mail"), .expect("THANK YOU!"), .forbid("EVENING RUSH", 1.5),
                         .assertValue("rushesTonight", 0...0), .assertBalls(1...1),
                         .act("reqFavor"), .shot("mail"), .expect("THANK YOU!"), .expect("THE EVENING RUSH"),
                         .assertValue("rushesTonight", 1...1), .assertValue("rushActive", 1...1),
                         .assertBalls(2...2), .assertFlag("multiball", true),
                         .wait(0.5), .assertValue("rushSaveLeft", 8...10),
                         .drain, .expect("SAVED · BALL BACK IN"), .assertValue("ballsLeft", 3...3),
                         .assertBalls(2...2), .assertValue("rushActive", 1...1),
                         .act("reqFavor"), .markScore, .shot("mail"), .expect("THANK YOU!"),
                         .assertScoreRange(12_000...12_000),         // mail 2,000 + request 5,000 × 2
                         .act("noRequests"),
                         .forbid("THE RUSH IS OVER", 8.0), .assertValue("rushSaveLeft", 0...0),
                         .drain, .expect("THE RUSH IS OVER"), .assertValue("rushActive", 0...0),
                         .assertValue("ballsLeft", 2...2),
                         // LMP-WIZ-01: the season's 9th regular lights Festival Night; it waits for the fireplace.
                         .wait(3.0), .act("seasonGoalLess1"), .assertValue("seasonRequests", 8...8),
                         .assertValue("festivalLit", 0...0),
                         .act("reqFavor"), .shot("mail"), .expect("FESTIVAL NIGHT IS LIT"),
                         .assertValue("festivalLit", 1...1), .assertValue("festivalTonight", 0...0),
                         .act("noRequests")] + bank + [
                         .forbid("WHOLE VILLAGE", 1.0),
                         .shot("fireplace"), .expect("THE WHOLE VILLAGE IS HERE"),
                         .assertValue("festivalTonight", 1...1), .assertValue("festivalActive", 1...1),
                         .assertValue("festivalLit", 0...0), .assertBalls(3...3),
                         .shot("ramp"), .expect("UP TO THE LOFT"),     // parks the festival balls
                         .markScore, .shot("ramp"), .expect("UP TO THE LOFT"),
                         .assertScoreRange(26_000...26_000)],        // ramp 1,000 + festival shot 25,000
            // LMP-SAV-02: with the armchair the 2X survives the drain (bonus 3,000 × 2 paid) and builds on the next ball.
            "armchair": [.act("equipArmchair"), .act("reqFavor"), .shot("mail"), .expect("THANK YOU!"),
                         .assertMultiplier(2), .act("noRequests"),
                         .markScore, .drain, .expect("ARMCHAIR KEEPS 2X"),
                         .assertScoreRange(6_000...6_000),           // bonus: 1 regular 3,000 × 2
                         .assertMultiplier(2), .assertValue("ballsLeft", 2...2),
                         .wait(3.0), .assertMultiplier(2),
                         .act("reqFavor"), .shot("mail"), .expect("THANK YOU!"), .assertMultiplier(3)],
            // LMP-SKL-01 (+ Chat by the full plunge, LMP-MOD-04): a weak plunge is no skill shot; a full plunge drops
            // into the loft (2,500), lights the Lucky Evening and it lasts the evening (across the drain).
            // LMP-MOD-05: the cat's perch perks (kettle ×2, window seat's extra find) and waking her from a nap: 500
            // and a gift or a book (ballFinds).
            "plungeAndCat": [.plunge(0.6), .forbid("FULL PLUNGE", 2.0), .assertFlag("lucky", false),
                             .drain, .wait(3.0), .assertValue("ballsLeft", 2...2),
                             .act("reqChat"), .markScore, .plunge(1.0), .expect("FULL PLUNGE · THE LOFT"),
                             .expect("LUCKY EVENING"), .expect("THANK YOU!"),
                             .assertScoreRange(7_500...7_500),       // full plunge 2,500 + request 5,000
                             .assertFlag("lucky", true), .act("noRequests"),
                             .drain, .wait(3.0), .assertValue("ballsLeft", 1...1), .assertFlag("lucky", true),
                             // the cat's perks
                             .act("catKettle"), .wait(1.0),
                             .markScore, .shot("kettle"), .expect("KETTLE × 2 · THE CAT'S BASKET"),
                             .assertScoreRange(3_000...3_300),       // kettle 1,500 × 2 (+ its lane's spinner, ≤ 300)
                             .act("catWindowSeat"), .wait(4.0), .assertValue("spinnerSpinning", 0...0),
                             .markScore, .shot("windowSeat"), .expect("THE CAT FOUND ONE TOO"),
                             .assertScoreRange(5_000...5_000), .assertValue("loftFindsTonight", 2...2),
                             // waking her from a nap (the cat bed: she naps 6–12 s after sitting 4–8 s)
                             .act("equipCatBed"), .act("catKettle"), .wait(8.6), .assertValue("catNapping", 1...1),
                             .assertValue("ballFinds", 2...2),
                             .markScore, .shot("cat"), .expect("MRRP"),
                             .assertScoreRange(500...500), .assertValue("ballFinds", 3...3),
                             .assertValue("catNapping", 0...0)],
            // LMP-MOD-05, gift or book: she's woken four times. Seed 2412 draws under 0.3 (a gift anyway), 290 between 0.3
            // and 0.6 (a gift only with the cat bed), 28 over 0.6 (a book even with it).
            "catGift": wakeCat(290) + [.expect("MRRP?!"), .forbid("GIFT", 0.5), .assertScoreRange(500...500),
                                       .assertValue("giftsOwned", 0...0), .assertValue("booksOwned", 1...1)]
                       + wakeCat(2412) + [.expect("MRRP! · A GIFT FROM THE CAT"), .assertScoreRange(500...500),
                                          .assertValue("giftsOwned", 1...1), .assertValue("booksOwned", 1...1)]
                       + [.act("equipCatBed")]
                       + wakeCat(28) + [.expect("MRRP?!"), .forbid("GIFT", 0.5), .assertScoreRange(500...500),
                                        .assertValue("giftsOwned", 1...1), .assertValue("booksOwned", 2...2)]
                       + wakeCat(290) + [.expect("MRRP! · A GIFT FROM THE CAT"), .assertScoreRange(500...500),
                                         .assertValue("giftsOwned", 2...2), .assertValue("booksOwned", 2...2),
                                         .assertValue("ballFinds", 4...4)],
            // The draws. LMP-MOD-05: the cat's 30% and 60%. LMP-SKL-01, LMP-MOD-06: 12% of finds are the season's
            // treasure, the rest 60/25/10/4/1 by rarity (the loft 40/30/18/9/3), rare and better × 1.5 on a lucky evening.
            // LMP-MOD-01…04: the four kinds of request come in equally often.
            "chance": [.assertRate("catGift", seed: 2, trials: 20_000, chances: ["gift": 0.3, "book": 0.7]),
                       .assertRate("catGiftBed", seed: 2, trials: 20_000, chances: ["gift": 0.6, "book": 0.4]),
                       .assertRate("find", seed: 2, trials: 20_000, chances: finds([60, 25, 10, 4, 1])),
                       .assertRate("findLucky", seed: 2, trials: 20_000, chances: finds([60, 25, 15, 6, 1.5])),
                       .assertRate("findLoft", seed: 2, trials: 20_000, chances: finds([40, 30, 18, 9, 3])),
                       .assertRate("findLoftLucky", seed: 2, trials: 20_000, chances: finds([40, 30, 27, 13.5, 4.5])),
                       .assertRate("requestKind", seed: 2, trials: 10_000,
                                   chances: ["book": 0.25, "tea": 0.25, "favor": 0.25, "chat": 0.25])],
            // LMP-SAV-01: the clock's 8 s save — a drain inside it comes back (ballsLeft kept), once per ball; a drain
            // after it has run out (real time) costs the ball.
            // Without the clock (and outside the Rush/Festival) there is no ball save at all: an early drain costs the ball.
            "noSave": [.plunge(0.6), .wait(1.0), .assertFlag("ballSave", false),
                       .drain, .forbid("BALL SAVED", 1.5), .assertValue("ballsLeft", 2...2)],
            "saves": [.act("equipClock"),
                      .plunge(0.6), .wait(1.0), .assertFlag("ballSave", true),
                      .drain, .expect("GRANDFATHER CLOCK · BALL SAVED"), .assertValue("ballsLeft", 3...3),
                      .assertBalls(1...1), .wait(1.5),
                      .drain, .forbid("BALL SAVED", 1.5), .assertValue("ballsLeft", 2...2),
                      .wait(1.5), .plunge(0.6), .wait(6.6), .assertFlag("ballSave", true),
                      .wait(1.6), .assertFlag("ballSave", false),
                      .drain, .forbid("BALL SAVED", 1.5), .assertValue("ballsLeft", 1...1)],
            // LMP-NEG-01: three nudges tilt and the flippers drop; the tilted drain isn't saved (inside the clock's
            // save) and pays no end-of-ball bonus (a loop's 500 is waiting); the next ball has its flippers back.
            "tilt": [.act("equipClock"),
                     .plunge(0.6), .wait(1.0), .assertFlag("ballSave", true),
                     .shot("leftLoop"), .expect("event:leftLoop"), .assertValue("ballLoops", 1...1),
                     .assertValue("flippersUp", 2...2),
                     .nudge(.left), .nudge(.right), .nudge(.up),
                     .expect("TILT"), .assertFlag("tilted", true), .assertValue("flippersUp", 0...0),
                     .markScore, .drain, .forbid("BALL SAVED", 1.5), .forbid("BONUS", 0.5),
                     .assertScoreRange(0...0), .assertValue("ballsLeft", 2...2),
                     .wait(3.0), .assertFlag("tilted", false), .assertValue("flippersUp", 2...2)],
        ]
    }()

    func debugStartRulesLab(_ script: String) {
        isAttractMode = false
        rulesLabFreshTable()
        guard let lab = RulesLab.make(host: self, scripts: Self.rulesScripts, requested: script) else { exit(1) }
        rulesLab = lab
    }

    var rulesLabBallCount: Int { balls.count }
    var rulesLabScore: Int { game.score }
    var rulesLabMultiplier: Int { game.bonusX }
    var rulesLabFlags: Set<String> {
        var f: Set<String> = []
        if gameTime <= ballSaveUntil { f.insert("ballSave") }
        if game.lucky { f.insert("lucky") }
        if balls.count > 1 { f.insert("multiball") }
        if nudge.tilted { f.insert("tilted") }
        if game.isGameOver { f.insert("gameOver") }
        return f
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: $0.isUpper, isHeld: $0.heldIn != nil || $0.ride != nil,
                               onPlunger: isOnPlunger($0), id: ObjectIdentifier($0).hashValue)
        }
    }
    func rulesLabPlunge(power: CGFloat) -> Bool {
        guard isBallOnPlunger else { return false }
        plungerPull = power * LmpTableLayout.plungerMaxPull
        releasePlunger()
        return true
    }
    func rulesLabDrain() {
        for b in balls {
            b.physicsBody?.isDynamic = true
            b.position = CGPoint(x: 280, y: -LmpTableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    func rulesLabResetForNextScript() { rulesLabFreshTable() }

    /// Each script's evening: a fresh sandboxed shop (nothing owned or placed, spring evening 1, no season progress, and
    /// nothing written to the real save), then the cat put on her shelf and kept there, and no regular coming in on
    /// their own (the scripts set requests up with the req* acts). Setup only: the rules themselves run as in play.
    private func rulesLabFreshTable() {
        LmpShop.shared.endSandbox()
        LmpShop.shared.beginSandbox()
        LmpShop.shared.setSandboxCozy([])
        newGame()
        cat.move(to: .shelf, animated: false)
        game.catPerch = .shelf
        catRoamAt = .infinity
        rulesLabNoRequests()
    }

    private func rulesLabNoRequests() {
        request = nil
        nextRequestAt = nil
        game.status = nil
    }

    private func rulesLabCatTo(_ perch: LmpPerch) {
        cat.move(to: perch, animated: false)
        game.catPerch = perch
        catRoamAt = .infinity
    }

    /// Chance rules (`.assertRate`): each go runs the table's own code.
    func rulesLabTrial(_ name: String) -> String? {
        switch name {
        case "catGift", "catGiftBed":
            guard LmpShop.shared.isSandboxed else { return nil }
            return LmpShop.shared.catGift(bed: name == "catGiftBed") == nil ? "book" : "gift"
        case "find", "findLucky", "findLoft", "findLoftLucky":  // a new collection each go: no pity find
            guard LmpShop.shared.isSandboxed else { return nil }
            LmpShop.shared.endSandbox(); LmpShop.shared.beginSandbox()
            let f = LmpShop.shared.find(from: name.hasPrefix("findLoft") ? .loft : .shelf, lucky: name.hasSuffix("Lucky"))
            return f.book.id.hasPrefix("season.") ? "treasure" : "\(f.book.rarity)"
        case "requestKind":
            return "\(LmpRegulars.next(after: nil).kind)"
        default: return nil
        }
    }

    func rulesLabValue(_ key: String) -> Int? {
        func seconds(_ until: TimeInterval) -> Int {
            until.isFinite ? max(0, Int((until - gameTime).rounded(.up))) : 999
        }
        switch key {
        case "ballsLeft": return game.ballsLeft
        case "bonusX": return game.bonusX
        case "requestsTonight": return game.requestsTonight
        case "requestStep": return request.map { $0.stepIndex } ?? -1
        case "rushesTonight": return game.rushesTonight
        case "rushActive": return rushActive ? 1 : 0
        case "rushSaveLeft": return rushActive ? seconds(rushSaveUntil) : 0
        case "ballSaveLeft": return seconds(ballSaveUntil)
        case "festivalLit": return festivalLit ? 1 : 0
        case "festivalActive": return festivalActive ? 1 : 0
        case "festivalTonight": return game.festivalTonight == nil ? 0 : 1
        case "seasonRequests": return LmpShop.shared.seasonRequests
        case "tips": return LmpShop.shared.save.tips
        case "findsTonight": return game.findsTonight
        case "loftFindsTonight": return game.loftFindsTonight
        case "ballFinds": return ballFinds
        case "ballRegulars": return ballRegulars
        case "giftsOwned": return LmpShop.catGifts.filter { LmpShop.shared.owns($0) }.count
        case "booksOwned": return LmpShop.shared.booksOwned
        case "ballLoops": return ballLoops
        case "booksDown": return bookTargets.filter(\.isDown).count
        case "fireplaceOpen": return bookTargets.allSatisfy(\.isDown) ? 1 : 0
        case "flippersUp": return [leftFlipper.isPressed, rightFlipper.isPressed].filter { $0 }.count
        case "catNapping": return cat.mode == .nap ? 1 : 0
        case "spinnerSpinning": return spinner?.isSpinning == true ? 1 : 0
        default: return nil
        }
    }

    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        switch name {
        case "book0", "book1", "book2", "book3":
            let i = Int(String(name.last!))!
            let c = LmpTableLayout.bookTargetCenters[i]
            return (CGPoint(x: c.x, y: c.y - 50), CGVector(dx: 0, dy: 1400))
        case "fireplace":
            let c = LmpTableLayout.fireplaceCenter
            return (CGPoint(x: c.x, y: c.y - 90), CGVector(dx: 0, dy: 1200))
        case "kettle":
            let c = LmpTableLayout.kettleCenter, u = LmpTableLayout.kettleAxis
            return (CGPoint(x: c.x - 90 * u.dx, y: c.y - 90 * u.dy),
                    CGVector(dx: 1400 * u.dx, dy: 1400 * u.dy))
        case "mail":
            let c = LmpTableLayout.mailSlotCenter
            return (CGPoint(x: c.x, y: c.y - 50), CGVector(dx: 0, dy: 1000))
        case "ramp":
            let m = LmpTableLayout.rampMouth, h = LmpTableLayout.rampHeading
            return (CGPoint(x: m.x - 30 * cos(h), y: m.y - 30 * sin(h)),
                    CGVector(dx: 1800 * cos(h), dy: 1800 * sin(h)))
        case "leftLoop":
            return (CGPoint(x: 41, y: 920), CGVector(dx: 0, dy: 2100))
        case "rightLoop":
            return (CGPoint(x: 527, y: 800), CGVector(dx: 0, dy: 2100))
        case "windowSeat":
            let c = LmpTableLayout.windowSeatCenter
            return (CGPoint(x: c.x + 50, y: c.y - 40), CGVector(dx: -800, dy: 640))
        case "cat":
            let c = cat.position
            if cat.perch == .kettle {
                // by the kettle she sits right above its scoop: hit her from the right instead of from below
                return (CGPoint(x: c.x + 70, y: c.y + 4), CGVector(dx: -1000, dy: 0))
            }
            return (CGPoint(x: c.x, y: c.y - 45), CGVector(dx: 0, dy: 1200))
        case "catBelow":
            let c = cat.position
            return (CGPoint(x: c.x, y: c.y - 45), CGVector(dx: 0, dy: 1200))
        default: return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let old = balls.first(where: { !isOnPlunger($0) }) ?? balls.first
        let wasServed = (old != nil && servedBall === old)
        if let old { removeBall(old) }
        let ball = LmpBall(at: point)
        if point.y > LmpTableLayout.loftBottomY, point.x < LmpTableLayout.loftRightX { ball.setUpper(true) }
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
                let fresh = LmpBall(at: spots[i])
                addChild(fresh)
                balls.append(fresh)
                if wasServed { servedBall = fresh }
            } else {
                b.position = CGPoint(x: 120 + CGFloat(i) * 40, y: LmpTableLayout.worldSize.height - 20)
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
        case "equipClock":
            cozy.insert(.clock)
            ballSaveArmed = true
        case "equipArmchair":
            cozy.insert(.armchair)
        case "reqBook":
            request = LmpRequest(regular: LmpRegulars.all[0], kind: .book, line: "RulesLab")
        case "reqTea":
            request = LmpRequest(regular: LmpRegulars.all[1], kind: .tea, line: "RulesLab")
        case "reqFavor":
            request = LmpRequest(regular: LmpRegulars.all[2], kind: .favor, line: "RulesLab")
        case "reqChat":
            request = LmpRequest(regular: LmpRegulars.all[3], kind: .chat, line: "RulesLab")
        case "equipCatBed":
            cozy.insert(.catBed)
            cat.napsMore = true
        case "catKettle":
            rulesLabCatTo(.kettle)
        case "catWindowSeat":
            rulesLabCatTo(.windowSeat)
        case "noRequests":
            rulesLabNoRequests()
        case "seasonGoalLess1":
            // Setup for Festival Night: the season's regulars so far, one short of its goal (sandboxed shop only).
            guard LmpShop.shared.isSandboxed else { break }
            while LmpShop.shared.seasonRequests < LmpSeason.festivalGoal - 1 {
                LmpShop.shared.finishRequest(for: LmpRegulars.all[4])
            }
        default:
            print("RULES unknown act \(action)")
        }
    }
}
#endif
