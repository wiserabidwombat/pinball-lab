#if DEBUG
import CryptoKit
import Foundation
import SpriteKit

/// 2026-12-24: a table's layout as one short code, so the lab can tell whether the shot timings in PlayLabWindows were
/// measured on the table as it is now. Every Shot Lab and Play Lab report carries it, tools/shotlab_windows.py writes it
/// beside the timings it makes, and tools/lab_health.py compares the two ("shot timings stale, sweep again").
///
/// It covers what a ball can touch when the lab takes the table over: every fixed physics body (its shape, place, turn,
/// scale, bounce, friction and masks), the flippers, and gravity. Not the balls and other loose bodies. It can't see what
/// lives only in code: flipper speeds, ramp paths, magnets, a scoop's catch rule.
nonisolated struct LabLayout: Codable {
    let hash: String
    /// One line per body, sorted: compare two of these to see which parts changed.
    let bodies: [String]

    /// `-shotlab-start layout`: print the layout and quit (tools/shotlab_run.sh <table> "" "" layout).
    static var isWanted: Bool { UserDefaults.standard.string(forKey: "shotlab-start") == "layout" }

    /// `-shotlab-start walls`: write every fixed body's whole shape to ShotLab/walls-<layout code>.json and quit, for
    /// tools/shotlab_leaks.py (it plans the wall-leak test's shots from the real walls).
    static var wallsWanted: Bool { UserDefaults.standard.string(forKey: "shotlab-start") == "walls" }

    struct Shape: Codable {
        let category: UInt32, collision: UInt32
        let kind: Int                 // SpriteKit's: 1 circle, 2 box, 3 polygon, 4 one line, 5 a chain of lines, 6 a loop
        let radius: Double?           // circle
        let points: [[Double]]        // in the scene; a circle's center, a box's four corners
    }

    private struct Walls: Codable {
        let table: String, layout: String
        let shapes: [Shape]
        // 2026-12-28, for a table of another size: its area, its ball, and the lines a ball is lost across.
        var world: [Double]? = nil
        var ball: Double? = nil
        var drains: [[Double]]? = nil
        var plunger: [Double]? = nil
    }

    @MainActor static func saveWallsAndQuit(_ host: ShotLabHost, layout: LabLayout?) -> Never {
        guard let scene = host as? SKScene, let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { exit(1) }
        var shapes: [Shape] = []
        func visit(_ node: SKNode) {
            if let body = node.physicsBody, !body.pinned, !body.isDynamic || body.mass == 0 {
                shapes += whole(body, on: node, in: scene)
            }
            node.children.forEach(visit)
        }
        visit(scene)
        let code = layout?.hash ?? "none"
        let url = URL(fileURLWithPath: home).appendingPathComponent("Documents/GreyInvasionPinball/ShotLab/walls-\(code).json")
        do {
            let w = host.shotLabWorld, drains = host.shotLabDrains.map { [$0.a.x, $0.a.y, $0.b.x, $0.b.y].map(Double.init) }
            try JSONEncoder().encode(Walls(table: host.shotLabTableName, layout: code, shapes: shapes,
                                           world: w == CGRect(x: 0, y: 0, width: 600, height: 1300) ? nil : [w.minX, w.minY, w.width, w.height].map(Double.init),
                                           ball: (host.shotLabBallRadius ?? (host as? PlayLabHost)?.playLabBallRadius).map(Double.init), drains: drains.isEmpty ? nil : drains, plunger: host.shotLabPlungerRest.map { [Double($0.x), Double($0.y)] })).write(to: url)
            print("SHOT LAB: walls saved to \(url.path)")
        } catch { print("SHOT LAB: walls not saved: \(error)") }
        fflush(stdout)
        exit(0)
    }

    /// A what-if: takes out every wall and post that lies inside `area`. Returns how many.
    @MainActor static func takeOut(_ area: CGRect, in scene: SKScene) -> Int {
        var gone = 0
        func visit(_ node: SKNode) {
            if let body = node.physicsBody, !body.pinned, !body.isDynamic || body.mass == 0 {
                let points = whole(body, on: node, in: scene).flatMap(\.points)
                if !points.isEmpty, points.allSatisfy({ area.contains(CGPoint(x: $0[0], y: $0[1])) }) {
                    node.physicsBody = nil
                    gone += 1
                }
            }
            node.children.forEach(visit)
        }
        visit(scene)
        return gone
    }

    @MainActor private static func whole(_ body: SKPhysicsBody, on node: SKNode, in scene: SKScene) -> [Shape] {
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: body, requiringSecureCoding: false),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let objects = plist["$objects"] as? [Any] else { return [] }
        var kind = 0, radius: Double?, raw: [CGPoint] = []
        for object in objects {
            if let d = object as? [String: Any], let k = d["_shapeType"] as? NSNumber {
                kind = k.intValue
                if let r = d["_radius"] as? NSNumber { radius = r.doubleValue }
            } else if let s = object as? String, s.hasPrefix("{") {
                raw.append(NSCoder.cgPoint(for: s))
            }
        }
        guard let offset = raw.popLast() else { return [] }           // the archive's last point is the body's own offset
        var local = raw
        if kind == 1 { local = [offset] }
        if kind == 2, let size = raw.first {
            let w = size.x / 2, h = size.y / 2
            local = [(-w, -h), (w, -h), (w, h), (-w, h)].map { CGPoint(x: offset.x + $0.0, y: offset.y + $0.1) }
        }
        let points = local.map { p -> [Double] in
            let q = node === scene ? p : node.convert(p, to: scene)
            return [Double(q.x), Double(q.y)]
        }
        return [Shape(category: body.categoryBitMask, collision: body.collisionBitMask, kind: kind, radius: radius, points: points)]
    }

    @MainActor static func measure(_ host: AnyObject) -> LabLayout? {
        guard let scene = host as? SKScene else { return nil }
        var lines: [String] = []
        func visit(_ node: SKNode) {
            // An edge (a wall drawn as a line, no mass) never moves, though it reads as dynamic unless told otherwise.
            if let body = node.physicsBody, !body.isDynamic || body.pinned || body.mass == 0 { lines.append(line(body, on: node, in: scene)) }
            node.children.forEach(visit)
        }
        visit(scene)
        let g = scene.physicsWorld.gravity
        lines.append("gravity \(number(g.dx)) \(number(g.dy))")
        lines.sort()
        return LabLayout(hash: code(lines.joined(separator: "\n")), bodies: lines)
    }

    private static func code(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(5).map { String(format: "%02x", $0) }.joined()
    }

    @MainActor static func printAndQuit(_ layout: LabLayout?) -> Never {
        // A line each: one long line fills the Simulator's console pipe and hangs the launch.
        for body in layout?.bodies ?? [] { print("LAYOUT BODY " + body) }
        print("LAYOUT HASH " + (layout?.hash ?? "none"))
        fflush(stdout)
        exit(0)
    }

    private static func number(_ v: some BinaryFloatingPoint) -> String {
        let s = String(format: "%.3f", Double(v))
        return s == "-0.000" ? "0.000" : s
    }

    /// A full turn more or less is the same place: Grand Tour's targets read 2.618 in the Shot Lab and -3.665 in the Play Lab.
    private static func angle(_ turn: CGFloat) -> String {
        let s = number(remainder(Double(turn), 2 * Double.pi))
        return s == "-3.142" ? "3.142" : s
    }

    @MainActor private static func line(_ body: SKPhysicsBody, on node: SKNode, in scene: SKScene) -> String {
        var scaleX: CGFloat = 1, scaleY: CGFloat = 1, turn: CGFloat = 0
        var n: SKNode? = node
        while let m = n, m !== scene {
            scaleX *= m.xScale
            scaleY *= m.yScale
            turn += m.zRotation
            n = m.parent
        }
        let at = node === scene ? .zero : node.convert(CGPoint.zero, to: scene)
        return [body.pinned ? "flipper" : "fixed", "at", number(at.x), number(at.y), "turn", angle(turn),
                "scale", number(scaleX), number(scaleY), "masks", String(body.categoryBitMask), String(body.collisionBitMask),
                "bounce", number(body.restitution), "friction", number(body.friction),
                "shape", shape(body)].joined(separator: " ")
    }

    /// SpriteKit gives no way to ask a body for its shape, but its archive holds it: the kind of shape, a circle's radius,
    /// and every point of a path, a box or an edge, in order.
    private static func shape(_ body: SKPhysicsBody) -> String {
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: body, requiringSecureCoding: false),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let objects = plist["$objects"] as? [Any] else { return "area \(number(body.area))" }
        var parts: [String] = []
        for object in objects {
            if let d = object as? [String: Any], let kind = d["_shapeType"] as? NSNumber {
                parts.append("kind\(kind)")
                if let r = d["_radius"] as? NSNumber { parts.append("r" + number(r.doubleValue)) }
            } else if let s = object as? String, s.hasPrefix("{") {
                parts.append(s.dropFirst().dropLast().split(separator: ",")
                    .map { number(Double($0.trimmingCharacters(in: .whitespaces)) ?? 0) }.joined(separator: ","))
            }
        }
        let all = parts.joined(separator: " ")
        // A long wall: its first points say which one it is, the code covers the rest.
        return parts.count <= 8 ? all : parts.prefix(5).joined(separator: " ") + " … \(parts.count) parts, code \(code(all))"
    }
}
#endif
