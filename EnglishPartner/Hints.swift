import Foundation
import FoundationModels
import Observation

// In-call hints: "What could I say?" (research notes: in_call_hints.md). A few short replies the
// learner could say next, each with a different intent, shown least-help first: a starter, then a
// frame with a blank, then the full sentence. Canned hints are ready at once; a model-written set
// replaces them in the background when it lands. Nothing here is spoken or played: the view hands
// the chosen text to its owner (see HintsView.swift).

/// What a hint lets the learner do.
enum HintIntent: String, Sendable {
    case answer  // answer her or agree
    case detail  // add something about themselves
    case ask     // ask her back
    case repair  // keep the talk going: ask her to repeat or explain
}

/// How much of a hint is showing. Tap once for the starter, again for the frame, again for the full line.
enum HintTier: Int, Comparable, Sendable {
    case starter = 1, frame, full
    static func < (a: HintTier, b: HintTier) -> Bool { a.rawValue < b.rawValue }
}

/// The learner's level, which sets the first tier shown: A1 learners who can't fill a frame
/// aren't helped by a starter, so they start at the frame.
enum HintLevel: Int, Comparable, Sendable {
    case a1 = 1, a2, b1, b2
    static func < (a: HintLevel, b: HintLevel) -> Bool { a.rawValue < b.rawValue }

    init(cefr: String) {
        switch cefr.uppercased().prefix(2) {
        case "A1": self = .a1
        case "A2": self = .a2
        case "B2", "C1", "C2": self = .b2
        default: self = .b1
        }
    }

    var startTier: HintTier { self == .a1 ? .frame : .starter }

    /// For the model's instructions.
    var describe: String {
        switch self {
        case .a1: "a beginner who knows only very common words and the present tense"
        case .a2: "an elementary learner who uses short, simple sentences"
        case .b1: "an intermediate learner"
        case .b2: "a confident learner who still likes short replies"
        }
    }
}

struct HintOption: Identifiable, Equatable, Sendable {
    let id = UUID()
    var intent: HintIntent
    var starter: String
    var frame: String
    var full: String
    var fromLesson = false

    func text(_ tier: HintTier) -> String {
        switch tier {
        case .starter: starter
        case .frame: frame
        case .full: full
        }
    }

    /// Tiers worth a tap: a tier that shows nothing new (empty, or the same words as the one
    /// before) is skipped.
    var tiers: [HintTier] {
        var out: [HintTier] = []
        var last = ""
        for t in [HintTier.starter, .frame, .full] {
            let s = text(t).trimmingCharacters(in: .whitespaces)
            if s.isEmpty || s == last { continue }
            out.append(t)
            last = s
        }
        return out.isEmpty ? [.full] : out
    }

    /// A hint built from one sentence: the starter and frame are made in code.
    init(intent: HintIntent, full: String, frame: String? = nil, fromLesson: Bool = false) {
        self.intent = intent
        self.full = full
        self.starter = Hints.starter(from: full)
        self.frame = frame.flatMap { $0.contains("___") ? $0 : nil } ?? Hints.frame(from: full)
        self.fromLesson = fromLesson
    }

    init(intent: HintIntent, starter: String, frame: String, full: String, fromLesson: Bool = false) {
        self.intent = intent
        self.starter = starter
        self.frame = frame
        self.full = full
        self.fromLesson = fromLesson
    }
}

/// The hints for one of the learner's turns.
struct HintSet: Equatable, Sendable {
    var herLine: String
    var options: [HintOption]
    var generated: Bool  // written by the model for her line (false: canned)
}

/// How the learner's turn relates to the hints they saw.
enum HintMatch: String, Sendable { case verbatim, adapted, own }

/// One turn where the learner opened the hints, for the recap.
struct HintEvent: Sendable {
    let herLine: String
    let tierReached: HintTier
    let shown: [String]
    let matched: HintMatch
    let said: String
}

