// Assert checks for the lesson logic that doesn't need the phone: the catalogue, keyword goals,
// the completion rule, streaks, progress save/load, the recap's "say it better" filter, and the
// in-call practice flow (pick order, offer rules, yes/no, spoken requests vs mentions).
// Run: scripts/check_lessons.sh

import Foundation

@main
struct CheckLessons {
    static var failures = 0

    static func expect(_ ok: Bool, _ what: String, line: Int = #line) {
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    @MainActor
    static func main() {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        guard let catalog = LessonCatalog.load(try! Data(contentsOf: url)) else { fatalError("lessons.json doesn't decode") }

        // Catalogue
        let lessons = catalog.lessons
        expect(lessons.count == 12, "12 lessons, got \(lessons.count)")
        expect(Set(lessons.map(\.id)).count == lessons.count, "lesson ids are unique")
        for l in lessons {
            expect((3...4).contains(l.goals.count), "\(l.id): 3-4 goals")
            expect(Set(l.goals.map(\.id)).count == l.goals.count, "\(l.id): goal ids unique")
            expect(l.goals.allSatisfy { !$0.keywords.isEmpty }, "\(l.id): every goal has keywords")
            expect(l.completion.goals >= 2 && l.completion.goals <= l.goals.count, "\(l.id): goals needed in range")
            expect(Double(l.completion.speakSeconds) >= Double(l.minutes * 60) / 4, "\(l.id): speaking floor at least a quarter")
            expect(!l.opener.contains("\"") && !l.closer.contains("\"") && !l.bridge.contains("\""), "\(l.id): no quotes in lines she speaks")
            expect(!(l.aliases ?? []).isEmpty, "\(l.id): aliases for spoken requests")
            expect(!l.phrases.isEmpty, "\(l.id): phrases")
        }
        expect(catalog.lesson("b2-ielts-part2")?.card?.isEmpty == false, "IELTS Part 2 has its cue card")

        // Keyword goals
        let cafe = catalog.lesson("a2-coffee-wifi")!
        func met(_ text: String, _ lesson: Lesson = cafe) -> Set<String> { Lesson.goalsMet(by: text, in: lesson.goals) }
        expect(met("What's the Wi-Fi password?") == ["wifi"], "wi-fi with a hyphen")
        expect(met("do you have wifi") == ["wifi"], "wifi as one word")
        expect(met("wi fi please").contains("wifi"), "wi fi as two words")
        expect(met("How much's that?").contains("price"), "how much's")
        expect(met("What are the prices") == ["price"], "prices (plural)")
        expect(met("Can I get a medium latte, please?") == ["order"], "order with a size")
        expect(met("I like the team here").isEmpty, "tea doesn't match team")
        expect(met("Hello, good morning").isEmpty, "a greeting meets nothing")
        let intro = catalog.lesson("a1-nice-to-meet-you")!
        expect(met("My name is Rahul and I'm from Pune. What about you?", intro) == ["name", "from", "ask"], "all three intro goals")
        expect(met("Myself Rahul", intro) == ["name"], "Indian English: myself Rahul")
        expect(!met("It is interesting", intro).contains("from"), "a lone 'i...' word isn't 'I'")
        let office = catalog.lesson("b1-office-english")!
        expect(met("Please get back to me by Friday", office).contains("reply"), "get back to me")
        expect(met("I'll be out of town next week", office).contains("away"), "out of town")
        expect(met("Can we move the meeting earlier?", office).contains("earlier"), "move earlier")
        let weekend = catalog.lesson("a2-weekend")!
        expect(met("I went to the market and it was fun. How was your weekend?", weekend) == ["did", "felt", "ask"], "weekend goals")

        // Completion rule: time (or every goal) + own speaking floor + most goals
        let c = cafe.completion  // 4 min, 80 s, 2 goals
        expect(!Lesson.isComplete(elapsed: 300, minutes: 4, spoken: 0, completion: c, goalsMet: 3, goalsTotal: 3), "silent 5 minutes: not complete")
        expect(!Lesson.isComplete(elapsed: 240, minutes: 4, spoken: 79, completion: c, goalsMet: 2, goalsTotal: 3), "just under the floor")
        expect(Lesson.isComplete(elapsed: 240, minutes: 4, spoken: 80, completion: c, goalsMet: 2, goalsTotal: 3), "time + floor + 2 of 3")
        expect(!Lesson.isComplete(elapsed: 240, minutes: 4, spoken: 120, completion: c, goalsMet: 1, goalsTotal: 3), "1 of 3 goals: practised")
        expect(!Lesson.isComplete(elapsed: 200, minutes: 4, spoken: 120, completion: c, goalsMet: 2, goalsTotal: 3), "before time with 2 of 3")
        expect(Lesson.isComplete(elapsed: 150, minutes: 4, spoken: 90, completion: c, goalsMet: 3, goalsTotal: 3), "every goal early + floor: done early")
        expect(!Lesson.isComplete(elapsed: 150, minutes: 4, spoken: 30, completion: c, goalsMet: 3, goalsTotal: 3), "every goal early, too little speaking")
        expect(abs(Lesson.ringProgress(elapsed: 120, minutes: 4, spoken: 20, speakSeconds: 80) - 0.25) < 0.001, "ring follows the slower of the two")
        expect(Lesson.ringProgress(elapsed: 999, minutes: 4, spoken: 999, speakSeconds: 80) == 1, "ring caps at 1")

        // Streak and progress
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let today = cal.date(from: DateComponents(year: 2026, month: 9, day: 29, hour: 0, minute: 30))!
        let day = { (n: Int) in cal.date(byAdding: .day, value: -n, to: today)! }
        var p = LearnerProgress()
        expect(p.streak(today: today, calendar: cal) == 0, "no streak at first")
        p.addSpoken(70, on: day(1), calendar: cal)
        p.addSpoken(65, on: day(2), calendar: cal)
        expect(p.streak(today: today, calendar: cal) == 2, "today still open: counts from yesterday")
        p.addSpoken(30, on: today, calendar: cal)
        expect(p.streak(today: today, calendar: cal) == 2, "30 s today doesn't count yet")
        p.addSpoken(40, on: today, calendar: cal)
        expect(p.streak(today: today, calendar: cal) == 3, "a minute today extends it")
        p.addSpoken(90, on: day(4), calendar: cal)
        expect(p.streak(today: today, calendar: cal) == 3, "a gap breaks it")
        let lateNight = cal.date(from: DateComponents(year: 2026, month: 9, day: 28, hour: 23, minute: 59))!
        expect(LearnerProgress.dayKey(lateNight, calendar: cal) == "2026-09-28" && LearnerProgress.dayKey(today, calendar: cal) == "2026-09-29",
               "days split at local midnight")
        expect(abs(p.totalSeconds - 295) < 0.001, "total seconds")

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("progress-check-\(UUID().uuidString).json")
        let store = ProgressStore(url: file)
        store.update { $0.finishAttempt(cafe, completed: false, goals: 1, spoken: 40) }
        store.update { $0.addSpoken(40) }
        store.update { $0.level = .a2 }
        expect(store.progress.lessons[cafe.id]?.completedAt == nil && store.progress.lessons[cafe.id]?.attempts == 1, "partial attempt")
        store.update { $0.markCompleted(cafe, goals: 3, spoken: 95) }
        store.update { $0.finishAttempt(cafe, completed: true, goals: 3, spoken: 95) }
        store.update { $0.finishAttempt(cafe, completed: false, goals: 1, spoken: 10) }
        let reloaded = ProgressStore(url: file)
        let r = reloaded.progress.lessons[cafe.id]
        expect(reloaded.progress.days == store.progress.days && reloaded.progress.lessons.keys == store.progress.lessons.keys,
               "save and load round trip")
        expect(abs((r?.completedAt ?? .distantPast).timeIntervalSince(store.progress.lessons[cafe.id]!.completedAt!)) < 1,
               "completion date saved (to the second)")
        expect(r?.attempts == 3, "attempts counted, got \(r?.attempts ?? -1)")
        expect(r?.completedAt != nil, "completion never taken away")
        expect(r?.bestGoals == 3 && r?.bestSpokenSeconds == 95, "bests kept")
        expect(reloaded.progress.level == .a2, "level saved")
        expect(reloaded.progress.completed == [cafe.id], "completed set")
        expect(catalog.pick(completed: reloaded.progress.completed)?.id == "b1-tell-me-about-yourself", "a done everyday lesson doesn't change the pick")
        reloaded.reset()
        expect(ProgressStore(url: file).progress == LearnerProgress(), "reset clears the file")

        // Say it better
        expect(SayBetter.distance("Give me one coffee.", "Can I get a coffee, please?") >= 2, "real rewrite")
        let kept = SayBetter.useful([SayBetter(said: "I am having fever", better: "I have a fever"),
                                     SayBetter(said: "It was good", better: "It was good."),
                                     SayBetter(said: "I am having fever", better: "I've got a fever")])
        expect(kept.count == 1, "rewords and repeats dropped, got \(kept.count)")
        expect(!SayBetter.isFix(said: "umm i wanna try the cake", better: "I want to try the cake."), "fillers, gonna/wanna, punctuation aren't fixes")
        expect(!SayBetter.isFix(said: "It's so cold today", better: "It is really cold today."), "contractions and tone words aren't fixes")
        expect(SayBetter.isFix(said: "I am engineer", better: "I am an engineer"), "a one-word fix counts")
        expect(!SayBetter.isFix(said: "Just coffee, thanks.", better: "I would like to order a cup of black coffee for here."), "a rewrite isn't a fix")
        // Code rules for known learner patterns: fire on the mistake, never on the correct form.
        expect(SayBetter.ruleFix("Can we prepone the meeting?") == "Can we move up the meeting?", "prepone")
        expect(SayBetter.ruleFix("I am working here since two years.") == "I have been working here for two years.", "since + duration")
        expect(SayBetter.ruleFix("My all friends came.") == "All my friends came.", "my all")
        expect(SayBetter.ruleFix("She is not knowing the answer.") == "She doesn't know the answer.", "stative -ing")
        expect(SayBetter.ruleFix("My father is having a big car.") == "My father has a big car.", "having = owning")
        for fine in ["We are having lunch now.", "I've known him since school.", "I'm staying here for two weeks.",
                     "I left early since it was late.", "My native language is Marathi.", "It's been raining since morning.",
                     "Let's discuss the plan.", "I have some doubts about this."] {
            expect(SayBetter.ruleFix(fine) == nil, "no rule fires on: \(fine)")
        }
        // Model edits that change the meaning are dropped.
        expect(!SayBetter.keepsMeaning(from: "I didn't ordered this.", to: "I ordered this."), "negation dropped")
        expect(!SayBetter.keepsMeaning(from: "Not much, just chilling at home.", to: "Just chilling at home."), "words deleted")
        expect(!SayBetter.keepsMeaning(from: "It's been raining since morning.", to: "It's been raining since dawn."), "word swapped")
        expect(!SayBetter.keepsMeaning(from: "Can we move it to three?", to: "Can we move it to three o'clock?"), "detail added")
        expect(SayBetter.keepsMeaning(from: "Yesterday I go to the mall.", to: "Yesterday I went to the mall."), "irregular past kept")
        expect(SayBetter.keepsMeaning(from: "I am engineer.", to: "I am an engineer."), "article added kept")
        let parsed = SayBetter.numbered("1. OK\n2. I'm from Pune.\n**3.** Fixed: What do you do?\n4) ok", ["Hello there friend", "I am coming from Pune", "What is your work?", "Fine thank you"])
        expect(parsed == [SayBetter(said: "I am coming from Pune", better: "I'm from Pune."),
                          SayBetter(said: "What is your work?", better: "What do you do?")], "Qwen format parsed: \(parsed)")

        // Practice order: interview lessons first, then the next unfinished one.
        let ordered = catalog.ordered.map(\.id)
        expect(Array(ordered.prefix(2)) == ["b1-tell-me-about-yourself", "b2-hr-round"], "interviews first: \(ordered.prefix(3))")
        expect(ordered.count == lessons.count && Set(ordered) == Set(lessons.map(\.id)), "order keeps every lesson once")
        expect(ordered[2] == "a1-nice-to-meet-you", "then the rest in file order")
        expect(catalog.pick(completed: [])?.id == "b1-tell-me-about-yourself", "first pick: Tell me about yourself")
        expect(catalog.pick(completed: ["b1-tell-me-about-yourself"])?.id == "b2-hr-round", "then HR round")
        expect(catalog.pick(completed: ["b1-tell-me-about-yourself", "b2-hr-round"])?.id == "a1-nice-to-meet-you", "then the everyday ones")
        expect(catalog.pick(completed: Set(ordered))?.id == "b1-tell-me-about-yourself", "everything done: start again")
        var tried = LearnerProgress()
        tried.finishAttempt(catalog.lesson("b1-tell-me-about-yourself")!, completed: false, goals: 1, spoken: 30)
        expect(catalog.pick(completed: tried.completed)?.id == "b1-tell-me-about-yourself", "an unfinished attempt is offered again")
        expect(catalog.next(after: "b1-tell-me-about-yourself", completed: ["b1-tell-me-about-yourself"])?.id == "b2-hr-round", "next after the first")
        expect(catalog.next(after: "b2-hr-round", completed: [])?.id == "b1-tell-me-about-yourself", "next: an earlier unfinished one")
        expect(catalog.next(after: "b1-office-english", completed: Set(ordered))?.id == "b1-tell-me-about-yourself", "all done: wraps around")
        expect(catalog.lesson("b1-tell-me-about-yourself")!.bridge == "Great, I'll be the job interviewer and you're the candidate for a junior role.",
               "bridge from the role: \(catalog.lesson("b1-tell-me-about-yourself")!.bridge)")
        expect(catalog.lesson("a2-weekend")!.bridge.hasPrefix("Great, let's pretend"), "a lesson's own bridge")

        // Offer rules: first call of the day only; two declines in a row pause offers for 3 days.
        let d = { (n: Int) in cal.date(byAdding: .day, value: n, to: today)! }
        var o = LearnerProgress()
        expect(o.offerDue(d(0), calendar: cal) && o.firstCallToday(d(0), calendar: cal), "first call ever: offer")
        o.callStarted(d(0), calendar: cal)
        expect(!o.offerDue(d(0), calendar: cal) && !o.firstCallToday(d(0), calendar: cal), "second call today: no offer")
        let tonight = cal.date(bySettingHour: 23, minute: 50, second: 0, of: d(0))!
        expect(!o.offerDue(tonight, calendar: cal), "later the same day: no offer")
        expect(o.offerDue(d(1), calendar: cal), "next day: offer")
        o.offerDeclined(d(1), calendar: cal)
        o.callStarted(d(1), calendar: cal)
        expect(o.offerDue(d(2), calendar: cal), "one decline: still offered the next day")
        o.offerDeclined(d(2), calendar: cal)
        o.callStarted(d(2), calendar: cal)
        for n in 3...5 { expect(!o.offerDue(d(n), calendar: cal), "two declines in a row: no offer on day +\(n - 2)") }
        expect(o.offerDue(d(6), calendar: cal), "offers come back after 3 days")
        var a = LearnerProgress()
        a.offerDeclined(d(0), calendar: cal)
        a.offerAccepted()
        a.offerDeclined(d(1), calendar: cal)
        expect(a.offerDue(d(2), calendar: cal), "a yes in between: declines start from zero")
        a.offerDeclined(d(2), calendar: cal)
        a.offerAccepted()
        expect(a.offerDue(d(3), calendar: cal), "a lesson picked from the menu ends the pause")
        let old = #"{"schema":1,"dailyGoalSeconds":300,"days":{"2026-09-28":90},"lessons":{}}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let upgraded = try? decoder.decode(LearnerProgress.self, from: Data(old.utf8))
        expect(upgraded?.days["2026-09-28"] == 90 && upgraded?.offerDue(today, calendar: cal) == true,
               "a progress file from before offers still loads")

        // Her offer: yes, no, or anything else (talk, which goes to the brain).
        let yes = ["yes", "Yeah sure", "OK", "okay let's do it", "Sure, why not.", "haan", "Haan chalo", "theek hai",
                   "Let's go", "yes please", "ok let's practise", "No problem, let's do it", "Alright", "yup"]
        for line in yes { expect(Practice.answer(line) == .yes, "yes: \(line) -> \(Practice.answer(line))") }
        let no = ["no", "No thanks", "Not now", "let's just chat", "nahi", "maybe later", "No, I'd rather talk about cricket",
                  "not today", "just chat please"]
        for line in no { expect(Practice.answer(line) == .no, "no: \(line) -> \(Practice.answer(line))") }
        let other = ["I'm fine, how are you?", "What's your name?", "Yes I went to college today and it was really tiring",
                     "I'm good thank you", "Hello Maya", "hmm what do you mean"]
        for line in other { expect(Practice.answer(line) == .other, "talk: \(line) -> \(Practice.answer(line))") }
        expect(Practice.isBareNo("No thanks") && Practice.isBareNo("let's just chat"), "a bare no")
        expect(!Practice.isBareNo("No, I'd rather talk about cricket") && !Practice.isBareNo("yes"), "not a bare no")

        // Spoken requests switch; a mention only suggests.
        let all = catalog.ordered
        func asked(_ line: String, _ done: Set<String> = []) -> String? { Practice.request(line, in: all, completed: done)?.id }
        func named(_ line: String, _ done: Set<String> = []) -> String? { Practice.mention(line, in: all, completed: done)?.id }
        let requests: [(String, String)] = [
            ("let's practise an HR round", "b2-hr-round"),
            ("Can we practice the HR interview?", "b2-hr-round"),
            ("I want to prepare for my job interview", "b1-tell-me-about-yourself"),
            ("let's do a mock interview", "b1-tell-me-about-yourself"),
            ("can we do IELTS part 2", "b2-ielts-part2"),
            ("help me prepare for IELTS", "b1-ielts-part1"),
            ("let's practise ordering coffee", "a2-coffee-wifi"),
            ("I want to practise airport check-in", "a2-airport-checkin"),
            ("let's practise tell me about yourself", "b1-tell-me-about-yourself"),
            ("can we role play a complaint", "b1-complaint"),
        ]
        for (line, id) in requests { expect(asked(line) == id, "request: \(line) -> \(asked(line) ?? "nil")") }
        expect(asked("let's practise an interview", ["b1-tell-me-about-yourself"]) == "b2-hr-round",
               "a generic interview request: the next unfinished interview lesson")
        let notRequests = ["I have an interview tomorrow", "I had a mock interview yesterday", "let's do coffee sometime",
                           "I have cricket practice today", "my HR called me", "I went to the airport", "what should we talk about",
                           "let's practise", "I'm nervous about IELTS"]
        for line in notRequests { expect(asked(line) == nil, "not a request: \(line) -> \(asked(line) ?? "nil")") }
        expect(named("I have an interview tomorrow") == "b1-tell-me-about-yourself", "a mention suggests Tell me about yourself")
        expect(named("I'm nervous about IELTS") == "b1-ielts-part1", "an exam mention")
        expect(named("my HR called me") == "b2-hr-round", "HR mention")
        expect(named("I love coffee") == nil && named("the weekend was fun") == nil, "everyday words suggest nothing")
        expect(named("let's practise an HR round") == nil, "a request isn't also a mention")
        expect(named("I had a mock interview yesterday") == "b1-tell-me-about-yourself", "a past mock interview: only a suggestion")

        // Leaving a lesson by voice.
        for line in ["stop the practice", "Can we stop the practice?", "let's just chat", "OK let's stop", "stop the interview please"] {
            expect(Practice.wantsStop(line), "stop: \(line)")
        }
        for line in ["I stopped working last year", "I want to chat with my manager", "the bus stop is near my house"] {
            expect(!Practice.wantsStop(line), "not a stop: \(line)")
        }

        print(failures == 0 ? "All lesson checks passed." : "\(failures) check(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
