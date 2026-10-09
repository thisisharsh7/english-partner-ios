import Foundation

/// The learner's name, asked once in the Welcome sheet (skippable) and changeable in What {name}
/// Remembers. Kept in progress.json only, so it never leaves the iPhone and Forget deletes it.
enum LearnerName {
    static let maxLength = 30

    /// What's stored: trimmed, single-spaced, at most 30 characters of letters, spaces, hyphens,
    /// apostrophes and dots, spelt as typed. nil when nothing usable is left.
    static func clean(_ s: String) -> String? {
        let kept = s.unicodeScalars.filter { CharacterSet.letters.contains($0) || " -'’.".unicodeScalars.contains($0) }
        let text = String(String.UnicodeScalarView(kept)).split(separator: " ").joined(separator: " ")
        let short = String(text.prefix(maxLength)).trimmingCharacters(in: .whitespaces)
        return short.contains(where: \.isLetter) ? short : nil
    }

    /// The part the learner says when introducing themselves: the first word ("Harsh" of "Harsh Kumar").
    static func first(_ name: String) -> String { String(name.split(separator: " ").first ?? "") }
}

/// Self-introductions the recogniser mishears ("I'm Hersh." for Harsh; accents_narrowing_raw_text.md P2).
/// In "I'm X", "I am X", "my name is X", "myself X", "this is X" and "call me X", a capitalised X close
/// to the stored name becomes the name, spelt as the learner typed it. Names aren't judged, so this hides
/// no mistake; anything outside those frames, or lowercase ("I'm harsh on myself"), is left alone.
enum NameRepair {
    private static let frame = try! NSRegularExpression(
        pattern: #"\b(?i:i['’]m|i am|my name is|my name['’]s|myself|this is|call me)\s+([A-Z][A-Za-z'’-]*)"#)

    static func fix(_ line: String, name: String?) -> String {
        guard let name, case let target = LearnerName.first(name), target.count >= 3 else { return line }
        var out = line
        let ns = line as NSString
        for m in frame.matches(in: line, range: NSRange(location: 0, length: ns.length)).reversed() {
            let heard = ns.substring(with: m.range(at: 1))
            guard heard.lowercased() != target.lowercased(), close(heard, target) else { continue }
            out = (out as NSString).replacingCharacters(in: m.range(at: 1), with: target)
        }
        return out
    }

    /// Same first letter, and the same consonant skeleton ("Hersh", "Hirsh" ~ "Harsh") or, for names of
    /// 4+ letters, one edit (two from 6 letters): "Harry" is two edits from "Harsh" and stays.
    static func close(_ heard: String, _ name: String) -> Bool {
        let a = Array(heard.lowercased()), b = Array(name.lowercased())
        guard a.first == b.first, abs(a.count - b.count) <= 2 else { return false }
        let sa = skeleton(a), sb = skeleton(b)
        if sb.count >= 3, sa == sb { return true }
        guard b.count >= 4 else { return false }
        return distance(a, b) <= (b.count >= 6 ? 2 : 1)
    }

    /// The first letter, then the consonants without repeats: "harsh" -> "hrsh".
    private static func skeleton(_ s: [Character]) -> [Character] {
        var out: [Character] = []
        for (i, c) in s.enumerated() where c.isLetter && (i == 0 || !"aeiouy".contains(c)) {
            if out.last != c { out.append(c) }
        }
        return out
    }

    /// Edit distance; both arrays are non-empty (`close` checks the first letters).
    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in 1...a.count {
            var prev = row[0]
            row[0] = i
            for j in 1...b.count {
                let cur = min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                prev = row[j]
                row[j] = cur
            }
        }
        return row[b.count]
    }
}
