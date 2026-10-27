import Foundation
import Observation

/// What the learner has done, in one small JSON file (Application Support/progress.json), so
/// Reset Saybol deletes it with everything else. Seconds are the learner's own speaking time
/// (voice detection), from lessons and free calls alike: the day count is about speaking, not lessons.
struct LearnerProgress: Codable, Equatable {
    var schema = 1
    var level: Level?
    var dailyGoalSeconds = 300                 // 5 min spoken a day fills the ring
    var days: [String: Double] = [:]           // "2026-09-29": seconds spoken that day
    var lessons: [String: LessonRecord] = [:]  // by lesson id; unknown ids (removed lessons) are kept
    var offers: Offers?                        // when she last offered a lesson (optional: older files lack it)
    // "What are you practising for?": optional, because synthesized Decodable ignores defaults and a
    // missing non-optional key would make every older file load as empty progress.
    var goal: String?                          // LearnerGoal raw value; nil = none (skipped, or not asked yet)
    var goalDay: String?                       // the interview or exam day as a day key; nil = no date or "I'm not sure"
    var goalAsked: Bool?                       // the Welcome goal step was shown (answered or skipped)
    var learnerName: String?                   // LearnerName.clean; nil = not given. Never leaves the phone
    var nameAsked: Bool?                       // the Welcome name step was shown (answered or skipped)

    struct LessonRecord: Codable, Equatable {
        var attempts = 0
        var completedAt: Date?                 // first completion; never cleared
        var rev = 0                            // the lesson's rev when last played
        var bestGoals = 0
        var bestSpokenSeconds = 0.0            // most spoken, not fastest (that would reward rushing)
        var lastBetter: [[String]] = []        // the last recap's said/better pairs
    }

    /// Her lesson offer at the start of a call, kept from nagging: only on the first call of the day,
    /// and after two declines in a row, none for the next 3 days (research: seamless_lessons_flow.md).
    struct Offers: Codable, Equatable {
        var lastCallDay: String?               // day key of the last call placed
        var declines = 0                       // offers declined in a row
        var pausedUntil: String?               // no offers before this day key
        var lastDeclineDay: String?            // day key of the last no (optional: older files lack it)
    }
    static let declinesToPause = 2
    static let pauseDays = 3

    /// This is the first call today (checked before `callStarted`).
    func firstCallToday(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        offers?.lastCallDay != Self.dayKey(date, calendar: calendar)
    }

    /// She offers a lesson on this call: the first call of the day, and offers aren't paused.
    func offerDue(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard firstCallToday(date, calendar: calendar) else { return false }
        guard let until = offers?.pausedUntil else { return true }
        return Self.dayKey(date, calendar: calendar) >= until
    }

    /// A later call today, with a dated goal: offer again unless they said no today or offers are paused.
    func laterOfferDue(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        let today = Self.dayKey(date, calendar: calendar)
        guard !firstCallToday(date, calendar: calendar), offers?.lastDeclineDay != today else { return false }
        return offers?.pausedUntil.map { today >= $0 } ?? true
    }

    mutating func callStarted(_ date: Date = Date(), calendar: Calendar = .current) {
        var o = offers ?? Offers()
        o.lastCallDay = Self.dayKey(date, calendar: calendar)
        offers = o
    }

    /// The learner said no (or anything but yes) to her offer.
    mutating func offerDeclined(_ date: Date = Date(), calendar: Calendar = .current) {
        var o = offers ?? Offers()
        o.declines += 1
        o.lastDeclineDay = Self.dayKey(date, calendar: calendar)
        if o.declines >= Self.declinesToPause {
            o.declines = 0
            let resume = calendar.date(byAdding: .day, value: Self.pauseDays + 1, to: calendar.startOfDay(for: date))!
            o.pausedUntil = Self.dayKey(resume, calendar: calendar)
        }
        offers = o
    }

    /// Any lesson started (offer, menu or asked for by voice): the declines start again from zero.
    mutating func offerAccepted() {
        guard offers?.declines ?? 0 > 0 || offers?.pausedUntil != nil else { return }
        offers?.declines = 0
        offers?.pausedUntil = nil
    }

    var learnerGoal: LearnerGoal? { goal.flatMap(LearnerGoal.init) }

