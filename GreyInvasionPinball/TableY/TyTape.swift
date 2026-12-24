// Table Y: the music. One piece exactly a minute long, in six parts that all run from the launch. The first minute has
// the clock and the bass; each thief who joins brings the next part. The watch's rewind is the same tape run backwards.
import AVFoundation
import Foundation

@MainActor
final class TyTape {
    static let parts = 6
    private static let queue = DispatchQueue(label: "PinballLab.tyTape", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = []
    private var files: [AVAudioFile] = []
    private var bed: AVAudioPlayerNode?, bedBuffer: AVAudioPCMBuffer?
    private var back: AVAudioPlayerNode?, backBuffer: AVAudioPCMBuffer?
    private var gain = [Float](repeating: 0, count: TyTape.parts), want = [Float](repeating: 0, count: TyTape.parts)
    private var bedGain: Float = 0, bedWant: Float = 0
    private var volume: Float = 1
    private var rolling = false
    let silent: Bool

    init(silent: Bool) {
        self.silent = silent
        guard !silent else { return }
        func attach(_ format: AVAudioFormat) -> AVAudioPlayerNode? {
            let n = AVAudioPlayerNode()
            engine.attach(n)
            do { try engine.connectNode(n, to: engine.mainMixerNode, format: format) } catch { return nil }
            return n
        }
        for i in 0..<Self.parts {
            guard let u = Bundle.main.url(forResource: "ty_part_\(i)", withExtension: "m4a"), let f = try? AVAudioFile(forReading: u), let n = attach(f.processingFormat) else { continue }
            files.append(f); nodes.append(n)
        }
        func clip(_ name: String) -> AVAudioPCMBuffer? {
            guard let u = Bundle.main.url(forResource: name, withExtension: "wav"), let f = try? AVAudioFile(forReading: u),
                  let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: b)) != nil else { return nil }
            return b
        }
        if let b = clip("ty_bed") { bedBuffer = b; bed = attach(b.format) }
        if let b = clip("ty_rewind") { backBuffer = b; back = attach(b.format) }
        engine.prepare()
    }

    func setVolume(_ v: Double) { volume = Float(v); apply() }
    private func apply() {
        for (i, n) in nodes.enumerated() { n.volume = gain[i] * volume }
        bed?.volume = bedGain * volume
        back?.volume = 0.8 * volume
    }

    /// The museum's own quiet, under the menu and while the ball waits.
    func wake() {
        guard !silent else { return }
        bedWant = 0.5
        let engine = self.engine, me = self
        Self.queue.async {
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.ambient, options: [.mixWithOthers]); try? s.setActive(true)
            if !engine.isRunning { try? engine.start() }
            Task { @MainActor in me.startBed() }
        }
    }
    private func startBed() {
        guard engine.isRunning, let bed, let bedBuffer, !bed.isPlaying else { return }
        bed.scheduleBuffer(bedBuffer, at: nil, options: .loops, completionHandler: nil)
        try? bed.playAudio()
    }
    func sleep() { guard !silent else { return }; stopParts(); back?.stop(); bed?.stop(); engine.pause() }
    func hold(_ on: Bool) {
        guard !silent else { return }
        if on { engine.pause() } else if !engine.isRunning { try? engine.start() }
    }

    /// The minute starts: every part from the top, together.
    func roll(crew: Int) {
        guard !silent, engine.isRunning else { return }
        back?.stop()
        for (i, n) in nodes.enumerated() {
            n.stop()
            n.scheduleFile(files[i], at: nil, completionHandler: nil)
            n.prepare(withFrameCount: 8192)
            gain[i] = i <= crew ? 1 : 0; want[i] = gain[i]
        }
        apply()
        let t = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.03))
        for n in nodes { try? n.playAudio(at: t) }
        rolling = true
        bedWant = 0.12
    }
    private func stopParts() { for n in nodes { n.stop() }; rolling = false }
    func cut() { guard !silent else { return }; for i in want.indices { want[i] = 0 }; bedWant = 0.5 }
    /// The tape runs back.
    func rewind() {
        guard !silent else { return }
        stopParts()
        bedWant = 0.1
        guard engine.isRunning, let back, let backBuffer else { return }
        back.stop(); back.scheduleBuffer(backBuffer, at: nil, options: .interrupts, completionHandler: nil)
        try? back.playAudio()
    }
    func step(dt: Float) {
        guard !silent else { return }
        let k = min(1, dt * 3)
        for i in gain.indices { gain[i] += (want[i] - gain[i]) * k }
        bedGain += (bedWant - bedGain) * k
        apply()
    }
}
