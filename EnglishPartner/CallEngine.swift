import FluidAudio
import Foundation
import FoundationModels
import Observation

/// Runs a call: listens (voice detection + Smart Turn + live transcription), thinks (Apple's
/// on-device model), speaks (Kokoro), and lets the learner interrupt. Mirrors run_duplex in the
/// Mac app's partner.py.
@MainActor @Observable
final class CallEngine {
    enum Phase: Equatable { case idle, loading(String), listening, thinking, speaking, failed(String) }
    struct Line: Identifiable { let id = UUID(); let fromLearner: Bool; var text: String }

    var phase: Phase = .idle
    var downloadedMB = 0  // grows while first-time models download, so the learner sees progress
    var lines: [Line] = []
    var partial = ""
    var voiceId = "af_heart"

    private var audio: AudioIO?
    private var voice: Voice?
    private var vad: VadManager?
    private var smartTurn: SmartTurn?
    private var brain: Brain?
    private var listener: Task<Void, Never>?
    private var replyTask: Task<Void, Never>?
    private var revealTask: Task<Void, Never>?
    /// Maya's words with the moment each one is heard, so the transcript shows them as she says them.
    private var schedule: [(word: String, at: Date)] = []
    private var cutOffNote: String?  // tells the brain what the learner actually heard before cutting in

    var inCall: Bool { audio != nil }

