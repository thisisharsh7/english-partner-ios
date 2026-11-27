import Foundation
import FoundationModels

/// Holds back empty praise (`Brain.emptyPraise`): "Great job!" anywhere, "That's great!" at the start
/// after a short answer, and a filler opener ("Okay.", "Sure,"). Dropped once more of the reply comes,
/// said after all if the reply is nothing else. An opening yes to flirting is dropped outright.
struct PraiseGate {
    private let learnerWords: Int
    private let flirting: Bool
    private var held: [String] = []
    private var started = false
    private var droppedYes = false
    init(learner: String) {
        learnerWords = learner.split(separator: " ").count
        flirting = Persona.flirting(learner)
    }

    /// What to say now for this piece.
    mutating func pass(_ piece: String) -> [String] {
        switch Brain.emptyPraise(piece) {
        case .always?: held.append(piece); return []
        case .afterShort? where !started && learnerWords <= 3: held.append(piece); return []
        default: break
        }
        // After flirting, an opening yes ("Sure thing! But let's practise.") is never right.
        if flirting, !started, piece.lowercased().contains(/^(sure( thing)?|okay|ok|yes|yeah|of course|why not)[!.,]*$/) {
            droppedYes = true
            return []
        }
        // A filler opener ("Okay. Do you...", "Sure, ...") goes: the brains, Apple's most, start reply
        // after reply with one. Alone it waits like empty praise, said only if the reply is nothing else.
        var piece = piece
        if !started, let m = piece.firstMatch(of: Self.filler) {
            let rest = piece[m.range.upperBound...]
            guard let first = rest.first else { held.append(piece); return [] }
            piece = first.uppercased() + rest.dropFirst()
        }
        if piece.split(separator: " ").count > 1 {  // a lone "Yes!" or "Okay!" isn't the start yet
            started = true
            held = []
        }
        return [piece]
    }

    /// "Okay." / "Sure," / "Great!" / "Alright." at the start of a reply, with the space after it.
    static let filler = /^(?i:okay|ok|sure|great|alright|all right)[.,!]+\s*/

    /// At the end of the reply: the held praise or filler, only if nothing else was said.
    mutating func finish() -> [String] {
        defer { held = [] }
        if !started && droppedYes { return [Brain.changeTopic] }  // the reply was only a yes to flirting
        return started ? [] : held
    }
}

/// A count shared between a brain's own queue or task and the main actor (numbers only).
final class Tally: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.lock(); n += 1; lock.unlock() }
    /// The count so far, and back to 0.
    func take() -> Int { lock.lock(); defer { n = 0; lock.unlock() }; return n }
}

/// Maya's brain: Apple's on-device language model (Apple Intelligence).
/// The session starts from a seeded history (instructions, a few example turns, and her
/// greeting as her first reply) rather than a made-up user message. Replies stream in short
/// spoken pieces: the first at the first comma (3+ words) or after 10 words, later ones at
/// sentence ends or long clauses.
final class Brain {
    private var instructions: String
    private var name: String
    /// LearnerGoal.brainNote, kept for restarts back to free talk.
    private let goal: String?
    /// How many entries after the instructions are example turns (0 in a lesson or after a trim).
    private var seeded = 0
    private var session: LanguageModelSession
    private let options = GenerationOptions(temperature: 0.65, maximumResponseTokens: 70)

    /// A line Maya said outside a reply (a lesson's closing line); told to the model with the
    /// learner's next words, so it knows she said it.
    private var aside: String?

    /// For an interruption (`interrupted`): which line was hers last, and for a reply the task
    /// writing it, the prompt it answers and how many transcript entries came before that prompt.
    private enum LastLine { case reply, aside }
    private var lastLine: LastLine?
    private final class Reply: @unchecked Sendable {
        var task: Task<Void, Never>?
        var prompt = ""
        var from: Int?  // set once the session has the prompt
        var learner = ""  // the learner's words, for PraiseGate
    }
    private var current: Reply?
    /// A pending cut of the history; the next reply waits for it.
    private var cutting: Task<Void, Never>?
    /// The whole call as (learner, her reply), for a summary of the turns a trim drops.
    private var log: [(learner: String, reply: String)] = []
    /// Replies asked for again because they began like an earlier one (the practice log's count).
    let echoRetries = Tally()

