// Pinball Lab Table 11 (The Naturalist): sound. The machine's own noises come from the shared kit; the calls, chimes, music
// and the outdoors are synthesized by tools/nat_make_sounds.py.
import AVFoundation
import Foundation

enum NatClip: String, CaseIterable {
    case bait, emerge, struck, stun, net, page, escape, jackpot, superJackpot, expedition, migration, level, letter, multiplier
    case splash, lily, heron, reed, scoop, goal, skill, saved, drain, gameOver, shelf, combo, parry
    var file: String { "nat_sfx_\(rawValue)" }
}

@MainActor
final class NatSounds {
    private let kit: KitSoundPlayer?
    private let music: NatMusic
    let silent: Bool
    var volume: Double = 0.8 { didSet { music.volume = Float(volume) } }

    init(silent: Bool) {
        self.silent = silent
        kit = silent ? nil : KitSoundPlayer()
        music = NatMusic(silent: silent)
        kit?.preload(NatClip.allCases.map(\.file) + Habitat.allCases.map { "nat_call_\($0.rawValue)" })
        kit?.preloadLoops(["nat_bed_day", "nat_bed_night", "nat_bed_pond"])
    }
    func play(_ s: KitSound, _ gain: Float = 1, rate: Float = 1) { kit?.play(s, volume: Float(volume) * gain, rate: rate) }
    func play(_ c: NatClip, _ gain: Float = 1, rate: Float = 1) { kit?.play(clip: c.file, volume: Float(volume) * gain, rate: rate) }
    /// Each creature has its habitat's voice, higher or lower by its size.
    func call(_ c: Creature) { kit?.play(clip: "nat_call_\(c.habitat.rawValue)", volume: Float(volume) * 0.8, rate: Float(min(1.5, max(0.6, 1 / c.move.size)))) }

    func step(_ dt: Float, game: NatGame, live: Bool, night: Bool, onPond: Bool, roll speed: CGFloat) {
        guard let kit else { return }
        let v = Float(volume)
        kit.setLoop("nat_bed_day", target: night ? 0 : v * 0.16)
        kit.setLoop("nat_bed_night", target: night ? v * 0.16 : 0)
        kit.setLoop("nat_bed_pond", target: onPond ? v * 0.22 : 0)
        kit.stepLoops(dt: dt)
        kit.setRoll(volume: speed > 60 ? v * Float(min(0.35, speed / 4000)) : 0, rate: Float(min(1.5, 0.7 + speed / 2500)), dt: dt)
        music.step(dt, game: game, live: live)
    }
    func hold(_ on: Bool) { kit?.holdLoops(on); if on { kit?.stopRoll() }; music.hold(on) }
    func sleep() { kit?.stopLoops(); kit?.stopRoll(); music.sleep() }
}

/// One tune in layers that loop together; the game decides who is playing.
@MainActor
final class NatMusic {
    /// 0 guitar and bass, 1 the tune, 2 shaker and claps (a chase), 3 fiddles and drums (an expedition), 4 brass (the migration)
    static let parts = 5
    private static let queue = DispatchQueue(label: "PinballLab.natMusic", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = [], buffers: [AVAudioPCMBuffer] = []
    private var gain = [Float](repeating: 0, count: NatMusic.parts), want = [Float](repeating: 0, count: NatMusic.parts)
    private var isLoaded = false, isHeld = false, isWaking = false
    var volume: Float = 0.8

    init(silent: Bool) {
        guard !silent else { return }
        for i in 0..<Self.parts {
            guard let u = Bundle.main.url(forResource: "nat_part_\(i)", withExtension: "flac"), let f = try? AVAudioFile(forReading: u),
                  let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: b)) != nil else { return }
            let n = AVAudioPlayerNode()
            engine.attach(n)
            do { try engine.connectNode(n, to: engine.mainMixerNode, format: f.processingFormat) } catch { return }
            n.volume = 0
            nodes.append(n); buffers.append(b)
        }
        isLoaded = true
        engine.prepare()
    }
    private func wake() {
        guard isLoaded, !isWaking else { return }
        isWaking = true
        let engine = self.engine, me = self
        Self.queue.async {
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.ambient, options: [.mixWithOthers]); try? s.setActive(true)
            if !engine.isRunning { try? engine.start() }
            Task { @MainActor in me.isWaking = false; me.roll() }
        }
    }
    private func roll() {
        guard engine.isRunning, !isHeld, let first = nodes.first, !first.isPlaying else { return }
        for (n, b) in zip(nodes, buffers) { n.stop(); n.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil); n.prepare(withFrameCount: 8192) }
        let t = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05))
        for n in nodes { try? n.playAudio(at: t) }
    }
    func sleep() { guard isLoaded else { return }; for n in nodes { n.stop() }; engine.pause(); for i in gain.indices { gain[i] = 0 } }
    func hold(_ on: Bool) { guard isLoaded else { return }; isHeld = on; if on { engine.pause() } else { wake() } }

    private var retry: Float = 0
    func step(_ dt: Float, game: NatGame, live: Bool) {
        guard isLoaded, !isHeld else { return }
        if !engine.isRunning || nodes.first?.isPlaying == false { retry -= dt; if retry <= 0 { retry = 1; wake() } }
        switch game.mode {
        case _ where !live: want = [0.7, 0.6, 0, 0, 0]
        case .field: want = game.quarry != nil ? [1, 0.55, 0.8, 0, 0] : [0.9, 0.8, 0, 0, 0]
        case .expedition: want = [1, 0.8, 0.8, 0.85, 0]
        case .migration: want = [1, 0.6, 0.9, 0.9, 1]
        }
        let k = min(1, dt * 2.2)
        for i in gain.indices { gain[i] += (want[i] - gain[i]) * k; nodes[i].volume = gain[i] * volume * 0.5 }
    }
}
