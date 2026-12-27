// Window Seat's renderer. The table was path traced once per lamp (tools/ws_render.py), so a frame is the sum of those
// pictures, each times its lamp's colour now: real light, bounce and reflections included. On top go the ball (ray traced
// against that same frame), the score drums and the message glass, then bloom and a tone curve.
#include <metal_stdlib>
using namespace metal;

struct WsFrame {
    float4 view;          // canvas -> clip: scale x, scale y, offset x, offset y   (canvas: x from -aspect/2, y 0..1 down)
    float4 cam;           // position, k = half / tan(fov / 2)
    float4 tilt;          // sin, cos, canvas aspect, seconds
    float4 room;          // colour of the room's soft light (rgb), exposure
    float4 flash;         // lightning colour, bloom
    float4 facade;        // y, z, sin lean, cos lean
    float4 size;          // target width, height, balls, pixels per canvas height
    float4 fade;          // darkness (rgb multiply), vignette
    float4 torch;         // the visitor's torch: x, y, radius, how much brighter it is in it
    float4 box[9];        // where the moving parts are (canvas x, y, width, height)
    float4 gone[3];       // how much of the still picture each one has replaced
    float4 dim;           // Settings: how much darker the table art is
};
struct WsBall { float4 at; float4 was; };                  // xyz, radius; previous xyz, on a ramp
struct WsQuad { float4 rect; float4 color; float4 more; float4 h0, h1, h2; };   // more.w: -1 a moving part's own picture, else which boxes to leave open (bits)
struct WsOut { float4 pos [[position]]; float2 uv; float2 cv; };

constexpr sampler wsLin(filter::linear, mip_filter::linear, address::clamp_to_edge);

vertex WsOut ws_quad(uint i [[vertex_id]], constant WsFrame &f [[buffer(0)]], constant WsQuad &q [[buffer(1)]]) {
    float2 c = float2(i & 1, i >> 1);
    WsOut o; o.uv = c; o.cv = q.rect.xy + c * q.rect.zw;
    o.pos = float4(o.cv.x * f.view.x + f.view.z, 1 - 2 * o.cv.y * f.view.y + f.view.w, 0, 1);
    return o;
}
/// A quad given by its four corners' homography is drawn by covering its bounding rect and mapping back.
static float2 mapped(float2 cv, constant WsQuad &q) {
    float3 p = float3(cv, 1);
    float w = dot(q.h2.xyz, p);
    return float2(dot(q.h0.xyz, p), dot(q.h1.xyz, p)) / w;
}
static float inside(float2 cv, float4 r) { float2 a = min(cv - r.xy, r.xy + r.zw - cv); return saturate(min(a.x, a.y) / .0035); }
/// How much of this picture to use here: a moving part is drawn from its own pictures, blended into the still one at the edges.
static float held(float2 cv, constant WsFrame &f, constant WsQuad &q) {
    if (q.more.w < 0) return inside(cv, q.rect);
    float k = 1;
    for (uint bits = uint(q.more.w), i = 0; bits != 0; bits >>= 1, i++) if (bits & 1) k *= 1 - f.gone[i / 4][i % 4] * inside(cv, f.box[i]);
    return k;
}
/// One lamp's picture. Stored as cube roots.
fragment float4 ws_light(WsOut in [[stage_in]], constant WsFrame &f [[buffer(0)]], constant WsQuad &q [[buffer(1)]], texture2d<float> t [[texture(0)]]) {
    float3 c = t.sample(wsLin, in.uv).rgb;
    return float4(c * c * c * q.color.rgb * held(in.cv, f, q), 0);
}
/// A window: its light, with whoever is home as a shadow on the curtain. more: sheet row, frame, how solid
fragment float4 ws_window(WsOut in [[stage_in]], constant WsFrame &f [[buffer(0)]], constant WsQuad &q [[buffer(1)]], texture2d<float> t [[texture(0)]], texture2d<float> people [[texture(1)]]) {
    float3 c = t.sample(wsLin, in.uv).rgb;
    c = c * c * c * q.color.rgb;
    float2 w = mapped(in.cv, q);
    if (all(w > 0) && all(w < 1)) {
        float2 e = clamp(w, float2(.004), float2(.996));
        float s = people.sample(wsLin, float2((q.more.y + e.x) / 9, (q.more.x + e.y) / 6)).r;
        c *= mix(1.0, s, q.more.z);
    }
    return float4(c * held(in.cv, f, q), 0);
}

