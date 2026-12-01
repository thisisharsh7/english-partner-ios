import Foundation
import Observation

/// One call, numbers only: never what the learner or she said (privacy.html "Practice log").
/// Every field is a number, a date, a catalogue lesson id or one fixed brain word; check_lessons pins
/// the key list. Research: spec_practice_log.md.
struct CallLog: Codable, Equatable {
    var date: Date
    var seconds: Double
    var spoken = 0.0
    var turns = 0
    var ownTurns = 0
    var hintsOpened = 0
    var hintVerbatim = 0
    var lessons: [String] = []      // empty = free talk
    var completed: [String] = []
    var brain = "standard"          // standard | basic | smarter
    var replies = 0
    var firstWord: Double?
    var replyAfter: Double?
    var bargeIns = 0
    var droppedTurns = 0
    /// Turns per path that answered them (`TurnRoute` raw values), plus `recapCached`: recap lines answered from
    /// the recap cache, not the model (RecapCache.swift). Her replies the brain wrote twice because they began like
    /// an earlier one (Echo retry), and hint sets a model wrote.
    var routes: [String: Int] = [:]
    var echoRetries = 0
    var hintsGenerated = 0

    init(date: Date, seconds: Double, spoken: Double = 0, turns: Int = 0, ownTurns: Int = 0, hintsOpened: Int = 0,
         hintVerbatim: Int = 0, lessons: [String] = [], completed: [String] = [], brain: String = "standard",
         replies: Int = 0, firstWord: Double? = nil, replyAfter: Double? = nil, bargeIns: Int = 0, droppedTurns: Int = 0,
         routes: [String: Int] = [:], echoRetries: Int = 0, hintsGenerated: Int = 0) {
        self.date = date
        self.seconds = seconds
        self.spoken = spoken
        self.turns = turns
        self.ownTurns = ownTurns
        self.hintsOpened = hintsOpened
        self.hintVerbatim = hintVerbatim
        self.lessons = lessons
        self.completed = completed
        self.brain = brain
        self.replies = replies
        self.firstWord = firstWord
        self.replyAfter = replyAfter
        self.bargeIns = bargeIns
        self.droppedTurns = droppedTurns
        self.routes = routes.filter { Self.routeKeys.contains($0.key) }
        self.echoRetries = echoRetries
        self.hintsGenerated = hintsGenerated
    }

    /// The recap lines the recap cache answered: the one key in `routes` that isn't a turn route.
    static let recapCached = "recapCached"
    /// The only keys `routes` keeps: fixed words, never anything the learner said.
    static let routeKeys = Set(TurnRoute.allCases.map(\.rawValue) + [recapCached])

    /// The turn counts per route, from a call's turn log.
    static func routes(_ turns: [SpokenTurn]) -> [String: Int] {
        turns.reduce(into: [:]) { $0[$1.kind.rawValue, default: 0] += 1 }
    }

    /// Synthesized Decodable throws on a missing key even with a default, so every key but `date`
    /// and `seconds` is read with a fallback: older and newer files load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(Date.self, forKey: .date)
        seconds = try c.decode(Double.self, forKey: .seconds)
        spoken = try c.decodeIfPresent(Double.self, forKey: .spoken) ?? 0
        turns = try c.decodeIfPresent(Int.self, forKey: .turns) ?? 0
        ownTurns = try c.decodeIfPresent(Int.self, forKey: .ownTurns) ?? 0
        hintsOpened = try c.decodeIfPresent(Int.self, forKey: .hintsOpened) ?? 0
        hintVerbatim = try c.decodeIfPresent(Int.self, forKey: .hintVerbatim) ?? 0
        lessons = try c.decodeIfPresent([String].self, forKey: .lessons) ?? []
        completed = try c.decodeIfPresent([String].self, forKey: .completed) ?? []
        brain = try c.decodeIfPresent(String.self, forKey: .brain) ?? "standard"
        replies = try c.decodeIfPresent(Int.self, forKey: .replies) ?? 0
        firstWord = try c.decodeIfPresent(Double.self, forKey: .firstWord)
        replyAfter = try c.decodeIfPresent(Double.self, forKey: .replyAfter)
        bargeIns = try c.decodeIfPresent(Int.self, forKey: .bargeIns) ?? 0
        droppedTurns = try c.decodeIfPresent(Int.self, forKey: .droppedTurns) ?? 0
        routes = (try c.decodeIfPresent([String: Int].self, forKey: .routes) ?? [:]).filter { Self.routeKeys.contains($0.key) }
        echoRetries = try c.decodeIfPresent(Int.self, forKey: .echoRetries) ?? 0
        hintsGenerated = try c.decodeIfPresent(Int.self, forKey: .hintsGenerated) ?? 0
    }

    static func median(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.sorted()[xs.count / 2] }
}

