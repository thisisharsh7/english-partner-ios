import Foundation

/// Keeps free talk from going round in circles (every brain asks the same question again after a
/// short answer, research: repetition fix, 1 Oct). Pure, checked by `scripts/check_variety.sh`.
/// CallEngine keeps one per free-talk stretch: `heard` after each of her lines, `note` before each
/// reply. The note is a plain line from code, like the date or a lesson's steer.
struct ChatVariety {
    /// Her last 8 questions, the greeting's included.
    private(set) var asked: [String] = []
    /// A question she just asked again: the next note tells the brain.
    private(set) var repeated: String?
    /// The character's topics, in this call's order; each is suggested at most once.
    private var topics: [String]
    private var sinceTopic = 99
    private var current: String?  // the topic last suggested

    init(voice: String, greeting: String) {
        topics = Persona.topics(voice: voice).shuffled() + Persona.sharedTopics.shuffled()
        heard(greeting)
    }

    /// Her line (a reply, or a fixed line like the greeting): remembers its questions.
    mutating func heard(_ line: String) {
        for q in Self.questions(in: line) {
            if repeated == nil, asked.contains(where: { Self.sameQuestion(q, $0) }) { repeated = q }
            asked = Array((asked + [q]).suffix(8))
        }
    }

    /// The note for her reply to `learner`, or nil. After she repeated a question, or a bland or
    /// dead-end answer ("Biryani." is short but gives her something), a fresh topic from the pool,
    /// never one she already raised; a bland answer right after that gets one more question on the
    /// same topic, so every bland turn has somewhere to go (without a note she went back to an old
    /// question). The note names the new topic, never the old question: the small models copied the
    /// words of "you already asked about X" straight into the next question.
    mutating func note(for learner: String) -> String? {
        let short = !Self.isQuestion(learner) && (Self.bland(learner) || Self.deadEnd(learner))
        sinceTopic += 1
        let again = repeated != nil
        repeated = nil
        if Persona.flirting(learner) { return nil }  // the coach note answers that
        if short, !again, sinceTopic == 1, let topic = current {
            return "For reference, their answers are short. Ask one more simple question about \(topic), a different one."
        }
        guard again || short, let topic = nextTopic() else {
            return again ? "For reference, you have asked your last question before. Ask about something new." : nil
        }
        sinceTopic = 0
        current = topic
        return again ? "For reference, you have asked your last question before. Change the subject yourself with one simple question about \(topic)."
            : "For reference, their answers are short. Change the subject yourself with one simple question about \(topic)."
    }

    /// The next topic she hasn't raised yet.
    private mutating func nextTopic() -> String? {
        let raised = asked.reduce(into: Set<String>()) { $0.formUnion(Self.content($1)) }
        while !topics.isEmpty {
            let t = topics.removeFirst()
            if Self.content(t).isDisjoint(with: raised) { return t }
        }
        return nil
    }

    // MARK: Text helpers

    /// The questions in a line, each up to its question mark.
    static func questions(in line: String) -> [String] {
        line.matches(of: /[^.!?]*\?/).map { String($0.output).trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains(where: \.isLetter) }
    }

    /// The same or nearly the same question: equal words, or at least half of the content words shared.
    static func sameQuestion(_ a: String, _ b: String) -> Bool {
        if plain(a) == plain(b) { return true }
        let ca = content(a), cb = content(b)
        guard !ca.isEmpty, !cb.isEmpty else { return false }
        return Double(ca.intersection(cb).count) / Double(ca.union(cb).count) >= 0.5
    }

    /// A few words saying what a question was about ("favourite colour").
    static func gist(_ question: String) -> String {
        let kept = words(question).filter { $0.count > 2 && !stop.contains($0) }.prefix(3)
        return kept.isEmpty ? "that" : kept.joined(separator: " ")
    }

    /// The start of a reply (5+ words, or a 3+ word question) that is already in one of her `earlier`
    /// replies: the models, Apple's most of all, copy a whole reply from turn to turn once it's in the
    /// history (one asked "What's your favourite podcast?" 23 turns running).
    /// Lead-in words ("So, what's...", "Yes. Do you...") are skipped: she repeats a question behind them.
    static func echoes(_ piece: String, of earlier: [String]) -> Bool {
        var w = words(piece)
        while let first = w.first, leadIns.contains(first) { w.removeFirst() }
        let p = w.joined(separator: " ")
        let n = w.count
        guard n >= 5 || (n >= 3 && piece.hasSuffix("?")) else { return false }
        return earlier.contains { (" " + plain($0) + " ").contains(" " + p + " ") }
    }

    private static let leadIns: Set<String> = ["so", "okay", "ok", "oh", "wow", "yes", "yeah", "well", "and", "hmm", "sure", "alright", "great"]

