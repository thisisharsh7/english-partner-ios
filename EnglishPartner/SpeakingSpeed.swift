import Foundation

/// How fast she speaks: Settings > Listening > Speaking Speed, and "slow down" / "speak faster" in a
/// call (UserDefaults, so Reset clears it). Kokoro's `speed` stretches the predicted sound durations,
/// so the lip-sync timings (from those durations, scaled to the audio length) follow it.
enum SpeakingSpeed: String, CaseIterable, Identifiable {
    case slower, normal, faster
    var id: String { rawValue }
    var title: String {
        switch self {
        case .slower: "Slower"
        case .normal: "Normal"
        case .faster: "Faster"
        }
    }
    static let key = "speakingSpeed"
    static func current(_ defaults: UserDefaults = .standard) -> SpeakingSpeed {
        SpeakingSpeed(rawValue: defaults.string(forKey: key) ?? "") ?? .normal
    }

    /// Kokoro speed. Past ~0.75 or ~1.15 Kokoro starts to sound dragged or rushed.
    var kokoro: Float {
        switch self {
        case .slower: 0.8
        case .normal: 0.95
        case .faster: 1.08
        }
    }

    /// A1 lessons stay a step slower than the setting (0.85 at Normal, as before).
    func voiceSpeed(a1: Bool) -> Float { a1 ? max(0.75, kokoro - 0.1) : kokoro }

    /// One step in `change`'s direction, or nil at the end of the range.
    func stepped(_ change: Change) -> SpeakingSpeed? {
        let all = Self.allCases
        let i = all.firstIndex(of: self)! + (change == .slower ? -1 : 1)
        return all.indices.contains(i) ? all[i] : nil
    }

    enum Change { case slower, faster }

    /// Her fixed answer, said at the new speed (`moved` false: already at the end of the range).
    static func line(_ change: Change, moved: Bool) -> String {
        switch (change, moved) {
        case (.slower, true): "Sure, I'll slow down."
        case (.faster, true): "Okay, I'll speak a bit faster."
        case (.slower, false): "This is my slowest. Tell me if a word isn't clear."
        case (.faster, false): "This is my fastest already."
        }
    }

    /// A learner's line asking her to speak slower or faster. `alsoAsks`: the line also has a real
    /// question ("slow down, what's your hobby?"), so the brain still answers it.
    struct Request: Equatable { let change: Change; let alsoAsks: Bool }