    /// Sets or clears the goal. A goal without a date (work calls, everyday, fun) drops any day.
    mutating func setGoal(_ g: LearnerGoal?, day: Date?, calendar: Calendar = .current) {
        goal = g?.rawValue
        goalDay = (g?.hasDate == true) ? day.map { Self.dayKey($0, calendar: calendar) } : nil
        goalAsked = true
    }

    /// Whole days from today to the goal day: 3 = in three days, 0 = today, -1 = yesterday, nil = no day.
    func goalDaysLeft(_ today: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard learnerGoal?.hasDate == true, let key = goalDay, let day = Self.date(fromKey: key, calendar: calendar) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: day).day
    }

    /// The day has passed: she asks how it went on the next call, once.
    func goalFollowUpDue(_ today: Date = Date(), calendar: Calendar = .current) -> Bool { (goalDaysLeft(today, calendar: calendar) ?? 0) < 0 }

    /// After she asked: keep the goal, drop the old date (Settings takes a new one).
    mutating func goalFollowedUp() { goalDay = nil }

    /// "2026-10-09" as the start of that day; nil if it's malformed.
    static func date(fromKey key: String, calendar: Calendar = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// A day counts as spoken at one minute: a low bar, no freezes, no XP.
    static let daySeconds = 60.0

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Days with a minute spoken, ever: a count that never goes down (no streak to lose).
    var daysSpoken: Int { days.values.filter { $0 >= Self.daySeconds }.count }

    func seconds(on date: Date = Date(), calendar: Calendar = .current) -> Double {
        days[Self.dayKey(date, calendar: calendar)] ?? 0
    }

    var totalSeconds: Double { days.values.reduce(0, +) }

    var completed: Set<String> { Set(lessons.filter { $0.value.completedAt != nil }.keys) }

    mutating func addSpoken(_ seconds: Double, on date: Date = Date(), calendar: Calendar = .current) {
        guard seconds > 0 else { return }
        days[Self.dayKey(date, calendar: calendar), default: 0] += seconds
    }

    /// The lesson's conditions were met: saved right away, so a crash or hang-up afterwards keeps it.
    mutating func markCompleted(_ lesson: Lesson, goals: Int, spoken: Double, at date: Date = Date()) {
        var r = lessons[lesson.id] ?? LessonRecord()
        if r.completedAt == nil { r.completedAt = date }
        r.rev = lesson.rev
        r.bestGoals = max(r.bestGoals, goals)
        r.bestSpokenSeconds = max(r.bestSpokenSeconds, spoken)
        lessons[lesson.id] = r
    }

    /// A lesson call ended, finished or not.
    mutating func finishAttempt(_ lesson: Lesson, completed: Bool, goals: Int, spoken: Double, at date: Date = Date()) {
        var r = lessons[lesson.id] ?? LessonRecord()
        r.attempts += 1
        if completed && r.completedAt == nil { r.completedAt = date }
        r.rev = lesson.rev
        r.bestGoals = max(r.bestGoals, goals)
        r.bestSpokenSeconds = max(r.bestSpokenSeconds, spoken)
        lessons[lesson.id] = r
    }
}

/// The one-time question before the first call, "How comfortable are you speaking English?", and
/// Settings > My Level: sets `LearnerProgress.level`, which free talk uses for hints and pacing.
/// Skipping stores B1 (the default), so it's asked once; Reset clears it with the progress file.
enum SpeakingComfort: String, CaseIterable, Identifiable {
    case starting, gettingThere, comfortable
    var id: String { rawValue }

    var title: String {
        switch self {
        case .starting: "Just starting"
        case .gettingThere: "Getting there"
        case .comfortable: "Pretty comfortable"
        }
    }

    var level: Level {
        switch self {
        case .starting: .a2
        case .gettingThere: .b1
        case .comfortable: .b2
        }
    }

    /// For Settings: the stored level as one of the three answers (unset counts as B1).
    init(_ level: Level?) {
        switch level {
        case .a1?, .a2?: self = .starting
        case .b2?: self = .comfortable
        default: self = .gettingThere
        }
    }
}

/// Loads progress.json at launch and writes it after every change (a few KB, atomic writes).
@MainActor @Observable
final class ProgressStore {
    static let shared: ProgressStore = {
        #if DEBUG
        if let fixture = Fixture.current { return ProgressStore(fixture: fixture.progress) }  // never saved
        #endif
        return ProgressStore()
    }()
    private(set) var progress: LearnerProgress
    private let url: URL?

