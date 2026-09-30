// Assert checks for the lesson logic that doesn't need the phone: the catalogue, keyword goals,
// the completion rule, streaks, progress save/load and the recap's "say it better" filter.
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
        let voices: Set<String> = ["af_heart", "am_michael", "bf_emma", "af_kore", "am_puck", "hf_alpha", "af_bella",
                                   "bm_george", "bf_isabella", "hf_beta", "hm_omega", "af_sarah", "af_aoede"]
        for l in lessons {
            expect((3...4).contains(l.goals.count), "\(l.id): 3-4 goals")
            expect(Set(l.goals.map(\.id)).count == l.goals.count, "\(l.id): goal ids unique")
            expect(l.goals.allSatisfy { !$0.keywords.isEmpty }, "\(l.id): every goal has keywords")
            expect(l.completion.goals >= 2 && l.completion.goals <= l.goals.count, "\(l.id): goals needed in range")
            expect(Double(l.completion.speakSeconds) >= Double(l.minutes * 60) / 4, "\(l.id): speaking floor at least a quarter")
            expect(voices.contains(l.role.voice), "\(l.id): known voice \(l.role.voice)")
            expect(!l.opener.contains("\"") && !l.closer.contains("\""), "\(l.id): no quotes in lines she speaks")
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
        expect(catalog.today(level: .a2, completed: reloaded.progress.completed)?.id == "a2-small-talk", "today's lesson skips done ones")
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

        print(failures == 0 ? "All lesson checks passed." : "\(failures) check(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