    /// Only command phrasing counts ("slow down", "can you speak slower", "too fast", "dheere bolo",
    /// "you can go faster"), never "the car was slow", "fast food" or "I speak slowly". A verb phrase
    /// counts at the start of a clause or after "you"; a bare "slower" / "too fast" only when the rest
    /// of its clause is just "please", "you're", "a bit" and the like. `name`: hers ("slower please, Maya").
    static func request(_ text: String, name: String = "") -> Request? {
        // Words, with "|" where a clause ends.
        let cleaned = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .map { c -> String in
                if ",.?!;:".contains(c) { return " | " }
                return c.isLetter || c == "'" ? String(c) : " "
            }.joined()
        let words = cleaned.split(separator: " ").map { $0.replacingOccurrences(of: "'", with: "") }
        guard !words.isEmpty else { return nil }

        var fillers: Set<String> = [
            "please", "pls", "kindly", "ok", "okay", "so", "um", "umm", "uh", "hey", "and", "but", "just", "actually",
            "also", "now", "oh", "sorry", "yeah", "yes", "hi", "hello", "maam", "madam", "sir", "can", "could", "would",
            "will", "you", "u", "youre", "your", "a", "bit", "little", "lil", "more", "much", "it", "its", "this", "thats",
            "that", "is", "are", "for", "me", "the", "maybe", "try", "to", "dont", "too", "not", "very", "really",
            "speak", "talk", "speaking", "talking", "going", "go", "slow", "slowly", "slower", "down", "fast", "faster",
            "quick", "quicker", "quickly", "up", "speed",
            // Hindi
            "thoda", "yaar", "ji", "zara", "aap", "na", "bolo", "boliye", "bolna", "dheere", "dhire", "dheeray", "jaldi", "tez"]
        fillers.formUnion(name.lowercased().split(separator: " ").map(String.init))
        let subjects: Set<String> = ["i", "im", "ill", "id", "ive", "we", "he", "she", "they", "people", "my", "his",
                                     "her", "their", "our"]
        let verbs: Set<String> = ["speak", "talk", "speaking", "talking", "going", "say", "saying", "go", "read"]
        let degree: Set<String> = ["a", "bit", "little", "lil", "more", "much", "too", "thoda", "so", "very", "it"]
        let slowWords: Set<String> = ["slow", "slowly", "slower"]
        let fastWords: Set<String> = ["fast", "faster", "quick", "quicker", "quickly"]

        // The clause around index i: where it starts and ends.
        func clause(at i: Int) -> ClosedRange<Int> {
            var s = i, e = i
            while s > 0, words[s - 1] != "|" { s -= 1 }
            while e < words.count - 1, words[e + 1] != "|" { e += 1 }
            return s...e
        }
        let saysYou = { (ws: ArraySlice<String>) in ws.contains { $0 == "you" || $0 == "u" } }
        // A verb phrase starting at `start` is a command if only fillers come before it in its clause,
        // or "you" is just before it ("can you", "you can", "could you please"); never after "I".
        func commandAt(_ start: Int) -> Bool {
            let before = words[clause(at: start).lowerBound..<start]
            if saysYou(before.suffix(3)) { return true }
            return !before.contains(where: subjects.contains) && before.allSatisfy(fillers.contains)
        }
        // A bare "slower" / "too fast": the rest of its clause is fillers only.
        func bare(_ span: Range<Int>) -> Bool {
            clause(at: span.lowerBound).allSatisfy { span.contains($0) || fillers.contains(words[$0]) }
        }

        var found: (change: Change, span: Range<Int>)?
        scan: for i in words.indices where words[i] != "|" {
            let w = words[i]
            let next = i + 1 < words.count ? words[i + 1] : ""
            let afterNext = i + 2 < words.count ? words[i + 2] : ""
            // "slow down", "slow it down"; "speed up", "speed it up"
            for (verb, particle, change) in [("slow", "down", Change.slower), ("speed", "up", .faster)] where w == verb {
                let end = next == particle ? i + 2 : next == "it" && afterNext == particle ? i + 3 : nil
                if let end, commandAt(i) { found = (change, i..<end); break scan }
            }
            // "speak slowly", "talk a bit faster", "you can go faster", "speaking too fast", "don't talk so fast"
            if verbs.contains(w) {
                var j = i + 1
                while j < words.count, degree.contains(words[j]) { j += 1 }
                guard j < words.count, j - i <= 4 else { continue }
                // "speaking too fast" / "talk so fast" ask for the opposite of the word.
                let complaint = words[(i + 1)..<j].contains { $0 == "too" || $0 == "so" }
                var change: Change? = slowWords.contains(words[j]) ? .slower : fastWords.contains(words[j]) ? .faster : nil
                if complaint { change = change.map { $0 == .slower ? .faster : .slower } }
                // "go fast" / "say it quick" are too loose; "go faster" isn't. "Too slow" only counts with a
                // verb, as here: "you're too slow" alone is about her replying late.
                let loose = (w == "go" || w == "say") && !(words[j].hasSuffix("er") || words[j].hasSuffix("ly"))
                if let change, !loose, commandAt(i) { found = (change, i..<(j + 1)); break }
            }
            // Hindi: "dheere", "dheere bolo", "thoda dheere"; "jaldi bolo", "tez bolo".
            if ["dheere", "dhire", "dheeray"].contains(w), bare(i..<(i + 1)) { found = (.slower, i..<(i + 1)); break }
            if ["jaldi", "tez"].contains(w), next.hasPrefix("bol"), bare(i..<(i + 2)) { found = (.faster, i..<(i + 2)); break }
            // "too fast", "not so fast"
            if w == "fast", i > 0, words[i - 1] == "too" || (words[i - 1] == "so" && i > 1 && words[i - 2] == "not") {
                let span = (i - (words[i - 1] == "too" ? 1 : 2))..<(i + 1)
                if bare(span) { found = (.slower, span); break }
            }
            // "slower please", "a bit faster", "more slowly"
            if ["slower", "faster", "quicker"].contains(w) || (w == "slowly" && i > 0 && words[i - 1] == "more") {
                var s = i
                while s > 0, degree.contains(words[s - 1]) { s -= 1 }
                if bare(s..<(i + 1)) { found = (w == "slower" || w == "slowly" ? .slower : .faster, s..<(i + 1)); break }
            }
        }
        guard let found else { return nil }

        // Whatever else was said: it's a question if it has a question word and three real words.
        let polite: Set<String> = ["please", "pls", "ok", "okay", "so", "um", "umm", "uh", "hey", "and", "but", "just",
                                   "sorry", "yeah", "can", "could", "would", "you", "u", "a", "bit", "little", "thoda",
                                   "yaar", "bolo", "also", "then", "now"]
        let rest = words.indices.filter { !found.span.contains($0) && words[$0] != "|" && !polite.contains(words[$0]) }
            .map { words[$0] }
        let questionWords: Set<String> = ["what", "whats", "why", "how", "hows", "when", "where", "who", "whos", "which", "tell"]
        let outside = words.indices.filter { !found.span.contains($0) }.map { words[$0] }
        let yesNo = zip(outside, outside.dropFirst()).contains { a, b in
            ["do", "did", "are", "were", "have", "is"].contains(a) && ["you", "u", "it", "there"].contains(b)
        }
        let asks = rest.count >= 3 && (rest.contains(where: questionWords.contains) || yesNo)
        return Request(change: found.change, alsoAsks: asks)
    }