    init(url: URL? = ProgressStore.defaultURL) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            progress = (try? decoder.decode(LearnerProgress.self, from: data)) ?? LearnerProgress()
        } else {
            progress = LearnerProgress()
        }
    }

    nonisolated static var defaultURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("progress.json")
    }

    #if DEBUG
    /// A fixture's made-up progress, in memory only (no file: `save` does nothing).
    init(fixture: LearnerProgress) {
        url = nil
        progress = fixture
    }
    #endif

    func update(_ change: (inout LearnerProgress) -> Void) {
        change(&progress)
        save()
    }

    /// Reset Saybol already deleted the file; this clears the copy in memory.
    func reset() {
        progress = LearnerProgress()
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    func record(_ id: String) -> LearnerProgress.LessonRecord? { progress.lessons[id] }

    private func save() {
        guard let url else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(progress).write(to: url, options: .atomic)
        } catch {
            print("progress not saved: \(error)")
        }
    }
}

/// The start screen's "Up next" card for a returning learner (returning_start_competitors.md): their
/// goal as the heading, the next lesson below; the card starts it. nil = no card.
struct ReturnCard: Equatable {
    let title: String      // "Job interview · in 3 days", "Work calls", "Next lesson"
    let detail: String     // "Tell me about yourself · 6 min", "Try again: HR round"
    let lesson: Lesson
    let retry: Bool

    static func make(_ p: LearnerProgress, last: CallLog?, catalog: LessonCatalog,
                     today: Date = Date(), calendar: Calendar = .current) -> ReturnCard? {
        guard p.offers?.lastCallDay != nil else { return nil }                   // first visit: the Welcome sheet
        guard !p.goalFollowUpDue(today, calendar: calendar) else { return nil }  // her greeting asks how it went
        let goal = p.learnerGoal
        let days = p.goalDaysLeft(today, calendar: calendar)
        let title = goal.map { g in days.flatMap(Practice.whenShort).map { "\(g.short) · \($0)" } ?? g.short } ?? "Next lesson"
        if let id = last?.lessons.last, !p.completed.contains(id), let l = catalog.lesson(id) {
            return ReturnCard(title: title, detail: "Try again: \(l.title)", lesson: l, retry: true)
        }
        guard goal != .fun, let l = catalog.pick(completed: p.completed, goal: goal, daysLeft: days) else { return nil }
        return ReturnCard(title: title, detail: "\(l.title) · \(l.minutes) min", lesson: l, retry: false)
    }
}

/// "Say it better" after a free-talk call (competitor_lessons_improvements.md 4): a light recap when
/// the chat had enough of the learner in it, and the learner's choice about it, asked once on the
/// first one (UserDefaults, so Reset clears it). Never in the call: free talk stays uninterrupted.
enum ChatTips: String {
    case notAsked, on, off

    static let key = "tipsAfterChats"
    static let minTurns = 3
    static let minSpoken = 20.0   // seconds of the learner's own speaking (voice detection)
    /// Or this many of the learner's words (from the transcript): real calls rarely reach the seconds
    /// (practice_log: 6 turns, 5 s), so words decide (recap_feedback_quality.md P4).
    static let minWords = 25

    static func current(_ defaults: UserDefaults = .standard) -> ChatTips {
        defaults.string(forKey: key).flatMap(ChatTips.init) ?? .notAsked
    }

    /// The Settings switch: not asked yet counts as On (the recap is how it gets asked).
    var isOn: Bool { self != .off }
    /// The recap asks "Want tips after chats?" only while the learner hasn't answered.
    var asks: Bool { self == .notAsked }

    /// A free-talk recap at hang-up: tips aren't Off, no lesson ran in the call (that has its own
    /// recap, or none, as before), and the learner took enough turns and said enough (25 words, or 20 s).
    static func shows(_ pref: ChatTips, hadLesson: Bool, learnerTurns: Int, spoken: Double, learnerWords: Int = 0) -> Bool {
        pref.isOn && !hadLesson && learnerTurns >= minTurns && (learnerWords >= minWords || spoken >= minSpoken)
    }
}