/// Which tier each chip is at. Tiers are per chip, so tapping one expands only that one and the
/// learner commits to one intent.
struct HintTiers: Equatable {
    var start: HintTier = .starter
    private var map: [UUID: HintTier] = [:]
    /// The most help seen this turn (for the recap and to spot tapping straight to the answer).
    private(set) var deepest: HintTier?

    init(start: HintTier = .starter) { self.start = start }

    func tier(for option: HintOption) -> HintTier {
        if let t = map[option.id] { return t }
        let tiers = option.tiers
        return tiers.first { $0 >= start } ?? tiers.last!
    }

    /// Show one tier more of `option` (stays at the last one). Returns the new tier.
    @discardableResult
    mutating func advance(_ option: HintOption) -> HintTier {
        let now = tier(for: option)
        let next = option.tiers.first { $0 > now } ?? now
        map[option.id] = next
        deepest = max(deepest ?? next, next)
        return next
    }

    /// The panel was opened: the start tier counts as seen.
    mutating func opened(_ options: [HintOption]) {
        for o in options { deepest = max(deepest ?? tier(for: o), tier(for: o)) }
    }

    mutating func set(_ tier: HintTier, for option: HintOption) { map[option.id] = tier }

    mutating func reset(start: HintTier) {
        self = HintTiers(start: start)
    }
}

// MARK: - Pure helpers (tested by tests/hints_check/main.swift)

enum Hints {
    /// Always on the panel: the real-world skill of keeping a conversation going.
    static let repairs: [HintOption] = [
        HintOption(intent: .repair, starter: "", frame: "", full: "Could you say that again?"),
        HintOption(intent: .repair, starter: "", frame: "", full: "Sorry, what does ___ mean?"),
    ]

    /// The text to speak for a hint: a blank is read as "that" ("Sorry, what does that mean?").
    static func speakable(_ text: String) -> String {
        text.replacingOccurrences(of: "___", with: "that")
    }

    /// The first two or three words, ending at a natural break: "I usually play cricket." -> "I usually...",
    /// "Not much, I just rest." -> "Not much, ...", "What about you?" -> "What about...?".
    static func starter(from sentence: String) -> String {
        let words = sentence.split(separator: " ").map(String.init)
        guard words.count > 1 else { return sentence }
        let limit = min(3, words.count - 1)  // never the whole sentence
        for i in 0..<limit where words[i].last.map({ ",.!?;:".contains($0) }) == true {
            return words[...i].joined(separator: " ") + " ..."
        }
        let head = words.prefix(min(2, limit)).joined(separator: " ")
        return head + (sentence.hasSuffix("?") ? "...?" : "...")
    }

    /// A frame made in code when the model or lesson didn't give one: the starter's words, a blank,
    /// and the sentence's ending ("I'd like a coffee, please." -> "I'd like ___.").
    static func frame(from sentence: String) -> String {
        let words = sentence.split(separator: " ").map(String.init)
        guard words.count > 2 else { return sentence }
        let limit = min(3, words.count - 1)
        var keep = min(2, limit)
        for i in 0..<limit where words[i].last.map({ ",.!?;:".contains($0) }) == true { keep = i + 1; break }
        let end = sentence.last.map { "?!".contains($0) ? String($0) : "." } ?? "."
        return words.prefix(keep).joined(separator: " ") + " ___" + end
    }

