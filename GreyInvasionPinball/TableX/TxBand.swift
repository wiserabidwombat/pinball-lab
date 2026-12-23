// Table X: the band. Everything you hear musically is played here, live, by a small sampler and sequencer:
//   - a 4-bar loop of 64 sixteenth steps, one pattern per part, over a chord progression;
//   - the table reports hits; each is put on the next grid step, given a pitch that fits the chord of that bar, played,
//     and (while someone is recording) written into their pattern;
//   - finished patterns loop, so the song is made out of what the ball did.
// The sequencer runs on the audio thread, sample by sample, so the timing never depends on the frame rate. With no audio
// (robots, headless runs) the scene moves the same clock itself.
import AVFoundation
import Foundation
import os

/// Who plays what. The order is also the order of the neighbours.
nonisolated enum TxPart: Int, CaseIterable, Codable, Sendable {
    case drums, bass, piano, cello, horn, bottles, violin
}

/// One note of a pattern. `contour` 0…1 is how high (the pitch is worked out from the bar's chord when it plays, so a
/// phrase can move to another bar or another key); below 0 it's a chord tone (see TxHarmony.midi).
nonisolated struct TxNote: Codable, Sendable, Equatable {
    var step: Int
    var contour: Float
    var velocity: Float
    var length: Float          // in sixteenth steps
}

/// A finished (or unfinished) night's music.
nonisolated struct TxSong: Codable, Identifiable, Sendable {
    var id = UUID()
    var date = Date()
    var title: String
    var night: Int
    var score: Int
    var parts: [[TxNote]]
    var joined: [Int]
}

/// The chords of one night: tempo and four bars.
nonisolated struct TxHarmony: Sendable {
    struct Bar: Sendable { let root: Int; let chord: [Int]; let scale: [Int] }
    let bpm: Double
    let bars: [Bar]

    static let nights: [TxHarmony] = [
        // Dm9 | G13 | Cmaj9 | Am9
        TxHarmony(bpm: 88, bars: [
            Bar(root: 2, chord: [2, 5, 9, 0, 4], scale: [2, 4, 7, 9, 0]),
            Bar(root: 7, chord: [7, 11, 2, 5, 4], scale: [2, 4, 7, 9, 11]),
            Bar(root: 0, chord: [0, 4, 7, 11, 2], scale: [0, 2, 4, 7, 9]),
            Bar(root: 9, chord: [9, 0, 4, 7, 11], scale: [0, 2, 4, 7, 9])]),
        // Em9 | Cmaj9 | Am9 | B7sus
        TxHarmony(bpm: 96, bars: [
            Bar(root: 4, chord: [4, 7, 11, 2, 6], scale: [4, 7, 9, 11, 2]),
            Bar(root: 0, chord: [0, 4, 7, 11, 2], scale: [4, 7, 9, 11, 2]),
            Bar(root: 9, chord: [9, 0, 4, 7, 11], scale: [4, 7, 9, 11, 2]),
            Bar(root: 11, chord: [11, 4, 6, 9], scale: [4, 6, 9, 11, 2])]),
        // Fmaj9 | Em7 | Dm9 | Cmaj9
        TxHarmony(bpm: 104, bars: [
            Bar(root: 5, chord: [5, 9, 0, 4, 7], scale: [0, 2, 4, 7, 9]),
            Bar(root: 4, chord: [4, 7, 11, 2], scale: [4, 7, 9, 11, 2]),
            Bar(root: 2, chord: [2, 5, 9, 0, 4], scale: [0, 2, 4, 7, 9]),
            Bar(root: 0, chord: [0, 4, 7, 11, 2], scale: [0, 2, 4, 7, 9])]),
    ]
    static func night(_ n: Int) -> TxHarmony { nights[(max(1, n) - 1) % nights.count] }

    /// Lowest and highest notes per part.
    static func range(_ part: TxPart) -> (Int, Int) {
        switch part {
        case .drums: return (0, 0)
        case .bass: return (33, 52)
        case .piano: return (60, 86)
        case .cello: return (45, 64)
        case .horn: return (60, 77)
        case .bottles: return (76, 98)
        case .violin: return (67, 88)
        }
    }

    func midi(part: TxPart, contour: Float, step: Int) -> Int {
        let bar = bars[((step / 16) % 4 + 4) % 4]
        let (lo, hi) = Self.range(part)
        if contour < 0 {                                       // a chord tone: −1 root, −2 third, −3 fifth, −4 seventh …
            let k = min(Int(-contour) - 1, bar.chord.count - 1)
            return Self.lift(bar.chord[max(0, k)], above: lo)
        }
        let want = Float(lo) + Float(hi - lo) * min(1, contour)
        let strong = step % 8 == 0 || part == .cello || part == .bass
        let pool = strong ? Array(bar.chord.prefix(part == .bass ? 3 : 4)) : bar.scale
        var best = lo, bestD = Float.greatestFiniteMagnitude
        for m in lo...hi where pool.contains(m % 12) {
            let d = abs(Float(m) - want)
            if d < bestD { bestD = d; best = m }
        }
        return best
    }

    static func lift(_ pitchClass: Int, above lo: Int) -> Int {
        var m = lo - lo % 12 + pitchClass
        while m < lo { m += 12 }
        return m
    }
}