/// Application Support/practice_log.json: the last 200 calls, oldest first. Its own file, so a bad
/// record can never wipe progress.json.
struct PracticeLog: Codable, Equatable {
    var schema = 1
    var firstUse: Date?
    var calls: [CallLog] = []
    static let cap = 200

    init() {}

    mutating func append(_ c: CallLog) {
        if firstUse == nil { firstUse = c.date }
        calls.append(c)
        if calls.count > Self.cap { calls.removeFirst(calls.count - Self.cap) }
    }

    /// One record that doesn't decode is skipped; the others load.
    private struct Maybe: Decodable {
        let call: CallLog?
        init(from decoder: Decoder) throws { call = try? CallLog(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        firstUse = try c.decodeIfPresent(Date.self, forKey: .firstUse)
        calls = (try c.decodeIfPresent([Maybe].self, forKey: .calls) ?? []).compactMap(\.call)
    }

    /// The file's format: ISO 8601 dates, as progress.json.
    static func decode(_ data: Data) -> PracticeLog? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(PracticeLog.self, from: data)
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

/// Loads practice_log.json at launch and writes it after every call (mirrors ProgressStore).
@MainActor @Observable
final class PracticeLogStore {
    static let shared: PracticeLogStore = {
        #if DEBUG
        if let fixture = Fixture.current { return PracticeLogStore(fixture: fixture.log) }  // never saved
        #endif
        return PracticeLogStore()
    }()
    private(set) var log: PracticeLog
    private let url: URL?

    init(url: URL? = PracticeLogStore.defaultURL) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url) {
            if let loaded = PracticeLog.decode(data) {
                log = loaded
            } else {
                print("practice log unreadable, starting fresh")
                log = PracticeLog()
            }
        } else {
            log = PracticeLog()
        }
    }

    nonisolated static var defaultURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("practice_log.json")
    }

    #if DEBUG
    /// A fixture's made-up log, in memory only (no file: `save` does nothing).
    init(fixture: PracticeLog) {
        url = nil
        log = fixture
    }
    #endif

    func append(_ c: CallLog) {
        log.append(c)
        save()
    }

    /// The recap finishes after the call's record is saved: its cache hits are added to that record (by its date).
    func addRecapHits(_ n: Int, call date: Date) {
        guard n > 0, let i = log.calls.lastIndex(where: { $0.date == date }) else { return }
        log.calls[i].routes[CallLog.recapCached, default: 0] += n
        save()
    }

    /// Reset Saybol already deleted the file; this clears the copy in memory.
    func reset() {
        log = PracticeLog()
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    private func save() {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try log.encoded().write(to: url, options: .atomic)
        } catch {
            print("practice log not saved: \(error)")
        }
    }
}

/// Settings > About > Copy My Practice Stats: the plain text the learner can copy or share. Numbers,
/// settings and the iPhone model only: no transcripts, names, dates or identifiers.
struct PracticeSummary {
    /// Gathered by the view and passed in, so the text is testable.
    struct Env: Equatable {
        var version, build, model, os: String       // "1.0", "12", "iPhone17,3", "26.0.1"
        var brain: String               // the Settings choice as shown: "Standard" / "Basic" / "Smarter"
        var level: String               // "B1", or "B1 (not set)"
        var accent, patience, speed, micMode: String
        var holdToTalk: Bool
    }