    /// Canned hints for her line, by its shape (a yes/no question, a wh-question, a greeting or a
    /// statement), plus the lesson goal's line first when there is one. Always available at once.
    static func canned(for herLine: String, lessonGoalHint: String? = nil, lessonGoalFrame: String? = nil) -> [HintOption] {
        var out: [HintOption] = []
        if let goal = lessonLine(lessonGoalHint) {
            out.append(HintOption(intent: .answer, full: goal, frame: lessonGoalFrame, fromLesson: true))
        }
        let line = herLine.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let lastSentence = line.split(whereSeparator: { ".!".contains($0) }).last.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? line
        let first = lastSentence.split(separator: " ").first.map { String($0).filter(\.isLetter) } ?? ""
        let yesNo: Set = ["do", "does", "did", "are", "is", "was", "were", "have", "has", "can", "could",
                          "would", "will", "shall", "should", "any", "anything"]
        var shaped: [HintOption]
        if line.range(of: #"how are you|how's your day|how is your day|how's it going|how are things|how have you been"#,
                      options: .regularExpression) != nil {
            shaped = [
                HintOption(intent: .answer, starter: "I'm good...", frame: "I'm good, thanks. I'm a bit ___.",
                           full: "I'm good, thanks. How are you?"),
                HintOption(intent: .detail, starter: "It's going...", frame: "It's going well. Today I ___.",
                           full: "It's going well. I was busy today."),
            ]
        } else if line.hasSuffix("?") && yesNo.contains(first) {
            shaped = [
                HintOption(intent: .answer, starter: "Yes, ...", frame: "Yes, I ___.", full: "Yes, I think so."),
                HintOption(intent: .detail, starter: "Not really, ...", frame: "Not really, but I ___.",
                           full: "Not really, but I'd like to."),
            ]
        } else if line.hasSuffix("?") {
            shaped = [
                HintOption(intent: .answer, starter: "I think...", frame: "I think ___.", full: "Hmm, let me think about that."),
                HintOption(intent: .detail, starter: "It depends...", frame: "It depends. Sometimes I ___.",
                           full: "It depends on the day."),
            ]
        } else {
            shaped = [
                HintOption(intent: .answer, starter: "Really?", frame: "Really? Tell me more about ___.",
                           full: "Really? Tell me more."),
                HintOption(intent: .detail, starter: "Me too! ...", frame: "Me too! I ___.", full: "Me too! I like that too."),
            ]
        }
        let ask = line.hasSuffix("?")
            ? HintOption(intent: .ask, starter: "What about...?", frame: "What about ___?", full: "What about you?")
            : HintOption(intent: .ask, starter: "Oh, why...?", frame: "Oh, why ___?", full: "Oh, why is that?")
        // In a lesson the goal line stands in for the plain answer.
        if !out.isEmpty { shaped.removeAll { $0.intent == .answer } }
        return out + shaped + [ask]
    }

    /// Her line asks one of the lesson's bank questions (Lesson.bankQuestion): its two authored hints, as the
    /// answer and the detail, then the canned ask-back. They stand in for the canned and the model's hints, so
    /// Qwen users get real ones and Apple's hint call is skipped (ai_once_replay_as_code.md R2).
    static func authored(_ question: Lesson.BankQuestion, herLine: String) -> [HintOption] {
        let mine = zip([HintIntent.answer, .detail], question.hints).map { HintOption(intent: $0, full: $1) }
        return mine + canned(for: herLine).filter { $0.intent == .ask }
    }