/// Sounds that aren't notes of a part.
nonisolated enum TxSfx: String, CaseIterable, Sendable {
    case drip, tap, window, knock, broom, powerDown, powerUp, spark, ding, cheer, kickback, creak, chime, tick
}

/// The clock, the patterns and the voices. Shared by the main thread and the audio thread under one lock.
nonisolated final class TxSequencer: @unchecked Sendable {
    struct Played: Sendable { let part: Int; let velocity: Float; let contour: Float; let beat: Double }

    private struct Sample { let data: UnsafeMutablePointer<Float>; let count: Int; let root: Int; let rate: Double }
    private struct Voice {
        var sample = -1
        var pos = 0.0, rate = 1.0
        var left: Float = 0, right: Float = 0
        var env: Float = 0, attack: Float = 1, release: Float = 0.001
        var hold = 0                                           // samples until the release starts
        var part = -1
        var age = 0
    }
    private struct Queued { let step: Int; let part: Int; let note: TxNote }

    private let lock = OSAllocatedUnfairLock()
    private var samples: [Sample] = []
    private var byPart: [[Int]] = Array(repeating: [], count: 7)      // sample indexes, by root
    private var drumKit: [Int] = []
    private var bySfx: [TxSfx: Int] = [:]
    private var bed = -1
    private var bedPos = 0
    private var bedGain: Float = 0, bedTarget: Float = 0
    private var voices = [Voice](repeating: Voice(), count: 40)
    private var grid: [[TxNote]] = Array(repeating: [], count: 7 * 64)
    private var on = [Bool](repeating: false, count: 7)
    private var gain = [Float](repeating: 0, count: 7)
    private var gainTarget = [Float](repeating: 1, count: 7)
    private var queue: [Queued] = []
    private var played: [Played] = []
    private var harmony = TxHarmony.night(1)
    private var bpm = 88.0
    private var beatPos = 0.0                                  // beats since the clock was reset
    private var nextStep = 0
    private var master: Float = 0.8
    private var open: Float = 1, openTarget: Float = 1         // 1 = window open, small = muffled
    private var lowL: Float = 0, lowR: Float = 0
    private var dripOn = true
    private var running = true
    let sampleRate: Double

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        queue.reserveCapacity(128)
        played.reserveCapacity(256)
    }

    // MARK: Loading (before the engine starts)

    func add(_ values: [Float], rate: Double, part: TxPart?, root: Int, drum: Bool = false, sfx: TxSfx? = nil, bed isBed: Bool = false) {
        let p = UnsafeMutablePointer<Float>.allocate(capacity: values.count + 2)
        for i in values.indices { p[i] = values[i] }
        p[values.count] = 0; p[values.count + 1] = 0
        lock.lock(); defer { lock.unlock() }
        let k = samples.count
        samples.append(Sample(data: p, count: values.count, root: root, rate: rate / sampleRate))
        if isBed { bed = k } else if drum { drumKit.append(k) } else if let part { byPart[part.rawValue].append(k) } else if let sfx { bySfx[sfx] = k }
    }

    deinit { for s in samples { s.data.deallocate() } }

    // MARK: The clock

    /// Where each sixteenth falls inside its beat: a light swing.
    private static let swing: [Double] = [0, 0.29, 0.58, 0.82]
    private static func start(of step: Int) -> Double { Double(step / 4) + swing[step % 4] }

    var beat: Double { lock.withLockUnchecked { beatPos } }
    var tempo: Double { lock.withLockUnchecked { bpm } }

    /// Move the clock without audio (robots and headless runs).
    func advanceSilently(seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        guard running else { return }
        beatPos += seconds * bpm / 60
        while beatPos >= Self.start(of: nextStep) { trigger(nextStep, audible: false); nextStep += 1 }
    }

    // MARK: Control (main thread)

    func reset(night: Int) {
        lock.lock(); defer { lock.unlock() }
        harmony = TxHarmony.night(night)
        bpm = harmony.bpm
        beatPos = 0; nextStep = 0
        for i in grid.indices { grid[i] = [] }
        for i in 0..<7 { on[i] = false; gainTarget[i] = 1; gain[i] = 1 }
        queue.removeAll(keepingCapacity: true)
        played.removeAll(keepingCapacity: true)
        for i in voices.indices where voices[i].sample >= 0 { voices[i].hold = 0 }
        openTarget = 1; dripOn = true; running = true
    }

    func set(pattern: [TxNote], for part: TxPart) {
        lock.lock(); defer { lock.unlock() }
        for s in 0..<64 { grid[part.rawValue * 64 + s] = [] }
        for n in pattern { grid[part.rawValue * 64 + ((n.step % 64) + 64) % 64].append(n) }
    }
    func set(_ part: TxPart, on isOn: Bool) { lock.withLockUnchecked { on[part.rawValue] = isOn } }
    func set(_ part: TxPart, gain g: Float) { lock.withLockUnchecked { gainTarget[part.rawValue] = g } }
    func set(open o: Float) { lock.withLockUnchecked { openTarget = o } }
    func set(master m: Float) { lock.withLockUnchecked { master = m } }
    func set(drip: Bool) { lock.withLockUnchecked { dripOn = drip } }
    func set(bed g: Float) { lock.withLockUnchecked { bedTarget = g } }
    func set(running r: Bool) { lock.withLockUnchecked { running = r } }
    func set(bpm b: Double) { lock.withLockUnchecked { bpm = b } }
    var nightBPM: Double { lock.withLockUnchecked { harmony.bpm } }

    /// Plays a note on the next free grid step of that part. Returns the note as it was placed (step within the loop).
    func hit(_ part: TxPart, contour: Float, velocity: Float, length: Float, every gridStep: Int) -> TxNote {
        lock.lock(); defer { lock.unlock() }
        var s = nextStep
        while s % gridStep != 0 || queue.contains(where: { $0.step == s && $0.part == part.rawValue }) { s += 1 }
        let note = TxNote(step: s % 64, contour: contour, velocity: velocity, length: length)
        if queue.count < 100, s - nextStep < 24 { queue.append(Queued(step: s, part: part.rawValue, note: note)) }
        return note
    }

    /// Plays a note now, off the grid (a held note that starts when the ball stops).
    func fire(_ part: TxPart, contour: Float, velocity: Float, length: Float) {
        lock.lock(); defer { lock.unlock() }
        startNote(part.rawValue, TxNote(step: nextStep % 64, contour: contour, velocity: velocity, length: length))
    }

    func fire(_ sfx: TxSfx, gain g: Float, pan: Float = 0, rate: Double = 1) {
        lock.lock(); defer { lock.unlock() }
        guard let k = bySfx[sfx] else { return }
        startVoice(sample: k, rate: rate, gain: g, pan: pan, part: -1, attack: 0.001, hold: 30, release: 0.05)
    }

    /// The notes that have sounded since the last call, for the lights.
    func takePlayed() -> [Played] {
        lock.lock(); defer { lock.unlock() }
        let out = played
        played.removeAll(keepingCapacity: true)
        return out
    }

    // MARK: The audio thread

    private func trigger(_ step: Int, audible: Bool) {
        let s = step % 64
        for p in 0..<7 where on[p] {
            for n in grid[p * 64 + s] { sound(p, n, audible: audible) }
        }
        if !queue.isEmpty {
            for q in queue where q.step <= step { sound(q.part, q.note, audible: audible) }
            queue.removeAll(where: { $0.step <= step })
        }
        if dripOn, audible, step % 8 == 4, let k = bySfx[.drip] {       // the kitchen tap keeps time: beats 2 and 4
            startVoice(sample: k, rate: step % 16 == 4 ? 1 : 0.84, gain: 0.32, pan: -0.5, part: -1, attack: 0.001, hold: 30, release: 0.05)
        }
    }

    private func sound(_ part: Int, _ n: TxNote, audible: Bool) {
        if played.count < 240 { played.append(Played(part: part, velocity: n.velocity, contour: n.contour, beat: beatPos)) }
        if audible { startNote(part, n) }
    }

    private func startNote(_ part: Int, _ n: TxNote) {
        let g = n.velocity * Self.level[part]
        let pan = Self.pan[part]
        if part == TxPart.drums.rawValue {
            guard drumKit.count >= 4 else { return }
            let k = drumKit[min(drumKit.count - 1, max(0, Int(n.contour * Float(drumKit.count))))]
            startVoice(sample: k, rate: 1, gain: g, pan: pan, part: part, attack: 0.0005, hold: 30, release: 0.05)
            return
        }
        let seconds = Double(n.length) * 15 / bpm
        if n.contour <= -10, part == TxPart.piano.rawValue {            // a soft chord: third, seventh, ninth
            let bar = harmony.bars[(n.step / 16) % 4]
            for (i, k) in [1, 3, 4].enumerated() where k < bar.chord.count {
                let m = TxHarmony.lift(bar.chord[k], above: 55 + i * 3)
                note(part, midi: m, gain: g * 0.55, pan: pan, seconds: seconds)
            }
            return
        }
        let p = TxPart(rawValue: part)!
        note(part, midi: harmony.midi(part: p, contour: n.contour, step: n.step), gain: g, pan: pan, seconds: seconds)
    }

    private func note(_ part: Int, midi: Int, gain g: Float, pan: Float, seconds: Double) {
        var best = -1, bestD = 1000
        for k in byPart[part] where abs(samples[k].root - midi) < bestD { bestD = abs(samples[k].root - midi); best = k }
        guard best >= 0 else { return }
        let a: Double = Self.attack[part]
        startVoice(sample: best, rate: pow(2, Double(midi - samples[best].root) / 12), gain: g, pan: pan, part: part,
                   attack: a, hold: max(0.08, seconds), release: Self.releaseTime[part])
    }

    private static let level: [Float] = [0.80, 0.68, 0.74, 0.42, 0.92, 0.80, 0.66]
    private static let pan: [Float] = [-0.1, 0, -0.35, 0.3, 0.12, -0.2, 0.2]
    private static let attack: [Double] = [0.001, 0.002, 0.002, 0.06, 0.012, 0.001, 0.04]
    private static let releaseTime: [Double] = [0.05, 0.09, 0.35, 0.4, 0.12, 0.6, 0.3]

    private func startVoice(sample k: Int, rate: Double, gain g: Float, pan: Float, part: Int, attack: Double, hold: Double, release: Double) {
        var pick = 0, oldest = -1
        for i in voices.indices {
            if voices[i].sample < 0 { pick = i; oldest = Int.max; break }
            if voices[i].age > oldest { oldest = voices[i].age; pick = i }
        }
        var v = Voice()
        v.sample = k
        v.rate = rate * samples[k].rate
        v.left = g * min(1, 1 - pan); v.right = g * min(1, 1 + pan)
        v.attack = Float(1 / max(1, attack * sampleRate))
        v.release = Float(1 / max(1, release * sampleRate))
        v.hold = Int(hold * sampleRate)
        v.part = part
        voices[pick] = v
    }

    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        lock.lock(); defer { lock.unlock() }
        let beatStep = running ? bpm / 60 / sampleRate : 0
        var done = 0
        while done < frames {                                  // blocks of 32: steps land within 0.7 ms
            let n = min(32, frames - done)
            beatPos += beatStep * Double(n)
            if running { while beatPos >= Self.start(of: nextStep) { trigger(nextStep, audible: true); nextStep += 1 } }
            let l = left + done, r = right + done
            for i in 0..<n { l[i] = 0; r[i] = 0 }
            for i in 0..<7 { gain[i] += (gainTarget[i] - gain[i]) * 0.004 }
            for vi in voices.indices where voices[vi].sample >= 0 {
                var v = voices[vi]
                let s = samples[v.sample]
                let pg = v.part >= 0 ? gain[v.part] : 1
                for i in 0..<n {
                    let k = Int(v.pos)
                    if k >= s.count - 1 { v.sample = -1; break }
                    let f = Float(v.pos - Double(k))
                    let x = (s.data[k] + (s.data[k + 1] - s.data[k]) * f) * v.env * pg
                    l[i] += x * v.left; r[i] += x * v.right
                    v.pos += v.rate
                    if v.hold > 0 { v.hold -= 1; if v.env < 1 { v.env = min(1, v.env + v.attack) } }
                    else { v.env -= v.release; if v.env <= 0 { v.sample = -1; break } }
                }
                v.age += n
                voices[vi] = v
            }
            if bed >= 0, bedGain > 0.0005 || bedTarget > 0 {
                let s = samples[bed]
                bedGain += (bedTarget - bedGain) * 0.002
                for i in 0..<n {
                    let x = s.data[bedPos] * bedGain
                    l[i] += x; r[i] += s.data[(bedPos + s.count / 3) % s.count] * bedGain
                    bedPos += 1; if bedPos >= s.count { bedPos = 0 }
                }
            }
            open += (openTarget - open) * 0.004
            let k = open * open
            for i in 0..<n {
                lowL += (l[i] - lowL) * k; lowR += (r[i] - lowR) * k
                l[i] = tanhf(lowL * master); r[i] = tanhf(lowR * master)
            }
            done += n
        }
    }
}