    /// A turn that only asks her to say it again because it wasn't heard ("Sorry?", "What?", "Pardon?",
    /// "Can you repeat?", "Say that again?", "Come again?", "I didn't catch / hear that", "What did you
    /// say?", "phir se bolo"): her last line is replayed a step slower, without the brain (`lost`). An
    /// ambiguous "Sorry?" or "What?" counts here: the same words again are the cheaper first try. The
    /// whole turn must be the phrase (see `notUnderstood`), so "say it again in past tense" and "I didn't
    /// hear about that news" stay ordinary turns.
    static func repeatAsk(_ text: String, name: String = "") -> Bool { ask(text, name: name) == .again }

    /// A turn that is only "I didn't understand" ("I don't understand", "I didn't get that", "What do
    /// you mean?", "What does that mean?", "It's too difficult", "Simpler please", "samajh nahi aaya"):
    /// she says it again simpler and one step slower (the brain). The whole turn must be the phrase, give
    /// or take "sorry", "please", her name and a short object ("that", "the question"), so "I don't
    /// understand physics", "what is your name", "sorry I'm late" and "I didn't get the job" stay
    /// ordinary turns. Never true for a `repeatAsk` line.
    static func notUnderstood(_ text: String, name: String = "") -> Bool {
        ask(text, name: name) == .meaning
    }

    /// What a turn that didn't land gets. `.replay`: her last line again, a step slower, from code (a
    /// repeat request, when there is a line to replay and the turn before wasn't one already).
    /// `.simpler`: the brain says it again in simpler words (not understanding, or a second repeat
    /// request in a row). nil: an ordinary turn.
    enum Lost: Equatable { case replay, simpler }
    static func lost(_ text: String, name: String = "", afterReplay: Bool, canReplay: Bool) -> Lost? {
        switch ask(text, name: name) {
        case .again?: return canReplay && !afterReplay ? .replay : .simpler
        case .meaning?: return .simpler
        case nil: return nil
        }
    }

