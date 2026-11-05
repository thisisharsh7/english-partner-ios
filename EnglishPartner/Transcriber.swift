import AVFoundation
import Speech

/// Live speech-to-text with Apple's on-device SpeechAnalyzer, in the learner's English (SpeechAccent).
/// Ported from the Mac app's asr/apple_stream.swift: one analyzer per learner turn,
/// word-by-word partials, and the final text ~0.1-0.3 s after the turn ends. The next turn's
/// analyzer is built and prepared as soon as one ends, so the first words of an interruption
/// don't wait for a cold start.
/// Chosen after testing on the learner's voice: it keeps their real mistakes.
final class Transcriber {
    /// Chosen by `prepare` at the start of each call (Settings > My Accent, else the phone's region).
    private(set) static var locale = Locale(identifier: "en-US")

    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var results: Task<(String, [[String]], [(letters: Int, confidence: Double?)]), Error>?
    /// The last finished turn's alternative transcriptions (Intent.turns), for intent checks only.
    private(set) var alternatives: [String] = []
    /// The last finished turn's confidence (SayBetter.turnConfidence), nil when the recogniser gave none.
    private(set) var confidence: Double?
    private var converter: AVAudioConverter?
    private var inFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.micRate, channels: 1)!
    private var outFormat: AVAudioFormat?
    var onPartial: ((String) -> Void)?
    /// Names the recogniser should know (AnalysisContext contextual strings): the learner's, then the
    /// characters'. Set at the start of each call; never a lesson goal, hint or correction, which would
    /// write the words the learner is judged on (accents_narrowing_raw_text.md 3.2).
    static var vocabulary: [String] = []

    /// At most 100 phrases of 1-2 words (Apple's limit across all tags).
    static func words(learner: String?, characters: [String]) -> [String] {
        var out: [String] = []
        for w in (learner.map { [LearnerName.first($0)] } ?? []) + characters where !w.isEmpty && !out.contains(w) { out.append(w) }
        return Array(out.prefix(100))
    }

    /// The English variants this phone's recogniser supports (BCP-47), for the locale and Settings.
    static func supported() async -> Set<String> {
        Set(await SpeechTranscriber.supportedLocales.map { $0.identifier(.bcp47) }.filter { $0.hasPrefix("en-") })
    }

    /// Pick the locale for this call and download its language model once (needs internet the first time).
    static func prepare() async throws {
        let id = SpeechAccent.choose(.current(), region: Locale.current.region?.identifier,
                                     preferred: Locale.preferredLanguages, supported: await supported())
        locale = Locale(identifier: id)
        print("speech locale \(id)")
        let probe = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if !(await SpeechTranscriber.installedLocales).contains(where: { $0.identifier(.bcp47) == id }) {
            // A few locales can be reserved per app; free one we no longer use rather than fail.
            let reserved = await AssetInventory.reservedLocales
            if reserved.count >= AssetInventory.maximumReservedLocales,
               let old = reserved.first(where: { $0.identifier(.bcp47) != id }) {
                _ = await AssetInventory.release(reservedLocale: old)
            }
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [probe]) {
                try await request.downloadAndInstall()
            }
        }
    }

    var isActive: Bool { analyzer != nil }

    private func begin() async {
        let t = SpeechTranscriber(locale: Self.locale, transcriptionOptions: [],
                                  reportingOptions: [.volatileResults, .fastResults, .alternativeTranscriptions],
                                  attributeOptions: [.transcriptionConfidence])
        let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
        outFormat = format
        converter = format.flatMap { AVAudioConverter(from: inFormat, to: $0) }
        let (stream, cont) = AsyncStream<AnalyzerInput>.makeStream()
        input = cont
        let a = SpeechAnalyzer(inputSequence: stream, modules: [t])
        analyzer = a
        transcriber = t
        if !Self.vocabulary.isEmpty {
            let ctx = AnalysisContext()
            ctx.contextualStrings[.general] = Self.vocabulary
            try? await a.setContext(ctx)
        }
        try? await a.prepareToAnalyze(in: format)
        let onPartial = self.onPartial
        results = Task {
            var finals = ""
            var alternatives: [[String]] = []  // per final result: its best text, then its alternatives
            var runs: [(letters: Int, confidence: Double?)] = []  // the final results' runs, for turnConfidence
            for try await r in t.results {
                let text = String(r.text.characters)
                if r.isFinal {
                    finals += text
                    alternatives.append([text] + r.alternatives.map { String($0.characters) }.filter { $0 != text })
                    for run in r.text.runs {
                        let letters = r.text[run.range].characters.filter(\.isLetter).count
                        runs.append((letters, run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self]))
                    }
                }
                onPartial?((r.isFinal ? finals : finals + text).trimmingCharacters(in: .whitespaces))
            }
            return (finals, alternatives, runs)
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

    /// End the turn and return its text; its alternatives are in `alternatives`.
    func finish() async -> String {
        alternatives = []
        confidence = nil
        guard let analyzer else { return "" }
        input?.finish()
        try? await analyzer.finalizeAndFinishThroughEndOfInput()
        let (text, segments, runs) = (try? await results?.value) ?? ("", [], [])
        alternatives = Intent.turns(segments)
        confidence = SayBetter.turnConfidence(runs)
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