    func start() async {
        do {
            guard case .available = SystemLanguageModel.default.availability else {
                phase = .failed("Apple Intelligence isn't available. Turn it on in Settings and let its model download.")
                return
            }
            let meter = Task { [weak self] in
                let start = Self.modelBytes()
                while !Task.isCancelled {
                    self?.downloadedMB = Int((Self.modelBytes() - start) / 1_000_000)
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            defer { meter.cancel() }
            phase = .loading("Step 1 of 4: speech recognition model…")
            try await Transcriber.prepare()
            if vad == nil {
                phase = .loading("Step 2 of 4: voice detection…")
                vad = try await VadManager()
                phase = .loading("Step 3 of 4: end-of-sentence detection…")
                smartTurn = try await SmartTurn.load()
            }
            if voice == nil || voice?.name != voiceId {
                phase = .loading("Step 4 of 4: Maya's voice (about 350 MB, first time only)…")
                voice = try await Voice.load(voice: voiceId)
            }
            let name = Persona.voices.first { $0.id == voiceId }?.name ?? "Maya"
            brain = Brain(instructions: Persona.instructions(name: name))
            lines = []
            let audio = AudioIO()
            let (frames, sink) = AsyncStream<[Float]>.makeStream(bufferingPolicy: .unbounded)
            audio.onMic = { sink.yield($0) }
            try audio.start()
            self.audio = audio
            listener = Task.detached { [weak self] in await self?.listen(frames) }
            respond(to: "(The call starts. Greet me and ask your first question.)", show: false)
        } catch {
            phase = .failed("Couldn't start: \(error.localizedDescription)")
            end()
        }
    }

    /// Bytes of downloaded models on this phone (Application Support + Caches).
    nonisolated static func modelBytes() -> Int64 {
        let fm = FileManager.default
        var total: Int64 = 0
        for dir in [FileManager.SearchPathDirectory.applicationSupportDirectory, .cachesDirectory] {
            guard let root = fm.urls(for: dir, in: .userDomainMask).first,
                  let files = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { continue }
            for case let url as URL in files {
                total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        return total
    }

    var isLoading: Bool { if case .loading = phase { return true } else { return false } }

    func end() {
        listener?.cancel()
        replyTask?.cancel()
        audio?.stop()
        audio = nil
        if case .failed = phase {} else { phase = .idle }
    }

    // MARK: - Listening (off the main actor)

    /// Voice detection works in 256 ms chunks. A turn starts when speech is heard (while Maya
    /// talks, 2 chunks are needed so a cough doesn't stop her). At the first pause Smart Turn
    /// decides whether the sentence is finished; Maya waits at most 3.5 s.
    nonisolated private func listen(_ frames: AsyncStream<[Float]>) async {
        guard let (vad, smartTurn) = await MainActor.run(body: { () -> (VadManager, SmartTurn)? in
            guard let v = self.vad, let s = self.smartTurn else { return nil }
            return (v, s)
        }) else { return }
        let transcriber = Transcriber()
        transcriber.onPartial = { text in Task { @MainActor in self.partial = text } }

        let chunkSize = 4_096
        var pending: [Float] = []
        var state = await vad.makeStreamState()
        var preRoll: [Float] = []  // ~0.5 s before speech, so the first word isn't lost
        var turnAudio: [Float] = []
        var inTurn = false
        var speechRun = 0
        var silentChunks = 0

        for await frame in frames {
            if Task.isCancelled { break }
            pending += frame
            while pending.count >= chunkSize {
                let chunk = Array(pending.prefix(chunkSize))
                pending.removeFirst(chunkSize)
                guard let result = try? await vad.processStreamingChunk(
                    chunk, state: state, config: .default, returnSeconds: true, timeResolution: 2) else { continue }
                state = result.state
                let speech = result.probability > 0.5

                if !inTurn {
                    speechRun = speech ? speechRun + 1 : 0
                    let mayaTalking = await MainActor.run { self.mayaTalking }
                    if speech && mayaTalking { await MainActor.run { self.audio?.duck(true) } }
                    if !speech && speechRun == 0 && mayaTalking { await MainActor.run { self.audio?.duck(false) } }
                    if speechRun >= (mayaTalking ? 2 : 1) {
                        inTurn = true
                        silentChunks = 0
                        turnAudio = preRoll + chunk
                        await transcriber.feed(turnAudio)
                        await MainActor.run { self.learnerStarted() }
                    }
                    preRoll = Array((preRoll + chunk).suffix(8_000))
                    continue
                }

                turnAudio += chunk
                await transcriber.feed(chunk)
                silentChunks = result.probability < 0.35 ? silentChunks + 1 : 0
                guard silentChunks > 0 else { continue }
                let finished = silentChunks == 1 ? ((try? smartTurn.probability(turnAudio)) ?? 1) >= 0.5 : false
                if finished || Double(silentChunks) * 0.256 >= 3.5 {
                    inTurn = false
                    speechRun = 0
                    preRoll = []
                    let turnEnd = Date()
                    let text = await transcriber.finish()
                    let asrSecs = Date().timeIntervalSince(turnEnd)
                    await MainActor.run { self.partial = "" }
                    if !text.isEmpty {
                        await MainActor.run { self.respond(to: text, show: true, turnEnd: turnEnd, asrSecs: asrSecs) }
                    }
                }
            }
        }
        await transcriber.cancel()
    }

    private var mayaTalking: Bool { (audio?.isSpeaking ?? false) || replyTask != nil }

    /// The learner started talking: if Maya is talking, she stops (barge-in).
    private func learnerStarted() {
        guard let audio else { return }
        if audio.isSpeaking || replyTask != nil {
            replyTask?.cancel()
            replyTask = nil
            revealTask?.cancel()  // the transcript stops at the word she reached
            revealTask = nil
            let heard = lines.last(where: { !$0.fromLearner })?.text ?? ""
            cutOffNote = "Note: I interrupted you, and I only heard you say: \(heard)... Now I say: "
            audio.stopPlayback()
        }
        phase = .listening
    }

    // MARK: - Replying

    /// Spread a spoken piece's words over its audio (longer words take longer) and reveal them
    /// in the transcript as they are heard.
    private func scheduleWords(_ piece: String, start: Date, seconds: Double) {
        let words = piece.split(separator: " ").map(String.init)
        let weights = words.map { Double($0.count + 1) }
        let total = weights.reduce(0, +)
        var t = 0.0
        for (w, weight) in zip(words, weights) {
            schedule.append((w, start.addingTimeInterval(t)))
            t += seconds * weight / total
        }
        if revealTask == nil {
            lines.append(Line(fromLearner: false, text: ""))
            let index = lines.count - 1
            revealTask = Task { [weak self] in
                while !Task.isCancelled, let self {
                    let heard = self.schedule.prefix { $0.at <= Date() }.map(\.word).joined(separator: " ")
                    if self.lines.indices.contains(index), self.lines[index].text != heard { self.lines[index].text = heard }
                    if self.replyTask == nil && heard.count >= self.schedule.map(\.word).joined(separator: " ").count { break }
                    try? await Task.sleep(for: .milliseconds(60))
                }
            }
        }
    }

    private func respond(to text: String, show: Bool, turnEnd: Date? = nil, asrSecs: Double = 0) {
        guard let brain, let voice, let audio else { return }
        if show { lines.append(Line(fromLearner: true, text: text)) }
        phase = .thinking
        schedule = []
        let prompt = (show ? (cutOffNote ?? "") : "") + text
        cutOffNote = nil
        replyTask = Task { [weak self] in
            let askedAt = Date()
            var first = true
            do {
                for try await piece in brain.reply(to: prompt) {
                    if Task.isCancelled { break }
                    let thinkSecs = Date().timeIntervalSince(askedAt)
                    let voiceStart = Date()
                    let samples = try await voice.synthesize(piece)
                    let voiceSecs = Date().timeIntervalSince(voiceStart)
                    if Task.isCancelled { break }
                    let startsAt = audio.play(samples)
                    guard let self else { return }
                    if first, let turnEnd {
                        print(String(format: "reply after %.1fs (words %.1f, thinking %.1f, voice %.1f)",
                                     startsAt.timeIntervalSince(turnEnd), asrSecs, thinkSecs, voiceSecs))
                    }
                    first = false
                    self.scheduleWords(piece, start: startsAt, seconds: Double(samples.count) / Voice.sampleRate)
                    self.phase = .speaking
                }
            } catch {
                self?.lines.append(Line(fromLearner: false, text: "(Sorry, I lost my train of thought.)"))
            }
            // Wait for the audio to finish, then it's the learner's turn.
            while !Task.isCancelled, audio.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled, let self {
                self.replyTask = nil
                self.revealTask = nil
                self.phase = .listening
            }
        }
    }
}