    /// Her last line as it is replayed: the words heard (a line cut by a barge-in loses its "…"), or nil
    /// when there is nothing to say again.
    static func replayable(_ heard: String) -> String? {
        let line = heard.trimmingCharacters(in: CharacterSet(charactersIn: "…").union(.whitespacesAndNewlines))
        return line.contains(where: \.isLetter) ? line : nil
    }

    private enum Ask { case again, meaning }

    private static func ask(_ text: String, name: String) -> Ask? {
        let cleaned = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        var words = cleaned.split(whereSeparator: { !($0.isLetter || $0 == "'") })
            .map { $0.replacingOccurrences(of: "'", with: "") }
        guard !words.isEmpty, words.count <= 10 else { return nil }
        let names = Set(name.lowercased().split(separator: " ").map(String.init))
        let lead: Set<String> = ["um", "umm", "uh", "oh", "sorry", "im", "ok", "okay", "so", "actually", "hey", "maam",
                                 "madam", "sir", "yaar", "ji", "but", "excuse", "me", "really", "very"]
        let tail: Set<String> = ["please", "sorry", "maam", "madam", "sir", "yaar", "ji", "again", "once", "more"]
        while let w = words.first, lead.contains(w) || names.contains(w) { words.removeFirst() }
        while let w = words.last, tail.contains(w) || names.contains(w) { words.removeLast() }
        if words.isEmpty {  // "Sorry?", "Excuse me?"
            return cleaned.contains("?") && (cleaned.contains("sorry") || cleaned.contains("excuse")) ? .again : nil
        }
        let line = words.joined(separator: " ")
        // The phrase alone or with a word for what she said.
        let objects = ["", "that", "it", "this", "you", "the question", "your question", "what you said",
                       "what you mean", "what you asked", "the last part", "the word"]
        func matches(_ phrases: [String], _ objects: [String]) -> Bool {
            phrases.contains { p in objects.contains { o in line == (o.isEmpty ? p : p + " " + o) } }
        }
        // Not heard: the same words again.
        let bareAgain = ["what", "sorry what", "huh", "pardon", "pardon me", "beg your pardon", "i beg your pardon",
                         "what did you say", "what was that", "what did you ask", "kya", "kya bola", "phir se bolo",
                         "phir se", "dobara bolo", "dobara"]
        let hear = ["i didnt catch", "didnt catch", "i didnt quite catch", "i didnt hear", "didnt hear", "i couldnt hear",
                    "i cant hear", "i did not hear"]
        let repeatAsk = ["can you repeat", "could you repeat", "can you please repeat", "could you please repeat",
                         "please repeat", "repeat"]
        if bareAgain.contains(line) || matches(hear, objects) || matches(repeatAsk, objects) { return .again }
        // "Say that again", "can you say it once more", "come again" (the tail took "again").
        let again = cleaned.contains("again") || cleaned.contains("once more")
        if again && matches(["can you say", "could you say", "can you please say", "say", "come"],
                            ["", "that", "it", "this", "the question"]) { return .again }
        // Not understood: the brain says it again in simpler words.
        let bareMeaning = ["what do you mean", "what does that mean", "what do you mean by that", "too difficult",
                           "too hard", "its too difficult", "thats too difficult", "can you say it simply", "say it simply",
                           "in simple words", "in simpler words", "simpler", "say it simpler", "more simply",
                           "samajh nahi aaya", "samajh nahi aya", "samjha nahi", "nahi samjha"]
        let understand = ["i dont understand", "i didnt understand", "i do not understand", "i did not understand",
                          "dont understand", "didnt understand", "i cant understand", "i couldnt understand",
                          "not understood", "i dont get", "i didnt get", "didnt get", "i didnt quite get"]
        if bareMeaning.contains(line) || matches(understand, objects) { return .meaning }
        return nil
    }
}
