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
    /// Which path answered it, for the practice log's counts (`CallLog.routes`).
    var kind: TurnRoute = .brain
}

/// The path in CallEngine.respond that answered a learner turn. Fixed words only: they are the keys of
/// the practice log's `routes` counts (ai_once_replay_as_code.md R1). `repeatAsk`: her last line
/// replayed from code; `notUnderstood`: the brain's simpler line (also a second repeat request in a
/// row); `ladder`: an answer to the silence ladder's offer; `practice`: a lesson yes/no/start/stop; `missed`:
/// the learner spoke, the recogniser gave no words and she asked for it again (MissedTurn).
enum TurnRoute: String, CaseIterable, Codable {
    case safety, speed, englishCheck, ladder, practice, repeatAsk = "repeat", notUnderstood, brain, continued, missed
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

/// One note on how the learner spoke, measured from their lines in code (recap_feedback_quality.md
/// P5): restarts, then fillers, then (interview and exam lessons) answer length. Never a score or a
/// judgement word; at most one line. Pace is its own line (SpeakingPace).
enum SpeechHabits {
    struct Fillers: Equatable {
        var like = 0, um = 0, other = 0
        var total: Int { like + um + other }
    }

    static let umWords: Set<String> = ["um", "umm", "uh", "uhh", "uhm", "erm", "er", "hmm", "hm"]
    /// Words a learner repeats alone when starting over ("I I went"); other single words may be emphasis.
    static let restartWords: Set<String> = ["i", "the", "a", "an", "to", "we", "he", "she", "they", "it", "my", "is", "was",
                                            "and", "in", "of", "i'm", "i've"]

    static func restarts(_ lines: [String]) -> Int { restartList(lines).count }

    /// Each restart's repeated words as said ("I've been, I've been" gives "I've been"); fillers between
    /// them don't count.
    static func restartList(_ lines: [String]) -> [String] {
        var out: [String] = []
        for line in lines {
            let words: [(key: String, text: String)] = line.split(separator: " ").compactMap { raw in
                let text = raw.trimmingCharacters(in: CharacterSet(charactersIn: ",.?!;:\"“”"))
                let key = text.lowercased().replacingOccurrences(of: "’", with: "'")
                return key.isEmpty || umWords.contains(key) ? nil : (key, text)
            }
            var i = 0
            while i < words.count {
                var found = 0
                for n in stride(from: 5, through: 1, by: -1) where i + 2 * n <= words.count {
                    if (0..<n).allSatisfy({ words[i + $0].key == words[i + n + $0].key }) && (n > 1 || restartWords.contains(words[i].key)) {
                        found = n
                        break
                    }
                }
                if found > 0 {
                    out.append(words[i..<i + found].map(\.text).joined(separator: " "))
                    i += 2 * found
                } else {
                    i += 1
                }
            }
        }
        return out
    }

    /// um, uh, erm, hmm; "you know" and "I mean,"; and "like" right before or after a comma, or at a
    /// clause start before what/how/I/the/a/some. Not actually, basically, only or itself (Indian
    /// English and normal speech).
    static func fillers(_ lines: [String]) -> Fillers {
        var f = Fillers()
        for line in lines {
            let lower = line.lowercased().replacingOccurrences(of: "’", with: "'")
            f.other += lower.matches(of: /\byou know\b/).count + lower.matches(of: /\bi mean,/).count
            let raw = lower.split(separator: " ").map(String.init)
            let keys = raw.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",.?!;:\"“”")) }
            for (i, key) in keys.enumerated() {
                if umWords.contains(key) { f.um += 1; continue }
                guard key == "like" else { continue }
                let start = i == 0 || ",.?!;".contains(raw[i - 1].last ?? " ")
                let commaAfter = raw[i].hasSuffix(",")
                let commaBefore = i > 0 && raw[i - 1].hasSuffix(",")
                let next = i + 1 < keys.count ? keys[i + 1] : ""
                if commaAfter || commaBefore || (start && ["what", "how", "i", "the", "a", "some"].contains(next)) { f.like += 1 }
            }
        }
        return f
    }

    /// The one note, or nil. `interview`: a job interview or exam lesson (Lesson.coachesLength).
    static func note(lines: [String], interview: Bool) -> String? {
        let restarted = restartList(lines)
        if restarted.count >= 3 {
            return "You started over \(restarted.count) times, like “\(restarted[0]), \(restarted[0])”. A short pause is fine instead."
        }
        let words = lines.reduce(0) { $0 + $1.split(separator: " ").count }
        let f = fillers(lines)
        if f.total >= 5 && f.total * 100 >= 3 * words {
            if f.like >= f.um && f.like >= 3 { return "You said “like” \(f.like) times. A short pause works better." }
            if f.um > f.like && f.um >= 3 { return "You said “um” or “uh” \(f.um) times. A short pause works better." }
        }
        guard interview, !lines.isEmpty else { return nil }
        let counts = lines.map { $0.split(separator: " ").count }.sorted()
        let mid = counts.count / 2
        let median = counts.count % 2 == 1 ? Double(counts[mid]) : Double(counts[mid - 1] + counts[mid]) / 2
        if median < 8 { return "Most answers were short. In an interview, add one example." }
        if let longest = counts.last, longest >= 90 { return "Your longest answer ran \(longest) words. Try three sentences: now, before, next." }
        return nil
    }
}