    /// A reply that gives her nothing to follow ("I don't know", "nothing much").
    static func deadEnd(_ learner: String) -> Bool {
        (" " + plain(learner) + " ").contains(#/ (i )?(don't|dont|do not) know | nothing( much| special)? | not really | no idea | not sure | i don't remember | same as usual | nothing else /#)
    }

    /// An answer with nothing in it to follow up ("Yes.", "Good.", "It's okay.").
    static func bland(_ learner: String) -> Bool {
        let w = words(learner)
        return !w.isEmpty && w.count <= 4 && w.allSatisfy(blandWords.contains)
    }

    private static let blandWords: Set<String> = ["yes", "yeah", "yep", "ya", "haan", "no", "nope", "ok", "okay", "good",
        "fine", "great", "nice", "maybe", "sure", "hmm", "alright", "right", "cool", "i'm", "i", "am", "it's", "it", "is",
        "thanks", "thank", "you", "very", "so", "not", "bad", "too", "well", "all", "also", "really", "that", "that's"]

    static func isQuestion(_ learner: String) -> Bool {
        learner.contains("?") || plain(learner).contains(/^(what|how|why|when|where|who|which|do you|are you|can you|did you|have you|and you|what about you)\b/)
    }

    private static let stop: Set<String> = Set("""
    a an the and or but so to of in on at for with about from is are was were be been am do does did doing done have has \
    had having you your yours i me my we our it its this that these those there what what's whats how how's hows why when \
    where which who any some anything something tell more bit little just really very okay ok oh well can could would will \
    should may might also too then than up out get got go going let let's like kind if not no yes yeah sure maybe one thing \
    things today right now ever usually else
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))

    private static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { !($0.isLetter || $0 == "'") }).map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "'")) }
            .filter { !$0.isEmpty }
            .map { spelling[$0] ?? $0 }
    }

    /// British and American spellings count as one word.
    private static let spelling = ["favourite": "favorite", "colour": "color", "favourites": "favorites", "colours": "colors"]

    /// Lowercase words only, for comparing lines.
    static func plain(_ text: String) -> String { words(text).joined(separator: " ") }

    /// Content words, roughly stemmed (plans/planning -> plan).
    static func content(_ text: String) -> Set<String> {
        Set(words(text).filter { $0.count > 2 && !stop.contains($0) }.map { w in
            for suffix in ["ing", "ed", "es", "s"] where w.count > suffix.count + 2 && w.hasSuffix(suffix) {
                return String(w.dropLast(suffix.count))
            }
            return w
        })
    }

    // MARK: Long calls

    /// When a brain drops early turns (its context is nearly full): 2-3 plain lines about them, added
    /// to the next prompt like the date. `log` is the call so far as (learner, her reply) pairs.
    static func summary(of log: [(learner: String, reply: String)]) -> String? {
        guard !log.isEmpty else { return nil }
        var gists: [String] = []
        for q in log.flatMap({ questions(in: $0.reply) }) {
            let g = gist(q)
            if g != "that", !gists.contains(g) { gists.append(g) }
        }
        let told = log.map(\.learner).filter { $0.split(separator: " ").count >= 4 }.suffix(3)
            .map { $0.split(separator: " ").prefix(12).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ".!?, ")) }
        var lines: [String] = []
        if !told.isEmpty { lines.append("Earlier in this call the learner told you: " + told.joined(separator: "; ") + ".") }
        if !gists.isEmpty { lines.append("You already asked about: " + gists.suffix(8).joined(separator: ", ") + ". Ask about new things.") }
        return lines.isEmpty ? nil : "For reference: " + lines.joined(separator: " ")
    }
}

/// Holds the start of a reply until it can be checked against her recent replies (`ChatVariety.echoes`):
/// a 1-2 word opener ("Okay.") waits for the next piece, since "Okay. Do you like cricket?" is the
/// line that repeats. `pass` gives the pieces to say now, or nil when the reply echoes an earlier one
/// (the brain then asks again once, before a word is said). Off for the second try.
struct EchoGate {
    private let earlier: [String]
    private(set) var on: Bool
    private var held: [String] = []
    init(earlier: [String], on: Bool) {
        self.earlier = earlier
        self.on = on
    }

    /// Would `piece`, after what's held, echo an earlier reply?
    func echoes(_ piece: String) -> Bool {
        // The piece alone too: "That's great! What's your favourite cake?" repeats behind a new opener.
        on && (ChatVariety.echoes(line(piece), of: earlier) || ChatVariety.echoes(piece, of: earlier))
    }

    /// What's held plus `piece`: the line that echoed.
    func line(_ piece: String) -> String { (held + [piece]).joined(separator: " ") }

    mutating func pass(_ piece: String) -> [String]? {
        guard on else { return [piece] }
        if echoes(piece) { return nil }
        held.append(piece)
        if held.joined(separator: " ").split(separator: " ").count <= 2 { return [] }
        on = false
        defer { held = [] }
        return held
    }

    /// The end of the reply: whatever is still held (a reply that was only "Okay.").
    mutating func finish() -> [String] {
        on = false
        defer { held = [] }
        return held
    }
}

