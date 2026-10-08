import Foundation

/// Decides, 256 ms chunk by chunk, whether the mic is hearing the learner: when a turn starts, when
/// an interruption while she talks is real, and whether a finished turn was the learner or a TV or
/// other people in the room. Pure (no audio, no models), so scripts/check_turn_gate.sh can feed it
/// made-up chunk sequences. CallEngine.listen() runs the audio side and does what it says.
///
/// Who is talking is told apart by loudness, like the Mac app's speaker.py LoudnessGate: the learner
/// is 20-40 cm from the mic, a TV 2-4 m away, which is 10-20 dB quieter after the room's echo.
/// (research: tv_background_voices.md)
struct TurnGate {
    // MARK: Thresholds

    /// Silero voice probability above which a chunk is speech (same as before).
    static let speechProb: Float = 0.5
    /// Below this a chunk is quiet (a pause), as before.
    static let quietProb: Float = 0.35
    /// While she listens, a turn starts only after this many speech chunks in a row (~0.5 s): a
    /// single chunk of TV, a cough or a door no longer starts a turn.
    static let listenRun = 2
    /// While she is thinking, it takes this many (~0.77 s) before her reply is cancelled.
    static let thinkingRun = 3
    /// While she talks, speech chunks in a row before she lowers her voice to check.
    static let candidateRun = 2
    /// A chunk counts as the learner's if it is at most this far below the learner's level (the Mac
    /// app's margin: a voice 15 dB quieter passed on 3 % of its chunks, the learner on 72-83 %).
    static let marginDb: Float = 12
    /// Very confident speech (Silero at least `sureProb` on `sureChunks` chunks in a row, she silent, not
    /// over her voice) counts down to this far below the learner's level: prob 1.00 answers at -37/-38 dB
    /// against a -38 floor were lost (`listen: unheard`) when a chunk between dipped under it. A TV
    /// 16-18 dB under the learner still starts nothing.
    static let sureMarginDb: Float = 15
    static let sureProb: Float = 0.9
    static let sureChunks = 2
    /// A finished turn is kept only if at least this share of its speech chunks is at the learner's
    /// level (Mac: learner turns 77-100 %, background voices that got through 66-71 %).
    static let loudShare = 0.75
    /// A turn still under 2 recognised words after this long, with at least `mumbleChunks` of
    /// speech, is far-away talk the recogniser can't make out: dropped. A short "Yes." then a pause
    /// has few speech chunks, so it isn't dropped.
    static let noWordsAfter = 3.0
    static let mumbleChunks = 6
    /// A possible interruption is given up after this long, or this many quiet chunks.
    static let candidateSecs = 3.0
    static let candidateQuiet = 4
    static let chunkSecs = 0.256
    /// Audio kept from before a turn starts and fed to the recogniser with it (~2 s): the 2-3 chunks
    /// it takes to start, a weak chunk among them, and a slow first syllable before (was 5, 1.28 s).
    static let preRollChunks = 8
    /// The recogniser starts on the learner's first voiced chunk (`early`), fed the pre-roll, so words
    /// exist by the time the turn starts; it is dropped if no turn has started this long after.
    static let earlySecs = 1.5
    /// Sound at the learner's level (prob >= quietProb, she isn't talking) adding up to this many chunks
    /// within `unheardSecs` that never became a turn is reported (`unheard`, the `listen: unheard` log):
    /// the one way speech used to be lost without a log line (missed_first_words_2.md).
    static let unheardChunks = 2
    static let unheardSecs = 2.0

    /// One chunk's level in dB (full scale), the loudness the gate compares.
    static func db(rms: Float) -> Float { 20 * log10(rms + 1e-9) }

    // MARK: Input and output

    struct Chunk {
        var prob: Float
        var rms: Float
        var db: Float { TurnGate.db(rms: rms) }
        /// Her voice is playing, or stopped under a second ago (it can still echo).
        var mayaTalking = false
        /// Her reply is being prepared (not audible yet): starting a turn cancels it.
        var thinking = false
        /// The recogniser's words so far in this candidate or turn.
        var words: [String] = []
        /// The same, as written (with commas), to tell a finished sentence from a pause mid-thought.
        var text = ""
        /// Words she said in the last few seconds (to spot her own echo).
        var mayaWords: Set<String> = []
        /// Hold-to-talk: nil when that mode is off, else whether the mic button is held.
        var held: Bool?
        /// Seconds, any clock.
        var now: Double
    }

