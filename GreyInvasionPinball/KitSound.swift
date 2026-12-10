// Pinball Lab · the shared mechanical sound kit (2026-12-10). The clips in KitSounds/ (kit_<sound>_<n>.wav, cut by
// tools/sfx_kit.py from Sonniss "Pinball Machines", Aaron's picks) played lag-free for any table: Monsoon's
// AVAudioEngine pattern (every clip decoded into memory once, a fixed set of voices that just queue a buffer, the
// session and engine started off the main thread), plus round-robin variants and a per-voice pitch.
import AVFoundation
import QuartzCore
import Foundation

/// The kit's sounds. Each has one or more takes, kit_<rawValue>_1.wav, _2 …; a play picks the next take in turn.
enum KitSound: String, CaseIterable {
    case flipper, bumper, sling, standup, drop, rollover, spinner, holeIn, kickout, bankReset
    case plungerRelease, plungerPull, ballBounce, knocker, gear
}

@MainActor
final class KitSoundPlayer {
    private let engine = AVAudioEngine()
    private var takes: [KitSound: [AVAudioPCMBuffer]] = [:]
    private var nextTake: [KitSound: Int] = [:]
    private var voices: [AVAudioPlayerNode] = []
    /// One varispeed per voice, so a sound can play lower (the flipper's release) without its own sample.
    private var pitch: [AVAudioUnitVarispeed] = []
    private var busyUntil: [CFTimeInterval] = []
    private static let voiceCount = 12
    private static let audioQueue = DispatchQueue(label: "PinballLab.kitAudio", qos: .userInitiated)
    private var starting = false
    private(set) var played = 0
    private(set) var skipped = 0
    // S3: the ball-roll loop (kit_ballRoll_loop.wav) on its own node, its volume and pitch following the table.
    private var rollNode: AVAudioPlayerNode?
    private var rollVari: AVAudioUnitVarispeed?
    private var rollBuffer: AVAudioPCMBuffer?
    private var rollVolume: Float = 0
    private var rollRate: Float = 1
    /// S4: a table's own clips (same 48 kHz mono format, e.g. Grand Tour's tour_sfx_liftoff.wav), loaded by `preload`.
    private var clips: [String: AVAudioPCMBuffer] = [:]
    /// S6: a table's looping beds (e.g. tour_bed_idle.wav), each on its own node, fading toward a target volume.
    private var loopNodes: [String: AVAudioPlayerNode] = [:]
    private var loopBuffers: [String: AVAudioPCMBuffer] = [:]
    private var loopVolume: [String: Float] = [:]
    private var loopTarget: [String: Float] = [:]
    private var loopsHeld = false
    /// Fade speeds, volume units per second (the beds are quiet, so ~1.5–2 s crossfades).
    private static let loopFadeIn: Float = 0.12
    private static let loopFadeOut: Float = 0.15
    private var format: AVAudioFormat?

    /// e.g. "kit 29/12 on · 14 played · 0 skipped": takes loaded / voices, engine running, counts.
    var debugStatus: String {
        "kit \(takes.values.reduce(0) { $0 + $1.count })/\(voices.count) \(engine.isRunning ? "on" : "OFF") · "
            + "\(played) played · \(skipped) skipped"
    }

