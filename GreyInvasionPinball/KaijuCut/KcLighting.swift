// Pinball Lab Table 13 (Kaiju Protocol: Claude Cut), T13 M2 v3: live light. One rig feeds everything that catches light:
// - SpriteKit's SKLightNodes light the normal-mapped parts (the flippers and the plunger from M2 v2's _n maps), the way
//   Grand Tour lit its bumper caps (TourLighting: each light carries an equal share of the ambient, so a lit sprite
//   looks exactly as it did unlit while every light is dark, and a flash peaks at 0.45).
// - The same lights tint the chrome ball's rim (KcBallShader), from the side they're on.
// The ball itself is drawn the way Window Seat (Table 16) draws its ball: every pixel works out the ray that bounces off
// the sphere toward the eye. Down-going rays read the table's own painting where they land (so the ball carries the
// real table under it, and it slides across the chrome as the ball rolls); up-going rays see the dark room and the
// three soft boxes the table was baked under. Window Seat does this in its own Metal renderer over a per-lamp path-
// traced table; here it's one SKShader over the existing bake, so Table 13 stays on SpriteKit (SKRenderer on devices).
import SpriteKit
import UIKit
import simd

enum KcLighting {
    /// The one light category: every light lights every lit sprite.
    static let category: UInt32 = 1
    /// How fast a light fades with distance (SpriteKit's exponent; Grand Tour's value).
    static let falloff: CGFloat = 1.0
    /// A flash's peak (Grand Tour M5 v6b: 1.0 burned chrome to white; its 0.45 measured only ~7% brighter on these
    /// flippers in the Simulator, so 0.65 here).
    static let peak: Float = 0.65
    /// DEBUG `-kcLightTest`: every light pulses all the time (look checks and the worst-case frame cost).
    nonisolated(unsafe) static var test = false
}

/// The table's live lights. Lights are dark at rest; `flash` lights one and it fades out.
@MainActor
final class KcLightRig {
    /// T13 M3 v4: the four flashers (KcFlashers) light the parts and the ball too, in the colour of each flash.
    enum Source: Int, CaseIterable { case slingLeft, slingRight, launch, skyline, railgun, leftRamp, rightRamp }

    private struct Light {
        let node = SKLightNode()
        let at: CGPoint
        var color: SIMD3<Float>
        let fade: Float            // seconds from full to dark
        var level: Float = 0
        var shown: Float = 0
    }
    private var lights: [Light] = []
    private var testClock: Float = 0

    init(in scene: SKScene) {
        let L = KcLayout.self
        func middle(_ s: [CGPoint]) -> CGPoint {
            CGPoint(x: (s[0].x + s[1].x + s[2].x) / 3, y: (s[0].y + s[1].y + s[2].y) / 3)
        }
        let amber = SIMD3<Float>(1.0, 0.62, 0.26)          // the city burning: the slings' kick
        let cyan = SIMD3<Float>(0.55, 0.86, 1.0)           // the launch: a cold arc up the shooter lane
        lights = [Light(at: middle(L.slingLeft), color: amber, fade: 0.32),
                  Light(at: middle(L.slingRight), color: amber, fade: 0.32),
                  Light(at: CGPoint(x: 570, y: 150), color: cyan, fade: 0.45)]
        for (p, _) in KcFlashers.places() {
            lights.append(Light(at: p, color: SIMD3<Float>(1, 1, 1), fade: 0.38))
        }
        let share = SKColor(white: 1.0 / CGFloat(lights.count), alpha: 1)
        for l in lights {
            l.node.categoryBitMask = KcLighting.category
            l.node.falloff = KcLighting.falloff
            l.node.ambientColor = share
            l.node.lightColor = .black
            l.node.shadowColor = .clear
            l.node.position = l.at
            l.node.zPosition = 40
            scene.addChild(l.node)
        }
    }

