import SpriteKit
import SwiftUI
import UIKit

/// Settings › Easier to see › Ball highlight: a bright ring with a soft glow round every ball on every table (off by
/// default). The ring has dark edges, so it reads on pale art as well as dark. Balls pick it up when they're served.
/// Test it from the command line with the launch argument `-ballHighlight yellow`.
enum BallHighlight: String, CaseIterable, Identifiable {
    case off, yellow, cyan, pink, white

    static let key = "ballHighlight"

    static var current: BallHighlight {
        BallHighlight(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .off
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .off: return "Off"
        case .yellow: return "Yellow"
        case .cyan: return "Cyan"
        case .pink: return "Pink"
        case .white: return "White"
        }
    }

    /// sRGB, 0…1 (Window Seat's renderer takes the numbers as they are).
    var rgb: SIMD3<Float> {
        switch self {
        case .off: return SIMD3(0, 0, 0)
        case .yellow: return SIMD3(1, 0.92, 0.1)
        case .cyan: return SIMD3(0.1, 0.95, 1)
        case .pink: return SIMD3(1, 0.25, 0.85)
        case .white: return SIMD3(1, 1, 1)
        }
    }

    var color: Color { Color(uiColor) }
    private var uiColor: UIColor { UIColor(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1) }

    // The ring's shape, in ball radii. WsShaders.metal › ws_ring draws the same one.
    static let extent: CGFloat = 2.5
    private static let inner: CGFloat = 1.25, outer: CGFloat = 1.62, edge: CGFloat = 0.1

    private static var images: [BallHighlight: UIImage] = [:]
    private static var textures: [BallHighlight: SKTexture] = [:]

    /// The ring's picture: 2 × `extent` ball radii across, clear in the middle.
    var image: UIImage {
        if let made = Self.images[self] { return made }
        let r: CGFloat = 40, half = r * Self.extent, c = CGPoint(x: half, y: half)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let made = UIGraphicsImageRenderer(size: CGSize(width: half * 2, height: half * 2), format: format).image { ctx in
            let g = ctx.cgContext
            let glow = [uiColor.withAlphaComponent(0.55).cgColor, uiColor.withAlphaComponent(0).cgColor] as CFArray
            if let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glow, locations: [0, 1]) {
                g.drawRadialGradient(fade, startCenter: c, startRadius: r * Self.outer, endCenter: c, endRadius: half, options: [])
            }
            func ring(_ from: CGFloat, _ to: CGFloat, _ color: UIColor) {
                let mid = r * (from + to) / 2
                g.setStrokeColor(color.cgColor)
                g.setLineWidth(r * (to - from))
                g.strokeEllipse(in: CGRect(x: c.x - mid, y: c.y - mid, width: mid * 2, height: mid * 2))
            }
            ring(Self.inner - Self.edge, Self.outer + Self.edge, UIColor(white: 0, alpha: 0.8))
            ring(Self.inner, Self.outer, uiColor)
        }
        Self.images[self] = made
        return made
    }

    /// Puts the ring on a ball's look (not its physics node), so it lifts, grows and fades with the ball. Does nothing
    /// while the setting is off.
    static func attach(to look: SKNode, radius: CGFloat) {
        let choice = current
        guard choice != .off else { return }
        let texture = textures[choice] ?? SKTexture(image: choice.image)
        textures[choice] = texture
        let ring = SKSpriteNode(texture: texture)
        ring.size = CGSize(width: radius * extent * 2, height: radius * extent * 2)
        ring.zPosition = 0.05
        ring.name = "ballHighlight"
        look.addChild(ring)
    }
}

/// The setting: a swatch for each choice, over a ball on dark and pale art.
struct BallHighlightPicker: View {
    @Binding var choice: BallHighlight

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ball highlight: \(choice.name)")
            HStack(spacing: 0) {
                sample(on: Color(red: 0.07, green: 0.08, blue: 0.16))
                sample(on: Color(red: 0.93, green: 0.88, blue: 0.76))
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(BallHighlight.allCases) { swatch($0) }
            }
        }
        .padding(.vertical, 4)
    }

    private func sample(on back: Color) -> some View {
        ZStack {
            back
            Image(uiImage: UIImage(named: "ball") ?? UIImage()).resizable().frame(width: 26, height: 26)   // a loose PNG, not in the asset catalog
            if choice != .off {
                Image(uiImage: choice.image).resizable()
                    .frame(width: 26 * BallHighlight.extent, height: 26 * BallHighlight.extent)
            }
        }
        .frame(height: 76)
    }

    private func swatch(_ c: BallHighlight) -> some View {
        Button { choice = c } label: {
            ZStack {
                if c == .off {
                    Image(systemName: "circle.slash").font(.system(size: 26)).foregroundStyle(.secondary)
                } else {
                    Circle().fill(c.color).frame(width: 28, height: 28)
                }
                if c == choice { Circle().stroke(.primary, lineWidth: 2.5).frame(width: 38, height: 38) }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.name)
        .accessibilityAddTraits(c == choice ? .isSelected : [])
    }
}
