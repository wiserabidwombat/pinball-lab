import AVFoundation
import QuartzCore
import Foundation

// Pinball Lab Table 12 (Kaiju Protocol): Custom synthesized AVAudioEngine sound player.
// Pre-synthesizes all 25 Kaiju / Mecha / pinball mechanical effects into 44.1 kHz mono PCM buffers
// once at init and dispatches them across 12 pooled voices with zero main-thread blocking.

enum KaijuSound: String, CaseIterable {
    // Mechanical pinball
    case flipper, sling, bumper, lane, lanesComplete, standup, spinner, kickback, launch
    // Kaiju & Mecha toys
    case towerHit, towerCollapse, subwayWhoosh, railgunLoad, railgunFire, kaijuRoar, hexShieldUp, hexShieldSave
    // Shots & modes
    case ramp, orbit, skillShot, bossStart, bossDefeat, multiballStart, jackpot, superJackpot, citySaved, ballSave, drain
}

@MainActor
final class KaijuSoundPlayer {
    private let engine = AVAudioEngine()
    private var buffers: [KaijuSound: AVAudioPCMBuffer] = [:]
    private var voices: [AVAudioPlayerNode] = []
    private var busyUntil: [CFTimeInterval] = []
    private static let voiceCount = 12
    private static let sampleRate: Double = 44_100
    private static let audioQueue = DispatchQueue(label: "PinballLab.kaijuAudio", qos: .userInitiated)
    private var starting = false