// ---- geometry
static float3 rayFor(float2 cv, constant WsFrame &f) {
    float2 p = float2(cv.x, .5 - cv.y) / f.cam.w * 1.0;
    return normalize(float3(p.x, f.tilt.x + p.y * f.tilt.y, -f.tilt.y + p.y * f.tilt.x));
}
static float3 onCanvas(float3 w, constant WsFrame &f) {       // canvas x, y, depth
    float3 d = w - f.cam.xyz;
    float z = d.y * f.tilt.x - d.z * f.tilt.y, up = d.y * f.tilt.y + d.z * f.tilt.x, k = f.cam.w / z;
    return float3(d.x * k, .5 - up * k, z);
}
static float2 canvasToTarget(float2 cv, constant WsFrame &f) {
    float2 c = float2(cv.x * f.view.x + f.view.z, 1 - 2 * cv.y * f.view.y + f.view.w);
    return float2(c.x * .5 + .5, .5 - c.y * .5);
}
static float3 seen(float3 w, float t, float bend, constant WsFrame &f, texture2d<float> scene) {
    float3 c = onCanvas(w, f);
    if (c.z < 100) return 0;
    float lod = log2(max(1.0, t * .13 * bend * f.size.w / 2868 + .7));
    return scene.sample(wsLin, clamp(canvasToTarget(c.xy, f), .002, .998), level(lod)).rgb;
}

/// How far a point is inside a flipper's outline (negative inside), for a flipper standing 26 high in front of the ball.
static float flipperOutline(float2 p, float4 a) {              // pivot xy, direction xy
    float2 d = p - a.xy; float u = clamp(dot(d, a.zw), 0.0, 80.0);
    return length(d - a.zw * u) - mix(12.0, 6.0, u / 80);
}
struct WsFlip { float4 left, right; };
/// Settings: dim the table art. The playfield goes darker; the flippers, anything lit and the building across the back stay.
static float dimmed(float3 c, float3 ray, float2 floorAt, constant WsFrame &f, constant WsFlip &fl) {
    if (f.dim.x <= 0) return 1;
    float2 top = (f.cam.xyz - ray * ((f.cam.z - 26) / ray.z)).xy;
    float2 mid = (top + floorAt) * .5;
    float o = min(min(flipperOutline(top, fl.left), flipperOutline(top, fl.right)), min(flipperOutline(mid, fl.left), flipperOutline(mid, fl.right)));
    float keep = max(saturate(1 - o / 2), smoothstep(.45, 1.1, max3(c.r, c.g, c.b)));
    keep = max(keep, smoothstep(f.facade.x - 40, f.facade.x, floorAt.y));
    return 1 - f.dim.x * (1 - keep);
}
fragment float4 ws_base(WsOut in [[stage_in]], constant WsFrame &f [[buffer(0)]], constant WsBall *balls [[buffer(2)]], constant WsFlip &fl [[buffer(3)]], texture2d<float> a [[texture(0)]]) {
    float3 c = a.sample(wsLin, canvasToTarget(in.cv, f), level(0)).rgb;
    float3 d = rayFor(in.cv, f);
    float2 g = (f.cam.xyz - d * (f.cam.z / d.z)).xy;           // the playfield point behind this pixel
    float s = 1;
    for (int i = 0; i < int(f.size.z); i++) {
        float3 b = balls[i].at.xyz; float R = balls[i].at.w;
        float2 e = g - b.xy; float l2 = dot(e, e) + b.z * b.z;
        s *= 1 - .88 * saturate(b.z / sqrt(l2) * R * R / l2 * 1.25);
    }
    float lit = 1 + f.torch.w * exp(-pow(distance(g, f.torch.xy) / f.torch.z, 4.0));
    return float4(c * s * lit * dimmed(c, d, g, f, fl), 1);
}
fragment float4 ws_over(WsOut in [[stage_in]], constant WsFrame &f [[buffer(0)]], texture2d<float> b [[texture(0)]], texture2d<float> alpha [[texture(1)]]) {
    float3 d = rayFor(in.cv, f); float2 g = (f.cam.xyz - d * ((f.cam.z - 40) / d.z)).xy;
    float lit = 1 + f.torch.w * exp(-pow(distance(g, f.torch.xy) / f.torch.z, 4.0));
    return float4(b.sample(wsLin, canvasToTarget(in.cv, f), level(0)).rgb * lit, alpha.sample(wsLin, in.uv).r);
}

