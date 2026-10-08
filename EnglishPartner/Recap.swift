import Foundation

/// One learner turn as the recap counts it, logged by CallEngine.respond. Dropped turns (background
/// voices, fillers, backchannels) never reach it. `continued`: more words added to the learner's
/// last bubble while she was thinking; `control`: a speed command, "Is my English good?" or a
/// lesson yes/no/stop, answered with a fixed line.
struct SpokenTurn: Equatable {
    enum Route: Equatable { case brain, continued, control }
    /// Hints on that turn: not opened, opened (said in their own words or adapted), read word for word.
    enum Help: Equatable { case none, used, read }
    let route: Route
    let help: Help
}

/// Times the learner spoke (turns to her, one per bubble) and how many came from a hint read word
/// for word. Adapted counts as own words. ai_tutor_study_lessons.md 4.1.
struct TurnTally: Equatable {
    var spoken = 0
    var read = 0
    var hinted = 0  // turns with the hints opened
    var own: Int { spoken - read }

    static func count(_ turns: [SpokenTurn]) -> TurnTally {
        var t = TurnTally()
        for turn in turns where turn.route == .brain {
            t.spoken += 1
            if turn.help != .none { t.hinted += 1 }
            if turn.help == .read { t.read += 1 }
        }
        return t
    }
}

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
    /// Lines left out of the fixes because they weren't heard clearly (SayBetter.sift).
    var skipped = 0
    /// A line of the learner's that came across clearly, quoted when there's nothing to fix
    /// (SayBetter.clearLine; filled at hang-up, code only).
    var clearLine: String?
    /// nil = free talk.
    var lesson: LessonPart?
    /// Her lines and the learner's (the lesson part, or the whole free-talk call). In memory only,
    /// never saved, so the privacy page stays true.
    var transcript: [Turn] = []
    /// The lesson part's turns, or the whole free-talk call's.
    var turns = TurnTally()
    /// Days with a minute spoken, ever, after this call (never goes down).
    var daysSpoken = 0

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

    /// One line: time, own speaking, goals (lessons), and the days spoken from 2.
    var stats: String {
        var parts = [Self.clock(seconds), "you spoke \(Self.clock(spoken))"]
        if let lesson { parts.append("\(lesson.goalsMet.count) of \(lesson.lesson.goals.count) goals") }
        if daysSpoken >= 2 { parts.append("spoken on \(daysSpoken) days") }
        return parts.joined(separator: " · ")
    }

    /// Under the stats line: how often the learner spoke and how much was their own words (section 3
    /// of spec_spoken_turns_recap.md). Nil when they didn't speak to her.
    var turnsLine: String? {
        let n = turns.spoken, own = turns.own
        guard n > 0 else { return nil }
        let times = n == 1 ? "once" : "\(n) times"
        if turns.hinted == 0 { return "You spoke \(times)." }
        if own == n { return "You spoke \(times), \(n == 1 ? "in your own words" : "all in your own words")." }
        if own == 0 { return "You spoke \(times), \(n == 1 ? "from a hint" : "all from hints"). Next time, try saying it your own way." }
        return "You spoke \(times), \(own) in your own words."
    }

    /// An unfinished lesson only: the unmet goals (at most 2), the one goal list on the screen.
    var nextTime: [Lesson.Goal] {
        guard let lesson, !lesson.completed else { return [] }
        return Array(lesson.lesson.goals.filter { !lesson.goalsMet.contains($0.id) }.prefix(2))
    }

    /// When there's nothing to fix (recap_feedback_quality.md P7): what happened, then a clear line.
    var emptyLines: [String] {
        var out = [skipped > 0 ? "Some lines weren't heard clearly, so I left them out." : "No grammar fixes this time."]
        if let clearLine { out.append("This came across clearly: “\(clearLine).”") }
        return out
    }

    /// At most 2 pairs on the screen; the rest show under their line in the transcript.
    var shownPairs: [SayBetter] { Array((better ?? []).prefix(2)) }

    /// The fix for one of the learner's lines, shown under it in the transcript.
    func fix(for line: String) -> SayBetter? { better?.first { $0.line == line } }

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
