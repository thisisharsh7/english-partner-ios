import Foundation

/// Keeps her spoken reply short for A1/A2 learners, in code, whatever the brain writes (prompts alone
/// drift: hn_synthesis_mapping.md A5). At most two sentences: the first, then her question if one
/// comes (the turn should end on it), else the next short sentence. A later sentence over `maxWords`
/// is dropped; a first sentence still running at twice that stops at a piece boundary. A cut, never a
/// rewrite: every word said is the brain's, in order. Pure, checked in scripts/check_lessons.swift.
struct ReplyCap: ReplyFilter {
    /// Words a short sentence may have.
    let maxWords: Int
    /// Something the brain wrote was left out (the caller rolls the brain's history back to what was said).
    private(set) var cut = false

    private var firstDone = false
    private var firstWords = 0
    private var stopped = false
    private var current = ""  // a later sentence, held until it ends
    private var held: String?  // a short statement, said at the end if no question comes

    /// nil above A2: no cap. The level is the lesson's, else the learner's (Progress; the "how
    /// comfortable are you speaking" answer sets it).
    init?(level: Level?) {
        switch level {
        case .a1?: maxWords = 12
        case .a2?: maxWords = 15
        default: return nil
        }
    }

    /// What to say now for this piece of the reply.
    mutating func pass(_ piece: String) -> [String] {
        var out: [String] = []
        for (segment, ends) in Self.segments(piece) {
            if stopped { if Self.words(segment) > 0 { cut = true }; continue }
            if !firstDone {
                if firstWords >= maxWords * 2 { cut = true; stopped = true; continue }  // a run-on first sentence
                out.append(segment)
                firstWords += Self.words(segment)
                if ends {
                    firstDone = true
                    if Self.isQuestion(segment) { stopped = true }
                }
                continue
            }
            current += (current.isEmpty ? "" : " ") + segment
            guard ends else { continue }
            let sentence = current
            current = ""
            if Self.words(sentence) > maxWords {
                cut = true
            } else if Self.isQuestion(sentence) {
                if held != nil { cut = true }
                held = nil
                out.append(sentence)
                stopped = true
            } else if held == nil && firstWords < maxWords {
                held = sentence
            } else {
                cut = true
            }
        }
        return out
    }

    /// At the end of the reply: the held statement, if no question came.
    mutating func finish() -> [String] {
        if !current.isEmpty, Self.words(current) > 0 { cut = true }  // an unfinished last sentence
        current = ""
        defer { held = nil }
        return stopped ? [] : held.map { [$0] } ?? []
    }

    /// `text` split after each sentence end (".", "!", "?" then a space or the end), trimmed; `ends`
    /// tells whether the segment finished a sentence.
    static func segments(_ text: String) -> [(String, Bool)] {
        var result: [(String, Bool)] = []
        var part = ""
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            part.append(c)
            if ".!?".contains(c), i + 1 == chars.count || chars[i + 1] == " " {
                let t = part.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { result.append((t, true)) }
                part = ""
            }
        }
        let t = part.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { result.append((t, false)) }
        return result
    }

    static func words(_ text: String) -> Int { text.split(separator: " ").filter { $0.contains(where: \.isLetter) }.count }
    static func isQuestion(_ sentence: String) -> Bool { sentence.hasSuffix("?") }
}

/// One step of her reply between the brain and the voice (CallEngine.capped): pieces in, what to say out.
protocol ReplyFilter {
    /// Something the brain wrote was left out (the caller rolls the brain's history back to what was said).
    var cut: Bool { get }
    mutating func pass(_ piece: String) -> [String]
    mutating func finish() -> [String]
}

/// Keeps her reply to at most three sentences and 40 words for B1/B2 learners and an unset level (which reads
/// as B1), whatever the brain writes: their prompts ask for one or two short sentences, and only Apple's token
/// limit stood behind it (small_model_code_does_the_work.md 2.3). The first sentence streams, stopping at a
/// piece boundary once it reaches 40 words; later ones are held until they end and kept while they fit. The
/// last place goes to her question when one comes, over a held statement. A cut, never a rewrite.
struct LongCap: ReplyFilter {
    static let maxSentences = 3
    static let maxWords = 40
    private(set) var cut = false

    private var firstDone = false
    private var stopped = false
    private var kept = 0  // sentences said
    private var words = 0  // words said
    private var current = ""  // a later sentence, held until it ends
    private var held: String?  // a statement for the last place, said at the end if no question takes it

    /// nil at A1/A2, where ReplyCap keeps replies shorter still.
    init?(level: Level?) {
        if level == .a1 || level == .a2 { return nil }
    }

