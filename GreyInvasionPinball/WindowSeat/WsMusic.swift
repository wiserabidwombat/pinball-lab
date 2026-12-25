// Window Seat: the music. One slow tune for a hot night, in layers that all loop together: the band across the courtyard,
// the detective's bass and brushes, and what each mode brings. The rules decide who's playing.
import AVFoundation
import Foundation

@MainActor
final class WsMusic {
    /// Layers: 0 bass and brushes, 1 vibraphone and piano, 2 Satch's trumpet, 3 the chase, 4 rain, 5 somebody on the stairs.
    /// All the same length.
    static let parts = 6
    private static let queue = DispatchQueue(label: "PinballLab.wsMusic", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = [], buffers: [AVAudioPCMBuffer] = []
    private var gain = [Float](repeating: 0, count: WsMusic.parts), want = [Float](repeating: 0, count: WsMusic.parts)
    private var volume: Float = 1, playing = false, loaded = false
    let silent: Bool

    init(silent: Bool) {
        self.silent = silent
        guard !silent else { return }
        for i in 0..<Self.parts {
            guard let u = Bundle.main.url(forResource: "ws_part_\(i)", withExtension: "flac"), let f = try? AVAudioFile(forReading: u),
                  let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: b)) != nil else { return }
            let n = AVAudioPlayerNode()
            engine.attach(n)
            do { try engine.connectNode(n, to: engine.mainMixerNode, format: f.processingFormat) } catch { return }
            n.volume = 0
            nodes.append(n); buffers.append(b)
        }
        loaded = true
        engine.prepare()
    }
    func setVolume(_ v: Double) { volume = Float(v); apply() }
    private func apply() { for (i, n) in nodes.enumerated() { n.volume = gain[i] * volume } }

    func wake() {
        guard !silent, loaded else { return }
        let engine = self.engine, me = self
        Self.queue.async {
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.ambient, options: [.mixWithOthers]); try? s.setActive(true)
            if !engine.isRunning { try? engine.start() }
            Task { @MainActor in me.roll() }
        }
    }
    private func roll() {
        guard engine.isRunning, let first = nodes.first, !first.isPlaying else { return }
        for (n, b) in zip(nodes, buffers) { n.stop(); n.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil); n.prepare(withFrameCount: 8192) }
        let t = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05))
        for n in nodes { try? n.playAudio(at: t) }
    }
    func play(_ on: Bool) { playing = on; if on, !silent, loaded, !engine.isRunning || nodes.first?.isPlaying == false { wake() } }
    func sleep() { guard !silent, loaded else { return }; for n in nodes { n.stop() }; engine.pause(); for i in gain.indices { gain[i] = 0 } }
    func hold(_ on: Bool) { guard !silent, loaded else { return }; if on { engine.pause() } else if !engine.isRunning { try? engine.start() } }

    func step(dt: Float, mode: WsGame.Mode, live: Bool) {
        guard !silent, loaded else { return }
        switch mode {
        case _ where !live: want = [0.55, 0.35, 0.3, 0, 0, 0]
        case .watching: want = [1, 0.8, 0.75, 0, 0, 0]
        case .naming: want = [1, 0.3, 0, 0.3, 0, 0.5]
        case .visitor: want = [0, 0, 0, 0, 0.12, 1]
        case .arrest: want = [1, 0.7, 0.6, 1, 0, 0]
        case .storm: want = [1, 0.7, 0.2, 0.5, 1, 0]
        case .block: want = [1, 0.8, 0.8, 1, 0, 0.3]
        }
        let k = min(1, dt * 2.4)
        for i in gain.indices { gain[i] += (want[i] - gain[i]) * k }
        apply()
    }
}