/// The engine around the sequencer, and the musical decisions (grids, patterns, takes).
@MainActor
final class TxBand {
    let seq: TxSequencer
    private var engine: AVAudioEngine?
    private(set) var isLive = false
    /// What each part has recorded so far.
    private(set) var takes: [[TxNote]] = Array(repeating: [], count: 7)
    private var patterns: [[TxNote]] = Array(repeating: [], count: 7)
    private var lastContour: [Float] = Array(repeating: 0.5, count: 7)
    private static let queue = DispatchQueue(label: "TableX.band", qos: .userInitiated)

    init(silent: Bool) {
        seq = TxSequencer(sampleRate: 44_100)
        guard !silent else { return }
        loadSamples()
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let seq = self.seq
        let source = Self.makeSource(seq, format: format)
        let room = AVAudioUnitReverb()
        room.loadFactoryPreset(.mediumHall)
        room.wetDryMix = 20
        engine.attach(source)
        engine.attach(room)
        do {
            try engine.connectNode(source, to: room, format: format)
            try engine.connectNode(room, to: engine.mainMixerNode, format: format)
        } catch { return }
        engine.prepare()
        self.engine = engine
        isLive = true
    }

    private nonisolated static func makeSource(_ seq: TxSequencer, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, list -> OSStatus in
            let b = UnsafeMutableAudioBufferListPointer(list)
            guard b.count >= 2, let l = b[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = b[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            seq.render(frames: Int(frames), left: l, right: r)
            return noErr
        }
    }

    /// The audio clock only runs while the engine does; the scene moves the clock when it doesn't.
    var clockIsAudio: Bool { isLive && (engine?.isRunning ?? false) }

    func start() {
        guard let engine, !engine.isRunning else { return }
        Self.queue.async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, options: [.mixWithOthers])
            try? session.setActive(true)
            try? engine.start()
        }
    }
    func stop() { engine?.pause() }

    // MARK: Samples: tx_<name>_<midi>.wav / tx_drum_<n>.wav / tx_sfx_<name>.wav / tx_bed.wav

    private func loadSamples() {
        func read(_ name: String) -> ([Float], Double)? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"), let f = try? AVAudioFile(forReading: url),
                  let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)),
                  (try? f.read(into: b)) != nil, let d = b.floatChannelData else { return nil }
            return (Array(UnsafeBufferPointer(start: d[0], count: Int(b.frameLength))), f.processingFormat.sampleRate)
        }
        let names: [(TxPart, String)] = [(.bass, "bass"), (.piano, "piano"), (.cello, "cello"), (.horn, "horn"), (.bottles, "bottle"), (.violin, "violin")]
        for (part, name) in names {
            for m in 24...108 { if let (v, r) = read("tx_\(name)_\(m)") { seq.add(v, rate: r, part: part, root: m) } }
        }
        for i in 0..<8 { if let (v, r) = read("tx_drum_\(i)") { seq.add(v, rate: r, part: nil, root: 60, drum: true) } }
        for s in TxSfx.allCases { if let (v, r) = read("tx_sfx_\(s.rawValue)") { seq.add(v, rate: r, part: nil, root: 60, sfx: s) } }
        if let (v, r) = read("tx_bed") { seq.add(v, rate: r, part: nil, root: 60, bed: true) }
    }

    // MARK: Playing what the ball does

    private static let gridOf: [Int] = [2, 4, 1, 8, 2, 2, 2]
    private static let lengthOf: [Float] = [1, 3.4, 3, 14, 2.6, 6, 3.4]

    /// A hit on the table. `height` 0…1 up the building chooses how high the note is.
    @discardableResult
    func hit(_ part: TxPart, height: CGFloat, strength: CGFloat = 0.7, record: Bool) -> TxNote {
        let p = part.rawValue
        var c = Float(min(1, max(0, height)))
        if part != .drums, abs(c - lastContour[p]) < 0.05 { c = c > 0.5 ? c - 0.14 : c + 0.14 }   // never the same note twice running
        lastContour[p] = c
        let note = seq.hit(part, contour: c, velocity: Float(0.45 + 0.5 * strength), length: Self.lengthOf[p], every: Self.gridOf[p])
        if record {
            takes[p].removeAll(where: { $0.step == note.step })
            takes[p].append(note)
        }
        return note
    }

    func record(_ part: TxPart, _ note: TxNote) { takes[part.rawValue].append(note) }

    /// The take is done: tidy it into a four-bar pattern and loop it.
    func join(_ part: TxPart) {
        let pattern = Self.arrange(part, takes[part.rawValue], horn: patterns[TxPart.horn.rawValue], bottles: patterns[TxPart.bottles.rawValue])
        patterns[part.rawValue] = pattern
        seq.set(pattern: pattern, for: part)
        seq.set(part, on: true)
    }

    func drop(_ part: TxPart) { seq.set(part, on: false) }

    func reset(night: Int) {
        takes = Array(repeating: [], count: 7)
        patterns = Array(repeating: [], count: 7)
        seq.reset(night: night)
    }

    func song(title: String, night: Int, score: Int, joined: [Int]) -> TxSong {
        TxSong(title: title, night: night, score: score, parts: patterns, joined: joined)
    }

    nonisolated static func arrange(_ part: TxPart, _ take: [TxNote], horn: [TxNote], bottles: [TxNote]) -> [TxNote] {
        // the most notes a bar keeps, so a busy ball doesn't turn into noise
        let limit = [5, 4, 7, 1, 4, 4, 5][part.rawValue]
        func bar(_ b: Int, _ notes: [TxNote]) -> [TxNote] { notes.filter { $0.step / 16 == b } }
        func thin(_ notes: [TxNote]) -> [TxNote] {
            guard notes.count > limit else { return notes.sorted { $0.step < $1.step } }
            // strong beats first, then loud notes
            let ranked = notes.sorted { a, b in
                func w(_ n: TxNote) -> Float { (n.step % 8 == 0 ? 1 : n.step % 4 == 0 ? 0.6 : n.step % 2 == 0 ? 0.3 : 0) + n.velocity * 0.5 }
                return w(a) > w(b)
            }
            return ranked.prefix(limit).sorted { $0.step < $1.step }
        }
        var source = take
        if part == .violin {                                    // he has been listening: his tune is made of theirs
            source = (horn + bottles).filter { $0.step % 4 == 0 || $0.step % 16 == 6 }
        }
        var bars = (0..<4).map { thin(bar($0, source)) }
        let full = (0..<4).filter { !bars[$0].isEmpty }
        if full.isEmpty { bars[0] = [TxNote(step: 0, contour: 0.6, velocity: 0.7, length: 4)] }
        // Empty bars answer the bar two before them (or the busiest), moved a little up or down.
        let busiest = (0..<4).max(by: { bars[$0].count < bars[$1].count }) ?? 0
        for b in 0..<4 where bars[b].isEmpty {
            let from = !bars[(b + 2) % 4].isEmpty && full.contains((b + 2) % 4) ? (b + 2) % 4 : busiest
            let shift: Float = b % 2 == 0 ? 0.08 : -0.1
            bars[b] = bars[from].map {
                TxNote(step: $0.step % 16 + b * 16, contour: $0.contour < 0 ? $0.contour : min(1, max(0, $0.contour + shift)),
                       velocity: $0.velocity * 0.92, length: $0.length)
            }
        }
        var out = bars.flatMap { $0 }
        func add(_ s: Int, _ c: Float, _ v: Float, _ l: Float) {
            guard !out.contains(where: { $0.step == s && part != .drums }) else { return }
            out.append(TxNote(step: s, contour: c, velocity: v, length: l))
        }
        switch part {
        case .drums:                                            // a plain backbeat under whatever the ball played
            out = out.map { var n = $0; n.velocity *= 0.6; return n }
            for b in 0..<4 {
                let o = b * 16
                add(o, 0.05, 0.9, 1); add(o + 10, 0.05, 0.62, 1)
                add(o + 4, 0.2, 0.72, 1); add(o + 12, 0.2, 0.78, 1)
                for s in [2, 6, 10, 14] { add(o + s, 0.45, 0.34, 1) }
                if b == 3 { add(o + 15, 0.2, 0.35, 1) }
            }
        case .bass:
            for b in 0..<4 {
                out.removeAll(where: { $0.step == b * 16 })
                add(b * 16, -1, 0.9, 5); add(b * 16 + 8, -3, 0.72, 4)
            }
        case .piano:
            for b in 0..<4 { out.append(TxNote(step: b * 16 + 6, contour: -10, velocity: 0.6, length: 7)) }
        case .cello:
            out = out.map { TxNote(step: $0.step / 16 * 16, contour: $0.contour, velocity: 0.7, length: 15) }
        case .violin:
            out = out.map { var n = $0; n.length = n.step % 8 == 0 ? 7 : 3.5; n.velocity = 0.72; return n }
        default: break
        }
        return out.sorted { $0.step < $1.step }
    }
}