    init() {
        // sfx_kit.py writes every clip in one format (48 kHz mono), so one set of voices plays any of them.
        var format: AVAudioFormat?
        for sound in KitSound.allCases {
            var list: [AVAudioPCMBuffer] = []
            for n in 1...8 {
                guard let url = Bundle.main.url(forResource: "kit_\(sound.rawValue)_\(n)", withExtension: "wav") else { break }
                guard let file = try? AVAudioFile(forReading: url),
                      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                    frameCapacity: AVAudioFrameCount(file.length)),
                      (try? file.read(into: buffer)) != nil else { continue }
                if format == nil { format = file.processingFormat }
                guard file.processingFormat == format else { continue }
                list.append(buffer)
            }
            if !list.isEmpty { takes[sound] = list }
        }
        guard let format else { return }
        self.format = format
        if let url = Bundle.main.url(forResource: "kit_ballRoll_loop", withExtension: "wav"),
           let file = try? AVAudioFile(forReading: url), file.processingFormat == format,
           let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
           (try? file.read(into: buffer)) != nil {
            let node = AVAudioPlayerNode()
            let vari = AVAudioUnitVarispeed()
            engine.attach(node)
            engine.attach(vari)
            if (try? engine.connectNode(node, to: vari, format: format)) != nil,
               (try? engine.connectNode(vari, to: engine.mainMixerNode, format: format)) != nil {
                node.volume = 0
                rollNode = node
                rollVari = vari
                rollBuffer = buffer
            }
        }
        for _ in 0..<Self.voiceCount {
            let node = AVAudioPlayerNode()
            let vari = AVAudioUnitVarispeed()
            engine.attach(node)
            engine.attach(vari)
            do {                                         // iOS 27's throwing connect (as Sound.swift)
                try engine.connectNode(node, to: vari, format: format)
                try engine.connectNode(vari, to: engine.mainMixerNode, format: format)
            } catch { continue }
            voices.append(node)
            pitch.append(vari)
            busyUntil.append(0)
        }
        engine.prepare()
        startEngine()
    }

    /// Starts (or restarts, after an interruption or a route change) the engine and its voices in the background.
    private func startEngine() {
        guard !starting, !voices.isEmpty else { return }
        starting = true
        let engine = self.engine
        let voices = self.voices
        let player = self
        Self.audioQueue.async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, options: [.mixWithOthers])
            try? session.setActive(true)
            if !engine.isRunning {
                do {
                    try engine.start()
                    for voice in voices { try? voice.playAudio() }
                } catch {}
            }
            Task { @MainActor in player.starting = false }
        }
    }

    /// S4: decode a table's own clips (WAVs in the kit's format; others are skipped) so playing them never loads a file.
    func preload(_ names: [String]) {
        guard let format else { return }
        for name in names where clips[name] == nil {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
                  let file = try? AVAudioFile(forReading: url), file.processingFormat == format,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else { continue }
            clips[name] = buffer
        }
    }

    /// S4: play a preloaded clip by name (same volume / rate rules as a kit sound).
    func play(clip name: String, volume: Float, rate: Float = 1) {
        guard volume > 0, let buffer = clips[name] else { skipped += 1; return }
        schedule(buffer, volume: volume, rate: rate)
    }

    /// `volume` 0…1 (the settings slider × any per-call gain; 0 plays nothing); `rate` 1 = as recorded, < 1 lower and
    /// longer (0.5 … 2).
    func play(_ sound: KitSound, volume: Float, rate: Float = 1) {
        guard volume > 0, let list = takes[sound] else { skipped += 1; return }
        let k = nextTake[sound, default: 0] % list.count
        nextTake[sound] = k + 1
        schedule(list[k], volume: volume, rate: rate)
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, volume: Float, rate: Float) {
        guard !voices.isEmpty else { skipped += 1; return }
        guard engine.isRunning else {
            skipped += 1
            startEngine()
            return
        }
        played += 1
        let now = CACurrentMediaTime()
        var pick = 0
        for i in voices.indices {
            if busyUntil[i] <= now { pick = i; break }
            if busyUntil[i] < busyUntil[pick] { pick = i }
        }
        let node = voices[pick]
        let r = max(0.5, min(2, rate))
        pitch[pick].rate = r
        busyUntil[pick] = now + Double(buffer.frameLength) / buffer.format.sampleRate / Double(r)
        node.volume = min(1, volume)
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying { try? node.playAudio() }
    }

    /// S3: call every frame with the roll's wanted volume (0 = silent; the settings slider already applied) and pitch
    /// (1 = as recorded). Both ease toward their targets (~80 ms) so speed changes don't step; the loop starts when
    /// wanted and stops once faded out.
    func setRoll(volume target: Float, rate: Float, dt: Float) {
        guard let node = rollNode, let vari = rollVari, let buffer = rollBuffer else { return }
        let k = min(1, max(0, dt) * 12)
        rollVolume += (max(0, min(1, target)) - rollVolume) * k
        rollRate += (max(0.5, min(2, rate)) - rollRate) * k
        if target > 0, !node.isPlaying, engine.isRunning {
            node.stop()
            node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            try? node.playAudio()
        }
        node.volume = rollVolume
        vari.rate = rollRate
        if target <= 0, rollVolume < 0.003, node.isPlaying {
            rollVolume = 0
            node.volume = 0
            node.stop()
        }
    }

    /// S3: silence the roll at once (pause, menu, liftoff hold).
    func stopRoll() {
        rollVolume = 0
        rollNode?.volume = 0
        if rollNode?.isPlaying == true { rollNode?.stop() }
    }

    // MARK: - S6: looping beds

    /// Decode a table's loops (WAVs in the kit's format) and give each its own player node.
    func preloadLoops(_ names: [String]) {
        guard let format else { return }
        for name in names where loopNodes[name] == nil {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
                  let file = try? AVAudioFile(forReading: url), file.processingFormat == format,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else { continue }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            guard (try? engine.connectNode(node, to: engine.mainMixerNode, format: format)) != nil else { continue }
            node.volume = 0
            loopNodes[name] = node
            loopBuffers[name] = buffer
            loopVolume[name] = 0
            loopTarget[name] = 0
        }
    }

    /// A loop's target volume, 0…1 (0 = fade out and stop).
    func setLoop(_ name: String, target: Float) {
        guard loopNodes[name] != nil else { return }
        loopTarget[name] = max(0, min(1, target))
    }

    /// Call every frame: fades each loop toward its target, starting it when wanted, stopping it once silent.
    func stepLoops(dt: Float) {
        guard !loopsHeld else { return }
        for (name, node) in loopNodes {
            guard let buffer = loopBuffers[name] else { continue }
            let target = loopTarget[name] ?? 0
            var volume = loopVolume[name] ?? 0
            if volume < target {
                volume = min(target, volume + Self.loopFadeIn * dt)
            } else if volume > target {
                volume = max(target, volume - Self.loopFadeOut * dt)
            }
            loopVolume[name] = volume
            if target > 0, !node.isPlaying, engine.isRunning {
                node.stop()
                node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
                try? node.playAudio()
            }
            node.volume = volume
            if target == 0, volume <= 0, node.isPlaying { node.stop() }
        }
    }

    /// Pause (true) or resume (false) the loops where they are, for the pause card.
    func holdLoops(_ held: Bool) {
        guard held != loopsHeld else { return }
        loopsHeld = held
        for (name, node) in loopNodes {
            if held {
                if node.isPlaying { node.pause() }
            } else if (loopVolume[name] ?? 0) > 0, engine.isRunning {
                try? node.playAudio()
            }
        }
    }

    /// Silence every loop at once (the menu, an unwatched robot).
    func stopLoops() {
        loopsHeld = false
        for (name, node) in loopNodes {
            loopTarget[name] = 0
            loopVolume[name] = 0
            node.stop()
        }
    }
}
