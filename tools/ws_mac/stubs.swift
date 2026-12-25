import SpriteKit
nonisolated enum LabFast { static let headless = true, show = false; static var isOn: Bool { true } }
@MainActor protocol RendererHostedScene: SKScene { var hostView: UIView? { get set } }
enum CameraMode: String, CaseIterable { case flying, wide, topDown }
nonisolated(unsafe) var labRandom = SystemRandomNumberGenerator()
