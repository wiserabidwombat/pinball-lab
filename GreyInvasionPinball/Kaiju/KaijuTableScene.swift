import SpriteKit
import UIKit
import CoreGraphics
import Foundation

// Pinball Lab Table 12 (Kaiju Protocol): Milestone 2 Scene.
// Full Parallel Rules (Track A Kaiju Bosses + Track B Evacuation/Mecha Multiballs + Omega Protocol 4-Ball Wizard),
// 5 interlocking comic-book toys, Shot Lab, Play Lab, and 100% Rules Lab coverage.

final class KaijuTableScene: SKScene, RendererHostedScene {
    private enum Control { case left, right, plunger }

    private let game: KaijuGameState
    private let settings: GameSettings
    private let modes = KaijuModes()
    private let cameraRig = TourCameraRig()
    private let parallax = KaijuParallax()
    private let lighting = KaijuFlasherRig()
    private let cabinet = KaijuCabinet()
    private let plastics = KaijuPlastics()
    private let sound = KaijuSoundPlayer()
    private var hasBakedPlayfield = false
    weak var hostView: UIView?

    private var balls: [KaijuBall] = []
    private var servedBall: KaijuBall?
    private var leftFlipper: KaijuFlipper!
    private var rightFlipper: KaijuFlipper!
    private var upperFlipper: KaijuFlipper!
    /// Improve mode: flip-spot coach marks, drain replay, and this game's shot meter.
    private var coach: FlipCoach?
    private var drainReplay: DrainReplay?
    private var replayCameraUntil: TimeInterval = 0
    private var shotCounts: [String: Int] = [:]
    private var coachSixty = false
    private var coachRateStreak = 0
    private var slingshots: [KaijuSlingshot] = []
    private var bumpers: [KaijuBumper] = []
    private var defLanes: [KaijuRollover] = []
    private var towers: [KaijuTower] = []
    private var gridTargets: [KaijuGridTarget] = []
    private var railgun: KaijuRailgun!
    private var kaijuHead: KaijuJawHead!
    private var hexShield: KaijuHexShield!
    private var reactorMagnet: KaijuReactorMagnet!
    private var plunger: SKShapeNode!
    private var kickbackLamp: SKShapeNode!
    private var subwayGrate: SKShapeNode!
    private var subwayGrateSprite: SKSpriteNode?
    private var subwayGrateTexClosed: SKTexture?
    private var subwayGrateTexOpen: SKTexture?
    private var spinnerBlade: SKShapeNode!
    private var shotInserts: [String: KaijuShotInsert] = [:]
    private var bossBadges: [KaijuBossBadge] = []
    private var spinnerSpeed: CGFloat = 0
    private var spinnerAngle: CGFloat = 0
    private var lastSpinSound: TimeInterval = -1

    // Toy hold states (applied cleanly in update(), never structurally inside contact callbacks)
    private var railgunBall: KaijuBall?
    private var railgunAutoFireAt: TimeInterval = 0
    private var railgunCooldownUntil: TimeInterval = 0
    private var railgunFireQueued = false

    private struct RampTransit {
        let ball: KaijuBall
        let mouth: CGPoint
        let ctrl: CGPoint
        let exit: CGPoint
        let startAt: TimeInterval
        let arriveAt: TimeInterval
    }

    private var subwayBall: KaijuBall?
    private var subwayStartAt: TimeInterval = 0
    private var subwayArriveAt: TimeInterval = 0
    private var subwayStreakNode: SKShapeNode?

    private var jawBall: KaijuBall?
    private var jawReleaseAt: TimeInterval = 0
    private var jawCooldownUntil: TimeInterval = 0
    private var jawEjectSign: CGFloat = 1

    private var reactorBall: KaijuBall?
    private var reactorStartAt: TimeInterval = 0
    private var reactorReleaseAt: TimeInterval = 0
    private var reactorCooldownUntil: TimeInterval = 0
    private var reactorSlingIndex: Int = 0
    private var driftSyncCharges: Int = 0
    private var driftSyncUntil: TimeInterval = 0
    private var reactorPassCooldownUntil: TimeInterval = 0

    private var rampTransits: [RampTransit] = []

    private var hexShieldDropAt: TimeInterval?
    private var defResetAt: TimeInterval?
    private var gridResetAt: TimeInterval?

    // Skill shot, combos, extra ball, multiball saves
    private var skillShotLaneIndex: Int = 1
    private var skillShotArmedUntil: TimeInterval = 0
    private var extraBallGivenThisGame: Bool = false
    private var multiballSaveUntil: TimeInterval = 0
    private var pendingMultiballSpawns: [(at: TimeInterval, x: CGFloat)] = []
    private var comboLastShot: String? = nil
    private var comboLastAt: TimeInterval = -100
    private var comboCount: Int = 0
    private static let comboWindow: TimeInterval = 4.5

    // Ball save & kickback
    private var kickbackLit = true
    private var ballSaveUsed = false
    private var launchedAt: TimeInterval?
    private var wasOnPlunger = false

    // Input & timing
    private var activeTouches: [UITouch: Control] = [:]
    private let nudge = Nudge()
    private var plungerStartY: CGFloat = 0
    private var plungerPull: CGFloat = 0
    private var padLeft = false
    private var padRight = false
    private var padPulling = false
    private var padPeakPull: CGFloat = 0
    private var padPullByA = false
    private var padAArmed = false
    private var robotLeft = false
    private var robotRight = false

    private var isBuilt = false
    private let attractDriver = SKNode()
    private var attractShowing = false
    private var savedGridLit: [Bool]?
    private var savedDefLit: [Bool]?
    private var lastRealTime: TimeInterval?
    private var gameTime: TimeInterval = 0
    private var lastStep: CGFloat = 1.0 / 120
    private var nextBallAt: TimeInterval?
    private var bannerClearAt: TimeInterval?

    private let hitHaptic = Haptic(style: .medium)
    private let bigHaptic = Haptic(style: .heavy)

    #if DEBUG
    static let buildTagText = "T12 M5 v3"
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
    private var shotLab: ShotLab?
    private var shotLabTime: TimeInterval = 0
    private var playLab: PlayLab?
    var playLabLit: Set<String>? = nil
    private var playLabNextAt: TimeInterval?
    private var playLabStarting = false
    private var watchSpots: [ObjectIdentifier: (CGPoint, TimeInterval)] = [:]
    private var rulesLab: RulesLab?
    private var rulesNextIsRailgun = false                 // Rules Lab: the next cannon ball counts as a railgun shot
    private var rulesHold = false
    #endif

    var isAttractMode = false {
        didSet {
            guard isAttractMode != oldValue else { return }
            physicsWorld.speed = isAttractMode ? 0 : 1
            if isAttractMode { releaseAllControls() }
            #if DEBUG
            if isAttractMode { shotLab = nil; stopPlayLab(saving: true) }
            #endif
            if isBuilt {
                if isAttractMode { startAttractShow() } else { stopAttractShow() }
                updateModeStatus()
            }
            refreshCamera()
        }
    }

    var isGamePaused = false {
        didSet {
            if isGamePaused { releaseNonTouchControls() } else { padAArmed = false }
            isPaused = isGamePaused
            lastRealTime = nil
        }
    }

    override var isPaused: Bool {
        didSet {
            if isGamePaused && !isPaused { isPaused = true }
        }
    }