    enum Action: Equatable {
        case none
        /// The learner's turn begins: feed the pre-roll, she stops thinking or talking.
        case startTurn
        /// Maybe an interruption while she talks: feed the pre-roll and lower her voice to check.
        case startCandidate
        /// Keep feeding the recogniser.
        case feed
        /// The interruption is real: she stops, and it's the learner's turn.
        case bargeIn
        /// Not an interruption (her echo, a cough, a TV word): her voice back up, forget it.
        case dropCandidate
        /// The turn wasn't the learner (quieter than their level, or unintelligible): forget it.
        case dropTurn(DropReason)
        /// The learner finished: transcribe and answer.
        case endTurn
    }

    enum DropReason: Equatable { case quiet, noWords, fillers }

    // MARK: State

    enum Mode: Equatable { case idle, candidate, turn }
    private(set) var mode = Mode.idle
    /// The learner's speaking level in dB; nil = not known yet (no loudness check).
    var level: Float?
    private var run = 0  // learner speech chunks in a row, while idle
    private var sureRun = 0  // very confident chunks in a row within `sureMarginDb` of the learner, she silent
    private var weak = false  // the last idle chunk was a weak one inside that run (see step)
    private var runWeak = 0  // weak chunks inside the run (speaking time)
    /// The recogniser is being fed ahead of a turn: set on a chunk of the learner's speech while she
    /// isn't talking (never her echo, never a quieter voice); cleared when the turn starts, when she
    /// talks, or `earlySecs` after it began with the learner silent. CallEngine starts, feeds and
    /// cancels the recogniser on its changes. (missed_first_words_2.md)
    private(set) var early = false
    private var earlySince = 0.0
    private(set) var silentChunks = 0
    private var quietChunks = 0
    private var loudChunks = 0
    private var afterChunks = 0  // candidate speech at the learner's level after her echo window
    private var echoLevel: Float = 0  // mic loudness while only she talks (her echo), smoothed
    private var since = 0.0
    private(set) var startedDuringMaya = false
    /// Why the last candidate became a turn or was dropped (for the log).
    private(set) var why = ""
    /// Speech chunks in this turn, and those at the learner's level.
    private(set) var speechChunks = 0
    private(set) var learnerChunks = 0
    /// Chunks of this turn with the learner's voice in them: their speech chunks plus soft ones
    /// (prob 0.35-0.5 at their level), which aren't pauses either. Speaking time comes from this.
    private(set) var voicedChunks = 0
    /// Background speech chunks since the learner's last one: the TV carrying on after the learner
    /// stopped. Left out of the share, else a turn ended by the longest wait would look like the TV's.
    private var tailBackground = 0
    private var learnerDbs: [Float] = []
    /// Voiced chunks while idle that haven't become a turn yet (for `unheard`).
    private var voiced: [(prob: Float, db: Float, at: Double)] = []
    /// Set by `step` when voiced chunks at the learner's level ended without a turn: their
    /// probabilities and levels, for the log. Empty on every other chunk.
    private(set) var unheard: [(prob: Float, db: Float)] = []

    /// How long a pause may be before the turn ends (TurnPacing.swift).
    var pacing: TurnPacing
    /// Smart Turn's answer for the current pause (asked once, at its first quiet chunk).
    private var smartTurnDone = true
    /// The current pause looks like the learner is thinking (she waits longer than for a finished
    /// sentence): CallEngine shows she's waiting.
    private(set) var patient = false

    init(level: Float? = nil, pacing: TurnPacing = TurnPacing(patience: .standard)) {
        self.level = level
        self.pacing = pacing
    }

    /// Seconds of the learner's own speech in this turn (lesson speaking time and the day count): only
    /// chunks at their level, so a TV in the background doesn't count.
    var learnerSeconds: Double { Double(learnerChunks) * Self.chunkSecs }
    /// Seconds the learner spoke in this turn, for speaking time (calls, lessons, the day count and the
    /// recap's 20 s gate): like `learnerSeconds`, plus their soft chunks. Counting only chunks over 0.5
    /// left out every soft syllable (a lesson of ~260 words counted 78 s).
    var speakingSeconds: Double { Double(voicedChunks) * Self.chunkSecs }
    /// Share of this turn's speech that was at the learner's level.
    var share: Double {
        let counted = speechChunks - tailBackground
        return counted <= 0 ? 0 : Double(learnerChunks) / Double(counted)
    }
    /// This turn's typical level (median of the learner-level speech chunks), for the adaptive estimate.
    var turnDb: Float? {
        guard !learnerDbs.isEmpty else { return nil }
        let s = learnerDbs.sorted()
        return s[s.count / 2]
    }

