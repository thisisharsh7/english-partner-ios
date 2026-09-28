import FluidAudio
import Foundation
import os
import FoundationModels
import Observation

/// Runs a call: listens (voice detection + Smart Turn + live transcription), thinks (Apple's
/// on-device model), speaks (Kokoro), and lets the learner interrupt. Mirrors run_duplex in the
/// Mac app's partner.py.
@MainActor @Observable
final class CallEngine {
    enum Phase: Equatable { case idle, loading(String), listening, thinking, speaking, failed(String) }
    struct Line: Identifiable { let id = UUID(); let fromLearner: Bool; var text: String }

    var phase: Phase = .idle { didSet { avatarState() } }
    let avatar = Avatar()
    var downloadedMB = 0  // grows while first-time models download, so the learner sees progress
    var lines: [Line] = []
    var partial = ""
    var voiceId = "af_heart" { didSet { avatar.voice = voiceId } }
    enum BrainChoice: String { case standard, smarter }
    /// Remembered across launches (it used to reset to Standard every time the app restarted).
    var brainChoice = BrainChoice(rawValue: UserDefaults.standard.string(forKey: "brain") ?? "") ?? .standard {
        didSet { UserDefaults.standard.set(brainChoice.rawValue, forKey: "brain") }
    }
    /// Which brain this call is actually using, shown in the call header.
    var usingSmarter = false

