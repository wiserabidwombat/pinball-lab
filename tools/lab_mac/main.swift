// The Shot Lab on the Mac, without a simulator: the real ShotLab.swift and the real table, stepped 1/120 s at a time.
//   lab_mac -shotlab-start cradle|inlane|pass|scatter|leak|rides [-lab-seed N] [-shotlab-drops N] [-shotlab-flippers left,leftB] …
import SpriteKit
setvbuf(stdout, nil, _IOLBF, 0)
setenv("SIMULATOR_HOST_HOME", NSHomeDirectory(), 0)
MainActor.assumeIsolated {
    let scene = McScene(game: McGame(), settings: GameSettings(), silent: true)
    let sk = SKRenderer(device: MTLCreateSystemDefaultDevice()!)
    sk.scene = scene
    scene.didMove(to: SKView(frame: .zero))
    var clock = 1000.0
    func step() { clock += 1.0 / 120; autoreleasepool { sk.update(atTime: clock) } }
    scene.labStart(); step()
    labRandom = McSeeded(s: LabRNG.launchSeed ?? 7)
    McLab.attach(scene)
    McLab.findCradles(scene, step: step)
    let lab = ShotLab(host: scene)
    McLab.lab = lab
    var running = true
    scene.onStep = { now in McLab.watch(scene); if running { running = lab.update(now: now) } }
    let wall = Date(); var n = 0
    while running { step(); n += 1; if n % 2_000_000 == 0 { print(lab.progressText) } }
    print("\(lab.trials.count) trials, \(n / 120) s of table time in \(Int(-wall.timeIntervalSinceNow)) s")
    _ = lab.save(now: scene.time)
    exit(0)
}