    /// Idle, but counting the learner's speech towards a turn (at least one chunk of it so far).
    var counting: Bool { mode == .idle && run > 0 }

    /// The learner's speech is being taken (the mic button's bars): a turn, an answer after her line
    /// whose words show (`candidateShown`), or the learner's voice counting towards a turn while she
    /// isn't talking. Her echo and a quieter voice never light it. (missed_first_words_2.md)
    func hearing(mayaTalking: Bool, candidateShown: Bool) -> Bool {
        switch mode {
        case .turn: true
        case .candidate: candidateShown
        case .idle: counting && !mayaTalking
        }
    }

    func atLevel(_ db: Float) -> Bool { level.map { db >= $0 - Self.marginDb } ?? true }

    /// One 256 ms chunk. `turnFinished` asks Smart Turn (only called at the first quiet chunk).
    mutating func step(_ c: Chunk, turnFinished: () -> Bool = { true }) -> Action {
        let speech = c.prob > Self.speechProb
        // Not in a candidate: her echo is judged by the word tests there, at the normal floor.
        let sure = mode != .candidate && !c.mayaTalking && c.held == nil && c.prob >= Self.sureProb
            && level.map { c.db >= $0 - Self.sureMarginDb } ?? false
        sureRun = sure ? sureRun + 1 : 0
        let learner = speech && (atLevel(c.db) || sureRun >= Self.sureChunks)
        // Another voice, quieter than the learner: treated like a pause, so a TV talking on doesn't
        // hold the learner's turn open.
        let background = speech && !learner
        unheard = []

        if let held = c.held { return holdStep(held: held, speech: speech, c: c) }

        switch mode {
        case .idle:
            if c.mayaTalking { echoLevel = echoLevel == 0 ? c.rms : echoLevel * 0.9 + c.rms * 0.1 }
            if learner {
                // The second confident chunk under the floor counts the first one too.
                run = max(run + 1, sureRun >= Self.sureChunks ? sureRun : 0)
                weak = false
                learnerDbs.append(c.db)
            } else if run > 0 && !weak && !c.mayaTalking && c.prob >= Self.quietProb && atLevel(c.db) {
                // One weak chunk (0.35-0.5) at the learner's level inside their speech is a soft syllable,
                // not a pause: it keeps the run (it doesn't add to it). Two in a row, a quiet chunk, a
                // quieter voice or anything while she talks (her echo) still resets it.
                weak = true
                runWeak += 1
            } else {
                run = 0
                weak = false
                runWeak = 0
                learnerDbs = []
            }
            if c.mayaTalking {
                early = false
            } else if learner && !early {
                early = true
                earlySince = c.now
            } else if early && run == 0 && c.now - earlySince >= Self.earlySecs - 0.01 {
                early = false
            }
            if !c.mayaTalking && c.prob >= Self.quietProb && atLevel(c.db) { voiced.append((c.prob, c.db, c.now)) }
            if let first = voiced.first, c.now - first.at >= Self.unheardSecs - 0.01 {
                if voiced.count >= Self.unheardChunks { unheard = voiced.map { ($0.prob, $0.db) } }
                voiced = []
            }
            let need = c.mayaTalking ? Self.candidateRun : c.thinking ? Self.thinkingRun : Self.listenRun
            guard run >= need else { return .none }
            voiced = []
            weak = false
            early = false
            speechChunks = run
            learnerChunks = run
            voicedChunks = run + runWeak
            runWeak = 0
            tailBackground = 0
            run = 0
            silentChunks = 0
            since = c.now
            startedDuringMaya = c.mayaTalking
            if c.mayaTalking {
                mode = .candidate
                quietChunks = 0
                loudChunks = 0
                afterChunks = 0
                return .startCandidate
            }
            mode = .turn
            return .startTurn

        case .candidate:
            count(speech: speech, learner: learner, db: c.db)
            if soft(c, speech: speech) { voicedChunks += 1 }
            // Echo cancellation dips the learner's voice while both talk: only count clearly quiet
            // chunks, and give it a little longer before giving up.
            quietChunks = c.prob < Self.quietProb || background ? quietChunks + 1 : 0
            let clearGate = max(echoLevel * 2, 0.005)  // ~6 dB above her echo
            // Clear speech louder than her echo only counts once the learner's level is known (else
            // a TV above her echo would stop her).
            loudChunks = level != nil && c.prob >= 0.7 && c.rms > clearGate && learner ? loudChunks + 1 : 0
            let ownEcho = Self.isEcho(c.words, mayaWords: c.mayaWords)
            // "Umm", "mm-hmm", "yeah", "okay", "I see" never stop her: only other words count, and
            // loud speech only until the recogniser shows it was nothing but those.
            let fresh = Self.withoutBackchannels(c.words).filter { !c.mayaWords.contains($0) }
            let onlyBackchannel = !c.words.isEmpty && Self.isBackchannel(c.words, soFar: true)
            // "Stop", "wait", "sorry?", "hold on": one is enough, if it's at the learner's level (a TV
            // saying it isn't) and not her own word.
            let stop = Self.hasStopPhrase(c.words, mayaWords: c.mayaWords)
            // She stops on 2 words that aren't hers plus speech at the learner's level; a single TV
            // word ("weather") no longer does.
            if !ownEcho && learnerChunks >= 1 && (stop || fresh.count >= 2 || (loudChunks >= 2 && !onlyBackchannel)) {
                mode = .turn
                silentChunks = quietChunks
                why = "interruption"
                return .bargeIn
            }
            // She has finished and the learner is still talking past her echo window: an answer said
            // as she stopped ("I like cricket" to "Do you like cricket?"), not an interruption. The word
            // tests above are for while she is audible; her echo can't carry on after it.
            if !c.mayaTalking && learner { afterChunks += 1 }
            if afterChunks >= 1 && learnerChunks >= Self.listenRun {
                mode = .turn
                silentChunks = quietChunks
                why = "answer after her line"
                return .bargeIn
            }
            // A one-word answer ("Yes") after she finished is a real turn (only "umm" isn't).
            let answer = c.words.filter { !c.mayaWords.contains($0) && !TurnPacing.fillers.contains($0) }
            if !c.mayaTalking && c.words.count == 1 && answer.count == 1 && !ownEcho && learnerChunks >= 1 {
                mode = .turn
                silentChunks = quietChunks
                why = "one-word answer"
                return .bargeIn
            }
            if quietChunks >= Self.candidateQuiet || c.now - since > Self.candidateSecs {
                why = (quietChunks >= Self.candidateQuiet ? "quiet" : "timeout") + ", fresh=\(fresh.count)"
                    + (ownEcho ? ", ownEcho" : "") + (c.mayaTalking ? ", mayaTalking" : "")
                reset()
                return .dropCandidate
            }
            return .feed

        case .turn:
            count(speech: speech, learner: learner, db: c.db)
            if soft(c, speech: speech) { voicedChunks += 1 }
            silentChunks = c.prob < Self.quietProb || background ? silentChunks + 1 : 0
            if c.now - since >= Self.noWordsAfter, c.words.count < 2, speechChunks >= Self.mumbleChunks {
                reset()
                return .dropTurn(.noWords)
            }
            guard silentChunks > 0 else {
                patient = false
                return .feed
            }
            if silentChunks == 1 { smartTurnDone = turnFinished() }
            // The words are read at every chunk: the recogniser catches up during the pause.
            let tail = TurnPacing.tail(c.text.isEmpty ? c.words.joined(separator: " ") : c.text)
            let wait = pacing.wait(smartTurnDone: smartTurnDone, tail: tail)
            patient = wait > pacing.wait(smartTurnDone: true, tail: .complete)
            guard Double(silentChunks) * Self.chunkSecs >= wait - 0.01 else { return .feed }
            let keep = level == nil || share >= Self.loudShare
            mode = .idle
            run = 0
            patient = false
            if !keep { return .dropTurn(.quiet) }
            return tail == .fillersOnly ? .dropTurn(.fillers) : .endTurn
        }
    }

