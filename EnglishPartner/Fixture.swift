#if DEBUG
import Foundation

/// Debug-only test screens (known_good_references_for_agents.md R3): launch with `-saybolFixture <name>` and the app
/// opens one screen in a set state from made-up data, the avatar stopped on one frame, for screenshots and look checks.
/// The progress file and practice log are swapped for made-up ones in memory and the learner's UserDefaults get a
/// volatile layer on top, so nothing of the real learner is shown or written. Settings that aren't about the learner
/// (downloads, Apple Intelligence) stay real. Not compiled into Release. The names are listed in docs/STATUS.md.
enum Fixture: String, CaseIterable {
    case start                                // first visit: nothing kept yet
    case startReturning = "start-returning"   // a returning learner with the Up next card
    case recapLesson = "recap-lesson"         // Tell me about yourself done: two pairs and the rewrite
    case recapFree = "recap-free"             // free talk with two pairs
    case recapEmpty = "recap-empty"           // free talk with nothing to fix
    case coachHint = "coach-hint"             // in a call: coach mark A round Hint
    case coachMic = "coach-mic"               // in a call: coach mark B round the mic while she talks
    case coachRemembers = "coach-remembers"   // the start screen: coach mark C round the gear
    case remembered                           // What Maya Remembers with every line
    case rememberedEmpty = "remembered-empty" // What Maya Remembers with nothing kept

    static let key = "saybolFixture"

    /// The fixture this launch asked for, or nil (an unknown name is logged with the list).
    static let current: Fixture? = {
        guard let name = UserDefaults.standard.string(forKey: key) else { return nil }
        guard let fixture = Fixture(rawValue: name) else {
            print("fixture: no \(name); one of \(allCases.map(\.rawValue).joined(separator: ", "))")
            return nil
        }
        return fixture
    }()

    /// Before any view reads them: the made-up UserDefaults, in the volatile argument domain (never saved).
    func install() {
        let defaults = UserDefaults.standard
        var layer = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        layer.merge(self.defaults) { $1 }
        defaults.setVolatileDomain(layer, forName: UserDefaults.argumentDomain)
        print("fixture: \(rawValue)")
    }

    private var full: Bool { self == .startReturning || self == .remembered || self == .coachRemembers }

    /// `Data()` reads as nil for the string and number keys, which hides a real value underneath.
    private var defaults: [String: Any] {
        var d: [String: Any] = [
            "voiceId": Persona.voices[0].id, "background": "cafe", "captions": true,
            Coach.seenKey: [String](), Coach.dayKey: Data(), ChatTips.key: ChatTips.on.rawValue,
            SpeechAccent.key: Data(), Remembered.voiceKey: Data(), Remembered.samplesKey: [Double](),
            Remembered.greetingKey: Data(),
        ]
        if full {
            d[SpeechAccent.key] = SpeechAccent.indian.rawValue
            d[Remembered.voiceKey] = -38.0
            d[Remembered.samplesKey] = [-37.5, -38.2, -38.9]
            d[Remembered.greetingKey] = "Hi! Good to see you again."
        }
        return d
    }

    private static func ago(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: Date())! }

    /// The made-up progress file: empty, or a learner with a goal, a level and two lessons behind them.
    var progress: LearnerProgress {
        var p = LearnerProgress()
        guard full else { return p }
        p.learnerName = "Asha"
        p.nameAsked = true
        p.level = .b1
        p.goal = LearnerGoal.jobInterview.rawValue
        p.goalDay = LearnerProgress.dayKey(Calendar.current.date(byAdding: .day, value: 9, to: Date())!)
        p.goalAsked = true
        for n in [6, 4, 2, 1] { p.days[LearnerProgress.dayKey(Self.ago(n))] = 240 }
        p.lessons["a1-nice-to-meet-you"] = .init(attempts: 1, completedAt: Self.ago(6), bestGoals: 3, bestSpokenSeconds: 140)
        p.lessons["b1-tell-me-about-yourself"] = .init(attempts: 2, completedAt: Self.ago(2), bestGoals: 3, bestSpokenSeconds: 210)
        p.offers = .init(lastCallDay: LearnerProgress.dayKey(Self.ago(1)))
        return p
    }

    /// The made-up practice log.
    var log: PracticeLog {
        var log = PracticeLog()
        guard full else { return log }
        log.append(CallLog(date: Self.ago(6), seconds: 320, spoken: 140, turns: 11, ownTurns: 10, hintsOpened: 1,
                           lessons: ["a1-nice-to-meet-you"], completed: ["a1-nice-to-meet-you"]))
        log.append(CallLog(date: Self.ago(2), seconds: 410, spoken: 210, turns: 14, ownTurns: 14,
                           lessons: ["b1-tell-me-about-yourself"], completed: ["b1-tell-me-about-yourself"]))
        log.append(CallLog(date: Self.ago(1), seconds: 300, spoken: 150, turns: 12, ownTurns: 12))
        return log
    }

    /// The recap for the recap fixtures.
    func recap(voiceId: String, name: String) -> CallRecap? {
        let pairs = [SayBetter(said: "Last weekend I go to my cousin's wedding", better: "Last weekend I went to my cousin's wedding",
                               full: "Last weekend I go to my cousin's wedding in Jaipur, it was really fun."),
                     SayBetter(said: "In my last company I was handling a team of five peoples",
                               better: "In my last company I was handling a team of five people")]
        let talk = [CallRecap.Turn(fromLearner: false, text: "So, how was your weekend?"),
                    CallRecap.Turn(fromLearner: true, text: "Last weekend I go to my cousin's wedding in Jaipur, it was really fun."),
                    CallRecap.Turn(fromLearner: false, text: "A wedding in Jaipur! What was the best part?"),
                    CallRecap.Turn(fromLearner: true, text: "The dancing, we danced the whole night.")]
        switch self {
        case .recapLesson:
            guard let lesson = LessonCatalog.shared.lesson("b1-tell-me-about-yourself") else { return nil }
            var r = CallRecap(voiceId: voiceId, name: name, seconds: 372, spoken: 196)
            r.better = pairs
            r.upgrade = "I'm a software engineer at a small startup. Before that, I studied computer science in Pune. "
                + "Next, I want to build apps that help people learn."
            r.lesson = .init(lesson: lesson, completed: true, goalsMet: Set(lesson.goals.map(\.id)),
                             next: LessonCatalog.shared.lesson("b2-hr-round"), nextDeclined: false)
            r.transcript = talk
            r.turns = TurnTally(spoken: 9, read: 1, hinted: 1)
            r.daysSpoken = 5
            return r
        case .recapFree, .recapEmpty:
            var r = CallRecap(voiceId: voiceId, name: name, seconds: 245, spoken: 118)
            r.better = self == .recapFree ? pairs : []
            r.clearLine = self == .recapEmpty ? "The dancing, we danced the whole night." : nil
            r.transcript = talk
            r.turns = TurnTally(spoken: 7)
            r.daysSpoken = 5
            return r
        default:
            return nil
        }
    }

    /// The call so far for the coach-mark fixtures: her question, the learner's answer, her reply.
    var lines: [CallEngine.Line] {
        [CallEngine.Line(fromLearner: false, text: "Hi! So, what do you do?"),
         CallEngine.Line(fromLearner: true, text: "I am working in a software company."),
         CallEngine.Line(fromLearner: false, text: self == .coachMic
            ? "Oh nice, software! What kind of things do you build there, and what do you enjoy most about it?"
            : "Oh nice! What does a normal day look like for you?")]
    }
}
#endif
