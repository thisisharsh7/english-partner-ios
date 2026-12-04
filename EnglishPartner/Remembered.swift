import Foundation

/// Settings > What {name} Remembers (spec_what_maya_remembers.md): everything kept about the learner, as
/// plain sentences, each one changeable or removable, and Forget Everything About Me, which deletes the
/// learner's data and keeps the downloaded models. Pure apart from `forget`; checked in check_lessons.
enum Remembered {
    enum Kind: Hashable {
        case name, goal, reminder, level, accent, voice, lesson(String), better(String), days, log, recapChecked, offers, greeting
    }

    struct Line: Identifiable, Equatable {
        let kind: Kind
        let text: String
        var id: Kind { kind }
    }

    // UserDefaults keys that hold something about the learner (the rest are settings). VoiceLevel's keys
    // are spelled out because check_lessons doesn't compile TurnGate.swift.
    static let voiceKey = "voiceLevel"
    static let samplesKey = "voiceLevelSamples"
    static let tuneOfferedKey = "voiceTuneOffered"
    static let greetingKey = "lastGreeting"
    static let forgetKeys = [SpeechAccent.key, voiceKey, samplesKey, tuneOfferedKey, greetingKey, InterviewReminder.key]
    /// The learner's files in Application Support. Only these go: models/, fluidaudio/ and smart-turn/ stay.
    static let forgetFiles = ["progress.json", "practice_log.json", "recap_cache.json"]

    /// What UserDefaults holds about the learner, read by the view and passed in, so the lines are testable.
    struct Facts: Equatable {
        var accent: SpeechAccent?       // nil = never chosen
        var tunedLevel: Double?         // "Tune to My Voice", dB
        var samples = 0                 // turns the adaptive level was learnt from
        var lastGreeting: String?
        var reminderDay: String?        // the date "Remind me the day before" was turned on for

        static func current(_ d: UserDefaults = .standard) -> Facts {
            Facts(accent: d.string(forKey: SpeechAccent.key).flatMap(SpeechAccent.init),
                  tunedLevel: d.object(forKey: voiceKey) as? Double,
                  samples: (d.array(forKey: samplesKey) ?? []).count,
                  lastGreeting: d.string(forKey: greetingKey),
                  reminderDay: d.string(forKey: InterviewReminder.key))
        }
    }