    /// Hold-to-talk: while the button is held everything is the learner's (no loudness check); on
    /// release the turn ends. Nothing is heard while it isn't held.
    private mutating func holdStep(held: Bool, speech: Bool, c: Chunk) -> Action {
        if mode == .turn {
            count(speech: speech, learner: speech, db: c.db)
            guard !held else { return .feed }
            mode = .idle
            return TurnPacing.isFillerOnly(c.text.isEmpty ? c.words.joined(separator: " ") : c.text)
                ? .dropTurn(.fillers) : .endTurn
        }
        guard held else { return .none }
        reset()
        mode = .turn
        since = c.now
        startedDuringMaya = false
        count(speech: speech, learner: speech, db: c.db)
        return .startTurn
    }

    /// A soft chunk of the learner's voice: not speech (0.5) but not a pause, at their level.
    private func soft(_ c: Chunk, speech: Bool) -> Bool { !speech && c.prob >= Self.quietProb && atLevel(c.db) }

    private mutating func count(speech: Bool, learner: Bool, db: Float) {
        guard speech else { return }
        speechChunks += 1
        if learner {
            learnerChunks += 1
            voicedChunks += 1
            learnerDbs.append(db)
            tailBackground = 0
        } else {
            tailBackground += 1
        }
    }

    /// Back to waiting (the chunk counts of the last turn are cleared).
    mutating func reset() {
        mode = .idle
        run = 0
        sureRun = 0
        weak = false
        runWeak = 0
        early = false
        silentChunks = 0
        quietChunks = 0
        loudChunks = 0
        speechChunks = 0
        learnerChunks = 0
        voicedChunks = 0
        tailBackground = 0
        learnerDbs = []
        voiced = []
        patient = false
    }

