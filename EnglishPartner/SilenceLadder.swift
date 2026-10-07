import Foundation

/// The silence ladder (research: spec_silence_ladder.md, character_watching_presence.md 5): after her
/// question, if the learner stays quiet, a nod, then "Take your time", then an offer to ask it another
/// way, then the hints (A1/A2) or a bulb pulse. Pure: CallEngine feeds it seconds of eligible quiet.
/// Checked by scripts/check_turn_gate.sh.
struct SilenceLadder {
    enum Mode: Equatable { case friendly, realistic, tough, quiet }
    enum Level: Equatable {
        case beginner, other
        init(cefr: String?) { self = ["A1", "A2"].contains(String(cefr?.uppercased().prefix(2) ?? "")) ? .beginner : .other }
    }
    enum Rung: Int, Comparable, CaseIterable {
        case nod = 1, reassure, offer, help
        static func < (a: Rung, b: Rung) -> Bool { a.rawValue < b.rawValue }
    }
    enum Action: Equatable { case none, nod, reassure, offer, openHints, pulseHint }

    struct Timing: Equatable { var nod, reassure, offer, help: Double?; var helpOpens: Bool }

    /// Seconds of eligible quiet between two rungs, at least.
    static let minGap = 4.0
    static let reassureCap = 3, offerCap = 2, declinedHelpCap = 2

    static func timing(level: Level, mode: Mode) -> Timing {
        switch (mode, level) {
        case (.friendly, .beginner): Timing(nod: 4, reassure: 8, offer: 15, help: 20, helpOpens: true)
        case (.friendly, .other): Timing(nod: 5, reassure: 10, offer: 18, help: 25, helpOpens: false)
        case (.realistic, _): Timing(nod: nil, reassure: 10, offer: 20, help: 28, helpOpens: false)
        case (.tough, _): Timing(nod: 12, reassure: 22, offer: 30, help: nil, helpOpens: false)
        case (.quiet, _): Timing(nod: nil, reassure: nil, offer: nil, help: 8, helpOpens: false)
        }
    }

    // Per question
    private(set) var fired: Set<Rung> = []
    private var lastAt: Double?
    // Per call
    private(set) var reassured = 0, offered = 0, declinedHelp = 0
    private var reassuredLast = false  // the previous question's ladder spoke a reassurance
    private var reassuredThis = false

    /// Her new question: rung 0. `afterRephrase`: she just asked it again, so no second reassure or offer.
    mutating func newQuestion(afterRephrase: Bool = false) {
        reassuredLast = reassuredThis
        reassuredThis = false
        fired = afterRephrase ? [.reassure, .offer] : []
        lastAt = nil
    }
    /// Nothing more for this question (the learner opened the hints themselves).
    mutating func finish() { fired = Set(Rung.allCases) }
    /// "No" to the offer: only the last rung is left.
    mutating func declined() { fired.formUnion([.nod, .reassure, .offer]) }
    /// The learner closed an automatically opened panel without speaking.
    mutating func helpDeclined() { declinedHelp += 1 }

    /// The rung due at `elapsed` seconds of eligible quiet, at most one per call; marks it fired.
    /// A reassure or offer skipped by its cap counts as fired but doesn't move the gap clock.
    mutating func step(elapsed: Double, level: Level, mode: Mode) -> Action {
        let t = Self.timing(level: level, mode: mode)
        if let lastAt, elapsed - lastAt < Self.minGap { return .none }
        for rung in Rung.allCases where !fired.contains(rung) {
            guard let at = time(rung, t), elapsed >= at else { continue }
            fired.insert(rung)  // due: fired (or skipped) now, earliest first
            switch rung {
            case .nod:
                lastAt = elapsed
                return .nod
            case .reassure:
                guard reassured < Self.reassureCap, !reassuredLast else { continue }  // skipped silently
                reassured += 1
                reassuredThis = true
                lastAt = elapsed
                return .reassure
            case .offer:
                guard offered < Self.offerCap else { continue }
                offered += 1
                lastAt = elapsed
                return .offer
            case .help:
                lastAt = elapsed
                return t.helpOpens && declinedHelp < Self.declinedHelpCap ? .openHints : .pulseHint
            }
        }
        return .none
    }

    private func time(_ r: Rung, _ t: Timing) -> Double? {
        switch r {
        case .nod: t.nod
        case .reassure: t.reassure
        case .offer: t.offer
        case .help: t.help
        }
    }

    // MARK: Lines (short, A1 words, no praise; a shuffled bag per kind, never the same twice in a row)