    static let floorColor = SKColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 1)
    static let wallStroke = SKColor(red: 0.88, green: 0.92, blue: 0.98, alpha: 1)
    static let cyan = SKColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 1)
    static let yellow = SKColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1)
    static let crimson = SKColor(red: 1.0, green: 0.26, blue: 0.26, alpha: 1)

    init(game: KaijuGameState, settings: GameSettings) {
        self.game = game
        self.settings = settings
        super.init(size: KaijuTableLayout.worldSize)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not supported") }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        guard !isBuilt else { return }
        isBuilt = true
        physicsWorld.gravity = CGVector(dx: 0, dy: KaijuTableLayout.gravity)
        physicsWorld.contactDelegate = self
        cameraRig.install(in: self)
        buildTable()
        ArtDimming.install(in: self, z: -19.4)   // Settings: dim the table art
        addChild(attractDriver)
        #if DEBUG
        addBuildTag()
        #endif
        placeBallOnPlunger()
        if isAttractMode { startAttractShow() }
        updateModeStatus()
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
        if balls.count > 1 { return .topDown }
        if gameTime < replayCameraUntil { return .topDown }
        return isAttractMode ? .topDown : settings.cameraMode
    }

    func setHUDReserve(_ points: CGFloat) {
        guard abs(points - cameraRig.hudReserve) > 0.5 else { return }
        cameraRig.hudReserve = points
        refreshCamera()
    }

    func refreshCamera() {
        guard isBuilt else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: 0, snap: true)
        #if DEBUG
        placeBuildTag()
        #endif
    }

    func triggerActionButton() {
        guard railgunBall != nil, !nudge.tilted else { return }
        railgunFireQueued = true
    }

    // MARK: - Table Construction

    private func buildTable() {
        addFloorAndHalftoneBackdrop()
        addChild(lighting)
        addChild(cabinet)
        cabinet.registerParallax(parallax)
        addChild(plastics)
        plastics.registerParallax(parallax)

        addWall(points: KaijuTableLayout.outerWall,
                friction: KaijuTableLayout.railFriction, restitution: KaijuTableLayout.railRestitution)
        addWall(points: KaijuTableLayout.leftLaneGuide)
        addWall(points: KaijuTableLayout.leftOutlaneWall)
        addWall(points: KaijuTableLayout.leftOutlanePostRail)
        addWall(points: KaijuTableLayout.rightOutlanePostRail)
        addWall(points: KaijuTableLayout.rightOutlaneWall)
        addWall(points: KaijuTableLayout.rightApron)
        addWall(points: KaijuTableLayout.rightLaneGuide)

        for s in [KaijuTableLayout.leftSling, KaijuTableLayout.rightSling] {
            let sling = KaijuSlingshot(top: s.top, corner: s.corner, tip: s.tip)
            addChild(sling)
            parallax.add(sling.art, anchor: sling.anchorPoint, height: 18)
            slingshots.append(sling)
        }

        leftFlipper = KaijuFlipper(side: .left, pivot: KaijuTableLayout.leftFlipperPivot)
        rightFlipper = KaijuFlipper(side: .right, pivot: KaijuTableLayout.rightFlipperPivot)
        upperFlipper = KaijuFlipper(side: .right,
                                    pivot: KaijuTableLayout.upperFlipperPivot,
                                    length: KaijuTableLayout.upperFlipperLength,
                                    pivotRadius: KaijuTableLayout.upperFlipperPivotRadius,
                                    tipRadius: KaijuTableLayout.upperFlipperTipRadius)
        leftFlipper.attach(to: self)
        rightFlipper.attach(to: self)
        upperFlipper.attach(to: self)
        addSolid(points: KaijuTableLayout.upperFlipperGuide)
        buildCoach()
        let replay = DrainReplay(lossLineY: 190,
                                 exits: DrainReplay.Exits(lineY: KaijuTableLayout.outlaneWallBottom + 25,
                                                          leftOutlaneX: KaijuTableLayout.laneGuideX,
                                                          rightOutlaneX: KaijuTableLayout.mirrorSum - KaijuTableLayout.laneGuideX))
        replay.zPosition = 65
        replay.isHidden = true
        addChild(replay)
        drainReplay = replay

        reactorMagnet = KaijuReactorMagnet()
        addChild(reactorMagnet)

        hexShield = KaijuHexShield()
        addChild(hexShield)

        kickbackLamp = SKShapeNode(circleOfRadius: 8)
        kickbackLamp.position = KaijuTableLayout.kickbackLamp
        kickbackLamp.strokeColor = .black
        kickbackLamp.lineWidth = 2.0
        kickbackLamp.zPosition = 5
        addChild(kickbackLamp)
        updateKickbackLamp()

        addPlunger()
        addLaunchGate()

        for spec in KaijuTableLayout.towerSpecs {
            let tower = KaijuTower(id: spec.id, name: spec.name, center: spec.center, size: spec.size)
            addChild(tower)
            parallax.add(tower.art, anchor: spec.center, height: 26)
            towers.append(tower)
        }

        addSubwayPortal()

        addSolid(points: KaijuTableLayout.railgunSolid)
        railgun = KaijuRailgun()
        addChild(railgun)
        parallax.add(railgun.art, anchor: KaijuTableLayout.railgunPivot, height: 20)
        addLabel("RAILGUN", at: CGPoint(x: 56, y: 525), size: 9, color: Self.cyan)

        kaijuHead = KaijuJawHead()
        addChild(kaijuHead)
        parallax.add(kaijuHead.art, anchor: KaijuTableLayout.kaijuCorePos, height: 30)

        addSolid(points: KaijuTableLayout.gridSolid)
        addWall(points: KaijuTableLayout.gridRoof)
        for (i, c) in KaijuTableLayout.gridCenters.enumerated() {
            let t = KaijuGridTarget(index: i, center: c, normal: KaijuTableLayout.gridNormal)
            addChild(t)
            gridTargets.append(t)
        }
        addLabel("GRID", at: CGPoint(x: 525, y: 635), size: 9, color: Self.crimson)

        addWall(points: KaijuTableLayout.leftOrbitInner,
                friction: KaijuTableLayout.railFriction, restitution: KaijuTableLayout.railRestitution)
        addWall(points: KaijuTableLayout.rightOrbitInner,
                friction: KaijuTableLayout.railFriction, restitution: KaijuTableLayout.railRestitution)
        addAirstrikeSpinner()

        addRampVisual(mouth: KaijuTableLayout.subwayRampMouth,
                      exit: KaijuTableLayout.subwayRampExit,
                      label: "SUBWAY RAMP",
                      color: Self.cyan,
                      curveControl: CGPoint(x: 64, y: 840),
                      artName: "kaiju_ramp_subway",
                      artRect: KaijuTableLayout.subwayRampArtRect)
        addWall(points: KaijuTableLayout.subwayRampLowU)
        addRampVisual(mouth: KaijuTableLayout.mechaRampMouth,
                      exit: KaijuTableLayout.mechaRampExit,
                      label: "MECHA RAMP",
                      color: Self.yellow,
                      curveControl: CGPoint(x: 504, y: 840),
                      artName: "kaiju_ramp_mecha",
                      artRect: KaijuTableLayout.mechaRampArtRect)
        addWall(points: KaijuTableLayout.mechaRampLowU)

        for x in KaijuTableLayout.defPostXs {
            addWall(points: [CGPoint(x: x, y: KaijuTableLayout.defPostBottom),
                             CGPoint(x: x, y: KaijuTableLayout.defPostTop)])
            let cap = SKShapeNode(circleOfRadius: 4.5)
            cap.position = CGPoint(x: x, y: KaijuTableLayout.defPostTop)
            cap.fillColor = Self.yellow
            cap.strokeColor = .black
            cap.lineWidth = 1.6
            cap.zPosition = 7
            let capBody = SKPhysicsBody(circleOfRadius: 4.5)
            capBody.isDynamic = false
            capBody.restitution = 0.4
            capBody.friction = 0.02
            capBody.categoryBitMask = KaijuPhysicsCategory.wall
            capBody.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
            cap.physicsBody = capBody
            addChild(cap)
        }
        for (i, x) in KaijuTableLayout.defLaneXs.enumerated() {
            let lane = KaijuRollover(id: "lane\(i)",
                                     letter: KaijuTableLayout.defLetters[i],
                                     sensorAt: CGPoint(x: x, y: KaijuTableLayout.defRolloverY),
                                     lampAt: CGPoint(x: x, y: KaijuTableLayout.defLampY))
            addChild(lane)
            defLanes.append(lane)
        }
        for c in KaijuTableLayout.bumperCenters {
            let b = KaijuBumper(at: c)
            addChild(b)
            parallax.add(b.art, anchor: c, height: 22)
            bumpers.append(b)
        }

        addPlungeHook()
        addOrbitGate()
        hitHaptic.prepare()
        bigHaptic.prepare()
    }

    private func addFloorAndHalftoneBackdrop() {
        let sprite: SKSpriteNode
        if let baked = KaijuTableLayout.artSprite("kaiju_playfield", pxPerPt: KaijuTableLayout.floorPxPerPt) {
            baked.size = KaijuTableLayout.worldSize
            hasBakedPlayfield = true
            sprite = baked
        } else {
            sprite = SKSpriteNode(texture: KaijuArtwork.makePlayfieldTexture(), size: KaijuTableLayout.worldSize)
        }
        sprite.anchorPoint = .zero
        sprite.position = .zero
        sprite.zPosition = -20
        addChild(sprite)

        // Subtle dark-tinted clearcoat veil so foreground 3D toys, buildings, inserts & chrome ball pop clearly
        if hasBakedPlayfield {
            let veil = SKSpriteNode(color: SKColor(red: 0.02, green: 0.04, blue: 0.08, alpha: 0.24),
                                    size: KaijuTableLayout.worldSize)
            veil.anchorPoint = .zero
            veil.position = .zero
            veil.zPosition = -19.5
            addChild(veil)
        }

        // Reactive comic shot-arrow chevrons for the 5 major shots + Railgun
        let specs: [(String, CGPoint, CGFloat)] = [
            ("harborOrbit",    CGPoint(x: 46, y: 780),  0.14),
            ("subwayRamp",     CGPoint(x: 138, y: 695), 0.18),
            ("kaijuCore",      CGPoint(x: 284, y: 745), 0.0),
            ("mechaRamp",      CGPoint(x: 430, y: 695), -0.18),
            ("airstrikeOrbit", CGPoint(x: 522, y: 710), -0.14),
            ("railgunLoader",  CGPoint(x: 96, y: 565),  .pi / 2),
        ]
        for (id, pos, ang) in specs {
            let insert = KaijuShotInsert(shotId: id, at: pos, angle: ang)
            addChild(insert)
            shotInserts[id] = insert
        }

        // 3 Kaiju Boss progression badges below the central emblem
        let badgePositions: [(KaijuBoss, CGPoint)] = [
            (.tidebreaker, CGPoint(x: 196, y: 342)),
            (.voltjaw,     CGPoint(x: 284, y: 342)),
            (.apexRex,     CGPoint(x: 372, y: 342)),
        ]
        for (boss, pos) in badgePositions {
            let b = KaijuBossBadge(boss: boss, at: pos)
            addChild(b)
            bossBadges.append(b)
        }
    }

    private func addSubwayPortal() {
        let p = KaijuTableLayout.subwayPortalPos
        let tunnelPath = CGMutablePath()
        tunnelPath.move(to: p)
        tunnelPath.addQuadCurve(to: KaijuTableLayout.railgunLoaderPos, control: CGPoint(x: 135, y: 740))

        // Recessed negative-height parallax Subway Tunnel window (looks DOWN beneath the playfield)
        if let tunnelSprite = KaijuTableLayout.artSprite("kaiju_subway_tunnel", pxPerPt: KaijuTableLayout.floorPxPerPt, lit: false) {
            let maskStroke = tunnelPath.copy(strokingWithWidth: 34, lineCap: .round, lineJoin: .round, miterLimit: 4)
            let maskNode = SKShapeNode(path: maskStroke)
            maskNode.fillColor = .white
            maskNode.strokeColor = .clear

            let crop = SKCropNode()
            crop.maskNode = maskNode
            crop.zPosition = -18

            let anchor = CGPoint(x: 176, y: 740)
            let tunnelAnchor = SKNode()
            tunnelAnchor.position = anchor
            let holder = SKNode()
            tunnelSprite.size = CGSize(width: 280, height: 410)
            holder.addChild(tunnelSprite)
            tunnelAnchor.addChild(holder)
            crop.addChild(tunnelAnchor)
            addChild(crop)
            parallax.add(holder, anchor: anchor, height: -28, maxShift: 18)

            // Beveled dark-steel window bezel + faint acrylic glass sheen over the recessed cutout
            let bezel = SKShapeNode(path: maskStroke)
            bezel.fillColor = SKColor(red: 0.12, green: 0.85, blue: 1.0, alpha: 0.04)
            bezel.strokeColor = SKColor(red: 0.28, green: 0.36, blue: 0.48, alpha: 0.85)
            bezel.lineWidth = 2.6
            bezel.zPosition = -17
            addChild(bezel)
        } else {
            let tunnelLine = SKShapeNode(path: tunnelPath)
            tunnelLine.strokeColor = Self.cyan.withAlphaComponent(0.22)
            tunnelLine.lineWidth = 10
            tunnelLine.lineCap = .round
            tunnelLine.zPosition = -12
            addChild(tunnelLine)
        }

        subwayGrate = SKShapeNode(circleOfRadius: 17)
        subwayGrate.position = p
        subwayGrate.lineWidth = 2.5
        subwayGrate.zPosition = 8
        if let grate = KaijuTableLayout.artSprite("kaiju_subway_grate_closed") {
            subwayGrate.fillColor = .clear
            subwayGrate.strokeColor = .clear
            subwayGrateSprite = grate
            subwayGrateTexClosed = grate.texture
            subwayGrateTexOpen = UIImage(named: "kaiju_subway_grate_open").map { SKTexture(image: $0) }
            subwayGrate.addChild(grate)
        }
        addChild(subwayGrate)
        updateSubwayVisual()
    }

    private func updateSubwayVisual() {
        let open = isSubwayOpen
        game.subwayOpen = open
        if let sprite = subwayGrateSprite {
            sprite.texture = open ? (subwayGrateTexOpen ?? subwayGrateTexClosed) : subwayGrateTexClosed
        } else {
            subwayGrate.fillColor = open ? Self.cyan.withAlphaComponent(0.45) : SKColor(white: 0.18, alpha: 0.75)
            subwayGrate.strokeColor = open ? Self.yellow : SKColor(white: 0.45, alpha: 0.65)
        }
    }

    private var isSubwayOpen: Bool {
        towers.first(where: { $0.id == "towerC" })?.isCollapsed ?? false
    }

    private func addAirstrikeSpinner() {
        let a = KaijuTableLayout.airstrikeSpinnerLine.a
        let b = KaijuTableLayout.airstrikeSpinnerLine.b
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let width = hypot(b.x - a.x, b.y - a.y) - 6
        spinnerBlade = SKShapeNode(rectOf: CGSize(width: width, height: 6), cornerRadius: 2)
        spinnerBlade.position = mid
        spinnerBlade.fillColor = Self.yellow
        spinnerBlade.strokeColor = .black
        spinnerBlade.lineWidth = 1.6
        spinnerBlade.zPosition = 18
        addChild(spinnerBlade)
    }

    private func addRampVisual(mouth: CGPoint, exit: CGPoint, label: String, color: SKColor, curveControl: CGPoint,
                               artName: String, artRect: CGRect) {
        if let shadow = KaijuTableLayout.artSprite(artName + "_lo", pxPerPt: KaijuTableLayout.floorPxPerPt, lit: false) {
            shadow.anchorPoint = .zero
            shadow.position = artRect.origin
            shadow.size = artRect.size
            shadow.zPosition = -16
            addChild(shadow)
        }
        if let rampSprite = KaijuTableLayout.artSprite(artName, pxPerPt: KaijuTableLayout.floorPxPerPt, lit: false) {
            rampSprite.anchorPoint = .zero
            rampSprite.position = artRect.origin
            rampSprite.size = artRect.size
            rampSprite.zPosition = 55
            addChild(rampSprite)
            parallax.addWarped(rampSprite, rect: artRect, spacing: 18) { p in
                KaijuTableLayout.rampHeight(at: p, mouthY: mouth.y, peakY: curveControl.y - 25, exitY: exit.y)
            }
        } else {
            let gate = SKShapeNode(rectOf: CGSize(width: 68, height: 10), cornerRadius: 3)
            gate.position = mouth
            gate.fillColor = color.withAlphaComponent(0.28)
            gate.strokeColor = color
            gate.lineWidth = 2.2
            gate.zPosition = 14
            addChild(gate)

            let wire = CGMutablePath()
            wire.move(to: mouth)
            wire.addQuadCurve(to: exit, control: curveControl)
            let wireNode = SKShapeNode(path: wire)
            wireNode.strokeColor = color.withAlphaComponent(0.42)
            wireNode.lineWidth = 4.0
            wireNode.zPosition = 15
            addChild(wireNode)
        }

        addLabel(label, at: CGPoint(x: mouth.x, y: mouth.y - 18), size: 8.5, color: color)
    }

    private func addLabel(_ text: String, at point: CGPoint, size: CGFloat, color: SKColor) {
        let lbl = SKLabelNode(text: text)
        lbl.fontName = "AvenirNext-Heavy"
        lbl.fontSize = size
        lbl.fontColor = color
        lbl.verticalAlignmentMode = .center
        let w = max(36, CGFloat(text.count) * size * 0.68 + 12)
        let h = size + 7
        let pill = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: 4)
        pill.position = point
        pill.fillColor = SKColor(red: 0.03, green: 0.05, blue: 0.10, alpha: 0.86)
        pill.strokeColor = color.withAlphaComponent(0.78)
        pill.lineWidth = 1.2
        pill.zPosition = 10
        pill.addChild(lbl)
        addChild(pill)
    }

    private func addWall(points: [CGPoint],
                         friction: CGFloat = KaijuTableLayout.wallFriction,
                         restitution: CGFloat = KaijuTableLayout.wallRestitution) {
        let path = CGMutablePath()
        path.addLines(between: points)
        let node = SKShapeNode(path: path)
        node.strokeColor = hasBakedPlayfield ? .clear : Self.wallStroke
        node.lineWidth = 3.2
        node.lineCap = .round
        node.lineJoin = .round
        node.zPosition = 4
        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = friction
        body.restitution = restitution
        body.categoryBitMask = KaijuPhysicsCategory.wall
        body.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        node.physicsBody = body
        addChild(node)
    }

    private func addSolid(points: [CGPoint]) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        let node = SKShapeNode(path: path)
        node.fillColor = hasBakedPlayfield ? .clear : SKColor(red: 0.14, green: 0.16, blue: 0.24, alpha: 0.9)
        node.strokeColor = hasBakedPlayfield ? .clear : Self.wallStroke
        node.lineWidth = 2.0
        node.zPosition = 3
        let body = SKPhysicsBody(polygonFrom: path)
        body.isDynamic = false
        body.friction = KaijuTableLayout.wallFriction
        body.restitution = KaijuTableLayout.wallRestitution
        body.categoryBitMask = KaijuPhysicsCategory.wall
        body.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        node.physicsBody = body
        addChild(node)
    }

    private func addPlunger() {
        let sz = KaijuTableLayout.plungerSize
        plunger = SKShapeNode(rectOf: sz, cornerRadius: 4)
        if let sprite = KaijuTableLayout.artSprite("kaiju_plunger") {
            plunger.fillColor = .clear
            plunger.strokeColor = .clear
            sprite.position = CGPoint(x: 0, y: -6)
            plunger.addChild(sprite)
        } else {
            plunger.fillColor = SKColor(white: 0.72, alpha: 1)
            plunger.strokeColor = .black
            plunger.lineWidth = 2.0
        }
        plunger.position = KaijuTableLayout.plungerRestPosition
        plunger.zPosition = 20
        let body = SKPhysicsBody(rectangleOf: sz)
        body.isDynamic = false
        body.friction = 0.2
        body.restitution = 0
        body.categoryBitMask = KaijuPhysicsCategory.plunger
        body.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        plunger.physicsBody = body
        addChild(plunger)
    }

    private func addLaunchGate() {
        let low = KaijuTableLayout.gateLow, high = KaijuTableLayout.gateHigh
        let node = SKNode()
        let body = SKPhysicsBody(edgeFrom: low, to: high)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = KaijuPhysicsCategory.launchGate
        body.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        node.physicsBody = body
        addChild(node)

        let path = CGMutablePath()
        path.move(to: low); path.addLine(to: high)
        let visual = SKShapeNode(path: path)
        visual.strokeColor = SKColor(white: 0.78, alpha: 0.8)
        visual.lineWidth = 3.0
        visual.zPosition = 6
        addChild(visual)
    }

    private func addPlungeHook() {
        let path = CGMutablePath()
        path.addLines(between: KaijuTableLayout.plungeHook)
        let node = SKShapeNode(path: path)
        node.strokeColor = SKColor(white: 0.85, alpha: 0.45)
        node.lineWidth = 3.0
        node.zPosition = 5
        let body = SKPhysicsBody(edgeChainFrom: path)
        body.friction = 0.05
        body.restitution = 0.2
        body.categoryBitMask = KaijuPhysicsCategory.plungeHook
        body.collisionBitMask = KaijuPhysicsCategory.plungeBall
        node.physicsBody = body
        addChild(node)
    }

    private func addOrbitGate() {
        let a = KaijuTableLayout.orbitGateTop, b = KaijuTableLayout.orbitGateBottom
        let node = SKNode()
        let body = SKPhysicsBody(edgeFrom: a, to: b)
        body.friction = 0.1
        body.restitution = 0.1
        body.categoryBitMask = KaijuPhysicsCategory.orbitGate
        body.collisionBitMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.ghostBall
        node.physicsBody = body
        addChild(node)

        let path = CGMutablePath()
        path.move(to: a); path.addLine(to: b)
        let visual = SKShapeNode(path: path)
        visual.strokeColor = SKColor(white: 0.75, alpha: 0.65)
        visual.lineWidth = 2.5
        visual.zPosition = 6
        addChild(visual)
    }

    #if DEBUG
    private func addBuildTag() {
        let label = SKLabelNode(text: Self.buildTagText)
        label.fontName = "Menlo-Bold"
        label.fontSize = 12
        label.fontColor = SKColor(white: 1, alpha: 0.85)
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .bottom
        label.numberOfLines = 0
        label.zPosition = 120
        cameraRig.node.addChild(label)
        let back = SKShapeNode()
        back.fillColor = SKColor(white: 0, alpha: 0.6)
        back.strokeColor = .clear
        back.zPosition = 119
        cameraRig.node.addChild(back)
        buildTagBack = back
        buildTag = label
    }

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
        var text = "\(fps)\(Self.buildTagText) \(effectiveCameraMode.tag) · \(speed)"
        if let lab = playLab { text += "\n" + lab.progressText }
        if buildTag.text != text {
            buildTag.text = text
            buildTagBack?.path = CGPath(roundedRect: buildTag.frame.insetBy(dx: -4, dy: -4),
                                        cornerWidth: 4, cornerHeight: 4, transform: nil)
        }
    }
    #endif

    // MARK: - Game Lifecycle

    /// Improve mode: this game's drains by way out, for the pause card (nil while Improve is off).
    var drainTally: [(label: String, count: Int)]? { settings.improveOn ? drainReplay?.tallyColumns : nil }

    /// Improve mode: this game's made shots, one cell per shot in the colour key (nil while Improve is off).
    var shotMeter: [(label: String, count: Int, color: SKColor)]? {
        guard settings.improveOn else { return nil }
        return ShotMeter.cells(KaijuCoachBands.key, counts: shotCounts)
    }

    func newGame() {
        drainReplay?.resetTally()
        replayCameraUntil = 0
        shotCounts = [:]
        #if DEBUG
        fpsLow = 0
        if shotLab != nil { physicsWorld.speed = 1 }
        shotLab = nil
        if !playLabStarting { stopPlayLab(saving: true) }
        #endif
        isAttractMode = false
        padAArmed = false
        updateCoachVisibility()
        removeAllBalls()
        modes.reset()
        resetToys()
        game.resetForNewGame()
        kickbackLit = true
        updateKickbackLamp()
        ballSaveUsed = false
        extraBallGivenThisGame = false
        multiballSaveUntil = 0
        pendingMultiballSpawns.removeAll()
        comboLastShot = nil
        comboCount = 0
        nextBallAt = nil
        bannerClearAt = nil
        plunger.position = KaijuTableLayout.plungerRestPosition
        placeBallOnPlunger()
        if leftFlipper != nil { updateFlippers() }
        updateModeStatus()
        refreshCamera()
    }

    private func resetToys() {
        railgunBall = nil
        railgunFireQueued = false
        railgun.isLoaded = false
        game.railgunLoaded = false
        subwayBall?.elevation = 0
        subwayBall = nil
        subwayStreakNode?.removeFromParent()
        subwayStreakNode = nil
        jawBall = nil
        kaijuHead?.setJawOpen(false)
        reactorBall = nil
        reactorCooldownUntil = 0
        reactorPassCooldownUntil = 0
        driftSyncCharges = 0
        driftSyncUntil = 0
        game.playfieldMultiplier = 1
        reactorMagnet?.updateState(charges: 0, driftSyncActive: false, vortexArmed: false, holdingBall: false)
        rampTransits.forEach { $0.ball.elevation = 0 }
        rampTransits.removeAll()
        hexShieldDropAt = nil
        defResetAt = nil
        gridResetAt = nil

        towers.forEach { $0.rebuild() }
        gridTargets.forEach { $0.isLit = false }
        defLanes.forEach { $0.isLit = false }
        hexShield.setRaised(false)
        game.hexShieldUp = false
        game.intactTowers = towers.count
        updateSubwayVisual()
    }

    private var focusBall: KaijuBall? {
        balls.min(by: { $0.position.y < $1.position.y })
    }

    private func placeBallOnPlunger() {
        wasOnPlunger = false
        launchedAt = nil
        nudge.newBall()
        game.isTilted = false
        skillShotLaneIndex = 1
        skillShotArmedUntil = 0
        if defResetAt == nil {
            for (i, lane) in defLanes.enumerated() { lane.isLit = (i == skillShotLaneIndex) }
        }
        let r = KaijuTableLayout.ballRadius
        let ball = KaijuBall()
        ball.position = CGPoint(x: KaijuTableLayout.laneCenterX, y: KaijuTableLayout.plungerRestTop + r + 2)
        ball.previousPosition = ball.position
        ball.isPlunging = true
        addChild(ball)
        balls.append(ball)
        servedBall = ball
    }

    private func spawnMultiballBall(at x: CGFloat) {
        let ball = KaijuBall()
        let p = CGPoint(x: x, y: 495)
        ball.position = p
        ball.previousPosition = p
        ball.isPlunging = false
        addChild(ball)
        balls.append(ball)
        ball.physicsBody?.velocity = CGVector(dx: x < 284 ? 30 : -30, dy: -120)
    }

    private func queueMultiballLaunch(totalBalls: Int, saveSeconds: TimeInterval, now: TimeInterval) {
        multiballSaveUntil = max(multiballSaveUntil, now + saveSeconds)
        let needed = max(0, totalBalls - balls.count)
        for i in 0..<needed {
            let x: CGFloat = (i % 2 == 0) ? 99 : 469
            pendingMultiballSpawns.append((at: now + 0.45 * Double(i + 1), x: x))
        }
    }

    private func removeBall(_ ball: KaijuBall) {
        if railgunBall === ball { railgunBall = nil; railgun.isLoaded = false; game.railgunLoaded = false }
        if subwayBall === ball { subwayBall = nil }
        if jawBall === ball { jawBall = nil }
        if reactorBall === ball { reactorBall = nil }
        rampTransits.removeAll { $0.ball === ball }
        ball.removeFromParent()
        balls.removeAll { $0 === ball }
        if servedBall === ball { servedBall = nil }
    }

    private func removeAllBalls() {
        balls.forEach { $0.removeFromParent() }
        balls.removeAll()
        servedBall = nil
        railgunBall = nil
        subwayBall = nil
        jawBall = nil
        reactorBall = nil
        rampTransits.removeAll()
        pendingMultiballSpawns.removeAll()
        railgun?.isLoaded = false
        game.railgunLoaded = false
    }

    private func isOnPlunger(_ ball: KaijuBall) -> Bool {
        ball.position.x > KaijuTableLayout.laneWallX
            && ball.position.y < KaijuTableLayout.plungerRestTop + KaijuTableLayout.ballRadius * 3
    }

    private var plungerBall: KaijuBall? { balls.first(where: { isOnPlunger($0) }) }
    private var isBallOnPlunger: Bool { plungerBall != nil }

    private var ballSaveNow: Bool {
        guard !ballSaveUsed else { return false }
        if let t = launchedAt { return gameTime - t <= KaijuTableLayout.ballSaveSeconds }
        return true
    }

    private func showBanner(_ text: String) {
        #if DEBUG
        rulesLab?.log(text)
        playLab?.banner(text)
        #endif
        game.banner = text
        bannerClearAt = gameTime + KaijuTableLayout.bannerSeconds
    }

    private func labEvent(_ name: String) {
        if drainReplay?.isHidden == false {
            shotCounts[name, default: 0] += 1
            if name == "grid0" || name == "grid1" || name == "grid2" {
                shotCounts["grid", default: 0] += 1
            }
        }
        #if DEBUG
        shotLab?.event(name, at: shotLabTime)
        playLab?.shot(name, now: gameTime)
        rulesLab?.log("event:" + name)
        #endif
    }

    private func labObjective(_ name: String) {
        #if DEBUG
        playLab?.objective(name, now: gameTime)
        #endif
    }

    private func sfx(_ s: KaijuSound) {
        #if DEBUG
        if playLab != nil, playLab?.isWatching != true { return }
        #endif
        sound.play(s, volume: Float(settings.soundVolume))
    }

    private func updateKickbackLamp() {
        game.kickbackLit = kickbackLit
        kickbackLamp?.fillColor = kickbackLit ? Self.cyan : SKColor(white: 0.2, alpha: 0.5)
    }

    private func updateModeStatus() {
        // Sync HUD boss/multiball telemetry
        if let boss = modes.activeBoss {
            game.activeBossName = boss.title
            game.bossHP = modes.bossHP
            game.bossMaxHP = boss.maxHP
            game.bossTimeLeft = Int(ceil(modes.bossTimeLeft))
        } else {
            game.activeBossName = nil
            game.bossHP = 0
            game.bossMaxHP = 0
            game.bossTimeLeft = 0
        }
        game.activeMultiballName = modes.activeMultiball?.rawValue

        if let mb = modes.activeMultiball {
            if mb == .omega {
                game.status = modes.omegaSniperLit ? "OMEGA SNIPER LIT · FIRE RAILGUN / CORE!" : "OMEGA PROTOCOL · \(modes.omegaJackpotsCollected)/4 JACKPOTS"
            } else {
                game.status = "\(mb.rawValue) · JACKPOT \(modes.jackpotValue.formatted())"
            }
        } else if let boss = modes.activeBoss {
            game.status = "\(boss.title) · HP \(modes.bossHP)/\(boss.maxHP) · \(Int(ceil(modes.bossTimeLeft)))s"
        } else if modes.isOmegaQualified {
            game.status = "OMEGA PROTOCOL READY · SHOOT KAIJU CORE!"
        } else if let next = modes.nextBoss {
            game.status = "NEXT: \(next.title) · LOCKS \(modes.subwayLocks)/\(modes.subwayLocksNeeded) · MECHA \(modes.mechaCharges)/\(modes.mechaChargesNeeded)"
        } else {
            game.status = "DEFEND THE CITY"
        }

        updatePlayfieldLights()
    }

    private func startAttractShow() {
        guard isBuilt, !attractShowing else { return }
        attractShowing = true
        savedGridLit = gridTargets.map(\.isLit)
        savedDefLit = defLanes.map(\.isLit)
        attractDriver.removeAllActions()

        // ~1.43 s per bottom-to-top pass (60 s × 0.7 = 42.0 exact cycles so loop wraps seamlessly)
        let sweepAction = SKAction.repeatForever(.customAction(withDuration: 60) { [weak self] _, elapsed in
            self?.stepAttractSweep(t: Double(elapsed))
        })
        attractDriver.run(sweepAction, withKey: "attractSweep")
        stepAttractSweep(t: 0)
    }

    private func stopAttractShow() {
        guard attractShowing else { return }
        attractShowing = false
        attractDriver.removeAllActions()
        lighting.clearAttractSweep()
        hexShield?.setAttractLit(nil)
        kickbackLamp?.glowWidth = 0
        updateKickbackLamp()
        bumpers.forEach { $0.setAttractLit(false) }
        if let saved = savedGridLit {
            for (i, t) in gridTargets.enumerated() where i < saved.count { t.isLit = saved[i] }
            savedGridLit = nil
        }
        if let saved = savedDefLit {
            for (i, l) in defLanes.enumerated() where i < saved.count { l.isLit = saved[i] }
            savedDefLit = nil
        }
        reactorMagnet?.updateState(charges: driftSyncCharges,
                                   driftSyncActive: game.playfieldMultiplier > 1,
                                   vortexArmed: modes.activeBoss != nil || modes.activeMultiball != nil,
                                   holdingBall: reactorBall != nil)
    }

    private func stepAttractSweep(t: Double) {
        let inBand: (CGFloat) -> Bool = { y in
            var phase = (t * 0.7 - Double(y) / 1300.0).truncatingRemainder(dividingBy: 1.0)
            if phase < 0 { phase += 1.0 }
            return phase < 0.20
        }

        hexShield?.setAttractLit(inBand(KaijuTableLayout.hexShieldPos.y))
        plastics.applyAttractSweep(inBand)

        if let kb = kickbackLamp {
            let on = inBand(kb.position.y)
            kb.fillColor = on ? Self.cyan : SKColor(white: 0.16, alpha: 0.45)
            kb.glowWidth = on ? 5.0 : 0
        }

        for b in bossBadges {
            b.setAttractLit(inBand(b.position.y))
        }

        let magnetOn = inBand(KaijuTableLayout.reactorMagnetPos.y)
        reactorMagnet?.updateState(charges: magnetOn ? 3 : 0,
                                   driftSyncActive: magnetOn,
                                   vortexArmed: false,
                                   holdingBall: false)

        for target in gridTargets {
            target.isLit = inBand(target.position.y)
        }

        for (id, insert) in shotInserts {
            if inBand(insert.position.y) {
                let color: SKColor
                switch id {
                case "kaijuCore": color = Self.crimson
                case "mechaRamp", "airstrikeOrbit": color = Self.yellow
                default: color = Self.cyan
                }
                insert.setState(.solid(color))
            } else {
                insert.setState(.off)
            }
        }

        for bumper in bumpers {
            bumper.setAttractLit(inBand(bumper.position.y))
        }

        let defOn = inBand(KaijuTableLayout.defLampY)
        for lane in defLanes {
            lane.isLit = defOn
        }

        lighting.applyAttractSweep(inBand)
    }

    private func updatePlayfieldLights() {
        guard isBuilt else { return }
        if isAttractMode {
            lighting.setMood(.attract)
            kaijuHead?.applyTheme(boss: modes.activeBoss ?? modes.nextBoss, isOmega: modes.activeMultiball == .omega)
            return
        } else if let mb = modes.activeMultiball {
            lighting.setMood(.multiball(mb))
        } else if let boss = modes.activeBoss {
            lighting.setMood(.boss(boss))
        } else {
            lighting.setMood(.normal)
        }
        kaijuHead?.applyTheme(boss: modes.activeBoss ?? modes.nextBoss, isOmega: modes.activeMultiball == .omega)
        for b in bossBadges {
            b.update(active: modes.activeBoss == b.boss, defeated: modes.defeatedBosses.contains(b.boss))
        }
        let saveLit = !isAttractMode && (ballSaveNow || gameTime < multiballSaveUntil)
        plastics.updateInserts(multiplier: game.multiplier,
                               subwayLocks: modes.subwayLocks,
                               mechaCharges: modes.mechaCharges,
                               extraBallLit: game.extraBallLit,
                               ballSaveActive: saveLit)
        let litMultiball = modes.litJackpots
        let litBoss = modes.activeBoss?.litShots ?? []
        for (id, insert) in shotInserts {
            if id == "railgunLoader" {
                if railgunBall != nil || game.extraBallLit || (modes.activeMultiball == .omega && modes.omegaSniperLit) {
                    insert.setState(.pulse(Self.cyan))
                } else {
                    insert.setState(.solid(Self.cyan.withAlphaComponent(0.45)))
                }
            } else if let mb = modes.activeMultiball {
                if mb == .omega && modes.omegaSniperLit && id == "kaijuCore" {
                    insert.setState(.pulse(Self.yellow))
                } else if litMultiball.contains(id) {
                    insert.setState(.pulse(mb == .evacuation ? Self.cyan : (mb == .mecha ? Self.yellow : Self.crimson)))
                } else if id == "kaijuCore" && modes.superJackpotLit {
                    insert.setState(.pulse(Self.yellow))
                } else {
                    insert.setState(.off)
                }
            } else if modes.isOmegaQualified && id == "kaijuCore" {
                insert.setState(.pulse(Self.crimson))
            } else if litBoss.contains(id) {
                let c = KaijuJawHead.palette(for: modes.activeBoss).accent
                insert.setState(.pulse(c))
            } else if id == "subwayRamp" || id == "mechaRamp" {
                insert.setState(.solid((id == "subwayRamp" ? Self.cyan : Self.yellow).withAlphaComponent(0.55)))
            } else {
                insert.setState(.off)
            }
        }
    }

    // MARK: - Parallel Mode Shot Routing

    private func handleMajorShot(_ shot: String, isRailgunShot: Bool, now: TimeInterval) {
        // 1. Combo check (capped at 5x so rapid ramp loops cannot inflate scores)
        if KaijuModes.majorShots.contains(shot) {
            if let last = comboLastShot, last != shot, now - comboLastAt <= Self.comboWindow {
                comboCount = min(comboCount + 1, 5)
                let pts = 15_000 * comboCount
                game.addScore(pts, source: "combo")
                showBanner("\(comboCount + 1)-WAY COMBO · \(pts.formatted())")
                labObjective("combo")
            } else if comboLastShot != shot || now - comboLastAt > Self.comboWindow {
                comboCount = 0
            }
            comboLastShot = shot
            comboLastAt = now
        }

        // 2. Omega Protocol start check (if qualified and idle)
        if modes.activeMultiball == nil, modes.isOmegaQualified, (shot == "kaijuCore" || shot == "subwayPortal") {
            modes.startOmegaProtocol()
            queueMultiballLaunch(totalBalls: 4, saveSeconds: 15, now: now)
            lighting.giOut(for: 1.4, depth: 0.68)
            lighting.flashAll(times: 4)
            bigHaptic.impactOccurred()
            sfx(.multiballStart)
            showBanner("OMEGA PROTOCOL · 4-BALL WIZARD!")
            labObjective("omegaProtocol")
            updateModeStatus()
            return
        }

        // 3. Active Multiball scoring
        if modes.activeMultiball != nil {
            switch modes.scoreMultiballShot(shot, isRailgunShot: isRailgunShot) {
            case .none: break
            case .jackpot(let pts, let label):
                game.addScore(pts, source: "jackpot")
                bigHaptic.impactOccurred()
                sfx(.jackpot)
                showBanner("\(label) \(pts.formatted())")
                labObjective("jackpot")
            case .superJackpot(let pts, let label):
                game.addScore(pts, source: "superJackpot")
                bigHaptic.impactOccurred()
                sfx(.superJackpot)
                showBanner("\(label) \(pts.formatted())")
                labObjective("superJackpot")
            case .omegaSniperLit:
                game.addScore(200_000, source: "jackpot")
                bigHaptic.impactOccurred()
                sfx(.superJackpot)
                showBanner("OMEGA SNIPER LIT · FIRE RAILGUN OR CORE!")
            case .citySaved(let pts):
                game.addScore(pts, source: "wizard")
                game.kaijuDefeated = 0
                bigHaptic.impactOccurred()
                sfx(.citySaved)
                showBanner("CITY SAVED · \(pts.formatted())!")
                KaijuComicBurst.spawn("VICTORY!", at: KaijuTableLayout.kaijuCorePos, color: Self.yellow, in: self)
                labObjective("citySaved")
            }
            // In non-Omega multiballs, allow Track A Kaiju Boss shots to stack in parallel
            if modes.activeMultiball == .omega || modes.activeBoss == nil {
                updateModeStatus()
                return
            }
        }

        // 4. Track A: Active Kaiju Boss damage
        if modes.activeBoss != nil {
            let res = modes.hitActiveBoss(shot: shot, isRailgunCrit: isRailgunShot)
            if res.hit {
                if let defeated = res.defeated {
                    game.kaijuDefeated = modes.defeatedBosses.count
                    game.addScore(defeated.defeatAward, source: "boss")
                    lighting.giOut(for: 0.9, depth: 0.62)
                    lighting.flashAll(times: 3)
                    bigHaptic.impactOccurred()
                    sfx(.bossDefeat)
                    showBanner("\(defeated.title) DEFEATED · \(defeated.defeatAward.formatted())!")
                    labObjective("kaiju\(defeated.rawValue + 1)")
                    if modes.defeatedBosses.count == 2, !extraBallGivenThisGame {
                        game.extraBallLit = true
                    }
                    if modes.isOmegaQualified {
                        showBanner("OMEGA PROTOCOL QUALIFIED · SHOOT CORE!")
                    }
                } else if let boss = modes.activeBoss {
                    game.addScore(35_000 * res.damage, source: "boss")
                    lighting.flash("kaijuCore", times: 2)
                    showBanner("\(boss.title) HIT · HP \(modes.bossHP)/\(boss.maxHP)")
                }
            }
        } else if shot == "kaijuCore" {
            if let started = modes.registerCoreSummonHit() {
                lighting.giOut(for: 0.7, depth: 0.58)
                lighting.flash("kaijuCore", times: 3)
                showBanner("\(started.title) ATTACKS!")
                sfx(.bossStart)
            }
        }

        // 5. Track B: Evacuation & Mecha Deployment progression (only when no multiball is active)
        if modes.activeMultiball == nil {
            if shot == "subwayRamp" {
                if modes.advanceEvacuation(fromTowerCollapse: false) {
                    queueMultiballLaunch(totalBalls: 2, saveSeconds: 6, now: now)
                    lighting.giOut(for: 1.0, depth: 0.62)
                    lighting.flashAll(times: 3)
                    bigHaptic.impactOccurred()
                    sfx(.multiballStart)
                    showBanner("EVACUATION 2-BALL MULTIBALL!")
                    labObjective("evacuationMB")
                } else {
                    showBanner("SUBWAY LOCK \(modes.subwayLocks)/\(modes.subwayLocksNeeded)")
                }
            } else if shot == "mechaRamp" {
                if modes.advanceMechaCharge() {
                    queueMultiballLaunch(totalBalls: 3, saveSeconds: 8, now: now)
                    lighting.giOut(for: 1.1, depth: 0.64)
                    lighting.flashAll(times: 3)
                    bigHaptic.impactOccurred()
                    sfx(.multiballStart)
                    showBanner("MECHA DEPLOYMENT 3-BALL MULTIBALL!")
                    labObjective("mechaMB")
                } else {
                    showBanner("MECHA CHARGE \(min(modes.mechaCharges, modes.mechaChargesNeeded))/\(modes.mechaChargesNeeded)")
                }
            }
        }

        updateModeStatus()
    }

    private func collectExtraBallIfLit() {
        guard game.extraBallLit, !extraBallGivenThisGame else { return }
        extraBallGivenThisGame = true
        game.extraBallLit = false
        game.ballsLeft += 1
        bigHaptic.impactOccurred()
        sfx(.superJackpot)
        showBanner("EXTRA BALL!")
        labObjective("extraBall")
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView, !isAttractMode else { return }
        #if DEBUG
        if shotLab != nil { return }
        #endif
        for touch in touches {
            let p = touch.location(in: view)
            if isBallOnPlunger,
               !activeTouches.values.contains(.plunger),
               p.x > view.bounds.width * KaijuTableLayout.plungerZoneMinX,
               p.y > view.bounds.height * KaijuTableLayout.plungerZoneMinY {
                activeTouches[touch] = .plunger
                plungerStartY = p.y
                plungerPull = 0
            } else {
                activeTouches[touch] = p.x < view.bounds.midX ? .left : .right
                nudge.swipeBegan(touch, at: p)
                if railgunBall != nil, !nudge.tilted { railgunFireQueued = true }
            }
        }
        updateFlippers()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let view = view ?? hostView else { return }
        for touch in touches {
            let p = touch.location(in: view)
            switch activeTouches[touch] {
            case .plunger:
                let dragged = (p.y - plungerStartY) * cameraRig.node.yScale
                plungerPull = min(max(dragged, 0), KaijuTableLayout.plungerMaxPull)
                plunger.position.y = KaijuTableLayout.plungerRestPosition.y - plungerPull
            case .left, .right:
                if let dir = nudge.swipeMoved(touch, to: p) { applyNudge(dir) }
            case nil:
                break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { endTouches(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { endTouches(touches) }

    private func endTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            nudge.swipeEnded(touch)
            if activeTouches.removeValue(forKey: touch) == .plunger { releasePlunger() }
        }
        updateFlippers()
    }

    private func updateFlippers() {
        var left = activeTouches.values.contains(.left) || padLeft || robotLeft
        var right = activeTouches.values.contains(.right) || padRight || robotRight
        #if DEBUG
        if rulesHold { left = true; right = true }
        #endif
        if nudge.tilted { left = false; right = false }
        if left && !leftFlipper.isPressed { rotateDefLanes(by: -1); sfx(.flipper); coachFlip(0) }
        if right && !rightFlipper.isPressed { rotateDefLanes(by: 1); sfx(.flipper); coachFlip(1); coachFlip(2) }
        leftFlipper.isPressed = left
        rightFlipper.isPressed = right
        upperFlipper?.isPressed = right
    }

    // MARK: - Improve Mode

    private func buildCoach() {
        let rest = KaijuTableLayout.flipperRestAngle
        let lower = { (pivot: CGPoint, pointsLeft: Bool, b120: [FlipCoach.Band], b60: [FlipCoach.Band]) in
            FlipCoach.Flipper(pivot: pivot, pointsLeft: pointsLeft, restAngle: rest,
                              length: KaijuTableLayout.flipperLength,
                              pivotRadius: KaijuTableLayout.flipperPivotRadius,
                              tipRadius: KaijuTableLayout.flipperTipRadius,
                              bands120: b120, bands60: b60)
        }
        let upper = FlipCoach.Flipper(pivot: KaijuTableLayout.upperFlipperPivot, pointsLeft: true, restAngle: rest,
                                      length: KaijuTableLayout.upperFlipperLength,
                                      pivotRadius: KaijuTableLayout.upperFlipperPivotRadius,
                                      tipRadius: KaijuTableLayout.upperFlipperTipRadius,
                                      bands120: KaijuCoachBands.upper120, bands60: KaijuCoachBands.upper60)
        let c = FlipCoach(flippers: [lower(KaijuTableLayout.leftFlipperPivot, false, KaijuCoachBands.left120, KaijuCoachBands.left60),
                                     lower(KaijuTableLayout.rightFlipperPivot, true, KaijuCoachBands.right120, KaijuCoachBands.right60),
                                     upper],
                          ballRadius: KaijuTableLayout.ballRadius)
        c.zPosition = 42
        c.isHidden = true
        addChild(c)
        coach = c
    }

    private func updateCoachVisibility() {
        guard let coach else { return }
        var show = settings.improveOn && !isAttractMode
        #if DEBUG
        if playLab != nil || shotLab != nil { show = false }
        #endif
        coach.isHidden = !show
        drainReplay?.isHidden = !show
    }

    private func coachRateIsSixty(_ dt: CGFloat) -> Bool {
        if (dt > 1.0 / 90) == coachSixty { coachRateStreak = 0; return coachSixty }
        coachRateStreak += 1
        if coachRateStreak >= 30 { coachSixty.toggle(); coachRateStreak = 0 }
        return coachSixty
    }

    private func litKaijuShots() -> Set<String> {
        if let mb = modes.activeMultiball {
            if mb == .omega && modes.omegaSniperLit {
                return ["kaijuCore", "railgunLoaded"]
            }
            var lit = modes.litJackpots
            if modes.superJackpotLit { lit.insert("kaijuCore") }
            return lit
        }
        if modes.isOmegaQualified {
            return ["kaijuCore"]
        }
        if let boss = modes.activeBoss {
            var lit = boss.litShots
            if game.extraBallLit || railgunBall != nil { lit.insert("railgunLoaded") }
            return lit
        }
        var lit: Set<String> = ["subwayRamp", "mechaRamp"]
        for tower in towers where !tower.isCollapsed { lit.insert(tower.id) }
        if isSubwayOpen { lit.insert("kaijuCore") }
        if !hexShield.isRaised { lit.insert("grid") }
        if game.extraBallLit || railgunBall != nil { lit.insert("railgunLoaded") }
        return lit
    }

    private func coachFlip(_ index: Int) {
        guard let coach, !coach.isHidden else { return }
        coach.flipped(flipper: index, balls: balls.filter { !$0.heldByToy && !isOnPlunger($0) }.map { $0.position })
    }

    private func rotateDefLanes(by step: Int) {
        guard defResetAt == nil, !defLanes.isEmpty else { return }
        let lit = defLanes.map { $0.isLit }
        let n = lit.count
        for (i, lane) in defLanes.enumerated() {
            lane.isLit = lit[((i - step) % n + n) % n]
        }
        skillShotLaneIndex = ((skillShotLaneIndex + step) % n + n) % n
    }

    private func applyNudge(_ direction: Nudge.Direction) {
        guard !isAttractMode, !game.isGameOver else { return }
        let free = balls.filter { !isOnPlunger($0) && !$0.heldByToy }
        let outcome = nudge.nudge(direction, at: gameTime, balls: free.compactMap { $0.physicsBody })
        Nudge.haptic(for: outcome)
        switch outcome {
        case .ignored: return
        case .nudged: cameraRig.jolt(direction.unit, strength: Nudge.joltNudge)
        case .warning:
            cameraRig.jolt(direction.unit, strength: Nudge.joltWarning)
            cameraRig.shake(strength: 4, duration: 0.3)
            showBanner("TILT WARNING")
        case .tilt:
            game.isTilted = true
            cameraRig.jolt(direction.unit, strength: Nudge.joltTilt, duration: 0.35)
            cameraRig.shake(strength: 8, duration: 0.7)
            showBanner("TILT")
            updateFlippers()
        }
    }

    private func releaseNonTouchControls() {
        for (touch, kind) in activeTouches where kind == .plunger { activeTouches.removeValue(forKey: touch) }
        padLeft = false; padRight = false; padPulling = false; padPeakPull = 0; padPullByA = false
        plungerPull = 0
        plunger?.position = KaijuTableLayout.plungerRestPosition
        if leftFlipper != nil { updateFlippers() }
    }

    private func releaseAllControls() {
        activeTouches.removeAll()
        releaseNonTouchControls()
    }

    private func releasePlunger() {
        let maxPull = KaijuTableLayout.plungerMaxPull
        let power = plungerPull < 4 ? KaijuTableLayout.tapLaunchPower : plungerPull / maxPull
        if let body = plungerBall?.physicsBody {
            let speed = KaijuTableLayout.minLaunchSpeed
                + power * (KaijuTableLayout.maxLaunchSpeed - KaijuTableLayout.minLaunchSpeed)
            body.velocity = CGVector(dx: 0, dy: speed)
        }
        plunger.run(.move(to: KaijuTableLayout.plungerRestPosition, duration: 0.04))
        plungerPull = 0
    }

    private func updateGamepad() {
        let pad = LabGamepad.shared.state
        if !pad.aDown { padAArmed = true }
        if let dir = pad.nudge { applyNudge(dir) }
        if pad.left != padLeft || pad.right != padRight {
            if (pad.left && !padLeft) || (pad.right && !padRight), railgunBall != nil, !nudge.tilted {
                railgunFireQueued = true
            }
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
            plungerPull = pull * KaijuTableLayout.plungerMaxPull
            plunger.position.y = KaijuTableLayout.plungerRestPosition.y - plungerPull
        } else if padPulling {
            padPulling = false
            let peak = padPeakPull * KaijuTableLayout.plungerMaxPull
            let byA = padPullByA
            padPeakPull = 0; padPullByA = false
            if isBallOnPlunger, !touchPlunger {
                if byA || peak >= 4 {
                    plungerPull = peak
                    releasePlunger()
                } else {
                    plungerPull = 0
                    plunger.position = KaijuTableLayout.plungerRestPosition
                }
            }
        }
    }

    // MARK: - Main Game Loop

    override func update(_ realTime: TimeInterval) {
        var step = lastRealTime.map { min(max(realTime - $0, 1.0 / 240), 1.0 / 30) } ?? 1.0 / 120
        #if DEBUG
        if let lab = playLab { step *= Double(lab.physicsSpeed) }
        #endif
        lastRealTime = realTime
        gameTime += step
        let now = gameTime
        updateCoachVisibility()

        #if DEBUG
        if shotLab != nil {
            updateShotLab(CGFloat(step))
            return
        }
        #endif
        if isAttractMode { return }

        let dt = CGFloat(step)
        lastStep = dt
        updateGamepad()
        if let coach, !coach.isHidden { coach.update(lit: litKaijuShots(), sixty: coachRateIsSixty(dt)) }
        if let drainReplay, !drainReplay.isHidden {
            drainReplay.record(balls.filter { !$0.heldByToy && !isOnPlunger($0) }.map { (id: ObjectIdentifier($0), position: $0.position) }, now: now)
        }
        #if DEBUG
        updatePlayLab(now)
        rulesLab?.update(now: now)
        #endif

        leftFlipper.step(dt: dt)
        rightFlipper.step(dt: dt)
        upperFlipper.step(dt: dt)
        handBallsToSwingingFlippers()
        railgun.step(dt: dt)
        governInlanes()
        updateGates()
        updateToyHolds(now: now, dt: dt)
        updateSpinner(dt: dt, now: now)
        updateTimers(now: now, step: step)
        updateKickback()

        // Multiball ball spawns
        if !pendingMultiballSpawns.isEmpty {
            var remaining: [(at: TimeInterval, x: CGFloat)] = []
            for item in pendingMultiballSpawns {
                if now >= item.at { spawnMultiballBall(at: item.x) } else { remaining.append(item) }
            }
            pendingMultiballSpawns = remaining
        }

        if let due = bannerClearAt, now >= due {
            bannerClearAt = nil
            game.banner = nil
        }

        var onPlunger = false
        if let served = servedBall { onPlunger = isOnPlunger(served) }
        if wasOnPlunger && !onPlunger && servedBall != nil {
            launchedAt = now
            skillShotArmedUntil = now + 5.0
            sfx(.launch)
        }
        wasOnPlunger = onPlunger

        // Drain check
        let drained = balls.filter { $0.position.y < -KaijuTableLayout.ballRadius * 3 }
        if !drained.isEmpty {
            if let drainReplay, !drainReplay.isHidden {
                drained.forEach { drainReplay.drained(ObjectIdentifier($0), at: $0.position) }
            }
            drained.forEach { removeBall($0) }
            if modes.activeMultiball != nil {
                if now < multiballSaveUntil, !nudge.tilted {
                    for _ in drained { spawnMultiballBall(at: 99) }
                    showBanner("BALL SAVED")
                    labObjective("ballSaved")
                } else if balls.count + pendingMultiballSpawns.count <= 1 {
                    modes.endMultiball()
                    multiballSaveUntil = 0
                    updateModeStatus()
                }
            }
            if balls.isEmpty, pendingMultiballSpawns.isEmpty, nextBallAt == nil {
                if ballSaveNow, !nudge.tilted {
                    ballSaveUsed = true
                    showBanner("BALL SAVED")
                    labObjective("ballSaved")
                    sfx(.ballSave)
                    bigHaptic.impactOccurred()
                    nextBallAt = now + 0.8
                } else {
                    if let drainReplay, !drainReplay.isHidden { replayCameraUntil = now + 3.0 }
                    ballSaveUsed = false
                    cameraRig.shake(strength: 4, duration: 0.3)
                    sfx(.drain)
                    _ = modes.failBossOnDrain()
                    if !nudge.tilted { awardCityDefenseBonus() }
                    game.ballsLeft = max(0, game.ballsLeft - 1)
                    if game.ballsLeft == 0 {
                        game.isGameOver = true
                    } else {
                        game.multiplier = 1
                        kickbackLit = true
                        updateKickbackLamp()
                        nextBallAt = now + 1.6
                    }
                    updateModeStatus()
                }
            }
        }

        if let due = nextBallAt, now >= due {
            nextBallAt = nil
            game.bonusText = nil
            placeBallOnPlunger()
        }

        #if DEBUG
        checkPlayLabGame(now)
        #endif

        let saveLit = ballSaveNow || now < multiballSaveUntil
        plastics.updateInserts(multiplier: game.multiplier,
                               subwayLocks: modes.subwayLocks,
                               mechaCharges: modes.mechaCharges,
                               extraBallLit: game.extraBallLit,
                               ballSaveActive: saveLit)

        let waiting = isBallOnPlunger
        if game.ballOnPlunger != waiting { game.ballOnPlunger = waiting }
    }

    private func awardCityDefenseBonus() {
        let intact = towers.filter { !$0.isCollapsed }.count
        let base = intact * 15_000 + game.kaijuHits * 5_000
        guard base > 0 else { return }
        let total = base * game.multiplier
        game.addScore(total, source: "bonus")
        game.bonusText = "CITY BONUS \(base.formatted()) × \(game.multiplier) = \(total.formatted())"
    }

    /// Floor balls within reach of a swinging-up flipper are ghosted from SpriteKit's flipper collision for that step;
    /// KaijuFlipper.solveSwing computes the exact 0.5 ms sub-stepped VPX coil impact afterwards.
    private func handBallsToSwingingFlippers() {
        guard KaijuTableLayout.flipperModel else { return }
        let r = KaijuTableLayout.ballRadius
        for ball in balls where !ball.heldByToy && !ball.isPlunging {
            for f in [leftFlipper!, rightFlipper!, upperFlipper!] where f.isSwingingUp && f.reaches(ball.position, ballRadius: r) {
                ball.flipperGhostSteps = max(ball.flipperGhostSteps, 1)
            }
        }
    }

    private func governInlanes() {
        for ball in balls where !ball.heldByToy {
            guard let body = ball.physicsBody,
                  let v = InlaneGovernor.limited(body.velocity, at: ball.position,
                                                 leftGuide: KaijuTableLayout.leftLaneGuide,
                                                 mirrorSum: KaijuTableLayout.mirrorSum) else { continue }
            body.velocity = v
        }
    }

    private func updateGates() {
        let low = KaijuTableLayout.gateLow, high = KaijuTableLayout.gateHigh
        let gx = high.x - low.x, gy = high.y - low.y
        for ball in balls where !ball.heldByToy {
            guard let body = ball.physicsBody else { continue }
            let p = ball.position
            let v = body.velocity
            if ball.isPlunging, p.y < KaijuTableLayout.plungeClearsBelowY, p.x < KaijuTableLayout.laneWallX {
                ball.isPlunging = false
            }
            let above = gx * (p.y - low.y) - gy * (p.x - low.x) > 0
            let launchSolid = above && v.dy < 0
            let orbitSolid = v.dx > 0 && !ball.isPlunging
            var mask = ball.isPlunging
                ? KaijuPhysicsCategory.plungeBallCollisions
                : (ball.flipperGhostSteps > 0 ? KaijuPhysicsCategory.ghostBallCollisions : KaijuPhysicsCategory.floorBallCollisions)
            if !launchSolid { mask &= ~KaijuPhysicsCategory.launchGate }
            if !orbitSolid { mask &= ~KaijuPhysicsCategory.orbitGate }
            body.collisionBitMask = mask
        }
    }

    private func updateTimers(now: TimeInterval, step: TimeInterval) {
        if let due = hexShieldDropAt, now >= due {
            hexShieldDropAt = nil
            hexShield.setRaised(false)
            game.hexShieldUp = false
        }
        if let due = defResetAt {
            let blinkOn = Int((due - now) * LessFlashing.blink(10)) % 2 == 0
            defLanes.forEach { $0.isLit = blinkOn }
            if now >= due {
                defResetAt = nil
                defLanes.forEach { $0.isLit = false }
            }
        }
        if let due = gridResetAt, now >= due {
            gridResetAt = nil
            gridTargets.forEach { $0.isLit = false }
        }
        if game.playfieldMultiplier > 1, now >= driftSyncUntil {
            game.playfieldMultiplier = 1
            showBanner("DRIFT SYNC ENDED")
        }
        reactorMagnet?.updateState(charges: driftSyncCharges,
                                   driftSyncActive: game.playfieldMultiplier > 1,
                                   vortexArmed: modes.activeBoss != nil || modes.activeMultiball != nil,
                                   holdingBall: reactorBall != nil)
        let bossPaused = modes.activeMultiball != nil || balls.allSatisfy { $0.heldByToy || isOnPlunger($0) }
        if let timedOut = modes.tickBoss(dt: step, paused: bossPaused) {
            showBanner("\(timedOut.title) RETREATS · RETRY NEXT!")
            updateModeStatus()
        } else if modes.activeBoss != nil {
            updateModeStatus()
        }
    }

    private func updateKickback() {
        guard kickbackLit, !nudge.tilted else { return }
        for ball in balls where !ball.heldByToy {
            guard let body = ball.physicsBody else { continue }
            let p = ball.position
            if p.x < KaijuTableLayout.kickbackMaxX, p.y < KaijuTableLayout.kickbackTriggerY, p.y > 0, body.velocity.dy < 0 {
                ball.position.x = KaijuTableLayout.kickbackLaneX
                body.velocity = CGVector(dx: 0, dy: KaijuTableLayout.kickbackSpeed)
                kickbackLit = false
                updateKickbackLamp()
                bigHaptic.impactOccurred()
                sfx(.kickback)
                showBanner("KICKBACK!")
                labObjective("kickback")
                KaijuComicBurst.spawn("KICK!", at: p, color: Self.cyan, in: self)
                return
            }
        }
    }

    // MARK: - 5 Interlocking Toys

    private func updateToyHolds(now: TimeInterval, dt: CGFloat) {
        if let ball = railgunBall {
            ball.position = railgun.position
            ball.physicsBody?.velocity = .zero
            ball.physicsBody?.angularVelocity = 0
            // PlayLab robot fires when aimed toward center/Kaiju; ShotLab scatter auto-fires quickly so loader never trips stuck detection
            #if DEBUG
            if shotLab != nil, now >= railgunAutoFireAt - 4.65 {
                railgunFireQueued = true
            }
            if playLab != nil, (abs(railgun.sweepAngle - 0.85) < 0.14 || now >= railgunAutoFireAt - 4.0) {
                railgunFireQueued = true
            }
            #endif
            if railgunFireQueued || now >= railgunAutoFireAt {
                fireRailgun(now: now)
            }
        } else {
            railgunFireQueued = false
        }

        if let ball = subwayBall {
            let dur = max(0.001, subwayArriveAt - subwayStartAt)
            let t = CGFloat(min(max((now - subwayStartAt) / dur, 0), 1))
            let u = 1 - t
            let p0 = KaijuTableLayout.subwayPortalPos
            let p1 = CGPoint(x: 135, y: 740)
            let p2 = KaijuTableLayout.railgunLoaderPos
            ball.position = CGPoint(x: u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x,
                                    y: u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y)
            ball.elevation = -24
            ball.zRotation += dt * 14
            ball.physicsBody?.velocity = .zero
            if now >= subwayArriveAt {
                ball.elevation = 0
                subwayBall = nil
                subwayStreakNode?.removeFromParent()
                subwayStreakNode = nil
                loadRailgun(ball: ball, now: now)
            }
        }

        if let ball = jawBall {
            ball.position = CGPoint(x: KaijuTableLayout.kaijuCorePos.x, y: KaijuTableLayout.kaijuCorePos.y - 12)
            ball.physicsBody?.velocity = .zero
            ball.physicsBody?.angularVelocity = 0
            if now >= jawReleaseAt {
                jawBall = nil
                kaijuHead.setJawOpen(false)
                jawCooldownUntil = now + KaijuTableLayout.kaijuJawCooldown
                ball.heldByToy = false
                ball.isRailgunShot = false
                ball.physicsBody?.affectedByGravity = true
                ball.physicsBody?.isDynamic = true
                let vx = jawEjectSign * 95
                let vy: CGFloat = -200
                jawEjectSign = -jawEjectSign
                ball.position = CGPoint(x: KaijuTableLayout.kaijuCorePos.x + (vx > 0 ? 18 : -18),
                                        y: KaijuTableLayout.kaijuCorePos.y - 34)
                ball.previousPosition = ball.position
                ball.physicsBody?.velocity = CGVector(dx: vx, dy: vy)
                sfx(.launch)
            }
        }

        if !rampTransits.isEmpty {
            var remaining: [RampTransit] = []
            for item in rampTransits {
                if now >= item.arriveAt {
                    item.ball.heldByToy = false
                    item.ball.elevation = 0
                    item.ball.isHidden = false
                    item.ball.position = item.exit
                    item.ball.previousPosition = item.exit
                    item.ball.physicsBody?.isDynamic = true
                    item.ball.physicsBody?.affectedByGravity = true
                    let exitVel = item.exit.y > 480 ? CGVector(dx: -10, dy: -70) : CGVector(dx: 0, dy: -120)
                    item.ball.physicsBody?.velocity = exitVel
                } else {
                    let dur = max(0.001, item.arriveAt - item.startAt)
                    let t = CGFloat(min(max((now - item.startAt) / dur, 0), 1))
                    let u = 1 - t
                    let x = u * u * item.mouth.x + 2 * u * t * item.ctrl.x + t * t * item.exit.x
                    let y = u * u * item.mouth.y + 2 * u * t * item.ctrl.y + t * t * item.exit.y
                    var z = 2.0 + 42.0 * sin(min(1.0, t * 1.15) * .pi * 0.65)
                    if t > 0.72 {
                        z = max(10.0, z * (1.0 - (t - 0.72) * 1.4))
                    }
                    item.ball.position = CGPoint(x: x, y: y)
                    item.ball.elevation = z
                    item.ball.zRotation += dt * (item.ctrl.x < item.mouth.x ? 12 : -12)
                    item.ball.physicsBody?.velocity = .zero
                    remaining.append(item)
                }
            }
            rampTransits = remaining
        }

        if let ball = reactorBall {
            let c = KaijuTableLayout.reactorMagnetPos
            let dur = max(0.001, reactorReleaseAt - reactorStartAt)
            let t = CGFloat(min(max((now - reactorStartAt) / dur, 0), 1))
            let angle = t * .pi * 5.2
            let rad = 10 * (1 - t * 0.65)
            ball.position = CGPoint(x: c.x + cos(angle) * rad, y: c.y + sin(angle) * rad)
            ball.physicsBody?.velocity = .zero
            ball.physicsBody?.angularVelocity = 0
            if now >= reactorReleaseAt {
                reactorBall = nil
                reactorCooldownUntil = now + KaijuTableLayout.reactorCooldown
                ball.heldByToy = false
                ball.physicsBody?.affectedByGravity = true
                ball.physicsBody?.isDynamic = true
                let slingAngles: [CGFloat] = [0.42, 2.72, 1.05, 2.09]
                let ang = slingAngles[reactorSlingIndex % slingAngles.count]
                reactorSlingIndex += 1
                let s = KaijuTableLayout.reactorSlingSpeed
                ball.position = CGPoint(x: c.x + cos(ang) * 16, y: c.y + sin(ang) * 16)
                ball.previousPosition = ball.position
                ball.physicsBody?.velocity = CGVector(dx: cos(ang) * s, dy: sin(ang) * s)
                sfx(.railgunFire)
                Effects.burst(in: self, at: c, color: Self.crimson, count: 14, speed: 260, lifetime: 0.3)
            }
        }

        for ball in balls where !ball.heldByToy && !isOnPlunger(ball) {
            let p = ball.position
            if isSubwayOpen, subwayBall == nil,
               hypot(p.x - KaijuTableLayout.subwayPortalPos.x, p.y - KaijuTableLayout.subwayPortalPos.y) <= KaijuTableLayout.subwayCaptureRadius {
                captureSubway(ball: ball, now: now)
                continue
            }
            if railgunBall == nil, now >= railgunCooldownUntil,
               hypot(p.x - KaijuTableLayout.railgunLoaderPos.x, p.y - KaijuTableLayout.railgunLoaderPos.y) <= KaijuTableLayout.railgunCaptureRadius {
                loadRailgun(ball: ball, now: now)
                continue
            }
            var allowReactor = true
            #if DEBUG
            if shotLab != nil { allowReactor = false }
            #endif
            if allowReactor {
                let rp = KaijuTableLayout.reactorMagnetPos
                if hypot(p.x - rp.x, p.y - rp.y) <= KaijuTableLayout.reactorCaptureRadius {
                    let vortexArmed = (modes.activeBoss != nil || modes.activeMultiball != nil)
                    if vortexArmed, reactorBall == nil, now >= reactorCooldownUntil {
                        captureReactorVortex(ball: ball, now: now)
                        continue
                    } else if now >= reactorPassCooldownUntil {
                        advanceDriftSync(now: now, showProgressBanner: true)
                    }
                }
            }
        }
    }

    private func captureSubway(ball: KaijuBall, now: TimeInterval) {
        subwayBall = ball
        subwayStartAt = now
        subwayArriveAt = now + KaijuTableLayout.subwayTransitSeconds
        ball.heldByToy = true
        ball.elevation = -24
        ball.isRailgunShot = false
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.isDynamic = false

        game.addScore(15_000 * game.multiplier, source: "subway")
        labEvent("subwayPortal")
        sfx(.subwayWhoosh)
        hitHaptic.impactOccurred()
        collectExtraBallIfLit()
        showBanner("SUBWAY TUNNEL → RAILGUN!")
        KaijuComicBurst.spawn("WHOOSH!", at: KaijuTableLayout.subwayPortalPos, color: Self.cyan, in: self)
        handleMajorShot("subwayPortal", isRailgunShot: false, now: now)

        let streak = SKShapeNode(circleOfRadius: 11)
        streak.fillColor = Self.cyan.withAlphaComponent(0.35)
        streak.strokeColor = .clear
        streak.glowWidth = 6.0
        streak.blendMode = .add
        streak.position = KaijuTableLayout.subwayPortalPos
        streak.zPosition = -17.6
        addChild(streak)
        let path = CGMutablePath()
        path.move(to: KaijuTableLayout.subwayPortalPos)
        path.addQuadCurve(to: KaijuTableLayout.railgunLoaderPos, control: CGPoint(x: 135, y: 740))
        streak.run(.follow(path, asOffset: false, orientToPath: false, duration: KaijuTableLayout.subwayTransitSeconds))
        subwayStreakNode = streak
    }

    private func loadRailgun(ball: KaijuBall, now: TimeInterval) {
        let scoredPlasmaCombo = checkPlasmaCrossCombo(ball: ball, targetName: "RAILGUN", at: railgun.position, now: now)
        railgunBall = ball
        railgunFireQueued = false
        railgunAutoFireAt = now + KaijuTableLayout.railgunAutoFireSeconds
        ball.heldByToy = true
        ball.isRailgunShot = false
        ball.position = railgun.position
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.isDynamic = false

        railgun.isLoaded = true
        game.railgunLoaded = true
        labEvent("railgunLoaded")
        sfx(.railgunLoad)
        collectExtraBallIfLit()
        if !scoredPlasmaCombo { showBanner("RAILGUN LOADED · FIRE!") }
    }

    private func fireRailgun(now: TimeInterval) {
        guard let ball = railgunBall else { return }
        railgunBall = nil
        railgunFireQueued = false
        railgunCooldownUntil = now + KaijuTableLayout.railgunCooldown
        railgun.isLoaded = false
        game.railgunLoaded = false

        let muzzle = railgun.muzzleWorldPosition
        let vel = railgun.fireVelocity
        ball.heldByToy = false
        ball.isRailgunShot = true
        ball.position = muzzle
        ball.previousPosition = muzzle
        ball.physicsBody?.isDynamic = true
        ball.physicsBody?.affectedByGravity = true
        ball.physicsBody?.velocity = vel

        railgun.triggerRecoil()
        modes.registerRailgunFire()
        game.addScore(10_000 * game.multiplier, source: "railgun")
        labEvent("railgunFire")
        labObjective("railgunFire")
        lighting.flash("railgun", times: 2)
        lighting.pulseRailgunLight()
        sfx(.railgunFire)
        bigHaptic.impactOccurred()
        cameraRig.shake(strength: 5, duration: 0.25)
        showBanner("RAILGUN FIRE!")
        KaijuComicBurst.spawn("BLAM!", at: muzzle, color: Self.cyan, in: self)
        Effects.burst(in: self, at: muzzle, color: Self.cyan, count: 18, speed: 320, lifetime: 0.35)
        if modes.activeMultiball != nil {
            handleMajorShot("railgunFire", isRailgunShot: true, now: now)
        }
    }

    private func captureKaijuJaw(ball: KaijuBall, now: TimeInterval) {
        guard jawBall == nil, now >= jawCooldownUntil else { return }
        let isCrit = ball.isRailgunShot
        jawBall = ball
        jawReleaseAt = now + KaijuTableLayout.kaijuJawHoldSeconds
        ball.heldByToy = true
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.isDynamic = false

        game.kaijuHits += isCrit ? 2 : 1
        let pts = (isCrit ? 50_000 : 25_000) * game.multiplier
        game.addScore(pts, source: "kaijuCore")
        labEvent("kaijuCore")
        kaijuHead.setJawOpen(true)
        kaijuHead.pulseRoar()
        lighting.flash("kaijuCore", times: 2)
        lighting.pulseCoreLight(r: isCrit ? 0.25 : 1.0, g: isCrit ? 0.95 : 0.34, b: isCrit ? 1.0 : 0.22)
        sfx(.kaijuRoar)
        bigHaptic.impactOccurred()
        cameraRig.shake(strength: isCrit ? 7 : 4, duration: 0.35)
        showBanner(isCrit ? "RAILGUN CRIT! KAIJU HIT ×2" : "KAIJU JAW LOCK!")
        KaijuComicBurst.spawn(isCrit ? "CRIT!!" : "ROOOAAR!",
                              at: CGPoint(x: KaijuTableLayout.kaijuCorePos.x, y: KaijuTableLayout.kaijuCorePos.y + 24),
                              color: isCrit ? Self.cyan : Self.yellow, in: self)
        handleMajorShot("kaijuCore", isRailgunShot: isCrit, now: now)
    }

    private func captureReactorVortex(ball: KaijuBall, now: TimeInterval) {
        reactorBall = ball
        reactorStartAt = now
        reactorReleaseAt = now + KaijuTableLayout.reactorHoldSeconds
        ball.heldByToy = true
        ball.isRailgunShot = false
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.isDynamic = false

        game.addScore(12_500 * game.multiplier, source: "reactor")
        labEvent("reactorVortex")
        sfx(.railgunLoad)
        bigHaptic.impactOccurred()
        lighting.flash("kaijuCore", times: 1)
        showBanner("BREACH VORTEX!")
        KaijuComicBurst.spawn("VORTEX!", at: KaijuTableLayout.reactorMagnetPos, color: Self.crimson, in: self)
    }

    private func advanceDriftSync(now: TimeInterval, showProgressBanner: Bool) {
        reactorPassCooldownUntil = now + 1.1
        game.addScore(5_000 * game.multiplier, source: "reactor")
        sfx(.lane)
        hitHaptic.impactOccurred(intensity: 0.5)
        guard game.playfieldMultiplier == 1 else { return }
        driftSyncCharges += 1
        if driftSyncCharges >= 3 {
            driftSyncCharges = 0
            game.playfieldMultiplier = 2
            driftSyncUntil = now + KaijuTableLayout.driftSyncSeconds
            bigHaptic.impactOccurred()
            sfx(.lanesComplete)
            lighting.playSweep(fromBottom: true)
            showBanner("DRIFT SYNC! 2X PLAYFIELD (20s)")
            KaijuComicBurst.spawn("2X SYNC!", at: KaijuTableLayout.reactorMagnetPos, color: Self.yellow, in: self)
        } else if showProgressBanner {
            showBanner("DRIFT SYNC \(driftSyncCharges)/3")
        }
    }

    @discardableResult
    private func checkPlasmaCrossCombo(ball: KaijuBall, targetName: String, at point: CGPoint, now: TimeInterval) -> Bool {
        guard now <= ball.upperFlipperShotUntil else { return false }
        ball.upperFlipperShotUntil = 0
        let pts = 50_000 * game.multiplier
        game.addScore(pts, source: "plasmaLoop")
        labEvent("plasmaLoop")
        bigHaptic.impactOccurred()
        sfx(.superJackpot)
        lighting.flash("railgun", times: 2)
        showBanner("PLASMA CROSS-SHOT! \(targetName) · +\(pts.formatted())")
        KaijuComicBurst.spawn("PLASMA LOOP!", at: point, color: Self.cyan, in: self)
        if game.playfieldMultiplier == 1 {
            advanceDriftSync(now: now, showProgressBanner: false)
        }
        return true
    }

    private func updateSpinner(dt: CGFloat, now: TimeInterval) {
        guard spinnerSpeed > 0.2 else { spinnerSpeed = 0; return }
        let prevTurns = Int(spinnerAngle / .pi)
        spinnerAngle += spinnerSpeed * dt
        spinnerSpeed *= max(0, 1 - 1.6 * dt)
        spinnerBlade.yScale = max(0.18, abs(cos(spinnerAngle)))
        let newTurns = Int(spinnerAngle / .pi)
        let spins = newTurns - prevTurns
        if spins > 0 {
            game.addScore(1_000 * spins * game.multiplier, source: "spinner")
            if now - lastSpinSound > 0.05 {
                lastSpinSound = now
                sfx(.spinner)
            }
        }
    }

    // MARK: - Post-Physics Line Switches

    override func didSimulatePhysics() {
        let now = tableNow
        for ball in balls where !ball.heldByToy {
            guard let body = ball.physicsBody else { continue }
            if ball.flipperGhostSteps > 0 { ball.flipperGhostSteps -= 1 }
            let r = KaijuTableLayout.ballRadius
            if KaijuTableLayout.flipperModel {
                if !ball.isPlunging {
                    leftFlipper.solveSwing(ball, ballRadius: r)
                    rightFlipper.solveSwing(ball, ballRadius: r)
                    if upperFlipper.solveSwing(ball, ballRadius: r) {
                        ball.upperFlipperShotUntil = now + KaijuTableLayout.plasmaComboWindow
                    }
                }
            } else {
                leftFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                rightFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
                upperFlipper.flipAssist(body, ballAt: ball.position, ballRadius: r)
            }
            ball.clampSpeed()

            let p0 = ball.previousPosition
            let p = ball.position

            if p.x > 496 && p.x < KaijuTableLayout.laneWallX,
               KaijuTableLayout.airstrikeSpinnerSwitch.crossing(from: p0, to: p) != .none {
                let speed = hypot(body.velocity.dx, body.velocity.dy)
                spinnerSpeed = max(spinnerSpeed, speed * 0.045)
                labEvent("airstrikeSpinner")
            }

            if p.x < 72 {
                switch KaijuTableLayout.leftOrbitArm.crossing(from: p0, to: p) {
                case .forward: ball.armedOrbit = "harborOrbit"; ball.armedOrbitAt = now
                case .backward: if ball.armedOrbit == "harborOrbit" { ball.armedOrbit = nil }
                case .none: break
                }
            }
            if p.x > 496 && p.x < KaijuTableLayout.laneWallX {
                switch KaijuTableLayout.rightOrbitArm.crossing(from: p0, to: p) {
                case .forward: ball.armedOrbit = "airstrikeOrbit"; ball.armedOrbitAt = now
                case .backward: if ball.armedOrbit == "airstrikeOrbit" { ball.armedOrbit = nil }
                case .none: break
                }
            }
            switch KaijuTableLayout.orbitMade.crossing(from: p0, to: p) {
            case .forward where ball.armedOrbit == "harborOrbit" && now - ball.armedOrbitAt < KaijuTableLayout.orbitMadeWithin:
                ball.armedOrbit = nil
                ball.isRailgunShot = false
                game.addScore(15_000 * game.multiplier, source: "orbit")
                labEvent("harborOrbit")
                sfx(.orbit)
                showBanner("HARBOR ORBIT!")
                handleMajorShot("harborOrbit", isRailgunShot: false, now: now)
            case .backward where ball.armedOrbit == "airstrikeOrbit" && now - ball.armedOrbitAt < KaijuTableLayout.orbitMadeWithin:
                ball.armedOrbit = nil
                ball.isRailgunShot = false
                game.addScore(15_000 * game.multiplier, source: "orbit")
                labEvent("airstrikeOrbit")
                sfx(.orbit)
                showBanner("AIRSTRIKE ORBIT!")
                handleMajorShot("airstrikeOrbit", isRailgunShot: false, now: now)
            default:
                break
            }

            if max(body.velocity.dy, ball.previousVelocity.dy) > 520 {
                if KaijuTableLayout.subwayRampSensor.crossing(from: p0, to: p) == .forward,
                   abs(p.x - KaijuTableLayout.subwayRampMouth.x) < 30 {
                    startRampTransit(ball: ball, mouth: KaijuTableLayout.subwayRampMouth, ctrl: CGPoint(x: 64, y: 840),
                                     exit: KaijuTableLayout.subwayRampExit, event: "subwayRamp", banner: "SUBWAY RAMP!", now: now)
                } else if KaijuTableLayout.mechaRampSensor.crossing(from: p0, to: p) == .forward,
                          abs(p.x - KaijuTableLayout.mechaRampMouth.x) < 30 {
                    startRampTransit(ball: ball, mouth: KaijuTableLayout.mechaRampMouth, ctrl: CGPoint(x: 504, y: 840),
                                     exit: KaijuTableLayout.mechaRampExit, event: "mechaRamp", banner: "MECHA RAMP!", now: now)
                }
            }

            ball.previousPosition = p
            ball.previousVelocity = body.velocity
        }
    }

    private func startRampTransit(ball: KaijuBall, mouth: CGPoint, ctrl: CGPoint, exit: CGPoint, event: String, banner: String, now: TimeInterval) {
        ball.heldByToy = true
        ball.isRailgunShot = false
        ball.elevation = 2
        ball.physicsBody?.isDynamic = false
        ball.physicsBody?.affectedByGravity = false
        ball.physicsBody?.velocity = .zero
        rampTransits.append(RampTransit(ball: ball, mouth: mouth, ctrl: ctrl, exit: exit,
                                        startAt: now, arriveAt: now + KaijuTableLayout.rampReturnTransit))
        game.addScore(20_000 * game.multiplier, source: "ramp")
        labEvent(event)
        lighting.flash(event, times: 1)
        sfx(.ramp)
        hitHaptic.impactOccurred()
        let scoredPlasmaCombo = (event == "subwayRamp")
            && checkPlasmaCrossCombo(ball: ball, targetName: "SUBWAY RAMP", at: mouth, now: now)
        if !scoredPlasmaCombo { showBanner(banner) }
        handleMajorShot(event, isRailgunShot: false, now: now)
    }

    override func didFinishUpdate() {
        guard isBuilt, !isPaused else { return }
        cameraRig.update(viewSize: size, ball: focusBall, mode: effectiveCameraMode, dt: lastStep)
        let camPos = cameraRig.node.position
        parallax.update(camera: camPos)
        for ball in balls {
            let h: CGFloat = ball.elevation < 0
                ? max(-28, ball.elevation)
                : (KaijuTableLayout.ballRadius + ball.elevation)
            ball.parallaxShift = parallax.shift(at: ball.position, height: h, camera: camPos)
            ball.updateLook()
        }
        #if DEBUG
        placeBuildTag()
        #endif
    }

    private var tableNow: TimeInterval {
        #if DEBUG
        if shotLab != nil { return shotLabTime }
        #endif
        return gameTime
    }

    // MARK: - Contacts

    fileprivate func handleContact(_ contact: SKPhysicsContact) {
        let a = contact.bodyA, b = contact.bodyB
        let ballBody: SKPhysicsBody, other: SKPhysicsBody
        let ballMask = KaijuPhysicsCategory.ball | KaijuPhysicsCategory.plungeBall | KaijuPhysicsCategory.ghostBall
        if (a.categoryBitMask & ballMask) != 0 {
            ballBody = a; other = b
        } else if (b.categoryBitMask & ballMask) != 0 {
            ballBody = b; other = a
        } else {
            return
        }
        guard let ball = ballBody.node as? KaijuBall, !ball.heldByToy, let node = other.node else { return }
        let now = tableNow

        switch other.categoryBitMask {
        case KaijuPhysicsCategory.sling:
            if let sling = node.parent as? KaijuSlingshot, sling.kick(ball: ball, now: now) {
                ball.isRailgunShot = false
                labEvent("sling")
                lighting.flash(sling.isLeft ? "leftSling" : "rightSling", times: 1, peak: 0.55)
                game.addScore(1_500 * game.multiplier, source: "sling")
                hitHaptic.impactOccurred(intensity: 0.6)
                sfx(.sling)
            }

        case KaijuPhysicsCategory.bumper:
            if let bumper = node as? KaijuBumper, bumper.kick(ball: ball, now: now) {
                ball.isRailgunShot = false
                labEvent("bumper")
                game.addScore(2_500 * game.multiplier, source: "bumper")
                hitHaptic.impactOccurred(intensity: 0.75)
                sfx(.bumper)
            }

        case KaijuPhysicsCategory.rollover:
            if let lane = node as? KaijuRollover, lane.canTrigger(now: now), defResetAt == nil {
                labEvent(lane.id)
                let laneIndex = defLanes.firstIndex(where: { $0 === lane }) ?? -1
                if now <= skillShotArmedUntil, laneIndex == skillShotLaneIndex {
                    skillShotArmedUntil = 0
                    game.multiplier = min(6, game.multiplier + 1)
                    game.addScore(25_000, source: "skillShot")
                    lighting.playSweep(fromBottom: true)
                    bigHaptic.impactOccurred()
                    sfx(.skillShot)
                    showBanner("SKILL SHOT! · 25,000 · \(game.multiplier)X")
                    labObjective("skillShot")
                }
                if !lane.isLit {
                    lane.isLit = true
                    game.addScore(5_000 * game.multiplier, source: "lane")
                    sfx(.lane)
                    if defLanes.allSatisfy({ $0.isLit }) {
                        game.multiplier = min(6, game.multiplier + 1)
                        game.addScore(15_000, source: "lane")
                        defResetAt = now + 0.6
                        bigHaptic.impactOccurred()
                        sfx(.lanesComplete)
                        showBanner("D-E-F COMPLETE · \(game.multiplier)X")
                    }
                } else {
                    game.addScore(1_500 * game.multiplier, source: "lane")
                }
            }

        case KaijuPhysicsCategory.tower:
            if let tower = node as? KaijuTower {
                let wasRailgun = ball.isRailgunShot
                let result = tower.takeHit(instantCollapse: wasRailgun, now: now)
                if result.accepted {
                    ball.isRailgunShot = false
                    labEvent(tower.id)
                    hitHaptic.impactOccurred()
                    sfx(result.collapsedNow ? .towerCollapse : .towerHit)
                    if result.collapsedNow {
                        game.intactTowers = towers.filter { !$0.isCollapsed }.count
                        game.addScore((wasRailgun ? 40_000 : 25_000) * game.multiplier, source: "tower")
                        lighting.playSweep(fromBottom: false)
                        bigHaptic.impactOccurred()
                        cameraRig.shake(strength: 6, duration: 0.35)
                        Effects.burst(in: self, at: tower.position, color: Self.yellow, count: 24, speed: 260, lifetime: 0.5)
                        KaijuComicBurst.spawn("BOOM!", at: tower.position, color: Self.crimson, in: self)
                        labObjective("towerCollapse")
                        if tower.id == "towerC" {
                            updateSubwayVisual()
                            showBanner("\(tower.displayName) COLLAPSED · SUBWAY OPEN!")
                        } else {
                            showBanner(wasRailgun ? "RAILGUN SMASH! \(tower.displayName)" : "\(tower.displayName) COLLAPSED!")
                        }
                        // Track A trigger: collapsing a tower summons the next Kaiju (stacks with Evacuation/Mecha multiball)
                        if modes.activeBoss == nil, modes.activeMultiball != .omega, !modes.isOmegaQualified,
                           let started = modes.startNextBoss() {
                            showBanner("\(started.title) ATTACKS!")
                            sfx(.bossStart)
                        }
                        // Track B trigger: 2 collapsed towers launch Evacuation 2-Ball Multiball
                        if modes.advanceEvacuation(fromTowerCollapse: true) {
                            queueMultiballLaunch(totalBalls: 2, saveSeconds: 6, now: now)
                            sfx(.multiballStart)
                            showBanner("EVACUATION 2-BALL MULTIBALL!")
                            labObjective("evacuationMB")
                        }
                        updateModeStatus()
                    } else {
                        game.addScore(7_500 * game.multiplier, source: "tower")
                        KaijuComicBurst.spawn("KRAAK!", at: tower.position, color: Self.yellow, in: self)
                        showBanner("\(tower.displayName) · HP \(tower.hp)")
                    }
                }
            }

        case KaijuPhysicsCategory.gridTarget:
            if let target = node as? KaijuGridTarget, target.registerHit(now: now), gridResetAt == nil {
                ball.isRailgunShot = false
                labEvent("grid\(target.index)")
                game.addScore(5_000 * game.multiplier, source: "grid")
                hitHaptic.impactOccurred(intensity: 0.6)
                sfx(.standup)
                if gridTargets.allSatisfy({ $0.isLit }) {
                    gridResetAt = now + 0.8
                    hexShield.setRaised(true)
                    game.hexShieldUp = true
                    kickbackLit = true
                    updateKickbackLamp()
                    var rebuilt = false
                    if let fallen = towers.first(where: { $0.isCollapsed }) {
                        fallen.rebuild()
                        game.intactTowers = towers.filter { !$0.isCollapsed }.count
                        updateSubwayVisual()
                        rebuilt = true
                    }
                    game.addScore(20_000 * game.multiplier, source: "grid")
                    bigHaptic.impactOccurred()
                    sfx(.hexShieldUp)
                    showBanner(rebuilt ? "POWER GRID FULL · HEX-SHIELD UP · TOWER REBUILT!" : "POWER GRID FULL · HEX-SHIELD UP!")
                    labObjective("hexShieldUp")
                    KaijuComicBurst.spawn("SHIELD!", at: KaijuTableLayout.hexShieldPos, color: Self.cyan, in: self)
                }
            }

        case KaijuPhysicsCategory.kaijuCore:
            captureKaijuJaw(ball: ball, now: now)

        case KaijuPhysicsCategory.hexShield:
            if hexShield.isRaised, hexShieldDropAt == nil {
                hexShieldDropAt = now + KaijuTableLayout.hexShieldDropDelay
                labEvent("hexShieldSave")
                game.addScore(10_000 * game.multiplier, source: "save")
                bigHaptic.impactOccurred()
                sfx(.hexShieldSave)
                showBanner("HEX-SHIELD SAVE!")
                KaijuComicBurst.spawn("ZAP!", at: KaijuTableLayout.hexShieldPos, color: Self.cyan, in: self)
            }

        default:
            break
        }
    }
}

extension KaijuTableScene: SKPhysicsContactDelegate {
    nonisolated func didBegin(_ contact: SKPhysicsContact) {
        MainActor.assumeIsolated { handleContact(contact) }
    }
}

// MARK: - Shot Lab, Play Lab & Rules Lab (DEBUG)

#if DEBUG
extension KaijuTableScene {
    func debugStartShotLab() {
        stopPlayLab(saving: true)
        isAttractMode = false
        removeAllBalls()
        shotLabTime = 0
        shotLab = ShotLab(host: self)
        refreshCamera()
    }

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
        handBallsToSwingingFlippers()
        railgun.step(dt: dt)
        governInlanes()
        updateGates()
        updateToyHolds(now: now, dt: dt)
        updateSpinner(dt: dt, now: now)
        updateTimers(now: now, step: TimeInterval(dt))
        if lab.update(now: now) {
            game.banner = lab.progressText
        } else {
            let saved = lab.save(now: now)
            shotLab = nil
            physicsWorld.speed = 1
            shotLabResetTable()
            game.banner = "SHOT LAB DONE · \(lab.trials.count) TRIALS · \(saved)"
            ShotLab.quitIfLaunchedForLab()
        }
    }
}

extension KaijuTableScene: ShotLabHost {
    var shotLabTableName: String { "Kaiju" }

    var shotLabMajorEvents: Set<String> {
        ["harborOrbit", "subwayRamp", "towerL", "towerC", "towerR", "subwayPortal",
         "kaijuCore", "mechaRamp", "airstrikeOrbit", "railgunLoaded", "grid0", "grid1", "grid2"]
    }

    /// Real -6.0 gravity rolls the cradled ball more slowly down the flipper; match CHOMP!'s 0.20..0.85 s sweep.
    var shotLabCradleDelays: ClosedRange<Double> { 0.20...0.85 }

    var shotLabFlippers: [ShotLab.FlipperSpec] {
        let up = KaijuTableLayout.flipperTravel - KaijuTableLayout.flipperRestAngle
        let along: CGFloat = 40, above: CGFloat = KaijuTableLayout.ballRadius + 5
        let l = KaijuTableLayout.leftFlipperPivot
        let left = CGPoint(x: l.x + along * cos(up) - above * sin(up), y: l.y + along * sin(up) + above * cos(up))
        let right = CGPoint(x: KaijuTableLayout.mirrorSum - left.x, y: left.y)
        let ix = KaijuTableLayout.laneGuideX + 25, iy = KaijuTableLayout.laneGuideTop + 10
        let r = KaijuTableLayout.rightFlipperPivot
        return [
            ShotLab.FlipperSpec(name: "left", pivot: l, cradle: left,
                                starts: ShotLab.lowerStarts(pivot: l, pointsLeft: false, inlaneX: ix, inlaneTopY: iy)),
            ShotLab.FlipperSpec(name: "right", pivot: r, cradle: right,
                                starts: ShotLab.lowerStarts(pivot: r, pointsLeft: true, inlaneX: KaijuTableLayout.mirrorSum - ix, inlaneTopY: iy)),
        ]
    }

    func shotLabSetFlipper(_ index: Int, pressed: Bool) {
        if index == 0 { leftFlipper.isPressed = pressed } else { rightFlipper.isPressed = pressed }
    }

    func shotLabPlaceBall(at point: CGPoint) {
        let ball = KaijuBall()
        ball.position = point
        ball.previousPosition = point
        ball.isPlunging = false
        addChild(ball)
        balls.append(ball)
    }

    func shotLabPlaceBall(at point: CGPoint, velocity: CGVector) {
        shotLabPlaceBall(at: point)
        balls.last?.physicsBody?.velocity = velocity
    }

    func shotLabResetTable() {
        removeAllBalls()
        modes.reset()
        resetToys()
        kickbackLit = false
        updateKickbackLamp()
    }

    func shotLabValidScatterDrop(_ point: CGPoint) -> Bool {
        if point.x >= KaijuTableLayout.laneWallX - KaijuTableLayout.ballRadius { return false }
        if point.y < 140 { return false }
        let slings: [[CGPoint]] = [KaijuTableLayout.leftSling, KaijuTableLayout.rightSling].map { [$0.top, $0.corner, $0.tip] }
        let solids: [[CGPoint]] = slings + [KaijuTableLayout.railgunSolid, KaijuTableLayout.gridSolid,
                                            KaijuTableLayout.upperFlipperGuide,
                                            KaijuTableLayout.subwayRampLowU, KaijuTableLayout.mechaRampLowU]
        for poly in solids where poly.count > 2 {
            var inside = false
            var j = poly.count - 1
            for i in 0..<poly.count {
                let a = poly[i], b = poly[j]
                if (a.y > point.y) != (b.y > point.y),
                   point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                j = i
            }
            if inside { return false }
        }
        return true
    }

    var shotLabProbes: [ShotLab.Probe] {
        [ShotLab.Probe(name: "midLine", y: 600),
         ShotLab.Probe(name: "skyline", y: 800)]
    }

    var shotLabBall: (position: CGPoint, velocity: CGVector)? {
        guard let ball = balls.first else { return nil }
        return (ball.position, ball.physicsBody?.velocity ?? .zero)
    }
}

// MARK: - PlayLabHost

extension KaijuTableScene: PlayLabHost {
    var playLabTableName: String { "Kaiju" }
    var playLabBallRadius: CGFloat { KaijuTableLayout.ballRadius }
    var playLabVariantCount: Int { 1 }

    var playLabObjectives: [PlayObjective] {
        [
            PlayObjective(name: "skillShot", text: "Plunge D-E-F Skill Shot"),
            PlayObjective(name: "towerCollapse", text: "Collapse a city skyscraper"),
            PlayObjective(name: "railgunFire", text: "Load and fire the Sweeping Railgun"),
            PlayObjective(name: "hexShieldUp", text: "Complete Power Grid to raise Hex-Shield"),
            PlayObjective(name: "evacuationMB", text: "Start Evacuation 2-Ball Multiball"),
            PlayObjective(name: "kaiju1", text: "Defeat Tidebreaker (Kaiju 1)"),
            PlayObjective(name: "kaiju2", text: "Defeat Voltjaw (Kaiju 2)"),
            PlayObjective(name: "mechaMB", text: "Start Mecha Deployment 3-Ball Multiball"),
            PlayObjective(name: "kaiju3", text: "Defeat Apex Rex (Kaiju 3)"),
            PlayObjective(name: "omegaProtocol", text: "Start Omega Protocol 4-Ball Wizard Mode"),
            PlayObjective(name: "citySaved", text: "Complete Omega Protocol (CITY SAVED)"),
            PlayObjective(name: "jackpot", text: "Score a Multiball Jackpot"),
            PlayObjective(name: "superJackpot", text: "Score a Super Jackpot"),
            PlayObjective(name: "combo", text: "Link a 2-way+ shot combo"),
            PlayObjective(name: "extraBall", text: "Collect Extra Ball"),
            PlayObjective(name: "kickback", text: "Left outlane Kickback save"),
            PlayObjective(name: "ballSaved", text: "Ball Save return"),
        ]
    }

    /// Real-scale CHOMP! resting cradle (186, 252) / (382, 252) with measured T12 M4 v2 Shot Lab delays.
    var playLabFlippers: [PlayRobotFlipper] {
        let specs = shotLabFlippers
        let rest = KaijuTableLayout.flipperRestAngle
        let rightRest = CGPoint(x: 382, y: 252)
        let leftRest = CGPoint(x: KaijuTableLayout.mirrorSum - rightRest.x, y: rightRest.y)
        let leftShots: [(name: String, delay: Double)] = [
            ("kaijuCore", 0.250),
            ("towerC", 0.350),
            ("towerR", 0.475),
            ("mechaRamp", 0.504),
            ("airstrikeOrbit", 0.542),
            ("grid2", 0.558),
            ("grid1", 0.567),
            ("grid0", 0.575),
        ]
        let rightShots: [(name: String, delay: Double)] = [
            ("kaijuCore", 0.250),
            ("towerC", 0.350),
            ("towerL", 0.475),
            ("subwayRamp", 0.504),
            ("harborOrbit", 0.542),
            ("railgunLoaded", 0.571),
        ]
        return [
            PlayRobotFlipper(name: "left", pivot: specs[0].pivot, length: KaijuTableLayout.flipperLength,
                             restAngle: rest, pointsLeft: false, cradle: leftRest,
                             rightButton: false, upper: false,
                             shots: leftShots, shots60: leftShots,
                             inlane: [], inlane60: [],
                             feedCatchSpeed: 300, tipLead: 0.05,
                             passDelay: nil, passDelay60: nil),
            PlayRobotFlipper(name: "right", pivot: specs[1].pivot, length: KaijuTableLayout.flipperLength,
                             restAngle: rest, pointsLeft: true, cradle: rightRest,
                             rightButton: true, upper: false,
                             shots: rightShots, shots60: rightShots,
                             inlane: [], inlane60: [],
                             feedCatchSpeed: 300, tipLead: 0.05,
                             passDelay: nil, passDelay60: nil),
        ]
    }

    var playLabGoals: [PlayGoal]? {
        var g: [PlayGoal] = []
        if let mb = modes.activeMultiball {
            var shots: [String] = []
            if mb == .omega && modes.omegaSniperLit {
                shots = ["kaijuCore", "railgunLoaded"]
            } else {
                if modes.superJackpotLit { shots.append("kaijuCore") }
                shots += ["subwayRamp", "mechaRamp", "harborOrbit", "airstrikeOrbit"].filter { modes.litJackpots.contains($0) }
            }
            if shots.isEmpty { shots = ["kaijuCore", "subwayRamp", "mechaRamp", "harborOrbit", "airstrikeOrbit"] }
            g.append(PlayGoal(name: "mb." + mb.rawValue, shots: shots))
        } else if modes.isOmegaQualified {
            g.append(PlayGoal(name: "omegaStart", shots: ["kaijuCore"]))
        } else if let boss = modes.activeBoss {
            g.append(PlayGoal(name: "boss." + boss.title, shots: Array(boss.litShots)))
        } else {
            g.append(PlayGoal(name: "skyline", shots: ["kaijuCore", "towerL", "towerR", "subwayRamp", "mechaRamp"]))
        }
        return g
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
        var x: [String: Int] = [
            "kaijuDefeated": modes.defeatedBosses.count,
            "citySaved": modes.citySavedCount,
            "intactTowers": towers.filter { !$0.isCollapsed }.count,
        ]
        for (k, v) in game.bySource { x["pts_" + k, default: 0] += v }
        return x
    }

    func playLabStop() { game.isRobot = false }

    func debugStartPlayLab() {
        shotLab = nil
        stopPlayLab(saving: true)
        isAttractMode = false
        let lab = PlayLab(host: self)
        playLab = lab
        lab.beginGame(now: gameTime)
    }

    fileprivate func updatePlayLab(_ now: TimeInterval) {
        guard let lab = playLab else { return }
        if game.isGameOver || playLabNextAt != nil {
            if robotLeft || robotRight { robotLeft = false; robotRight = false; updateFlippers() }
            return
        }
        let wanted = robotWanted()
        let view = PlayRobotView(now: now, balls: balls.map { b in
            PlayRobotView.Ball(position: b.position, velocity: b.physicsBody?.velocity ?? .zero,
                               isUpper: false, isHeld: b.heldByToy, onPlunger: isOnPlunger(b),
                               id: ObjectIdentifier(b).hashValue)
        }, wanted: wanted, lanes: defResetAt == nil && !defLanes.isEmpty
            ? PlayRobotView.Lanes(xs: defLanes.map { $0.position.x }, y: defLanes[0].position.y, lit: defLanes.map { $0.isLit })
            : nil)
        runWatchdog(now, lab)
        guard let cmd = lab.frame(view) else { return }
        if let dir = cmd.nudge { applyNudge(dir) }
        if cmd.left != robotLeft || cmd.right != robotRight {
            robotLeft = cmd.left
            robotRight = cmd.right
            updateFlippers()
        }
        if let power = cmd.plunge, isBallOnPlunger {
            plungerPull = power * KaijuTableLayout.plungerMaxPull
            releasePlunger()
        }
    }

    private func robotWanted() -> [String] {
        var w: [String] = []
        if let mb = modes.activeMultiball {
            if mb == .omega && modes.omegaSniperLit {
                w += ["kaijuCore", "railgunLoaded", "harborOrbit", "airstrikeOrbit"]
            } else {
                if modes.superJackpotLit { w.append("kaijuCore") }
                let ordered = ["subwayRamp", "mechaRamp", "harborOrbit", "airstrikeOrbit"]
                w += ordered.filter { modes.litJackpots.contains($0) }
            }
        } else if modes.isOmegaQualified {
            w += ["kaijuCore"]
        } else if let boss = modes.activeBoss {
            let ordered = ["subwayRamp", "mechaRamp", "harborOrbit", "airstrikeOrbit"]
            w += ordered.filter { boss.litShots.contains($0) }
        } else {
            // Idle: Kaiju Core (2 hits summons a boss from either flipper), skyline towers, Track B ramps, Power Grid
            w.append("kaijuCore")
            if towers.contains(where: { !$0.isCollapsed }) {
                w += ["towerL", "towerR"]
            }
            w += ["subwayRamp", "mechaRamp"]
            if !hexShield.isRaised { w.append("grid0") }
        }
        playLabLit = Set(w)
        w += ["kaijuCore", "towerL", "towerR", "subwayRamp", "mechaRamp", "harborOrbit", "airstrikeOrbit", "grid0", "railgunLoaded"]
        return w
    }

    private func runWatchdog(_ now: TimeInterval, _ lab: PlayLab) {
        let sz = KaijuTableLayout.worldSize
        for ball in balls {
            let id = ObjectIdentifier(ball)
            let p = ball.position
            if !p.x.isFinite || !p.y.isFinite || p.x < -30 || p.x > sz.width + 30 || p.y > sz.height + 30 {
                watchdogRescue("offTable", ball, now, lab)
                continue
            }
            if ball.heldByToy || isOnPlunger(ball) || isCradled(ball) || p.y < 0 {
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

    private func isCradled(_ ball: KaijuBall) -> Bool {
        let cradles = [CGPoint(x: 186, y: 252), CGPoint(x: 382, y: 252)]
        for (i, pressed) in [leftFlipper.isPressed, rightFlipper.isPressed].enumerated() where pressed {
            if hypot(ball.position.x - cradles[i].x, ball.position.y - cradles[i].y) < 30 { return true }
        }
        return false
    }

    private func watchdogRescue(_ kind: String, _ ball: KaijuBall, _ now: TimeInterval, _ lab: PlayLab) {
        let p = ball.position
        let x = p.x.isFinite ? Double(p.x) : -1, y = p.y.isFinite ? Double(p.y) : -1
        lab.incident(PlayIncident(kind: kind, x: x.rounded(), y: y.rounded(), upper: false,
                                  time: lab.elapsed(now: now).rounded()))
        watchSpots[ObjectIdentifier(ball)] = nil
        removeBall(ball)
        if balls.isEmpty, nextBallAt == nil { nextBallAt = now + 0.5 }
    }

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
        lab.endGame(score: game.score, ballsPlayed: KaijuTableLayout.ballsPerGame - game.ballsLeft + (over ? 0 : 1),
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

// MARK: - RulesLabHost (100% Coverage of docs/rules/kaiju.md)

extension KaijuTableScene: RulesLabHost {
    static let rulesScripts: [String: [RulesStep]] = {
        let cal: [(String, String)] = [
            ("towerL", "towerL"), ("towerC", "towerC"), ("towerR", "towerR"),
            ("kaijuCore", "kaijuCore"), ("railgunLoader", "railgunLoaded"),
            ("grid0", "grid0"), ("grid1", "grid1"), ("grid2", "grid2"),
            ("harborOrbit", "harborOrbit"), ("airstrikeOrbit", "airstrikeOrbit"),
            ("subwayRamp", "subwayRamp"), ("mechaRamp", "mechaRamp"),
            ("lane0", "lane0"), ("bumper", "bumper"),
        ]
        return [
            "calibrate": cal.flatMap { [.wait(0.4), .shot($0.0), .expect("event:" + $0.1)] },

            "skillShotAndDef": [
                .markScore, .assertMultiplier(1),
                .act("armSkillShot"),
                .shot("lane1"), .expect("SKILL SHOT!"), .assertMultiplier(2),
                .shot("lane0"), .expect("event:lane0"),
                .shot("lane2"), .expect("D-E-F COMPLETE · 3X"),
                .assertMultiplier(3), .assertScoreExact(25_000 + 2 * 1_500 + 2 * 2 * 5_000 + 15_000),
            ],

            "towersAndSubway": [
                .markScore,
                .assertFlag("subwayOpen", false),
                .shot("towerC"), .shot("towerC"), .shot("towerC"),
                .expect("SUBWAY OPEN!"),
                .assertFlag("subwayOpen", true),
                .shot("subwayPortal"), .expect("SUBWAY TUNNEL"),
                .wait(0.7), .assertFlag("railgunLoaded", true),
                .action, .expect("RAILGUN FIRE!"),
                .assertFlag("railgunLoaded", false),
                .assertScoreDelta(50_000),
            ],

            "hexShieldAndRebuild": [
                .markScore,
                .shot("towerL"), .shot("towerL"), .shot("towerL"),
                .expect("WEST TOWER COLLAPSED!"),
                .assertFlag("hexShieldUp", false),
                .shot("grid0"), .shot("grid1"), .shot("grid2"),
                .expect("TOWER REBUILT!"),
                .assertFlag("hexShieldUp", true),
                .shot("hexShield"), .expect("HEX-SHIELD SAVE!"),
                .wait(0.8), .assertFlag("hexShieldUp", false),
                .assertScoreExact(2 * 7_500 + 25_000 + 3 * 5_000 + 20_000 + 10_000, besides: [1_000]),
            ],

            "kaijuBattleTrackA": [
                .markScore,
                .shot("kaijuCore"), .expect("KAIJU JAW LOCK!"), .wait(1.0),
                .shot("kaijuCore"), .expect("TIDEBREAKER ATTACKS!"),
                .assertFlag("bossActive", true),
                .shot("harborOrbit"), .expect("TIDEBREAKER HIT"),
                .shot("subwayRamp"), .expect("TIDEBREAKER HIT"),
                .shot("harborOrbit"), .expect("TIDEBREAKER HIT"),
                .shot("subwayRamp"), .expect("TIDEBREAKER DEFEATED"),
                .act("defeatBoss2"),
                .assertFlag("extraBallLit", true),
                .shot("railgunLoader"), .expect("EXTRA BALL!"),
                .assertScoreDelta(250_000),
            ],

            "evacuationMultiball": [
                .markScore,
                .shot("subwayRamp"), .shot("subwayRamp"), .shot("subwayRamp"),
                .expect("EVACUATION 2-BALL MULTIBALL!"),
                .wait(0.8), .assertBalls(2...4), .assertFlag("multiball", true),
                .shot("mechaRamp"), .expect("EVACUATION JACKPOT!"),
                .shot("kaijuCore"), .expect("EVACUATION SUPER JACKPOT!"),
                .assertScoreDelta(350_000),
            ],

            "mechaDeployment": [
                .markScore,
                .act("registerRailgunFire"),
                .shot("mechaRamp"), .shot("mechaRamp"), .shot("mechaRamp"),
                .expect("MECHA DEPLOYMENT 3-BALL MULTIBALL!"),
                .wait(1.2), .assertBalls(2...4), .assertFlag("multiball", true),
                .shot("harborOrbit"), .expect("MECHA JACKPOT!"),
                .assertScoreDelta(150_000),
            ],

            "omegaProtocol": [
                .markScore,
                .act("qualifyOmega"),
                .shot("kaijuCore"), .expect("OMEGA PROTOCOL · 4-BALL WIZARD!"),
                .wait(1.5), .assertBalls(3...5), .assertFlag("wizardActive", true),
                .act("parkBalls"),
                .shot("harborOrbit"), .expect("OMEGA JACKPOT 1/4"),
                .shot("subwayRamp"), .expect("OMEGA JACKPOT 2/4"),
                .shot("mechaRamp"), .expect("OMEGA JACKPOT 3/4"),
                .shot("airstrikeOrbit"), .expect("OMEGA SNIPER LIT"),
                .wait(1.1),
                .shot("kaijuCore"), .expect("CITY SAVED"),
                .assertScoreDelta(2_000_000),
            ],

            "savesBonusAndTilt": [
                .markScore,
                .assertFlag("kickbackLit", true),
                .shot("leftOutlane"), .expect("KICKBACK!"), .assertFlag("kickbackLit", false),
                .shot("harborOrbit"), .expect("HARBOR ORBIT!"),
                .shot("subwayRamp"), .expect("COMBO"),
                .wait(0.8),
                .drain, .expect("BALL SAVED"),
                .wait(1.2), .shot("harborOrbit"),
                .act("expireBallSave"), .drain, .wait(2.0),
                .assertScoreDelta(45_000),
                .shot("harborOrbit"),
                .nudge(.left), .nudge(.right), .nudge(.up),
                .expect("TILT"), .assertFlag("tilted", true),
            ],
            // KP-SKL-01
            "skillShotFull": [
                .wait(0.5), .assertMultiplier(1), .act("leavePlunger"), .markScore,
                .shot("lane1"), .expect("SKILL SHOT! · 25,000 · 2X"), .assertMultiplier(2), .assertScoreExact(25_000 + 3_000),
            ],
            "skillShotTooLate": [
                .wait(0.5), .act("leavePlunger"), .wait(5.2), .markScore,
                .shot("lane1"), .expect("event:lane1"), .forbid("SKILL SHOT", 1), .assertMultiplier(1), .assertScoreExact(1_500),
            ],
            "skillShotWrongLane": [
                .wait(0.5), .act("leavePlunger"), .markScore,
                .shot("lane0"), .expect("event:lane0"), .forbid("SKILL SHOT", 1), .assertMultiplier(1), .assertScoreExact(5_000),
            ],

            // KP-PRG-01, KP-MOD-01 (a fallen tower calls the Kaiju), KP-MB-01 (two fallen towers)
            "sideTowers": [
                .markScore, .shot("towerL"), .expect("WEST TOWER · HP 2"), .shot("towerL"), .expect("WEST TOWER · HP 1"),
                .assertValue("intactTowers", 3...3), .assertScoreExact(2 * 7_500), .markScore,
                .shot("towerL"), .expect("WEST TOWER COLLAPSED!"), .expect("TIDEBREAKER ATTACKS!"),
                .assertValue("intactTowers", 2...2), .assertScoreExact(25_000), .markScore,
                .shot("towerR"), .expect("EAST TOWER · HP 2"), .shot("towerR"), .expect("EAST TOWER · HP 1"), .assertFlag("multiball", false),
                .shot("towerR"), .expect("EAST TOWER COLLAPSED!"), .expect("EVACUATION 2-BALL MULTIBALL!"), .assertFlag("multiball", true),
                .assertValue("intactTowers", 1...1), .assertScoreExact(2 * 7_500 + 25_000),
            ],
            "railgunTowers": [
                .markScore, .act("nextIsRailgun"), .shot("towerL"), .expect("RAILGUN SMASH! WEST TOWER"), .assertScoreExact(40_000),
                .assertValue("intactTowers", 2...2),
            ],
            // KP-PRG-01, KP-PRG-02
            "spireAndTunnel": [
                .assertFlag("subwayOpen", false), .shot("subwayPortal"), .forbid("SUBWAY TUNNEL", 1),
                .act("nextIsRailgun"), .shot("towerC"), .expect("METRO SPIRE COLLAPSED · SUBWAY OPEN!"), .assertFlag("subwayOpen", true),
                .wait(1.6), .markScore, .shot("subwayPortal"), .expect("SUBWAY TUNNEL → RAILGUN!"), .expect("RAILGUN LOADED · FIRE!"),
                .assertFlag("railgunLoaded", true), .assertScoreExact(15_000),
            ],
            "railgunSweep": [
                .wait(0.5), .shot("railgunLoader"), .expect("RAILGUN LOADED · FIRE!"),
                .assertValue("railgunDegrees", 60...76), .assertValue("railgunDegrees", 22...40), .assertValue("railgunSpeed", 1_950...1_950),
                .markScore, .action, .expect("RAILGUN FIRE!"), .assertFlag("railgunLoaded", false), .assertScoreRange(10_000...60_000),
            ],
            "railgunFiresItself": [
                .wait(0.5), .shot("railgunLoader"), .expect("RAILGUN LOADED · FIRE!"), .forbid("RAILGUN FIRE!", 4.5), .expect("RAILGUN FIRE!"),
            ],
            "railgunCrit": [
                .markScore, .act("nextIsRailgun"), .shot("kaijuCore"), .expect("RAILGUN CRIT! KAIJU HIT ×2"), .assertScoreExact(50_000),
            ],

            // KP-PRG-03, KP-SAV-01
            "powerGrid": [
                .act("nextIsRailgun"), .shot("towerL"), .expect("RAILGUN SMASH!"), .assertValue("intactTowers", 2...2),
                .shot("leftOutlane"), .expect("KICKBACK!"), .assertFlag("kickbackLit", false),
                .wait(1.6), .markScore, .shot("grid0"), .expect("event:grid0"), .shot("grid1"), .expect("event:grid1"), .assertFlag("hexShieldUp", false),
                .shot("grid2"), .expect("HEX-SHIELD UP · TOWER REBUILT!"), .assertScoreExact(3 * 5_000 + 20_000, besides: [1_500]),
                .assertFlag("hexShieldUp", true), .assertFlag("kickbackLit", true), .assertValue("intactTowers", 3...3),
                .wait(1.6), .markScore, .shot("hexShield"), .expect("HEX-SHIELD SAVE!"), .assertFlag("hexShieldUp", false), .assertScoreExact(10_000, besides: [1_500]),
                .shot("hexShield"), .forbid("HEX-SHIELD SAVE!", 1),
            ],

            // KP-MOD-01, KP-MOD-02
            "tidebreaker": [
                .wait(0.5), .markScore, .shot("kaijuCore"), .assertFlag("jawHolds", true), .wait(0.2), .assertFlag("jawHolds", true), .wait(0.8), .assertFlag("jawHolds", false),
                .expect("KAIJU JAW LOCK!"), .assertScoreExact(25_000), .assertFlag("bossActive", false), .wait(1),
                .shot("kaijuCore"), .expect("TIDEBREAKER ATTACKS!"), .assertValue("bossHP", 4...4), .assertValue("bossTime", 44...45),
                .wait(4.7), .markScore, .shot("airstrikeOrbit"), .expect("event:airstrikeOrbit"), .assertValue("bossHP", 4...4), .assertScoreExact(15_000, besides: [1_000]),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("TIDEBREAKER HIT · HP 3/4"), .assertScoreExact(15_000 + 35_000, besides: [1_000]),
                .wait(4.7), .markScore, .shot("subwayRamp"), .expect("TIDEBREAKER HIT · HP 2/4"), .assertScoreExact(20_000 + 35_000),
                .wait(4.7), .assertValue("bossTime", 20...29), .shot("kaijuCore"), .expect("TIDEBREAKER HIT · HP 1/4"), .assertValue("bossTime", 30...39),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("TIDEBREAKER DEFEATED · 250,000!"), .assertScoreExact(15_000 + 250_000),
                .assertFlag("bossActive", false), .assertValue("kaijuDefeated", 1...1),
            ],
            "voltjaw": [                                    // and KP-SAV-02: the second Kaiju lights Extra Ball
                .act("defeatBoss1"), .shot("kaijuCore"), .expect("KAIJU JAW LOCK!"), .wait(1.8),
                .shot("kaijuCore"), .expect("VOLTJAW ATTACKS!"), .assertValue("bossHP", 5...5),
                .wait(4.7), .shot("harborOrbit"), .expect("event:harborOrbit"), .assertValue("bossHP", 5...5),
                .wait(4.7), .shot("airstrikeOrbit"), .expect("VOLTJAW HIT · HP 4/5"), .wait(4.7), .shot("mechaRamp"), .expect("VOLTJAW HIT · HP 3/5"),
                .wait(4.7), .markScore, .act("nextIsRailgun"), .shot("kaijuCore"), .expect("VOLTJAW HIT · HP 1/5"), .assertScoreExact(50_000 + 2 * 35_000),
                .assertFlag("extraBallLit", false),
                .wait(4.7), .markScore, .shot("airstrikeOrbit"), .expect("VOLTJAW DEFEATED · 400,000!"), .assertScoreExact(15_000 + 400_000, besides: [1_000]),
                .assertFlag("extraBallLit", true), .assertValue("ballsLeft", 3...3),
                .shot("railgunLoader"), .expect("EXTRA BALL!"), .assertValue("ballsLeft", 4...4), .assertFlag("extraBallLit", false),
            ],
            "apexRex": [
                .act("defeatBoss2"), .assertFlag("omegaReady", false), .shot("kaijuCore"), .expect("KAIJU JAW LOCK!"), .wait(1.8),
                .shot("kaijuCore"), .expect("APEX REX ATTACKS!"), .assertValue("bossHP", 6...6),
                .wait(4.7), .shot("harborOrbit"), .expect("APEX REX HIT · HP 5/6"), .wait(4.7), .shot("subwayRamp"), .expect("APEX REX HIT · HP 4/6"),
                .wait(4.7), .shot("mechaRamp"), .expect("APEX REX HIT · HP 3/6"), .wait(4.7), .shot("airstrikeOrbit"), .expect("APEX REX HIT · HP 2/6"),
                .wait(4.7), .shot("kaijuCore"), .expect("APEX REX HIT · HP 1/6"),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("APEX REX DEFEATED · 600,000!"), .expect("OMEGA PROTOCOL QUALIFIED"),
                .assertScoreExact(15_000 + 600_000), .assertFlag("omegaReady", true),
            ],
            "kaijuRetreats": [
                .act("nextIsRailgun"), .shot("towerL"), .expect("TIDEBREAKER ATTACKS!"), .forbid("RETREATS", 42.5), .expect("TIDEBREAKER RETREATS · RETRY NEXT!"),
                .assertFlag("bossActive", false), .assertValue("kaijuDefeated", 0...0),
                .shot("kaijuCore"), .expect("KAIJU JAW LOCK!"), .wait(1.8), .shot("kaijuCore"), .expect("TIDEBREAKER ATTACKS!"),
            ],
            // KP-SAV-02: at the subway too, and once a game
            "extraBallSubway": [
                .act("nextIsRailgun"), .shot("towerC"), .expect("SUBWAY OPEN!"), .act("defeatBoss2"), .assertFlag("extraBallLit", true), .assertValue("ballsLeft", 3...3),
                .shot("subwayPortal"), .expect("EXTRA BALL!"), .assertValue("ballsLeft", 4...4),
                .wait(1), .action, .expect("RAILGUN FIRE!"), .act("defeatBoss2"), .wait(1.6), .shot("railgunLoader"), .expect("RAILGUN LOADED"), .assertValue("ballsLeft", 4...4),
            ],

            // KP-MB-01
            "evacuationFull": [
                .shot("subwayRamp"), .expect("SUBWAY LOCK 1/3"), .shot("subwayRamp"), .expect("SUBWAY LOCK 2/3"), .assertFlag("multiball", false),
                .shot("subwayRamp"), .expect("EVACUATION 2-BALL MULTIBALL!"), .wait(1), .assertBalls(2...2),
                .drain, .expect("BALL SAVED"), .assertFlag("multiball", true),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("EVACUATION JACKPOT! 100,000"), .assertScoreExact(15_000 + 100_000, besides: [1_000, 1_500, 2_500, 5_000]),
                .shot("harborOrbit"), .forbid("JACKPOT", 1.5),
                .wait(4.7), .shot("mechaRamp"), .expect("EVACUATION JACKPOT! 125,000"),
                .wait(4.7), .markScore, .shot("kaijuCore"), .expect("EVACUATION SUPER JACKPOT! 250,000"), .assertScoreExact(25_000 + 250_000, besides: [1_000, 1_500, 2_500, 5_000]),
                .wait(4.7), .shot("kaijuCore"), .forbid("SUPER JACKPOT", 1.5),
                .drain, .wait(1), .assertFlag("multiball", false),
            ],

            // KP-MB-02
            "mechaByRailgun": [
                .shot("mechaRamp"), .expect("MECHA CHARGE 1/3"), .shot("mechaRamp"), .expect("MECHA CHARGE 2/3"), .shot("mechaRamp"), .expect("MECHA CHARGE 3/3"),
                .assertFlag("multiball", false),                       // no Kaiju beaten and no railgun shot yet
                .shot("railgunLoader"), .expect("RAILGUN LOADED"), .action, .expect("RAILGUN FIRE!"), .wait(1.6),
                .shot("mechaRamp"), .expect("MECHA DEPLOYMENT 3-BALL MULTIBALL!"), .wait(1.2), .assertBalls(3...3),
                .drain, .expect("BALL SAVED"), .assertFlag("multiball", true),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("MECHA JACKPOT! 150,000"), .assertScoreRange(165_000...215_000),   // 35,000 more if the railgun woke a Kaiju
                .wait(1.6), .shot("railgunLoader"), .expect("RAILGUN LOADED"), .markScore, .action, .expect("MECHA RAILGUN SUPER! 350,000"),
                .assertScoreExact(10_000 + 350_000, besides: [1_000, 1_500, 2_500, 5_000]),
            ],
            "mechaByKaiju": [
                .act("defeatBoss1"), .shot("mechaRamp"), .expect("MECHA CHARGE 1/3"), .shot("mechaRamp"), .expect("MECHA CHARGE 2/3"),
                .shot("mechaRamp"), .expect("MECHA DEPLOYMENT 3-BALL MULTIBALL!"),
            ],

            // KP-WIZ-01
            "omegaFull": [
                .act("qualifyOmega"), .markScore, .shot("kaijuCore"), .expect("OMEGA PROTOCOL · 4-BALL WIZARD!"), .wait(2), .assertBalls(4...4), .assertFlag("wizardActive", true),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("OMEGA JACKPOT 1/4! 200,000"), .assertScoreExact(15_000 + 200_000, besides: [1_000, 1_500, 2_500, 5_000]),
                .wait(4.7), .shot("subwayRamp"), .expect("OMEGA JACKPOT 2/4! 200,000"), .wait(4.7), .shot("mechaRamp"), .expect("OMEGA JACKPOT 3/4! 200,000"),
                .wait(4.7), .markScore, .shot("harborOrbit"), .expect("OMEGA SNIPER LIT"), .assertScoreExact(15_000 + 200_000, besides: [1_000, 1_500, 2_500, 5_000]),
                .wait(4.7), .markScore, .shot("kaijuCore"), .expect("CITY SAVED · 1,500,000!"), .assertScoreExact(25_000 + 1_500_000, besides: [1_000, 1_500, 2_500, 5_000]),
                .assertFlag("wizardActive", false),
            ],
            "omegaByRailgun": [                             // two Kaiju and both multiballs; started at the subway, finished by the railgun
                .act("nextIsRailgun"), .shot("towerC"), .expect("SUBWAY OPEN!"), .act("twoKaijuBothMultiballs"), .assertFlag("omegaReady", true), .wait(1.6),
                .shot("subwayPortal"), .expect("OMEGA PROTOCOL · 4-BALL WIZARD!"), .wait(1), .assertValue("railgunDegrees", 66...76), .assertValue("railgunDegrees", 22...30), .action, .wait(4.7),      // low, so it misses the core
                .shot("harborOrbit"), .expect("OMEGA JACKPOT 1/4"), .wait(1.6), .shot("subwayRamp"), .expect("OMEGA JACKPOT 2/4"),
                .wait(1.6), .shot("mechaRamp"), .expect("OMEGA JACKPOT 3/4"), .wait(1.6), .shot("harborOrbit"), .expect("OMEGA SNIPER LIT"),
                .wait(1.6), .shot("railgunLoader"), .expect("RAILGUN LOADED"), .assertValue("railgunDegrees", 66...76), .assertValue("railgunDegrees", 62...65), .markScore, .action, .expect("CITY SAVED · 1,500,000!"),
                .assertScoreExact(10_000 + 1_500_000, besides: [1_000, 1_500, 2_500, 5_000]),
            ],

            // KP-SAV-01
            "ballSaveClock": [
                .wait(0.5), .act("leavePlunger"), .wait(7), .drain, .expect("BALL SAVED"), .assertValue("ballsLeft", 3...3),
                .wait(1.5), .act("leavePlunger"), .wait(1), .drain, .forbid("BALL SAVED", 1), .assertValue("ballsLeft", 2...2),      // once a ball
                .wait(3), .act("leavePlunger"), .wait(0.2), .shot("lane0"), .wait(8.6), .drain, .forbid("BALL SAVED", 1), .assertValue("ballsLeft", 1...1),      // too late
            ],
            "kickbackOnce": [
                .assertFlag("kickbackLit", true), .shot("leftOutlane"), .expect("KICKBACK!"), .assertFlag("kickbackLit", false),
                .shot("leftOutlane"), .forbid("KICKBACK!", 1),
            ],

            // KP-BON-01
            "multiplierCap": [
                .act("expireBallSave"),
                .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("event:lane2"), .wait(1),
                .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("D-E-F COMPLETE · 3X"), .wait(1),
                .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("D-E-F COMPLETE · 4X"), .wait(1),
                .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("D-E-F COMPLETE · 5X"), .wait(1),
                .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("D-E-F COMPLETE · 6X"), .wait(1),
                .shot("lane0"), .shot("lane1"), .shot("lane2"), .expect("D-E-F COMPLETE · 6X"), .assertMultiplier(6),
                .drain, .wait(2.5), .assertMultiplier(1),
            ],
            "combos": [
                .shot("harborOrbit"), .expect("HARBOR ORBIT!"), .markScore,
                .shot("subwayRamp"), .expect("2-WAY COMBO · 15,000"), .assertScoreExact(20_000 + 15_000, besides: [1_000]), .markScore,
                .shot("harborOrbit"), .expect("3-WAY COMBO · 30,000"), .assertScoreExact(15_000 + 30_000, besides: [1_000]),
                .shot("harborOrbit"), .expect("HARBOR ORBIT!"), .forbid("COMBO", 1),
                .wait(4.7), .shot("subwayRamp"), .expect("SUBWAY LOCK"), .forbid("COMBO", 1),
            ],

            // KP-BON-02
            "cityBonus": [
                .shot("kaijuCore"), .expect("KAIJU JAW LOCK!"), .act("nextIsRailgun"), .wait(1), .shot("towerL"), .expect("RAILGUN SMASH!"),
                .wait(1.6), .act("armSkillShot"), .shot("lane1"), .expect("SKILL SHOT!"), .assertMultiplier(2),
                .act("expireBallSave"), .markScore, .drain, .wait(1), .assertScoreExact((2 * 15_000 + 5_000) * 2), .assertValue("ballsLeft", 2...2),
            ],

            // KP-NEG-01
            "tiltFull": [
                .shot("kaijuCore"), .expect("KAIJU JAW LOCK!"), .wait(1.8), .shot("railgunLoader"), .expect("RAILGUN LOADED"), .assertFlag("flippersUp", true),
                .nudge(.left), .nudge(.right), .expect("TILT WARNING"), .assertFlag("tilted", false), .nudge(.left), .assertFlag("tilted", true), .assertFlag("flippersUp", false),
                .act("expireBallSave"), .markScore, .action, .forbid("RAILGUN FIRE!", 1), .assertFlag("railgunLoaded", true),
                .shot("leftOutlane"), .forbid("KICKBACK!", 1), .assertFlag("kickbackLit", true),
                .wait(5), .drain, .wait(1), .assertScoreExact(0), .assertValue("ballsLeft", 2...2),
                .wait(1.5), .assertFlag("tilted", false),
            ],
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
        if isSubwayOpen { f.insert("subwayOpen") }
        if railgunBall != nil { f.insert("railgunLoaded") }
        if hexShield.isRaised { f.insert("hexShieldUp") }
        if kickbackLit { f.insert("kickbackLit") }
        if modes.activeBoss != nil { f.insert("bossActive") }
        if modes.activeMultiball != nil { f.insert("multiball") }
        if modes.activeMultiball == .omega { f.insert("wizardActive") }
        if game.extraBallLit { f.insert("extraBallLit") }
        if nudge.tilted { f.insert("tilted") }
        if jawBall != nil { f.insert("jawHolds") }
        if game.isGameOver { f.insert("gameOver") }
        if leftFlipper.isPressed || rightFlipper.isPressed { f.insert("flippersUp") }
        if modes.isOmegaQualified { f.insert("omegaReady") }
        return f
    }
    var rulesLabBalls: [PlayRobotView.Ball] {
        balls.map {
            PlayRobotView.Ball(position: $0.position, velocity: $0.physicsBody?.velocity ?? .zero,
                               isUpper: false, isHeld: $0.heldByToy,
                               onPlunger: isOnPlunger($0), id: ObjectIdentifier($0).hashValue)
        }
    }

    func rulesLabCannon(_ name: String) -> (CGPoint, CGVector)? {
        switch name {
        case "towerL":
            let c = KaijuTableLayout.towerSpecs[0].center
            return (CGPoint(x: c.x, y: c.y - 55), CGVector(dx: 0, dy: 1400))
        case "towerC":
            let c = KaijuTableLayout.towerSpecs[1].center
            return (CGPoint(x: c.x, y: c.y - 55), CGVector(dx: 0, dy: 1400))
        case "towerR":
            let c = KaijuTableLayout.towerSpecs[2].center
            return (CGPoint(x: c.x, y: c.y - 55), CGVector(dx: 0, dy: 1400))
        case "subwayPortal":
            let c = KaijuTableLayout.subwayPortalPos
            return (CGPoint(x: c.x, y: c.y - 24), CGVector(dx: 0, dy: 400))
        case "railgunLoader":
            let c = KaijuTableLayout.railgunLoaderPos
            return (CGPoint(x: c.x + 42, y: c.y), CGVector(dx: -500, dy: 0))
        case "kaijuCore":
            let c = KaijuTableLayout.kaijuCorePos
            return (CGPoint(x: c.x, y: c.y - 60), CGVector(dx: 0, dy: 1200))
        case "grid0", "grid1", "grid2":
            let i = Int(String(name.last!))!
            let c = KaijuTableLayout.gridCenters[i]
            let a = KaijuTableLayout.gridNormal
            return (CGPoint(x: c.x + 50 * cos(a), y: c.y + 50 * sin(a)),
                    CGVector(dx: -1400 * cos(a), dy: -1400 * sin(a)))
        case "harborOrbit":
            return (CGPoint(x: 46, y: 920), CGVector(dx: 0, dy: 2200))
        case "airstrikeOrbit":
            return (CGPoint(x: 522, y: 780), CGVector(dx: 0, dy: 2200))
        case "subwayRamp":
            let m = KaijuTableLayout.subwayRampMouth
            return (CGPoint(x: m.x + 8, y: m.y - 55), CGVector(dx: -140, dy: 1200))
        case "mechaRamp":
            let m = KaijuTableLayout.mechaRampMouth
            return (CGPoint(x: m.x - 8, y: m.y - 55), CGVector(dx: 140, dy: 1200))
        case "lane0", "lane1", "lane2":
            let i = Int(String(name.last!))!
            return (CGPoint(x: KaijuTableLayout.defLaneXs[i], y: KaijuTableLayout.defRolloverY + 35),
                    CGVector(dx: 0, dy: -800))
        case "bumper":
            let c = KaijuTableLayout.bumperCenters[0]
            return (CGPoint(x: c.x, y: c.y + 45), CGVector(dx: 0, dy: -1000))
        case "hexShield":
            let c = KaijuTableLayout.hexShieldPos
            return (CGPoint(x: c.x, y: c.y + 45), CGVector(dx: 0, dy: -800))
        case "leftOutlane":
            return (CGPoint(x: KaijuTableLayout.kickbackLaneX, y: KaijuTableLayout.kickbackTriggerY + 25),
                    CGVector(dx: 0, dy: -600))
        default:
            return nil
        }
    }

    func rulesLabFireShot(at point: CGPoint, velocity: CGVector) -> Bool {
        let old = balls.first(where: { !isOnPlunger($0) && !$0.heldByToy }) ?? balls.first(where: { !$0.heldByToy })
        if let old { removeBall(old) }
        let ball = KaijuBall()
        ball.position = point
        ball.previousPosition = point
        ball.isPlunging = false
        addChild(ball)
        ball.isRailgunShot = rulesNextIsRailgun
        rulesNextIsRailgun = false
        balls.append(ball)
        ball.physicsBody?.velocity = velocity
        return true
    }

    func rulesLabParkBalls() {
        let spots = shotLabFlippers.prefix(2).map(\.cradle)
        guard !spots.isEmpty else { return }
        for (i, b) in balls.enumerated() where !isOnPlunger(b) && !b.heldByToy {
            let p = spots[i % spots.count]
            b.position = p
            b.previousPosition = p
            b.physicsBody?.velocity = .zero
        }
    }

    func rulesLabSetHold(_ hold: Bool) {
        if rulesHold != hold { rulesHold = hold; updateFlippers() }
    }

    func rulesLabAction() { triggerActionButton() }
    func rulesLabNudge(_ direction: Nudge.Direction) { applyNudge(direction) }
    func rulesLabDrain() {
        for b in balls where !b.heldByToy {
            b.position = CGPoint(x: 284, y: -KaijuTableLayout.ballRadius * 4)
            b.physicsBody?.velocity = CGVector(dx: 0, dy: -500)
        }
    }
    func rulesLabResetForNextScript() { newGame() }

    func rulesLabValue(_ key: String) -> Int? {
        switch key {
        case "ballsLeft": return game.ballsLeft
        case "intactTowers": return game.intactTowers
        case "kaijuDefeated": return modes.defeatedBosses.count
        case "bossHP": return modes.bossHP
        case "bossTime": return Int(ceil(modes.bossTimeLeft))
        case "railgunDegrees": return Int((railgun.sweepAngle * 180 / .pi).rounded())
        case "railgunSpeed": return Int(hypot(railgun.fireVelocity.dx, railgun.fireVelocity.dy).rounded())
        default: return nil
        }
    }
    func rulesLabAct(_ action: String) {
        switch action {
        case "armSkillShot":
            skillShotLaneIndex = 1
            skillShotArmedUntil = gameTime + 10
            for (i, l) in defLanes.enumerated() { l.isLit = (i == 1) }
        case "registerRailgunFire":
            modes.registerRailgunFire()
        case "defeatBoss2":
            modes.debugDefeatBosses(2)
            game.kaijuDefeated = 2
            game.extraBallLit = true
        case "qualifyOmega":
            modes.debugQualifyOmega()
            game.kaijuDefeated = 3
        case "parkBalls":
            rulesLabParkBalls()
        case "expireBallSave":
            ballSaveUsed = true
            launchedAt = gameTime - 30
            multiballSaveUntil = 0
        case "leavePlunger":                                // the served ball leaves the plunger: skill shot and ball save start
            plungerBall?.position.y = KaijuTableLayout.plungerRestTop + KaijuTableLayout.ballRadius * 5
        case "nextIsRailgun":
            rulesNextIsRailgun = true
        case "defeatBoss1":
            modes.debugDefeatBosses(1)
            game.kaijuDefeated = 1
        case "twoKaijuBothMultiballs":
            modes.debugQualifyTwoKaiju()
        default:
            print("RULES unknown act \(action)")
        }
    }
}
#endif