    /// Call once a finished turn has been used (its counts were read).
    mutating func turnUsed() { reset() }

    // MARK: Backchannels and stop phrases

    /// Said while she talks, these only show the learner is listening ("mm-hmm", "yeah", "I see"):
    /// they never stop her, and a turn made only of them isn't answered. After she has finished, a
    /// lone "yes" or "okay" is an answer as usual. ("I see" is matched as a pair, below.)
    static let backchannelWords: Set<String> = TurnPacing.fillers.union([
        "umm", "um", "uh", "hmm", "mm", "mhm", "yeah", "yes", "okay", "ok", "right", "haan", "achha", "acha",
    ])

    /// The words without backchannels ("mm-hmm" is "mm", "hmm" to the recogniser; "I see" is a pair).
    static func withoutBackchannels(_ words: [String]) -> [String] {
        var out: [String] = []
        var i = 0
        while i < words.count {
            if words[i] == "i", i + 1 < words.count, words[i + 1] == "see" { i += 2; continue }
            if !backchannelWords.contains(words[i]) { out.append(words[i]) }
            i += 1
        }
        return out
    }

    /// Only backchannels. `soFar`: the recogniser may still be writing, so a last "i" may become
    /// "I see".
    static func isBackchannel(_ words: [String], soFar: Bool = false) -> Bool {
        guard !words.isEmpty else { return false }
        let rest = withoutBackchannels(words)
        return rest.isEmpty || (soFar && rest == ["i"] && words.last == "i")
    }

    /// Asking her to stop: any one of these stops her.
    static let stopPhrases: [[String]] = [
        ["stop"], ["wait"], ["sorry"], ["pardon"], ["sorry", "what"], ["one", "second"], ["one", "sec"],
        ["can", "you", "repeat"], ["repeat", "please"], ["hold", "on"], ["excuse", "me"],
    ]

    /// The words contain a stop phrase that isn't only her own words echoed back.
    static func hasStopPhrase(_ words: [String], mayaWords: Set<String>) -> Bool {
        stopPhrases.contains { phrase in
            guard words.count >= phrase.count, !phrase.allSatisfy(mayaWords.contains) else { return false }
            return (0...(words.count - phrase.count)).contains { Array(words[$0..<($0 + phrase.count)]) == phrase }
        }
    }

    // MARK: Her own echo

    /// Small words shared by almost any two sentences; they say nothing about who is talking.
    static let stopwords: Set<String> = [
        "i", "i'm", "you", "it", "it's", "a", "an", "the", "is", "are", "was", "to", "of", "and", "or",
        "in", "on", "at", "that", "this", "what", "so", "yes", "no", "do", "me", "my", "your", "we", "oh",
    ]

    /// A finished turn that is her own voice picked up by the mic: only if it began while her audio was
    /// still playing (not in the echo window after it), with 80 % of its words hers. After she stopped,
    /// repeating her words ("I like cricket", "Oh no, what happened?") is the learner.
    static func herOwnWords(_ said: [String], mayaWords: Set<String>, startedWhilePlaying: Bool) -> Bool {
        guard startedWhilePlaying, said.count >= 2 else { return false }
        return Double(said.filter(mayaWords.contains).count) / Double(said.count) >= 0.8
    }