    static func reassure(_ m: Mode) -> [String] {
        switch m {
        case .friendly, .quiet: ["Take your time.", "No rush, take a moment.", "It's okay, think about it."]
        case .realistic: ["Take your time.", "Take a moment."]
        case .tough: ["Take your time."]
        }
    }

    static func offer(_ m: Mode) -> [String] {
        switch m {
        case .friendly, .quiet: ["Want me to ask it another way?", "Shall I say it another way?", "Should I ask it more simply?"]
        case .realistic: ["Shall I repeat the question?", "Would you like me to repeat the question?"]
        case .tough: ["Shall I repeat it?"]
        }
    }

    /// After a "no" to the offer.
    static func okay(_ m: Mode) -> [String] {
        switch m {
        case .friendly, .quiet: ["Okay, no rush.", "Sure, whenever you're ready."]
        case .realistic, .tough: ["Of course."]
        }
    }

    private var bag: [String: [String]] = [:], last: [String: String] = [:]

    /// The next line of `kind` from a shuffled bag of `options`; a refill never starts with the line
    /// just said.
    mutating func line(_ kind: String, from options: [String], shuffle: ([String]) -> [String] = { $0.shuffled() }) -> String {
        if (bag[kind] ?? []).isEmpty {
            var fresh = shuffle(options)
            if fresh.count > 1, let prev = last[kind], fresh.first == prev { fresh.append(fresh.removeFirst()) }
            bag[kind] = fresh
        }
        let next = bag[kind]?.removeFirst() ?? options.first ?? ""
        last[kind] = next
        return next
    }

    // MARK: Answers to the offer (only the first learner turn after an offer line)

    private static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
    }

    private static func starts(_ w: [String], with phrases: [String]) -> Bool {
        phrases.contains { p in
            let pw = words(p)
            return w.count >= pw.count && Array(w.prefix(pw.count)) == pw
        }
    }

    private static func contains(_ w: [String], _ phrases: [String]) -> Bool {
        let text = " " + w.joined(separator: " ") + " "
        return phrases.contains { text.contains(" \($0) ") }
    }

    private static let yesWords = ["yes", "yeah", "yep", "ok", "okay", "sure", "please", "haan", "haanji", "ji", "hmm yes"]
    private static let rephrase = ["another way", "again", "repeat", "simpler", "simply", "say it slowly", "dobara", "phir se"]
    private static let noWords = ["no", "nope", "nahi", "it's okay", "wait", "one minute", "ek minute"]
    private static let otherTopic = ["something else", "another question", "different question", "change the topic", "kuch aur"]

    /// A yes to "Want me to ask it another way?": at most 3 words starting with a yes word, or a short
    /// line asking for it again. "Yes, I work in Pune" is an answer to her question, not a yes.
    static func isYes(_ text: String) -> Bool {
        let w = words(text)
        guard !w.isEmpty else { return false }
        if w.count <= 3, starts(w, with: yesWords) { return true }
        return w.count <= 8 && contains(w, rephrase)
    }

    /// A no to the offer: at most 3 words.
    static func isNo(_ text: String) -> Bool {
        let w = words(text)
        return !w.isEmpty && w.count <= 3 && starts(w, with: noWords)
    }

    /// Free talk: "something else" switches the topic.
    static func wantsOther(_ text: String) -> Bool {
        let w = words(text)
        return !w.isEmpty && w.count <= 6 && contains(w, otherTopic)
    }

    /// The note with the learner's "yes" (no quoted phrases: Apple's model copies them).
    static func rephraseNote(lesson: Bool) -> String {
        "For reference, the learner said yes to hearing your last question another way. Ask the same question " +
        "again in fewer, simpler words, in one short sentence" + (lesson ? ", and stay in the scene." : ".")
    }

    /// The note with the learner's "I didn't understand" (`SpeakingSpeed.notUnderstood`): her last line
    /// again, simpler (no quoted phrases, as above).
    static func simplerNote(lesson: Bool) -> String {
        "For reference, the learner didn't understand your last line. Say the same thing again in fewer, " +
        "simpler words, in one short sentence" + (lesson ? ", and stay in the scene." : ".")
    }

    /// The last sentence with a "?" in her line, for the repeat (realistic/tough).
    static func lastQuestion(in line: String) -> String? {
        var sentences: [String] = []
        var current = ""
        for ch in line {
            current.append(ch)
            if ".!?".contains(ch) {
                sentences.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            }
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty { sentences.append(current.trimmingCharacters(in: .whitespaces)) }
        return sentences.last { $0.hasSuffix("?") }
    }

    static func isQuestion(_ line: String) -> Bool { line.contains("?") }
}