    /// `checked`: the lines the recap cache holds (RecapCacheStore), shown as a count only, like the practice log.
    static func lines(_ p: LearnerProgress, log: PracticeLog, facts: Facts, name: String,
                      title: (String) -> String?, checked: Int = 0, now: Date = Date(), calendar: Calendar = .current) -> [Line] {
        let day = { (d: Date) in dayText(d, calendar: calendar) }
        var out: [Line] = []

        if let learner = p.learnerName {
            out.append(Line(kind: .name, text: "\(name) calls you \(learner)."))
        }
        if let g = p.learnerGoal {
            var s = g == .fun ? "You're practising just for fun" : "You're practising for " + lowerFirst(g.title)
            if g.hasDate, let d = p.goalDay.flatMap({ LearnerProgress.date(fromKey: $0, calendar: calendar) }) { s += " on \(day(d))" }
            out.append(Line(kind: .goal, text: s + "."))
        }
        // Only while one is still to come (InterviewReminder.swift): removing the line turns it off.
        if let fire = InterviewReminder.fireDate(agreed: facts.reminderDay, goalDay: p.goalDay, now: now, calendar: calendar) {
            out.append(Line(kind: .reminder, text: "A reminder on \(InterviewReminder.whenText(fire, calendar: calendar))."))
        }
        if let l = p.level {
            out.append(Line(kind: .level, text: "You said your English is \(comfort(SpeakingComfort(l))) (\(l.rawValue))."))
        }
        if let a = facts.accent {
            out.append(Line(kind: .accent, text: a == .automatic ? "\(name) listens for the English of your iPhone's region."
                                                                  : "\(name) listens for \(a.title) English."))
        }
        if let db = facts.tunedLevel {
            out.append(Line(kind: .voice, text: "Your voice level is tuned (\(Int(db.rounded())) dB)."))
        } else if facts.samples > 0 {
            out.append(Line(kind: .voice, text: "Your voice level was learnt from "
                            + (facts.samples == 1 ? "one of your turns." : "\(facts.samples) of your turns.")))
        }

        let records = p.lessons.map { (id: $0.key, r: $0.value, title: title($0.key) ?? "A lesson no longer in Saybol") }
            .sorted { ($0.title, $0.id) < ($1.title, $1.id) }
        for (id, r, t) in records where r.attempts > 0 || r.completedAt != nil {
            var parts: [String] = []
            if let done = r.completedAt { parts.append("finished \(day(done))") }
            if r.attempts > 0 { parts.append(r.attempts == 1 ? "tried once" : "tried \(r.attempts) times") }
            out.append(Line(kind: .lesson(id), text: "\(t): \(parts.joined(separator: ", "))."))
        }
        for (id, r, t) in records {
            guard let first = r.lastBetter.first, first.count >= 2 else { continue }
            out.append(Line(kind: .better(id), text: "Last fixes in \(t): \(r.lastBetter.count), like “\(clip(first[0]))” → “\(clip(first[1]))”."))
        }

        if p.totalSeconds > 0 {
            let time = p.totalSeconds < 30 ? "under a minute" : "\(Int((p.totalSeconds / 60).rounded())) min"
            let d = p.daysSpoken
            out.append(Line(kind: .days, text: d == 0 ? "You've spoken for \(time) so far."
                            : "You've spoken on \(d == 1 ? "1 day" : "\(d) days"), \(time) in all."))
        }
        if let since = log.firstUse ?? log.calls.first?.date, !log.calls.isEmpty {
            let n = log.calls.count
            out.append(Line(kind: .log, text: "Practice log: \(n == 1 ? "1 call" : "\(n) calls") since \(day(since)), numbers only."))
        }
        if checked > 0 {
            out.append(Line(kind: .recapChecked, text: "Recap: \(checked == 1 ? "1 line" : "\(checked) lines") already checked, so \(checked == 1 ? "it isn't" : "they aren't") checked again."))
        }
        if let o = p.offers, let last = o.lastCallDay.flatMap({ LearnerProgress.date(fromKey: $0, calendar: calendar) }) {
            var s = "Your last call was on \(day(last))."
            if let until = o.pausedUntil.flatMap({ LearnerProgress.date(fromKey: $0, calendar: calendar) }) {
                s += " Lesson offers are paused until \(day(until))."
            } else if let no = o.lastDeclineDay.flatMap({ LearnerProgress.date(fromKey: $0, calendar: calendar) }) {
                s += " You said no to a lesson on \(day(no))."
            }
            out.append(Line(kind: .offers, text: s))
        }
        if let g = facts.lastGreeting, !g.isEmpty {
            out.append(Line(kind: .greeting, text: "\(name)'s last greeting, so it isn't repeated: “\(clip(g))”"))
        }
        return out
    }

    /// Removes one line's data. The practice log and the recap cache are their own stores: the view resets them
    /// for `.log` and `.recapChecked`.
    static func remove(_ kind: Kind, from p: inout LearnerProgress, defaults: UserDefaults) {
        switch kind {
        case .name: p.learnerName = nil                      // stays asked; the line's edit can set it again
        case .goal: p.setGoal(nil, day: nil)                 // stays asked, so the Welcome question doesn't come back
        case .reminder: defaults.removeObject(forKey: InterviewReminder.key)
        case .level: p.level = nil                           // asked again before the next call
        case .accent: defaults.removeObject(forKey: SpeechAccent.key)
        case .voice: [voiceKey, samplesKey].forEach(defaults.removeObject)
        case .lesson(let id): p.lessons[id] = nil
        case .better(let id): p.lessons[id]?.lastBetter = []
        case .days: p.days = [:]
        case .log, .recapChecked: break
        case .offers: p.offers = nil
        case .greeting: defaults.removeObject(forKey: greetingKey)
        }
    }

    /// The Application Support entries Forget deletes: only the learner's files, so a model folder never goes.
    static func toForget(_ names: [String]) -> [String] { names.filter(forgetFiles.contains) }

    /// Forget Everything About Me: the learner's files and defaults keys. The stores clear their copies.
    static func forget(root: URL?, defaults: UserDefaults) {
        let fm = FileManager.default
        if let root, let names = try? fm.contentsOfDirectory(atPath: root.path) {
            for n in toForget(names) { try? fm.removeItem(at: root.appendingPathComponent(n)) }
        }
        forgetKeys.forEach(defaults.removeObject)
    }

    static func dayText(_ d: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "d MMM"
        return f.string(from: d)
    }

    private static func comfort(_ c: SpeakingComfort) -> String {
        switch c {
        case .starting: "just starting"
        case .gettingThere: "getting there"
        case .comfortable: "pretty comfortable"
        }
    }

    private static func lowerFirst(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }

    /// At most 8 words of a quoted line.
    private static func clip(_ s: String) -> String {
        let words = s.split(separator: " ")
        return words.count <= 8 ? s : words.prefix(8).joined(separator: " ") + "…"
    }
}