    /// Mostly the words she just said: her own voice in the mic, not the learner.
    static func isEcho(_ words: [String], mayaWords: Set<String>) -> Bool {
        let content = words.filter { !stopwords.contains($0) }
        let check = content.isEmpty ? words : content
        guard !check.isEmpty else { return false }
        return Double(check.filter(mayaWords.contains).count) / Double(check.count) >= 0.6
    }
}

/// The learner's speaking level: from the "Tune to your voice" step if done, else estimated from
/// turns that were clearly theirs. Kept in UserDefaults (Reset Saybol clears it).
struct VoiceLevel {
    static let enrolledKey = "voiceLevel"
    static let samplesKey = "voiceLevelSamples"
    static let offeredKey = "voiceTuneOffered"

    /// The tune step needs this much of the learner's speech (like the Mac's 8 s) and stops at the
    /// most after `tuneMax`.
    static let tuneTarget = 8.0
    static let tuneMax = 15.0
    /// Under this much speech the tune step failed (the Mac's 4 s).
    static let tuneMin = 4.0

    // Adaptive estimate, used until the learner tunes. Conservative so a TV can't teach it:
    /// only turns with at least this many words and seconds of speech count,
    static let adaptiveWords = 3
    static let adaptiveSecs = 1.0
    /// no estimate (so no loudness check) until this many turns were collected,
    static let adaptiveMinTurns = 3
    /// and the last this many turns are kept.
    static let adaptiveKeep = 9

    /// The level to compare against: the tuned one, else the adaptive estimate, else nil.
    static func current(_ defaults: UserDefaults = .standard) -> Float? {
        if let tuned = enrolled(defaults) { return tuned }
        return adaptive(samples(defaults))
    }

    static func enrolled(_ defaults: UserDefaults = .standard) -> Float? {
        (defaults.object(forKey: enrolledKey) as? Double).map(Float.init)
    }

    static func samples(_ defaults: UserDefaults = .standard) -> [Float] {
        (defaults.array(forKey: samplesKey) as? [Double] ?? []).map(Float.init)
    }

    /// The tune step's result: the median level of the learner's speech chunks.
    static func enroll(_ chunkDbs: [Float], _ defaults: UserDefaults = .standard) -> Float? {
        guard !chunkDbs.isEmpty else { return nil }
        let level = chunkDbs.sorted()[chunkDbs.count / 2]
        defaults.set(Double(level), forKey: enrolledKey)
        return level
    }

    /// The estimate from collected turn levels: their median, once there are enough.
    static func adaptive(_ samples: [Float]) -> Float? {
        guard samples.count >= adaptiveMinTurns else { return nil }
        let s = samples.sorted()
        return s[s.count / 2]
    }

    /// Adds a finished turn to the estimate if it was clearly the learner's. A turn more than the
    /// margin below the estimate (the loudest turn while there is none) is left out, and a turn more
    /// than the margin above every collected one drops them all: a TV (quieter) can never pull the
    /// level down to itself, even if it spoke before the learner did. Compared with the median, not the
    /// loudest turn: one turn close to the phone used to shut out normal ones and ratchet the level up.
    static func learn(turnDb: Float, words: Int, seconds: Double, startedDuringMaya: Bool,
                      _ samples: [Float]) -> [Float] {
        guard words >= adaptiveWords, seconds >= adaptiveSecs, !startedDuringMaya else { return samples }
        if let ref = adaptive(samples) ?? samples.max(), turnDb < ref - TurnGate.marginDb { return samples }
        let floor = turnDb - TurnGate.marginDb
        let kept = samples.allSatisfy { $0 < floor } ? [] : samples
        return Array((kept + [turnDb]).suffix(adaptiveKeep))
    }

    /// `learn`, saved. Does nothing once the learner has tuned.
    static func record(turnDb: Float, words: Int, seconds: Double, startedDuringMaya: Bool,
                       _ defaults: UserDefaults = .standard) {
        guard enrolled(defaults) == nil else { return }
        let next = learn(turnDb: turnDb, words: words, seconds: seconds, startedDuringMaya: startedDuringMaya,
                         samples(defaults))
        defaults.set(next.map(Double.init), forKey: samplesKey)
    }
}
