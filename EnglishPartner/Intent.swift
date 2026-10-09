import Foundation

/// The recogniser's alternative transcriptions, used only where the app acts on intent
/// (accents_narrowing_raw_text.md P3): yes/no to her offer, the silence ladder's yes/no, speed
/// commands, "I didn't understand" and stopping a lesson. Never for text that gets judged (bubbles,
/// goals, hints, recap, safety): those always use the best guess, so nothing is written for the learner.
enum Intent {
    /// Alternatives count only for short turns: a long answer that starts with "yes" isn't a yes.
    static let maxWords = 6

    /// The text an intent check acts on: `text` if it passes, else (for a turn of 6 words or fewer) the
    /// first alternative of 6 words or fewer that does. nil: no intent in any of them.
    static func choose(_ text: String, alternatives: [String], where check: (String) -> Bool) -> String? {
        if check(text) { return text }
        guard words(text) <= maxWords else { return nil }
        return alternatives.first { $0 != text && words($0) <= maxWords && check($0) }
    }

    static func pick(_ text: String, alternatives: [String], when check: (String) -> Bool) -> Bool {
        choose(text, alternatives: alternatives, where: check) != nil
    }

    /// Whole-turn alternatives from the final results' own ones (`[best, alt, ...]` per result, joined as
    /// Transcriber joins them): one result's alternative at a time, the others' best guesses kept. At most
    /// 10, without the best text itself.
    static func turns(_ results: [[String]]) -> [String] {
        let best = results.map { $0.first ?? "" }
        let top = clean(best.joined())
        var out: [String] = []
        for (i, alts) in results.enumerated() {
            for alt in alts.dropFirst() {
                var parts = best
                parts[i] = alt
                let turn = clean(parts.joined())
                if turn != top, !out.contains(turn) { out.append(turn) }
            }
        }
        return Array(out.prefix(10))
    }

    /// The learner says goodbye: the turn's last clause is bye, goodbye, bye-bye, see you, talk later, gotta go
    /// or good night (after okay, thanks...). Not "by the way", "buy" or "goodbye to my old job". She waves back.
    static func farewell(_ text: String) -> Bool {
        let clauses = text.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { ".!?,;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let last = clauses.last else { return false }
        let lead = #"(?:(?:ok|okay|alright|all right|right|well|so|anyway|thanks|thank you|then|and|cool|oh)\s+)*"#
        let bye = #"(?:bye(?:[- ]bye)?|good ?bye)(?:\s+(?:now|then|for now|for today|\w+))?"#
        let see = #"see (?:you|ya)(?:\s+(?:later|soon|tomorrow|then|again|next time|around))?"#
        let talk = #"talk (?:to you )?(?:later|soon|tomorrow)"#
        let go = #"(?:i've |i |i have )?(?:gotta|got to|have to) go(?: now)?"#
        let pattern = "^" + lead + "(?:" + [bye, see, talk, go, "good ?night"].joined(separator: "|") + ")$"
        // "Goodbye, Maya.": a one-word last clause (her name) goes with the clause before it.
        let tail = clauses.count > 1 && !last.contains(" ") ? clauses.suffix(2).joined(separator: " ") : last
        return last.range(of: pattern, options: .regularExpression) != nil || tail.range(of: pattern, options: .regularExpression) != nil
    }

    private static func clean(_ s: String) -> String { s.split(separator: " ").joined(separator: " ") }
    private static func words(_ s: String) -> Int { s.split(separator: " ").count }
}
