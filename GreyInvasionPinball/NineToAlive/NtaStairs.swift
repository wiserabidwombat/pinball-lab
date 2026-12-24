// Pinball Lab Table 10 (9 to Alive): the LOBBY'S STAIRS as a part the middle floors share (T10 Floors round 1: the
// Server room, the Conference room and the Executive suite). The ramp up the middle (NtaLobbyLayout), its solid low
// end, a door drawn across it while shut, and the arrow in front that lights once it's open. A shot in while it's shut
// bounces off the U's closed top; open, the ball rides up and out the top. The Cubicle farm keeps its own copy.
import SpriteKit
import CoreGraphics

@MainActor
final class NtaStairs {
    typealias LOB = NtaLobbyLayout
    /// The ride's end tag (the room's rideEnded gets it).
    static let rideTag = 0

    private weak var cell: NlCellFloor?
    private var door: SKShapeNode?
    private var plastic: SKShapeNode?
    private var arrow: SKShapeNode?
    private var blink: CGFloat = 0
    private var lockedBannerCooldown: CGFloat = 0
    /// Open: a shot in rides up and out.
    private(set) var isOpen = false

    /// Adds the stairs' solid U, its mouth posts and the drawn ramp (call from the room's build).
    func build(in cell: NlCellFloor) {
        self.cell = cell
        cell.addWall(points: LOB.stairsU)
        for p in LOB.stairsMouthPosts { cell.addPost(at: p, radius: LOB.stairsPostRadius) }
        typealias S = NlTableScene
        let ramp = CGMutablePath()
        let left = LOB.stairsLeftRail.filter { $0.y >= LOB.stairsUTopY }
        let right = LOB.stairsRightRail.filter { $0.y >= LOB.stairsUTopY }
        ramp.addLines(between: left + right.reversed())
        ramp.closeSubpath()
        var y = LOB.stairsUTopY + 24
        while y < LOB.stairsTopY - 8 {
            ramp.move(to: CGPoint(x: NlCellLayout.centerX - LOB.stairsChannelHalfWidth + 4, y: y))
            ramp.addLine(to: CGPoint(x: NlCellLayout.centerX + LOB.stairsChannelHalfWidth - 4, y: y))
            y += 26
        }
        let plasticNode = SKShapeNode(path: ramp)
        plasticNode.fillColor = S.wallColor.withAlphaComponent(0.16)
        plasticNode.strokeColor = S.wallColor.withAlphaComponent(0.5)
        plasticNode.lineWidth = 1.5
        plasticNode.zPosition = 15
        cell.addChild(plasticNode)
        plastic = plasticNode
        let doorNode = SKShapeNode(rect: CGRect(x: NlCellLayout.centerX - LOB.stairsChannelHalfWidth, y: LOB.stairsUTopY - 3,
                                                width: 2 * LOB.stairsChannelHalfWidth, height: 7), cornerRadius: 2)
        doorNode.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1)
        doorNode.strokeColor = .clear
        doorNode.zPosition = 15.5
        cell.addChild(doorNode)
        door = doorNode
        let a = CGMutablePath()
        let c = NlCellLayout.centerX
        a.addLines(between: [CGPoint(x: c - 20, y: 490), CGPoint(x: c, y: 530), CGPoint(x: c + 20, y: 490)])
        a.closeSubpath()
        let arrowNode = SKShapeNode(path: a)
        arrowNode.lineWidth = 2
        arrowNode.zPosition = -18
        cell.addChild(arrowNode)
        arrow = arrowNode
        setOpen(false)
    }

    func setOpen(_ open: Bool) {
        isOpen = open
        door?.isHidden = open
        let green = SKColor(red: 0.45, green: 1.0, blue: 0.55, alpha: 1)
        arrow?.fillColor = open ? green.withAlphaComponent(0.7) : SKColor(white: 0.06, alpha: 1)
        arrow?.strokeColor = open ? .white : green.withAlphaComponent(0.4)
        arrow?.alpha = 1
        plastic?.strokeColor = open ? green : NlTableScene.wallColor.withAlphaComponent(0.5)
        cell?.setExitLit(.top, open)
    }

    func update(_ dt: CGFloat) {
        blink += dt
        lockedBannerCooldown = max(0, lockedBannerCooldown - dt)
        if isOpen { arrow?.alpha = 0.45 + 0.55 * abs(sin(blink * 4)) }
    }

    /// A floor ball crossing into the mouth going up: rides up if open, otherwise shows `lockedBanner` (at most every
    /// 1.5 s). Returns true when it rode.
    @discardableResult
    func checkEntry(_ ball: NlBall, lockedBanner: String) -> Bool {
        guard let cell else { return false }
        let p0 = ball.previousPosition, p = ball.position
        let c = NlCellLayout.centerX
        let entryY = LOB.stairsMouthY + 12
        guard p0.y < entryY, p.y >= entryY, abs(p.x - c) < LOB.stairsMouthPosts[1].x - c,
              let v = ball.physicsBody?.velocity, v.dy >= NtaLobbyRoom.stairsMinSpeed else { return false }
        cell.labEvent("stairs")
        guard isOpen else {
            if lockedBannerCooldown == 0 {
                cell.showBanner(lockedBanner)
                cell.sfx(.gate)
                lockedBannerCooldown = 1.5
            }
            return false
        }
        let speed = min(max(hypot(v.dx, v.dy) * NtaLobbyRoom.stairsRideScale, NtaLobbyRoom.stairsRideSpeeds.lowerBound),
                        NtaLobbyRoom.stairsRideSpeeds.upperBound)
        cell.ride(ball, path: [p, CGPoint(x: c, y: LOB.stairsUTopY), CGPoint(x: c, y: LOB.stairsTopY), LOB.stairsExit],
                  speed: speed, height: 0, heightEnd: NlTableLayout.rampTopHeight, release: .zero, end: .room(Self.rideTag))
        cell.sfx(.ramp)
        return true
    }

    /// The room's ballLeft: points and the banner, as on the Lobby.
    func ballLeft() {
        guard let cell else { return }
        if !cell.isTilted { cell.score(NtaPoints.upstairs) }
        cell.showBanner("UPSTAIRS!")
        cell.sfx(.jackpot)
        cell.haptic(1)
    }
}