    /// What to say now for this piece, within three sentences and 40 words.
    mutating func pass(_ piece: String) -> [String] {
        var out: [String] = []
        for (segment, ends) in ReplyCap.segments(piece) {
            if stopped { if ReplyCap.words(segment) > 0 { cut = true }; continue }
            if !firstDone {
                if words >= Self.maxWords { cut = true; stopped = true; continue }  // a run-on first sentence
                out.append(segment)
                words += ReplyCap.words(segment)
                if ends { firstDone = true; kept = 1 }
                continue
            }
            current += (current.isEmpty ? "" : " ") + segment
            guard ends else { continue }
            let sentence = current
            current = ""
            let n = ReplyCap.words(sentence)
            if kept >= Self.maxSentences || words + n > Self.maxWords {
                cut = true
            } else if ReplyCap.isQuestion(sentence) {
                if held != nil { cut = true; held = nil }
                out.append(sentence)
                kept += 1
                words += n
            } else if kept < Self.maxSentences - 1 {
                out.append(sentence)
                kept += 1
                words += n
            } else if held == nil {
                held = sentence
            } else {
                cut = true
            }
        }
        return out
    }

    mutating func finish() -> [String] {
        if !current.isEmpty, ReplyCap.words(current) > 0 { cut = true }  // an unfinished last sentence
        current = ""
        defer { held = nil }
        return held.map { [$0] } ?? []
    }
}

/// Her reply through each filter in turn; what one says at its finish still goes through the later ones.
struct ReplyChain {
    var filters: [any ReplyFilter]
    var cut: Bool { filters.contains { $0.cut } }

    /// Free talk's rule gates, before the length cap: no correcting the learner's English mid-call, no made-up
    /// hometown or family.
    static func freeTalk(learner: String) -> [any ReplyFilter] {
        [SentenceGate(fallback: Persona.afterCorrection) { Persona.corrects($0, learner: learner) },
         SentenceGate(fallback: Persona.noLife) { Persona.inventsLife($0) }]
    }

    /// ReplyCap at A1/A2, else LongCap.
    static func lengthCap(_ level: Level?) -> any ReplyFilter {
        if let cap = ReplyCap(level: level) { return cap }
        return LongCap(level: level)!
    }

    mutating func pass(_ piece: String) -> [String] {
        var out = [piece]
        for i in filters.indices {
            var next: [String] = []
            for p in out { next += filters[i].pass(p) }
            out = next
        }
        return out
    }

    mutating func finish() -> [String] {
        var out: [String] = []
        for i in filters.indices {
            var next: [String] = []
            for p in out { next += filters[i].pass(p) }
            out = next + filters[i].finish()
        }
        return out
    }
}

/// Leaves out each of her sentences that breaks a rule the prompt states but code can check (`breaks`): in
/// free talk, correcting the learner mid-call (Persona.corrects) or a made-up life (Persona.inventsLife). The first sentence streams piece by piece
/// and stops at the piece where the break shows; later ones are held until they end (the first is still
/// playing) and said only if they pass. If nothing is left, `fallback` is said. A cut, never a rewrite.
struct SentenceGate: ReplyFilter {
    let breaks: (String) -> Bool
    let fallback: String
    private(set) var cut = false

    private var firstDone = false
    private var dropping = false  // the first sentence broke the rule: the rest of it goes too
    private var current = ""  // the sentence so far
    private var said = false

    init(fallback: String, breaks: @escaping (String) -> Bool) {
        self.fallback = fallback
        self.breaks = breaks
    }

    /// What to say now for this piece, without a sentence that breaks the rule.
    mutating func pass(_ piece: String) -> [String] {
        var out: [String] = []
        for (segment, ends) in ReplyCap.segments(piece) {
            current += (current.isEmpty ? "" : " ") + segment
            if !firstDone {
                if !dropping && breaks(current) { dropping = true }
                if dropping { cut = true } else { out.append(segment) }
                if ends { firstDone = true; current = "" }
                continue
            }
            guard ends else { continue }
            if breaks(current) { cut = true } else { out.append(current) }
            current = ""
        }
        if out.contains(where: { ReplyCap.words($0) > 0 }) { said = true }
        return out
    }

    mutating func finish() -> [String] {
        var out: [String] = []
        if firstDone, !current.isEmpty {  // an unfinished last sentence, judged as it is
            if breaks(current) { cut = true } else { out.append(current) }
        }
        current = ""
        if out.contains(where: { ReplyCap.words($0) > 0 }) { said = true }
        return !said && cut ? [fallback] : out
    }
}
