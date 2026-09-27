import AVFoundation
import Speech

/// Live speech-to-text with Apple's on-device SpeechAnalyzer, Indian English.
/// Ported from the Mac app's asr/apple_stream.swift: one analyzer per learner turn,
/// word-by-word partials, and the final text ~0.1-0.3 s after the turn ends. The next turn's
/// analyzer is built and prepared as soon as one ends, so the first words of an interruption
/// don't wait for a cold start.
/// Chosen after testing on the learner's voice: it keeps their real mistakes.
final class Transcriber {
    static let locale = Locale(identifier: "en-IN")

    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var results: Task<String, Error>?
    private var converter: AVAudioConverter?
    private var inFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.micRate, channels: 1)!
    private var outFormat: AVAudioFormat?
    var onPartial: ((String) -> Void)?

    /// Download the language model once (needs internet the first time).
    static func prepare() async throws {
        let probe = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if !(await SpeechTranscriber.installedLocales).contains(where: { $0.identifier(.bcp47) == "en-IN" }),
           let request = try await AssetInventory.assetInstallationRequest(supporting: [probe]) {
            try await request.downloadAndInstall()
        }
    }

    var isActive: Bool { analyzer != nil }

    private func begin() async {
        let t = SpeechTranscriber(locale: Self.locale, transcriptionOptions: [],
                                  reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
        outFormat = format
        converter = format.flatMap { AVAudioConverter(from: inFormat, to: $0) }
        let (stream, cont) = AsyncStream<AnalyzerInput>.makeStream()
        input = cont
        let a = SpeechAnalyzer(inputSequence: stream, modules: [t])
        analyzer = a
        transcriber = t
        try? await a.prepareToAnalyze(in: format)
        let onPartial = self.onPartial
        results = Task {
            var finals = ""
            for try await r in t.results {
                let text = String(r.text.characters)
                if r.isFinal { finals += text }
                onPartial?((r.isFinal ? finals : finals + text).trimmingCharacters(in: .whitespaces))
            }
            return finals
        }
    }

    /// Build the next turn's analyzer now, so it's ready before the learner speaks.
    func prewarm() async {
        if analyzer == nil { await begin() }
    }

    /// Feed 16 kHz mono samples of the current turn (a turn starts on the first call).
    func feed(_ samples: [Float]) async {
        if analyzer == nil { await begin() }
        guard let outFormat, let buf = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(samples.count))
        else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        guard let converter else { input?.yield(AnalyzerInput(buffer: buf)); return }
        // SpeechAnalyzer silently returns nothing unless audio is in its preferred format.
        let cap = AVAudioFrameCount(Double(samples.count) * outFormat.sampleRate / inFormat.sampleRate) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: cap) else { return }
        var given = false
        converter.convert(to: out, error: nil) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return buf
        }
        input?.yield(AnalyzerInput(buffer: out))
    }

    /// End the turn and return its text.
    func finish() async -> String {
        guard let analyzer else { return "" }
        input?.finish()
        try? await analyzer.finalizeAndFinishThroughEndOfInput()
        let text = (try? await results?.value) ?? ""
        reset()
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// Drop the current turn (e.g. background noise).
    func cancel() async {
        input?.finish()
        await analyzer?.cancelAndFinishNow()
        results?.cancel()
        reset()
    }

    private func reset() {
        analyzer = nil
        transcriber = nil
        input = nil
        results = nil
    }
}
