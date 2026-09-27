import Foundation
import FoundationModels

/// Maya's brain: Apple's on-device language model (Apple Intelligence).
/// Replies stream in short spoken pieces, like the Mac app: the first piece at the first
/// comma (3+ words) or after 10 words, later ones at sentence ends or long clauses.
final class Brain {
    private let instructions: String
    private var session: LanguageModelSession
    private var recent: [String] = []  // last lines, to rebuild the session if its context fills up

    init(instructions: String) {
        self.instructions = instructions
        session = LanguageModelSession(instructions: instructions)
        session.prewarm()
    }

    func reply(to text: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { cont in
            let task = Task {
                do {
                    try await self.stream(text, into: cont)
                } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                    // Apple's model holds ~4k tokens: start fresh with the last few lines.
                    self.session = LanguageModelSession(instructions: self.instructions
                        + "\n\nThe conversation so far ended with:\n" + self.recent.suffix(6).joined(separator: "\n"))
                    do { try await self.stream(text, into: cont) } catch { cont.finish(throwing: error); return }
                } catch {
                    cont.finish(throwing: error)
                    return
                }
                cont.finish()
            }
            cont.onTermination = { _ in task.cancel() }
        }
    }

    private func stream(_ text: String, into cont: AsyncThrowingStream<String, Error>.Continuation) async throws {
        var said = ""  // text already handed out
        var first = true
        var full = ""
        // A spoken reply is a sentence or two; the cap stops the model rambling on.
        let options = GenerationOptions(temperature: 0.8, maximumResponseTokens: 120)
        for try await snapshot in session.streamResponse(to: text, options: options) {
            full = Self.spokenOnly(snapshot.content)
            // Stop if it starts looping ("I'm really scared. I'm really scared...").
            if let looped = Self.firstRepeat(in: full) {
                full = looped
                break
            }
            while let cut = Self.cut(String(full.dropFirst(said.count)), first: first) {
                let piece = String(full.dropFirst(said.count).prefix(cut))
                said += piece
                first = false
                let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { cont.yield(clean) }
            }
        }
        // If the length cap cut the reply mid-sentence, end at the last complete sentence.
        if let end = full.lastIndex(where: { ".!?".contains($0) }), full.distance(from: end, to: full.endIndex) > 1,
           full.distance(from: full.startIndex, to: end) >= said.count {
            full = String(full[...end])
        }
        let rest = String(full.dropFirst(said.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { cont.yield(rest) }
        recent += ["Learner: \(text)", "You: \(full)"]
    }

    /// If a sentence repeats, return the text up to the first repeat; otherwise nil.
    static func firstRepeat(in text: String) -> String? {
        var seen = Set<String>()
        var kept = ""
        for match in text.matches(of: /[^.!?]+[.!?]+\s*/) {
            let sentence = String(match.output)
            let key = sentence.lowercased().filter(\.isLetter)
            if key.count > 8 && seen.contains(key) { return kept }
            seen.insert(key)
            kept += sentence
        }
        return nil
    }

    /// Keep only what Maya would say out loud. Apple's model sometimes writes like a script:
    /// "(You laugh and say, "Oh no, what happened?")" or "*smiles*". Remove bracketed or starred
    /// asides and narration, keep the quoted words, and hold back an aside that hasn't closed yet.
    static func spokenOnly(_ raw: String) -> String {
        var text = raw
        for (open, close) in [("(", ")"), ("[", "]"), ("*", "*")] {
            while let a = text.range(of: open) {
                guard let b = text.range(of: close, range: a.upperBound..<text.endIndex) else {
                    text = String(text[..<a.lowerBound])  // unfinished aside: wait for more text
                    break
                }
                let inside = String(text[a.upperBound..<b.lowerBound])
                // "(You laugh and say, "Oh no")": keep the quoted part if there is one.
                let quoted = inside.firstMatch(of: /["“]([^"”]+)["”]/).map { String($0.1) } ?? ""
                text.replaceSubrange(a.lowerBound..<b.upperBound, with: quoted)
            }
        }
        // Narration without brackets: 'You laugh and say, "..."' or 'I smile:'.
        text = text.replacing(/(?i)\b(you|i|she|maya)\s+(laugh|laughs|smile|smiles|chuckle|chuckles|giggle|grin|grins|sigh|sighs|nod|nods)[^,:."“]*(say|says|reply|replies)?\s*[,:]?\s*/, with: "")
        text = text.replacing(/["“”]/, with: "")
        return text.replacing(/\s{2,}/, with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Where to cut the next spoken piece out of `buf`, or nil to wait for more text.
    static func cut(_ buf: String, first: Bool) -> Int? {
        let chars = Array(buf)
        let words = { (n: Int) in String(chars[0..<n]).split(separator: " ").count }
        for (i, c) in chars.enumerated() where i + 1 < chars.count && chars[i + 1] == " " {
            if ".!?".contains(c) { return i + 1 }
            if ",;:".contains(c) && words(i + 1) >= (first ? 3 : 6) { return i + 1 }
        }
        let n = buf.split(separator: " ").count
        if n > (first ? 10 : 14), let lastSpace = buf.lastIndex(of: " ") {
            return buf.distance(from: buf.startIndex, to: lastSpace)
        }
        return nil
    }
}