/// Speaking pace for the recap (recap_feedback_quality.md P5, left out there until speaking seconds counted
/// soft syllables): the learner's words over the seconds their voice was heard (TurnGate.speakingSeconds, so
/// pauses between words and turns aren't in it), rounded to five. A number only, never "slow" or "fast":
/// the note gives no range to judge against. Nil for little speech, where one short turn swings it, and
/// for a rate nobody speaks at, which means the seconds or the words were miscounted.
enum SpeakingPace {
    static let minWords = 50
    static let minSeconds = 30.0
    static let plausible = 40...220

    static func wordsPerMinute(words: Int, seconds: Double) -> Int? {
        guard words >= minWords, seconds >= minSeconds else { return nil }
        let rate = Int((Double(words) * 60 / seconds / 5).rounded()) * 5
        return plausible.contains(rate) ? rate : nil
    }

    static func line(words: Int, seconds: Double) -> String? {
        wordsPerMinute(words: words, seconds: seconds).map { "About \($0) words a minute while you were speaking." }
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
    /// Fixes left out because the code rules and the model disagreed, or no second check confirmed a fix only
    /// the model made (LessonJudge.review; small_model_code_does_the_work.md 3.1).
    var unsure = 0
    /// A line of the learner's that came across clearly, quoted when there's nothing to fix
    /// (SayBetter.clearLine; filled at hang-up, code only).
    var clearLine: String?
    /// One note on fillers, restarts or answer length (SpeechHabits.note; filled at hang-up, code only).
    var note: String?
    /// "Try saying it like this": an interview answer rewritten now / before / next (LessonJudge.upgrade);
    /// it takes the second card's place.
    var upgrade: String?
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
        var out = [leftOut ?? "No grammar fixes this time."]
        if let clearLine { out.append("This came across clearly: “\(clearLine).”") }
        return out
    }

    /// What was left out and why, in one line: misheard lines, and lines she wasn't sure about. Nil when none.
    var leftOut: String? {
        let lines = unsure == 1 ? "1 line" : "\(unsure) lines"
        switch (skipped > 0, unsure > 0) {
        case (true, true): return "Some lines weren't heard clearly and \(unsure) I wasn't sure about, so I left them out."
        case (true, false): return "Some lines weren't heard clearly, so I left them out."
        case (false, true): return "There \(unsure == 1 ? "was" : "were") \(lines) I wasn't sure about, so I left \(unsure == 1 ? "it" : "them") out."
        case (false, false): return nil
        }
    }

    /// The learner's pace over this recap's lines and speaking time (SpeakingPace); nil for little speech.
    var paceLine: String? {
        let words = transcript.filter(\.fromLearner).reduce(0) { $0 + $1.text.split(separator: " ").count }
        return SpeakingPace.line(words: words, seconds: spoken)
    }

    /// The one line under the cards: the speaking note, else the lesson's tip, else the pace, the last two
    /// only when there's no upgrade card and no "Next time" goals (details budget: 2 cards and 1 line).
    var noteLine: String? {
        if let note { return note }
        guard upgrade == nil, nextTime.isEmpty else { return nil }
        return lesson?.lesson.tip ?? paceLine
    }

    /// At most 2 cards on the screen (pairs, or one pair and the upgrade); the rest show under their line
    /// in the transcript.
    var shownPairs: [SayBetter] { Array((better ?? []).prefix(upgrade == nil ? 2 : 1)) }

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

    /// Where opt-in feedback goes (the owner's address, as in Report This Reply).
    static let feedbackAddress = "9u.harsh@gmail.com"

    /// "How did your interview go?" (moats_when_code_is_cheap.md 6.5): a mailto under a finished interview
    /// lesson's recap only. It opens the learner's own Mail app with a subject and a blank question, nothing
    /// from the call, and nothing is sent unless they press Send, so the label stays Data Not Collected.
    var interviewFeedback: URL? {
        guard let lesson, lesson.completed, lesson.lesson.isInterview else { return nil }
        var c = URLComponents(string: "mailto:\(Self.feedbackAddress)")
        c?.queryItems = [URLQueryItem(name: "subject", value: "Saybol: how my interview went"),
                         URLQueryItem(name: "body", value: "How did your interview go? Did the practice help?\n\n")]
        return c?.url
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
