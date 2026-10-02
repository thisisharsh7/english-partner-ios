import Foundation

/// What the one recap screen after a call shows (CallRecapView), for a lesson and for free talk alike:
/// the parts that don't apply are simply absent. Pure rules (headline, stats, buttons), checked by
/// scripts/check_lessons.sh. Research notes: lesson_start_end_ux.md 4.2-4.3.
struct CallRecap: Identifiable {
    let id = UUID()
    let voiceId: String
    let name: String
    let seconds: Double
    let spoken: Double
    /// The first free-talk recap asks "Want tips after chats?" once.
    var asks = false
    /// nil while being written; empty = nothing worth fixing (never made-up pairs).
    var better: [SayBetter]?
    /// nil = free talk.
    var lesson: LessonPart?
    /// Her lines and the learner's (the lesson part, or the whole free-talk call). In memory only,
    /// never saved, so the privacy page stays true.
    var transcript: [Turn] = []
    /// What the learner said word for word from a hint.
    var hintsVerbatim: [String] = []
    /// Days in a row with a minute spoken, after this call.
    var streak = 0

    struct LessonPart {
        let lesson: Lesson
        let completed: Bool
        let goalsMet: Set<String>
        /// The lesson after this one, if any.
        let next: Lesson?
        /// The learner said no to `next` in the call (the recap doesn't offer it again).
        let nextDeclined: Bool
    }
    struct Turn: Hashable { let fromLearner: Bool; let text: String }

    enum Action: Hashable { case next(Lesson), tryAgain, done }

    /// One honest headline, from facts only (never "Great job").
    var headline: String {
        guard let lesson else { return spoken >= 60 ? "Good practice" : "Quick chat" }
        if lesson.completed { return "Lesson done" }
        return spoken >= 60 || !lesson.goalsMet.isEmpty ? "Good practice" : "Practised"
    }

    var subtitle: String {
        guard let lesson else { return "Chat with \(name)" }
        return lesson.completed ? lesson.lesson.title : "\(lesson.lesson.title) · one more go to finish"
    }

    /// One line: time, own speaking, goals (lessons), and the streak from 2 days.
    var stats: String {
        var parts = [Self.clock(seconds), "you spoke \(Self.clock(spoken))"]
        if let lesson { parts.append("\(lesson.goalsMet.count) of \(lesson.lesson.goals.count) goals") }
        if streak >= 2 { parts.append("🔥 \(streak) days") }
        return parts.joined(separator: " · ")
    }

    /// Only when true: the learner read a hint out word for word.
    var hintLine: String? { hintsVerbatim.isEmpty ? nil : "Next time, say the hint in your own words." }

    /// An unfinished lesson only: the unmet goals (at most 2), the one goal list on the screen.
    var nextTime: [Lesson.Goal] {
        guard let lesson, !lesson.completed else { return [] }
        return Array(lesson.lesson.goals.filter { !lesson.goalsMet.contains($0.id) }.prefix(2))
    }

    /// At most 2 pairs on the screen; the rest show under their line in the transcript.
    var shownPairs: [SayBetter] { Array((better ?? []).prefix(2)) }

    /// The fix for one of the learner's lines, shown under it in the transcript.
    func fix(for line: String) -> SayBetter? { better?.first { $0.said == line } }

    /// The one prominent button: Next lesson after a completed lesson (unless the learner said no to
    /// it in the call), Try again after an unfinished one, Done otherwise.
    var primary: Action {
        guard let lesson else { return .done }
        if lesson.completed {
            if let next = lesson.next, !lesson.nextDeclined { return .next(next) }
            return .done
        }
        return .tryAgain
    }

    /// Plain text buttons under it.
    var secondary: [Action] {
        guard lesson != nil else { return [] }
        switch primary {
        case .next: return [.tryAgain, .done]
        case .done: return [.tryAgain]
        case .tryAgain: return [.done]
        }
    }

    static func label(_ action: Action) -> String {
        switch action {
        case .next(let lesson): lesson.title.count <= 18 ? "Next lesson: \(lesson.title)" : "Next lesson"
        case .tryAgain: "Try again"
        case .done: "Done"
        }
    }

    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// How long the screen waits for the pairs before saying there's nothing to fix.
    static let pairsTimeout = 30.0
}

/// Her lesson offer in a call: `start` (the first call of the day), `next` (after a finished lesson),
/// `mention` (a suggestion after the learner named one) and `auto` (the lesson started by itself;
/// the chip offers to just chat). The chips are one line; her spoken line carries the title.
enum OfferKind: Equatable {
    case start, next, mention, auto

    /// Seconds the chips stay up unanswered; nil = until the learner answers (the first-call offer).
    var expiry: Double? { self == .start ? nil : 20 }

    func accept(_ lesson: Lesson) -> String? {
        switch self {
        case .start: "Start lesson"
        case .next: "Next lesson"
        case .mention: lesson.title.count <= 18 ? "Try \(lesson.title)?" : "Try this lesson?"
        case .auto: nil
        }
    }

    var decline: String? { self == .mention ? nil : "Just chat" }
}
