import Foundation
import FoundationModels

/// Maya's brain: Apple's on-device language model (Apple Intelligence).
/// The session starts from a seeded history (instructions, a few example turns, and her
/// greeting as her first reply) rather than a made-up user message. Replies stream in short
/// spoken pieces: the first at the first comma (3+ words) or after 10 words, later ones at
/// sentence ends or long clauses.
final class Brain {
    private let instructions: String
    private var session: LanguageModelSession
    private let options = GenerationOptions(temperature: 0.65, maximumResponseTokens: 70)

    /// `greeting` is what Maya already said to open the call.
    init(name: String, topic: String? = nil, greeting: String) {
        instructions = Persona.instructions(name: name, topic: topic)
        var entries: [Transcript.Entry] = [.instructions(Transcript.Instructions(
            segments: [.text(.init(content: instructions))], toolDefinitions: []))]
        for (learner, reply) in Persona.examples.shuffled().prefix(4) {
            entries.append(.prompt(Transcript.Prompt(segments: [.text(.init(content: learner))])))
            entries.append(.response(Transcript.Response(
                assetIDs: [], segments: [.text(.init(content: reply.replacingOccurrences(of: "{name}", with: name)))])))
        }
        entries.append(.prompt(Transcript.Prompt(segments: [.text(.init(content: "Hello!"))])))
        entries.append(.response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: greeting))])))
        session = LanguageModelSession(transcript: Transcript(entries: entries))
        session.prewarm()
    }

    func reply(to text: String) -> AsyncThrowingStream<String, Error> {
        let prompt = Self.withContext(Self.cleanSpeech(text))
        return AsyncThrowingStream { cont in
            let task = Task {
                do {
                    try await self.stream(prompt, into: cont)
                } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                    // Apple's model holds ~4k tokens: keep the instructions and the latest turns.
                    let recent = self.session.transcript.filter {
                        if case .instructions = $0 { return false } else { return true }
                    }.suffix(8)
                    self.session = LanguageModelSession(transcript: Transcript(entries: [
                        .instructions(Transcript.Instructions(segments: [.text(.init(content: self.instructions))],
                                                              toolDefinitions: []))] + recent))
                    do { try await self.stream(prompt, into: cont) } catch { cont.finish(throwing: error); return }
                } catch LanguageModelSession.GenerationError.guardrailViolation {
                    // Apple's safety filter sometimes blocks harmless chat. Ask again plainly
                    // rather than changing the subject.
                    print("guardrail blocked a reply to: \(prompt)")
                    cont.yield("Sorry, could you say that another way?")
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
    }

    /// Remove spoken fillers and stutters before the model sees the learner's words
    /// ("Wait, wait, wait. I means, um, like, I want to ask..." -> "Wait. I means, I want to ask...").
    /// Grammar mistakes stay: the raw text is also kept for feedback.
    static func cleanSpeech(_ text: String) -> String {
        var t = text
        t = t.replacing(/(?i)\b(um+|uh+|erm+|hmm+|ah+)\b[,.]?\s*/, with: "")
        t = t.replacing(/(?i),?\s*\blike,\s*/, with: ", ")
        t = t.replacing(/\s*,\s*,+/, with: ",").replacing(/^\s*,\s*/, with: "").replacing(/\s{2,}/, with: " ")
        // Stutters: drop a word that repeats the previous one ("Wait, wait, wait" -> "Wait,").
        var kept: [Substring] = []
        for word in t.split(separator: " ") {
            let key = word.lowercased().filter { $0.isLetter || $0 == "'" }
            if let last = kept.last, !key.isEmpty, last.lowercased().filter({ $0.isLetter || $0 == "'" }) == key {
                if word.last.map({ ".!?".contains($0) }) == true { kept[kept.count - 1] = word }  // keep the sentence end
                continue
            }
            kept.append(word)
        }
        return kept.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Add today's date only when the learner asks about it (the model misuses it otherwise).
    static func withContext(_ text: String) -> String {
        guard text.range(of: #"(?i)\b(date|what day|which day|today|month|year)\b"#, options: .regularExpression) != nil
        else { return text }
        let today = Date().formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        return text + "\n\nFor reference, today is \(today)."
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
                let quoted = inside.firstMatch(of: /["“]([^"”]+)["”]/).map { String($0.1) } ?? ""
                text.replaceSubrange(a.lowerBound..<b.upperBound, with: quoted)
            }
        }
        text = text.replacing(/(?i)\b(you|i|she|maya)\s+(laugh|laughs|smile|smiles|chuckle|chuckles|giggle|grin|grins|sigh|sighs|nod|nods)[^,:."“]*(say|says|reply|replies)?\s*[,:]?\s*/, with: "")
        text = text.replacing(/["“”]/, with: "")
        // Emoji can't be spoken (the voice fails on an emoji-only piece) and the Smarter brain likes
        // them. Digits, # and * are "emoji" in Unicode too, so only drop real pictographs.
        text = String(String.UnicodeScalarView(text.unicodeScalars.filter { s in
            !(s.properties.isEmojiPresentation || (s.properties.isEmoji && s.value >= 0x2000)
              || s.value == 0xFE0F || s.value == 0x200D)
        }))
        return text.replacing(/\s{2,}/, with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Words that should never come out of the tutor (the Qwen brains have no built-in filter).
    private static let blocked = /(?i)\b(fuck\w*|shit\w*|bitch\w*|cunt|dick|pussy|porn\w*|nude\w*|naked|sexy|sex|rape\w*|nigg\w*|fag\w*|retard\w*|kill yourself|suicide method\w*|how to make (a )?bomb)\b/
    static let changeTopic = "Let's talk about something else. What did you do today?"
    static func unsafe(_ text: String) -> Bool { text.contains(blocked) }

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
