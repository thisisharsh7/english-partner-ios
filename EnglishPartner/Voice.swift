import FluidAudio
import Foundation

/// Maya's voice: Kokoro-82M on the Neural Engine (FluidAudio), downloaded on first launch. If Kokoro
/// fails to download or load, Apple's system voice for her accent speaks instead (SystemVoice).
final class Voice {
    static let sampleRate = 24_000.0
    private let manager: KokoroAneManager?
    var name: String
    /// Kokoro didn't load: the system voice is speaking (the next call tries Kokoro again).
    var isFallback: Bool { manager == nil }
    /// How many of Persona.voiceWarmUps this voice has synthesised (CallEngine.warmVoiceLengths).
    var warmedLengths = 0

    private init(manager: KokoroAneManager?, name: String) {
        self.manager = manager
        self.name = name
    }

    /// The "forceSystemVoice" launch argument (`-forceSystemVoice YES`) skips Kokoro, to test the fallback.
    static func load(voice: String) async throws -> Voice {
        do {
            if UserDefaults.standard.bool(forKey: "forceSystemVoice") { throw SystemVoice.Failure() }
            let t0 = Date()
            let manager = KokoroAneManager(variant: .english, defaultVoice: voice)
            // Every character's voice, not just this one: each is its own small download, and fetching
            // them all on the first call keeps later calls with other characters working offline.
            try await manager.initialize(preloadVoices: Set(Persona.voices.map(\.id)))
            print(String(format: "timing: Kokoro load %.2f s (%d voices)", Date().timeIntervalSince(t0), Persona.voices.count))
            return Voice(manager: manager, name: voice)
        } catch {
            guard SystemVoice.available else { throw error }
            print("voice: Kokoro didn't load (\(error.localizedDescription)), using the system voice \(SystemVoice.voice(for: voice)?.identifier ?? "?")")
            _ = try? await SystemVoice.synthesize("Hello.", voice: voice, speed: 1)  // the first one takes ~1 s
            return Voice(manager: nil, name: voice)
        }
    }

    /// 24 kHz samples for `text`, plus mouth shapes timed from Kokoro's own per-sound durations.
    func synthesize(_ text: String, speed: Float = 0.95) async throws -> (samples: [Float], visemes: [Viseme]) {
        guard let manager else { return try await SystemVoice.synthesize(text, voice: name, speed: speed) }
        let r = try await manager.synthesizeDetailed(text: text, voice: name, speed: speed)
        return (r.samples, Self.visemes(phonemes: r.phonemes, durations: r.predictedDurations, samples: r.samples.count))
    }

    /// 24 kHz samples for `text` in another preloaded voice (the in-call hints' neutral voice).
    func synthesizeSamples(_ text: String, voice id: String, speed: Float) async throws -> [Float] {
        guard let manager else { return try await SystemVoice.synthesize(text, voice: id, speed: speed).samples }
        return try await manager.synthesizeDetailed(text: text, voice: id, speed: speed).samples
    }

    struct Viseme { let shape: String; let start: Double; let duration: Double }

    /// Kokoro phoneme (misaki IPA) -> Oculus viseme, the mouth shapes the avatar knows (same
    /// table as the Mac app). Stress and length marks aren't listed: their time joins the sound before.
    private static let shapeOf: [Character: String] = {
        var m: [Character: String] = [:]
        for (shape, chars) in ["PP": "pbm", "FF": "fv", "TH": "θð", "DD": "tdɾʔ", "kk": "kgŋhx", "CH": "ʧʤʃʒ",
                               "SS": "sz", "nn": "nlɫ", "RR": "ɹrɚɝ", "aa": "ɑaæʌɐIW", "E": "ɛeAəᵊ",
                               "I": "iɪjᵻy", "O": "ɔoOQYɒ", "U": "uʊw", "sil": " ,.?!;:—-"] {
            for c in chars { m[c] = shape }
        }
        return m
    }()

    /// `durations` has one frame count per phoneme plus the start/end tokens. Frames are turned
    /// into seconds from the audio length, so any `speed` lines up (Kokoro applies it to the durations
    /// before making the audio). Returns [] if they don't line up (then no lip data).
    static func visemes(phonemes: String, durations: [Int32], samples: Int) -> [Viseme] {
        let chars = Array(phonemes)
        let total = durations.reduce(0) { $0 + Int($1) }
        guard durations.count == chars.count + 2, total > 0 else { return [] }
        let frame = Double(samples) / sampleRate / Double(total)
        var out: [Viseme] = []
        var t = Double(durations[0]) * frame
        for (c, n) in zip(chars, durations.dropFirst()) {
            let d = Double(n) * frame
            if let shape = shapeOf[c], out.last?.shape != shape {
                out.append(Viseme(shape: shape, start: t, duration: d))
            } else if let last = out.last {
                out[out.count - 1] = Viseme(shape: last.shape, start: last.start, duration: last.duration + d)
            }
            t += d
        }
        return out
    }
}
