import CoreML
import Foundation

/// Smart Turn v3.2 (Pipecat): does the learner's speech sound finished? The CoreML version
/// (aufklarer/Smart-Turn-v3.2-CoreML) has the Whisper front end built in, so it takes the last
/// 8 s of raw 16 kHz audio and returns one probability. Downloaded once on first launch, pinned to a
/// Hugging Face commit (`main` on 9 Oct 2026), so a re-upload upstream can't change what learners get.
final class SmartTurn {
    private static let repo = "https://huggingface.co/aufklarer/Smart-Turn-v3.2-CoreML/resolve/75f069717f500947195fa1945c46ddb472559cff/"
    private static let files = ["smart_turn.mlmodelc/analytics/coremldata.bin", "smart_turn.mlmodelc/coremldata.bin",
                                "smart_turn.mlmodelc/model.mil", "smart_turn.mlmodelc/weights/weight.bin"]
    private static let window = 128_000
    private let model: MLModel

    private init(model: MLModel) { self.model = model }

    static func load() async throws -> SmartTurn {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true).appendingPathComponent("smart-turn")
        for file in files {
            let dest = dir.appendingPathComponent(file)
            if FileManager.default.fileExists(atPath: dest.path) { continue }
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            let (tmp, _) = try await URLSession.shared.download(from: URL(string: repo + file)!)
            try FileManager.default.moveItem(at: tmp, to: dest)
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var d = dir
        try? d.setResourceValues(values)
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine
        return SmartTurn(model: try MLModel(contentsOf: dir.appendingPathComponent("smart_turn.mlmodelc"), configuration: config))
    }

    /// Probability (0-1) that the turn in `audio` (16 kHz) is complete.
    func probability(_ audio: [Float]) throws -> Float {
        let tail = audio.suffix(Self.window)
        let input = try MLMultiArray(shape: [1, NSNumber(value: Self.window)], dataType: .float32)
        let pad = Self.window - tail.count  // zeros at the front, newest audio last
        let ptr = input.dataPointer.bindMemory(to: Float.self, capacity: Self.window)
        ptr.initialize(repeating: 0, count: pad)
        for (i, x) in tail.enumerated() { ptr[pad + i] = x }
        let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["audio": input]))
        return out.featureValue(for: "probability")?.multiArrayValue?[0].floatValue ?? 1
    }
}