// ---- the ball
static float3 panel(float3 r, float3 to, float w, float3 c) { return c * exp(-pow(max(0.0, 1 - dot(r, normalize(to))) / w, 2.0)); }
static float3 around(float3 P, float3 r, float R, float bend, constant WsFrame &f, texture2d<float> scene) {
    float best = 1e9; float3 hit = 0;
    float wallTop = 128;
    if (abs(r.x) > 1e-4) {                                     // the cabinet's sides
        float t = ((r.x > 0 ? 612.0 : 8.0) - P.x) / r.x; float3 h = P + r * t;
        if (t > 0 && h.z > 0 && h.z < wallTop) { best = t; hit = h; }
    }
    if (r.z < -1e-4) { float t = -P.z / r.z; if (t < best) { best = t; hit = P + r * t; } }
    float3 n = float3(0, -f.facade.w, f.facade.z), o = float3(0, f.facade.x, f.facade.y);   // the building across the yard
    float dn = dot(r, n);
    if (dn < -1e-3) {
        float t = dot(o - P, n) / dn; float3 h = P + r * t; float along = (h.z - f.facade.y) / f.facade.w;
        if (t > 0 && t < best && along > -5 && along < 350 && h.x > -50 && h.x < 660) { best = t; hit = h; }
    }
    if (best < 1e8 && hit.y > -20) {
        float3 c = seen(hit, best, bend, f, scene);
        float touch = r.z < 0 ? 1 - .9 * exp(-best / R * 1.1) : 1;   // its own shadow, where it meets the floor
        return c * touch;
    }
    // the room: night at a window, and the long soft lamps over the table
    float3 c = f.room.rgb * (float3(.05, .07, .11) + float3(.03, .04, .06) * saturate(r.z));
    c += panel(r, float3(-800, 300, 1300), .045, f.room.rgb * float3(.75, .95, 1.2) * 1.5);
    c += panel(r, float3(850, -200, 1100), .020, f.room.rgb * float3(1.3, 1.0, .7) * 1.6);
    c += panel(r, float3(0, 800, 1150), .012, f.room.rgb * float3(.9, 1.0, 1.2) * 1.8);
    c += panel(r, float3(0, 900, 1500), .10, f.flash.rgb * 5);
    return c;
}
fragment float4 ws_ball(WsOut in [[stage_in]], constant WsFrame &f [[buffer(0)]], constant WsBall &b [[buffer(2)]], constant WsQuad &q [[buffer(1)]], constant WsFlip &fl [[buffer(3)]],
                        texture2d<float> scene [[texture(0)]], texture2d<float> depthA [[texture(1)]], texture2d<float> depthB [[texture(2)]]) {
    float3 ray = rayFor(in.cv, f), eye = f.cam.xyz;
    float R = b.at.w, moved = distance(b.at.xyz, b.was.xyz);
    int n = moved < 3 ? 1 : moved < 12 ? 3 : 6;
    float2 tuv = float2(in.cv.x / f.tilt.z + .5, in.cv.y);
    float zA = depthA.sample(wsLin, tuv).r * 1800 + 800, zB = depthB.sample(wsLin, tuv).r * 1800 + 800;
    float px = f.cam.z / (f.cam.w * f.size.w);                 // one pixel, in table points, about
    float4 sum = 0;
    for (int i = 0; i < n; i++) {
        float3 c = mix(b.at.xyz, b.was.xyz, n == 1 ? 0.0 : (i + .5) / n * .8);
        float3 oc = eye - c; float B = dot(oc, ray), C = dot(oc, oc) - R * R, D = B * B - C;
        float rim = R - sqrt(max(0.0, dot(oc, oc) - B * B));   // how far inside the edge the ray passes
        float cover = saturate(rim / px + .5);
        if (cover <= 0) continue;
        float t = -B - sqrt(max(D, 0.0)); float3 P = eye + ray * t, N = normalize(P - c);
        float z = (P.y - eye.y) * f.tilt.x - (P.z - eye.z) * f.tilt.y;
        cover *= smoothstep(-2.5, .5, zA - z);                 // behind a wall, a post, a bumper
        bool inFront = z < zB - 1;
        if (q.more.x > .5 && !inFront) continue;               // second time round: only what's in front of the ramps
        if (b.at.y < 330 && b.was.w < .5) {                    // the flippers move, so they aren't in the depth picture
            float2 back = -ray.xy / -ray.z; float hide = 0;
            for (int k = 0; k < 5; k++) { float h = mix(P.z, 26.0, k / 4.0); if (h < P.z) break; float2 g = P.xy + back * (h - P.z); hide = max(hide, saturate(.5 - min(flipperOutline(g, fl.left), flipperOutline(g, fl.right)) / px)); }
            cover *= 1 - hide;
        }
        float3 r = reflect(ray, N); float fr = pow(1 - saturate(-dot(ray, N)), 5.0);
        float3 col = around(P, r, R, 1 / max(.12, -dot(ray, N)), f, scene) * mix(float3(.86, .87, .89), float3(1), fr);
        sum += float4(col, 1) * cover;
    }
    return sum / n;
}

