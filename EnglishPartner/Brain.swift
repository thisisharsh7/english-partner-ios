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
        for try await snapshot in session.streamResponse(to: text) {
            full = snapshot.content
            while let cut = Self.cut(String(full.dropFirst(said.count)), first: first) {
                let piece = String(full.dropFirst(said.count).prefix(cut))
                said += piece
                first = false
                let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { cont.yield(clean) }
            }
        }
        let rest = String(full.dropFirst(said.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { cont.yield(rest) }
        recent += ["Learner: \(text)", "You: \(full)"]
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