    /// Apple's on-device model can run here (Apple Intelligence phone, turned on and ready). The
    /// "forceBasic" launch argument (`-forceBasic YES`) pretends it can't, to test the Basic brain on a
    /// newer iPhone.
    static var appleBrainAvailable: Bool {
        guard !UserDefaults.standard.bool(forKey: "forceBasic") else { return false }
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    /// No brain can run yet: no Apple Intelligence, and neither Basic nor a ready Smarter downloaded.
    var needsBasic: Bool {
        !Self.appleBrainAvailable && ModelStore.basic.state != .ready
            && !(brainChoice == .smarter && ModelStore.shared.state == .ready)
    }

    /// Why Apple's model can't run, in words the learner can act on.
    static var appleBrainProblem: String {
        if UserDefaults.standard.bool(forKey: "forceBasic") { return "Test mode: acting like an iPhone without Apple Intelligence." }
        return switch SystemLanguageModel.default.availability {
        case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence is off: turn it on in the iPhone's Settings."
        case .unavailable(.modelNotReady): "Apple Intelligence is still getting ready: try again later."
        case .unavailable(.deviceNotEligible): "This iPhone can't use Apple Intelligence."
        default: "Apple Intelligence isn't available right now."
        }
    }
    var notice: String?  // e.g. why the smarter brain couldn't be used this time
    var startedAt: Date?  // for the call timer
    /// Mute: the mic keeps running (echo cancellation needs it) but nothing is listened to.
    var muted = false { didSet { muteFlag.set(muted ? "1" : "") } }
    private let muteFlag = LatestText()
    var micLevel: Double = 0  // 0-1, for the level meter while the learner talks
    var voiceActive = false  // the mic hears a voice right now (from loudness, not the recognizer, so no lag)
    private var lastLevelUpdate = Date.distantPast

    private var audio: AudioIO?
    private var voice: Voice?
    private var vad: VadManager?
    private var smartTurn: SmartTurn?
    private var brain: SpeakingBrain?
    private var llamaBrain: LlamaBrain?  // kept loaded between calls (loading takes a few seconds)
    private var listener: Task<Void, Never>?
    private var replyTask: Task<Void, Never>?
    private var revealTask: Task<Void, Never>?
    /// Maya's words with the moment each one is heard, so the transcript shows them as she says them.
    private var schedule: [(word: String, at: Date)] = []

    var inCall: Bool { audio != nil }

    func start() async {
        do {
            notice = nil
            let useSmarter = brainChoice == .smarter && ModelStore.shared.state == .ready
            // No Apple Intelligence on this phone: the Basic brain (downloaded once) instead.
            let useBasic = !useSmarter && !Self.appleBrainAvailable
            if useBasic && ModelStore.basic.state != .ready {
                phase = .failed("\(Self.appleBrainProblem) Or open Settings (gear) and download the Basic brain (\(ModelStore.basic.sizeText)) once.")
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
                let who = Persona.voices.first { $0.id == voiceId }?.name ?? "Maya"
                phase = .loading("Step 4 of 4: \(who)'s voice (first time only)…")
                voice = try await Voice.load(voice: voiceId)
            }
            let name = Persona.voices.first { $0.id == voiceId }?.name ?? "Maya"
            let greeting = Persona.greeting(name: name)
            brain = nil
            usingSmarter = false
            if useSmarter {
                // A 4B model needs ~3 GB; check there's room (with Kokoro and speech running).
                if os_proc_available_memory() > 3_200_000_000 || llamaBrain != nil {
                    phase = .loading("Loading the Smarter brain…")
                    let path = ModelStore.shared.fileURL.path
                    llamaBrain = nil
                    llamaBrain = try await Task.detached { try LlamaBrain(modelPath: path, name: name, greeting: greeting) }.value
                    brain = llamaBrain
                    usingSmarter = true
                } else {
                    notice = "Not enough free memory for the Smarter brain right now, so this call uses \(Self.appleBrainAvailable ? "Standard" : "Basic"). Close other apps and try again."
                }
            } else {
                llamaBrain = nil  // free its memory
            }
            if brain == nil && !Self.appleBrainAvailable && ModelStore.basic.state == .ready {
                phase = .loading("Loading the Basic brain…")
                let path = ModelStore.basic.fileURL.path
                llamaBrain = nil
                llamaBrain = try await Task.detached {
                    try LlamaBrain(modelPath: path, name: name, greeting: greeting, contextSize: 2048, thinkingModel: true)
                }.value
                brain = llamaBrain
            }
            if brain == nil {
                guard Self.appleBrainAvailable else {
                    phase = .failed("Apple Intelligence isn't available. Turn it on in Settings and let its model download.")
                    return
                }
                brain = Brain(name: name, greeting: greeting)
            }
            // A new call is a new conversation: nothing carries over from the last one.
            lines = []
            schedule = []
            revealTask?.cancel()
            revealTask = nil
            partial = ""
            mayaStoppedAt = .distantPast
            let audio = AudioIO()
            let (frames, sink) = AsyncStream<[Float]>.makeStream(bufferingPolicy: .unbounded)
            let muteFlag = self.muteFlag
            audio.onMic = { [weak self] samples in
                guard muteFlag.get().isEmpty else { return }
                sink.yield(samples)
                let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
                Task { @MainActor in self?.updateLevel(Double(rms)) }
            }
            try audio.start()
            self.audio = audio
            startedAt = Date()
            muted = false
            listener = Task.detached { [weak self] in await self?.listen(frames) }
            speakGreeting(greeting)
        } catch {
            // A first call that couldn't download its models is almost always no internet.
            phase = .failed(Self.firstDownloadNeeded
                ? "Couldn't download the voices. Check your internet and try again (only needed once)."
                : "Couldn't start the call: \(error.localizedDescription)")
            end()
        }
    }

    /// Smoothed mic level for the meter, updated at most ~15 times a second.
    private var lastLoud = Date.distantPast
    private func updateLevel(_ rms: Double) {
        guard Date().timeIntervalSince(lastLevelUpdate) > 0.066 else { return }
        lastLevelUpdate = Date()
        micLevel = micLevel * 0.5 + min(1, rms * 12) * 0.5
        if rms * 12 > 0.15 {
            lastLoud = Date()
            voiceActive = true
        } else if Date().timeIntervalSince(lastLoud) > 0.4 {
            voiceActive = false
        }
    }

    /// Settings > Reset Saybol: back to a fresh install. Deletes every downloaded model (brains,
    /// voices, voice and end-of-sentence detection) and the app's settings, and drops anything still
    /// loaded, so the next call downloads what it needs again. The system's speech recognition model
    /// is iOS's own and stays.
    func resetEverything() {
        guard !inCall else { return }
        ModelStore.shared.cancel()
        ModelStore.basic.cancel()
        brain = nil
        llamaBrain = nil
        voice = nil
        vad = nil
        smartTurn = nil
        let fm = FileManager.default
        let roots: [URL?] = [fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                     fm.urls(for: .cachesDirectory, in: .userDomainMask).first, fm.temporaryDirectory]
        for root in roots.compactMap({ $0 }) {
            (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil))?.forEach { try? fm.removeItem(at: $0) }
        }
        ModelStore.shared.delete()
        ModelStore.basic.delete()
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        brainChoice = .standard
        notice = nil
        phase = .idle
    }