    func flash(_ s: Source, strength: Float = 1) {
        let strength = LessFlashing.pick(strength, strength * 0.3)
        lights[s.rawValue].level = max(lights[s.rawValue].level, min(1, strength))
    }

    /// A flash in a colour of its own (the flashers: each event has its colour).
    func flash(_ s: Source, color: SKColor, strength: Float = 1) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        lights[s.rawValue].color = SIMD3<Float>(Float(r), Float(g), Float(b))
        lights[s.rawValue].shown = -1                      // repaint the node in the new colour
        flash(s, strength: strength)
    }

    /// Fades the lights (once a frame).
    func step(dt: CGFloat) {
        let t = Float(dt)
        #if DEBUG
        if KcLighting.test {
            testClock += t
            for i in lights.indices { lights[i].level = 0.5 + 0.5 * sin(testClock * 3 + Float(i) * 2.1) }
        }
        #endif
        for i in lights.indices {
            var l = lights[i]
            if !KcLighting.test { l.level = max(0, l.level - t / l.fade) }
            if l.level != l.shown {                          // only touch the node while it's changing
                let a = CGFloat(l.level * KcLighting.peak)
                l.node.lightColor = SKColor(red: a * CGFloat(l.color.x), green: a * CGFloat(l.color.y),
                                            blue: a * CGFloat(l.color.z), alpha: 1)
                l.shown = l.level
            }
            lights[i] = l
        }
    }

    /// What the lights add to a ball's rim at `p`: a colour and the direction it comes from (unit, or zero).
    func rim(at p: CGPoint) -> (color: SIMD3<Float>, from: SIMD2<Float>) {
        var c = SIMD3<Float>(repeating: 0), d = SIMD2<Float>(repeating: 0)
        for l in lights where l.level > 0 {
            let v = SIMD2<Float>(Float(l.at.x - p.x), Float(l.at.y - p.y))
            let dist = simd_length(v)
            let w = l.level * KcLighting.peak / (1 + (dist / 150) * (dist / 150))
            c += l.color * w * 2.4
            if dist > 1 { d += v / dist * w }
        }
        let n = simd_length(d)
        return (c, n > 1e-4 ? d / n : .zero)
    }

    /// Gives a rendered part its normal map so the lights reach it (nothing happens if the _n image is missing).
    static func light(_ sprite: SKSpriteNode, normal: String) {
        guard UIImage(named: normal) != nil else { return }
        sprite.normalTexture = SKTexture(imageNamed: normal)
        sprite.lightingBitMask = KcLighting.category
    }
}

/// The chrome ball's look (see the top of this file). One shader for every ball and its clear-coat reflection; each
/// sprite tells it where its ball is (a_ball: x, y, height above the floor, 1 for the reflection) and what the live
/// lights add (a_glow: rgb; a_glowDir: the direction they come from).
@MainActor
enum KcBallShader {
    static let shared: SKShader? = make()

