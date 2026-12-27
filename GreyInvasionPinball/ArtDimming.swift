import SpriteKit

/// Settings › Easier to see › Dim the table art: darkens the painted table so the ball, flippers and lit lamps stand
/// out (off by default). One black sheet on the camera, just above each table's painted floor and below its lamps and
/// parts. A table reads the setting when it opens. Launch argument for testing: `-artDimming more`.
enum ArtDimming: String, CaseIterable, Identifiable {
    case off, some, more

    static let key = "artDimming"

    static var current: ArtDimming {
        ArtDimming(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .off
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .off: return "Off"
        case .some: return "Some"
        case .more: return "More"
        }
    }

    /// How dark, 0 (as painted) … 1 (black).
    var amount: CGFloat {
        switch self {
        case .off: return 0
        case .some: return 0.4
        case .more: return 0.65
        }
    }

    /// Call once the scene has its camera. `z`: over the table's floor art, under its lamps.
    static func install(in scene: SKScene, z: CGFloat) {
        let choice = current
        guard choice != .off, let camera = scene.camera else { return }
        let sheet = SKSpriteNode(color: .black, size: CGSize(width: 6000, height: 6000))
        sheet.alpha = choice.amount
        sheet.zPosition = z - camera.zPosition
        sheet.name = "artDimming"
        camera.addChild(sheet)
    }

    /// For painted floors raised above the sheet (the Naturalist's pond).
    static func dim(_ art: SKSpriteNode) {
        let choice = current
        guard choice != .off else { return }
        art.color = .black
        art.colorBlendFactor = choice.amount
    }
}