    static func text(log: PracticeLog, progressDays: [String: Double], env: Env,
                     now: Date = Date(), calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let from7 = calendar.date(byAdding: .day, value: -6, to: today)!
        let from14 = calendar.date(byAdding: .day, value: -13, to: today)!
        let calls14 = log.calls.filter { $0.date >= from14 }
        let sessions14 = calls14.filter { $0.turns > 0 }
        let sessions7 = sessions14.filter { $0.date >= from7 }

        var out = ["Saybol practice stats", "App \(env.version) (\(env.build)) · \(env.model) · iOS \(env.os)"]

        var brainLine = "Brain: \(env.brain)"
        let used = [("standard", "Standard"), ("basic", "Basic"), ("smarter", "Smarter")].compactMap { key, title -> String? in
            let n = sessions14.filter { $0.brain == key }.count
            return n > 0 ? "\(n) \(title)" : nil
        }
        if used.count > 1 { brainLine += " (calls: \(used.joined(separator: ", ")))" }
        out.append(brainLine)

        let first = log.firstUse.map { calendar.startOfDay(for: $0) }
            ?? progressDays.keys.min().flatMap { dayDate($0, calendar: calendar) }
        if let first {
            let d = max(0, calendar.dateComponents([.day], from: first, to: today).day ?? 0)
            out.append("First used: " + (d == 0 ? "today" : d == 1 ? "1 day ago" : "\(d) days ago"))
        } else {
            out.append("First used: not yet")
        }

        if sessions14.isEmpty {
            out.append("No calls in the last 14 days.")
        } else {
            func days(_ s: [CallLog]) -> Int { Set(s.map { LearnerProgress.dayKey($0.date, calendar: calendar) }).count }
            out.append("Days practised: \(days(sessions7)) of the last 7, \(days(sessions14)) of the last 14")
            let silent = calls14.count - sessions14.count
            out.append("Sessions: \(sessions7.count) in the last 7 days, \(sessions14.count) in the last 14"
                       + (silent > 0 ? " (plus \(plural(silent, "call")) with no speaking)" : ""))
            let turns = sessions14.map(\.turns).sorted()[sessions14.count / 2]
            let long = CallLog.median(sessions14.map(\.seconds)) ?? 0
            let spoke = CallLog.median(sessions14.map(\.spoken)) ?? 0
            out.append("Per session (median): \(plural(turns, "turn")), \(CallRecap.clock(long)) long, you spoke \(CallRecap.clock(spoke))")
            let allTurns = sessions14.reduce(0) { $0 + $1.turns }
            let own = sessions14.reduce(0) { $0 + $1.ownTurns }
            let opened = sessions14.reduce(0) { $0 + $1.hintsOpened }
            let verbatim = sessions14.reduce(0) { $0 + $1.hintVerbatim }
            let share = Int((100 * Double(own) / Double(max(1, allTurns))).rounded())
            out.append("Own words: \(share)% of turns "
                       + (opened > 0 ? "(hints opened \(plural(opened, "time")), read word for word \(plural(verbatim, "time")))"
                                     : "(no hints opened)"))
            let started = calls14.reduce(0) { $0 + $1.lessons.count }
            let done = calls14.reduce(0) { $0 + $1.completed.count }
            out.append(started == 0 ? "Lessons: none" : "Lessons: \(started) started, \(done) completed")
            let replies = sessions14.reduce(0) { $0 + $1.replies }
            if let firstWord = CallLog.median(sessions14.compactMap(\.firstWord)), replies > 0 {
                let reply = CallLog.median(sessions14.compactMap(\.replyAfter)).map { String(format: " (reply %.1f s)", $0) } ?? ""
                out.append(String(format: "First word after you stop: median %.1f s", firstWord) + reply + " over \(plural(replies, "reply"))")
            } else {
                out.append("First word: no replies yet")
            }
            let barge = calls14.reduce(0) { $0 + $1.bargeIns }
            let dropped = calls14.reduce(0) { $0 + $1.droppedTurns }
            out.append("You interrupted her \(plural(barge, "time")); \(plural(dropped, "background voice")) ignored")
            // Which path answered the turns (calls logged since route counts began only).
            let counted = calls14.filter { !$0.routes.isEmpty }
            if !counted.isEmpty {
                let labels: [TurnRoute: String] = [.brain: "brain", .continued: "more words", .repeatAsk: "repeat",
                                                   .notUnderstood: "simpler", .speed: "speed", .englishCheck: "English check",
                                                   .ladder: "silence", .practice: "lesson", .safety: "safety",
                                                   .missed: "missed"]
                let order: [TurnRoute] = [.brain, .continued, .repeatAsk, .notUnderstood, .speed, .englishCheck, .ladder,
                                          .practice, .safety, .missed]
                let parts = order.compactMap { r -> String? in
                    let n = counted.reduce(0) { $0 + ($1.routes[r.rawValue] ?? 0) }
                    return n > 0 ? "\(labels[r]!) \(n)" : nil
                }
                let echo = counted.reduce(0) { $0 + $1.echoRetries }
                let written = counted.reduce(0) { $0 + $1.hintsGenerated }
                let cached = counted.reduce(0) { $0 + ($1.routes[CallLog.recapCached] ?? 0) }
                out.append("Turns answered by: \(parts.joined(separator: ", ")); echo retries \(echo), hint sets written \(written)"
                           + (cached > 0 ? "; recap lines already checked \(cached)" : ""))
            }
        }

        out.append("Settings: level \(env.level) · accent \(env.accent) · more time \(env.patience) · speed \(env.speed)"
                   + " · Hold to Talk \(env.holdToTalk ? "on" : "off") · mic \(env.micMode)")
        out.append("Counted on this iPhone. No transcripts or names.")
        return out.joined(separator: "\n")
    }

    private static func plural(_ n: Int, _ word: String) -> String {
        n == 1 ? "1 \(word)" : "\(n) \(word == "reply" ? "replies" : word + "s")"
    }

    /// "2026-09-28" (a progress.json day key) as that day's start.
    private static func dayDate(_ key: String, calendar: Calendar) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}