    /// `greeting` is what Maya already said to open the call. In a lesson she plays its scene with
    /// no generic example turns (they pull her out of the role), and the greeting is its opener.
    init(name: String, goal: String? = nil, greeting: String, lesson: Lesson? = nil) {
        let (text, entries) = Self.seed(name: name, goal: goal, lesson: lesson, opening: "Hello!", greeting: greeting)
        instructions = text
        self.name = name
        self.goal = goal
        seeded = lesson == nil ? entries.count - 3 : 0
        session = LanguageModelSession(transcript: Transcript(entries: entries))
        session.prewarm()
        // The first token count takes ~1.5 s (Mac); pay it now, off the reply path.
        if #available(iOS 26.4, macOS 26.4, *) {
            Task.detached(priority: .utility) { _ = try? await SystemLanguageModel.default.tokenCount(for: "Hello") }
        }
    }

    /// Instructions, example turns (free talk only) and her opening line as the answer to `opening`.
    private static func seed(name: String, goal: String?, lesson: Lesson?, opening: String,
                             greeting: String) -> (String, [Transcript.Entry]) {
        let instructions = lesson.map { Persona.lessonInstructions(name: name, lesson: $0) }
            ?? Persona.instructions(name: name, goal: goal)
        var entries: [Transcript.Entry] = [.instructions(Transcript.Instructions(
            segments: [.text(.init(content: instructions))], toolDefinitions: []))]
        if lesson == nil { entries += examples(name: name) }
        entries.append(.prompt(Transcript.Prompt(segments: [.text(.init(content: opening))])))
        entries.append(.response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: greeting))])))
        return (instructions, entries)
    }

    /// A fresh draw of example turns (Persona.exampleTurns) as transcript entries.
    private static func examples(name: String) -> [Transcript.Entry] {
        Persona.exampleTurns().flatMap { learner, reply -> [Transcript.Entry] in
            [.prompt(Transcript.Prompt(segments: [.text(.init(content: learner))])),
             .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: reply.replacingOccurrences(of: "{name}", with: name)))]))]
        }
    }

    /// `entries` with its example turns swapped for a new draw: a session rebuilt anyway (an echo) gets
    /// other lines to copy, at no extra cost.
    private func reseeded(_ entries: [Transcript.Entry]) -> [Transcript.Entry] {
        guard seeded > 0, entries.count > seeded + 1 else { return entries }
        let fresh = Self.examples(name: name)
        let rest = entries[(1 + seeded)...]
        seeded = fresh.count
        return [entries[0]] + fresh + rest
    }

    /// The call turns into a lesson or back to free talk: a new session from a new transcript
    /// (instructions can't change in a session), as `interrupted` does. Nothing said before carries
    /// over. Waits for a cancelled reply or a pending cut first; the next reply waits for this.
    func restart(lesson: Lesson?, name: String, opening: String, greeting: String) {
        let (text, entries) = Self.seed(name: name, goal: lesson == nil ? goal : nil, lesson: lesson, opening: opening, greeting: greeting)
        aside = nil
        lastLine = nil
        log = []
        let reply = current
        current = nil
        let earlier = cutting
        let start = Date()
        cutting = Task {
            await earlier?.value
            await reply?.task?.value
            self.instructions = text
            self.name = name
            self.seeded = lesson == nil ? entries.count - 3 : 0
            self.session = LanguageModelSession(transcript: Transcript(entries: entries))
            self.session.prewarm()
            print(String(format: "timing: brain restart %.2f s (apple, new session, prewarm started)", Date().timeIntervalSince(start)))
        }
    }

    /// `note` is a plain line from code added after the learner's words (a lesson's steer back to
    /// its goals), the same way as the date.
    func reply(to text: String, note: String? = nil) -> AsyncThrowingStream<String, Error> {
        var prompt = Self.withContext(Self.cleanSpeech(text))
        if let aside { prompt += "\n\nFor reference, just before this you said: \(aside)" }
        if let note { prompt += "\n\n" + note }
        if let coach = Persona.note(for: text) { prompt += "\n\n" + coach }
        aside = nil
        lastLine = .reply
        let reply = Reply()
        reply.learner = Self.cleanSpeech(text)
        current = reply
        return AsyncThrowingStream { cont in
            let cutting = self.cutting
            let task = Task {
                await cutting?.value
                var prompt = prompt
                // Trim before the window is full rather than after: an overflow mid-reply would mean
                // saying the start of the reply twice.
                if await self.needsTrim(prompt), let summary = self.trim() { prompt += "\n\n" + summary }
                do {
                    try await self.stream(prompt, into: cont, reply: reply, retry: true)
                } catch let echo as Echo {
                    // She began a line she has said before. Apple's model then copies it turn after turn,
                    // whatever the note says, while it's in the history: drop the start, unheard, take the
                    // turns holding that line out of the history, and ask once more, a little warmer.
                    let entries = Array(self.session.transcript.prefix(reply.from ?? 0))
                    let base = self.reseeded(entries)
                    let kept = Self.dropping(echo.line, from: base)
                    if !zip(kept.prefix(1 + self.seeded), base.prefix(1 + self.seeded)).allSatisfy({ Self.text(of: $0) == Self.text(of: $1) }) {
                        self.seeded = 0  // an example turn held the line: don't swap the head again
                    }
                    self.session = LanguageModelSession(transcript: Transcript(entries: kept))
                    print("brain: reply began like an earlier one, asking again")
                    self.echoRetries.add()
                    prompt += "\n\n" + Self.sayNew
                    do { try await self.stream(prompt, into: cont, reply: reply, options: self.retryOptions) } catch { cont.finish(throwing: error); return }
                } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                    if let summary = self.trim() { prompt += "\n\n" + summary }
                    do { try await self.stream(prompt, into: cont, reply: reply) } catch { cont.finish(throwing: error); return }
                } catch LanguageModelSession.GenerationError.guardrailViolation {
                    // Apple's safety filter blocks crisis lines and sometimes harmless chat: a fixed safety
                    // line (CallEngine catches most of these first), never "say that another way" after a
                    // disclosure. The learner's words stay out of the log.
                    print("brain: guardrail blocked a reply")
                    cont.yield(Safety.check(reply.learner).map(Safety.line(for:)) ?? Safety.guardrailLine)
                } catch {
                    cont.finish(throwing: error)
                    return
                }
                cont.finish()
            }
            reply.task = task
            cont.onTermination = { _ in task.cancel() }
        }
    }

    /// Fallback where tokens can't be counted (iOS 26.0-26.3, or the count throws): Apple's model holds
    /// ~4k tokens (about 3.5 characters each in this chat), so trim past ~2.6k, leaving room for the
    /// prompt, a note and a 70-token reply.
    static let trimAt = 9_000
    /// Tokens kept free beyond the history and the prompt: the 70-token reply plus slack for the
    /// chat template and a summary.
    static let spare = 300

    /// The history plus `prompt` and a reply wouldn't fit. iOS 26.4+: Apple's own count against the
    /// model's context size (it differs by model version); counted only once the history is past
    /// ~1.5 characters per token of the window, as below that it fits on any version. Else the
    /// character estimate.
    private func needsTrim(_ prompt: String) async -> Bool {
        let chars = transcriptChars()
        if #available(iOS 26.4, macOS 26.4, *) {
            let model = SystemLanguageModel.default
            guard chars > model.contextSize * 3 / 2 else { return false }
            if let used = try? await model.tokenCount(for: session.transcript),
               let asked = try? await model.tokenCount(for: prompt) {
                let full = used + asked + Self.spare > model.contextSize
                if full { print("brain: \(used) + \(asked) tokens of \(model.contextSize), trimming") }
                return full
            }
        }
        return chars > Self.trimAt
    }

    private func transcriptChars() -> Int {
        session.transcript.reduce(0) { $0 + Self.text(of: $1).count }
    }

    /// Keeps the instructions and the latest 4 turns; returns a short summary of the turns dropped
    /// (questions she asked, what the learner told her) for the next prompt, the same way as the date.
    private func trim() -> String? {
        let recent = session.transcript.filter {
            if case .instructions = $0 { return false } else { return true }
        }.suffix(8)
        session = LanguageModelSession(transcript: Transcript(entries: [
            .instructions(Transcript.Instructions(segments: [.text(.init(content: instructions))],
                                                  toolDefinitions: []))] + recent))
        seeded = 0
        print("brain: trimmed the history to the latest turns (\(log.count) turns so far)")
        return ChatVariety.summary(of: Array(log.dropLast(3)))
    }

    /// Maya said `text` herself (outside a reply); the model hears about it with the next turn.
    func said(_ text: String) {
        aside = text
        lastLine = .aside
    }

    /// The session can't be edited, so once the cancelled reply has stopped it is rebuilt from its
    /// transcript with the last response replaced by what the learner heard (as on a context
    /// overflow). Nothing heard: the prompt goes too (CallEngine sends it again with the learner's
    /// next words).
    func interrupted(heard: String) {
        guard let line = lastLine else { return }
        lastLine = nil
        if line == .aside {
            aside = heard.isEmpty ? nil : heard
            return
        }
        guard let reply = current else { return }
        let earlier = cutting
        cutting = Task {
            await earlier?.value
            await reply.task?.value
            let entries = Array(self.session.transcript)
            guard let from = reply.from, from <= entries.count else { return }  // it never reached the model
            var kept = Array(entries.prefix(from))
            if let last = self.log.popLast(), !heard.isEmpty { self.log.append((last.learner, heard)) }
            if !heard.isEmpty {
                kept.append(.prompt(Transcript.Prompt(segments: [.text(.init(content: reply.prompt))])))
                kept.append(.response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: heard))])))
            }
            self.session = LanguageModelSession(transcript: Transcript(entries: kept))
            self.session.prewarm()
        }
    }

    /// The learner started talking: prewarm again, in case the system unloaded the model during her line or a
    /// long turn (speed_budget.md 5). After a pending cut of the history and any reply still stopping
    /// (`interrupted` and `restart` swap the session and prewarm the new one themselves), so the session asked
    /// is the one the next reply uses.
    func learnerTalking() {
        let earlier = cutting, reply = current
        Task {
            await earlier?.value
            await reply?.task?.value
            self.session.prewarm()
        }
    }

    /// Thrown by `stream` before anything is said when the reply begins with words from one of her
    /// recent replies.
    private struct Echo: Error { let line: String }
    private let retryOptions = GenerationOptions(temperature: 0.9, maximumResponseTokens: 70)

    /// `entries` without the turns (learner prompt and her response) whose response holds `line`.
    private static func dropping(_ line: String, from entries: [Transcript.Entry]) -> [Transcript.Entry] {
        let key = " " + ChatVariety.plain(line) + " "
        var kept: [Transcript.Entry] = []
        for entry in entries {
            if case .response = entry, (" " + ChatVariety.plain(text(of: entry)) + " ").contains(key) {
                if let last = kept.last, case .prompt = last { kept.removeLast() }
                continue
            }
            kept.append(entry)
        }
        return kept
    }

    private static func text(of entry: Transcript.Entry) -> String {
        let segments: [Transcript.Segment] = switch entry {
        case .instructions(let i): i.segments
        case .prompt(let p): p.segments
        case .response(let r): r.segments
        default: []
        }
        return segments.map { if case .text(let t) = $0 { t.content } else { "" } }.joined(separator: " ")
    }
    static let sayNew = "For reference, use new words, not a line from your earlier replies, and ask about something you haven't asked yet."

    private func stream(_ text: String, into cont: AsyncThrowingStream<String, Error>.Continuation,
                        reply: Reply, retry: Bool = false, options: GenerationOptions? = nil) async throws {
        var said = ""  // text already handed out
        var first = true
        var full = ""
        reply.from = Array(session.transcript).count
        reply.prompt = text
        var gate = PraiseGate(learner: reply.learner)
        var echo = EchoGate(earlier: log.suffix(6).map(\.reply), on: retry)
        var askedAt: Date? = Date()  // speed budget (speed_budget.md)
        for try await snapshot in session.streamResponse(to: text, options: options ?? self.options) {
            if let t = askedAt { print(String(format: "timing: brain first token %.2f s (apple)", Date().timeIntervalSince(t))); askedAt = nil }
            full = Self.spokenOnly(snapshot.content)
            // Stop if it starts looping ("I'm really scared. I'm really scared...").
            if let looped = Self.firstRepeat(in: full) {
                full = looped
                break
            }
            // Apple's guardrails don't stop romance ("I love you too!"): the same word filter as Qwen.
            if Self.unsafe(full) {
                full = said + " " + (Safety.sensitive(reply.learner) ? Safety.softLine : Self.changeTopic)
                break
            }
            while let cut = Self.cut(String(full.dropFirst(said.count)), first: first) {
                let piece = String(full.dropFirst(said.count).prefix(cut))
                said += piece
                first = false
                let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    guard let out = echo.pass(clean) else { throw Echo(line: echo.line(clean)) }
                    out.forEach { gate.pass($0).forEach { cont.yield($0) } }
                }
            }
        }
        // If the length cap cut the reply mid-sentence, end at the last complete sentence.
        if let end = full.lastIndex(where: { ".!?".contains($0) }), full.distance(from: end, to: full.endIndex) > 1,
           full.distance(from: full.startIndex, to: end) >= said.count {
            full = String(full[...end])
        }
        let rest = String(full.dropFirst(said.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty {
            guard let out = echo.pass(rest) else { throw Echo(line: echo.line(rest)) }
            out.forEach { gate.pass($0).forEach { cont.yield($0) } }
        }
        echo.finish().forEach { gate.pass($0).forEach { cont.yield($0) } }
        gate.finish().forEach { cont.yield($0) }
        log.append((reply.learner, full))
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

    /// Words that should never come out of the tutor (the Qwen brains have no built-in filter), including
    /// romantic replies the coach rule (Persona.coach) sometimes loses to on the Basic brain.
    private static let blocked = /(?i)\b(fuck\w*|shit\w*|bitch\w*|cunt|dick|pussy|porn\w*|nude\w*|naked|sexy|sex|babe|sweetheart|love you|you['’]re (so )?(cute|beautiful)|you look(ed)? (absolutely |so |really )?(stunning|beautiful|gorgeous|cute|hot|pretty)|sweetie|rape\w*|nigg\w*|fag\w*|retard\w*|kill yourself|suicide method\w*|how to make (a )?bomb)\b/
    static let changeTopic = "Let's talk about something else. What did you do today?"
    static func unsafe(_ text: String) -> Bool { text.contains(blocked) }

    /// How much a spoken piece is nothing but praise of nothing in particular (every brain says these by
    /// habit, whatever the prompt says): `.always` for "Great job!" or "You're doing great, keep up the
    /// good work!", `.afterShort` for "That's great!" or "Great!" (empty after a 1-3 word answer).
    enum EmptyPraise { case always, afterShort }
    static func emptyPraise(_ piece: String) -> EmptyPraise? {
        let clauses = piece.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { !($0.isLetter || $0 == " " || $0 == "'") })
            .map { $0.split(separator: " ").joined(separator: " ") }.filter { !$0.isEmpty }
            .filter { !["sweetie", "dear", "buddy", "my friend", "girl", "man"].contains($0) }  // "Great job, sweetie!"
        guard !clauses.isEmpty else { return nil }
        let always = /^(wow |oh )?(great|good|awesome|nice|amazing) (job|work)( girl| buddy| man)?$|^(you're|you are) doing (so |really )?(great|well|amazing)$|^you did (so |really )?(great|well|amazing)$|^keep (it )?up( the (good|great) work)?$|^keep going$|^well done$/
        let short = /^(oh |wow )?(that's |that is |that sounds |sounds )?(so |really )?(great|good|awesome|amazing|wonderful|fantastic|perfect|excellent|brilliant|nice|cool)( choice| to hear( that)?)?$|^(that's |what )?an? (great|good|nice) start$/
        // Nothing but praise, with a "Great job" in it ("Great job, that's awesome!"): as empty as Great job alone.
        if clauses.allSatisfy({ $0.contains(always) || $0.contains(short) }) && clauses.contains(where: { $0.contains(always) }) { return .always }
        if clauses.allSatisfy({ $0.contains(always) || $0.contains(short) }) { return .afterShort }
        return nil
    }

    /// The most words the first spoken piece waits for when no comma or sentence end comes: 10, and 6 for the
    /// Smarter brain, where each token takes about 0.1 s (speed_budget.md 4). Later pieces: 14.
    static let firstCap = 10, smarterFirstCap = 6

    /// Where to cut the next spoken piece out of `buf`, or nil to wait for more text.
    static func cut(_ buf: String, first: Bool, firstCap: Int = Brain.firstCap) -> Int? {
        let chars = Array(buf)
        let words = { (n: Int) in String(chars[0..<n]).split(separator: " ").count }
        for (i, c) in chars.enumerated() where i + 1 < chars.count && chars[i + 1] == " " {
            if ".!?".contains(c) { return i + 1 }
            if ",;:".contains(c) && words(i + 1) >= (first ? 3 : 6) { return i + 1 }
        }
        let n = buf.split(separator: " ").count
        if n > (first ? firstCap : 14), let lastSpace = buf.lastIndex(of: " ") {
            return buf.distance(from: buf.startIndex, to: lastSpace)
        }
        return nil
    }
}
