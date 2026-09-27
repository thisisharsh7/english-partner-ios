import FluidAudio
import Foundation

/// Maya's voice: Kokoro-82M on the Neural Engine (FluidAudio), downloaded on first launch.
final class Voice {
    static let sampleRate = 24_000.0
    private let manager: KokoroAneManager
    var name: String

    private init(manager: KokoroAneManager, name: String) {
        self.manager = manager
        self.name = name
    }

    static func load(voice: String) async throws -> Voice {
        let manager = KokoroAneManager(variant: .english, defaultVoice: voice)
        try await manager.initialize(preloadVoices: [voice])
        return Voice(manager: manager, name: voice)
    }

    /// 24 kHz samples for `text`.
    func synthesize(_ text: String, speed: Float = 0.95) async throws -> [Float] {
        try await manager.synthesizeDetailed(text: text, voice: name, speed: speed).samples
    }
}