    init() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1) else { return }
        for sound in KaijuSound.allCases {
            buffers[sound] = Self.synthesize(sound, format: format)
        }
        for _ in 0..<Self.voiceCount {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            do { try engine.connectNode(node, to: engine.mainMixerNode, format: format) } catch { continue }
            voices.append(node)
            busyUntil.append(0)
        }
        engine.prepare()
        startEngine()
    }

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
            if !engine.isRunning, (try? engine.start()) != nil {
                for voice in voices { try? voice.playAudio() }
            }
            Task { @MainActor in player.starting = false }
        }
    }

    func play(_ sound: KaijuSound, volume: Float) {
        guard volume > 0, let buffer = buffers[sound], !voices.isEmpty else { return }
        guard engine.isRunning else {
            startEngine()
            return
        }
        let now = CACurrentMediaTime()
        var pick = 0
        for i in voices.indices {
            if busyUntil[i] <= now { pick = i; break }
            if busyUntil[i] < busyUntil[pick] { pick = i }
        }
        let node = voices[pick]
        busyUntil[pick] = now + Double(buffer.frameLength) / Self.sampleRate
        node.volume = volume
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying { try? node.playAudio() }
    }

    // MARK: - Procedural Synthesis

    private static func makeBuffer(duration: Double, format: AVAudioFormat, fill: (Double, Double) -> Double) -> AVAudioPCMBuffer {
        let count = max(1, Int(duration * sampleRate))
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
        buf.frameLength = AVAudioFrameCount(count)
        guard let ch = buf.floatChannelData?[0] else { return buf }
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let u = Double(i) / Double(count)
            let s = fill(t, u)
            ch[i] = Float(max(-0.95, min(0.95, s)))
        }
        return buf
    }

    private static func noise(_ i: Double) -> Double {
        let x = sin(i * 12_989.233 + 78.233) * 43_758.5453
        return (x - floor(x)) * 2.0 - 1.0
    }

    private static func chord(_ t: Double, freqs: [Double], gain: Double) -> Double {
        var sum = 0.0
        for f in freqs { sum += sin(2 * .pi * f * t) }
        return sum * gain / Double(max(1, freqs.count))
    }

    private static func synthesize(_ sound: KaijuSound, format: AVAudioFormat) -> AVAudioPCMBuffer {
        switch sound {
        case .flipper:
            // Crisp solenoid clack + low mechanical thump
            return makeBuffer(duration: 0.055, format: format) { t, _ in
                let click = noise(t * sampleRate) * exp(-t * 140) * 0.45
                let thump = sin(2 * .pi * (170 - 90 * min(1, t / 0.04)) * t) * exp(-t * 65) * 0.50
                return click + thump
            }

        case .sling:
            // Snappy coil pop
            return makeBuffer(duration: 0.09, format: format) { t, _ in
                let f = 260 + 240 * exp(-t * 40)
                let body = sin(2 * .pi * f * t) * exp(-t * 42) * 0.55
                let snap = noise(t * sampleRate) * exp(-t * 95) * 0.25
                return body + snap
            }

        case .bumper:
            // Reactor thump + electric pop
            return makeBuffer(duration: 0.12, format: format) { t, _ in
                let f = 140 + 420 * exp(-t * 35)
                let thump = sin(2 * .pi * f * t) * exp(-t * 28) * 0.60
                let zap = sin(2 * .pi * 920 * t) * exp(-t * 55) * 0.18
                return thump + zap
            }

        case .lane:
            // Bright retro arcade blip
            return makeBuffer(duration: 0.11, format: format) { t, _ in
                let f = 660 + 220 * (t / 0.11)
                return sin(2 * .pi * f * t) * exp(-t * 22) * 0.42
            }

        case .lanesComplete:
            // Ascending 3-note triad chime
            return makeBuffer(duration: 0.34, format: format) { t, _ in
                let note: Double = t < 0.09 ? 523.25 : (t < 0.18 ? 659.25 : 783.99)
                let local = t < 0.09 ? t : (t < 0.18 ? t - 0.09 : t - 0.18)
                return (sin(2 * .pi * note * t) + 0.3 * sin(4 * .pi * note * t)) * exp(-local * 14) * 0.42
            }

        case .standup:
            // Metallic Power Grid ping
            return makeBuffer(duration: 0.12, format: format) { t, _ in
                let env = exp(-t * 28)
                return (sin(2 * .pi * 880 * t) * 0.5 + sin(2 * .pi * 1320 * t) * 0.35 + noise(t * sampleRate) * 0.15) * env * 0.45
            }

        case .spinner:
            // Tight metallic blade tick
            return makeBuffer(duration: 0.032, format: format) { t, _ in
                (sin(2 * .pi * 1650 * t) * 0.6 + noise(t * sampleRate) * 0.4) * exp(-t * 140) * 0.32
            }

        case .kickback:
            // Hydraulic surge + rising laser kick
            return makeBuffer(duration: 0.24, format: format) { t, _ in
                let f = 180 + 780 * (t / 0.24)
                let wave = sin(2 * .pi * f * t) + 0.3 * sin(2 * .pi * f * 1.5 * t)
                return wave * exp(-t * 9) * 0.52
            }

        case .launch:
            // Plunger spring release
            return makeBuffer(duration: 0.18, format: format) { t, _ in
                let f = 140 + 380 * (t / 0.18)
                return (sin(2 * .pi * f * t) * 0.5 + noise(t * sampleRate) * exp(-t * 35) * 0.25) * exp(-t * 14) * 0.48
            }

        case .towerHit:
            // Concrete crunch + metallic resonance
            return makeBuffer(duration: 0.16, format: format) { t, _ in
                let crunch = noise(t * sampleRate) * exp(-t * 26) * 0.45
                let bass = sin(2 * .pi * (135 - 50 * t / 0.16) * t) * exp(-t * 18) * 0.45
                return crunch + bass
            }

        case .towerCollapse:
            // Seismic skyscraper collapse rumble + crash
            return makeBuffer(duration: 0.55, format: format) { t, _ in
                let env = exp(-t * 4.8)
                let rumble = sin(2 * .pi * (78 - 34 * (t / 0.55)) * t) * 0.55
                let debris = noise(t * sampleRate) * (0.45 * exp(-t * 6.0))
                return (rumble + debris) * env * 0.72
            }

        case .subwayWhoosh:
            // Underground transit swoosh
            return makeBuffer(duration: 0.36, format: format) { t, u in
                let env = sin(.pi * u)
                let f = 220 + 480 * sin(.pi * u)
                return (sin(2 * .pi * f * t) * 0.35 + noise(t * sampleRate) * 0.25) * env * 0.52
            }

        case .railgunLoad:
            // Capacitor charge-up sweep
            return makeBuffer(duration: 0.32, format: format) { t, u in
                let f = 240 + 960 * u * u
                let hum = sin(2 * .pi * f * t) + 0.35 * sin(2 * .pi * (f * 2) * t)
                return hum * min(1, u * 6) * (1 - 0.3 * u) * 0.38
            }

        case .railgunFire:
            // Massive electromagnetic railgun blast + sub punch
            return makeBuffer(duration: 0.42, format: format) { t, _ in
                let sub = sin(2 * .pi * (150 * exp(-t * 6.5) + 42) * t) * exp(-t * 6.5) * 0.65
                let crack = noise(t * sampleRate) * exp(-t * 18) * 0.55
                let zing = sin(2 * .pi * (1400 * exp(-t * 9)) * t) * exp(-t * 10) * 0.30
                return sub + crack + zing
            }

        case .kaijuRoar:
            // Deep frequency-modulated monster roar
            return makeBuffer(duration: 0.58, format: format) { t, u in
                let env = min(1, u * 10) * exp(-max(0, u - 0.15) * 3.2)
                let base = 115 - 45 * u
                let growl = sin(2 * .pi * 28 * t) * 26
                let carrier = sin(2 * .pi * (base + growl) * t) + 0.45 * sin(2 * .pi * (base * 1.52 + growl) * t)
                let grit = noise(t * sampleRate) * 0.25
                return (carrier * 0.55 + grit) * env * 0.72
            }

        case .hexShieldUp:
            // Crystalline forcefield activation
            return makeBuffer(duration: 0.34, format: format) { t, u in
                let f1 = 440 + 440 * u
                let f2 = 660 + 660 * u
                return (sin(2 * .pi * f1 * t) + sin(2 * .pi * f2 * t)) * 0.28 * sin(.pi * min(1, u * 1.1))
            }

        case .hexShieldSave:
            // Electric barrier deflection zap
            return makeBuffer(duration: 0.22, format: format) { t, _ in
                let f = 980 - 460 * (t / 0.22)
                let zap = sin(2 * .pi * f * t) + 0.4 * sin(2 * .pi * (f * 1.5) * t)
                return zap * exp(-t * 13) * 0.48
            }

        case .ramp:
            // Rising comic-hero synth sweep
            return makeBuffer(duration: 0.28, format: format) { t, u in
                let f = 380 + 640 * u
                return (sin(2 * .pi * f * t) + 0.3 * sin(4 * .pi * f * t)) * exp(-t * 6) * 0.45
            }

        case .orbit:
            // Fast pass whoosh + chime
            return makeBuffer(duration: 0.24, format: format) { t, u in
                let chime = sin(2 * .pi * (740 + 180 * u) * t) * exp(-t * 10) * 0.35
                let whoosh = noise(t * sampleRate) * sin(.pi * u) * 0.18
                return chime + whoosh
            }

        case .skillShot:
            // Crisp 4-note victory stinger
            return makeBuffer(duration: 0.40, format: format) { t, _ in
                let notes = [523.25, 659.25, 783.99, 1046.50]
                let idx = min(3, Int(t / 0.085))
                let local = t - Double(idx) * 0.085
                return sin(2 * .pi * notes[idx] * t) * exp(-local * 12) * 0.50
            }

        case .bossStart:
            // Ominous Kaiju alert siren + low brass
            return makeBuffer(duration: 0.55, format: format) { t, u in
                let siren = sin(2 * .pi * (320 + 120 * sin(2 * .pi * 4.5 * t)) * t) * 0.28
                let brass = (sin(2 * .pi * 110 * t) + 0.5 * sin(2 * .pi * 165 * t)) * 0.35
                return (siren + brass) * min(1, u * 8) * exp(-max(0, u - 0.3) * 3.0) * 0.65
            }

        case .bossDefeat:
            // Explosion + heroic major power chord
            return makeBuffer(duration: 0.68, format: format) { t, _ in
                let boom = noise(t * sampleRate) * exp(-t * 7.5) * 0.38
                let fanfare = chord(t, freqs: [261.63, 329.63, 392.00, 523.25], gain: 0.65) * exp(-t * 3.2)
                return boom + fanfare
            }

        case .multiballStart:
            // Urgent klaxon + ascending synth fanfare
            return makeBuffer(duration: 0.60, format: format) { t, u in
                let notes = [293.66, 369.99, 440.00, 587.33]
                let idx = min(3, Int(t / 0.12))
                let local = t - Double(idx) * 0.12
                let lead = sin(2 * .pi * notes[idx] * t) * exp(-local * 7) * 0.45
                let bass = sin(2 * .pi * 146.83 * t) * (1 - 0.6 * u) * 0.30
                return lead + bass
            }

        case .jackpot:
            // Punchy arcade jackpot arpeggio
            return makeBuffer(duration: 0.42, format: format) { t, _ in
                let notes = [587.33, 739.99, 880.00, 1174.66]
                let idx = min(3, Int(t / 0.085))
                let local = t - Double(idx) * 0.085
                return (sin(2 * .pi * notes[idx] * t) + 0.35 * sin(4 * .pi * notes[idx] * t)) * exp(-local * 10) * 0.48
            }

        case .superJackpot:
            // Layered celebratory super jackpot chord
            return makeBuffer(duration: 0.62, format: format) { t, _ in
                let notes = [523.25, 659.25, 783.99, 1046.50, 1318.51]
                let idx = min(4, Int(t / 0.095))
                let local = t - Double(idx) * 0.095
                let arp = sin(2 * .pi * notes[idx] * t) * exp(-local * 8) * 0.42
                let pad = chord(t, freqs: [261.63, 392.00, 523.25], gain: 0.40) * exp(-t * 3.2)
                return arp + pad
            }

        case .citySaved:
            // Heroic Omega Protocol finale fanfare
            return makeBuffer(duration: 0.85, format: format) { t, _ in
                let env = exp(-t * 2.2)
                let hi: Double = t < 0.18 ? 523.25 : (t < 0.36 ? 659.25 : (t < 0.54 ? 783.99 : 1046.50))
                let lead = sin(2 * .pi * hi * t) * 0.38
                let brass = chord(t, freqs: [261.63, 329.63, 392.00, 523.25], gain: 0.55)
                return (lead + brass) * env
            }

        case .ballSave:
            // Bright rescue chime
            return makeBuffer(duration: 0.32, format: format) { t, _ in
                let f: Double = t < 0.12 ? 587.33 : 880.00
                let local = t < 0.12 ? t : t - 0.12
                return sin(2 * .pi * f * t) * exp(-local * 11) * 0.48
            }

        case .drain:
            // Descending power-down groan
            return makeBuffer(duration: 0.42, format: format) { t, u in
                let f = 220 * pow(0.32, u)
                return (sin(2 * .pi * f * t) + 0.25 * sin(2 * .pi * f * 2 * t)) * exp(-t * 5.2) * 0.48
            }
        }
    }
}