// ---- the score drums and the message glass
/// more: the number showing (with its turning fraction), 0, 0, 0
fragment float4 ws_drum(WsOut in [[stage_in]], constant WsQuad &q [[buffer(1)]], texture2d<float> digits [[texture(0)]]) {
    float2 w = mapped(in.cv, q);
    if (any(w < 0) || any(w > 1)) return 1;
    float a = asin(clamp((w.y - .5) * 1.75, -.99, .99)) / 1.12;
    float at = q.more.x + a; float cell = floor(at + .5), in01 = at + .5 - cell; cell = cell - 10 * floor(cell / 10);
    float ink = digits.sample(wsLin, float2(clamp(w.x, .02, .98), (cell + clamp(in01, .01, .99)) / 10)).r;
    return float4(float3(1 - ink * .96), 1);
}
fragment float4 ws_glass(WsOut in [[stage_in]], constant WsQuad &q [[buffer(1)]], texture2d<float> words [[texture(0)]]) {
    float2 w = mapped(in.cv, q);
    if (any(w < 0) || any(w > 1)) return 0;
    float s = words.sample(wsLin, w).r, halo = words.sample(wsLin, w, level(3)).r;
    float2 g = fract(w * float2(224, 40)) - .5; float dots = .72 + .5 * smoothstep(.55, .2, length(g));
    return float4(q.color.rgb * (s * dots + halo * .16), 0);
}

// ---- the lens
struct WsFull { float4 pos [[position]]; float2 uv; };
vertex WsFull ws_full(uint i [[vertex_id]]) { float2 c = float2((i << 1) & 2, i & 2); WsFull o; o.uv = c; o.pos = float4(c.x * 2 - 1, 1 - c.y * 2, 0, 1); return o; }
static float3 soft(texture2d<float> t, float2 uv, float lod) {
    float2 s = float2(t.get_width(), t.get_height()) / exp2(lod), p = uv * s - .5, i = floor(p), r = p - i;
    float2 w0 = (1 - r) * (1 - r) * (1 - r) / 6, w1 = (4 - 6 * r * r + 3 * r * r * r) / 6, w3 = r * r * r / 6, w2 = 1 - w0 - w1 - w3;
    float2 g0 = w0 + w1, g1 = w2 + w3, h0 = (i - .5 + w1 / g0) / s, h1 = (i + 1.5 + w3 / g1) / s;
    return g0.y * (g0.x * t.sample(wsLin, h0, level(lod)).rgb + g1.x * t.sample(wsLin, float2(h1.x, h0.y), level(lod)).rgb) + g1.y * (g0.x * t.sample(wsLin, float2(h0.x, h1.y), level(lod)).rgb + g1.x * t.sample(wsLin, h1, level(lod)).rgb);
}
fragment float4 ws_lens(WsFull in [[stage_in]], constant WsFrame &f [[buffer(0)]], texture2d<float> c [[texture(0)]]) {
    float3 x = c.sample(wsLin, in.uv, level(0)).rgb;
    float e = f.flash.w, base = log2(f.size.w / 2868);
    x = x * (1 - e) + e * (.40 * soft(c, in.uv, 3 + base) + .34 * soft(c, in.uv, 4.6 + base) + .26 * soft(c, in.uv, 6.2 + base));
    x *= f.room.w * f.fade.rgb;
    float2 v = in.uv - .5; x *= 1 - f.fade.w * dot(v, v);
    float pk = max3(x.r, x.g, x.b), s = .70, d = 1 - s, np = pk < s ? pk : 1 - d * d / (pk + d - s);
    float3 y = x * np / max(pk, 1e-5); y = mix(y, float3(np), 1 - 1 / (.12 * (pk - np) + 1));
    y = select(1.055 * pow(max(y, 1e-6), 1 / 2.4) - .055, y * 12.92, y <= .0031308);
    float g = fract(sin(dot(in.pos.xy + fract(f.tilt.w) * 61, float2(12.9898, 78.233))) * 43758.5453) - .5;
    return float4(saturate(y + g * (1.6 / 255)), 1);
}

/// The ball highlight: the same ring as BallHighlight.swift, in ball radii (the quad is 2.5 radii each way).
fragment float4 ws_ring(WsOut in [[stage_in]], constant WsQuad &q [[buffer(1)]]) {
    float d = length(in.uv - .5) * 5, a = max(fwidth(d), .001);
    float body = smoothstep(1.25 - a, 1.25 + a, d) * (1 - smoothstep(1.62 - a, 1.62 + a, d));
    float edge = smoothstep(1.15 - a, 1.15 + a, d) * (1 - smoothstep(1.72 - a, 1.72 + a, d)) * .8;
    float glow = d > 1.62 ? .55 * saturate((2.5 - d) / .88) : 0;
    float4 c = float4(q.color.rgb, 1) * glow;
    c = c * (1 - edge) + float4(0, 0, 0, edge);
    c = c * (1 - body) + float4(q.color.rgb, 1) * body;
    return c * q.color.a;
}
