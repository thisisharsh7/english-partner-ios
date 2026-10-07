import Foundation

/// Keeps her spoken reply short for A1/A2 learners, in code, whatever the brain writes (prompts alone
/// drift: hn_synthesis_mapping.md A5). At most two sentences: the first, then her question if one
/// comes (the turn should end on it), else the next short sentence. A later sentence over `maxWords`
/// is dropped; a first sentence still running at twice that stops at a piece boundary. A cut, never a
/// rewrite: every word said is the brain's, in order. Pure, checked in scripts/check_lessons.swift.
struct ReplyCap {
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
