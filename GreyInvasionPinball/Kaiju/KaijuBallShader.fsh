// Table 12 (Kaiju Protocol): Real-time Crystal Caliburn-inspired mirror-chrome steel pinball shader.
// Pure procedural spherical chrome reflection with smooth anti-aliased edge (zero texture ring artifact),
// high-contrast silver-to-graphite horizon wrap, moving overhead specular catchlights, live playfield
// zone bounce, and crisp silhouette separation against both dark and bright artwork at 120 fps.

void main() {
    // Map sprite UV to unit sphere disc with a clean anti-aliased edge
    vec2 p = (v_tex_coord - 0.5) * 2.12;
    float r2 = dot(p, p);
    float r = sqrt(r2);
    float alpha = 1.0 - smoothstep(0.92, 1.0, r);
    if (alpha <= 0.004) {
        gl_FragColor = vec4(0.0);
        return;
    }

    float nz = sqrt(max(0.001, 1.0 - min(r2, 0.999)));
    vec3 N = normalize(vec3(p.x, p.y, nz));
    vec3 V = vec3(0.0, 0.0, 1.0);
    vec3 R = reflect(-V, N);

    // Ball normalized table coordinates (0..1, 0..1)
    vec2 ballUV = u_ball_uv;

    // 1. Curved chrome environment map (shifts smoothly as the ball rolls across the table)
    // Classic mirror-chrome pinball signature: bright silver dome -> sharp dark graphite horizon -> warm steel lower bounce
    float horizonTilt = (ballUV.x - 0.5) * 0.18 * R.x + (ballUV.y - 0.5) * 0.22;
    float h = R.y + horizonTilt;

    // Upper silver-white dome reflecting the cabinet glass & arcade ceiling
    vec3 skyBright = vec3(0.95, 0.97, 1.0);
    vec3 skyMid    = vec3(0.76, 0.81, 0.88);
    // Deep steel-graphite horizon band (the key visual cue that makes chrome read as real polished steel)
    vec3 horizonDark = vec3(0.14, 0.17, 0.23);
    // Lower polished steel floor reflection
    vec3 floorSteel  = vec3(0.56, 0.61, 0.69);

    vec3 col;
    if (h >= 0.0) {
        // Upper hemisphere: crisp transition from dark horizon up into bright liquid silver
        float t = smoothstep(0.0, 0.42, h);
        col = mix(horizonDark, skyMid, smoothstep(0.0, 0.14, h));
        col = mix(col, skyBright, t);
    } else {
        // Lower hemisphere: dark horizon band curving down into bright reflected steel belly
        float t = smoothstep(0.0, -0.32, h);
        col = mix(horizonDark, floorSteel, t);
    }

    // 2. Subtle playfield zone color bounce on the lower-mid reflection so the ball sits in the scene
    vec3 envCyan = vec3(0.18, 0.86, 1.0) * smoothstep(0.65, 0.05, ballUV.x);
    vec3 envGold = vec3(1.0, 0.82, 0.30) * smoothstep(0.35, 0.95, ballUV.x);
    float coreProx = 1.0 - smoothstep(0.0, 0.35, length(ballUV - vec2(0.47, 0.77)));
    vec3 envCore = vec3(1.0, 0.30, 0.22) * coreProx;
    float lowerMask = smoothstep(0.18, -0.35, h);
    col = mix(col, col * 0.78 + (envCyan * 0.28 + envGold * 0.24 + envCore * 0.40), 0.38 * lowerMask);

    // 3. Crisp moving overhead studio catchlight + soft chrome bloom (upper-left classic pinball glint)
    vec3 keyDir = normalize(vec3(-0.34 + (0.5 - ballUV.x) * 0.24, 0.44 + (0.5 - ballUV.y) * 0.22, 0.83));
    float ndl = max(dot(N, keyDir), 0.0);
    float keySharp = pow(ndl, 72.0);
    float keySoft  = pow(ndl, 10.0);

    // Secondary subtle pinpoint glint from lower-right GI bounce
    vec3 fillDir = normalize(vec3(0.46, -0.38, 0.78));
    float fillSpec = pow(max(dot(N, fillDir), 0.0), 36.0);

    col += vec3(1.0, 1.0, 1.0) * (keySharp * 0.85 + keySoft * 0.22 + fillSpec * 0.24);

    // 4. High-contrast silhouette finish: bright inner silver sheen + razor-thin dark steel outer bevel
    // (Eliminates any muddy halo ring and keeps the ball popping over both dark ocean and bright fire)
    float innerRim = smoothstep(0.55, 0.85, r) * (1.0 - smoothstep(0.85, 0.96, r));
    col += vec3(0.24, 0.28, 0.34) * innerRim;
    float edgeBevel = smoothstep(0.86, 0.98, r);
    col *= mix(1.0, 0.26, edgeBevel);

    // 5. Optional Railgun plasma charge aura when launched from the Railgun
    if (u_railgun > 0.5) {
        float fresnel = pow(1.0 - nz, 2.0);
        col += vec3(0.16, 0.96, 1.0) * (0.26 + 0.74 * fresnel);
    }

    gl_FragColor = vec4(clamp(col, 0.0, 1.0) * alpha, alpha);
}
