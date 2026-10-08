import Foundation

/// How long she waits in a pause before deciding the learner has finished. Learners pause mid-
/// sentence to find a word, say "umm" or "haan" and restart; answering then is the most
/// discouraging thing she can do, so the wait depends on what the pause looks like:
/// - Smart Turn (asked once, at the pause's first quiet chunk) says the speech sounds finished, and
/// - the words so far end like a finished thought (not "umm", "and", "the", "I think", a comma).
/// Both agree it's done: a short wait (0.75-1.5 s). Either one says it isn't: a longer wait
/// (1.5-3.5 s). Both say it isn't: the longest (2.5-4 s). Pure, checked by scripts/check_turn_gate.sh.
/// (research: learner_pacing.md)
struct TurnPacing: Equatable {
    /// Settings > Listening > "Give Me More Time".
    enum Patience: String, CaseIterable, Identifiable {
        case normal, more, most
        var id: String { rawValue }
        var title: String {
            switch self {
            case .normal: "Normal"
            case .more: "More"
            case .most: "Most"
            }
        }
        static let key = "patience"
        /// Learners get a little extra by default; confident speakers can pick Normal.
        static let standard = Patience.more
        static func current(_ defaults: UserDefaults = .standard) -> Patience {
            Patience(rawValue: defaults.string(forKey: key) ?? "") ?? standard
        }
        var step: Int {
            switch self {
            case .normal: 0
            case .more: 1
            case .most: 2
            }
        }
    }

    /// 0 = quickest, 3 = most patient.
    let step: Int

    /// The setting, plus one step for beginners (A1/A2) and one for interview or exam lessons.
    init(patience: Patience, beginner: Bool = false, highStakes: Bool = false) {
        step = min(3, patience.step + (beginner ? 1 : 0) + (highStakes ? 1 : 0))
    }

    init(step: Int) { self.step = max(0, min(3, step)) }

    /// Seconds of silence before the turn ends, by step. Complete sentences stay near a natural gap
    /// (Pipecat and LiveKit end a turn 0.2-0.5 s after a finished sentence; learners get a bit more).
    static let quick: [Double] = [0.75, 1.0, 1.25, 1.5]
    /// Smart Turn thinks it isn't finished, but the words read as a complete sentence (it often
    /// says "not finished" for a flat, slow or accented ending).
    static let unsure: [Double] = [1.5, 1.75, 2.0, 2.5]
    /// The words end on a filler or an unfinished phrase, though Smart Turn says finished (it said
    /// 0.97 after "experience in" and 0.8 after "I think").
    static let hesitant: [Double] = [2.0, 2.5, 3.0, 3.5]
    /// Both say unfinished: a word search. Tutors found 1.5 s interrupts a struggling learner and
    /// 2 s feels patient; classroom wait time of 3 s+ helps learners answer.
    static let stuck: [Double] = [2.5, 3.0, 3.5, 4.0]

    enum Tail: Equatable {
        /// Nothing recognised yet.
        case none
        /// Only fillers ("umm", "haan", "uh"): never a turn to answer.
        case fillersOnly
        /// Ends on a filler ("... and umm").
        case filler
        /// Ends mid-phrase ("went to the", "because", "I think", a comma).
        case unfinished
        case complete
    }

    /// How long to wait, in seconds of silence.
    func wait(smartTurnDone: Bool, tail: Tail) -> Double {
        let open = tail != .complete
        switch (smartTurnDone, open) {
        case (true, false): return Self.quick[step]
        case (false, false): return Self.unsure[step]
        case (true, true): return Self.hesitant[step]
        case (false, true): return Self.stuck[step]
        }
    }

    /// The learner went on talking this soon after their turn ended, before any word of her reply was
    /// heard: the same answer, paused ("I'm a software engineer." / "I'm Hersh." / "A software engineer.",
    /// each resumed 0.6-0.85 s after a 2 s wait). Her reply is dropped, the words are answered together,
    /// and the rest of that turn waits one step longer (`resumed`).
    static let resumeSecs = 1.5
    static func resumes(after secs: Double, heard: String) -> Bool {
        secs <= resumeSecs && !heard.contains(where: \.isLetter)
    }
    /// One step more patient, for the rest of a turn the learner resumed.
    var resumed: TurnPacing { TurnPacing(step: step + 1) }

    // MARK: Reading the words so far

    /// Sounds learners make while thinking (English and Indian English), as the recogniser writes them.
    static let fillers: Set<String> = [
        "um", "umm", "ummm", "uh", "uhh", "uhm", "er", "erm", "err", "ah", "ahh", "eh", "hm", "hmm", "hmmm",
        "mm", "mmm", "mhm", "haan", "han", "haa", "achha", "acha", "accha", "achcha", "matlab", "yaani",
    ]
    /// Words that carry a thought on: a turn never ends on these ("so", "and", "like" are also
    /// fillers when said alone). Not words that end short answers ("I have.", "Yes, I can.", "Me also.").
    static let continuing: Set<String> = [
        "so", "and", "but", "or", "because", "like", "the", "a", "an", "to", "of", "in", "on", "at", "for",
        "with", "from", "about", "into", "my", "your", "his", "their", "our", "very", "if", "than", "i",
    ]
    /// "is/are/was" end a thought only after a pronoun ("Yes, it is."); "My name is" goes on.
    static let linking: Set<String> = ["is", "are", "was", "were", "am"]
    static let pronouns: Set<String> = ["it", "that", "this", "he", "she", "they", "we", "you", "i", "there", "who"]
    /// Two-word endings that mean more is coming ("I mean", "you know").
    static let continuingPairs: Set<String> = ["i mean", "i think", "you know", "kind of", "sort of", "how to", "i want"]
    /// Said alone, these are just thinking noises too.
    static let fillerOnlyWords = fillers.union(["so", "and", "but", "like"])

    static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
    }

    static func tail(_ text: String) -> Tail {
        let w = words(text)
        guard let last = w.last else { return .none }
        if w.allSatisfy(fillerOnlyWords.contains) { return .fillersOnly }
        if fillers.contains(last) { return .filler }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix(",") || trimmed.hasSuffix("…") || trimmed.hasSuffix("...") || trimmed.hasSuffix("-") {
            return .unfinished
        }
        // "I think so." / "I hope so." end a thought; "I like cricket so" doesn't.
        if last == "so", w.count >= 2, ["think", "hope", "guess", "believe", "said", "do"].contains(w[w.count - 2]) {
            return .complete
        }
        if continuing.contains(last) { return .unfinished }
        if linking.contains(last), !(w.count >= 2 && pronouns.contains(w[w.count - 2])) { return .unfinished }
        if w.count >= 2, continuingPairs.contains(w.suffix(2).joined(separator: " ")) { return .unfinished }
        return .complete
    }

    /// Only thinking noises ("Umm.", "Haan, achha."): not something to answer.
    static func isFillerOnly(_ text: String) -> Bool { tail(text) == .fillersOnly }
}