    /// The voices and speech tools (~140 MB, from Hugging Face) aren't on the phone yet, so the next
    /// call downloads them first. Checked by folder, not by name: FluidAudio picks its own file names.
    static var firstDownloadNeeded: Bool {
        guard let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return true }
        let fluid = root.appendingPathComponent("fluidaudio/Models")
        let hasVoices = !((try? FileManager.default.contentsOfDirectory(atPath: fluid.path)) ?? []).isEmpty
        let hasTurn = FileManager.default.fileExists(atPath: root.appendingPathComponent("smart-turn/smart_turn.mlmodelc").path)
        return !(hasVoices && hasTurn)
    }

    /// Bytes of models the app downloaded (Application Support). Not Caches: iOS keeps its own
    /// compiled copies of the voice models there (e5rt cache, a fresh one per app install), which
    /// isn't a download and made "Downloaded" read 11 GB.
    nonisolated static func modelBytes() -> Int64 {
        bytes(in: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask))
    }

    /// iOS's compiled-model cache plus unfinished download pieces in tmp; iOS clears these when
    /// space runs low, and Reset deletes them.
    nonisolated static func cacheBytes() -> Int64 {
        bytes(in: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
              + [FileManager.default.temporaryDirectory])
    }

    nonisolated private static func bytes(in roots: [URL]) -> Int64 {
        var total: Int64 = 0
        for root in roots {
            guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { continue }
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
        replyTask = nil
        revealTask?.cancel()  // stop revealing the last reply's words
        revealTask = nil
        schedule = []
        partial = ""
        showPartial = false
        avatar.interrupt()
        startedAt = nil
        audio?.stop()
        audio = nil
        if case .failed = phase {} else { phase = .idle }
    }

    // MARK: - Listening (off the main actor)

    /// Voice detection works in 256 ms chunks. When Maya is quiet, a turn starts as soon as speech
    /// is heard. While she talks, some of her own voice leaks from the iPhone speaker back into the
    /// mic, so an interruption is confirmed in two steps: on the first speech she lowers her volume
    /// and transcribes; she stops once there are 2 words (or 1 real word) that aren't what she just
    /// said, or ~0.5 s of clear speech louder than her echo. At the first pause Smart Turn decides
    /// whether the sentence is finished; Maya waits at most 3.5 s. (research: text_sync_barge_in.md)
    nonisolated private func listen(_ frames: AsyncStream<[Float]>) async {
        guard let (vad, smartTurn) = await MainActor.run(body: { () -> (VadManager, SmartTurn)? in
            guard let v = self.vad, let s = self.smartTurn else { return nil }
            return (v, s)
        }) else { return }
        let transcriber = Transcriber()
        let heard = LatestText()
        transcriber.onPartial = { text in
            heard.set(text)
            Task { @MainActor in if self.showPartial { self.partial = text } }
        }

        let chunkSize = 4_096
        var pending: [Float] = []
        var state = await vad.makeStreamState()
        var preRoll: [Float] = []  // ~0.5 s before speech, so the first word isn't lost
        var turnAudio: [Float] = []
        var inTurn = false
        var silentChunks = 0
        var candidateSince: Date?  // possible interruption while Maya talks, not yet confirmed
        var startedDuringMaya = false  // only such turns can be her own echo
        var quietChunks = 0
        var loudChunks = 0  // consecutive clear-speech chunks louder than her echo, during a candidate
        var echoLevel: Float = 0  // mic loudness while only Maya talks (her echo), smoothed
        await transcriber.prewarm()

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
                let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))

                if !inTurn {
                    let mayaTalking = await MainActor.run { self.mayaTalking }
                    // Always keep the last ~0.5 s, so a turn never starts with stale audio.
                    preRoll = Array((preRoll + chunk).suffix(8_000))
                    if candidateSince == nil {
                        if mayaTalking { echoLevel = echoLevel == 0 ? rms : echoLevel * 0.9 + rms * 0.1 }
                        guard speech else { continue }
                        turnAudio = preRoll
                        heard.set("")
                        await transcriber.feed(turnAudio)
                        if !mayaTalking {
                            inTurn = true
                            startedDuringMaya = false
                            silentChunks = 0
                            await MainActor.run { self.learnerStarted() }
                        } else {
                            startedDuringMaya = true
                            candidateSince = Date()
                            quietChunks = 0
                            loudChunks = 0
                            await MainActor.run { self.audio?.duck(true) }
                        }
                        continue
                    }
                    // Checking a possible interruption.
                    turnAudio += chunk
                    await transcriber.feed(chunk)
                    // Echo cancellation dips the learner's voice while both talk: only count clearly
                    // quiet chunks, and give it a little longer before giving up.
                    quietChunks = result.probability < 0.35 ? quietChunks + 1 : 0
                    let clearGate = max(echoLevel * 2, 0.005)  // ~6 dB above her echo
                    loudChunks = result.probability >= 0.7 && rms > clearGate ? loudChunks + 1 : 0
                    let words = heard.get().lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
                    let mayaWords = await MainActor.run { self.mayaHeardWords(last: 3) }
                    let ownEcho = Self.isEcho(words, mayaWords: mayaWords)
                    let realWord = words.contains { !Self.stopwords.contains($0) }
                    if (words.count >= 2 || realWord || loudChunks >= 2) && !ownEcho {
                        print("barge-in: stop (heard \"\(words.joined(separator: " "))\", loud chunks \(loudChunks))")
                        candidateSince = nil
                        inTurn = true
                        silentChunks = quietChunks
                        await MainActor.run { self.learnerStarted() }
                    } else if !mayaTalking && words.count == 1 && !ownEcho {
                        // A one-word answer ("Yes") after Maya finished is a real turn.
                        candidateSince = nil
                        inTurn = true
                        silentChunks = quietChunks
                        await MainActor.run { self.learnerStarted() }
                    } else if quietChunks >= 4 || Date().timeIntervalSince(candidateSince!) > 3 {
                        print("barge-in: ignored (heard \"\(words.joined(separator: " "))\", echo \(ownEcho))")
                        candidateSince = nil  // her own echo, a cough, or noise: carry on
                        await transcriber.cancel()
                        await transcriber.prewarm()
                        await MainActor.run { self.audio?.duck(false) }
                    }
                    continue
                }

                turnAudio += chunk
                await transcriber.feed(chunk)
                silentChunks = result.probability < 0.35 ? silentChunks + 1 : 0
                guard silentChunks > 0 else { continue }
                if silentChunks == 1 { await MainActor.run { self.avatar.nod() } }  // a natural pause
                let finished = silentChunks == 1 ? ((try? smartTurn.probability(turnAudio)) ?? 1) >= 0.5 : false
                if finished || Double(silentChunks) * 0.256 >= 3.5 {
                    inTurn = false
                    preRoll = []
                    let turnEnd = Date()
                    var text = await transcriber.finish()
                    let asrSecs = Date().timeIntervalSince(turnEnd)
                    let mayaWords = await MainActor.run { self.mayaHeardWords(last: 8) }
                    let said = text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
                    // Her own voice picked up by the mic: only possible if it began while she was
                    // talking. After that, repeating her words ("Oh no, what happened?") is the learner.
                    if startedDuringMaya, said.count >= 2,
                       Double(said.filter(mayaWords.contains).count) / Double(said.count) >= 0.8 {
                        text = ""  // her own voice picked up by the mic, not the learner
                    }
                    await MainActor.run { self.partial = "" }
                    if !text.isEmpty {
                        await MainActor.run { self.respond(to: text, show: true, turnEnd: turnEnd, asrSecs: asrSecs) }
                    }
                    await transcriber.prewarm()
                }
            }
        }
        await transcriber.cancel()
    }

    private func avatarState() {
        switch phase {
        case .listening: avatar.state("listening")
        case .thinking: avatar.state("thinking")
        case .speaking: avatar.state("speaking")
        default: avatar.state("idle")
        }
    }

    /// Maya's voice is playing, or stopped less than a second ago (it can still echo in the room).
    /// Not while she's only thinking: then there's no echo, and talking just carries on the turn.
    private var mayaTalking: Bool {
        (audio?.isSpeaking ?? false) || Date().timeIntervalSince(mayaStoppedAt) < 1.0
    }
    private var mayaStoppedAt = Date.distantPast
    private var showPartial = false  // only show live words once it's really the learner's turn
    /// Words Maya has actually said in the last few seconds, to recognise her own voice leaking into
    /// the mic. Not her whole queued reply: that made ordinary interruptions look like echo.
    private func mayaHeardWords(last seconds: Double) -> Set<String> {
        let now = Date()
        return Set(schedule.filter { $0.at <= now && $0.at > now.addingTimeInterval(-seconds) }
            .map { $0.word.lowercased().filter { $0.isLetter || $0 == "'" } })
    }

    /// Small words shared by almost any two sentences; they say nothing about who is talking.
    nonisolated static let stopwords: Set<String> = [
        "i", "i'm", "you", "it", "it's", "a", "an", "the", "is", "are", "was", "to", "of", "and", "or",
        "in", "on", "at", "that", "this", "what", "so", "yes", "no", "do", "me", "my", "your", "we", "oh",
    ]

    /// Mostly the words she just said: her own voice in the mic, not the learner.
    nonisolated static func isEcho(_ words: [String], mayaWords: Set<String>) -> Bool {
        let content = words.filter { !stopwords.contains($0) }
        let check = content.isEmpty ? words : content
        guard !check.isEmpty else { return false }
        return Double(check.filter(mayaWords.contains).count) / Double(check.count) >= 0.6
    }

    /// The learner started talking: if Maya is talking, she stops (barge-in).
    private func learnerStarted() {
        guard let audio else { return }
        showPartial = true
        if audio.isSpeaking || replyTask != nil {
            replyTask?.cancel()
            replyTask = nil
            revealTask?.cancel()  // the transcript stops at the word she reached
            revealTask = nil
            avatar.interrupt()
            audio.stopPlayback()
            // Cut off before her first word was heard: drop her empty line.
            if let last = lines.last, !last.fromLearner, last.text.isEmpty { lines.removeLast() }
        }
        phase = .listening
    }

    // MARK: - Replying

    /// Maya opens the call with a fixed greeting using her name (it's also her first reply in
    /// the brain's history), so it's instant and always right.
    private func speakGreeting(_ text: String) {
        guard let voice, let audio else { return }
        replyTask = Task { [weak self] in
            guard let (samples, visemes) = try? await voice.synthesize(text), !Task.isCancelled, let self else {
                if !Task.isCancelled { self?.replyTask = nil }  // else she'd seem to be talking forever
                return
            }
            let start = audio.play(samples)
            self.scheduleWords(text, start: start, seconds: Double(samples.count) / Voice.sampleRate, visemes: visemes)
            self.phase = .speaking
            while !Task.isCancelled, audio.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled {
                self.replyTask = nil
                self.revealTask = nil
                self.mayaStoppedAt = Date()
                self.phase = .listening
            }
        }
    }

    /// Spread a spoken piece's words over its audio (longer words take longer) and reveal them
    /// in the transcript as they are heard.
    private func scheduleWords(_ piece: String, start: Date, seconds: Double, visemes: [Voice.Viseme] = []) {
        let heard = start.addingTimeInterval(audio?.outputLatency ?? 0)  // when the sound reaches the ear
        let words = piece.split(separator: " ").map(String.init)
        let weights = words.map { Double($0.count + 1) }
        let total = weights.reduce(0, +)
        var t = 0.0
        for (w, weight) in zip(words, weights) {
            schedule.append((w, heard.addingTimeInterval(t)))
            t += seconds * weight / total
        }
        avatar.say(visemes, heardAt: heard)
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
        // Kept talking while she was thinking (her reply was cancelled before a word): one bubble in
        // the chat, but the brain only gets the new words (it already has the earlier ones).
        if show, let last = lines.last, last.fromLearner {
            lines[lines.count - 1].text = last.text + " " + text
        } else if show {
            lines.append(Line(fromLearner: true, text: text))
        }
        phase = .thinking
        schedule = []
        let prompt = text
        print("learner: \(text)")
        showPartial = false
        replyTask = Task { [weak self] in
            let askedAt = Date()
            var first = true
            do {
                for try await piece in brain.reply(to: prompt) {
                    if Task.isCancelled { break }
                    guard piece.contains(where: \.isLetter) else { continue }  // nothing to say aloud
                    print("maya: \(piece)")
                    let thinkSecs = Date().timeIntervalSince(askedAt)
                    let voiceStart = Date()
                    // One piece the voice can't say shouldn't throw away the whole reply.
                    guard let (samples, visemes) = try? await voice.synthesize(piece) else {
                        print("voice failed on piece: \(piece)")
                        continue
                    }
                    let voiceSecs = Date().timeIntervalSince(voiceStart)
                    if Task.isCancelled { break }
                    let startsAt = audio.play(samples)
                    guard let self else { return }
                    if first, let turnEnd {
                        print(String(format: "reply after %.1fs (words %.1f, thinking %.1f, voice %.1f)",
                                     startsAt.timeIntervalSince(turnEnd), asrSecs, thinkSecs, voiceSecs))
                    }
                    first = false
                    self.scheduleWords(piece, start: startsAt, seconds: Double(samples.count) / Voice.sampleRate, visemes: visemes)
                    self.phase = .speaking
                }
            } catch {
                // The brain itself failed. Say so out loud (never a silent line in the chat), but only
                // if she hadn't started this reply.
                print("reply failed (\(self?.usingSmarter == true ? "smarter" : "standard")): \(error)")
                guard let self, !Task.isCancelled, first else { return }
                let sorry = "Sorry, could you say that again?"
                if let (samples, visemes) = try? await voice.synthesize(sorry), !Task.isCancelled {
                    self.scheduleWords(sorry, start: audio.play(samples),
                                       seconds: Double(samples.count) / Voice.sampleRate, visemes: visemes)
                    self.phase = .speaking
                }
            }
            // Wait for the audio to finish, then it's the learner's turn.
            while !Task.isCancelled, audio.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled, let self {
                self.replyTask = nil
                self.revealTask = nil
                self.mayaStoppedAt = Date()
                self.phase = .listening
            }
        }
    }
}

/// The newest partial transcript, readable from the listening loop (set on the recogniser's task).
final class LatestText: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""
    func set(_ t: String) { lock.withLock { text = t } }
    func get() -> String { lock.withLock { text } }
}
