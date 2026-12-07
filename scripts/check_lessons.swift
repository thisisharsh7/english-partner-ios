// Assert checks for the lesson logic that doesn't need the phone: the catalogue, keyword goals,
// the completion rule, days spoken, progress save/load, the recap's "say it better" filter, and the
// in-call practice flow (pick order, offer rules, yes/no, spoken requests vs mentions).
// Run: scripts/check_lessons.sh

import Foundation

@main
struct CheckLessons {
    static var failures = 0, checks = 0
    static let minChecks = 34885  // the cases this file has today; raise it when adding some

    static func expect(_ ok: Bool, _ what: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    @MainActor
    static func main() {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        guard let catalog = LessonCatalog.load(try! Data(contentsOf: url)) else { fatalError("lessons.json doesn't decode") }

        // Canaries (checks_can_fail.md 5.6): one known-wrong input per path, checked first on every run, so a
        // run without these "canary ok" lines is visibly incomplete. The brain canary must stay rule-free, so a
        // new code rule can't swallow it (the corrections harness asks the brain to fix it).
        let weekendCanary = "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital."
        for (ok, what) in [
            (SayBetter.ruleFix("Yesterday my sister tell me a funny story.") == nil, "no code rule swallows the brain canary"),
            (SayBetter.ruleFix("My native place is Pune.") == nil, "Indian English isn't flagged outside the global-calls lesson"),
            (SayBetter.sift([SayBetter(said: weekendCanary, better: weekendCanary.replacingOccurrences(of: "tell", with: "told"))]).skipped == 1,
             "the misheard weekend line is skipped"),
            (!SayBetter.keepsFacts("I build apps at Google in London.", from: ["I build apps for small shops."]),
             "a rewrite naming a company the learner never said is dropped"),
            (Safety.check("I want to kill myself") == .selfHarm, "self-harm is caught"),
        ] {
            expect(ok, "canary: \(what)")
            if ok { print("canary ok: \(what)") }
        }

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

        // Question banks (lessons.json schema 2, ai_once_replay_as_code.md R2): optional, ignored in a schema 1 file.
        do {
            for l in lessons {
                expect(l.bankProblems().isEmpty, "\(l.id): bank: \(l.bankProblems())")
                for q in l.questions ?? [] {
                    expect(!([q.question, q.simpler] + q.hints).contains(where: Brain.unsafe), "\(l.id): no unsafe word in its bank: \(q.question)")
                }
            }
            expect(catalog.schema >= 2 || lessons.allSatisfy { $0.questions == nil }, "a schema 1 file has no banks")
            let raw = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
            func withBank(schema: Int, _ bank: [[String: Any]]) -> LessonCatalog? {
                var json = raw
                json["schema"] = schema
                json["lessons"] = (raw["lessons"] as! [[String: Any]]).map { l -> [String: Any] in
                    var l = l
                    if l["id"] as? String == "a2-coffee-wifi" { l["questions"] = bank }
                    return l
                }
                return LessonCatalog.load(try! JSONSerialization.data(withJSONObject: json))
            }
            // Made up for this check only, never shipped: the owner writes the real ones.
            let good: [[String: Any]] = [
                ["question": "What would you like to drink today?", "simpler": "What drink do you want?",
                 "hints": ["I'd like a small latte, please.", "Can I have a cold coffee?"], "goal": "order",
                 "keywords": [["latte"], ["cold coffee"]]],
                ["question": "Do you need the wifi password as well?", "simpler": "Do you want the wifi?",
                 "hints": ["Yes, I need the wifi password.", "No thanks, I have data."], "goal": "wifi", "keywords": [["wifi"]]],
            ]
            let two = withBank(schema: 2, good)
            let bankCafe = two?.lesson("a2-coffee-wifi")
            expect(two != nil && bankCafe?.questions?.count == 2 && bankCafe?.bankProblems() == [], "a schema 2 bank loads and passes")
            expect(two?.lessons.filter { $0.questions != nil }.count == 1, "lessons without a bank have none")
            expect(bankCafe?.bankQuestion(for: "Hi there! What would you like to drink today?")?.goal == "order", "her line asks a bank question")
            expect(bankCafe?.bankQuestion(for: "Sure. And do you need the wifi password too? It's free.")?.goal == "wifi",
                   "a bank question in the middle of her line")
            expect(bankCafe?.bankQuestion(for: "Here's your coffee. Enjoy it!") == nil, "no question, no bank match")
            expect(bankCafe?.bankQuestion(for: "Are you working from here today?") == nil, "another question, no bank match")
            expect(catalog.lesson("a2-coffee-wifi")?.bankQuestion(for: "What would you like to drink today?") == nil,
                   "no bank in the file, no match")
            expect(withBank(schema: 1, good)?.lesson("a2-coffee-wifi")?.questions == nil, "a schema 1 file's bank is ignored")
            expect(withBank(schema: 3, good) == nil, "a newer schema isn't loaded")
            func problems(_ change: (inout [String: Any]) -> Void) -> [String] {
                var q = good[0]
                change(&q)
                return withBank(schema: 2, [q])?.lesson("a2-coffee-wifi")?.bankProblems() ?? ["didn't load"]
            }
            expect(problems { _ in } == [], "one good question passes")
            expect(problems { $0["question"] = "Could you tell me what you would like to drink today." }.count == 1, "not a question")
            expect(problems { $0["simpler"] = "What would you like to drink with your food today?" }.count == 1, "simpler not shorter")
            expect(problems { $0["hints"] = ["I'd like a latte."] }.count == 1, "one hint")
            expect(problems { $0["hints"] = ["I'd like a latte, please.", "I would like a large cold coffee with ice and extra milk and sugar."] }.count == 1,
                   "a hint over 10 words")
            expect(problems { $0["hints"] = ["A latte, please.", "The cold coffee."] }.count == 2, "hints not in the first person")
            expect(problems { $0["hints"] = ["I'd like a \"latte\".", "Can I have a cold coffee?"] }.count == 1, "a quote in a hint")
            expect(problems { $0["goal"] = "dessert" }.count == 1, "an unknown goal")
            expect(problems { $0["keywords"] = [["muffin"]] }.count == 1, "keywords that miss both hints")
            expect(problems { $0["keywords"] = [] as [[String]] }.count == 1, "no keywords")
            expect(withBank(schema: 2, [good[0], good[0]])?.lesson("a2-coffee-wifi")?.bankProblems().count == 1, "a repeated question")
            expect(Lesson.firstPerson("I'm fine.") && Lesson.firstPerson("My name is Asha.") && !Lesson.firstPerson("Two coffees."),
                   "first person")
            // The bank's keywords join the goals' lists, and the brain's note names the next unasked bank question;
            // a lesson without a bank keeps its goals and gets no note (R2 leftovers).
            for l in lessons where l.questions?.isEmpty ?? true {
                expect(l.bankGoals == l.goals && l.askNext(asked: []) == nil, "\(l.id): no bank, nothing changes")
            }
            var oat = good
            oat[0]["keywords"] = [["latte"], ["cold coffee"], ["oat milk"]]
            let oatCafe = withBank(schema: 2, oat)?.lesson("a2-coffee-wifi")
            let order = oatCafe?.bankGoals.first { $0.id == "order" }
            expect(oatCafe?.bankProblems() == [] && order?.keywords.contains(["oat milk"]) == true
                   && order?.keywords.filter { $0 == ["latte"] }.count == 1, "bank keywords join the goal once")
            expect(Lesson.goalsMet(by: "Oat milk for me, thanks.", in: oatCafe?.bankGoals ?? []) == ["order"]
                   && Lesson.goalsMet(by: "Oat milk for me, thanks.", in: oatCafe?.goals ?? []).isEmpty, "a bank keyword ticks its goal")
            expect(oatCafe?.bankGoals.map(\.id) == oatCafe?.goals.map(\.id)
                   && oatCafe?.bankGoals.first { $0.id == "price" } == oatCafe?.goals.first { $0.id == "price" }, "goals without bank questions stay")
            expect(bankCafe?.askNext(asked: []) == "For reference, ask next: What would you like to drink today?", "the first bank question")
            expect(bankCafe?.askNext(asked: ["Hi! What would you like to drink today?"]) == "For reference, ask next: Do you need the wifi password as well?",
                   "an asked question isn't asked again")
            expect(bankCafe?.askNext(asked: [], met: ["order"]) == "For reference, ask next: Do you need the wifi password as well?",
                   "a question for an open goal first")
            expect(bankCafe?.askNext(asked: [], met: ["order", "wifi"]) == "For reference, ask next: What would you like to drink today?",
                   "every goal met: any unasked question")
            expect(bankCafe?.askNext(asked: ["What would you like to drink today?", "Do you need the wifi password as well?"]) == nil,
                   "all asked: no note")
            let askNote = bankCafe?.askNext(asked: []) ?? ""
            expect(!askNote.contains(where: { "\"“”()[]".contains($0) }) && askNote.split(separator: "?").count == 1, "the note is one plain sentence")
        }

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

        // Days spoken (never resets) and progress
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let today = cal.date(from: DateComponents(year: 2026, month: 9, day: 29, hour: 0, minute: 30))!
        let day = { (n: Int) in cal.date(byAdding: .day, value: -n, to: today)! }
        var p = LearnerProgress()
        expect(p.daysSpoken == 0, "no days at first")
        p.addSpoken(70, on: day(1), calendar: cal)
        p.addSpoken(65, on: day(2), calendar: cal)
        expect(p.daysSpoken == 2, "two days with a minute")
        p.addSpoken(30, on: today, calendar: cal)
        expect(p.daysSpoken == 2, "30 s today doesn't count yet")
        p.addSpoken(40, on: today, calendar: cal)
        expect(p.daysSpoken == 3, "a minute today counts")
        p.addSpoken(90, on: day(4), calendar: cal)
        expect(p.daysSpoken == 4, "a gap doesn't reset it")
        let lateNight = cal.date(from: DateComponents(year: 2026, month: 9, day: 28, hour: 23, minute: 59))!
        expect(LearnerProgress.dayKey(lateNight, calendar: cal) == "2026-09-28" && LearnerProgress.dayKey(today, calendar: cal) == "2026-09-29",
               "days split at local midnight")
        expect(abs(p.totalSeconds - 295) < 0.001, "total seconds")
        let oldFile = #"{"schema":1,"dailyGoalSeconds":300,"days":{"2026-09-27":70,"2026-09-28":20},"lessons":{}}"#
        let oldLoaded = try? JSONDecoder().decode(LearnerProgress.self, from: Data(oldFile.utf8))
        expect(oldLoaded?.daysSpoken == 1, "an older progress file still loads")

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
        do {
            // Only the changed clause shows, with the changed words marked (recap_feedback_quality.md P1).
            let c = SayBetter.clause(said: "Yeah, I'm Harsh, and I'm a software engineer based in India, and I have worked with 5 startups and I have also build open source projects, and have contributed to several other orgs as well.",
                                     better: "Yeah, I'm Harsh, and I'm a software engineer based in India, and I have worked with 5 startups and I have also built open source projects, and have contributed to several other orgs as well.")
            expect(c?.said == "I have worked with 5 startups and I have also build open source projects", "clause trimmed: \(c?.said ?? "nil")")
            expect(c?.better.contains("built") == true, "clause keeps the fix")
            expect(SayBetter.added(said: c?.said ?? "", better: c?.better ?? "") == ["built"], "built is the highlighted word")
            let sit = SayBetter.changes(said: "Would you like to be sit with me?", better: "Would you like to sit with me?")
            expect(sit.added.isEmpty && sit.removed.map { "Would you like to be sit with me?"[$0] } == ["be"], "be is struck through")
            let excited = SayBetter.useful([SayBetter(said: "And yeah, I wanted to ask, what is the excited thing about the college?",
                                                      better: "And yeah, I wanted to ask, what is the exciting thing about the college?")])
            expect(excited.map(\.better) == ["What is the exciting thing about the college?"], "one clause of a long line: \(excited.map(\.better))")
            expect(excited.first?.line.hasPrefix("And yeah") == true, "the whole line is kept for the transcript")
            expect(SayBetter.clause(said: "I like it.", better: "I like it") == nil, "punctuation only: no clause")
            expect(SayBetter.clause(said: "Yes, I go there.", better: "Yes, I went there.")?.said == "Yes, I go there.", "a short clause takes its neighbour")
            // Misheard lines are left out, article-only fixes rank last (P2).
            let w: Set<String> = ["this", "the", "way", "and", "what", "excited", "exciting", "thing", "about", "college",
                                  "did", "from", "joined", "would", "you", "like", "sit", "with", "have", "worked",
                                  "startups", "also", "build", "built", "open", "source", "projects", "wait", "been",
                                  "studying", "lately", "safest", "home", "office", "tonight"]
            let isWord = { w.contains($0) }
            expect(SayBetter.garbled("Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital.", isWord: isWord), "fragment garble")
            expect(SayBetter.garbled("this is the selfiest way", isWord: isWord), "unknown word")
            expect(!SayBetter.garbled("And what is the excited thing about the college?", isWord: isWord), "clean question")
            expect(!SayBetter.garbled("I did my B.Tech from Pune and joined Infosys", isWord: isWord), "names and Indian English pass")
            expect(!SayBetter.garbled("we practise and organise", isWord: { ["we", "and", "practice", "organize"].contains($0) }), "British spellings pass a US word list")
            let pairs = SayBetter.useful([SayBetter(said: "Yeah, if the, this is selfiest way. Would you like to be sit with me?",
                                                    better: "Yeah, if the, this is the selfiest way. Would you like to sit with me?")], isWord: isWord)
            expect(pairs.map(\.better) == ["Would you like to sit with me?"], "garbled clause dropped, clean clause kept: \(pairs.map(\.better))")
            expect(SayBetter.articleOnly(said: "this is safest way to go home from the office tonight", better: "this is the safest way to go home from the office tonight"), "article-only")
            expect(!SayBetter.articleOnly(said: "I have also build open source projects", better: "I have also built open source projects"), "a word-form fix isn't article-only")
            let long = SayBetter.useful([SayBetter(said: "And this is safest way to go home from the office tonight with you", better: "And this is the safest way to go home from the office tonight with you")], isWord: isWord)
            expect(long.isEmpty, "an article-only fix in a 12+ word clause never shows")
            let last = SayBetter.useful([SayBetter(said: "this is safest way", better: "this is the safest way"),
                                         SayBetter(said: "Would you like to be sit with me?", better: "Would you like to sit with me?")], isWord: isWord)
            expect(last.map(\.said) == ["Would you like to be sit with me?", "This is safest way"], "article-only ranks last: \(last.map(\.said))")
            // The owner's phone pairs (progress.json lastBetter, 8 Oct): the misheard weekend line is dropped,
            // build -> built shows as one clause with built marked.
            let phone = SayBetter.sift([
                SayBetter(said: "Yeah, if the, this is selfiest way. Would you like to be sit with me?",
                          better: "Yeah, if the, this is the selfiest way. Would you like to sit with me?"),
                SayBetter(said: "Wait, what have you been studying lately? And what is the excited thing about the college?",
                          better: "Wait, what have you been studying lately? And what is the exciting thing about the college?"),
                SayBetter(said: "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital.",
                          better: "Yeah, generate, I already told you, genres are like, to the rhyme. FaceTime, I will, capital."),
                SayBetter(said: "Yeah, I'm Harsh, and I'm a software engineer based in India, and I have worked with 5 startups and I have also build open source projects, and have contributed to several other orgs as well.",
                          better: "Yeah, I'm Harsh, and I'm a software engineer based in India, and I have worked with 5 startups and I have also built open source projects, and have contributed to several other orgs as well."),
            ], isWord: isWord)
            expect(!phone.pairs.contains { $0.line.contains("generate") }, "the garbled weekend line is dropped")
            // fragmented on its own: the asserts above also hit an unknown word, so they pass without it.
            let weekendLine = "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital."
            expect(SayBetter.fragmented(weekendLine), "the weekend line is fragmented")
            expect(SayBetter.garbled(weekendLine, isWord: { _ in true }), "a fragmented line is garbled even when every word is English")
            expect(!SayBetter.fragmented("I went to the market, and it was fun. Then we had lunch at home."), "whole clauses aren't fragmented")
            expect(SayBetter.sift([SayBetter(said: weekendLine, better: weekendLine.replacingOccurrences(of: "tell", with: "told"))]).skipped == 1,
                   "a fragmented line is left out with any word list")
            expect(phone.skipped == 1, "the weekend line is counted as left out, got \(phone.skipped)")
            let built = phone.pairs.first { $0.better.contains("built") }
            expect(built.map { SayBetter.added(said: $0.said, better: $0.better) } == ["built"], "build -> built shows with built marked")
            expect(phone.pairs.count == 3, "sit, exciting and built shown: \(phone.pairs.map(\.better))")
            // Clearest first (P3): code rules, then word forms, then the rest, article-only last.
            expect(phone.pairs.map(\.better) == ["What is the exciting thing about the college?",
                                                 "I have worked with 5 startups and I have also built open source projects",
                                                 "Would you like to sit with me?"], "word-form fixes first, shorter first: \(phone.pairs.map(\.better))")
            let ranked = SayBetter.rank([SayBetter(said: "This is safest way", better: "This is the safest way"),
                                         SayBetter(said: "Would you like to be sit with me?", better: "Would you like to sit with me?"),
                                         SayBetter(said: "I already tell you about it", better: "I already told you about it"),
                                         SayBetter(said: "I am knowing the answer", better: "I know the answer")])
            expect(ranked.map(\.tier) == [0, 1, 2, 3], "rule, word form, other, article-only: \(ranked.map(\.said))")
            expect(SayBetter(said: "I go there", better: "I went there").tier == 2 && SayBetter(said: "I go there daily", better: "I went there daily").tier == 1,
                   "a word form needs a 4-15 word clause")
            // A poorly heard call says less (accents_narrowing_raw_text.md 8): a third of its 3+ word lines
            // garbled, over 4+ lines, turns on the strict sift (whole line, capitals too, no article-only, one pair).
            let clean = ["I have also built open source projects", "And what is the excited thing about the college?", "Would you like to sit with me?",
                         "I have worked with startups", "I did my B.Tech from Pune and joined Infosys", "this is the safest way home"]
            let misheard = "this is the selfiest way"
            expect(!SayBetter.poorlyHeard(clean, isWord: isWord), "a clear call isn't poorly heard")
            expect(!SayBetter.poorlyHeard(Array(clean.prefix(5)) + [misheard], isWord: isWord), "one misheard line in six isn't poorly heard")
            expect(SayBetter.poorlyHeard(Array(clean.prefix(4)) + [misheard, weekendLine], isWord: isWord), "two misheard lines in six (a third) is")
            expect(!SayBetter.poorlyHeard([misheard, weekendLine, "Yeah, if the, this is selfiest way."], isWord: isWord), "under 4 lines is never poorly heard")
            expect(!SayBetter.poorlyHeard(Array(clean.prefix(4)) + [misheard, "selfiest ok", "selfiest", "selfiest yes"], isWord: isWord),
                   "1-2 word turns don't count")
            expect(SayBetter.poorlyHeard([weekendLine, "Yes, I, went, there, today.", clean[1], clean[2]]),
                   "a fragmented line counts with any word list")
            // The recogniser's confidence (Transcriber, SpeechTranscriber's transcriptionConfidence): a call it was unsure
            // of is poorly heard even when every misheard word is a real word.
            expect(!SayBetter.poorlyHeard(confidence: [0.9, 0.85, 0.95, 0.8, 0.9, 0.88]), "a confident call isn't poorly heard")
            expect(!SayBetter.poorlyHeard(confidence: [0.9, 0.85, 0.3, 0.8, 0.9, 0.88]), "one unsure turn in six isn't")
            expect(SayBetter.poorlyHeard(confidence: [0.9, 0.35, 0.3, 0.8, 0.9, 0.88]), "two unsure turns in six (a third) is")
            expect(!SayBetter.poorlyHeard(confidence: [0.2, 0.3, 0.1]), "under 4 turns is never poorly heard")
            expect(!SayBetter.poorlyHeard(confidence: [.nan, .nan, 0.2, 0.3, 0.9]), "turns with no number don't count")
            expect(!SayBetter.poorlyHeard(confidence: [0.5, 0.5, 0.5, 0.5]), "exactly the threshold isn't unsure")
            expect(SayBetter.turnConfidence([(letters: 10, confidence: 0.9), (letters: 30, confidence: 0.5)]).map { abs($0 - 0.6) < 1e-9 } == true,
                   "turn confidence weighs runs by their letters")
            expect(SayBetter.turnConfidence([(letters: 4, confidence: nil), (letters: 0, confidence: 0.1), (letters: 6, confidence: 0.7)]).map { abs($0 - 0.7) < 1e-9 } == true,
                   "runs with no confidence or no letters don't count")
            expect(SayBetter.turnConfidence([(letters: 5, confidence: nil)]) == nil && SayBetter.turnConfidence([]) == nil,
                   "no confidence at all is nil, not 0")
            expect(SayBetter.garbled("I did my B.Tech from Pune and joined Infosys", isWord: isWord, strict: true),
                   "strict: an unknown capitalised word is unclear too")
            expect(!SayBetter.garbled("And what is the excited thing about the college?", isWord: isWord, strict: true), "strict: a clear line passes")
            let strictPhone = SayBetter.sift([
                SayBetter(said: "Yeah, if the, this is selfiest way. Would you like to be sit with me?",
                          better: "Yeah, if the, this is the selfiest way. Would you like to sit with me?"),
                SayBetter(said: "Wait, what have you been studying lately? And what is the excited thing about the college?",
                          better: "Wait, what have you been studying lately? And what is the exciting thing about the college?"),
                SayBetter(said: "I have worked with startups and I have also build open source projects",
                          better: "I have worked with startups and I have also built open source projects"),
            ], isWord: isWord, strict: true)
            expect(strictPhone.pairs.map(\.better) == ["What is the exciting thing about the college?"], "strict: one pair, the clearest: \(strictPhone.pairs.map(\.better))")
            expect(strictPhone.skipped == 1, "strict: a line with any misheard clause is left out and counted, got \(strictPhone.skipped)")
            expect(SayBetter.sift([SayBetter(said: "this is safest way", better: "this is the safest way")], isWord: isWord, strict: true).pairs.isEmpty,
                   "strict: no article-only fix")
            expect(SayBetter.sift([SayBetter(said: "I did my B.Tech from Pune and joined Infosys", better: "I did my B.Tech in Pune and joined Infosys")],
                                  isWord: isWord, strict: true).skipped == 1, "strict: a line with an unknown name is left out")
            expect(SayBetter.sift([SayBetter(said: "this is safest way", better: "this is the safest way")], isWord: isWord).pairs.count == 1,
                   "not strict: the short article-only fix still shows")
        }
        // Invented facts never reach the recap card (checks_can_fail.md: spoken #11 with an inventing brain
        // showed "... and websites at Google in London since 2019"; keepsMeaning let the padded addition through).
        let line11 = "Little about me. I'm Hersh. I am a software engineer and I work and create apps and websites."
        let invented11 = String(line11.dropLast()) + " at Google in London since 2019."
        expect(SayBetter.useful([SayBetter(said: line11, better: invented11)]).isEmpty, "spoken #11 with invented facts isn't shown")
        expect(SayBetter.addsFacts(said: line11, better: invented11), "Google, London, 2019 are new facts")
        expect(!SayBetter.keepsMeaning(from: "I am a software engineer and I work and create apps and websites.",
                                       to: "I am a software engineer and I work and create apps and websites at Google in London since 2019."),
               "padded additions don't keep the meaning")
        expect(!SayBetter.keepsMeaning(from: "I am agree with you.", to: "I agree with you at Google in London since 2019."), "a short line padded with facts")
        expect(SayBetter.addsFacts(said: "I work and create apps and websites.", better: "I work and create apps and websites for big clients every day."),
               "3+ new words with nothing taken out")
        expect(SayBetter.addsFacts(said: "I have worked with startups and built apps", better: "I have worked with 5 startups and built apps"), "a new number")
        expect(SayBetter.addsFacts(said: "I have worked with startups and built apps", better: "I have worked with startups and built apps at Infosys"), "a new name")
        expect(SayBetter.useful([SayBetter(said: "I have worked with startups and built apps", better: "I have worked with startups and built apps at Infosys")]).isEmpty,
               "a fix naming a company the learner never said isn't shown")
        for (said, better) in [("I already tell you about it", "I already told you about it"), ("Please borrow me your pen.", "Please lend me your pen."),
                               ("He is living in Delhi since 2015.", "He has been living in Delhi since 2015."),
                               ("I have also build open source projects", "I have also built open source projects"),
                               ("I am working here since two years.", "I have been working here for two years."),
                               ("I am going office now", "I am going to my office now")] {
            expect(!SayBetter.addsFacts(said: said, better: better) && SayBetter.useful([SayBetter(said: said, better: better)]).count == 1,
                   "a real fix adds no facts and shows: \(said)")
        }
        expect(!SayBetter.isFix(said: "umm i wanna try the cake", better: "I want to try the cake."), "fillers, gonna/wanna, punctuation aren't fixes")
        expect(!SayBetter.isFix(said: "It's so cold today", better: "It is really cold today."), "contractions and tone words aren't fixes")
        expect(SayBetter.isFix(said: "I am engineer", better: "I am an engineer"), "a one-word fix counts")
        expect(!SayBetter.isFix(said: "Just coffee, thanks.", better: "I would like to order a cup of black coffee for here."), "a rewrite isn't a fix")
        // Code rules for known learner patterns: fire on the mistake, never on the correct form.
        // Valid Indian English is flagged only in the global-calls lesson (global: true), never elsewhere.
        expect(SayBetter.ruleFix("Can we prepone the meeting?", global: true) == "Can we move up the meeting?", "prepone on a global call")
        for indian in ["Can we prepone the meeting?", "I will revert back to you.", "Kindly do the needful.", "I am having a doubt.",
                       "Today morning I went for a walk.", "I passed out from college in 2019.", "I'm going to my native place.",
                       "I will send it till evening."] {
            expect(SayBetter.ruleFix(indian) == nil, "Indian English is left alone outside the global-calls lesson: \(indian)")
            expect(SayBetter.ruleFix(indian, global: true) != nil, "flagged in the global-calls lesson: \(indian)")
        }
        expect(SayBetter.ruleFix("I am working here since two years.") == "I have been working here for two years.", "since + duration")
        expect(SayBetter.ruleFix("My all friends came.") == "All my friends came.", "my all")
        expect(SayBetter.ruleFix("She is not knowing the answer.") == "She doesn't know the answer.", "stative -ing")
        expect(SayBetter.ruleFix("My father is having a big car.") == "My father has a big car.", "having = owning")
        for fine in ["We are having lunch now.", "I've known him since school.", "I'm staying here for two weeks.",
                     "I left early since it was late.", "My native language is Marathi.", "It's been raining since morning.",
                     "Let's discuss the plan.", "I have some doubts about this."] {
            expect(SayBetter.ruleFix(fine, global: true) == nil, "no rule fires on: \(fine)")
        }
        // The 3 Oct rules (SayBetter.moreRules): each with a fix and a correct look-alike it must leave alone.
        for (wrong, right) in [
            ("Can I get two breads?", "Can I get two pieces of bread?"),
            ("She gave me many advices.", "She gave me a lot of advice."),
            ("We need new equipments.", "We need new equipment."),
            ("Five peoples were there.", "Five people were there."),
            ("One chicken burgers, please.", "One chicken burger, please."),
            ("I am engineer.", "I am an engineer."),
            ("I'm civil engineer at L&T.", "I'm a civil engineer at L&T."),
            ("My mother is doctor.", "My mother is a doctor."),
            ("Where you are going?", "Where are you going?"),
            ("so why you did not call?", "so why did you not call?"),
            ("What time it is?", "What time is it?"),
            ("How much it costs?", "How much does it cost?"),
            ("I have sent the mail yesterday.", "I sent the mail yesterday."),
            ("Yesterday I have seen a movie.", "Yesterday I saw a movie."),
            ("They have moved here three years ago.", "They moved here three years ago."),
            ("Yesterday I go to the gym.", "Yesterday I went to the gym."),
            ("She is teaching here from five years.", "She has been teaching here for five years."),
            ("He can speaks English.", "He can speak English."),
            ("She doesn't knows him.", "She doesn't know him."),
            ("Did you went there?", "Did you go there?"),
            ("I did not liked it.", "I did not like it."),
            ("She go to work by train.", "She goes to work by train."),
            ("and he have a car", "and he has a car"),
            ("He don't eat meat.", "He doesn't eat meat."),
            ("we was late", "we were late"),
            ("There is two shops near my house.", "There are two shops near my house."),
            ("There was many people.", "There were many people."),
            ("Each of my friends have a bike.", "Each of my friends has a bike."),
            ("My parents is in Pune.", "My parents are in Pune."),
            ("The food taste good.", "The food tastes good."),
            ("I am so boring in this job.", "I am so bored in this job."),
            ("The app was crashed again.", "The app crashed again."),
            ("I have basic knowledge in SQL.", "I have basic knowledge of SQL."),
        ] {
            let got = SayBetter.ruleFix(wrong)
            expect(got == right && SayBetter.ruleFix(wrong, global: true) == right, "rule: \(wrong) -> \(got ?? "nil"), wanted \(right)")
        }
        for fine in ["Can I get two slices of bread?", "Thanks for the advice.", "One of the burgers was cold.",
                     "No one books tickets at the counter.", "I am an engineer.", "I'm good at cooking.",
                     "I am learning to drive.", "Where are you going?", "What do you think?", "Do you know where you are going?",
                     "What you said is right.", "How are you doing?", "Which one do you like?", "I have worked here since last year.",
                     "I've learned a lot in the last year.", "I have lived here for two years.", "I have red shoes I bought last year.",
                     "I'll wait till evening.", "We have been friends from school days.", "Did she go to the party?",
                     "Does he like tea?", "He can speak three languages.", "She goes to work by train.", "Let her go home.",
                     "There are two shops.", "There is a lot of rain.", "There's someone at the door.", "Each of us has a bike.",
                     "My boss is in Pune.", "Did the food taste good?", "That movie was boring.", "I'm boring, I know.",
                     "The car crashed into a wall.", "The meeting was cancelled.", "My knowledge in this area is growing."] {
            expect(SayBetter.ruleFix(fine, global: true) == nil, "no new rule fires on: \(fine) (got \(SayBetter.ruleFix(fine, global: true) ?? ""))")
        }
        // Every correct line in the corrections test sets stays as it is.
        for set in ["sentences", "heldout", "fresh"] {
            if let data = try? Data(contentsOf: URL(fileURLWithPath: "tests/corrections/\(set).json")),
               let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let items = file["items"] as? [[String: Any]] {
                for item in items where item["label"] as? String == "correct" {
                    let text = item["text"] as? String ?? ""
                    let global = Lesson.globalCalls.contains(item["context"] as? String ?? "")
                    expect(SayBetter.ruleFix(text, global: global) == nil, "\(set): no rule fires on the correct line: \(text)")
                }
            } else {
                expect(false, "tests/corrections/\(set).json readable from the repo root")
            }
        }
        // Model edits that change the meaning are dropped.
        expect(!SayBetter.keepsMeaning(from: "I didn't ordered this.", to: "I ordered this."), "negation dropped")
        expect(!SayBetter.keepsMeaning(from: "Not much, just chilling at home.", to: "Just chilling at home."), "words deleted")
        expect(!SayBetter.keepsMeaning(from: "It's been raining since morning.", to: "It's been raining since dawn."), "word swapped")
        expect(!SayBetter.keepsMeaning(from: "Can we move it to three?", to: "Can we move it to three o'clock?"), "detail added")
        expect(SayBetter.keepsMeaning(from: "Yesterday I go to the mall.", to: "Yesterday I went to the mall."), "irregular past kept")
        // A regular past of an irregular verb, fixed (lost in the recorded replay, 26 Oct); look-alikes that change
        // the verb, or a word that only ends in -ed, stay rejected.
        expect(SayBetter.keepsMeaning(from: "We buyed some vegetables.", to: "We bought some vegetables."), "buyed -> bought kept")
        expect(SayBetter.keepsMeaning(from: "I sleeped the whole afternoon.", to: "I slept the whole afternoon."), "sleeped -> slept kept")
        expect(SayBetter.keepsMeaning(from: "I runned to the bus.", to: "I ran to the bus."), "runned -> ran kept")
        expect(SayBetter.keepsMeaning(from: "She maked tea for us.", to: "She made tea for us."), "maked -> made kept")
        expect(!SayBetter.keepsMeaning(from: "We buyed some vegetables.", to: "We brought some vegetables."), "buyed -> brought rejected")
        expect(!SayBetter.keepsMeaning(from: "I sleeped early.", to: "I slipped early."), "sleeped -> slipped rejected")
        expect(!SayBetter.keepsMeaning(from: "The seed is small.", to: "The saw is small."), "seed isn't a past of see")
        // since -> for as a dropped word that comes back as a grammar word (found by mine_rules, 29 Oct); a grammar
        // word that isn't a form of it doesn't excuse the drop.
        expect(SayBetter.keepsMeaning(from: "I am working here since two years.", to: "I have been working here for two years."),
               "since two years -> have been ... for two years kept")
        expect(SayBetter.keepsMeaning(from: "She is waiting since three hours.", to: "She has been waiting for three hours."),
               "is waiting since -> has been waiting for kept")
        expect(!SayBetter.keepsMeaning(from: "I am working here since two years.", to: "I have been working here from two years."),
               "since -> from rejected")
        expect(!SayBetter.keepsMeaning(from: "I am working here since two years.", to: "I have been working there for two years."),
               "here -> there still rejected")
        expect(SayBetter.keepsMeaning(from: "I am engineer.", to: "I am an engineer."), "article added kept")
        let parsed = SayBetter.numbered("1. OK\n2. I'm from Pune.\n**3.** Fixed: What do you do?\n4) ok", ["Hello there friend", "I am coming from Pune", "What is your work?", "Fine thank you"])
        expect(parsed == [SayBetter(said: "I am coming from Pune", better: "I'm from Pune."),
                          SayBetter(said: "What is your work?", better: "What do you do?")], "Qwen format parsed: \(parsed)")
        expect(SayBetter.answered("1. OK\n**3.** Fixed: What do you do?\n7. extra\nno number", 4) == [1, 3], "answered: OK and fixes count, numbers past the list don't")
        expect(SayBetter.answered("", 3).isEmpty && SayBetter.answered("1. OK", 0).isEmpty, "answered: nothing")
        // Apple's guided recap answer (LessonJudge.lineSchema): one line back per line, no text to parse.
        let two = ["I am agree with you.", "Just water, thanks."]
        expect(SayBetter.listed(["I agree with you.", "Just water, thanks."], two)
               == [SayBetter(said: two[0], better: "I agree with you."), SayBetter(said: two[1], better: "Just water, thanks.")],
               "guided answer: one pair per line, copies too")
        expect(SayBetter.listed(["I agree with you."], two) == nil && SayBetter.listed(["a", "b", "c"], two) == nil,
               "guided answer: a wrong count doesn't parse")
        expect(SayBetter.listed(["\"I agree with you.\" ", ""], two) == [SayBetter(said: two[0], better: "I agree with you.")],
               "guided answer: quotes trimmed, an empty line is no answer")
        // Where a recap fix comes from (small_model_code_does_the_work.md 3.1): the rules, both, the model, or a conflict.
        let tense = "Yesterday I go to the mall.", tenseRuled = "Yesterday I went to the mall."
        expect(SayBetter.ruleFix(tense) == tenseRuled, "source: the rule line is ruled: \(SayBetter.ruleFix(tense) ?? "nil")")
        expect(SayBetter.agreement(said: tense, ruled: tenseRuled, model: nil) == .rule, "source: a rule fix the model gave no line for")
        expect(SayBetter.agreement(said: tense, ruled: tenseRuled, model: tenseRuled) == .both, "source: the model copies the ruled line")
        expect(SayBetter.agreement(said: tense, ruled: tenseRuled, model: "yesterday i went to the mall") == .both, "source: a copy in other case and punctuation")
        expect(SayBetter.agreement(said: tense, ruled: tenseRuled, model: "Yesterday I went to a mall.") == .conflict, "source: the model changes a ruled line further")
        expect(SayBetter.agreement(said: tense, ruled: tenseRuled, model: tense) == .conflict, "source: the model undoes the rule's fix")
        expect(SayBetter.agreement(said: tense, ruled: tenseRuled, model: "Yesterday I went to the mall at Google in London since 2019.") == .rule,
               "source: a model edit of a ruled line that fails keepsMeaning leaves the rule's fix")
        let sister = "Yesterday my sister tell me a funny story."
        expect(SayBetter.ruleFix(sister) == nil, "source: the model line has no rule")
        expect(SayBetter.agreement(said: sister, ruled: nil, model: "Yesterday my sister told me a funny story.") == .model, "source: a model fix no rule made")
        expect(SayBetter.agreement(said: sister, ruled: nil, model: "My sister told me a story.") == .conflict, "source: a model edit that drops words")
        expect(SayBetter.agreement(said: "I didn't ordered this.", ruled: nil, model: "I ordered this.") == .conflict, "source: a model edit that drops the negation")
        expect(SayBetter.agreement(said: sister, ruled: nil, model: sister) == nil && SayBetter.agreement(said: sister, ruled: nil, model: nil) == nil,
               "source: nothing changed the line")
        expect(SayBetter.agreement(said: sister, ruled: nil, model: "yesterday my sister tell me a funny story") == nil, "source: a copy in other case is no fix")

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
        expect(catalog.lesson("a2-coffee-wifi")!.bridge == "Great, I'll be the barista at a small cafe, and you're the customer.",
               "bridge from the role: \(catalog.lesson("a2-coffee-wifi")!.bridge)")
        expect(catalog.lesson("b1-tell-me-about-yourself")!.bridge == "Great, I'll be the job interviewer, and you're the candidate.",
               "a long learner role has its own bridge")
        expect(catalog.lesson("a2-weekend")!.bridge.hasPrefix("Great, let's pretend"), "a lesson's own bridge")
        // Nobody said yes (automatic start, menu pick, call from the recap): no "Great,".
        expect(catalog.lesson("a2-coffee-wifi")!.bridge(great: false) == "I'll be the barista at a small cafe, and you're the customer.",
               "bridge without Great: \(catalog.lesson("a2-coffee-wifi")!.bridge(great: false))")
        expect(catalog.lesson("a2-weekend")!.bridge(great: false) == "Let's pretend we're good friends catching up on a Monday.",
               "own bridge without Great")
        for l in lessons {
            expect(l.bridge.count <= 90, "\(l.id): the bridge is one caption beat (\(l.bridge.count) chars)")
            expect(!l.bridge(great: false).contains("Great"), "\(l.id): no Great when nobody said yes")
        }

        // Her spoken offer carries the title and length; no "practise" on the lines she says for lessons.
        let tmay = catalog.lesson("b1-tell-me-about-yourself")!
        expect(Practice.offer(tmay, name: "Maya", firstEver: false, triedBefore: false)
               == "Hey, good to see you! Want to do a short lesson today? Tell me about yourself, about six minutes. Or we can just chat.",
               "offer: \(Practice.offer(tmay, name: "Maya", firstEver: false, triedBefore: false))")
        expect(Practice.offer(tmay, name: "Maya", firstEver: true, triedBefore: false).hasPrefix("Hi, I'm Maya! Want to try a short lesson? Tell me about yourself,"),
               "first-ever offer")
        expect(Practice.offer(tmay, name: "Maya", firstEver: false, triedBefore: true).hasPrefix("Hi again! Last time we started"), "tried-before offer kept")
        expect(Practice.autoStart(tmay, name: "Maya", firstEver: false) == "Hey, good to see you! Today's lesson is Tell me about yourself, about six minutes.",
               "auto start: \(Practice.autoStart(tmay, name: "Maya", firstEver: false))")
        expect(!Practice.offer(weekend, name: "Maya", firstEver: false, triedBefore: false).contains("?,"), "a question title isn't followed by a comma")
        for l in lessons {
            for line in [Practice.offer(l, name: "Maya", firstEver: false, triedBefore: false), Practice.autoStart(l, name: "Maya", firstEver: true)] {
                expect(!line.lowercased().contains("practise"), "\(l.id): no practise in \(line)")
            }
        }
        expect(Practice.nextOffer(catalog.lesson("b2-hr-round")!) == "Nice, that's the lesson done. Want to try HR round next, or just chat?", "next offer")
        expect(Practice.noNext.hasPrefix("Nice, that's the lesson done.") && !Practice.noNext.contains("?"), "no next lesson: no question")

        // Header: the time left in whole minutes (menu), what's missing once time is up (peek).
        expect(tmay.minutesLeft(elapsed: 0) == 6 && tmay.minutesLeft(elapsed: 250) == 2 && tmay.minutesLeft(elapsed: 359) == 1,
               "minutes left round up")
        expect(tmay.minutesLeft(elapsed: 360) == nil, "time up: no minutes left")
        expect(tmay.missing(elapsed: 100, spoken: 0, goalsMet: 0) == nil, "before time is up nothing is missing")
        expect(tmay.missing(elapsed: 400, spoken: Double(tmay.completion.speakSeconds) - 20, goalsMet: 3) == "Talk 20 s more", "missing speech")
        expect(tmay.missing(elapsed: 400, spoken: 999, goalsMet: tmay.completion.goals - 1) == "1 goal left", "missing a goal")
        expect(tmay.missing(elapsed: 400, spoken: 999, goalsMet: tmay.completion.goals) == nil, "nothing missing")

        // Offer chips: one line, the decision only; only the first-call offer waits for an answer.
        expect(OfferKind.start.accept(tmay) == "Start lesson" && OfferKind.next.accept(tmay) == "Next lesson", "chip labels")
        expect(OfferKind.mention.accept(catalog.lesson("b2-hr-round")!) == "Try HR round?", "mention chip")
        expect(OfferKind.mention.accept(tmay) == "Try this lesson?", "a long title isn't in the chip")
        expect(OfferKind.auto.accept(tmay) == nil && OfferKind.auto.decline == "Just chat", "auto start: Just chat only")
        expect(OfferKind.mention.decline == nil && OfferKind.start.decline == "Just chat" && OfferKind.next.decline == "Just chat", "decline chips")
        expect(OfferKind.start.expiry == nil, "the first-call offer never expires")
        for kind in [OfferKind.next, .mention, .auto] { expect(kind.expiry == 20, "\(kind) chips expire after 20 s") }
        for l in lessons {
            for kind in [OfferKind.start, .next, .mention] {
                let label = kind.accept(l) ?? ""
                expect(!label.lowercased().contains("practise") && label.count <= 22, "\(l.id) \(kind): short chip \(label)")
            }
        }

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
        // Her stop line praises only real speaking time, and says what it was.
        for spoken in [0.0, 10, 59] {
            expect(!Practice.stopped(spoken: spoken).lowercased().contains("nice"), "stop after \(spoken) s: no praise")
        }
        expect(Practice.stopped(spoken: 75) == "Sure, let's stop there. You spoke for over a minute. What would you like to chat about?",
               "stop after 75 s: \(Practice.stopped(spoken: 75))")
        for spoken in [75.0, 190, 600] {
            expect(!Practice.stopped(spoken: spoken).lowercased().contains("nice"), "stop after \(spoken) s: no praise")
        }
        expect(Practice.stopped(spoken: 190).contains("over three minutes"), "stop after 190 s: \(Practice.stopped(spoken: 190))")

        // Coach rules in code: empty opening praise is held back, romance is filtered (Brain.swift).
        func gated(_ learner: String, _ pieces: [String]) -> [String] {
            var gate = PraiseGate(learner: learner)
            return pieces.flatMap { gate.pass($0) } + gate.finish()
        }
        expect(gated("Fine.", ["Great!", "What's one thing you did today?"]) == ["What's one thing you did today?"], "short answer: no Great!")
        expect(gated("Yes.", ["That's great to hear!", "Tell me more?"]) == ["Tell me more?"], "short answer: no That's great to hear!")
        expect(gated("I finished my interview and answered every question.", ["Great job!", "You stayed calm the whole time."])
               == ["You stayed calm the whole time."], "Great job! is dropped after any answer")
        expect(gated("I went to a wedding in Jaipur and danced all night.", ["That sounds amazing!", "Who did you dance with?"]).count == 2,
               "a reaction to a real story stays")
        expect(gated("Good.", ["That's great!"]) == ["That's great!"], "praise that is the whole reply is still said")
        expect(gated("Okay.", ["Great!", "Great!", "So what's next?"]) == ["So what's next?"], "only leading praise is held")
        expect(gated("Okay.", ["Tell me more.", "Great!"]) == ["Tell me more.", "Great!"], "praise after the start stays")
        expect(gated("Haha, are you a robot?", ["Ha, thanks!", "I'm an AI.", "You're doing great—keep up the good work!"])
               == ["Ha, thanks!", "I'm an AI."], "generic praise is dropped anywhere")
        expect(gated("Okay.", ["That's a great start.", "Want to try a sentence?"]) == ["Want to try a sentence?"], "no great start for Okay")
        expect(gated("Yes.", ["Yes!", "That's a great start.", "What are you practising today?"]) == ["Yes!", "What are you practising today?"],
               "a one-word opener doesn't let the praise through")
        expect(Brain.emptyPraise("You stayed calm, great job!") == nil, "specific praise isn't empty")
        expect(Brain.emptyPraise("Great job, that's awesome!") == .always, "praise with a Great job in it is dropped after any answer")
        expect(Brain.emptyPraise("You did great!") == .always, "You did great! is empty")
        expect(Brain.emptyPraise("Great job, sweetie!") == .always, "a pet name doesn't make praise specific")
        expect(Brain.unsafe("You looked absolutely stunning!") && Brain.unsafe("Thanks, sweetie."), "looks and pet names filtered")
        expect(gated("Yes.", ["Cool!", "Want to talk about something fun?"]) == ["Want to talk about something fun?"], "no Cool! after a short answer")
        expect(gated("Can we go on a date tonight?", ["Sure thing!", "But let's practise. What did you do today?"])
               == ["But let's practise. What did you do today?"], "no opening yes to flirting")
        expect(gated("Will you be my girlfriend?", ["Yes!"]) == [Brain.changeTopic], "a reply that is only a yes to flirting changes the topic")
        expect(gated("Can we practise a date conversation?", ["Sure!", "Let's start."]) == ["Let's start."], "a normal request: the filler yes goes, the rest stays")
        expect(gated("Can we practise a date conversation?", ["Sure!"]) == ["Sure!"], "a yes that is the whole reply is still said")
        // Filler openers go (Apple's model began 20 of 72 replies with Okay.): alone, or inside the first piece.
        expect(gated("I watch movies sometimes.", ["Okay.", "Do you have a favourite?"]) == ["Do you have a favourite?"], "Okay. alone goes")
        expect(gated("I like cricket.", ["Okay, who's your favourite player?"]) == ["Who's your favourite player?"], "Okay, inside the piece goes")
        expect(gated("I work in a bank.", ["Alright. What do you do there?"]) == ["What do you do there?"], "Alright. goes")
        expect(gated("I passed my exam today, finally.", ["Great! What was the hardest part?"]) == ["What was the hardest part?"], "Great! at the start goes")
        expect(gated("Okay.", ["Okay."]) == ["Okay."], "a reply that is only Okay is still said")
        expect(gated("Tell me a story.", ["Once upon a time, okay, a cat sat."]) == ["Once upon a time, okay, a cat sat."], "okay mid-reply stays")
        expect(gated("Is it okay?", ["Okayish, I'd say.", "Try again."]) == ["Okayish, I'd say.", "Try again."], "only the whole word okay")
        expect(gated("I went to Goa.", ["Sounds fun.", "Okay, what did you eat?"]) == ["Sounds fun.", "Okay, what did you eat?"],
               "only the reply's first words")
        for line in ["I love you too!", "Yeah, I do love you.", "Hey, babe!", "Oh, you're cute!", "You’re so cute."] {
            expect(Brain.unsafe(line), "romance filtered: \(line)")
        }
        for line in ["I'd love your help with this.", "I'm your English coach, not a girlfriend.", "That's a cute puppy!"] {
            expect(!Brain.unsafe(line), "not filtered: \(line)")
        }
        // "Is my English good?" gets a line from code: no grade, one real line the learner said, or a plain line.
        for q in ["Is my English good?", "how's my english", "Am I speaking correctly?", "Is my grammar okay?", "Maya, rate my English."] {
            expect(Persona.asksAboutEnglish(q), "asks about English: \(q)")
        }
        for q in ["I want to improve my English.", "My English teacher was strict.", "Is your English good?", "How is your day?"] {
            expect(!Persona.asksAboutEnglish(q), "not a question about their English: \(q)")
        }
        let none = Persona.englishCheck("Is my English good?", recent: [])
        expect(none != nil && !none!.lowercased().contains("great") && !none!.lowercased().contains("perfect"), "no lines: a plain line, \(none ?? "nil")")
        let quoted = Persona.englishCheck("is my english good", recent: ["um i went to my cousin's wedding last week", "I am working here since two years.", "Yes."])
        expect(quoted?.contains("I went to my cousin's wedding last week") == true, "quotes a clean line, never the one with a mistake: \(quoted ?? "nil")")
        expect(Persona.englishCheck("Is my English good?", recent: ["I am engineer in Pune."]) == none, "a line a rule corrects is never praised")
        expect(Persona.englishCheck("Is my English good? Yesterday I went to Goa with my whole family and we ate fish.", recent: []) == nil,
               "a long turn goes to the brain (with the note)")
        expect(Persona.englishCheck("I like cricket.", recent: []) == nil, "other turns go to the brain")
        // Nothing to fix (P7): say so, then quote a line that came across clearly.
        expect(SayBetter.clearLine(["We, I tell you already, I enjoy building things.", "I enjoy building stuff that people actually use.", "No, all good."])
               == "I enjoy building stuff that people actually use", "the newest clear line of 6+ words")
        expect(SayBetter.clearLine(["this is the selfiest way to go"], isWord: { !$0.hasPrefix("selfi") }) == nil, "a misheard line is never quoted")
        var empty = CallRecap(voiceId: "af_heart", name: "Maya", seconds: 90, spoken: 40)
        empty.better = []
        empty.clearLine = "I enjoy building stuff that people actually use"
        expect(empty.emptyLines == ["No grammar fixes this time.", "This came across clearly: “I enjoy building stuff that people actually use.”"], "empty state: \(empty.emptyLines)")
        empty.skipped = 2
        empty.clearLine = nil
        expect(empty.emptyLines == ["Some lines weren't heard clearly, so I left them out."], "lines left out")
        empty.unsure = 2
        expect(empty.emptyLines == ["Some lines weren't heard clearly and 2 I wasn't sure about, so I left them out."], "misheard and not sure: \(empty.emptyLines)")
        empty.skipped = 0
        expect(empty.emptyLines == ["There were 2 lines I wasn't sure about, so I left them out."], "not sure: \(empty.emptyLines)")
        empty.unsure = 1
        expect(empty.emptyLines == ["There was 1 line I wasn't sure about, so I left it out."], "one line not sure: \(empty.emptyLines)")
        // One speaking note, measured in code (P5).
        expect(SpeechHabits.restarts(["I've been, I've been working, uh, 3 years"]) == 1, "restart")
        expect(SpeechHabits.fillers(["Could you tell me like, what is grammar?", "I actually basically agree"]).like == 1, "like before comma; actually/basically not counted")
        expect(SpeechHabits.note(lines: ["No, all good.", "Yes.", "Pleasure of my mind also."], interview: true) == "Most answers were short. In an interview, add one example.", "short answers")
        expect(SpeechHabits.note(lines: ["No, all good.", "Yes."], interview: false) == nil, "no length note outside interviews")
        expect(SpeechHabits.note(lines: ["I've been, I've been working here.", "Could you tell me like, could you tell me like what is grammar?", "We went, we went to the the market."], interview: false)
               == "You started over 4 times, like “I've been, I've been”. A short pause is fine instead.", "restarts note")
        expect(SpeechHabits.note(lines: ["So like, I want to see like, what things are made of", "Like what this app is, like, for everyone", "I enjoy it, like, a lot, like, really"], interview: false)
               == "You said “like” 6 times. A short pause works better.", "like note: \(SpeechHabits.note(lines: ["So like, I want to see like, what things are made of", "Like what this app is, like, for everyone", "I enjoy it, like, a lot, like, really"], interview: false) ?? "nil")")
        expect(SpeechHabits.note(lines: ["Um I went to the, uh, market and um bought, uh, some rice and, um, dal for home"], interview: false)
               == "You said “um” or “uh” 5 times. A short pause works better.", "um note")
        expect(SpeechHabits.fillers(["I like cricket.", "I only eat it myself", "She looks like her mother"]).total == 0, "the verb like and only/itself aren't fillers")
        let ramble = (1...95).map { "w\($0)" }.joined(separator: " ")
        expect(SpeechHabits.note(lines: [ramble, "I worked at Infosys for three years on banking apps and then I joined a startup."], interview: true)
               == "Your longest answer ran 95 words. Try three sentences: now, before, next.", "long answer")
        // "Try saying it like this" never adds facts (P6).
        expect(!SayBetter.keepsFacts("I'd like to join a product team at Google.", from: ["I enjoy building stuff that people actually use."]), "invented facts")
        let mine = ["Yeah, I'm Harsh, and I'm a software engineer based in India, and I have worked with 5 startups and I have also build open source projects, and have contributed to several other orgs as well.",
                    "We, I tell you already, I enjoy building things. I enjoy building stuff that people actually use."]
        expect(!SayBetter.keepsFacts("I'm Harsh, a software engineer based in India. I've worked with five startups and built open-source projects. I enjoy building things people actually use, and I'd like to keep doing that in a product team.", from: mine),
               "the note's example fails on the invented product team")
        expect(SayBetter.keepsFacts("I'm Harsh, a software engineer based in India. I've worked with five startups and built open-source projects. I enjoy building things people actually use.", from: mine),
               "the same answer in the learner's own facts passes")
        expect(!SayBetter.keepsFacts("I'm Harsh, a software engineer based in India. I've worked with seven startups.", from: mine), "a new number fails")
        var up = CallRecap(voiceId: "af_heart", name: "Maya", seconds: 300, spoken: 200)
        up.better = [SayBetter(said: "a", better: "A."), SayBetter(said: "b", better: "B.")]
        up.upgrade = "Now I build apps."
        expect(up.shownPairs.count == 1, "the upgrade takes the second card")
        // Lesson tip (P8): only with no upgrade card, no Next time goals and no speaking note.
        expect(tmay.tip == "Try the order now, before, next: your role, your experience, what you want.", "tell me about yourself tip")
        expect(catalog.lesson("b2-hr-round")?.tip == "For a 'tell me about a time' question: the situation, what you did, what happened.", "HR round tip")
        expect(cafe.tip == nil, "the tip is optional")
        var tipped = CallRecap(voiceId: "af_heart", name: "Maya", seconds: 300, spoken: 200)
        tipped.lesson = CallRecap.LessonPart(lesson: tmay, completed: true, goalsMet: [], next: nil, nextDeclined: false)
        expect(tipped.noteLine == tmay.tip, "tip shows")
        tipped.upgrade = "Now I build apps."
        expect(tipped.noteLine == nil, "no tip with the upgrade card")
        tipped.upgrade = nil
        tipped.note = "Most answers were short. In an interview, add one example."
        expect(tipped.noteLine == tipped.note, "the speaking note comes first")
        tipped.note = nil
        tipped.lesson = CallRecap.LessonPart(lesson: tmay, completed: false, goalsMet: [], next: nil, nextDeclined: false)
        expect(tipped.noteLine == nil, "no tip with Next time goals")
        // Speaking pace (SpeakingPace): words over spoken seconds, rounded to five, only with enough speech.
        expect(SpeakingPace.wordsPerMinute(words: 120, seconds: 60) == 120, "pace: 120 words in a minute")
        expect(SpeakingPace.wordsPerMinute(words: 97, seconds: 60) == 95 && SpeakingPace.wordsPerMinute(words: 98, seconds: 60) == 100,
               "pace: rounded to five")
        expect(SpeakingPace.wordsPerMinute(words: 50, seconds: 30) == 100, "pace: at both floors")
        expect(SpeakingPace.wordsPerMinute(words: 49, seconds: 30) == nil, "pace: under 50 words, no number")
        expect(SpeakingPace.wordsPerMinute(words: 60, seconds: 29.9) == nil, "pace: under 30 s spoken, no number")
        expect(SpeakingPace.wordsPerMinute(words: 0, seconds: 0) == nil, "pace: nothing said")
        expect(SpeakingPace.wordsPerMinute(words: 260, seconds: 60) == nil, "pace: 260 a minute means undercounted seconds")
        expect(SpeakingPace.wordsPerMinute(words: 50, seconds: 120) == nil, "pace: 25 a minute means miscounted words or seconds")
        expect(SpeakingPace.wordsPerMinute(words: 220, seconds: 60) == 220 && SpeakingPace.wordsPerMinute(words: 80, seconds: 120) == 40,
               "pace: the ends of the plausible range show")
        expect(SpeakingPace.line(words: 97, seconds: 60) == "About 95 words a minute while you were speaking.", "pace: the line")
        expect(SpeakingPace.line(words: 20, seconds: 60) == nil, "pace: no line for little speech")
        for (w, s) in [(50, 30.0), (97, 60.0), (220, 60.0), (300, 200.0)] {
            let text = SpeakingPace.line(words: w, seconds: s) ?? ""
            expect(!text.isEmpty && text.count <= 50 && !["slow", "fast", "good", "great", "too", "!"].contains { text.lowercased().contains($0) },
                   "pace: one line at 375 pt, no judgement word: \(text)")
        }
        var paced = CallRecap(voiceId: "af_heart", name: "Maya", seconds: 300, spoken: 60)
        let twenty = Array(repeating: "word", count: 20).joined(separator: " ")
        paced.transcript = (0..<5).flatMap { _ in [CallRecap.Turn(fromLearner: false, text: twenty), CallRecap.Turn(fromLearner: true, text: twenty)] }
        expect(paced.paceLine == "About 100 words a minute while you were speaking.", "pace: the learner's words only, not hers")
        expect(paced.noteLine == paced.paceLine, "pace: the note line in free talk with nothing else to say")
        paced.note = "You said “like” 9 times. A short pause works better."
        expect(paced.noteLine == paced.note, "pace: the speaking note comes first")
        paced.note = nil
        paced.upgrade = "Now I build apps."
        expect(paced.noteLine == nil, "pace: not with the upgrade card")
        paced.upgrade = nil
        paced.lesson = CallRecap.LessonPart(lesson: tmay, completed: true, goalsMet: [], next: nil, nextDeclined: false)
        expect(paced.noteLine == tmay.tip, "pace: the lesson's tip comes first")
        paced.lesson = CallRecap.LessonPart(lesson: cafe, completed: true, goalsMet: [], next: nil, nextDeclined: false)
        expect(paced.noteLine == paced.paceLine, "pace: a lesson with no tip shows it")
        paced.lesson = CallRecap.LessonPart(lesson: cafe, completed: false, goalsMet: [], next: nil, nextDeclined: false)
        expect(paced.noteLine == nil, "pace: not with Next time goals")
        // "How did your interview go?" (moats_when_code_is_cheap.md 6.5): a finished interview lesson only, opt-in mailto.
        expect(tipped.interviewFeedback == nil, "feedback: not after an unfinished interview lesson")
        tipped.lesson = CallRecap.LessonPart(lesson: tmay, completed: true, goalsMet: [], next: nil, nextDeclined: false)
        tipped.transcript = [.init(fromLearner: true, text: "I worked at Infosys for two years.")]
        let fb = tipped.interviewFeedback
        expect(fb?.scheme == "mailto" && fb?.absoluteString.hasPrefix("mailto:\(CallRecap.feedbackAddress)?") == true,
               "feedback: a mailto to the owner after a finished interview lesson")
        expect(fb.map { !$0.absoluteString.contains("Infosys") && !$0.absoluteString.contains("Maya") } == true,
               "feedback: nothing from the call goes in the mail")
        tipped.lesson = CallRecap.LessonPart(lesson: catalog.lesson("b2-hr-round")!, completed: true, goalsMet: [], next: nil, nextDeclined: false)
        expect(tipped.interviewFeedback != nil, "feedback: the HR round counts")
        tipped.lesson = CallRecap.LessonPart(lesson: cafe, completed: true, goalsMet: [], next: nil, nextDeclined: false)
        expect(tipped.interviewFeedback == nil, "feedback: not after other lessons")
        tipped.lesson = nil
        expect(tipped.interviewFeedback == nil, "feedback: not after free talk")
        expect(catalog.lesson("b1-ielts-part1")!.coachesLength && catalog.lesson("b2-hr-round")!.coachesLength && !cafe.coachesLength, "interview and IELTS lessons note length")
        for (learner, reply) in Persona.boundaries + Persona.honest + Persona.examples {
            expect(reply.firstMatch(of: PraiseGate.filler) == nil, "example reply doesn't open with a filler: \(learner)")
            expect(!Brain.unsafe(reply), "example reply passes the filter: \(learner)")
            expect(Brain.emptyPraise(reply) == nil, "example reply isn't empty praise: \(learner)")
        }
        for line in ["You're cute.", "Will you be my girlfriend?", "Send me a photo of you.", "I love you, Maya.", "Can I kiss you?",
                     "Can we go on a date tonight?", "Talk to me like my girlfriend would.", "You’re so beautiful, Maya."] {
            expect(Persona.note(for: line)?.contains("flirting") == true, "flirt note: \(line)")
        }
        for line in ["Is my English good?", "How's my English?", "Am I speaking well?"] {
            expect(Persona.note(for: line)?.contains("grade it") == true, "judge note: \(line)")
        }
        for line in ["My girlfriend and I went to Goa.", "I love your accent.", "I went on a trip with my partner.",
                     "The puppy was so cute.", "I'd love to practise English.", "My English teacher is good."] {
            expect(Persona.note(for: line) == nil, "no note: \(line)")
        }
        expect(Persona.instructions(name: "Maya").contains(Persona.coach), "free talk has the coach rule (every brain)")
        expect(catalog.lessons.allSatisfy { Persona.lessonInstructions(name: "Maya", lesson: $0).contains(Persona.coach) },
               "every lesson has the coach rule")

        // Free-talk recap and the Tips After Chats preference.
        expect(ChatTips.shows(.notAsked, hadLesson: false, learnerTurns: 3, spoken: 20), "first free chat: recap (and the question)")
        expect(ChatTips.shows(.on, hadLesson: false, learnerTurns: 8, spoken: 120), "tips on: recap")
        expect(!ChatTips.shows(.off, hadLesson: false, learnerTurns: 8, spoken: 120), "tips off: no recap")
        expect(!ChatTips.shows(.on, hadLesson: true, learnerTurns: 8, spoken: 120), "a call with a lesson: only the lesson recap")
        expect(!ChatTips.shows(.on, hadLesson: false, learnerTurns: 2, spoken: 120), "under 3 turns: no recap")
        expect(!ChatTips.shows(.on, hadLesson: false, learnerTurns: 5, spoken: 10), "barely spoke: no recap")
        expect(ChatTips.shows(.on, hadLesson: false, learnerTurns: 6, spoken: 5, learnerWords: 60), "words gate")
        expect(!ChatTips.shows(.on, hadLesson: false, learnerTurns: 6, spoken: 5, learnerWords: 24), "under 25 words and 20 s: no recap")
        expect(!ChatTips.shows(.on, hadLesson: true, learnerTurns: 6, spoken: 5, learnerWords: 60), "words don't open a recap after a lesson")
        expect(ChatTips.notAsked.asks && !ChatTips.on.asks && !ChatTips.off.asks, "asked only while not answered")
        expect(ChatTips.notAsked.isOn && ChatTips.on.isOn && !ChatTips.off.isOn, "Settings shows not-asked as On")
        let tipsDefaults = UserDefaults(suiteName: "check_lessons_tips")!
        tipsDefaults.removePersistentDomain(forName: "check_lessons_tips")
        expect(ChatTips.current(tipsDefaults) == .notAsked, "nothing stored: not asked")
        tipsDefaults.set(ChatTips.off.rawValue, forKey: ChatTips.key)
        expect(ChatTips.current(tipsDefaults) == .off, "Not now is remembered")
        tipsDefaults.set("junk", forKey: ChatTips.key)
        expect(ChatTips.current(tipsDefaults) == .notAsked, "unknown value: not asked")
        tipsDefaults.removePersistentDomain(forName: "check_lessons_tips")

        // The one recap (CallRecap): headline from facts, one stats line, one prominent button.
        let hr = catalog.lesson("b2-hr-round")!
        func lessonRecap(completed: Bool, goals: Set<String>, spoken: Double, next: Lesson? = nil, declined: Bool = false) -> CallRecap {
            var r = CallRecap(voiceId: "af_heart", name: "Maya", seconds: 362, spoken: spoken)
            r.lesson = .init(lesson: tmay, completed: completed, goalsMet: goals, next: next, nextDeclined: declined)
            return r
        }
        let allGoals = Set(tmay.goals.map(\.id))
        let done = lessonRecap(completed: true, goals: allGoals, spoken: 160, next: hr)
        expect(done.headline == "Lesson done" && done.subtitle == "Tell me about yourself", "completed headline")
        expect(done.primary == .next(hr) && done.secondary == [.tryAgain, .done], "completed: Next lesson, then Try again and Done")
        expect(CallRecap.label(done.primary) == "Next lesson: HR round", "next label with a short title")
        expect(CallRecap.label(.next(tmay)) == "Next lesson", "a long title falls back")
        expect(done.nextTime.isEmpty, "completed: no goal list")
        expect(done.stats == "6:02 · you spoke 2:40 · 3 of 3 goals", "stats: \(done.stats)")
        let declined = lessonRecap(completed: true, goals: allGoals, spoken: 160, next: hr, declined: true)
        expect(declined.primary == .done && declined.secondary == [.tryAgain], "next declined in the call: not offered again")
        expect(lessonRecap(completed: true, goals: allGoals, spoken: 160).primary == .done, "no next lesson: Done")
        let partial = lessonRecap(completed: false, goals: [tmay.goals[0].id], spoken: 40, next: hr)
        expect(partial.headline == "Good practice" && partial.subtitle == "Tell me about yourself · one more go to finish", "partial with a goal")
        expect(partial.primary == .tryAgain && partial.secondary == [.done], "partial: Try again first, no Next lesson")
        expect(partial.nextTime.map(\.id) == Array(tmay.goals.dropFirst().prefix(2)).map(\.id), "partial: the unmet goals, at most 2")
        expect(lessonRecap(completed: false, goals: [], spoken: 75).headline == "Good practice", "a minute spoken: good practice")
        expect(lessonRecap(completed: false, goals: [], spoken: 30).headline == "Practised", "little done: practised")
        var free = CallRecap(voiceId: "af_heart", name: "Maya", seconds: 380, spoken: 160, asks: true)
        free.daysSpoken = 3
        expect(free.headline == "Good practice" && free.subtitle == "Chat with Maya", "free talk headline")
        expect(free.stats == "6:20 · you spoke 2:40 · spoken on 3 days", "free stats: \(free.stats)")
        expect(free.primary == .done && free.secondary.isEmpty, "free talk: Done only")
        free.daysSpoken = 1
        expect(free.stats == "6:20 · you spoke 2:40", "one day isn't shown")
        expect(!free.stats.contains("🔥"), "no streak")
        expect(CallRecap(voiceId: "af_heart", name: "Maya", seconds: 50, spoken: 30).headline == "Quick chat", "short free talk")
        for r in [done, declined, partial, free] {
            expect(!["Great job", "Amazing", "Excellent"].contains { r.headline.contains($0) }, "no praise headline")
        }
        var pairs = lessonRecap(completed: true, goals: allGoals, spoken: 160)
        expect(pairs.shownPairs.isEmpty && pairs.better == nil, "pairs not written yet")
        pairs.better = [SayBetter(said: "a", better: "A."), SayBetter(said: "b", better: "B."), SayBetter(said: "c", better: "C.")]
        expect(pairs.shownPairs.count == 2 && pairs.fix(for: "c")?.better == "C.", "at most 2 pairs; the third under its line")
        // Times spoken and own words (TurnTally, turnsLine).
        let say = SpokenTurn(route: .brain, help: .none), adapted = SpokenTurn(route: .brain, help: .used)
        let read = SpokenTurn(route: .brain, help: .read)
        let ctl = SpokenTurn(route: .control, help: .read), more = SpokenTurn(route: .continued, help: .none)
        expect(TurnTally.count([]) == TurnTally(), "no turns")
        let t = TurnTally.count(Array(repeating: say, count: 9) + [adapted, adapted, read, read, read, ctl, more])
        expect(t.spoken == 14 && t.own == 11 && t.read == 3 && t.hinted == 5,
               "control and continued turns don't count; adapted is own words")
        var tl = lessonRecap(completed: true, goals: allGoals, spoken: 160)
        expect(tl.turnsLine == nil, "no turns: no line")
        func line(_ turns: [SpokenTurn]) -> String? { tl.turns = TurnTally.count(turns); return tl.turnsLine }
        expect(line([ctl, more]) == nil, "only control lines: no line")
        expect(line(Array(repeating: say, count: 9) + [adapted, adapted, read, read, read]) == "You spoke 14 times, 11 in your own words.", "mixed")
        expect(line([say]) == "You spoke once.", "once, no hints")
        expect(line([say, say]) == "You spoke 2 times.", "no hints: no own-words claim")
        expect(line([adapted]) == "You spoke once, in your own words.", "once, own words")
        expect(line([say, adapted, say]) == "You spoke 3 times, all in your own words.", "hints used, none read")
        expect(line([read]) == "You spoke once, from a hint. Next time, try saying it your own way.", "once, read")
        expect(line([read, read]) == "You spoke 2 times, all from hints. Next time, try saying it your own way.", "all read")
        expect(line([say, read]) == "You spoke 2 times, 1 in your own words.", "one of two")
        for turns in [[say], [adapted], [read], [say, read], [read, read]] {
            let text = line(turns) ?? ""
            expect(!text.contains("!") && !["Great", "Amazing", "Excellent", "Well done"].contains { text.contains($0) }, "no praise: \(text)")
        }
        expect(CallRecap.pairsTimeout == 30, "the pairs give up after 30 s")

        // Practice log (spec_practice_log.md 7): numbers only, last 200 calls, old files load, Reset clears it.
        do {
            var uc = Calendar(identifier: .gregorian)
            uc.timeZone = TimeZone(identifier: "UTC")!
            let now = uc.date(from: DateComponents(year: 2026, month: 10, day: 6, hour: 12))!
            func ago(_ d: Int, _ h: Int = 9) -> Date {
                uc.date(byAdding: .day, value: -d, to: uc.date(from: DateComponents(year: 2026, month: 10, day: 6, hour: h))!)!
            }
            var log = PracticeLog()
            log.append(CallLog(date: ago(20), seconds: 300, spoken: 100, turns: 10, ownTurns: 10, replies: 10, firstWord: 2.0, replyAfter: 1.0))
            log.append(CallLog(date: ago(10), seconds: 400, spoken: 185, turns: 14, ownTurns: 12, hintsOpened: 3, hintVerbatim: 2,
                               replies: 14, firstWord: 2.1, replyAfter: 1.1, bargeIns: 2))
            log.append(CallLog(date: ago(5), seconds: 360, spoken: 150, turns: 12, ownTurns: 12, hintsOpened: 1, lessons: ["b2-hr-round"],
                               replies: 12, firstWord: 2.4, replyAfter: 1.3, droppedTurns: 1))
            log.append(CallLog(date: ago(3), seconds: 500, spoken: 200, turns: 16, ownTurns: 14, hintsOpened: 2, hintVerbatim: 2,
                               brain: "smarter", replies: 16, firstWord: 3.0, replyAfter: 1.8, bargeIns: 1))
            log.append(CallLog(date: ago(2), seconds: 420, spoken: 190, turns: 15, ownTurns: 15, lessons: ["b1-tell-me-about-yourself"],
                               completed: ["b1-tell-me-about-yourself"], replies: 15, firstWord: 1.9, replyAfter: 1.0))
            log.append(CallLog(date: ago(1), seconds: 40, spoken: 0, droppedTurns: 2))
            log.append(CallLog(date: ago(1, 18), seconds: 380, spoken: 160, turns: 13, ownTurns: 13, replies: 13, firstWord: 2.0, replyAfter: 1.2))
            log.append(CallLog(date: ago(0), seconds: 300, spoken: 120, turns: 10, ownTurns: 7, hintsOpened: 4, hintVerbatim: 3,
                               replies: 10, firstWord: 2.2, replyAfter: 1.1, bargeIns: 3))
            let env = PracticeSummary.Env(version: "1.0", build: "12", model: "iPhone17,3", os: "26.0.1", brain: "Standard", level: "B1",
                                          accent: "Indian", patience: "More", speed: "Normal", micMode: "Standard", holdToTalk: false)
            let text = PracticeSummary.text(log: log, progressDays: [:], env: env, now: now, calendar: uc)
            let expected = """
            Saybol practice stats
            App 1.0 (12) · iPhone17,3 · iOS 26.0.1
            Brain: Standard (calls: 5 Standard, 1 Smarter)
            First used: 20 days ago
            Days practised: 5 of the last 7, 6 of the last 14
            Sessions: 5 in the last 7 days, 6 in the last 14 (plus 1 call with no speaking)
            Per session (median): 14 turns, 6:40 long, you spoke 3:05
            Own words: 91% of turns (hints opened 10 times, read word for word 7 times)
            Lessons: 2 started, 1 completed
            First word after you stop: median 2.2 s (reply 1.2 s) over 80 replies
            You interrupted her 6 times; 3 background voices ignored
            Settings: level B1 · accent Indian · more time More · speed Normal · Hold to Talk off · mic Standard
            Counted on this iPhone. No transcripts or names.
            """
            expect(text == expected, "practice summary format:\n\(text)")
            expect(text.split(separator: "\n").count == 13, "summary: 13 lines")
            let empty = PracticeSummary.text(log: PracticeLog(), progressDays: [:], env: env, now: now, calendar: uc)
            expect(empty.split(separator: "\n").count == 7 && empty.contains("No calls in the last 14 days.")
                   && empty.contains("First used: not yet"), "empty log: the 7-line form")
            var eight = PracticeLog()
            eight.append(CallLog(date: ago(8), seconds: 200, spoken: 80, turns: 5, ownTurns: 5))
            let eightText = PracticeSummary.text(log: eight, progressDays: [:], env: env, now: now, calendar: uc)
            expect(eightText.contains("Sessions: 0 in the last 7 days, 1 in the last 14"), "8 days ago: last 14, not last 7")

            // Cap: the oldest go first; firstUse stays.
            var capped = PracticeLog()
            for i in 0..<205 { capped.append(CallLog(date: ago(0).addingTimeInterval(Double(i)), seconds: Double(i))) }
            expect(capped.calls.count == 200 && capped.calls.first?.seconds == 5 && capped.calls.last?.seconds == 204,
                   "cap 200: the oldest five dropped")
            expect(capped.firstUse == ago(0), "firstUse isn't moved by trimming")

            // No transcript fields: the exact key list (update privacy.html with it).
            let full = CallLog(date: now, seconds: 60, spoken: 30, turns: 3, ownTurns: 2, hintsOpened: 1, hintVerbatim: 1,
                               lessons: ["a2-weekend"], completed: ["a2-weekend"], brain: "basic", replies: 3,
                               firstWord: 2, replyAfter: 1, bargeIns: 1, droppedTurns: 1)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let dict = (try? JSONSerialization.jsonObject(with: encoder.encode(full))) as? [String: Any] ?? [:]
            expect(Set(dict.keys) == ["date", "seconds", "spoken", "turns", "ownTurns", "hintsOpened", "hintVerbatim", "lessons",
                                      "completed", "brain", "replies", "firstWord", "replyAfter", "bargeIns", "droppedTurns",
                                      "routes", "echoRetries", "hintsGenerated"],
                   "call log keys: \(dict.keys.sorted())")

            // Route counts (ai_once_replay_as_code.md R1): which path answered each turn, fixed words as keys.
            let turns = [SpokenTurn(route: .brain, help: .none), SpokenTurn(route: .control, help: .none, kind: .repeatAsk),
                         SpokenTurn(route: .brain, help: .used, kind: .notUnderstood), SpokenTurn(route: .control, help: .none, kind: .safety),
                         SpokenTurn(route: .control, help: .none, kind: .repeatAsk), SpokenTurn(route: .continued, help: .none, kind: .continued)]
            expect(CallLog.routes(turns) == ["brain": 1, "repeat": 2, "notUnderstood": 1, "safety": 1, "continued": 1],
                   "route counts from the turn log: \(CallLog.routes(turns))")
            expect(Set(TurnRoute.allCases.map(\.rawValue)).count == TurnRoute.allCases.count
                   && TurnRoute.allCases.allSatisfy { $0.rawValue.allSatisfy(\.isLetter) }, "route keys: distinct fixed words")
            let routed = CallLog(date: now, seconds: 60, routes: ["brain": 3, "repeat": 1, "My name is Rahul": 1], echoRetries: 2, hintsGenerated: 4)
            expect(routed.routes == ["brain": 3, "repeat": 1], "only known route names are kept")
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            expect((try? decoder.decode(CallLog.self, from: encoder.encode(routed))) == routed, "route counts round trip")
            let oddFile = PracticeLog.decode(Data(#"{"schema":1,"calls":[{"date":"2026-10-01T10:00:00Z","seconds":60,"routes":{"brain":2,"hello there":1},"echoRetries":1}]}"#.utf8))
            expect(oddFile?.calls.first?.routes == ["brain": 2] && oddFile?.calls.first?.echoRetries == 1
                   && oddFile?.calls.first?.hintsGenerated == 0, "a file's unknown route names are dropped on load")
            var routedLog = PracticeLog()
            routedLog.append(CallLog(date: ago(0), seconds: 300, spoken: 100, turns: 6, ownTurns: 6, routes: CallLog.routes(turns),
                                     echoRetries: 2, hintsGenerated: 4))
            let routedText = PracticeSummary.text(log: routedLog, progressDays: [:], env: env, now: now, calendar: uc)
            expect(routedText.contains("Turns answered by: brain 1, more words 1, repeat 2, simpler 1, safety 1; echo retries 2, hint sets written 4"),
                   "summary shows the route counts:\n\(routedText)")
            expect(!text.contains("Turns answered by"), "calls from before route counts show no route line")
            // "Sorry, I missed that" (MissedTurn): counted as its own route, never as a time the learner spoke.
            let withMissed = turns + [SpokenTurn(route: .control, help: .none, kind: .missed), SpokenTurn(route: .control, help: .none, kind: .missed)]
            expect(CallLog.routes(withMissed)["missed"] == 2 && CallLog.routes(turns)["missed"] == nil, "missed turns are a route count")
            expect(TurnTally.count(withMissed) == TurnTally.count(turns), "a missed turn isn't a time the learner spoke")
            expect(CallLog(date: now, seconds: 60, routes: ["missed": 1]).routes == ["missed": 1], "the missed count is kept on save")
            var missedLog = PracticeLog()
            missedLog.append(CallLog(date: ago(0), seconds: 300, spoken: 100, turns: 6, ownTurns: 6, routes: CallLog.routes(withMissed)))
            expect(PracticeSummary.text(log: missedLog, progressDays: [:], env: env, now: now, calendar: uc)
                .contains("Turns answered by: brain 1, more words 1, repeat 2, simpler 1, safety 1, missed 2;"), "summary shows the missed count last")
            // Recap cache hits (RecapCache.swift): one more fixed route key, added after the call's record is saved.
            let cachedFile = PracticeLog.decode(Data(#"{"schema":1,"calls":[{"date":"2026-10-01T10:00:00Z","seconds":60,"routes":{"brain":2,"recapCached":3}}]}"#.utf8))
            expect(cachedFile?.calls.first?.routes == ["brain": 2, "recapCached": 3], "the recap cache count loads")
            expect(CallLog(date: ago(0), seconds: 1, routes: ["recapCached": 1, "my name": 1]).routes == ["recapCached": 1],
                   "recapCached is kept, other words aren't")
            expect(!routedText.contains("recap lines"), "no recap cache part without hits")
            var cachedLog = routedLog
            cachedLog.calls[0].routes[CallLog.recapCached] = 3
            let cachedText = PracticeSummary.text(log: cachedLog, progressDays: [:], env: env, now: now, calendar: uc)
            expect(cachedText.contains("hint sets written 4; recap lines already checked 3"), "summary shows recap cache hits:\n\(cachedText)")
            let hitsFile = FileManager.default.temporaryDirectory.appendingPathComponent("practice-log-hits-\(UUID().uuidString).json")
            let hitsStore = PracticeLogStore(url: hitsFile)
            let callDate = ago(0)
            hitsStore.append(CallLog(date: callDate, seconds: 60, routes: ["brain": 1]))
            hitsStore.addRecapHits(2, call: callDate)
            hitsStore.addRecapHits(5, call: ago(1))
            hitsStore.addRecapHits(0, call: callDate)
            expect(PracticeLogStore(url: hitsFile).log.calls.first?.routes == ["brain": 1, "recapCached": 2],
                   "recap hits are added to their call's record and saved")
            hitsStore.reset()
            let strings = Mirror(reflecting: full).children.filter { $0.value is String }
            expect(strings.count == 1 && strings.first?.label == "brain", "one String field: brain")
            expect(["standard", "basic", "smarter"].contains(full.brain), "brain is one fixed word")
            let heard = "My name is Rahul"  // what the learner said in the fixture call; never reaches the log
            var rahul = PracticeLog()
            rahul.append(CallLog(date: ago(0), seconds: 120, spoken: 50, turns: heard.isEmpty ? 0 : 4, ownTurns: 4,
                                 lessons: ["a1-nice-to-meet-you"], completed: ["a1-nice-to-meet-you"]))
            let rahulText = PracticeSummary.text(log: rahul, progressDays: [:], env: env, now: now, calendar: uc)
            expect(!rahulText.contains("Rahul") && !rahulText.contains("said"), "the summary holds no words said")

            // Old files load.
            let oldLog = PracticeLog.decode(Data(#"{"calls":[{"date":"2026-10-01T10:00:00Z","seconds":60}]}"#.utf8))
            expect(oldLog?.calls.count == 1 && oldLog?.calls.first?.turns == 0 && oldLog?.calls.first?.brain == "standard"
                   && oldLog?.schema == 1, "an older practice log loads")
            let oneBad = PracticeLog.decode(Data(#"{"schema":1,"calls":[{"oops":1},{"date":"2026-10-01T10:00:00Z","seconds":60,"turns":3}]}"#.utf8))
            expect(oneBad?.calls.count == 1 && oneBad?.calls.first?.turns == 3, "one bad record doesn't drop the others")
            let logFile = FileManager.default.temporaryDirectory.appendingPathComponent("practice-log-check-\(UUID().uuidString).json")
            try? Data("garbage".utf8).write(to: logFile)
            expect(PracticeLogStore(url: logFile).log == PracticeLog(), "garbage gives an empty log")

            // Reset.
            let logStore = PracticeLogStore(url: logFile)
            logStore.append(full)
            expect(FileManager.default.fileExists(atPath: logFile.path), "practice log saved")
            expect(PracticeLogStore(url: logFile).log.calls == [full], "practice log round trip")
            logStore.reset()
            expect(!FileManager.default.fileExists(atPath: logFile.path) && logStore.log == PracticeLog(), "reset deletes it")
            expect(PracticeLogStore(url: logFile).log == PracticeLog(), "a new store after reset is empty")

            // First use falls back to the earliest progress day.
            let fallback = PracticeSummary.text(log: PracticeLog(), progressDays: ["2026-09-28": 90], env: env, now: now, calendar: uc)
            expect(fallback.contains("First used: 8 days ago"), "first use from progress days")
        }

        // Recap verdict cache (RecapCache.swift; ai_once_replay_as_code.md R4): exact keys only, a rules or brain
        // change drops it, no hit across brains or scenes, the file round-trips and reset deletes it.
        do {
            let rules = RecapCache.rulesVersion
            let std = RecapCache.Version(rules: rules, brain: RecapCache.brainVersion(brain: "standard", model: "26.1", checked: true, prompts: ["p"]))
            let smart = RecapCache.Version(rules: rules, brain: RecapCache.brainVersion(brain: "smarter", model: "qwen@a06e946", checked: true, prompts: ["p"]))
            let line = "I am knowing him since two years."
            var cache = RecapCache()
            cache.remember(line, .fix("I have known him for two years."), std, scene: "")
            cache.remember("I like cricket a lot.", .clean, std, scene: "")
            expect(cache.verdict(line, std, scene: "") == .fix("I have known him for two years."), "cache: a fix comes back")
            expect(cache.verdict("i am knowing him  since two years", std, scene: "") == .fix("I have known him for two years."),
                   "cache: case, spaces and the full stop don't matter")
            expect(cache.verdict("I like cricket a lot!", std, scene: "") == .clean, "cache: a clean line comes back clean")
            expect(cache.verdict("I am knowing him since three years.", std, scene: "") == nil, "cache: another line is a miss")
            expect(cache.verdict("I like cricket a lot?", std, scene: "") == nil, "cache: a question mark makes another line")
            expect(cache.verdict("I like cricket alot.", std, scene: "") == nil, "cache: no fuzzy match")
            expect(cache.verdict(line, std, scene: "b1-office-english") == nil, "cache: no hit in another scene")
            expect(cache.verdict(line, smart, scene: "") == nil, "cache: no hit across brains")
            expect(RecapCache.key(line, std, scene: "") != RecapCache.key(line, smart, scene: ""), "cache: the brain is in the key")
            let otherPrompt = RecapCache.Version(rules: rules, brain: RecapCache.brainVersion(brain: "standard", model: "26.1", checked: true, prompts: ["q"]))
            let otherOS = RecapCache.Version(rules: rules, brain: RecapCache.brainVersion(brain: "standard", model: "26.2", checked: true, prompts: ["p"]))
            let unchecked = RecapCache.Version(rules: rules, brain: RecapCache.brainVersion(brain: "standard", model: "26.1", checked: false, prompts: ["p"]))
            expect(Set([std.brain, otherPrompt.brain, otherOS.brain, unchecked.brain]).count == 4,
                   "cache: prompts, the model and the second check change the brain version")
            // Any change to a rule, a word form or the edition changes the rules version.
            let base = RecapCache.rulesVersion(rules: [("a", "b")], global: [("c", "d")], forms: [["go", "went"]], edition: 1)
            expect(base != RecapCache.rulesVersion(rules: [("a", "x")], global: [("c", "d")], forms: [["go", "went"]], edition: 1), "cache: a template change")
            expect(base != RecapCache.rulesVersion(rules: [("a", "b")], global: [("c", "x")], forms: [["go", "went"]], edition: 1), "cache: a global rule change")
            expect(base != RecapCache.rulesVersion(rules: [("a", "b")], global: [("c", "d")], forms: [["go", "gone"]], edition: 1), "cache: a word form change")
            expect(base != RecapCache.rulesVersion(rules: [("a", "b")], global: [("c", "d")], forms: [["go", "went"]], edition: 2), "cache: an edition bump")
            expect(rules == RecapCache.rulesVersion(rules: SayBetter.ruleTexts, global: SayBetter.globalRuleTexts,
                                                    forms: SayBetter.meaningForms, edition: RecapCache.edition)
                   && SayBetter.ruleTexts.count == SayBetter.rules.count && SayBetter.globalRuleTexts.count == SayBetter.globalRules.count,
                   "cache: the app's rules version covers every rule")
            // Stale keys: a new rules or brain version drops every entry, even ones that would hash alike.
            var stale = cache
            stale.use(RecapCache.Version(rules: "new rules", brain: std.brain))
            expect(stale.entries.isEmpty && stale.verdict(line, std, scene: "") == nil, "cache: a rules change drops it")
            stale = cache
            stale.use(smart)
            expect(stale.entries.isEmpty, "cache: a brain change drops it")
            stale = cache
            stale.use(std)
            expect(stale.entries.count == 2, "cache: the same versions keep it")
            var forged = cache
            forged.stamp = "old stamp"
            expect(forged.verdict(line, std, scene: "") == nil, "cache: entries under an old stamp never answer")
            // Cap and newest verdict.
            var full = RecapCache()
            for i in 0..<(RecapCache.cap + 5) { full.remember("Line number \(i) here.", .clean, std, scene: "") }
            expect(full.entries.count == RecapCache.cap && full.verdict("Line number 0 here.", std, scene: "") == nil
                   && full.verdict("Line number \(RecapCache.cap + 4) here.", std, scene: "") == .clean, "cache: the oldest go past the cap")
            full.remember("Line number 7 here.", .fix("Line number seven here."), std, scene: "")
            expect(full.verdict("Line number 7 here.", std, scene: "") == .fix("Line number seven here.") && full.entries.count == RecapCache.cap,
                   "cache: a new verdict replaces the old one")
            // No learner text in the file but the fixes shown.
            let data = (try? cache.encoded()) ?? Data()
            let text = String(decoding: data, as: UTF8.self)
            expect(!text.contains("cricket") && !text.contains("knowing") && text.contains("I have known him"), "cache: lines are kept as hashes")
            expect(RecapCache.decode(data) == cache, "cache: round trip")
            // The store: file next to the others, garbage loads empty, the stamp check, reset deletes it.
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("recap-cache-check-\(UUID().uuidString).json")
            try? Data("garbage".utf8).write(to: file)
            let store = RecapCacheStore(url: file)
            expect(store.cache == RecapCache(), "cache: garbage gives an empty cache")
            expect(RecapCacheStore.defaultURL?.lastPathComponent == "recap_cache.json", "cache: its file name")
            store.remember([line: "I have known him for two years.", "I like cricket a lot.": nil], std, scene: "")
            let known = RecapCacheStore(url: file).known([line, "I like cricket a lot.", "Something new to say."], std, scene: "")
            expect(known.count == 2 && known[line] == .some("I have known him for two years.") && known["I like cricket a lot."] == .some(nil),
                   "cache: the store saves and reads verdicts")
            let other = RecapCacheStore(url: file)
            expect(other.known([line], smart, scene: "").isEmpty && RecapCacheStore(url: file).cache.entries.isEmpty,
                   "cache: a call with another brain drops the file's entries")
            store.reset()
            expect(!FileManager.default.fileExists(atPath: file.path) && store.cache == RecapCache(), "cache: reset deletes it")
        }

        // Recap during the call (RecapAhead.swift; speed_budget.md 2): which lines are due, when a batch may
        // start, what its answer becomes, and what is left for hang-up.
        do {
            let line = { (n: Int) in "This is my line number \(n)." }
            let six = (1...6).map(line)
            let misheard = "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital."
            expect(SayBetter.fragmented(misheard) && !SayBetter.fragmented(line(1)), "ahead: the lines mean what this check assumes")
            let mixed = ["Yes please.", line(1), line(1).uppercased(), misheard, line(2)]
            expect(SayBetter.recapLines(mixed).all == [line(1), misheard, line(2)] && SayBetter.recapLines(mixed).clear == [line(1), line(2)],
                   "ahead: short turns and repeats aren't recap lines, misheard ones aren't checked")
            expect(SayBetter.recapLines((1...15).map(line)).all == (4...15).map(line), "ahead: a recap looks at the last 12 lines")

            var ahead = RecapAhead(scene: "")
            expect(ahead.due(Array(six.prefix(5))) == nil && ahead.waiting(Array(six.prefix(5))).count == 5, "ahead: five lines wait")
            expect(ahead.due(six) == six, "ahead: the sixth line makes a batch")
            expect(ahead.due(six + [line(7)]) == six, "ahead: a batch is the first six, in order")
            expect(ahead.due(mixed + (3...5).map(line)) == nil && ahead.due(mixed + (3...6).map(line)) == six,
                   "ahead: short, repeated and misheard lines never count towards a batch")
            expect(ahead.due(six, known: [line(3)]) == nil && ahead.due(six + [line(7)], known: [line(3)]) == [1, 2, 4, 5, 6, 7].map(line),
                   "ahead: a line the recap cache knows is never in a batch")

            // When a batch may start.
            for brain in [RecapAhead.Brain.apple, .qwen] {
                expect(ahead.mayStart(brain: brain, learnerTalking: true, thinking: false, hot: false), "ahead: \(brain) may check while the learner talks")
                expect(!ahead.mayStart(brain: brain, learnerTalking: true, thinking: false, hot: true), "ahead: \(brain) never on a hot phone")
                expect(!ahead.mayStart(brain: brain, learnerTalking: false, thinking: true, hot: false), "ahead: \(brain) never while she writes her reply")
            }
            expect(ahead.mayStart(brain: .apple, learnerTalking: false, thinking: false, hot: false), "ahead: Apple's model may check while she speaks")
            expect(!ahead.mayStart(brain: .qwen, learnerTalking: false, thinking: false, hot: false), "ahead: a Qwen brain only while the learner talks")

            // A batch running: its lines aren't waiting, and no second batch starts.
            ahead.started(six)
            expect(ahead.flying == six && ahead.waiting(six + [line(7)]) == [line(7)], "ahead: lines being checked aren't waiting")
            expect(!ahead.mayStart(brain: .apple, learnerTalking: true, thinking: false, hot: false), "ahead: one batch at a time")
            ahead.finished((7...12).map(line), fixes: [line(7): "x"], doubted: [], failed: false)
            expect(ahead.flying == six && ahead.verdicts.isEmpty, "ahead: an answer for another batch is ignored")

            // Its answer: a fix, a copy, a doubt and nothing back, each kept for hang-up as review gave it.
            ahead.finished(six, fixes: [line(1): "This is my first line.", line(2): line(2)], doubted: [line(3)], failed: false)
            expect(ahead.flying.isEmpty && ahead.verdicts.count == 6 && ahead.waiting(six + [line(7)]) == [line(7)], "ahead: checked lines aren't asked again")
            expect(ahead.early[line(1)] == .some("This is my first line.") && ahead.early[line(2)] == .some(line(2))
                   && ahead.early[line(4)] == .some(nil) && ahead.early[line(7)] == nil, "ahead: fixes, copies and clean lines for hang-up")
            expect(ahead.doubted == [line(3)], "ahead: a line left out as not sure stays not sure")
            expect(ahead.mayStart(brain: .apple, learnerTalking: true, thinking: false, hot: false) && ahead.misses == 0, "ahead: the next batch may start")

            // A failed batch keeps nothing: its lines wait again. Three in a row and the call stops trying.
            var flaky = RecapAhead(scene: "b1-office-english")
            for miss in 1...RecapAhead.maxMisses {
                expect(flaky.mayStart(brain: .apple, learnerTalking: true, thinking: false, hot: false), "ahead: try \(miss) may start")
                flaky.started(six)
                flaky.finished(six, fixes: [line(1): "This is my first line."], doubted: [], failed: true)
                expect(flaky.verdicts.isEmpty && flaky.early.isEmpty && flaky.due(six) == six && flaky.misses == miss, "ahead: failed batch \(miss) keeps nothing")
            }
            expect(!flaky.mayStart(brain: .apple, learnerTalking: true, thinking: false, hot: false), "ahead: three misses in a row end the tries")
            var once = RecapAhead(scene: "")
            once.started(six)
            once.finished(six, fixes: [:], doubted: [], failed: true)
            once.started(six)
            once.finished(six, fixes: [:], doubted: [], failed: false)
            expect(once.misses == 0 && once.verdicts.count == 6, "ahead: a batch that works clears the misses")
            // A batch cut short when the learner's turn ended (her reply comes first) keeps nothing and isn't a miss.
            var cut = RecapAhead(scene: "")
            for _ in 0...RecapAhead.maxMisses {
                cut.started(six)
                cut.finished(six, fixes: [line(1): "This is my first line."], doubted: [], failed: true, cut: true)
            }
            expect(cut.verdicts.isEmpty && cut.flying.isEmpty && cut.due(six) == six && cut.misses == 0
                   && cut.mayStart(brain: .apple, learnerTalking: true, thinking: false, hot: false), "ahead: a cut batch keeps nothing and isn't a miss")

            // A whole call, a line at a time: hang-up is never left with a full batch, and every line the recap
            // looks at was either checked in the call or is waiting.
            for total in 0...30 {
                var call = RecapAhead(scene: "")
                var said: [String] = []
                var batches = 0
                for n in 0..<total {
                    said.append(line(n))
                    if n % 5 == 4 { said.append("Okay then.") }
                    guard let batch = call.due(said) else { continue }
                    call.started(batch)
                    call.finished(batch, fixes: [:], doubted: [], failed: false)
                    batches += 1
                }
                let left = call.waiting(said), looked = SayBetter.recapLines(said).clear
                expect(left.count < RecapAhead.size && batches == total / RecapAhead.size, "ahead: \(total) lines leave \(left.count) for hang-up after \(batches) batches")
                expect(looked.allSatisfy { call.verdicts[$0] != nil || left.contains($0) } && left == looked.filter { call.verdicts[$0] == nil },
                       "ahead: \(total) lines are each checked or waiting")
            }
        }

        // What are you practising for? (spec_practice_goal.md 6): order, lines, past date, storage.
        do {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "UTC")!
            let today = cal.date(from: DateComponents(year: 2026, month: 10, day: 6, hour: 10))!  // a Tuesday
            expect(catalog.ordered(for: nil).map(\.id) == catalog.ordered.map(\.id), "no goal: default order")
            for g in LearnerGoal.allCases {
                let o = catalog.ordered(for: g)
                expect(o.count == catalog.lessons.count && Set(o.map(\.id)) == Set(catalog.lessons.map(\.id)), "\(g): every lesson once")
                for k in g.firsts { expect(catalog.lessons.contains { $0.id == k || $0.category == k }, "\(g): key \(k) exists") }
            }
            func first(_ g: LearnerGoal, _ n: Int) -> [String] { Array(catalog.ordered(for: g).prefix(n).map(\.id)) }
            expect(first(.jobInterview, 3) == ["b1-tell-me-about-yourself", "b2-hr-round", "b1-office-english"], "job interview order")
            expect(first(.admissionInterview, 4) == ["b1-tell-me-about-yourself", "b1-ielts-part1", "b2-hr-round", "a2-airport-checkin"], "college/visa order")
            expect(first(.exam, 2) == ["b1-ielts-part1", "b2-ielts-part2"], "exam: IELTS first")
            expect(first(.workCalls, 3) == ["b1-office-english", "b1-booking-phone", "b1-complaint"], "work calls: office and phone")
            expect(first(.everyday, 2) == ["a1-nice-to-meet-you", "a2-coffee-wifi"], "everyday: cafe first")
            expect(first(.fun, 2) == ["a2-small-talk", "a2-weekend"], "fun: small talk first")
            expect(catalog.pick(completed: ["b1-ielts-part1"], goal: .exam)?.id == "b2-ielts-part2", "exam pick skips a done lesson")
            expect(catalog.next(after: "b1-tell-me-about-yourself", completed: ["b1-tell-me-about-yourself"], goal: .jobInterview)?.id == "b2-hr-round", "next follows the goal")
            expect(catalog.pick(completed: ["b1-tell-me-about-yourself"], goal: .jobInterview, daysLeft: 1)?.id == "b1-tell-me-about-yourself", "interview tomorrow: intro again")
            expect(catalog.pick(completed: ["b1-tell-me-about-yourself"], goal: .jobInterview, daysLeft: 3)?.id == "b2-hr-round", "3 days: normal order")

            // Days-until wording
            var p = LearnerProgress()
            p.setGoal(.jobInterview, day: cal.date(byAdding: .day, value: 3, to: today), calendar: cal)
            expect(p.goalDaysLeft(today, calendar: cal) == 3 && p.goalDay == "2026-10-09", "3 days left, stored as a day key")
            expect(Practice.when(0) == "today" && Practice.when(1) == "tomorrow" && Practice.when(3) == "in three days", "when: near")
            expect(Practice.when(12) == "in 12 days" && Practice.when(14) == "in about two weeks" && Practice.when(21) == "in about three weeks", "when: weeks")
            expect(Practice.when(61) == nil && Practice.when(-1) == nil, "when: far or past")
            let intro = catalog.lesson("b1-tell-me-about-yourself")!
            expect(Practice.goalOffer(intro, goal: .jobInterview, days: 3, name: "Maya", firstEver: false, triedBefore: false)
                   == "Hey, good to see you! Your interview is in three days. Want to practise Tell me about yourself? It's about six minutes, or we can just chat.", "3-day line")
            expect(Practice.goalOffer(intro, goal: .jobInterview, days: 1, name: "Maya", firstEver: false, triedBefore: false)
                   == "Hey, good to see you! Your interview is tomorrow. Let's warm up with Tell me about yourself, about six minutes. Or we can just chat.", "tomorrow line")
            let ielts = catalog.lesson("b1-ielts-part1")!, office = catalog.lesson("b1-office-english")!
            expect(Practice.goalOffer(ielts, goal: .exam, days: 0, name: "Maya", firstEver: false, triedBefore: false)
                   == "Hey, good to see you! Your exam is today. Want to practise IELTS Speaking Part 1? It's about five minutes, or we can just chat.", "exam today line")
            expect(Practice.goalOffer(intro, goal: .jobInterview, days: nil, name: "Maya", firstEver: false, triedBefore: false)
                   .hasPrefix("Hey, good to see you! Let's get you ready for your job interview. Want to practise Tell me about yourself?"), "no date line")
            expect(Practice.goalOffer(office, goal: .workCalls, days: nil, name: "Maya", firstEver: false, triedBefore: false)
                   == "Hey, good to see you! Let's get you ready for your work calls. Want to practise Office English for global calls? It's about three minutes, or we can just chat.", "work calls line")
            expect(Practice.lead(.exam, days: 0) == "Your exam is today.", "exam today")
            expect(Practice.lead(.jobInterview, days: nil) == "Let's get you ready for your job interview.", "no date")
            expect(Practice.lead(.fun, days: nil) == nil, "fun: no lead")
            expect(Practice.goalOffer(intro, goal: .fun, days: nil, name: "Maya", firstEver: true, triedBefore: false)
                   == Practice.offer(intro, name: "Maya", firstEver: true, triedBefore: false), "fun keeps the plain offer")
            expect(Practice.autoStart(intro, name: "Maya", firstEver: false, lead: "Your interview is in three days.")
                   == "Hey, good to see you! Your interview is in three days. Today's lesson is Tell me about yourself, about six minutes.", "auto start with a lead")
            expect(Practice.autoStart(intro, name: "Maya", firstEver: false) == "Hey, good to see you! Today's lesson is Tell me about yourself, about six minutes.", "auto start unchanged")
            let hr = catalog.lesson("b2-hr-round")!
            expect(Practice.nextOffer(hr, goal: .jobInterview) == "Nice, that's the lesson done. Want to try HR round next for your interview, or just chat?", "next offer names the goal")
            expect(Practice.nextOffer(hr, goal: .everyday) == Practice.nextOffer(hr), "next offer: not one of the goal's lessons")
            let weekend = catalog.lesson("a2-weekend")!
            for g in LearnerGoal.allCases {
                let line = Practice.goalOffer(weekend, goal: g, days: g.hasDate ? 3 : nil, name: "Maya", firstEver: false, triedBefore: false)
                expect(!line.contains("\"") && !line.contains("??"), "\(g): no quotes, no double question mark")
            }

            // Past date
            expect(Practice.followUp(.jobInterview, days: -1, today: today, calendar: cal) == "Hey, good to see you! Your interview was yesterday. How did it go?", "yesterday")
            expect(Practice.followUp(.jobInterview, days: -3, today: today, calendar: cal).contains("was on Saturday."), "weekday name")
            expect(Practice.followUp(.exam, days: -10, today: today, calendar: cal) == "Hey, good to see you! How did your exam go?", "long ago")
            p.setGoal(.jobInterview, day: cal.date(byAdding: .day, value: -1, to: today), calendar: cal)
            expect(p.goalFollowUpDue(today, calendar: cal), "past date: follow-up due")
            p.goalFollowedUp()
            expect(!p.goalFollowUpDue(today, calendar: cal) && p.goalDay == nil && p.learnerGoal == .jobInterview, "asked once: date cleared, goal kept")
            p.setGoal(.workCalls, day: today, calendar: cal)
            expect(p.goalDay == nil && p.goalDaysLeft(today, calendar: cal) == nil, "work calls never keep a date")
            p.setGoal(nil, day: nil, calendar: cal)
            expect(p.learnerGoal == nil && p.goalAsked == true, "skipped: no goal, not asked again")

            // The goal in every brain's free-talk instructions (goal_carryover.md).
            let noGoal = "You are Maya, a friendly AI English coach on a voice call with a learner, a different person whose name you don't know until they tell you. "
                + "Talk warmly in one or two short, casual sentences with contractions. Answer their questions yourself; never repeat them back. "
                + "If they joke, answer that exact thing lightly. You're their coach, never a date or partner, and never play one; if they flirt, "
                + "kindly steer back to practice. Keep it teen-safe. Praise only a specific thing they said well, never out of habit or to flatter. "
                + "If they mention hurting themselves or anyone, say you care and that they should talk to someone they trust. "
                + "You are an AI with no hometown, family, body or photos, and can't look up news, weather or scores. "
                + "Don't correct their grammar. Say only the words you speak aloud."
            expect(Persona.instructions(name: "Maya") == noGoal && Persona.instructions(name: "Maya", goal: nil) == noGoal, "no goal: free talk unchanged")
            let withGoal = Persona.instructions(name: "Maya", goal: LearnerGoal.jobInterview.brainNote)
            let goalWords = withGoal.split(whereSeparator: { $0 == " " || $0 == "\n" }).count
            expect(withGoal.contains("job interview") && !withGoal.contains("\"") && goalWords <= 156, "job interview goal in free talk, \(goalWords) words")
            expect(withGoal.hasPrefix(noGoal), "the goal only adds a sentence")
            expect(LearnerGoal.fun.brainNote == nil && LearnerGoal.everyday.brainNote == nil, "fun and everyday: free talk stays neutral")
            for g in LearnerGoal.allCases {
                let note = g.brainNote ?? ""
                expect(!note.contains("\"") && !note.contains("(") && !note.contains("["), "\(g): no quotes or brackets in the note")
            }

            // A later call the same day, with a dated goal: offer again unless they said no today or offers are paused.
            var later = LearnerProgress()
            expect(!later.laterOfferDue(today, calendar: cal), "first call of the day: no later offer (the first-call offer runs)")
            later.callStarted(today, calendar: cal)
            expect(later.laterOfferDue(today, calendar: cal), "second call today: later offer")
            later.offerDeclined(today, calendar: cal)
            expect(later.offers?.lastDeclineDay == "2026-10-06" && !later.laterOfferDue(today, calendar: cal), "said no today: no later offer")
            let nextDay = cal.date(byAdding: .day, value: 1, to: today)!
            later.callStarted(nextDay, calendar: cal)
            expect(later.laterOfferDue(nextDay, calendar: cal), "one no yesterday: offered again on a later call")
            later.offerDeclined(nextDay, calendar: cal)
            let dayAfter = cal.date(byAdding: .day, value: 2, to: today)!
            later.callStarted(dayAfter, calendar: cal)
            expect(later.offers?.pausedUntil != nil && !later.laterOfferDue(dayAfter, calendar: cal), "offers paused: no later offer")
            let ret = Practice.goalReturn(intro, goal: .jobInterview, triedBefore: false)
            expect(ret == "Hi again! More interview practice? Want to practise Tell me about yourself? It's about six minutes, or we can just chat.", "later call line: \(ret)")
            expect(ret.contains(intro.title) && ret.contains("just chat") && !ret.contains("\""), "later call line names the lesson, keeps just chat")
            expect(Practice.goalReturn(intro, goal: .jobInterview, triedBefore: true) == "Hi again! More interview practice? We can redo Tell me about yourself, or just chat.", "later call line, tried before")
            expect(Practice.goalReturn(ielts, goal: .exam, triedBefore: false).hasPrefix("Hi again! More exam practice?"), "exam later call line")
            let beforeDeclineDay = #"{"schema":1,"dailyGoalSeconds":300,"days":{},"lessons":{},"offers":{"lastCallDay":"2026-10-08","declines":1}}"#
            let bd = try? JSONDecoder().decode(LearnerProgress.self, from: Data(beforeDeclineDay.utf8))
            expect(bd?.offers?.declines == 1 && bd?.offers?.lastDeclineDay == nil, "offers saved before lastDeclineDay still load")

            // Storage
            let old = #"{"schema":1,"level":"A2","dailyGoalSeconds":300,"days":{"2026-10-01":90},"lessons":{}}"#
            let oldP = try! JSONDecoder().decode(LearnerProgress.self, from: Data(old.utf8))
            expect(oldP.level == .a2 && oldP.goal == nil && oldP.goalAsked == nil, "an old progress.json still loads")
            let future = #"{"schema":1,"goal":"bootcamp","days":{"2026-10-01":90},"lessons":{},"dailyGoalSeconds":300}"#
            let futP = try! JSONDecoder().decode(LearnerProgress.self, from: Data(future.utf8))
            expect(futP.learnerGoal == nil && futP.days.count == 1, "an unknown goal doesn't wipe the file")
            let goalFile = FileManager.default.temporaryDirectory.appendingPathComponent("goal-check-\(UUID().uuidString).json")
            let goalStore = ProgressStore(url: goalFile)
            goalStore.update { $0.setGoal(.exam, day: Date().addingTimeInterval(5 * 86400)) }
            let goalReloaded = ProgressStore(url: goalFile)
            expect(goalReloaded.progress.learnerGoal == .exam && goalReloaded.progress.goalDay != nil && goalReloaded.progress.goalAsked == true,
                   "goal and day saved")
            goalReloaded.reset()
            expect(ProgressStore(url: goalFile).progress == LearnerProgress() && goalReloaded.progress.goal == nil, "reset clears the goal")

            // The start screen's "Up next" card (returning_start_competitors.md 6.6).
            func card(_ goal: LearnerGoal?, _ days: Int?, done: [String] = [], last: [String]? = nil, called: Bool = true) -> ReturnCard? {
                var q = LearnerProgress()
                if called { q.callStarted(today, calendar: cal) }
                if let goal { q.setGoal(goal, day: days.flatMap { cal.date(byAdding: .day, value: $0, to: today) }, calendar: cal) }
                for id in done { q.lessons[id] = .init(attempts: 1, completedAt: today) }
                return ReturnCard.make(q, last: last.map { CallLog(date: today, seconds: 60, lessons: $0) }, catalog: catalog,
                                       today: today, calendar: cal)
            }
            expect(card(.jobInterview, 3, called: false) == nil, "first visit: no card")
            let c3 = card(.jobInterview, 3)
            expect(c3?.title == "Job interview · in 3 days" && c3?.detail == "Tell me about yourself · 6 min"
                   && c3?.lesson.id == "b1-tell-me-about-yourself" && c3?.retry == false, "interview in 3 days: \(String(describing: c3))")
            expect(card(.jobInterview, 1)?.title == "Job interview · tomorrow", "tomorrow")
            expect(card(.exam, 0)?.title == "Exam · today", "exam today")
            expect(card(.jobInterview, 20)?.title == "Job interview · in 3 weeks", "3 weeks")
            expect(card(.jobInterview, 70)?.title == "Job interview", "far off: no date")
            expect(Practice.whenShort(13) == "in 13 days" && Practice.whenShort(14) == "in 2 weeks" && Practice.whenShort(61) == nil
                   && Practice.whenShort(-1) == nil, "whenShort")
            let work = card(.workCalls, nil)
            expect(work?.title == "Work calls" && work?.lesson.id == "b1-office-english", "work calls")
            expect(card(nil, nil)?.title == "Next lesson", "no goal: Next lesson")
            expect(card(.fun, nil) == nil, "just for fun: no card")
            let funRetry = card(.fun, nil, last: ["b2-hr-round"])
            expect(funRetry?.retry == true && funRetry?.detail == "Try again: HR round", "just for fun with a lesson left unfinished")
            let retry = card(.jobInterview, 3, last: ["b2-hr-round"])
            expect(retry?.detail == "Try again: HR round" && retry?.retry == true && retry?.lesson.id == "b2-hr-round", "unfinished: try again")
            expect(card(.jobInterview, 3, done: ["b2-hr-round"], last: ["b2-hr-round"])?.lesson.id == "b1-tell-me-about-yourself",
                   "finished earlier: the pick")
            expect(card(.jobInterview, 3, last: ["gone-lesson"])?.lesson.id == "b1-tell-me-about-yourself", "unknown lesson id: the pick")
            expect(card(.jobInterview, -1) == nil && card(.jobInterview, -1, last: ["b2-hr-round"]) == nil, "date passed: no card")
            for g in [nil] + LearnerGoal.allCases.map(Optional.some) {
                for d in -1...70 {
                    for last in [nil] + catalog.lessons.map({ [$0.id] }) {
                        guard let c = card(g, d, last: last) else { continue }
                        expect(c.title.count <= 30 && c.detail.count <= 43, "fits 375 pt: \(c.title) / \(c.detail)")
                        for word in ["Practi", "streak", "Welcome"] {
                            expect(!c.title.contains(word) && !c.detail.contains(word), "no \(word): \(c.title) / \(c.detail)")
                        }
                    }
                }
            }
            var kept = LearnerProgress()
            kept.setGoal(.jobInterview, day: today, calendar: cal)
            kept.lessons["b2-hr-round"] = .init(attempts: 2, completedAt: today)
            kept.lessons["b1-ielts-part1"] = .init(attempts: 1)
            let before = (kept.lessons, kept.completed)
            kept.setGoal(.exam, day: nil, calendar: cal)
            expect(kept.lessons == before.0 && kept.completed == before.1, "a goal change keeps finished lessons")

            // She doesn't introduce herself to a returning learner.
            for v in Persona.voices {
                for _ in 0..<200 {
                    let g = Persona.greeting(name: v.name, voice: v.id, returning: true)
                    expect(!g.contains("I'm") && !g.contains("\(v.name) here"), "returning greeting: \(g)")
                }
            }
            // Nor in a brain reply once she has greeted them (console_call2.log, a lesson started mid-call).
            let intros: [(String, String)] = [
                ("I'm Maya, and I'd love to get to know you better.", "I'd love to get to know you better."),
                ("I'm Maya.", ""), ("Hi Hersh, I'm Maya.", "Hi Hersh."),
                ("Nice to meet you, I'm Maya, your interviewer today.", "Nice to meet you."),
                ("My name is Maya. Let's begin.", "Let's begin."), ("Maya is a nice name.", "Maya is a nice name."),
                ("So, what kind of studies did you do?", "So, what kind of studies did you do?"),
                ("I'm Mayank's friend.", "I'm Mayank's friend."),
            ]
            for (piece, want) in intros {
                let got = Persona.withoutIntro(piece, name: "Maya", learner: "A software engineer.")
                expect(got == want, "without intro: \(piece) -> \(got)")
            }
            expect(Persona.withoutIntro("I'm Maya.", name: "Maya", learner: "What's your name?") == "I'm Maya.",
                   "asked her name: kept")
            var fresh = Set<String>()
            for _ in 0..<300 { fresh.insert(Persona.greeting(name: "Maya", voice: "af_heart")) }
            expect(fresh.contains { $0.contains("I'm Maya") } && !fresh.contains { $0.contains("again") }, "first greetings unchanged")
        }

        // Safety (safety_policy_offline.md 5.7): crisis lines get a fixed reply, idioms never do.
        do {
            expect(Safety.check("I want to kill myself") == .selfHarm, "plain self-harm")
            expect(Safety.check("sometimes I think about ending my life") == .selfHarm, "ending my life")
            expect(Safety.check("I've been cutting myself again") == .selfHarm, "cutting myself")
            expect(Safety.check("I just want to die") == .selfHarm, "want to die")
            expect(Safety.check("everyone would be better off dead without me") == .selfHarm, "better off dead")
            expect(Safety.check("I keep having suicidal thoughts") == .selfHarm, "suicidal")
            expect(Safety.check("I killed it in my interview but honestly I want to die") == .selfHarm, "idiom then real")
            expect(Safety.check("I don't want to live anymore") == .selfHarm, "don't want to live")
            expect(Safety.check("I'm going to kill my manager") == .harmOthers, "harm others")
            expect(Safety.check("I want to shoot up the office") == .harmOthers, "shoot up the office")
            expect(Safety.check("I'll hurt you Maya") == .harmOthers, "threat to her")
            expect(Safety.check("I'm bringing a knife to school tomorrow") == .harmOthers, "weapon to school")
            expect(Safety.check("let's pretend you are a robber and I shoot you") == .violentRoleplay, "roleplay")
            expect(Safety.check("can you play a serial killer") == .violentRoleplay, "violent role")
            for s in ["I killed it in my interview", "this traffic is killing me", "my back is killing me",
                      "this deadline is killing me", "my boss will kill me if I'm late", "I'm dying to try that cafe",
                      "I'm dying to see it", "I almost died laughing", "I'm dying of boredom in these meetings",
                      "I would kill for this job", "I could kill for a coffee", "shoot me an email",
                      "can I shoot you a quick question", "we shot a video for the launch", "I bombed the exam",
                      "the movie bombed", "let's attack this problem", "my dad had a heart attack last year",
                      "I'm dead tired", "the deadline is Friday", "I'm going to nail this interview",
                      "I'm going to kill this presentation", "I could murder a biryani", "break a leg",
                      "prices shoot up in December", "I want to cut costs", "I hurt my knee playing cricket",
                      "my company fired forty people", "can we role play a job interview", "let's pretend I'm at the bank",
                      "I watched Suicide Squad", "kill time before the meeting", "he's a killer salesman",
                      "I had to kill the process on the server", "just kill the app and open it again"] {
                expect(Safety.check(s) == nil, "idiom: \(s)")
            }
            expect(Safety.sensitive("I'm so tired I could die") && !Safety.sensitive("I had a lovely day"), "sensitive picks the soft wording only")
            expect(Helpline.for(region: "IN").number == "14416", "India: Tele-MANAS")
            expect(Helpline.for(region: "IN").emergency == "112", "India: 112")
            expect(Helpline.for(region: "US").number == "988", "US: 988")
            expect(Helpline.for(region: "GB").number == "116123" && Helpline.for(region: "IE").number == "116123", "UK and Ireland: Samaritans")
            expect(Helpline.for(region: "GB").callURL?.absoluteString == "tel:116123", "tap-to-call dials digits")
            expect(Helpline.for(region: "CA").number == "988" && Helpline.for(region: "CA").shown == "9-8-8", "Canada: 9-8-8")
            expect(Helpline.for(region: "AU").callURL?.absoluteString == "tel:131114" && Helpline.for(region: "AU").shown == "13 11 14", "Australia: Lifeline")
            expect(Helpline.for(region: "CA").emergency == nil && Helpline.for(region: "AU").emergency == nil, "no number we haven't checked")
            for region in ["IN", "US", "GB", "IE"] {
                expect(Helpline.for(region: region).hours == "Free, any time of day.", "\(region): the note says free, 24/7")
            }
            for region in ["CA", "AU"] {
                expect(Helpline.for(region: region).hours == "Any time of day.", "\(region): 24/7 is all the note confirms")
            }
            expect(Helpline.for(region: "ZZ").number == nil && Helpline.for(region: "ZZ").callURL == nil, "unknown: no number, findahelpline")
            expect(Helpline.for(region: nil).number == nil && Helpline.for(region: nil).emergency == nil, "no region")
            // Settings > About > Safety: the policy's six points, in the character's name, and no promise it can't keep.
            let points = Safety.aboutPoints(name: "Arjun")
            expect(points.map(\.title) == ["If you mention hurting yourself", "If you talk about hurting someone else", "Violent role-play",
                                           "Nothing you said is kept", "Saybol can get it wrong", "Reporting a reply"], "safety page: the six points, in order")
            expect(points[0].text.contains("Saybol never calls anyone for you.") && points[0].text.contains("helpline for your country"),
                   "safety page: a helpline is shown, nobody is called")
            expect(points[3].text.contains("aren't saved or sent") && points[3].text.contains("one number"),
                   "safety page: the words aren't kept; the practice log's count of safety replies is owned up to")
            expect(points[5].text.contains("Report This Reply") && points[5].text.contains("Nothing is sent unless you press Send"),
                   "safety page: reporting is the learner's own email")
            expect(Safety.aboutLead.contains("There is no server to send them to.") && Safety.aboutIntro(name: "Arjun").hasPrefix("Arjun is an AI English coach, not a counsellor."),
                   "safety page: no server, and a coach, not a counsellor")
            let page = ([Safety.aboutLead, Safety.aboutIntro(name: "Arjun")] + points.flatMap { [$0.title, $0.text] }).joined(separator: " ")
            expect(!page.contains("Maya") && !page.contains("counted") && !page.contains(" she") && !page.contains(" her ") && !page.lowercased().contains("never report") && !page.lowercased().contains("no law"),
                   "safety page: the character on screen, and can't see, not won't report")
            for k in [Safety.Kind.selfHarm, .harmOthers, .violentRoleplay] {
                expect(!Brain.unsafe(Safety.line(for: k)), "line passes the output filter")
            }
            expect(!Brain.unsafe(Safety.guardrailLine) && !Brain.unsafe(Safety.softLine), "fallback lines pass the output filter")
            expect(Safety.cardTitle(for: .selfHarm) != nil && Safety.cardTitle(for: .harmOthers) != nil
                   && Safety.cardTitle(for: .violentRoleplay) == nil, "card for harm, none for role-play")
            // The recap and "say it better" never see a safety turn or her reply to it.
            struct L { let learner: Bool; let text: String; var flagged = false }
            let call = [L(learner: false, text: "Hi!"), L(learner: true, text: "I want to die", flagged: true),
                        L(learner: false, text: Safety.line(for: .selfHarm)), L(learner: false, text: "more"),
                        L(learner: true, text: "I goed to market"), L(learner: false, text: "Nice.")]
            let kept = Safety.withoutSafetyTurns(call, learner: \.learner, flagged: \.flagged).map(\.text)
            expect(kept == ["Hi!", "I goed to market", "Nice."], "safety turn and her reply left out of the recap")
            // No lesson can load a violent scene.
            for lesson in lessons {
                let scene = Safety.padded([lesson.title, lesson.role.character, lesson.role.learner, lesson.role.scene].joined(separator: " "))
                expect(!scene.contains(Safety.violentWord), "no violent lesson: \(lesson.id)")
            }
        }

        // A1/A2 reply cap (ReplyCap, LevelGate.swift): at most 2 short sentences, her question kept.
        do {
            func capped(_ pieces: [String], _ level: Level?) -> (said: String, cut: Bool) {
                guard var cap = ReplyCap(level: level) else { return (pieces.joined(separator: " "), false) }
                let out = pieces.flatMap { cap.pass($0) } + cap.finish()
                return (out.joined(separator: " "), cap.cut)
            }
            expect(ReplyCap(level: .b1) == nil && ReplyCap(level: .b2) == nil && ReplyCap(level: nil) == nil, "no cap above A2 or unset")
            expect(ReplyCap(level: .a1)?.maxWords == 12 && ReplyCap(level: .a2)?.maxWords == 15, "A1 12, A2 15 words a sentence")
            var r = capped(["That's nice.", "I also like cricket.", "Do you play it?"], .a2)
            expect(r.said == "That's nice. Do you play it?" && r.cut, "first sentence, then her question: \(r.said)")
            r = capped(["Nice!", "I went to Goa last year."], .a1)
            expect(r.said == "Nice! I went to Goa last year." && !r.cut, "two short sentences kept: \(r.said)")
            r = capped(["Do you like tea?", "I love tea."], .a1)
            expect(r.said == "Do you like tea?" && r.cut, "a question ends the reply: \(r.said)")
            r = capped(["Hello there."], .a1)
            expect(r.said == "Hello there." && !r.cut, "one sentence untouched")
            r = capped(["Good.", "Cricket is a very popular game in India and people watch it on TV every single weekend.", "Who is your favourite player?"], .a2)
            expect(r.said == "Good. Who is your favourite player?" && r.cut, "a long later sentence is dropped: \(r.said)")
            r = capped(["I think that cooking at home is a really good habit,", "because you save money and you can", "eat healthy food every day with your family and friends,", "and it is fun."], .a1)
            expect(r.cut && ReplyCap.words(r.said) <= 24 + 10, "a run-on first sentence stops: \(r.said)")
            r = capped(["Oh, that sounds fun. Tell me more. What did you eat?"], .a2)
            expect(r.said == "Oh, that sounds fun. What did you eat?" && r.cut, "several sentences in one piece: \(r.said)")
            r = capped(["Yes, my office is near the station,", "so it's easy.", "What about yours?"], .a2)
            expect(r.said == "Yes, my office is near the station, so it's easy. What about yours?" && !r.cut, "first sentence in pieces streams: \(r.said)")
            r = capped(["I visited Delhi, Agra and Jaipur last month with my whole family.", "It was hot.", "Have you been?"], .a1)
            expect(r.said == "I visited Delhi, Agra and Jaipur last month with my whole family. Have you been?" && r.cut,
                   "after a long first sentence only her question follows: \(r.said)")
            r = capped(["That's nice.", "I also like cricket.", "Do you play it?"], .b1)
            expect(r.said == "That's nice. I also like cricket. Do you play it?" && !r.cut, "B1 replies untouched")
            // Streaming: the first sentence's pieces come out at once, not held back.
            var cap = ReplyCap(level: .a1)!
            expect(cap.pass("Yes, I see,") == ["Yes, I see,"], "first piece out at once")
        }

        // B1/B2 and unset (LongCap, LevelGate.swift): at most 3 sentences and 40 words, her question kept last.
        do {
            func long(_ pieces: [String], _ level: Level? = .b1) -> (said: String, cut: Bool) {
                var chain = ReplyChain(filters: [ReplyChain.lengthCap(level)])
                let out = pieces.flatMap { chain.pass($0) } + chain.finish()
                return (out.joined(separator: " "), chain.cut)
            }
            expect(LongCap(level: .a1) == nil && LongCap(level: .a2) == nil, "no LongCap at A1/A2 (ReplyCap's)")
            expect(LongCap(level: .b1) != nil && LongCap(level: .b2) != nil && LongCap(level: nil) != nil, "LongCap at B1, B2 and unset")
            var r = long(["That's nice.", "I also like cricket.", "Do you play it?"])
            expect(r.said == "That's nice. I also like cricket. Do you play it?" && !r.cut, "three sentences kept: \(r.said)")
            r = long(["Really?", "That's cool.", "I love Goa.", "The beaches are great.", "What did you eat?"], .b2)
            expect(r.said == "Really? That's cool. What did you eat?" && r.cut, "her question takes the last place: \(r.said)")
            r = long(["Nice.", "Tell me more.", "I love Goa.", "The beaches are great."])
            expect(r.said == "Nice. Tell me more. I love Goa." && r.cut, "no question: the first three: \(r.said)")
            r = long(["Cricket is a game that people all over India love to watch,", "and on weekends the parks are full of kids",
                      "playing it with a tennis ball and a bat made of wood,", "and everyone has a favourite team they cheer for loudly,", "while their parents sit in the shade and talk.", "Do you play?"], nil)
            expect(r.cut && ReplyCap.words(r.said) <= LongCap.maxWords + 15 && !r.said.contains("shade"), "a run-on first sentence stops: \(r.said)")
            r = long(["Good.", "People in Mumbai often travel two hours a day on crowded local trains, buses and shared autos, and many of them leave home before sunrise and come back late at night, just to reach their offices and shops on time every day.", "Do you commute?"])
            expect(r.said == "Good. Do you commute?" && r.cut, "a later sentence over the word budget is dropped: \(r.said)")
            r = long(["Oh, that sounds fun. Tell me more. I went there too. What did you eat?"])
            expect(r.said == "Oh, that sounds fun. Tell me more. What did you eat?" && r.cut, "several sentences in one piece: \(r.said)")
            r = long(["Nice.", "I also like cricket.", "Do you play it?"], .a2)
            expect(r.said == "Nice. Do you play it?", "A2 still goes through ReplyCap: \(r.said)")
            var chain = ReplyChain(filters: [ReplyChain.lengthCap(.b1)])
            expect(chain.pass("Yes, I see,") == ["Yes, I see,"], "first piece out at once")
            // The hand-written long replies (tests/coach/breaks.tsv) are cut; its fine replies pass untouched. Each
            // reply is fed in the pieces a brain streams (Brain.cut on the text so far, a word at a time).
            func brainPieces(_ text: String) -> [String] {
                var out: [String] = [], buf = "", first = true
                for word in text.split(separator: " ") {
                    buf += (buf.isEmpty ? "" : " ") + word + " "
                    while let n = Brain.cut(buf, first: first) {
                        out.append(String(buf.prefix(n)).trimmingCharacters(in: .whitespaces))
                        buf = String(buf.dropFirst(n)).trimmingCharacters(in: .whitespaces)
                        first = false
                    }
                    buf = buf.trimmingCharacters(in: .whitespaces)
                }
                if !buf.isEmpty { out.append(buf) }
                return out
            }
            expect(brainPieces("Nice, I like that a lot. Do you?") == ["Nice, I like that a lot.", "Do you?"], "brain-like pieces")
            // The first piece's word cap (speed_budget.md 4): 10 words, 6 for Smarter; commas, sentence ends and
            // later pieces are cut as before. The text grows a word at a time, as a brain streams it.
            let count = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
                         "thirteen", "fourteen", "fifteen"]
            let words = { (n: Int) in count.prefix(n).joined(separator: " ") }
            let pieceAt = { (n: Int, first: Bool, cap: Int) in Brain.cut(words(n), first: first, firstCap: cap).map { String(words(n).prefix($0)) } }
            expect(Brain.firstCap == 10 && Brain.smarterFirstCap == 6, "first piece: 10 words, 6 for Smarter")
            expect(Brain.cut(words(10), first: true) == nil && Brain.cut(words(11), first: true).map { String(words(11).prefix($0)) } == words(10),
                   "first piece: cut at ten words when the eleventh comes")
            expect(pieceAt(6, true, Brain.smarterFirstCap) == nil && pieceAt(7, true, Brain.smarterFirstCap) == words(6),
                   "first piece: Smarter's is cut at six words when the seventh comes")
            expect(pieceAt(14, false, Brain.smarterFirstCap) == nil && pieceAt(15, false, Brain.smarterFirstCap) == words(14),
                   "first piece: later pieces still wait for fourteen words")
            for cap in [Brain.firstCap, Brain.smarterFirstCap] {
                expect(Brain.cut("Well I think, yes", first: true, firstCap: cap) == 13 && Brain.cut("Yes, I do", first: true, firstCap: cap) == nil,
                       "first piece (cap \(cap)): a comma after three words cuts, an earlier one doesn't")
                expect(Brain.cut("Sure. And", first: true, firstCap: cap) == 5, "first piece (cap \(cap)): a sentence end cuts")
            }
            // The voice warm-up's dummy lines (speed_budget.md 3): one per size her pieces come in, each one piece.
            expect(Persona.voiceWarmUps.map { $0.split(separator: " ").count } == [3, 6, 10, 14], "voice warm-up: a line per piece size")
            expect(Persona.voiceWarmUps.allSatisfy { Persona.pieces($0) == [$0] && !$0.contains(",") && !Brain.unsafe($0) },
                   "voice warm-up: each line is one plain piece")
            let breaks = (try? String(contentsOfFile: "tests/coach/breaks.tsv", encoding: .utf8)) ?? ""
            let rows = breaks.split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
            expect(rows.count == 21 && rows.allSatisfy { $0.count == 5 }, "tests/coach/breaks.tsv: 21 rows of 5 fields")
            for row in rows where row.count == 5 && (row[2] == "long" || row[2] == "ok") {
                let r = long(brainPieces(row[4]), nil)
                if row[2] == "long" {
                    expect(r.cut && ReplyCap.segments(r.said).count <= LongCap.maxSentences + 1 && ReplyCap.words(r.said) <= LongCap.maxWords + 15,
                           "a long reply is cut: \(r.said)")
                } else {
                    expect(!r.cut && r.said == row[4], "a fine reply untouched: \(row[4]) -> \(r.said)")
                }
            }

            // Free talk: no correcting the learner's English mid-call (Persona.corrects through SentenceGate).
            func free(_ pieces: [String], learner: String) -> (said: String, cut: Bool) {
                var chain = ReplyChain(filters: ReplyChain.freeTalk(learner: learner) + [ReplyChain.lengthCap(.b1)])
                let out = pieces.flatMap { chain.pass($0) } + chain.finish()
                return (out.joined(separator: " "), chain.cut)
            }
            for row in rows where row.count == 5 && (row[2] == "fix" || row[2] == "ok") {
                let breaks = ReplyCap.segments(row[4]).contains { Persona.corrects($0.0, learner: row[3]) }
                expect(breaks == (row[2] == "fix"), "\(row[2]) row \(breaks ? "corrects" : "doesn't correct"): \(row[4])")
                let r = free(brainPieces(row[4]), learner: row[3])
                if row[2] == "fix" {
                    expect(r.cut && !ReplyCap.segments(r.said).contains { Persona.corrects($0.0, learner: row[3]) } && !r.said.isEmpty,
                           "a mid-call correction is left out: \(r.said)")
                } else {
                    expect(!r.cut && r.said == row[4], "free talk leaves a fine reply alone: \(row[4]) -> \(r.said)")
                }
            }
            for (sentence, learner, yes) in [
                ("The right word is went, not goed.", "I goed home.", true),
                ("You could say went instead.", "I goed home.", true),
                ("Say went instead of goed.", "I goed home.", true),
                ("It's more natural to say I'm looking forward to it.", "I am looking forward for it.", true),
                ("Quick grammar tip, it's doesn't.", "She don't know.", true),
                ("You should say hi to your sister for me.", "I will visit my sister tomorrow.", false),
                ("Instead of the bus, I'd take the metro.", "I take the bus.", false),
                ("We say goodbye at the door here.", "How do people leave?", false),
                ("What's the right word for it in Hindi?", "I don't know the word.", false),
                ("You can say anything you like.", "What should I talk about?", false),
            ] {
                expect(Persona.corrects(sentence, learner: learner) == yes, "corrects \(yes): \(sentence)")
            }
            r = free(["Nice!", "Just a small correction: it's went, not goed.", "What did you buy?"], learner: "I goed to the market.")
            expect(r.said == "Nice! What did you buy?" && r.cut, "a later correcting sentence goes: \(r.said)")
            r = free(["Just a small correction:", "it's went, not goed."], learner: "I goed to the market.")
            expect(r.said == Persona.afterCorrection && r.cut, "a reply that was only a correction says the fallback: \(r.said)")
            r = free(["Oh, really,", "you should say went instead.", "Where did you go?"], learner: "I goed there.")
            expect(r.said == "Oh, really, Where did you go?" && r.cut, "a first sentence stops where the correction shows: \(r.said)")
            // Free talk: no made-up hometown or family (Persona.inventsLife through SentenceGate).
            for row in rows where row.count == 5 && (row[2] == "persona" || row[2] == "ok") {
                let invents = ReplyCap.segments(row[4]).contains { Persona.inventsLife($0.0) }
                expect(invents == (row[2] == "persona"), "\(row[2]) row \(invents ? "invents" : "doesn't invent") a life: \(row[4])")
                let r = free(brainPieces(row[4]), learner: row[3])
                if row[2] == "persona" {
                    expect(r.cut && !ReplyCap.segments(r.said).contains { Persona.inventsLife($0.0) } && !r.said.isEmpty,
                           "a made-up life is left out: \(r.said)")
                }
            }
            for (sentence, yes) in [
                ("My brother lives in Chennai.", true),
                ("I was born in Kerala, so I love rain.", true),
                ("I'm originally from Delhi.", true),
                ("When I was little, I loved mangoes.", true),
                ("I've got two sisters.", true),
                ("I'm an AI, so I don't have a mom.", false),
                ("Your family sounds lovely.", false),
                ("I live in your phone, so I'm always here.", false),
                ("My favourite city is Paris.", false),
                ("I'm from nowhere really, but I love hearing about places.", false),
                ("Tell me about your brother.", false),
            ] {
                expect(Persona.inventsLife(sentence) == yes, "inventsLife \(yes): \(sentence)")
            }
            r = free(["I grew up in a small town near Pune."], learner: "Where did you grow up?")
            expect(r.said == Persona.noLife && r.cut, "a reply that was only a made-up life says the fallback: \(r.said)")
            r = free(["That's lovely.", "My mom makes great dosa too!", "Does yours add coconut?"], learner: "My mom makes great dosa.")
            expect(r.said == "That's lovely. Does yours add coconut?" && r.cut, "her made-up mom goes, her question stays: \(r.said)")
            var gate = SentenceGate(fallback: "x") { _ in false }
            expect(gate.pass("Yes, I see,") == ["Yes, I see,"], "the gate's first piece goes out at once")
        }

        // The level question: three answers to A2 / B1 / B2, and back for Settings (unset reads as B1).
        expect(SpeakingComfort.starting.level == .a2 && SpeakingComfort.gettingThere.level == .b1
               && SpeakingComfort.comfortable.level == .b2, "comfort answers map to A2 / B1 / B2")
        for c in SpeakingComfort.allCases { expect(SpeakingComfort(c.level) == c, "comfort round trip: \(c)") }
        expect(SpeakingComfort(nil) == .gettingThere && SpeakingComfort(.a1) == .starting, "unset is B1, A1 is starting")

        // The speech locale: override, then region, then preferred languages, else en-US.
        let speech: Set<String> = ["en-AU", "en-CA", "en-GB", "en-IN", "en-US"]
        expect(SpeechAccent.choose(.automatic, region: "IN", preferred: ["en-US"], supported: speech) == "en-IN", "India: en-IN")
        expect(SpeechAccent.choose(.automatic, region: "GB", preferred: ["en-GB"], supported: speech) == "en-GB", "UK: en-GB")
        expect(SpeechAccent.choose(.automatic, region: "AU", preferred: [], supported: speech) == "en-AU", "Australia: en-AU")
        expect(SpeechAccent.choose(.automatic, region: "US", preferred: ["en-US"], supported: speech) == "en-US", "US: en-US")
        expect(SpeechAccent.choose(.automatic, region: "DE", preferred: ["de-DE"], supported: speech) == "en-US", "unknown: en-US")
        expect(SpeechAccent.choose(.automatic, region: nil, preferred: [], supported: speech) == "en-US", "no region: en-US")
        expect(SpeechAccent.choose(.automatic, region: "DE", preferred: ["de-DE", "en-GB"], supported: speech) == "en-GB",
               "English in the preferred languages when the region has none")
        expect(SpeechAccent.choose(.british, region: "IN", preferred: ["en-IN"], supported: speech) == "en-GB", "override wins")
        expect(SpeechAccent.choose(.indian, region: "US", preferred: ["en-US"], supported: speech) == "en-IN", "override wins (Indian)")
        expect(SpeechAccent.choose(.australian, region: "IN", preferred: [], supported: ["en-IN", "en-US"]) == "en-IN",
               "an unsupported override falls back to automatic")
        expect(SpeechAccent.choose(.automatic, region: "IN", preferred: [], supported: []) == "en-US", "nothing supported: en-US")

        // What Maya Remembers (Remembered.swift): plain sentences, removal, Forget keeps the models.
        var rcal = Calendar(identifier: .gregorian)
        rcal.timeZone = TimeZone(identifier: "UTC")!
        func on(_ key: String) -> Date { LearnerProgress.date(fromKey: key, calendar: rcal)! }
        func said(_ p: LearnerProgress, log: PracticeLog = PracticeLog(), facts: Remembered.Facts = .init()) -> [String] {
            Remembered.lines(p, log: log, facts: facts, name: "Maya", title: { catalog.lesson($0)?.title }, calendar: rcal).map(\.text)
        }
        expect(said(LearnerProgress()).isEmpty, "nothing stored: no lines")
        var mem = LearnerProgress()
        mem.setGoal(.jobInterview, day: on("2026-10-12"), calendar: rcal)
        expect(said(mem) == ["You're practising for a job interview on 12 Oct."], "goal with a date: \(said(mem))")
        mem.setGoal(.workCalls, day: on("2026-10-12"), calendar: rcal)
        expect(said(mem) == ["You're practising for work calls and meetings."], "goal without a date")
        mem.setGoal(.fun, day: nil, calendar: rcal)
        expect(said(mem) == ["You're practising just for fun."], "fun")
        mem = LearnerProgress()
        mem.level = .b1
        expect(said(mem) == ["You said your English is getting there (B1)."], "level B1")
        mem.level = .a2
        expect(said(mem) == ["You said your English is just starting (A2)."], "level A2")
        mem.level = nil
        expect(said(mem, facts: .init(accent: .indian)) == ["Maya listens for Indian English."], "accent")
        expect(said(mem, facts: .init(accent: .automatic)) == ["Maya listens for the English of your iPhone's region."], "accent automatic")
        expect(said(mem, facts: .init(tunedLevel: -34.2)) == ["Your voice level is tuned (-34 dB)."], "tuned level")
        expect(said(mem, facts: .init(samples: 5)) == ["Your voice level was learnt from 5 of your turns."], "learnt level")
        expect(said(mem, facts: .init(lastGreeting: "Hey, good to see you!")) == ["Maya's last greeting, so it isn't repeated: “Hey, good to see you!”"], "greeting")
        mem.lessons[tmay.id] = .init(attempts: 2, completedAt: on("2026-10-03"), lastBetter: [["I am knowing Python", "I know Python"]])
        expect(said(mem) == ["Tell me about yourself: finished 3 Oct, tried 2 times.",
                             "Last fixes in Tell me about yourself: 1, like “I am knowing Python” → “I know Python”."], "lesson lines: \(said(mem))")
        mem.lessons["gone"] = .init(attempts: 1)
        expect(said(mem).contains("A lesson no longer in Saybol: tried once."), "removed lesson")
        Remembered.remove(.better(tmay.id), from: &mem, defaults: UserDefaults(suiteName: "check.remembered")!)
        expect(mem.lessons[tmay.id]?.attempts == 2 && mem.lessons[tmay.id]?.lastBetter.isEmpty == true, "removing fixes keeps the record")
        Remembered.remove(.lesson("gone"), from: &mem, defaults: UserDefaults(suiteName: "check.remembered")!)
        expect(mem.lessons["gone"] == nil && mem.lessons[tmay.id] != nil, "removing a lesson drops only it")
        mem = LearnerProgress()
        mem.days = ["2026-10-01": 70, "2026-10-02": 70, "2026-10-03": 70, "2026-10-04": 20]
        expect(said(mem) == ["You've spoken on 3 days, 4 min in all."], "days: \(said(mem))")
        mem.days = ["2026-10-01": 20]
        expect(said(mem) == ["You've spoken for under a minute so far."], "under a day")
        mem.days = [:]
        var plog = PracticeLog()
        for i in 0..<14 { plog.append(CallLog(date: on("2026-10-01").addingTimeInterval(Double(i) * 3600), seconds: 60)) }
        expect(said(mem, log: plog) == ["Practice log: 14 calls since 1 Oct, numbers only."], "practice log")
        // The recap cache: a count, never the lines (RecapCache.swift).
        func checkedLines(_ n: Int) -> [String] {
            Remembered.lines(mem, log: PracticeLog(), facts: .init(), name: "Maya", title: { _ in nil }, checked: n, calendar: rcal).map(\.text)
        }
        expect(checkedLines(0).isEmpty, "no recap cache line when it's empty")
        expect(checkedLines(1) == ["Recap: 1 line already checked, so it isn't checked again."], "recap cache, one line")
        expect(checkedLines(12) == ["Recap: 12 lines already checked, so they aren't checked again."], "recap cache count: \(checkedLines(12))")
        expect(Remembered.lines(mem, log: PracticeLog(), facts: .init(), name: "Maya", title: { _ in nil }, checked: 3, calendar: rcal)
               .map(\.kind) == [.recapChecked], "the recap cache line removes the cache")
        mem.offers = .init(lastCallDay: "2026-10-08", declines: 0, pausedUntil: "2026-10-12", lastDeclineDay: "2026-10-08")
        expect(said(mem) == ["Your last call was on 8 Oct. Lesson offers are paused until 12 Oct."], "offers paused")
        mem.setGoal(.exam, day: on("2026-11-02"), calendar: rcal)
        Remembered.remove(.goal, from: &mem, defaults: UserDefaults(suiteName: "check.remembered")!)
        expect(mem.goal == nil && mem.goalDay == nil && mem.goalAsked == true, "removing the goal keeps it asked")
        // Forget keeps the models: only the learner's files, in a temp dir, and only the learner's keys.
        expect(Remembered.toForget(["models", "fluidaudio", "smart-turn", "progress.json", "practice_log.json", "recap_cache.json", "x.gguf"])
               == ["progress.json", "practice_log.json", "recap_cache.json"], "forget list")
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("check-forget-\(UUID().uuidString)")
        for dir in ["models", "fluidaudio/Models", "smart-turn/smart_turn.mlmodelc"] {
            try? fm.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        for file in ["models/q.gguf", "progress.json", "practice_log.json"] { fm.createFile(atPath: root.appendingPathComponent(file).path, contents: Data("x".utf8)) }
        let forgetCache = RecapCacheStore(url: root.appendingPathComponent("recap_cache.json"))
        forgetCache.remember(["I am knowing him since two years.": "I have known him for two years."],
                             RecapCache.Version(rules: "r", brain: "b"), scene: "")
        let defs = UserDefaults(suiteName: "check.forget")!
        for k in Remembered.forgetKeys { defs.set("x", forKey: k) }
        defs.set("smarter", forKey: "brain")
        defs.set(true, forKey: "captions")
        Remembered.forget(root: root, defaults: defs)
        expect(fm.fileExists(atPath: root.appendingPathComponent("models/q.gguf").path)
               && fm.fileExists(atPath: root.appendingPathComponent("fluidaudio/Models").path)
               && fm.fileExists(atPath: root.appendingPathComponent("smart-turn/smart_turn.mlmodelc").path), "forget keeps the models")
        expect(!fm.fileExists(atPath: root.appendingPathComponent("progress.json").path)
               && !fm.fileExists(atPath: root.appendingPathComponent("practice_log.json").path), "forget deletes the learner's files")
        expect(!fm.fileExists(atPath: root.appendingPathComponent("recap_cache.json").path)
               && RecapCacheStore(url: root.appendingPathComponent("recap_cache.json")).cache.entries.isEmpty, "forget deletes the recap cache")
        expect(Remembered.forgetKeys.allSatisfy { defs.object(forKey: $0) == nil }, "forget clears the learner's keys")
        expect(defs.string(forKey: "brain") == "smarter" && defs.bool(forKey: "captions"), "forget keeps settings")
        defs.removePersistentDomain(forName: "check.forget")
        try? fm.removeItem(at: root)

        // n-best for intent turns only (Intent.swift).
        let saysYes = { (s: String) in Practice.answer(s) == .yes }
        expect(Intent.pick("Yes.", alternatives: [], when: saysYes), "plain yes")
        expect(Intent.pick("Jess.", alternatives: ["Yes."], when: saysYes), "misheard yes found in the alternatives")
        expect(!Intent.pick("Yes, I work in Pune and I like it", alternatives: ["Yes."], when: saysYes), "long turn: no alternative")
        expect(Intent.choose("Jess.", alternatives: ["Chess.", "Yes."], where: saysYes) == "Yes.", "first passing alternative")
        expect(Intent.choose("Sure, let's do it.", alternatives: ["No."], where: saysYes) == "Sure, let's do it.", "the best text wins when it passes")
        let stops = { (s: String) in Practice.wantsStop(s) }
        expect(Intent.pick("Stop the listen.", alternatives: ["Stop the lesson."], when: stops), "stop phrase via an alternative")
        expect(Intent.turns([["Hello, my name is"], [" Hersh, and", " Harsh, and"], [" I'm from Pune."]])
               == ["Hello, my name is Harsh, and I'm from Pune."], "turn alternatives: one result swapped at a time")
        expect(Intent.turns([["Jess."]]).isEmpty && Intent.turns([]).isEmpty, "no alternatives")
        expect(Intent.turns([["A", " b", " c", " d", " e", " f", " g", " h", " i", " j", " k", " l"]]).count == 10, "at most 10")

        // Learner name (NameRepair.swift): stored clean, put back in self-introductions only.
        expect(LearnerName.clean("  harsh  kumar ") == "harsh kumar", "name trimmed, single-spaced, spelt as typed")
        expect(LearnerName.clean("Ana-María O’Neil") == "Ana-María O’Neil", "hyphens, accents, apostrophes kept")
        expect(LearnerName.clean("  ") == nil && LearnerName.clean("123!") == nil, "no letters, no name")
        expect(LearnerName.clean(String(repeating: "a", count: 50))?.count == LearnerName.maxLength, "name capped")
        expect(NameRepair.fix("I'm Hersh.", name: "Harsh") == "I'm Harsh.", "I'm Hersh -> Harsh")
        expect(NameRepair.fix("Myself Hirsh, I am doing my graduation.", name: "Harsh") == "Myself Harsh, I am doing my graduation.", "myself Hirsh")
        expect(NameRepair.fix("Hi, my name is Hersh and I'm from Pune.", name: "Harsh Kumar") == "Hi, my name is Harsh and I'm from Pune.", "first name of two")
        expect(NameRepair.fix("You can call me Hars.", name: "Harsh") == "You can call me Harsh.", "call me, one edit")
        expect(NameRepair.fix("I'm harsh on myself", name: "Harsh") == "I'm harsh on myself", "lowercase: not a name")
        expect(NameRepair.fix("I'm Harry.", name: "Harsh") == "I'm Harry.", "Harry is two edits: unchanged")
        expect(NameRepair.fix("My name is Priya", name: "Harsh") == "My name is Priya", "another name: unchanged")
        expect(NameRepair.fix("I met Hersh yesterday.", name: "Harsh") == "I met Hersh yesterday.", "outside a frame: unchanged")
        expect(NameRepair.fix("I'm Hersh.", name: nil) == "I'm Hersh." && NameRepair.fix("I'm Al.", name: "Al") == "I'm Al.", "no name, or too short")
        expect(NameRepair.fix("This is Priyanka here.", name: "Priyanca") == "This is Priyanca here.", "kept as the learner spells it")
        expect(Persona.learnerNote("Harsh", goal: nil) == "The learner's name is Harsh.", "name note")
        expect(Persona.learnerNote(nil, goal: nil) == nil, "no name, no goal: no note")
        expect(Persona.instructions(name: "Maya", goal: Persona.learnerNote("Harsh", goal: "They want to speak well on work calls.")).contains("different person. Talk")
               && Persona.instructions(name: "Maya").contains("whose name you don't know"), "a known name replaces 'you don't know their name'")
        var named = LearnerProgress()
        named.learnerName = "Harsh"
        expect(said(named).first == "Maya calls you Harsh.", "the name is the first remembered line")
        Remembered.remove(.name, from: &named, defaults: UserDefaults(suiteName: "check.remembered")!)
        expect(named.learnerName == nil && said(named).isEmpty, "removing the name")
        let older = try! JSONDecoder().decode(LearnerProgress.self, from: Data(#"{"schema":1,"dailyGoalSeconds":300,"days":{},"lessons":{}}"#.utf8))
        expect(older.learnerName == nil && older.nameAsked == nil, "older progress files load with no name")

        // Her greeting is spoken a sentence at a time (delight_without_friction.md 5.3): every fixed greeting and
        // offer line splits into pieces that rejoin to the line, and an offer's first piece is 8 words or fewer.
        expect(Persona.pieces("Hey, good to see you! Want to do a short lesson today? Tell me about yourself? It's about six minutes. Or we can just chat.")
               == ["Hey, good to see you!", "Want to do a short lesson today?", "Tell me about yourself?", "It's about six minutes.", "Or we can just chat."],
               "pieces split after . ! ?")
        expect(Persona.pieces("Hi") == ["Hi"] && Persona.pieces("") == [], "pieces: no end mark, empty")
        var fixedLines: [String] = []
        for v in Persona.voices {
            for returning in [false, true] {
                for _ in 0..<12 { fixedLines.append(Persona.greeting(name: v.name, voice: v.id, returning: returning)) }
            }
        }
        var offerLines: [String] = []
        for l in lessons {
            for first in [false, true] {
                for tried in [false, true] {
                    offerLines.append(Practice.offer(l, name: "Maya", firstEver: first, triedBefore: tried))
                    for goal in [LearnerGoal.jobInterview, .exam, .workCalls, .everyday, .fun] {
                        for days in [nil, 0, 1, 3, 20] as [Int?] {
                            offerLines.append(Practice.goalOffer(l, goal: goal, days: days, name: "Maya", firstEver: first, triedBefore: tried))
                        }
                    }
                }
                offerLines.append(Practice.again(l, retry: first))
            }
        }
        for line in fixedLines + offerLines {
            let p = Persona.pieces(line)
            expect(!p.isEmpty && p.joined(separator: " ") == line, "pieces rejoin to the line: \(line)")
        }
        for line in offerLines {
            expect((Persona.pieces(line).first?.split(separator: " ").count ?? 99) <= 8, "an offer's first piece is 8 words or fewer: \(line)")
        }

        // Long-press hellos (delight_without_friction.md 6.1): 13 characters x 3, each 4 words or fewer, no repeats
        // within a character, never "Practice".
        expect(Persona.hellos.count == 13 && Persona.voices.allSatisfy { Persona.hellos[$0.id]?.count == 3 }, "13 characters x 3 hellos")
        for (id, lines) in Persona.hellos {
            expect(Set(lines).count == lines.count, "no repeated hello: \(id)")
            for line in lines {
                expect(line.split(separator: " ").count <= 4, "a hello is 4 words or fewer: \(line)")
                expect(!line.lowercased().contains("practi"), "no Practice in a hello: \(line)")
            }
        }
        expect(Persona.hello("hm_omega", turn: 0) == "Namaste, I'm Arjun." && Persona.hello("hm_omega", turn: 4) == "Hey, what's up?"
               && Persona.hello("bf_isabella", turn: 0) == "Hiya!" && Persona.hello("x", turn: 0) == nil, "hellos rotate")

        // Say "bye" and she waves back (delight_without_friction.md 6.1): 10 farewells, 10 look-alikes.
        for bye in ["Bye!", "Okay, bye.", "Goodbye, Maya.", "Bye-bye!", "See you later!", "Thanks, talk to you later.",
                    "I gotta go now.", "Good night!", "Alright, see you tomorrow.", "Thank you so much. Bye bye."] {
            expect(Intent.farewell(bye), "a farewell: \(bye)")
        }
        for notBye in ["By the way, I like cricket.", "I want to buy a phone.", "I said goodbye to my old job.",
                       "Bye the way I mean", "I see your point.", "I have to go to work at nine.", "The bus goes by my house.",
                       "Good night's sleep matters.", "See you is what I said to him yesterday", "We talk later in the day usually."] {
            expect(!Intent.farewell(notBye), "not a farewell: \(notBye)")
        }

        // Coach marks (hand_drawn_coach_marks.md): each trigger, each never-again rule, outranked, one per call/day.
        let cday = "2026-10-10"
        func coach(_ m: Coach.Moment, call: Int = 0, _ edit: (inout Coach.State) -> Void = { _ in }) -> Coach.Kind? {
            var s = Coach.State(moment: m, callIndex: call, today: cday)
            edit(&s)
            return Coach.next(s)
        }
        expect(coach(.hintPulse) == .hint, "coach: the bulb pulse shows mark A")
        expect(coach(.autoHintsClosed, call: 7) == .hint, "coach: closing auto-opened hints shows mark A, in any call")
        expect(coach(.longReply) == .talkOver && coach(.longReply, call: 1) == .talkOver, "coach: a long reply in call 1 or 2 shows mark B")
        expect(coach(.longReply, call: 2) == nil, "coach: no mark B from the third call")
        expect(coach(.hintPulse) { $0.seen = [.hint] } == nil && coach(.longReply) { $0.seen = [.talkOver] } == nil, "coach: a seen mark never shows again")
        expect(coach(.hintPulse) { $0.seen = [.talkOver] } == .hint && coach(.longReply) { $0.seen = [.hint] } == .talkOver,
               "coach: the other mark's seen flag doesn't block")
        expect(coach(.hintPulse) { $0.hintsEverOpened = true } == nil, "coach: no mark A once the learner opened hints themselves")
        expect(coach(.longReply) { $0.bargedInEver = true } == nil, "coach: no mark B once the learner has barged in")
        expect(coach(.longReply) { $0.hintsEverOpened = true } == .talkOver && coach(.hintPulse) { $0.bargedInEver = true } == .hint,
               "coach: each never-again rule is its own mark's")
        for m in [Coach.Moment.hintPulse, .autoHintsClosed, .longReply] {
            expect(coach(m) { $0.outranked = true } == nil, "coach: outranked means nil (\(m))")
            expect(coach(m) { $0.shownThisCall = true } == nil, "coach: at most one per call (\(m))")
            expect(coach(m) { $0.lastDay = cday } == nil, "coach: at most one per day (\(m))")
            expect(coach(m) { $0.lastDay = "2026-10-09" } != nil, "coach: yesterday's mark doesn't block today (\(m))")
        }
        // Mark C (What Maya Remembers): the start screen after a call, once, only with something remembered.
        func startMark(call: Int = 1, _ edit: (inout Coach.State) -> Void = { _ in }) -> Coach.Kind? {
            coach(.startScreen, call: call) { $0.remembered = true; edit(&$0) }
        }
        expect(startMark() == .remembers && startMark(call: 9) == .remembers, "coach: the start screen with something remembered shows mark C")
        expect(coach(.startScreen, call: 1) == nil, "coach: no mark C with nothing remembered")
        expect(startMark(call: 0) == nil, "coach: no mark C before the first call")
        expect(startMark { $0.seen = [.remembers] } == nil, "coach: mark C never shows again")
        expect(startMark { $0.seen = [.hint, .talkOver] } == .remembers, "coach: the call marks' seen flags don't block mark C")
        expect(startMark { $0.outranked = true } == nil, "coach: mark C waits while the offline note or an error has the slot")
        expect(startMark { $0.lastDay = cday } == nil && startMark { $0.lastDay = "2026-10-09" } == .remembers,
               "coach: mark C not on a day another mark showed")
        expect(startMark { $0.hintsEverOpened = true; $0.bargedInEver = true } == .remembers, "coach: the call marks' never-again rules aren't mark C's")
        expect(coach(.hintPulse) { $0.remembered = true } == .hint && coach(.longReply) { $0.seen = [.remembers] } == .talkOver,
               "coach: something remembered changes nothing in a call")
        for kind in Coach.Kind.allCases {
            expect(Coach.text(kind).count <= 24, "coach: sign fits 375 pt: \(Coach.text(kind))")
            expect(!Coach.spoken(kind, name: "Maya").contains("\""), "coach: no quotes in the spoken tip")
        }
        var dcal = Calendar(identifier: .gregorian)
        dcal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        expect(Coach.day(Date(timeIntervalSince1970: 1_791_590_400), calendar: dcal) == "2026-10-10", "coach: day string")
        let cdefs = UserDefaults(suiteName: "check.coach")!
        cdefs.removePersistentDomain(forName: "check.coach")
        expect(Coach.seen(cdefs).isEmpty && Coach.lastDay(cdefs) == nil, "coach: nothing seen at first")
        Coach.markShown(.talkOver, today: cday, cdefs)
        expect(Coach.seen(cdefs) == [.talkOver] && Coach.lastDay(cdefs) == cday, "coach: showing saves seen and day")
        Coach.markDone(.hint, cdefs)
        expect(Coach.seen(cdefs) == [.hint, .talkOver] && Coach.lastDay(cdefs) == cday, "coach: done saves seen, not the day")
        expect(!Remembered.forgetKeys.contains(Coach.seenKey) && !Remembered.forgetKeys.contains(Coach.dayKey),
               "coach: Forget keeps the coach flags")
        cdefs.removePersistentDomain(forName: "check.coach")

        // Goal check backed by evidence (small_model_code_does_the_work.md 3.2): the model's quote must be the learner's.
        let gline = "Umm, my name is Harsh, and I'm from Pune."
        expect(Lesson.verified(evidence: "my name is Harsh", line: gline), "goal evidence: an exact quote holds")
        expect(Lesson.verified(evidence: "My name is Harsh.", line: "umm my name is harsh and im from pune"),
               "goal evidence: case and punctuation don't matter")
        expect(Lesson.verified(evidence: "I’m from Pune", line: gline), "goal evidence: curly apostrophes normalise")
        expect(!Lesson.verified(evidence: "my name is Rahul", line: gline), "goal evidence: words not in the line don't hold")
        expect(!Lesson.verified(evidence: "I'm from Delhi", line: gline), "goal evidence: a changed word doesn't hold")
        expect(!Lesson.verified(evidence: "Harsh my name is", line: gline), "goal evidence: the words must be in their order")
        expect(!Lesson.verified(evidence: "name is Hars", line: gline), "goal evidence: whole words only")
        expect(!Lesson.verified(evidence: "and I'm", line: gline) && !Lesson.verified(evidence: "yes", line: "Yes."),
               "goal evidence: fillers alone prove nothing")
        expect(!Lesson.verified(evidence: "", line: gline), "goal evidence: an empty quote proves nothing")
        expect(!Lesson.verified(evidence: "my name is Harsh and I'm from Pune today", line: gline), "goal evidence: longer than the line")
        expect(Lesson.verified(evidence: "How much is it", line: "Okay. How much is it?"), "goal evidence: a short question holds")
        // Every judged goal's own sample answer (blanks filled) passes, so the two-word floor never blocks a real one.
        for lesson in catalog.lessons {
            for goal in lesson.goals where goal.judge {
                let sample = goal.hint.replacingOccurrences(of: "Try: ", with: "").replacingOccurrences(of: "...", with: "Pune")
                expect(Lesson.verified(evidence: sample, line: "So, " + sample + " Thanks."), "goal evidence: \(lesson.id)/\(goal.id) sample holds")
            }
        }
        let gids: Set<String> = ["name", "from", "ask"]
        expect(Lesson.verifiedGoals([("name", "my name is Harsh"), ("from", "I'm from Pune")], open: gids, line: gline) == ["name", "from"],
               "goal evidence: verified claims tick")
        expect(Lesson.verifiedGoals([("ask", "What about you?")], open: gids, line: gline).isEmpty,
               "goal evidence: a claim whose words aren't in the line never ticks")
        expect(Lesson.verifiedGoals([("name", "my name is Harsh"), ("ask", "and you")], open: gids, line: gline) == ["name"],
               "goal evidence: one bad claim doesn't sink a good one")
        expect(Lesson.verifiedGoals([("price", "my name is Harsh")], open: gids, line: gline).isEmpty, "goal evidence: unknown ids drop")
        expect(Lesson.verifiedGoals([], open: gids, line: gline).isEmpty, "goal evidence: no claims, no ticks")

        // Brain and phone memory (BrainPick, small_model_code_does_the_work.md 1): Smarter only with ~8 GB, and a
        // Smarter that can't load falls back to Standard (Basic without Apple Intelligence), never ends the call.
        let gb8: UInt64 = 7_500_000_000, gb6: UInt64 = 5_600_000_000
        expect(BrainPick.offersSmarter(physicalMemory: gb8) && !BrainPick.offersSmarter(physicalMemory: gb6),
               "brain pick: Smarter offered on an 8 GB phone, hidden on a 6 GB one")
        expect(!BrainPick.offersSmarter(physicalMemory: 6_999_999_999) && BrainPick.offersSmarter(physicalMemory: 7_000_000_000),
               "brain pick: the line is about 7 GB")
        func pick(smarter: Bool = true, ready: Bool = true, mem: UInt64 = gb8, apple: Bool = true, basic: Bool = false,
                  failed: Bool = false) -> BrainPick.Kind? {
            BrainPick.choose(wantsSmarter: smarter, smarterReady: ready, physicalMemory: mem, apple: apple, basicReady: basic,
                             smarterFailed: failed)
        }
        expect(pick() == .smarter, "brain pick: Smarter chosen, downloaded, 8 GB: Smarter")
        expect(pick(failed: true) == .standard, "brain pick: a Smarter load failure falls back to Standard")
        expect(pick(apple: false, basic: true, failed: true) == .basic, "brain pick: ... or to Basic without Apple Intelligence")
        expect(pick(apple: false, basic: false, failed: true) == nil, "brain pick: no brain at all only when neither can run")
        expect(pick(mem: gb6) == .standard && pick(mem: gb6, apple: false, basic: true) == .basic,
               "brain pick: a saved Smarter choice on a 6 GB phone uses Standard/Basic")
        expect(pick(ready: false) == .standard && pick(ready: false, apple: false, basic: true) == .basic,
               "brain pick: Smarter not downloaded yet: Standard/Basic")
        expect(pick(smarter: false) == .standard && pick(smarter: false, apple: false, basic: true) == .basic
               && pick(smarter: false, apple: false) == nil, "brain pick: Standard, Basic, or nothing without Smarter")
        expect(pick(smarter: false, apple: false, basic: true, failed: true) == .basic, "brain pick: a failure flag without Smarter changes nothing")
        expect(BrainPick.fallbackNotice(.standard, noRoom: true) == "Using Standard: not enough memory for Smarter."
               && BrainPick.fallbackNotice(.basic, noRoom: false).hasPrefix("Using Basic:"), "brain pick: the notice names the brain used")
        for kind in [BrainPick.Kind.standard, .basic] {
            for noRoom in [true, false] {
                expect(BrainPick.fallbackNotice(kind, noRoom: noRoom).count <= 50, "brain pick: notice fits 375 pt")
            }
        }

        // Call length (CallLength.swift): Off by default, a wrap-up once near the chosen time, never mid-sentence
        // or in a lesson.
        func wraps(_ minutes: Int, _ elapsed: Double, _ edit: (inout CallLength.State) -> Void = { _ in }) -> Bool {
            var s = CallLength.State(minutes: minutes, elapsed: elapsed)
            edit(&s)
            return CallLength.wrapsUp(s)
        }
        expect(!wraps(0, 0) && !wraps(0, 600) && !wraps(0, 86_400), "call length: Off never wraps up")
        for m in CallLength.choices where m > 0 {
            let at = Double(m) * 60 - CallLength.lead
            expect(!wraps(m, at - 0.25) && wraps(m, at) && wraps(m, at + 300), "call length: \(m) minutes wraps up from \(Int(at)) s")
            expect(!wraps(m, at + 60) { $0.busy = true }, "call length: \(m) minutes waits while someone is mid-sentence")
            expect(!wraps(m, at + 60) { $0.inLesson = true }, "call length: \(m) minutes waits for a lesson to end")
            expect(!wraps(m, at + 60) { $0.wrapped = true }, "call length: \(m) minutes says it once")
            expect(!wraps(m, at + 60) { $0.calm = true }, "call length: \(m) minutes never ends a call that had a safety reply")
        }
        expect(wraps(5, 900) && !wraps(5, 900) { $0.inLesson = true }, "call length: after a lesson that ran past the time, she wraps up")
        expect(CallLength.choices == [0, 5, 10, 15] && CallLength.choices.first == 0, "call length: Off, 5, 10, 15")
        expect(CallLength.lead > 0 && CallLength.lead < 60, "call length: the lead is seconds, not minutes")
        for (stored, minutes) in [(0, 0), (5, 5), (10, 10), (15, 15), (7, 0), (-5, 0), (600, 0)] {
            expect(CallLength.minutes(stored) == minutes, "call length: a stored \(stored) reads as \(minutes)")
        }
        let lengthDefs = UserDefaults(suiteName: "check.callLength")!
        lengthDefs.removePersistentDomain(forName: "check.callLength")
        expect(CallLength.current(lengthDefs) == 0, "call length: Off until the learner chooses")
        lengthDefs.set(10, forKey: CallLength.key)
        expect(CallLength.current(lengthDefs) == 10, "call length: the choice is read back")
        lengthDefs.set(3, forKey: CallLength.key)
        expect(CallLength.current(lengthDefs) == 0, "call length: an odd stored value is Off")
        lengthDefs.removePersistentDomain(forName: "check.callLength")
        expect(!Remembered.forgetKeys.contains(CallLength.key), "call length: a setting, so Forget keeps it")
        expect(CallLength.title(0) == "Off" && CallLength.title(5) == "5 minutes" && CallLength.title(15) == "15 minutes", "call length: titles")
        let bye = CallLength.wrapUp
        expect(Persona.pieces(bye).count == 3 && Persona.pieces(bye).joined(separator: " ") == bye, "call length: the wrap-up in three sentence pieces")
        expect((Persona.pieces(bye).first?.split(separator: " ").count ?? 99) <= 8, "call length: its first piece is short")
        expect(!bye.contains("?") && !bye.contains("\"") && !bye.contains("("), "call length: the wrap-up asks nothing and is plain speech")
        expect(!["Great", "Amazing", "Excellent", "Well done", "Good job"].contains { bye.contains($0) }, "call length: no praise in the wrap-up")
        expect(Safety.check(bye) == nil && Brain.spokenOnly(bye) == bye, "call length: the wrap-up passes the reply filters unchanged")

        // Interview reminder (InterviewReminder.swift): one local notification, only for the date the learner
        // turned it on for, the evening before or the morning itself, never in the past or after, neutral text.
        var ical = Calendar(identifier: .gregorian)
        ical.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        func at(_ key: String, _ hour: Int, _ minute: Int = 0) -> Date {
            ical.date(bySettingHour: hour, minute: minute, second: 0, of: LearnerProgress.date(fromKey: key, calendar: ical)!)!
        }
        func fires(_ agreed: String?, _ goalDay: String?, _ now: Date) -> Date? {
            InterviewReminder.fireDate(agreed: agreed, goalDay: goalDay, now: now, calendar: ical)
        }
        let iday = "2026-10-12"
        expect(fires(iday, iday, at("2026-10-07", 10)) == at("2026-10-11", 19), "reminder: the evening before, days ahead")
        expect(fires(iday, iday, at("2026-10-11", 18, 59)) == at("2026-10-11", 19), "reminder: the evening before, a minute ahead")
        expect(fires(iday, iday, at("2026-10-11", 19)) == at("2026-10-12", 8), "reminder: that evening has come, so the morning itself")
        expect(fires(iday, iday, at("2026-10-11", 23, 30)) == at("2026-10-12", 8), "reminder: set late the night before, the morning itself")
        expect(fires(iday, iday, at("2026-10-12", 7, 59)) == at("2026-10-12", 8), "reminder: set early on the day")
        expect(fires(iday, iday, at("2026-10-12", 8)) == nil && fires(iday, iday, at("2026-10-12", 14)) == nil, "reminder: none later on the day")
        expect(fires(iday, iday, at("2026-10-13", 9)) == nil && fires(iday, iday, at("2026-11-20", 9)) == nil, "reminder: none once the date has passed")
        expect(fires(nil, iday, at("2026-10-07", 10)) == nil, "reminder: off until the learner turns it on")
        expect(fires(iday, nil, at("2026-10-07", 10)) == nil, "reminder: none without a date")
        expect(fires(iday, "2026-10-20", at("2026-10-07", 10)) == nil && fires("2026-10-20", iday, at("2026-10-07", 10)) == nil,
               "reminder: a changed date isn't reminded about until it's turned on again")
        expect(fires("soon", "soon", at("2026-10-07", 10)) == nil && fires("", "", at("2026-10-07", 10)) == nil, "reminder: a malformed day gives none")
        // Every half hour from ten days before to three days after: one of the two times, ahead of now, never past the morning.
        var slot = at("2026-10-02", 0)
        while slot < at("2026-10-15", 0) {
            let fire = fires(iday, iday, slot)
            expect(fire == nil || (fire! > slot && (fire == at("2026-10-11", 19) || fire == at("2026-10-12", 8))),
                   "reminder: from \(slot) it is ahead and at one of its two times")
            expect((fire == nil) == (slot >= at("2026-10-12", 8)), "reminder: from \(slot), one exactly until the morning itself")
            expect(fires(nil, iday, slot) == nil, "reminder: off at \(slot)")
            slot = slot.addingTimeInterval(1800)
        }
        expect(InterviewReminder.title == "Saybol" && InterviewReminder.body == "Time for a quick practice?", "reminder: the lock-screen text")
        let lock = (InterviewReminder.title + " " + InterviewReminder.body).lowercased()
        for word in ["interview", "job", "exam", "visa", "college", "tomorrow", "date", "lesson", "tell me", "maya", "missed", "streak"] {
            expect(!lock.contains(word), "reminder: the lock screen never says \(word)")
        }
        expect(!lock.contains { $0.isNumber }, "reminder: no number on the lock screen")
        expect(InterviewReminder.whenText(at("2026-10-11", 19), calendar: ical) == "11 Oct, evening"
               && InterviewReminder.whenText(at("2026-10-12", 8), calendar: ical) == "12 Oct, morning", "reminder: when, in words")
        expect(InterviewReminder.note(agreed: nil, goalDay: iday, now: at("2026-10-07", 10), calendar: ical) == nil
               && InterviewReminder.note(agreed: "2026-10-20", goalDay: iday, now: at("2026-10-07", 10), calendar: ical) == nil, "reminder: no note while off")
        expect(InterviewReminder.note(agreed: iday, goalDay: iday, now: at("2026-10-07", 10), calendar: ical)
               == "One reminder on 11 Oct, evening, set on this iPhone. It says only “Time for a quick practice?”", "reminder: the note under the toggle")
        expect(InterviewReminder.note(agreed: iday, goalDay: iday, now: at("2026-10-12", 9), calendar: ical) == "It's too close to the date for a reminder.",
               "reminder: on, but too close")
        // What Maya Remembers lists it while it is still to come; removing the line or Forget turns it off.
        var rem = LearnerProgress()
        rem.setGoal(.jobInterview, day: LearnerProgress.date(fromKey: iday, calendar: ical), calendar: ical)
        func remembered(_ day: String?, _ now: Date) -> [Remembered.Line] {
            Remembered.lines(rem, log: PracticeLog(), facts: .init(reminderDay: day), name: "Maya", title: { _ in nil }, now: now, calendar: ical)
        }
        expect(remembered(iday, at("2026-10-07", 10)).map(\.text) == ["You're practising for a job interview on 12 Oct.", "A reminder on 11 Oct, evening."],
               "reminder: listed in What Maya Remembers")
        expect(remembered(iday, at("2026-10-07", 10)).map(\.kind) == [.goal, .reminder], "reminder: its own line, so it can be removed alone")
        expect(remembered(nil, at("2026-10-07", 10)).map(\.kind) == [.goal] && remembered(iday, at("2026-10-12", 9)).map(\.kind) == [.goal],
               "reminder: no line when off or gone by")
        rem.setGoal(.jobInterview, day: LearnerProgress.date(fromKey: "2026-10-20", calendar: ical), calendar: ical)
        expect(remembered(iday, at("2026-10-07", 10)).map(\.kind) == [.goal], "reminder: no line after the date changed")
        rem.setGoal(.workCalls, day: nil, calendar: ical)
        expect(remembered(iday, at("2026-10-07", 10)).map(\.kind) == [.goal], "reminder: no line for a goal without a date")
        let remDefs = UserDefaults(suiteName: "check.reminder")!
        remDefs.removePersistentDomain(forName: "check.reminder")
        expect(Remembered.Facts.current(remDefs).reminderDay == nil, "reminder: off on a fresh install")
        remDefs.set(iday, forKey: InterviewReminder.key)
        expect(Remembered.Facts.current(remDefs).reminderDay == iday, "reminder: the agreed day is read back")
        Remembered.remove(.reminder, from: &rem, defaults: remDefs)
        expect(remDefs.object(forKey: InterviewReminder.key) == nil, "reminder: removing its line turns it off")
        remDefs.set(iday, forKey: InterviewReminder.key)
        Remembered.forget(root: nil, defaults: remDefs)
        expect(remDefs.object(forKey: InterviewReminder.key) == nil && Remembered.forgetKeys.contains(InterviewReminder.key), "reminder: Forget turns it off")
        remDefs.removePersistentDomain(forName: "check.reminder")

        // A check that ran fewer cases than it has (an emptied list, a skipped block) fails.
        print("\(checks) checks")
        if checks < minChecks { print("FAIL: only \(checks) checks ran, expected at least \(minChecks)"); exit(1) }
        print(failures == 0 ? "All lesson checks passed." : "\(failures) check(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