    private static func make() -> SKShader? {
        guard UIImage(named: "kc_lower") != nil else { return nil }
        let r = KcTableScene.lowerArtRect
        let u = KcTableScene.upperArtRect
        let s = SKShader(source: source)
        s.uniforms = [
            SKUniform(name: "u_floor", texture: SKTexture(imageNamed: "kc_lower")),
            SKUniform(name: "u_floorRect", vectorFloat4: vector_float4(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height))),
            SKUniform(name: "u_upper", texture: SKTexture(imageNamed: UIImage(named: "kc_upper") != nil ? "kc_upper" : "kc_lower")),
            SKUniform(name: "u_upperRect", vectorFloat4: UIImage(named: "kc_upper") != nil
                ? vector_float4(Float(u.minX), Float(u.minY), Float(u.width), Float(u.height))
                : vector_float4(0, -10000, 1, 1)),                // no upper art: never inside
            SKUniform(name: "u_lean", float: Float(KcTableLayout.oblique)),
            SKUniform(name: "u_gloss", texture: SKTexture(imageNamed: UIImage(named: "kc_gloss") != nil ? "kc_gloss" : "kc_lower")),
            SKUniform(name: "u_glossRect", vectorFloat4: vector_float4(-40, -75, 680, 1415)),
            SKUniform(name: "u_radius", float: Float(KcTableLayout.ballRadius)),
        ]
        s.attributes = [SKAttribute(name: "a_ball", type: .vectorFloat4),
                        SKAttribute(name: "a_glow", type: .vectorFloat4),
                        SKAttribute(name: "a_glowDir", type: .vectorFloat4)]
        return s
    }

    /// (SpriteKit only hands uniforms and textures to main(), and main() must not return early.)
    /// Ball-space notes: the sprite is held upright (KcBall counter-rotates it), so its x is world x and its y is
    /// screen up. The table is drawn in an oblique lean (y + z·K), so the eye looks along (0, K, −1): screen up is
    /// (0, 1, K) and toward the eye is (0, −K, 1), both normalised.
    private static let source = """
    vec3 panel(vec3 r, vec3 to, float w, vec3 c) {
        float k = max(0.0, 1.0 - dot(r, normalize(to))) / w;
        return c * exp(-k * k);
    }
    void main() {
        vec4 tex = texture2D(u_texture, v_tex_coord);
        float cover = tex.a;
        bool mirrored = a_ball.w > 0.5;
        vec2 q = v_tex_coord * 2.0 - 1.0;
        if (mirrored) { q.y = -q.y; }
        float rr = min(dot(q, q), 1.0);
        float K = u_lean, s = sqrt(1.0 + K * K);
        vec3 X = vec3(1.0, 0.0, 0.0), U = vec3(0.0, 1.0, K) / s, E = vec3(0.0, -K, 1.0) / s;
        vec3 N = normalize(q.x * X + q.y * U + sqrt(1.0 - rr) * E);
        vec3 ray = -E;
        float R = u_radius;
        vec3 P = vec3(a_ball.xy, R + a_ball.z) + N * R;
        vec3 r = reflect(ray, N);
        float facing = clamp(dot(N, E), 0.0, 1.0);
        float fr = pow(1.0 - facing, 5.0);

        // what the reflected ray sees, blended softly at the horizon and the cabinet's edge (a whisper of roughness)
        float tSide = 1e9, sideZ = 0.0;
        if (abs(r.x) > 1e-4) {                                   // the cabinet's dark sides, 128 high
            float t = ((r.x > 0.0 ? 600.0 : 0.0) - P.x) / r.x;
            sideZ = P.z + r.z * t;
            if (t > 0.0 && sideZ < 140.0) { tSide = t; }
        }
        vec3 room = mix(vec3(0.02, 0.022, 0.03), vec3(0.30, 0.31, 0.34), clamp(-r.y * 1.5, 0.0, 1.0));   // a sheen toward the player
        room += panel(r, vec3(-200.0, 900.0, 700.0) - P, 0.065, vec3(0.90, 0.94, 1.0) * 1.7);         // the soft boxes
        room += panel(r, vec3(800.0, 300.0, 700.0) - P, 0.040, vec3(1.0, 0.80, 0.55) * 0.6);
        room += panel(r, vec3(284.0, -400.0, 700.0) - P, 0.050, vec3(1.0, 0.95, 0.9) * 0.45);
        float tFloor = -P.z / min(r.z, -0.02);                   // rays at or above the horizon read the far floor, faded out
        vec2 hit = P.xy + r.xy * tFloor;
        vec2 uv = (hit - u_floorRect.xy) / u_floorRect.zw;
        vec2 o = vec2(clamp(tFloor * 0.05, 0.6, 22.0)) / u_floorRect.zw;    // a wider footprint further out: no sparkle
        vec4 t = texture2D(u_floor, clamp(uv + vec2(o.x, o.y * 0.4), 0.001, 0.999))
               + texture2D(u_floor, clamp(uv + vec2(-o.x * 0.4, o.y), 0.001, 0.999))
               + texture2D(u_floor, clamp(uv + vec2(-o.x, -o.y * 0.4), 0.001, 0.999))
               + texture2D(u_floor, clamp(uv + vec2(o.x * 0.4, -o.y), 0.001, 0.999));
        t *= 0.25;
        // T13 G1 v1: the upper table's bake under the lower's fade (the same 4 taps over u_upper)
        vec2 uv2 = (hit - u_upperRect.xy) / u_upperRect.zw;
        vec2 o2 = vec2(clamp(tFloor * 0.05, 0.6, 22.0)) / u_upperRect.zw;
        vec4 t2 = texture2D(u_upper, clamp(uv2 + vec2(o2.x, o2.y * 0.4), 0.001, 0.999))
                + texture2D(u_upper, clamp(uv2 + vec2(-o2.x * 0.4, o2.y), 0.001, 0.999))
                + texture2D(u_upper, clamp(uv2 + vec2(-o2.x, -o2.y * 0.4), 0.001, 0.999))
                + texture2D(u_upper, clamp(uv2 + vec2(o2.x * 0.4, -o2.y), 0.001, 0.999));
        t2 *= 0.25;
        float inside2 = step(0.0, uv2.x) * step(uv2.x, 1.0) * step(0.0, uv2.y) * step(uv2.y, 1.0);
        vec3 dark = mix(vec3(0.035, 0.04, 0.06), t2.rgb, inside2);   // what shows through the lower's fade
        vec3 floorCol = t.rgb + dark * (1.0 - t.a);               // premultiplied: the dark shows through the fade
        float inside = max(step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0), inside2);
        floorCol = mix(dark, floorCol, inside) * (1.0 - 0.9 * exp(-tFloor / R * 1.1)) * 1.05;   // its own shadow at the contact
        vec3 col = mix(floorCol, room, smoothstep(-0.10, 0.02, r.z));
        float wall = (tSide < tFloor || r.z > 0.0) ? smoothstep(140.0, 118.0, sideZ) * smoothstep(-6.0, 6.0, sideZ) : 0.0;
        col = mix(col, vec3(0.03, 0.035, 0.07), wall);
        col *= mix(vec3(0.80, 0.81, 0.83), vec3(1.0), fr);       // polished steel, toward white at the edge

        // the rim: a cool edge all round (so it reads on a dark floor), the city's sodium from the right, and the live lights
        float edge = pow(1.0 - facing, 2.6);
        vec2 side = length(N.xy) > 1e-4 ? normalize(N.xy) : vec2(0.0);
        col += vec3(0.16, 0.22, 0.36) * edge * 0.55;
        col += vec3(1.0, 0.70, 0.40) * edge * 0.20 * clamp(side.x, 0.0, 1.0);
        float lit = length(a_glowDir.xy) > 0.5 ? clamp(dot(side, a_glowDir.xy), 0.0, 1.0) : 1.0;
        col += a_glow.rgb * pow(1.0 - facing, 1.8) * (0.25 + 0.75 * lit);

        if (mirrored) {                                          // the clear coat: a faint copy below, fading away from the contact
            float k = 0.14 * v_tex_coord.y * v_tex_coord.y;
            // T13 G1 v6: the clear coat's gloss under the ball (kc_gloss: the bakes' gloss masks), so the reflection is
            // strong on the coated playfield and inserts and all but gone on matte or metal (one tap, small sprites only)
            vec2 guv = (a_ball.xy - u_glossRect.xy) / u_glossRect.zw;
            float gloss = texture2D(u_gloss, clamp(guv, 0.001, 0.999)).r;
            k *= mix(0.25, 1.8, gloss);
            gl_FragColor = vec4(col * cover * k, cover * k);
        } else {
            gl_FragColor = vec4(min(col, vec3(1.0)) * cover, cover);
        }
    }
    """
}
