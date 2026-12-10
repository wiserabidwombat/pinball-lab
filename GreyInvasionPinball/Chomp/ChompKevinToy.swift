// Pinball Lab Table 07 (CHOMP!), M8 v1 (plan step 10): Kevin's bash toy — Kevin rising up through the rowboat.
// Art: ChompArt/chomp_kevin (tools/chomp_art_kevin.py). He comes up while the boat is the shot to make (its lamp lit)
// and sinks back when it isn't; a boat hit while he's up gives him a bonk. Visual only: the boat's captive ball still
// scores the shot, and nothing here touches physics.
import SpriteKit

final class ChompKevinToy: SKNode {
    private let kevin = SKSpriteNode(imageNamed: "chomp_kevin")
    private let crop = SKCropNode()
    /// Where he stands fully up (his sprite's centre, relative to this node) and how far below that he hides.
    private let upY: CGFloat
    private let hiddenY: CGFloat
    private(set) var isUp = false

    /// `centre`: where he stands when up; `window`: the part of the boat he shows through (world rect).
    init(centre: CGPoint, window: CGRect) {
        let size = CGSize(width: 76, height: 92)
        upY = 0
        hiddenY = -size.height - 4
        super.init()
        position = centre
        zPosition = 1.5
        let mask = SKSpriteNode(color: .white, size: window.size)
        mask.position = CGPoint(x: window.midX - centre.x, y: window.midY - centre.y)
        crop.maskNode = mask
        addChild(crop)
        kevin.size = size
        kevin.position = CGPoint(x: 0, y: hiddenY)
        crop.addChild(kevin)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Up while `want` (the boat's lamp lit); he rises in 0.35 s and sinks in 0.5 s.
    func set(up want: Bool) {
        guard want != isUp else { return }
        isUp = want
        kevin.removeAction(forKey: "rise")
        let move = SKAction.moveTo(y: want ? upY : hiddenY, duration: want ? 0.35 : 0.5)
        move.timingMode = want ? .easeOut : .easeIn
        kevin.run(move, withKey: "rise")
    }

    /// A boat hit while he's up: a quick squash and wobble.
    func bash() {
        guard isUp else { return }
        kevin.removeAction(forKey: "bash")
        kevin.setScale(1)
        kevin.zRotation = 0
        let squash = SKAction.sequence([.scaleX(to: 1.12, y: 0.86, duration: 0.06), .scale(to: 1, duration: 0.12)])
        let wobble = SKAction.sequence([.rotate(toAngle: 0.12, duration: 0.05), .rotate(toAngle: -0.09, duration: 0.08),
                                        .rotate(toAngle: 0.04, duration: 0.07), .rotate(toAngle: 0, duration: 0.06)])
        kevin.run(.group([squash, wobble]), withKey: "bash")
    }

    /// New game / attract: down, no wobble.
    func reset() {
        isUp = false
        kevin.removeAllActions()
        kevin.setScale(1)
        kevin.zRotation = 0
        kevin.position = CGPoint(x: 0, y: hiddenY)
    }
}
