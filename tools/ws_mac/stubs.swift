import SpriteKit
nonisolated enum LabFast { static let headless = true, show = false; static var isOn: Bool { true } }
@MainActor protocol RendererHostedScene: SKScene { var hostView: UIView? { get set } }
enum CameraMode: String, CaseIterable { case flying, wide, topDown }
nonisolated(unsafe) var labRandom = SystemRandomNumberGenerator()
/// The Shot Lab's host needs the whole app (GreyInvasionPinball/WindowSeat/WsLab.swift).
@MainActor enum WsLab { static let isLaunched = false; static func startIfLaunched(_ scene: WsScene, open: @escaping () -> Void) {} }