    /// A lesson goal's hint as a line to say ("Try: I'd like a coffee, please." -> "I'd like a coffee, please.").
    static func lessonLine(_ hint: String?) -> String? {
        guard var s = hint?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        s = s.replacing(/^(?i)(try|say|you could say)\s*:\s*/, with: "")
        s = s.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "“", with: "")
            .replacingOccurrences(of: "”", with: "")
        return s.isEmpty ? nil : s
    }

    /// A model-written line, cleaned and checked: stage directions and emoji removed, nil if unsafe,
    /// empty or too long to be a quick reply.
    static func clean(_ raw: String) -> String? {
        let s = Brain.spokenOnly(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.contains(where: \.isLetter), !Brain.unsafe(s) else { return nil }
        guard s.split(separator: " ").count <= 16 else { return nil }
        return s
    }

    /// A hint option from a model's sentence and frame, or nil if it fails the checks.
    static func option(intent: HintIntent, sentence: String, frame: String) -> HintOption? {
        guard let full = clean(sentence) else { return nil }
        let f = clean(frame.replacingOccurrences(of: "_{2,}", with: "___", options: .regularExpression))
        return HintOption(intent: intent, full: full, frame: f)
    }

    // MARK: Qwen (plain text, no grammar)

    /// Instructions and prompt for a plain-text model (the Qwen brains): two lines, each
    /// "reply | the reply with key words replaced by ___". Parse the output with `parseLines`.
    static func textPrompt(herLine: String, recentTurns: [HintTurn], level: HintLevel, lessonGoalHint: String?)
        -> (system: String, user: String) {
        let system = instructions(level: level) + "\n" + Persona.safety
        var user = context(herLine: herLine, recentTurns: recentTurns, lessonGoalHint: lessonGoalHint)
        user += "\nWrite two different replies, one per line. The first answers her; the second adds a small detail. "
        user += "Write each line as: reply | the same reply with its key words replaced by ___"
        return (system, user)
    }

    /// Lines of "reply | frame" (or just a reply) from plain model text; numbering, bullets and a
    /// thinking block are ignored. At most two, first intent answer, second detail.
    static func parseLines(_ text: String) -> [HintOption] {
        var body = text
        if let end = body.range(of: "</think>") { body = String(body[end.upperBound...]) }
        var out: [HintOption] = []
        for raw in body.split(whereSeparator: \.isNewline) {
            var line = String(raw).trimmingCharacters(in: .whitespaces)
            line = line.replacing(/^(\d+[.):]|[-*•]|[A-Za-z]{1,6}\s*:)\s*/, with: "")
            guard line.contains(where: \.isLetter) else { continue }
            let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            let intent: HintIntent = out.isEmpty ? .answer : .detail
            if let o = option(intent: intent, sentence: parts[0], frame: parts.count > 1 ? parts[1] : "") { out.append(o) }
            if out.count == 2 { break }
        }
        return out
    }

    // MARK: Shared prompt parts

    /// Short, direct, no quoted phrases (Apple's model copies them), under ~120 words.
    static func instructions(level: HintLevel) -> String {
        """
        You help an English learner who is on a voice call with a friendly tutor. Suggest \
        short replies the learner could say next, in the learner's own voice. The learner is \
        \(level.describe). Use simple, everyday words and keep each reply under ten words. Contractions \
        are fine. Don't invent names, places or facts about the learner; use general words like my city \
        or my friends. Avoid idioms and rare words. Write only the words the learner would say aloud.
        """
    }

    static func context(herLine: String, recentTurns: [HintTurn], lessonGoalHint: String?) -> String {
        var text = ""
        let earlier = recentTurns.suffix(3).filter { !$0.text.isEmpty }
        if !earlier.isEmpty {
            text += "Earlier in the call:\n"
            for t in earlier { text += (t.fromLearner ? "Learner: " : "Tutor: ") + t.text + "\n" }
        }
        text += "The tutor just said: \(herLine)\n"
        if let goal = lessonLine(lessonGoalHint) { text += "The learner is practising this: \(goal)\n" }
        return text
    }

    // MARK: Credit (fuzzy match)

    /// Small words that say nothing about which hint was used (TurnGate.stopwords plus a few).
    static let stopwords: Set<String> = [
        "i", "i'm", "you", "it", "it's", "a", "an", "the", "is", "are", "was", "to", "of", "and", "or",
        "in", "on", "at", "that", "this", "what", "so", "yes", "no", "do", "me", "my", "your", "we", "oh",
        "am", "be", "have", "has", "for", "with", "just", "really", "very", "but", "not", "too", "um", "uh",
    ]

    /// Lowercased words without punctuation, with a light stemming of -s, -ed and -ing.
    static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map { w in
            var s = String(w)
            if s.hasSuffix("ing") && s.count > 5 { s.removeLast(3) }
            else if s.hasSuffix("ed") && s.count > 4 { s.removeLast(2) }
            else if s.hasSuffix("s") && !s.hasSuffix("ss") && s.count > 3 { s.removeLast() }
            return s
        }
    }

    static func contentWords(_ text: String) -> Set<String> {
        let all = words(text)
        let content = all.filter { !stopwords.contains($0) }
        return Set(content.isEmpty ? all : content)
    }

    /// Verbatim: at least 80% of a hint's content words and fewer than 3 new ones. Adapted: 30% or
    /// more. Own: below that. The best match over all the hints counts.
    static func classify(_ learnerText: String, against hints: [String]) -> HintMatch {
        let said = contentWords(learnerText)
        var best = HintMatch.own
        for hint in hints {
            let target = contentWords(hint.replacingOccurrences(of: "___", with: " "))
            guard !target.isEmpty, !said.isEmpty else { continue }
            let coverage = Double(target.intersection(said).count) / Double(target.count)
            let extra = said.subtracting(target).count
            if coverage >= 0.8 && extra < 3 { return .verbatim }
            if coverage >= 0.3 { best = .adapted }
        }
        return best
    }

    static func classify(_ learnerText: String, against hints: [HintOption]) -> HintMatch {
        classify(learnerText, against: hints.map(\.full))
    }
}

