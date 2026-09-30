import Foundation
import Observation

/// What the learner has done, in one small JSON file (Application Support/progress.json), so
/// Reset Saybol deletes it with everything else. Seconds are the learner's own speaking time
/// (voice detection), from lessons and free calls alike: the streak is about speaking, not lessons.
struct LearnerProgress: Codable, Equatable {
    var schema = 1
    var level: Level?
    var dailyGoalSeconds = 300                 // 5 min spoken a day fills the ring
    var days: [String: Double] = [:]           // "2026-09-29": seconds spoken that day
    var lessons: [String: LessonRecord] = [:]  // by lesson id; unknown ids (removed lessons) are kept

    struct LessonRecord: Codable, Equatable {
        var attempts = 0
        var completedAt: Date?                 // first completion; never cleared
        var rev = 0                            // the lesson's rev when last played
        var bestGoals = 0
        var bestSpokenSeconds = 0.0            // most spoken, not fastest (that would reward rushing)
        var lastBetter: [[String]] = []        // the last recap's said/better pairs
    }

    /// A day counts toward the streak at one minute spoken: a low bar, no freezes, no XP.
    static let streakSeconds = 60.0

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Days in a row with a minute spoken, counting back from today, or from yesterday while today
    /// is still short of it (the streak isn't lost until the day is over).
    func streak(today: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: today)
        if (days[Self.dayKey(day, calendar: calendar)] ?? 0) < Self.streakSeconds {
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        var count = 0
        while (days[Self.dayKey(day, calendar: calendar)] ?? 0) >= Self.streakSeconds {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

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

/// Loads progress.json at launch and writes it after every change (a few KB, atomic writes).
@MainActor @Observable
final class ProgressStore {
    static let shared = ProgressStore()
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
