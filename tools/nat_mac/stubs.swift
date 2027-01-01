// Stand-ins for the parts of Pinball Lab that The Naturalist's Mac build leaves out.
import SpriteKit
nonisolated enum LabFast { static let headless = true, show = false; static var isOn: Bool { true } }
@MainActor protocol RendererHostedScene: SKScene { var hostView: UIView? { get set } }
enum CameraMode: String, CaseIterable {
    case flying, wide, topDown
    var label: String { rawValue.capitalized }
    var next: CameraMode { self == .flying ? .wide : self == .wide ? .topDown : .flying }
}
enum CameraTuning {
    static let flyingVisibleWidth: CGFloat = 380, wideVisibleWidth: CGFloat = 500, flyingMinVisibleHeight: CGFloat = 780, wideMinVisibleHeight: CGFloat = 1040
    static let horizontalFollow: CGFloat = 0.45, lookAheadTime: CGFloat = 0.12, maxLookAhead: CGFloat = 140, lowerThirdY: CGFloat = 1300 / 3
    static let followRate: CGFloat = 6, deadZone: CGFloat = 6, margin: CGFloat = 12, hudHeight: CGFloat = 56
}
nonisolated(unsafe) var labRandom = SystemRandomNumberGenerator()
/// The Shot Lab's host needs the whole app (GreyInvasionPinball/Naturalist/NatLab.swift).
@MainActor enum NatLab { static var journal: FieldJournal { .shared }; static func startIfLaunched(_ scene: NatTableScene, open: @escaping () -> Void) {} }