typealias HintTurn = (fromLearner: Bool, text: String)

// MARK: - Apple Foundation Models

@Generable
struct GeneratedHint {
    @Guide(description: "What the learner could say, ten words or fewer, simple everyday words")
    var sentence: String
    @Guide(description: "The same sentence with its one or two key words replaced by ___")
    var frame: String
}

@Generable
struct GeneratedHints {
    @Guide(description: "A reply that answers the tutor or reacts to what she said")
    var answer: GeneratedHint
    @Guide(description: "A different reply that adds one small detail about the learner's day or life")
    var detail: GeneratedHint
}

// MARK: - Engine

/// Where generated hints come from.
enum HintBackend {
    /// Apple's on-device model, in its own session (never the call's: that would add turns to her
    /// history and eat her context).
    case apple
    /// Canned hints only.
    case canned
    /// A plain-text model: given (system, user), returns its text. For the Qwen brains once
    /// LlamaBrain has a way to run a side prompt without touching the call's KV cache.
    case text(@Sendable (_ system: String, _ user: String) async throws -> String)
}

/// Prepares hints for the learner's next turn and keeps the state the hint views show.
@MainActor @Observable
final class HintEngine {
    /// The hints for the current turn (canned at once, replaced by generated ones when ready).
    var hints: HintSet?
    /// The panel or ghost bubble is showing.
    private(set) var isOpen = false
    /// A model is writing hints right now.
    private(set) var isGenerating = false
    private(set) var tiers = HintTiers()
    /// Turns in this call where the learner opened the hints (for the recap).
    private(set) var hintsUsed = 0
    /// Hint sets a model wrote since launch (never reset; CallEngine counts a call's from its start).
    private(set) var generatedTotal = 0
    private(set) var events: [HintEvent] = []
    let repairs = Hints.repairs
    /// The lesson's useful phrases, shown under the hints while a lesson runs (whole, like repairs).
    var phrases: [HintOption] = []

    var backend: HintBackend
    private var level: HintLevel = .b1
    private var openedThisTurn = false
    /// The silence ladder opened the panel, not the learner (spec_silence_ladder.md 6.3).
    private(set) var autoOpened = false
    private var task: Task<Void, Never>?
    private var generation = 0
    private var nextSession: LanguageModelSession?
    private var sessionLevel: HintLevel?
    private let options = GenerationOptions(temperature: 0.5, maximumResponseTokens: 120)

    init(backend: HintBackend = .apple) {
        self.backend = backend
    }

    /// Everything shown on the panel for a turn: the options, then the repair phrases.
    var allOptions: [HintOption] { (hints?.options ?? []) + repairs }

    /// Load Apple's model ahead of the first hint (call at the start of a call). No-op for other backends.
    func warmUp(level: HintLevel) {
        self.level = level
        guard case .apple = backend, Self.appleAvailable else { return }
        if nextSession == nil || sessionLevel != level {
            let session = LanguageModelSession(instructions: Hints.instructions(level: level))
            session.prewarm()
            nextSession = session
            sessionLevel = level
        }
    }

    /// Her reply text is complete: show canned hints for it at once and start writing better ones in
    /// the background. Any earlier generation is cancelled.
    /// `authored`: the lesson bank's hints for her line (Hints.authored), shown instead of any others.
    func prepare(lastTutorLine: String, recentTurns: [HintTurn], level: HintLevel, lessonGoalHint: String? = nil,
                 authored: [HintOption]? = nil) {
        cancel()
        self.level = level
        let canned = Hints.canned(for: lastTutorLine, lessonGoalHint: lessonGoalHint)
        hints = HintSet(herLine: lastTutorLine, options: authored ?? canned, generated: false)
        tiers.reset(start: level.startTier)
        openedThisTurn = false
        isOpen = false
        autoOpened = false
        if authored != nil { return }  // the owner's hints: nothing to generate

        let line = lastTutorLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return }
        let lessonOption = canned.first { $0.fromLesson }
        generation += 1
        let myGeneration = generation
        switch backend {
        case .canned:
            return
        case .apple:
            guard Self.appleAvailable else { return }
            let session = takeSession(level: level)
            let prompt = Hints.context(herLine: line, recentTurns: recentTurns, lessonGoalHint: lessonGoalHint)
                + "Suggest two replies the learner could say next."
            isGenerating = true
            task = Task { [weak self, options] in
                var generated: [HintOption] = []
                do {
                    let r = try await session.respond(to: prompt, generating: GeneratedHints.self, options: options)
                    generated = [Hints.option(intent: .answer, sentence: r.content.answer.sentence, frame: r.content.answer.frame),
                                 Hints.option(intent: .detail, sentence: r.content.detail.sentence, frame: r.content.detail.frame)]
                        .compactMap { $0 }
                } catch {
                    // Guardrail, context or anything else: the canned hints stay. Never retry in-call.
                    if !(error is CancellationError) { print("hints: generation failed: \(error)") }
                }
                self?.finish(generated, lesson: lessonOption, generation: myGeneration)
            }
        case .text(let run):
            let (system, user) = Hints.textPrompt(herLine: line, recentTurns: recentTurns, level: level,
                                                  lessonGoalHint: lessonGoalHint)
            isGenerating = true
            task = Task { [weak self] in
                var generated: [HintOption] = []
                do { generated = Hints.parseLines(try await run(system, user)) } catch {
                    if !(error is CancellationError) { print("hints: generation failed: \(error)") }
                }
                self?.finish(generated, lesson: lessonOption, generation: myGeneration)
            }
        }
    }

    /// She was cut off mid-line: hints (and the recap's log) are about only the part the learner
    /// heard. Canned ones for it; nothing new is written while the learner is talking. Not while the
    /// panel is open (the learner is reading it).
    func herLineCut(to heard: String, lessonGoalHint: String? = nil) {
        guard !isOpen else { return }
        cancel()
        hints = HintSet(herLine: heard, options: Hints.canned(for: heard, lessonGoalHint: lessonGoalHint), generated: false)
        tiers.reset(start: level.startTier)
    }

    /// Stop writing hints (the learner started talking, or the call ended). The canned hints stay.
    func cancel() {
        task?.cancel()
        task = nil
        generation += 1
        isGenerating = false
    }

    /// A new call: forget the last call's hints and counts.
    func reset() {
        cancel()
        hints = nil
        isOpen = false
        openedThisTurn = false
        autoOpened = false
        hintsUsed = 0
        events = []
        tiers.reset(start: level.startTier)
    }

    // MARK: Panel

    /// `auto`: the silence ladder opened it; that isn't the learner asking, so it isn't counted (the
    /// recap stays honest) until they tap a chip or play a hint (`used`).
    func open(auto: Bool = false) {
        guard hints != nil else { return }
        isOpen = true
        autoOpened = auto
        if !openedThisTurn, !auto {
            openedThisTurn = true
            hintsUsed += 1
        }
        tiers.opened(hints?.options ?? [])
    }

    func close() {
        isOpen = false
        autoOpened = false
    }

    /// The learner used an automatically opened panel (a chip tap, a played hint): now it counts.
    func used() {
        guard autoOpened, !openedThisTurn else { return }
        openedThisTurn = true
        hintsUsed += 1
    }

    func toggle() { isOpen ? close() : open() }

    /// The tier `option` shows now. Repair phrases are always whole.
    func tier(for option: HintOption) -> HintTier {
        option.intent == .repair ? .full : tiers.tier(for: option)
    }

    /// The learner tapped a chip: one tier more (starter -> frame -> full).
    @discardableResult
    func advance(_ option: HintOption) -> HintTier {
        used()
        return option.intent == .repair ? .full : tiers.advance(option)
    }

    func text(for option: HintOption) -> String { option.text(tier(for: option)) }

    /// More help is one tap away on this chip.
    func canAdvance(_ option: HintOption) -> Bool {
        option.intent != .repair && tier(for: option) < (option.tiers.last ?? .full)
    }

    /// The learner's turn is done. If they opened hints this turn, returns how their words relate to
    /// what they saw and logs it for the recap; nil if they didn't. Closes the panel.
    @discardableResult
    func learnerFinished(_ text: String) -> HintMatch? {
        defer {
            isOpen = false
            openedThisTurn = false
        }
        guard openedThisTurn, let hints else { return nil }
        let shown = hints.options + phrases + repairs
        let match = Hints.classify(text, against: shown)
        events.append(HintEvent(herLine: hints.herLine, tierReached: tiers.deepest ?? tiers.start,
                                shown: shown.map(\.full), matched: match, said: text))
        return match
    }

    // MARK: Private

    static var appleAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    /// A fresh session per request (the prompt is small, and old requests mustn't pile up in its
    /// history); the prewarmed one if it's for this level.
    private func takeSession(level: HintLevel) -> LanguageModelSession {
        let session = (sessionLevel == level ? nextSession : nil)
            ?? LanguageModelSession(instructions: Hints.instructions(level: level))
        nextSession = nil
        return session
    }

    private func finish(_ generated: [HintOption], lesson: HintOption?, generation myGeneration: Int) {
        guard myGeneration == generation, !Task.isCancelled else { return }
        isGenerating = false
        task = nil
        defer { warmUp(level: level) }  // the next session loads now, after this one is done
        if !generated.isEmpty { generatedTotal += 1 }
        guard !generated.isEmpty, let current = hints else { return }
        // Don't swap under a learner reading a full sentence.
        if isOpen, current.options.contains(where: { tiers.tier(for: $0) == .full }) { return }
        var options: [HintOption] = []
        if let lesson { options.append(lesson) }
        options += generated.prefix(lesson == nil ? 2 : 1)
        // Top up with canned ones for the intents the model didn't cover (the ask-back one, at least).
        for c in current.options where !c.fromLesson && !options.contains(where: { $0.intent == c.intent }) {
            options.append(c)
        }
        let old = current.options
        hints = HintSet(herLine: current.herLine, options: Array(options.prefix(3)), generated: true)
        // A chip the learner already expanded keeps its tier under the new words.
        for o in hints!.options where !o.fromLesson {
            if let before = old.first(where: { $0.intent == o.intent && !$0.fromLesson }), isOpen {
                tiers.set(tiers.tier(for: before), for: o)
            }
        }
    }
}
