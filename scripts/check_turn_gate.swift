// Checks the turn gate (TurnGate.swift) with made-up 256 ms chunk sequences: a TV in the room, a
// single stray chunk, the learner, the learner over the TV, and interruptions while she talks. Then
// learner pacing (TurnPacing.swift): pauses mid-thought, fillers, and how long she waits.
// Run: scripts/check_turn_gate.sh
import Foundation

@main
struct CheckTurnGate {
    static var failures = 0, checks = 0
    static let minChecks = 476  // the cases this file has today; raise it when adding some
    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    static let learnerDb: Float = -25
    static func rms(_ db: Float) -> Float { pow(10, db / 20) }

    /// One chunk description: voice probability, level, and the recogniser's words so far.
    struct C { var prob: Float; var db: Float; var words: [String] = []; var text: String? = nil }
    static func speech(_ db: Float, _ words: [String] = []) -> C { C(prob: 0.9, db: db, words: words) }
    static func quiet(_ words: [String] = []) -> C { C(prob: 0.05, db: -70, words: words) }
    static let tv: Float = learnerDb - 18

    /// Runs a sequence and returns the actions (without .none/.feed).
    static func run(_ gate: inout TurnGate, _ chunks: [C], mayaTalking: Bool = false, thinking: Bool = false,
                    mayaWords: Set<String> = [], held: [Bool]? = nil, finished: Bool = true) -> [TurnGate.Action] {
        var out: [TurnGate.Action] = []
        for (i, c) in chunks.enumerated() {
            let chunk = TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: mayaTalking, thinking: thinking,
                                       words: c.words, text: c.text ?? c.words.joined(separator: " "), mayaWords: mayaWords,
                                       held: held?[i], now: Double(i) * 0.256)
            let a = gate.step(chunk, turnFinished: { finished })
            if a != .none && a != .feed { out.append(a) }
            if case .dropTurn = a { gate.turnUsed() }
            if a == .endTurn { gate.turnUsed() }
        }
        return out
    }

    static func main() {
        // Her own words back in the mic (TurnGate.isEcho) directly: the `fresh` word filter hides it elsewhere.
        let herWords: Set<String> = ["do", "you", "like", "cricket", "on", "weekends"]
        check(TurnGate.isEcho(["do", "you", "like", "cricket"], mayaWords: herWords), "her line's words back are echo")
        check(TurnGate.isEcho(["cricket", "weekends"], mayaWords: herWords), "her content words back are echo")
        check(!TurnGate.isEcho(["my", "sister", "plays", "football"], mayaWords: herWords), "two new words aren't echo")
        check(!TurnGate.isEcho([], mayaWords: herWords), "no words aren't echo")
        // Loud speech of only her words while she talks: only isEcho keeps her talking.
        let echoed = over(["cricket", "weekends"], mayaWords: herWords, quietEcho: true)
        check(!echoed.contains(.bargeIn), "her own words, loud, don't stop her: \(echoed)")
        check(over(["tell", "me"], mayaWords: herWords, quietEcho: true).contains(.bargeIn), "the same with new words stops her")

        // TV only, 18 dB below the tuned learner: nothing starts, even over 20 s.
        var g = TurnGate(level: learnerDb)
        let tvTalk = (0..<80).map { i in i % 9 == 8 ? quiet() : speech(tv, ["the", "weather", "today"]) }
        check(run(&g, tvTalk).isEmpty, "TV alone starts no turn")
        if failures == 0 { print("canary ok: a TV alone starts no turn") }  // checks_can_fail.md 5.6
        g = TurnGate(level: learnerDb)
        check(run(&g, tvTalk, thinking: true).isEmpty, "TV alone never cancels her reply")
        g = TurnGate(level: learnerDb)
        check(run(&g, tvTalk, mayaTalking: true, mayaWords: ["hello"]).isEmpty, "TV alone never interrupts her")

        // A single speech chunk (a cough, a door, one TV burst): no turn, even without a level.
        g = TurnGate()
        check(run(&g, [quiet(), speech(learnerDb), quiet(), quiet(), speech(learnerDb), quiet()]).isEmpty,
              "single chunks start no turn")
        // While she thinks, 2 chunks aren't enough to cancel her reply; 3 are.
        g = TurnGate()
        check(run(&g, [speech(learnerDb), speech(learnerDb), quiet()], thinking: true).isEmpty,
              "2 chunks don't cancel her reply")
        g = TurnGate()
        check(run(&g, [speech(learnerDb), speech(learnerDb), speech(learnerDb)], thinking: true) == [.startTurn],
              "3 chunks while thinking start a turn")

        // The learner at their level: a turn that ends and is kept.
        g = TurnGate(level: learnerDb)
        let hello = ["i", "went", "to", "the", "market"]
        let learnerTurn = [quiet()] + (0..<8).map { i in speech(learnerDb + Float(i % 3) - 1, Array(hello.prefix(i / 2 + 1))) }
            + (0..<4).map { _ in quiet(hello) }
        check(run(&g, learnerTurn) == [.startTurn, .endTurn], "learner at their level makes a turn")
        // Not tuned yet (no level): the learner still gets a turn.
        g = TurnGate()
        check(run(&g, learnerTurn) == [.startTurn, .endTurn], "learner with no level known makes a turn")
        // Quieter learner, 8 dB under their tuned level: still inside the 12 dB margin.
        g = TurnGate(level: learnerDb)
        check(run(&g, learnerTurn.map { C(prob: $0.prob, db: $0.db - 8, words: $0.words) }) == [.startTurn, .endTurn],
              "learner 8 dB quieter than tuned still counts")

        // The learner talking over the TV: the TV's chunks between the learner's words count as
        // pauses, the turn starts on the learner and is kept.
        g = TurnGate(level: learnerDb)
        var over: [C] = (0..<6).map { _ in speech(tv) }
        over += (0..<10).map { i in speech(i == 4 ? tv : learnerDb + 1, Array(hello.prefix(i / 2 + 1))) }
        // She waits out the TV after the learner stops (Smart Turn unsure): 3.5 s, still kept.
        over += (0..<14).map { _ in speech(tv, hello) }
        let overActions = run(&g, over, finished: false)
        check(overActions == [.startTurn, .endTurn], "learner over the TV makes a turn (got \(overActions))")

        // A turn mostly below the learner's level (TV louder than usual, briefly near the learner's
        // level) is dropped at the end by the 75 % share.
        g = TurnGate(level: learnerDb)
        let mostlyTV = [speech(learnerDb), speech(learnerDb)] + (0..<6).map { _ in C(prob: 0.9, db: tv, words: ["news"]) }
            + [speech(learnerDb, ["news", "at"])] + (0..<14).map { _ in quiet(["news", "at"]) }
        let mtv = run(&g, mostlyTV, finished: false)
        check(mtv == [.startTurn, .dropTurn(.quiet)], "mostly-TV turn is not answered (got \(mtv))")

        // Unintelligible speech for 3 s with under 2 words: dropped. A short "Yes." then a pause is kept.
        g = TurnGate()
        let mumble = (0..<14).map { _ in speech(learnerDb, ["uh"]) }
        check(run(&g, mumble) == [.startTurn, .dropTurn(.noWords)], "3 s of speech with 1 word is dropped")
        g = TurnGate()
        let yes = [speech(learnerDb, ["yes"]), speech(learnerDb, ["yes"])] + (0..<14).map { _ in quiet(["yes"]) }
        check(run(&g, yes, finished: false) == [.startTurn, .endTurn], "a one-word answer is kept")

        // While she talks: one TV word never stops her (level known).
        g = TurnGate(level: learnerDb)
        let tvWord = [speech(tv, ["weather"]), speech(tv, ["weather"]), speech(tv, ["weather"]), quiet(), quiet()]
        check(run(&g, tvWord, mayaTalking: true, mayaWords: ["how", "was", "your", "day"]).isEmpty,
              "a TV word during her speech doesn't stop her")
        // Even with no level yet, one real word isn't enough any more (it used to be).
        g = TurnGate()
        let oneWord = [speech(-40, []), speech(-40, ["police"]), speech(-40, ["police"]), quiet(["police"]),
                       quiet(["police"]), quiet(["police"]), quiet(["police"])]
        let ow = run(&g, oneWord, mayaTalking: true, mayaWords: ["how", "was", "your", "day"])
        check(!ow.contains(.bargeIn), "one word doesn't stop her even untuned (got \(ow))")

        // Two loud learner words do stop her.
        g = TurnGate(level: learnerDb)
        let cut = [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["wait"]), speech(learnerDb, ["wait", "sorry"])]
        let cutActions = run(&g, cut, mayaTalking: true, mayaWords: ["how", "was", "your", "day"])
        check(cutActions == [.startCandidate, .bargeIn], "two loud learner words stop her (got \(cutActions))")
        // Her own words echoed back don't.
        g = TurnGate(level: learnerDb)
        let echo = [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["your"]), speech(learnerDb, ["your", "day"]),
                    quiet(), quiet(), quiet(), quiet()]
        let e = run(&g, echo, mayaTalking: true, mayaWords: ["how", "was", "your", "day"])
        check(e == [.startCandidate, .dropCandidate], "her own echo doesn't stop her (got \(e))")

        // Hold to talk: nothing while released; while held everything counts (no loudness check);
        // release ends the turn.
        g = TurnGate(level: learnerDb)
        let held = [false, false, true, true, true, false, false]
        let h = run(&g, [speech(learnerDb), speech(learnerDb), speech(tv), speech(tv, ["hi"]), quiet(["hi", "there"]),
                         quiet(["hi", "there"]), speech(learnerDb)], held: held)
        check(h == [.startTurn, .endTurn], "hold to talk: held starts, release ends (got \(h))")

        // Adaptive estimate: TV turns first can't keep the level down once the learner speaks.
        var s: [Float] = []
        for _ in 0..<3 { s = VoiceLevel.learn(turnDb: tv, words: 5, seconds: 2, startedDuringMaya: false, s) }
        check(VoiceLevel.adaptive(s) == tv, "3 TV turns alone set a (TV) estimate")
        s = VoiceLevel.learn(turnDb: learnerDb, words: 5, seconds: 2, startedDuringMaya: false, s)
        check(s == [learnerDb], "a learner turn 18 dB louder drops the TV samples")
        s = VoiceLevel.learn(turnDb: tv, words: 5, seconds: 2, startedDuringMaya: false, s)
        check(s == [learnerDb], "a TV turn after the learner is not learned")
        s = VoiceLevel.learn(turnDb: learnerDb - 2, words: 2, seconds: 2, startedDuringMaya: false, s)
        check(s.count == 1, "a 2-word turn is not learned")
        s = VoiceLevel.learn(turnDb: learnerDb - 2, words: 5, seconds: 2, startedDuringMaya: true, s)
        check(s.count == 1, "a turn that began over her voice is not learned")
        check(VoiceLevel.adaptive(s) == nil, "no estimate before 3 turns")
        s = VoiceLevel.learn(turnDb: learnerDb - 2, words: 5, seconds: 2, startedDuringMaya: false, s)
        s = VoiceLevel.learn(turnDb: learnerDb + 2, words: 5, seconds: 2, startedDuringMaya: false, s)
        check(VoiceLevel.adaptive(s) == learnerDb, "median of learner turns")
        // No ratchet: one turn close to the phone (12 dB louder) neither drops the normal turns nor
        // shuts out a quieter one at arm's length afterwards.
        s = [-27, -26, -25, -25, -24, -25, -26, -23, -25]
        s = VoiceLevel.learn(turnDb: -12, words: 5, seconds: 2, startedDuringMaya: false, s)
        check(s.count == 9 && VoiceLevel.adaptive(s) == -25, "one loud turn keeps the estimate (got \(s))")
        s = VoiceLevel.learn(turnDb: -30, words: 5, seconds: 2, startedDuringMaya: false, s)
        check(s.last == -30, "a turn 5 dB under the estimate is still learned after a loud one")
        for _ in 0..<3 { s = VoiceLevel.learn(turnDb: -31, words: 5, seconds: 2, startedDuringMaya: false, s) }
        check(VoiceLevel.adaptive(s)! <= -25, "the estimate follows the learner down (got \(String(describing: VoiceLevel.adaptive(s))))")
        check(VoiceLevel.learn(turnDb: -45, words: 5, seconds: 2, startedDuringMaya: false, s) == s, "a TV turn is still left out")

        // Tuned level wins and is saved; samples are ignored after tuning.
        let d = UserDefaults(suiteName: "check_turn_gate")!
        d.removePersistentDomain(forName: "check_turn_gate")
        check(VoiceLevel.current(d) == nil, "nothing known at first")
        check(VoiceLevel.enroll([-30, -26, -24, -25, -60], d) == -26, "tuned level is the median")
        VoiceLevel.record(turnDb: -10, words: 9, seconds: 3, startedDuringMaya: false, d)
        check(VoiceLevel.current(d) == -26 && VoiceLevel.samples(d).isEmpty, "tuned level is kept")
        d.removePersistentDomain(forName: "check_turn_gate")

        checkInterruptWords()
        checkAnswersAfterHer()
        checkUnheard()
        checkWobble()
        checkSure()
        checkHearing()
        checkEarly()
        checkSpeakingTime()
        checkPacing()
        checkSilenceLadder()
        // n-best for the ladder's yes/no (Intent.swift).
        check(Intent.pick("Jess.", alternatives: ["Yes."], when: SilenceLadder.isYes), "ladder yes from an alternative")
        check(Intent.pick("Know.", alternatives: ["No."], when: SilenceLadder.isNo), "ladder no from an alternative")
        check(!Intent.pick("Jess went to the market today with me", alternatives: ["Yes went to the market today with me"],
                           when: SilenceLadder.isYes), "a long turn keeps its best text")

        checkMissedTurn()

        // A check that ran fewer cases than it has (an emptied list, a skipped block) fails.
        print("\(checks) checks")
        if checks < minChecks { print("FAIL: only \(checks) checks ran, expected at least \(minChecks)"); exit(1) }
        if failures == 0 { print("All turn gate checks passed.") } else { print("\(failures) failed"); exit(1) }
    }

    // MARK: Backchannels and stop phrases (interruption_audit.md fix 3)

    /// The learner says `said` (the recogniser's words growing one per chunk) over her voice, at `db`,
    /// then goes quiet. Returns the actions.
    static func over(_ said: [String], db: Float = learnerDb, level: Float? = learnerDb,
                     mayaWords: Set<String> = ["how", "was", "your", "day"], quietEcho: Bool = false) -> [TurnGate.Action] {
        var g = TurnGate(level: level)
        // quietEcho: her echo in the mic is faint, so the learner's speech counts as clearly louder
        // (the loud path, which stops her without waiting for 2 words).
        var chunks = quietEcho ? (0..<4).map { _ in C(prob: 0.05, db: -50) } : []
        chunks += [speech(db), speech(db)]
        chunks += (1...said.count).map { speech(db, Array(said.prefix($0))) }
        chunks += (0..<6).map { _ in quiet(said) }
        return run(&g, chunks, mayaTalking: true, mayaWords: mayaWords)
    }

    static func checkInterruptWords() {
        // Backchannels never stop her (the candidate is dropped, so nothing reaches the brain).
        let backchannels: [[String]] = [
            ["mm", "hmm"], ["mhm"], ["yeah"], ["yeah", "okay"], ["i", "see"], ["okay", "okay"], ["hmm", "hmm"],
            ["haan"], ["achha"], ["acha"], ["ok"], ["right"], ["yes"], ["uh"], ["um"], ["umm"], ["yeah", "yeah", "right"],
        ]
        for b in backchannels {
            let a = over(b)
            check(a == [.startCandidate, .dropCandidate], "backchannel \(b) doesn't stop her (got \(a))")
            check(TurnGate.isBackchannel(b), "\(b) is a backchannel")
        }
        // Loud (well above her faint echo) backchannels don't either, once the recogniser has them.
        for b in [["yeah"], ["mm", "hmm"], ["i", "see"], ["okay", "okay"]] {
            let a = over(b, quietEcho: true)
            check(a == [.startCandidate, .dropCandidate], "loud backchannel \(b) doesn't stop her (got \(a))")
        }
        check(over(["tell", "me"], quietEcho: true).contains(.bargeIn), "loud real words stop her")
        // Untuned too.
        check(!over(["yeah", "okay"], level: nil).contains(.bargeIn), "'yeah okay' untuned doesn't stop her")
        // "I" on its own for a moment may still become "I see": loud speech doesn't stop her on it.
        check(TurnGate.isBackchannel(["yeah", "i"], soFar: true) && !TurnGate.isBackchannel(["yeah", "i"]), "a last 'i' waits")
        // More than a backchannel does.
        for s in [["yeah", "but", "why"], ["okay", "tell", "me"], ["i", "see", "what", "about", "delhi"], ["i", "think", "so"]] {
            check(over(s).contains(.bargeIn), "\(s) stops her")
            check(!TurnGate.isBackchannel(s), "\(s) is not a backchannel")
        }

        // Stop phrases stop her alone, at the learner's level, within 4 chunks of the learner starting.
        let stops: [[String]] = [["stop"], ["wait"], ["sorry"], ["pardon"], ["sorry", "what"], ["one", "second"],
                                 ["one", "sec"], ["can", "you", "repeat"], ["repeat", "please"], ["hold", "on"], ["excuse", "me"]]
        for p in stops {
            var g = TurnGate(level: learnerDb)
            var chunks = [speech(learnerDb), speech(learnerDb)]
            chunks += (1...p.count).map { speech(learnerDb, Array(p.prefix($0))) }
            var stoppedAt: Int?
            for (i, c) in chunks.enumerated() {
                let a = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: true, words: c.words,
                                              text: c.words.joined(separator: " "), mayaWords: ["how", "was", "your", "day"],
                                              now: Double(i) * 0.256))
                if a == .bargeIn { stoppedAt = i + 1; break }
            }
            check(stoppedAt != nil && stoppedAt! <= 2 + p.count, "\(p) stops her by chunk \(2 + p.count) (got \(String(describing: stoppedAt)))")
            if p.count == 1 { check((stoppedAt ?? 99) <= 3, "\(p) alone stops her on the 3rd chunk (0.77 s)") }
            // Untuned: still stops her.
            check(over(p, level: nil).contains(.bargeIn), "\(p) stops her untuned")
        }
        // A TV saying them (15 and 18 dB below the learner) never does.
        for p in stops {
            check(over(p, db: learnerDb - 15).isEmpty, "TV \(p) at -15 dB doesn't stop her")
            check(over(p, db: tv).isEmpty, "TV \(p) at -18 dB doesn't stop her")
        }
        // Her own "wait" echoed back doesn't.
        let echoWait = over(["wait"], mayaWords: ["i", "can't", "wait", "to", "see"])
        check(!echoWait.contains(.bargeIn), "her own 'wait' echoed doesn't stop her (got \(echoWait))")
        // Her "wait" in the mic beside one other word isn't the learner asking her to stop.
        check(!TurnGate.hasStopPhrase(["wait", "really"], mayaWords: ["wait"])
              && TurnGate.hasStopPhrase(["wait", "really"], mayaWords: ["how", "was", "your", "day"]), "her own stop word")
        // A lone "yes" just after she finished is still an answer.
        var g = TurnGate(level: learnerDb)
        let yes = run(&g, [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["yes"]), quiet(["yes"])], mayaTalking: false)
        check(yes.isEmpty || yes == [.startTurn], "yes when she's quiet starts a normal turn")
        g = TurnGate(level: learnerDb)
        var afterHer: [TurnGate.Action] = []
        for (i, c) in [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["yes"]), quiet(["yes"])].enumerated() {
            // She had just stopped: the candidate began in her echo window, the word came after it.
            let a = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: i < 2, words: c.words,
                                          text: c.words.joined(separator: " "), mayaWords: ["cricket"], now: Double(i) * 0.256))
            if a != .none && a != .feed { afterHer.append(a) }
        }
        check(afterHer == [.startCandidate, .bargeIn], "a 'yes' right after her question is an answer (got \(afterHer))")
        // The word can arrive in the quiet after it; a lone "umm" there is no answer (and isn't dropped as a turn later).
        for (word, want) in [("yes", [TurnGate.Action.startCandidate, .bargeIn]), ("umm", [.startCandidate])] {
            g = TurnGate(level: learnerDb)
            var late: [TurnGate.Action] = []
            for (i, c) in [speech(learnerDb), speech(learnerDb), quiet([word])].enumerated() {
                let a = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: i < 2, words: c.words,
                                              text: c.words.joined(separator: " "), mayaWords: ["cricket"], now: Double(i) * 0.256))
                if a != .none && a != .feed { late.append(a) }
            }
            check(late == want, "a lone '\(word)' heard just after her line (got \(late))")
        }
    }

    // MARK: Answers right after her line (missed_first_words.md)

    /// The learner answers `a` as she finishes: `mayaTalking` (playing or in her echo window) for the
    /// first `talking` chunks, speech for a.count + 2 chunks at `db`, the recogniser's words 2 chunks
    /// behind (or two at a time), then quiet while it catches up. Returns the actions.
    static func answerAfter(_ a: [String], her: Set<String>, talking: Int = 4, level: Float? = learnerDb,
                            db: Float = learnerDb, twoAtATime: Bool = false) -> [TurnGate.Action] {
        var g = TurnGate(level: level)
        var acts: [TurnGate.Action] = []
        let n = a.count + 2
        let lag = (0..<n).map { i -> [String] in
            let k = max(0, i - 2)
            return Array(a.prefix(twoAtATime ? k / 2 * 2 : k))
        }
        let words = lag + Array(repeating: a, count: 8)
        for (i, w) in words.enumerated() {
            let act = g.step(TurnGate.Chunk(prob: i < n ? 0.9 : 0.05, rms: rms(i < n ? db : -70),
                                            mayaTalking: i < talking, words: w, text: w.joined(separator: " "),
                                            mayaWords: her, now: Double(i) * 0.256))
            if act != .none && act != .feed { acts.append(act) }
            if act == .endTurn { break }
        }
        return acts
    }

    static func checkAnswersAfterHer() {
        // Prompt answers that reuse her question's words, said 0-0.3 s after she stopped (her echo
        // window covers their first 0-4 chunks): each is a turn, never dropped as a candidate. Before
        // this fix the 3-4 chunk cases were dropped ("barge-in: ignored").
        let cricket: Set<String> = ["do", "you", "like", "cricket"]
        let food: Set<String> = ["what", "is", "your", "favourite", "food"]
        let answers: [([String], Set<String>)] = [
            (["yes", "i", "do"], cricket), (["i", "like", "cricket"], cricket), (["yes", "i", "like", "it"], cricket),
            (["my", "favourite", "food", "is", "biryani"], food), (["yes", "i", "like", "cricket"], cricket),
        ]
        for (a, her) in answers {
            for talking in [0, 2, 3, 4] {
                for level in [learnerDb, nil] as [Float?] {
                    let acts = answerAfter(a, her: her, talking: talking, level: level)
                    check(!acts.contains(.dropCandidate) && acts.last == .endTurn,
                          "\(a) \(talking) chunks after her (level \(String(describing: level))) is a turn (got \(acts))")
                }
            }
            let two = answerAfter(a, her: her, twoAtATime: true)
            check(two.last == .endTurn, "\(a) with words two at a time is a turn (got \(two))")
        }

        // Still guarded: her own words while she is still playing never stop her.
        var g = TurnGate(level: learnerDb)
        let echo = (0..<10).map { i in speech(learnerDb, Array(["do", "you", "like", "cricket"].prefix(max(0, i - 2)))) }
            + (0..<5).map { _ in quiet(["do", "you", "like", "cricket"]) }
        let e = run(&g, echo, mayaTalking: true, mayaWords: cricket)
        check(!e.contains(.bargeIn) && e.last == .dropCandidate, "her own words while playing are dropped (got \(e))")
        // Her echo tail inside the window, then nothing: dropped, not a turn ("cricket?" is hers).
        let tail = answerAfter(["cricket"], her: cricket, talking: 5)
        check(tail == [.startCandidate, .dropCandidate], "her echo tail alone is dropped (got \(tail))")
        check(answerAfter(["you", "like", "cricket"], her: cricket, talking: 6) == [.startCandidate, .dropCandidate],
              "her last words inside the window are dropped")
        // The end-of-turn echo blank: only for a turn that began while her audio was playing.
        let likeCricket = ["i", "like", "cricket"]
        check(!TurnGate.herOwnWords(likeCricket, mayaWords: ["i", "love", "cricket", "do", "you", "like"], startedWhilePlaying: false),
              "'I like cricket' after she stopped is the learner's")
        check(TurnGate.herOwnWords(["do", "you", "like", "cricket"], mayaWords: cricket, startedWhilePlaying: true),
              "her own question picked up while playing is blanked")
        check(!TurnGate.herOwnWords(["i", "prefer", "football"], mayaWords: cricket, startedWhilePlaying: true),
              "new words over her voice are the learner's")
        check(!TurnGate.herOwnWords(["cricket"], mayaWords: cricket, startedWhilePlaying: true), "one word is never blanked")
        // "Hear it": the clip's words are her echo words while it plays. A repeat begun as it ends is a
        // turn; the clip's own echo inside the window isn't.
        let hint: Set<String> = ["i", "usually", "play", "cricket"]
        check(answerAfter(["i", "usually", "play", "cricket"], her: hint).last == .endTurn, "repeating a hint at once is a turn")
        check(answerAfter(["usually", "play", "cricket"], her: hint, talking: 6) == [.startCandidate, .dropCandidate],
              "the hint's own echo is dropped")
        // A TV 18 dB below the learner right after she stopped: nothing.
        check(answerAfter(["the", "weather", "today"], her: cricket, db: tv).isEmpty, "TV after her line starts nothing")
        check(answerAfter(["i", "like", "cricket"], her: cricket, db: tv).isEmpty, "TV saying her words starts nothing")
        // A backchannel while she is still playing still doesn't stop her.
        for b in [["yeah"], ["mm", "hmm"], ["okay"]] {
            let a = answerAfter(b, her: cricket, talking: 20)
            check(!a.contains(.bargeIn), "\(b) while she plays doesn't stop her (got \(a))")
        }
    }

    // MARK: Sound that never became a turn (missed_first_words_2.md)

    /// Feeds idle chunks and returns how many `unheard` reports came out and their chunk counts.
    static func unheardReports(_ g: inout TurnGate, _ chunks: [C], mayaTalking: Bool = false,
                               thinking: Bool = false) -> [Int] {
        var out: [Int] = []
        for (i, c) in chunks.enumerated() {
            _ = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: mayaTalking, thinking: thinking,
                                      words: c.words, now: Double(i) * 0.256))
            if !g.unheard.isEmpty { out.append(g.unheard.count) }
        }
        return out
    }

    static func checkUnheard() {
        let pad = Array(repeating: quiet(), count: 10)
        // Two voiced chunks at the learner's level that don't make a turn (0.6, quiet, 0.6) are reported.
        var g = TurnGate(level: learnerDb)
        check(unheardReports(&g, [C(prob: 0.6, db: learnerDb), quiet(), C(prob: 0.6, db: learnerDb)] + pad) == [2],
              "unheard: two voiced chunks with a gap are reported once")
        // A turn is not reported.
        g = TurnGate(level: learnerDb)
        check(unheardReports(&g, [speech(learnerDb), speech(learnerDb), speech(learnerDb)] + pad).isEmpty,
              "unheard: a turn isn't reported")
        // A single cough isn't; nor the TV 18 dB down; nor her echo while she talks.
        g = TurnGate(level: learnerDb)
        check(unheardReports(&g, [speech(learnerDb)] + pad).isEmpty, "unheard: one chunk isn't reported")
        g = TurnGate(level: learnerDb)
        check(unheardReports(&g, (0..<40).map { i in i % 3 == 2 ? quiet() : speech(tv) }).isEmpty,
              "unheard: the TV isn't reported")
        g = TurnGate(level: learnerDb)
        check(unheardReports(&g, [speech(learnerDb), quiet(), speech(learnerDb)] + pad, mayaTalking: true).isEmpty,
              "unheard: sound while she talks isn't reported")
        // Two chunks while she thinks (3 are needed): reported, they cancelled nothing.
        g = TurnGate(level: learnerDb)
        check(unheardReports(&g, [speech(learnerDb), speech(learnerDb)] + pad, thinking: true) == [2],
              "unheard: 2 chunks while she thinks are reported")
    }

    // MARK: Very confident speech near the floor (console_call2.log: unheard prob 1.00 at -38/-37, floor -38)

    static func checkSure() {
        let sure = { (db: Float, words: [String]) in C(prob: 1.0, db: db, words: words) }
        // The call: prob 1.00 around the floor, one chunk dipping under it. Before, nothing started.
        var g = TurnGate(level: learnerDb)
        let dip = [sure(learnerDb - 12, []), sure(learnerDb - 14, ["i"]), sure(learnerDb - 11, ["i", "am"])]
        check(run(&g, dip) == [.startTurn], "confident speech dipping under the floor starts a turn")
        // Two confident chunks 14 dB under start a turn, which is kept (it's all at that level).
        g = TurnGate(level: learnerDb)
        let soft = (0..<6).map { i in sure(learnerDb - 14, Array(["i", "am", "fine"].prefix(i / 2 + 1))) }
            + (0..<10).map { _ in quiet(["i", "am", "fine"]) }
        check(run(&g, soft) == [.startTurn, .endTurn], "a confident voice 14 dB under the learner makes a turn")
        // One confident chunk alone doesn't; nor two less sure ones (0.8) under the floor.
        g = TurnGate(level: learnerDb)
        check(run(&g, [quiet(), sure(learnerDb - 14, []), quiet(), quiet()]).isEmpty, "one confident chunk starts nothing")
        g = TurnGate(level: learnerDb)
        check(run(&g, (0..<6).map { _ in C(prob: 0.8, db: learnerDb - 14) }).isEmpty, "prob 0.8 under the floor starts nothing")
        // Untuned: no lower floor (no level to measure from); everything counts as before.
        g = TurnGate()
        check(run(&g, [sure(-60, []), sure(-60, [])]) == [.startTurn], "untuned: as before")
        // While she thinks, 3 confident chunks are still needed.
        g = TurnGate(level: learnerDb)
        check(run(&g, [sure(learnerDb - 14, []), sure(learnerDb - 14, []), quiet()], thinking: true).isEmpty,
              "2 confident chunks don't cancel her reply")
        // A TV 16 and 18 dB down, at prob 1.00, starts nothing over 20 s, listening or while she thinks.
        for down: Float in [16, 18] {
            let tvSure = (0..<80).map { i in i % 9 == 8 ? quiet() : sure(learnerDb - down, ["the", "weather"]) }
            g = TurnGate(level: learnerDb)
            check(run(&g, tvSure).isEmpty, "a confident TV \(down) dB down starts no turn")
            g = TurnGate(level: learnerDb)
            check(run(&g, tvSure, thinking: true).isEmpty, "a confident TV \(down) dB down never cancels her reply")
        }
        // Over her voice nothing changes: her echo at prob 1.00 just under the floor starts no candidate,
        // and her echoed words still don't stop her.
        g = TurnGate(level: learnerDb)
        check(run(&g, (0..<12).map { _ in sure(learnerDb - 14, ["how", "was"]) }, mayaTalking: true,
                  mayaWords: ["how", "was", "your", "day"]).isEmpty, "her confident echo under the floor starts nothing")
        g = TurnGate(level: learnerDb)
        let echo = [sure(learnerDb, []), sure(learnerDb, []), sure(learnerDb, ["your"]), sure(learnerDb, ["your", "day"]),
                    quiet(), quiet(), quiet(), quiet()]
        check(run(&g, echo, mayaTalking: true, mayaWords: ["how", "was", "your", "day"]) == [.startCandidate, .dropCandidate],
              "her confident echo at the learner's level still doesn't stop her")
        // A turn with the TV carrying on 16 dB down after the learner stops is still the learner's.
        g = TurnGate(level: learnerDb)
        let over = (0..<6).map { i in speech(learnerDb, Array(["i", "like", "it"].prefix(i / 2 + 1))) }
            + (0..<16).map { i in i % 2 == 0 ? sure(learnerDb - 18, ["i", "like", "it"]) : quiet(["i", "like", "it"]) }
        check(run(&g, over, finished: false) == [.startTurn, .endTurn], "the TV after the learner doesn't hold the turn")
    }

    // MARK: One weak chunk doesn't reset the start (missed_first_words_2.md)

    static func checkWobble() {
        // The pre-roll covers the slowest start (3 chunks while she thinks, one weak chunk among them)
        // plus ~1 s before it.
        check(TurnGate.preRollChunks >= TurnGate.thinkingRun + 5, "pre-roll is at least 2 s")
        // A voice that wobbles around 0.5 at the learner's level starts a turn (soft "yes, I do").
        var g = TurnGate(level: learnerDb)
        check(run(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.45, db: learnerDb), C(prob: 0.7, db: learnerDb)]) == [.startTurn],
              "wobbly speech starts a turn")
        g = TurnGate()  // untuned: the same
        check(run(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.4, db: learnerDb), C(prob: 0.55, db: learnerDb)]) == [.startTurn],
              "wobbly speech starts a turn, untuned")
        // A soft wobble at the floor still starts; just under the floor doesn't.
        g = TurnGate(level: learnerDb)
        check(run(&g, [C(prob: 0.6, db: learnerDb - 11), C(prob: 0.4, db: learnerDb - 11), C(prob: 0.6, db: learnerDb - 11)]) == [.startTurn],
              "soft wobble at the floor starts a turn")
        g = TurnGate(level: learnerDb)
        check(run(&g, [C(prob: 0.6, db: learnerDb - 14), C(prob: 0.4, db: learnerDb - 14), C(prob: 0.6, db: learnerDb - 14)]).isEmpty,
              "a voice 14 dB under the learner starts nothing")
        // Still guarded: two weak chunks in a row, or a clearly quiet one, reset the run.
        g = TurnGate(level: learnerDb)
        check(run(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.4, db: learnerDb), C(prob: 0.4, db: learnerDb),
                       C(prob: 0.6, db: learnerDb), quiet()]).isEmpty, "two weak chunks reset the run")
        g = TurnGate(level: learnerDb)
        check(run(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.2, db: learnerDb), C(prob: 0.6, db: learnerDb), quiet()]).isEmpty,
              "a quiet chunk between two still resets")
        // Weak chunks alone never start anything.
        g = TurnGate(level: learnerDb)
        check(run(&g, Array(repeating: C(prob: 0.45, db: learnerDb), count: 20)).isEmpty, "weak chunks alone start nothing")
        // While she thinks, 0.6/0.45/0.7 is 2 high chunks, not 3: no turn yet.
        g = TurnGate()
        check(run(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.45, db: learnerDb), C(prob: 0.7, db: learnerDb)], thinking: true).isEmpty,
              "wobble doesn't cancel her reply early")
        // Her echo (while she talks or in her echo window) gets no slack: no candidate, no barge-in.
        g = TurnGate(level: learnerDb)
        check(run(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.45, db: learnerDb), C(prob: 0.7, db: learnerDb), quiet()],
                  mayaTalking: true, mayaWords: ["hello"]).isEmpty, "a wobble while she talks starts no candidate")
        g = TurnGate(level: learnerDb)
        let echoWobble = (0..<40).map { i in C(prob: i % 2 == 0 ? 0.6 : 0.45, db: learnerDb - 6, words: ["your", "day"]) }
        check(!run(&g, echoWobble, mayaTalking: true, mayaWords: ["how", "was", "your", "day"]).contains(.bargeIn),
              "her wobbling echo never stops her")
        // The TV wobbling 18 dB down starts nothing over 20 s, idle or while she thinks.
        let tvWobble = (0..<80).map { i in C(prob: i % 2 == 0 ? 0.6 : 0.45, db: tv, words: ["the", "news"]) }
        g = TurnGate(level: learnerDb)
        check(run(&g, tvWobble).isEmpty, "a wobbling TV starts no turn")
        g = TurnGate(level: learnerDb)
        check(run(&g, tvWobble, thinking: true).isEmpty, "a wobbling TV never cancels her reply")
    }

    // MARK: The mic bars follow the turn logic (missed_first_words_2.md)

    /// Feeds chunks and returns, per chunk, whether the bars would show.
    static func bars(_ g: inout TurnGate, _ chunks: [C], mayaTalking: Bool = false, mayaWords: Set<String> = [],
                     shown: Bool = false) -> [Bool] {
        chunks.enumerated().map { i, c in
            let a = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: mayaTalking, words: c.words,
                                          text: c.words.joined(separator: " "), mayaWords: mayaWords, now: Double(i) * 0.256))
            if a == .endTurn { g.turnUsed() }
            return g.hearing(mayaTalking: mayaTalking, candidateShown: shown)
        }
    }

    static func checkHearing() {
        // The learner: bars from their first voiced chunk, through the turn, off once it ends.
        var g = TurnGate(level: learnerDb)
        let b = bars(&g, [quiet(), speech(learnerDb), speech(learnerDb, ["i"]), speech(learnerDb, ["i", "like"])]
                     + Array(repeating: quiet(["i", "like", "it"]), count: 10))
        check(b[0] == false && b[1] && b[2] && b[3] && b.last == false, "bars: on with the learner, off after (got \(b))")
        // A cough: one chunk of bars, then off.
        g = TurnGate(level: learnerDb)
        check(bars(&g, [speech(learnerDb), quiet(), quiet()]) == [true, false, false], "bars: a cough is one chunk")
        // Never for the TV, her echo, or weak sound on its own.
        g = TurnGate(level: learnerDb)
        check(!bars(&g, (0..<40).map { i in i % 9 == 8 ? quiet() : speech(tv) }).contains(true), "bars: never for the TV")
        g = TurnGate(level: learnerDb)
        check(!bars(&g, Array(repeating: speech(learnerDb - 6, ["how", "was"]), count: 12), mayaTalking: true,
                    mayaWords: ["how", "was", "your", "day"]).contains(true), "bars: never for her echo")
        g = TurnGate(level: learnerDb)
        check(!bars(&g, Array(repeating: C(prob: 0.45, db: learnerDb), count: 12)).contains(true), "bars: never for weak sound alone")
        // An answer begun in her echo window shows once its words show.
        g = TurnGate(level: learnerDb)
        check(bars(&g, [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["yes"])], mayaTalking: true, shown: true).last == true,
              "bars: an answer after her line whose words show")
    }

    // MARK: The recogniser starts on the first voiced chunk (missed_first_words_2.md)

    /// Feeds chunks and returns, per chunk, whether the recogniser runs ahead of a turn.
    static func early(_ g: inout TurnGate, _ chunks: [C], talking: (Int) -> Bool = { _ in false },
                      thinking: Bool = false, mayaWords: Set<String> = []) -> [Bool] {
        chunks.enumerated().map { i, c in
            _ = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), mayaTalking: talking(i), thinking: thinking,
                                      words: c.words, mayaWords: mayaWords, now: Double(i) * 0.256))
            return g.early
        }
    }

    static func checkEarly() {
        // The learner: it starts on their first voiced chunk and hands over to the turn on the second.
        var g = TurnGate(level: learnerDb)
        var e = early(&g, [quiet(), speech(learnerDb), speech(learnerDb), speech(learnerDb)])
        check(e == [false, true, false, false] && g.mode == .turn, "early: first voiced chunk, then the turn (got \(e))")
        // Untuned too, and through a weak chunk (0.6, 0.45, 0.7).
        g = TurnGate()
        e = early(&g, [C(prob: 0.6, db: learnerDb), C(prob: 0.45, db: learnerDb), C(prob: 0.7, db: learnerDb)])
        check(e == [true, true, false] && g.mode == .turn, "early: through a weak chunk, untuned (got \(e))")
        // While she thinks: 3 chunks to the turn, the recogniser runs from the first.
        g = TurnGate(level: learnerDb)
        e = early(&g, [speech(learnerDb), speech(learnerDb), speech(learnerDb)], thinking: true)
        check(e == [true, true, false] && g.mode == .turn, "early: while she thinks (got \(e))")
        // A cough: started, then dropped about 1.5 s later with no turn.
        g = TurnGate(level: learnerDb)
        e = early(&g, [speech(learnerDb)] + Array(repeating: quiet(), count: 8))
        check(e.prefix(5).allSatisfy { $0 } && !e[6] && !e.last! && g.mode == .idle, "early: a cough is dropped after 1.5 s (got \(e))")
        // Never for the TV, weak sound alone, or a voice just under the floor.
        g = TurnGate(level: learnerDb)
        check(!early(&g, (0..<80).map { i in i % 9 == 8 ? quiet() : speech(tv, ["the", "news"]) }).contains(true),
              "early: never for the TV")
        g = TurnGate(level: learnerDb)
        check(!early(&g, (0..<80).map { i in C(prob: i % 2 == 0 ? 0.6 : 0.45, db: tv) }, thinking: true).contains(true),
              "early: never for a wobbling TV while she thinks")
        g = TurnGate(level: learnerDb)
        check(!early(&g, Array(repeating: C(prob: 0.45, db: learnerDb), count: 12)).contains(true), "early: never for weak sound alone")
        g = TurnGate(level: learnerDb)
        check(!early(&g, Array(repeating: speech(learnerDb - 13), count: 12)).contains(true), "early: never under the floor")
        // Never for her echo: while she plays or in her echo window, even at the learner's level.
        g = TurnGate(level: learnerDb)
        check(!early(&g, Array(repeating: speech(learnerDb, ["how", "was"]), count: 12), talking: { _ in true },
                     mayaWords: ["how", "was", "your", "day"]).contains(true), "early: never for her echo")
        g = TurnGate()
        check(!early(&g, Array(repeating: speech(learnerDb - 6), count: 12), talking: { _ in true }).contains(true),
              "early: never for her echo, untuned")
        // She starts talking (a ladder line) while it runs: dropped at once.
        g = TurnGate(level: learnerDb)
        e = early(&g, [speech(learnerDb), quiet(), quiet()], talking: { $0 >= 1 })
        check(e == [true, false, false], "early: dropped when she talks (got \(e))")
        // The existing guards are unchanged by it: the TV and her echo still start nothing.
        g = TurnGate(level: learnerDb)
        check(run(&g, (0..<80).map { i in i % 9 == 8 ? quiet() : speech(tv) }).isEmpty, "early: the TV still starts no turn")
    }

    // MARK: Speaking time counts soft chunks

    /// Runs a turn to its end and returns its speaking time and learnerSeconds.
    static func spoken(_ g: inout TurnGate, _ chunks: [C]) -> (Double, Double)? {
        for (i, c) in chunks.enumerated() {
            let a = g.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), words: c.words, text: c.words.joined(separator: " "),
                                          now: Double(i) * 0.256))
            if a == .endTurn { return (g.speakingSeconds, g.learnerSeconds) }
        }
        return nil
    }

    static func checkSpeakingTime() {
        let s = 0.256
        // 8 chunks of clear speech: 8 chunks either way.
        var g = TurnGate(level: learnerDb)
        let w = ["i", "like", "it"]
        var r = spoken(&g, Array(repeating: speech(learnerDb, w), count: 8) + Array(repeating: quiet(w), count: 12))
        check(r.map { abs($0.0 - 8 * s) < 0.01 && abs($0.1 - 8 * s) < 0.01 } == true, "speaking time: clear speech (got \(String(describing: r)))")
        // Soft speech (0.9 and 0.45 in turn, 10 chunks): all 10 are speaking time, 5 are over 0.5.
        g = TurnGate(level: learnerDb)
        let softTurn = (0..<10).map { i in C(prob: i % 2 == 0 ? 0.9 : 0.45, db: learnerDb, words: w) }
        r = spoken(&g, softTurn + Array(repeating: quiet(w), count: 12))
        check(r.map { abs($0.0 - 10 * s) < 0.01 && abs($0.1 - 5 * s) < 0.01 } == true, "speaking time: soft chunks count (got \(String(describing: r)))")
        // Pauses, and the TV behind the learner, don't.
        g = TurnGate(level: learnerDb)
        let mixed = [speech(learnerDb, w), speech(learnerDb, w), quiet(w), C(prob: 0.45, db: tv, words: w), speech(tv, w),
                     speech(learnerDb, w)] + Array(repeating: quiet(w), count: 12)
        r = spoken(&g, mixed)
        check(r.map { abs($0.0 - 3 * s) < 0.01 } == true, "speaking time: pauses and the TV don't count (got \(String(describing: r)))")
    }

    // MARK: Learner pacing

    /// A spoken turn: stretches of speech, each followed by a pause. `words` is what the recogniser
    /// has after that stretch, `smart` Smart Turn's probability at the pause's first quiet chunk.
    struct Stretch { var words: String; var chunks = 4; var pause: Double; var smart: Float }

    /// Runs a turn through the gate. Returns what ended it and after which stretch (index) and how
    /// many seconds of that pause; nil if it never ended.
    static func turnEnd(_ stretches: [Stretch], pacing: TurnPacing) -> (TurnGate.Action, Int, Double)? {
        var g = TurnGate(level: learnerDb, pacing: pacing)
        var t = 0.0
        var current = 0
        for (i, st) in stretches.enumerated() {
            current = i
            var chunks = (0..<st.chunks).map { _ in C(prob: 0.9, db: learnerDb, words: TurnPacing.words(st.words), text: st.words) }
            let quietCount = Int((st.pause / TurnGate.chunkSecs).rounded(.down))
            chunks += (0..<quietCount).map { _ in C(prob: 0.05, db: -70, words: TurnPacing.words(st.words), text: st.words) }
            var silent = 0
            for c in chunks {
                let chunk = TurnGate.Chunk(prob: c.prob, rms: rms(c.db), words: c.words, text: c.text ?? "", now: t)
                t += TurnGate.chunkSecs
                silent = c.prob < 0.5 ? silent + 1 : 0
                let a = g.step(chunk, turnFinished: { stretches[current].smart >= 0.5 })
                switch a {
                case .endTurn, .dropTurn: return (a, i, Double(silent) * TurnGate.chunkSecs)
                default: break
                }
            }
        }
        return nil
    }

    /// Before this change: ended at the first quiet chunk when Smart Turn said >= 0.5, else at 3.5 s.
    static func oldEnd(_ stretches: [Stretch]) -> (Int, Double)? {
        for (i, st) in stretches.enumerated() {
            if st.smart >= 0.5 && st.pause >= 0.256 { return (i, 0.256) }
            if st.pause >= 3.58 { return (i, 3.58) }
        }
        return nil
    }

    static func checkPacing() {
        // Reading the words so far.
        typealias T = TurnPacing.Tail
        let tails: [(String, T)] = [
            ("My name is Harsh.", .complete), ("My name is", .unfinished), ("Yes, it is.", .complete),
            ("I went to the", .unfinished), ("I think", .unfinished), ("I think so.", .complete),
            ("Umm", .fillersOnly), ("Haan, achha.", .fillersOnly), ("So", .fillersOnly), ("", .none),
            ("I like cricket so", .unfinished), ("I like cricket so matlab", .filler), ("I went there and umm", .filler),
            ("I work in testing,", .unfinished), ("because", .unfinished), ("Yes, I have.", .complete),
            ("I have three years of experience in", .unfinished), ("What do you do on weekends?", .complete),
            ("Me also.", .complete), ("I mean", .unfinished), ("Yes.", .complete), ("Okay.", .complete),
        ]
        for (text, want) in tails { check(TurnPacing.tail(text) == want, "tail of \"\(text)\" is \(want), got \(TurnPacing.tail(text))") }

        // Steps: setting, then +1 for A1/A2, +1 for interview/exam lessons, at most 3.
        check(TurnPacing(patience: .normal).step == 0, "normal is step 0")
        check(TurnPacing(patience: .more, beginner: true).step == 2, "more + beginner is step 2")
        check(TurnPacing(patience: .most, beginner: true, highStakes: true).step == 3, "clamped at 3")
        check(TurnPacing.Patience.standard == .more, "learners get More by default")
        for s in 0...3 {
            let p = TurnPacing(step: s)
            let quick = p.wait(smartTurnDone: true, tail: .complete)
            let unsure = p.wait(smartTurnDone: false, tail: .complete)
            let hes = p.wait(smartTurnDone: true, tail: .filler)
            let stuck = p.wait(smartTurnDone: false, tail: .unfinished)
            check(quick < unsure && unsure < hes && hes < stuck, "waits grow with doubt at step \(s)")
            check(quick >= 0.7 && quick <= 1.5 && stuck >= 2.5 && stuck <= 4.0, "waits in range at step \(s)")
        }
        // Confident speakers stay quick: a finished sentence ends in about 0.75-1 s.
        let done = [Stretch(words: "I work as a software engineer.", chunks: 10, pause: 3, smart: 0.97)]
        for (patience, most) in [(TurnPacing.Patience.normal, 0.8), (.more, 1.05)] {
            let r = turnEnd(done, pacing: TurnPacing(patience: patience))
            check(r?.0 == .endTurn && r!.2 <= most, "\(patience) ends a finished sentence by \(most) s (got \(String(describing: r)))")
        }

        // The learner going on right after their turn ended, before her first word (console_call2.log):
        // the same answer. 0.6 and 0.85 s are; 2 s isn't, nor once a word of hers was heard.
        check(TurnPacing.resumes(after: 0.85, heard: "") && TurnPacing.resumes(after: 0.6, heard: ""), "resumed within 1.5 s")
        check(!TurnPacing.resumes(after: 2.0, heard: ""), "2 s later is a new turn")
        check(!TurnPacing.resumes(after: 0.5, heard: "So,"), "after her first word it's a barge-in")
        check(TurnPacing(step: 2).resumed.step == 3 && TurnPacing(step: 3).resumed.step == 3, "resumed: one step more, at most 3")
        // "I'm Hersh." then a 2.3 s pause (Smart Turn 0.01, words complete): at step 2 the turn ended
        // before "A software engineer."; in a resumed turn it's waited out and both are one turn.
        let pieces = [Stretch(words: "I'm Hersh.", pause: 2.3, smart: 0.01),
                      Stretch(words: "I'm Hersh. A software engineer.", pause: 3, smart: 0.9)]
        check(turnEnd(pieces, pacing: TurnPacing(step: 2))?.1 == 0, "step 2 ends after the name")
        check(turnEnd(pieces, pacing: TurnPacing(step: 2).resumed)?.1 == 1, "a resumed turn waits for the rest")

        // Mid-sentence pauses of 1, 1.5, 2 and 3 s after "I went to the", Smart Turn wrongly saying
        // finished (0.57): before, she jumped in after 0.26 s every time.
        for pause in [1.0, 1.5, 2.0, 3.0] {
            let turn = [Stretch(words: "Yesterday I went to the", pause: pause, smart: 0.57),
                        Stretch(words: "Yesterday I went to the market with my friends.", pause: 3, smart: 0.64)]
            check(oldEnd(turn)?.0 == 0, "before: she cut in after \(pause) s pause")
            for patience in TurnPacing.Patience.allCases {
                let r = turnEnd(turn, pacing: TurnPacing(patience: patience))
                let limit = TurnPacing(patience: patience).wait(smartTurnDone: true, tail: .unfinished)
                if Double(Int(pause / TurnGate.chunkSecs)) * TurnGate.chunkSecs < limit - 0.01 {
                    check(r?.0 == .endTurn && r?.1 == 1, "\(patience): a \(pause) s pause after 'the' is waited out (got \(String(describing: r)))")
                } else {
                    check(r?.1 == 0, "\(patience): a \(pause) s pause at least \(limit) s ends the turn")
                }
            }
        }

        // Fillers never get an answer: "Umm" then silence is dropped, at any setting.
        for patience in TurnPacing.Patience.allCases {
            let r = turnEnd([Stretch(words: "Umm", chunks: 3, pause: 5, smart: 0.01)], pacing: TurnPacing(patience: patience))
            check(r?.0 == .dropTurn(.fillers), "\(patience): 'umm' alone is not answered (got \(String(describing: r)))")
            let h = turnEnd([Stretch(words: "Haan.", chunks: 2, pause: 5, smart: 0.24)], pacing: TurnPacing(patience: patience))
            check(h?.0 == .dropTurn(.fillers), "\(patience): 'haan' alone is not answered")
        }
        // "umm uh" while she talks never stops her, even loud; two real words still do.
        var g = TurnGate(level: learnerDb)
        let umm = [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["umm"]), speech(learnerDb, ["umm", "uh"]),
                   speech(learnerDb, ["umm", "uh"]), quiet(["umm", "uh"]), quiet(["umm", "uh"]), quiet(["umm", "uh"]),
                   quiet(["umm", "uh"])]
        let u = run(&g, umm, mayaTalking: true, mayaWords: ["how", "was", "your", "day"])
        check(!u.contains(.bargeIn), "fillers don't stop her (got \(u))")
        // One "umm" just after she finished isn't a one-word answer.
        g = TurnGate(level: learnerDb)
        let u1 = run(&g, [speech(learnerDb), speech(learnerDb), speech(learnerDb, ["umm"]), quiet(["umm"]),
                          quiet(["umm"]), quiet(["umm"]), quiet(["umm"])], mayaTalking: false)
        check(!u1.contains(.bargeIn), "one 'umm' isn't a turn")
        // Hold to talk: releasing after only "umm" isn't answered.
        g = TurnGate(level: learnerDb)
        let hu = run(&g, [speech(learnerDb), speech(learnerDb, ["umm"]), quiet(["umm"])], held: [true, true, false])
        check(hu == [.startTurn, .dropTurn(.fillers)], "hold to talk: 'umm' then release is dropped (got \(hu))")

        // Replay: Smart Turn's real probabilities on macOS `say` recordings (Rishi, en-IN, 140 wpm;
        // measured on the Mac, see learner_pacing.md), with their real pause lengths.
        let replays: [(String, [Stretch])] = [
            ("My name is.. umm.. Harsh, and I.. I work as a.. software engineer.", [
                Stretch(words: "My name is", pause: 1.5, smart: 0.15),
                Stretch(words: "My name is umm", chunks: 2, pause: 1.0, smart: 0.01),
                Stretch(words: "My name is umm Harsh, and I", pause: 0.8, smart: 0.01),
                Stretch(words: "My name is umm Harsh, and I I work as a", pause: 2.0, smart: 0.03),
                Stretch(words: "My name is umm Harsh, and I I work as a software engineer.", pause: 4, smart: 0.87)]),
            ("I think.. uh.. it is good because.. people can learn.", [
                Stretch(words: "I think", pause: 1.2, smart: 0.76),
                Stretch(words: "I think uh", chunks: 2, pause: 1.5, smart: 0.01),
                Stretch(words: "I think uh it is good because", pause: 2.0, smart: 0.01),
                Stretch(words: "I think uh it is good because people can learn.", pause: 4, smart: 0.01)]),
            ("I have three years of experience in.. in.. testing, and.. I want to grow.", [
                Stretch(words: "I have three years of experience in", pause: 1.5, smart: 0.97),  // Samantha
                Stretch(words: "I have three years of experience in in", chunks: 2, pause: 1.0, smart: 0.01),
                Stretch(words: "I have three years of experience in in testing, and", pause: 2.0, smart: 0.01),
                Stretch(words: "I have three years of experience in in testing, and I want to grow.", pause: 4, smart: 0.02)]),
            ("I like cricket so.. matlab.. I play every Sunday.", [
                Stretch(words: "I like cricket so", pause: 2.0, smart: 0.04),
                Stretch(words: "I like cricket so matlab", chunks: 2, pause: 1.5, smart: 0.82),  // Samantha
                Stretch(words: "I like cricket so matlab I play every Sunday.", pause: 4, smart: 0.95)]),
            ("What do you do on weekends?", [Stretch(words: "What do you do on weekends?", pause: 4, smart: 0.29)]),
        ]
        print("Replay (stretch the turn ended after / seconds of silence; last stretch = right):")
        for (name, turn) in replays {
            let old = oldEnd(turn)
            var row = String(format: "  %-72@ before %@", name as NSString,
                             old.map { String(format: "#%d %.2fs", $0.0 + 1, $0.1) } ?? "never")
            for patience in TurnPacing.Patience.allCases {
                let r = turnEnd(turn, pacing: TurnPacing(patience: patience))
                row += "  \(patience.title) " + (r.map { String(format: "#%d %.2fs", $0.1 + 1, $0.2) } ?? "never")
                check(r?.0 == .endTurn && r?.1 == turn.count - 1,
                      "\(patience): '\(name)' ends only after the last stretch (got \(String(describing: r)))")
            }
            print(row)
        }
    }

    // MARK: "Sorry, I missed that" (MissedTurn.swift)

    static func checkMissedTurn() {
        typealias M = MissedTurn
        func turn(words: Int = 0, seconds: Double = 2, share: Double = 1, levelKnown: Bool = true, held: Bool = false) -> M.Turn {
            M.Turn(words: words, seconds: seconds, share: share, levelKnown: levelKnown, held: held)
        }
        func asks(_ t: M.Turn, lastMissed: Bool = false, asked: Int = 0) -> Bool { M.asks(t, lastMissed: lastMissed, asked: asked) }
        check(asks(turn()), "missed: 2 s of the learner's voice and no words: she asks")
        check(asks(turn(seconds: 1.024)) && !asks(turn(seconds: 0.768)), "missed: 4 chunks of voice ask, 3 don't")
        check(!asks(turn(seconds: 0)), "missed: no voice (her own echo blanked a silent turn): nothing")
        check(!asks(turn(words: 1)) && !asks(turn(words: 5)), "missed: any words (an answer, umm, her echo): never")
        check(!asks(turn(), lastMissed: true), "missed: never twice in a row")
        check(asks(turn(), asked: 2) && !asks(turn(), asked: 3) && !asks(turn(), asked: 9), "missed: at most three a call")
        check(!asks(turn(share: 0.7)) && asks(turn(share: 0.75)), "missed: a turn mostly below the learner's level (a TV) never asks")
        check(!asks(turn(levelKnown: false)), "missed: with no learner level yet a TV can't be told apart: nothing")
        check(asks(turn(share: 0, levelKnown: false, held: true)), "missed: Hold to Talk held is the learner, whatever the level")
        check(!asks(turn(seconds: 0.5, held: true)) && !asks(turn(held: true), lastMissed: true), "missed: Hold to Talk keeps the other rules")
        check(M.lines.count >= 2 && Set(M.lines).count == M.lines.count, "missed: more than one line, none twice")
        for line in M.lines {
            check(line.hasPrefix("Sorry, ") && line.split(separator: " ").count <= 9, "missed: a short sorry: \(line)")
            check(line.filter { $0 == "?" }.count == 1 && line.hasSuffix("?"), "missed: asks once, at the end: \(line)")
            check(SilenceLadder.isQuestion(line) && SilenceLadder.lastQuestion(in: line) != nil, "missed: reads as a question: \(line)")
            check(!line.contains("\"") && !line.contains("("), "missed: nothing the voice can't say: \(line)")
        }
        // The numbers as CallEngine keeps them: read before each chunk, since a no-words drop clears the gate's counts.
        func through(_ chunks: [C]) -> (actions: [TurnGate.Action], seconds: Double, share: Double) {
            var gate = TurnGate(level: learnerDb)
            var before = (seconds: 0.0, share: 0.0)
            var actions: [TurnGate.Action] = []
            for (i, c) in chunks.enumerated() {
                let now = (gate.speakingSeconds, gate.share)
                let a = gate.step(TurnGate.Chunk(prob: c.prob, rms: rms(c.db), now: Double(i) * TurnGate.chunkSecs))
                if a != .none && a != .feed { actions.append(a) }
                if a == .endTurn || a == .dropTurn(.noWords) { before = a == .endTurn ? (gate.speakingSeconds, gate.share) : now }
            }
            return (actions, before.seconds, before.share)
        }
        // A short turn the recogniser gave nothing for ends as a turn, with the voice and share to ask.
        let kept = through(Array(repeating: speech(learnerDb), count: 4) + Array(repeating: quiet(), count: 12))
        check(kept.actions == [.startTurn, .endTurn], "missed: four chunks of the learner with no words end as a turn: \(kept.actions)")
        check(asks(M.Turn(words: 0, seconds: kept.seconds, share: kept.share, levelKnown: true)),
              "missed: that turn asks (\(kept.seconds) s, share \(kept.share))")
        // Three seconds of the learner mumbling: the gate drops it for having no words, and she asks.
        let mumble = through(Array(repeating: speech(learnerDb), count: 8) + Array(repeating: quiet(), count: 6))
        check(mumble.actions == [.startTurn, .dropTurn(.noWords)], "missed: a long turn with no words is the gate's no-words drop: \(mumble.actions)")
        check(asks(M.Turn(words: 0, seconds: mumble.seconds, share: mumble.share, levelKnown: true)),
              "missed: the learner's no-words drop asks (\(mumble.seconds) s, share \(mumble.share))")
        // Two chunks of the learner, then a TV carrying on: a short turn with half a second of their voice. No ask.
        let overTv = through([speech(learnerDb), speech(learnerDb)] + Array(repeating: speech(tv), count: 14))
        check(overTv.actions == [.startTurn, .endTurn] && overTv.seconds < M.minSeconds,
              "missed: a TV after two chunks of the learner adds no voice: \(overTv.actions), \(overTv.seconds) s")
        check(!asks(M.Turn(words: 0, seconds: overTv.seconds, share: overTv.share, levelKnown: true)), "missed: so it never asks")
        // The learner's two chunks, then far-away talk mixed in at speech level: mostly below their level. No ask.
        let mixed = through([speech(learnerDb), speech(learnerDb), speech(tv), speech(tv), speech(tv), speech(learnerDb),
                             speech(tv), speech(tv), speech(tv), speech(learnerDb), speech(tv), speech(tv), speech(tv),
                             speech(learnerDb), speech(tv), speech(tv), speech(tv)])
        check(mixed.actions.last == .dropTurn(.noWords) && mixed.share < TurnGate.loudShare,
              "missed: talk mostly below the learner's level is dropped with a low share: \(mixed.actions), \(mixed.share)")
        check(!asks(M.Turn(words: 0, seconds: mixed.seconds, share: mixed.share, levelKnown: true)), "missed: and it never asks")
    }

    // MARK: Silence ladder (spec_silence_ladder.md 7)

    /// Runs the ladder from 0 to `until` seconds of eligible quiet; returns (second, action) for each rung.
    static func ladderRun(_ l: inout SilenceLadder, _ level: SilenceLadder.Level, _ mode: SilenceLadder.Mode,
                          until: Double = 40) -> [(Double, SilenceLadder.Action)] {
        var out: [(Double, SilenceLadder.Action)] = []
        var t = 0.0
        while t <= until {
            let a = l.step(elapsed: t, level: level, mode: mode)
            if a != .none { out.append((t, a)) }
            t += 0.25
        }
        return out
    }

    static func same(_ a: [(Double, SilenceLadder.Action)], _ b: [(Double, SilenceLadder.Action)]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
    }

    static func checkSilenceLadder() {
        typealias L = SilenceLadder
        func fresh(_ level: L.Level, _ mode: L.Mode) -> [(Double, L.Action)] { var l = L(); return ladderRun(&l, level, mode) }
        // 1-5: the table.
        check(same(fresh(.beginner, .friendly), [(4, .nod), (8, .reassure), (15, .offer), (20, .openHints)]), "ladder: friendly A1/A2")
        check(same(fresh(.other, .friendly), [(5, .nod), (10, .reassure), (18, .offer), (25, .pulseHint)]), "ladder: friendly B1")
        check(L.Level(cefr: nil) == .other && L.Level(cefr: "B2") == .other && L.Level(cefr: "C1") == .other
              && L.Level(cefr: "a2") == .beginner && L.Level(cefr: "A1") == .beginner, "ladder: levels")
        for level in [L.Level.beginner, .other] {
            check(same(fresh(level, .realistic), [(10, .reassure), (20, .offer), (28, .pulseHint)]), "ladder: realistic \(level)")
            check(same(fresh(level, .tough), [(12, .nod), (22, .reassure), (30, .offer)]), "ladder: tough \(level)")
            check(same(fresh(level, .quiet), [(8, .pulseHint)]), "ladder: quiet \(level)")
        }
        // 6-7: nothing before 4 s; pressure never reassures sooner; rungs at least minGap apart.
        let b1 = fresh(.other, .friendly)
        func at(_ run: [(Double, L.Action)], _ kinds: [L.Action]) -> Double? { run.first { kinds.contains($0.1) }?.0 }
        for mode in [L.Mode.friendly, .realistic, .tough, .quiet] {
            for level in [L.Level.beginner, .other] {
                let run = fresh(level, mode)
                check(run.allSatisfy { $0.0 >= 4 }, "ladder: nothing before 4 s (\(mode), \(level))")
                check(zip(run, run.dropFirst()).allSatisfy { $1.0 - $0.0 >= L.minGap }, "ladder: min gap (\(mode), \(level))")
                if mode == .realistic || mode == .tough {
                    for kinds in [[L.Action.reassure], [.offer], [.openHints, .pulseHint]] {
                        if let t = at(run, kinds), let f = at(b1, kinds) { check(t >= f, "ladder: \(mode) \(kinds) not sooner than friendly") }
                    }
                }
            }
        }
        // 8: a jump doesn't bunch rungs.
        var j = L()
        check(j.step(elapsed: 30, level: .beginner, mode: .friendly) == .nod, "ladder: jump gives the nod only")
        check(j.step(elapsed: 30, level: .beginner, mode: .friendly) == .none, "ladder: then the gap")
        check(j.step(elapsed: 34, level: .beginner, mode: .friendly) == .reassure, "ladder: reassure 4 s later")
        // 9: once per question.
        var once = L()
        _ = ladderRun(&once, .beginner, .friendly)
        check(ladderRun(&once, .beginner, .friendly).isEmpty, "ladder: once per question")
        // 10: never reassure on two questions in a row.
        var row = L()
        _ = ladderRun(&row, .beginner, .friendly)
        row.newQuestion()
        let second = ladderRun(&row, .beginner, .friendly).map(\.1)
        check(second == [.nod, .offer, .openHints], "ladder: no reassure twice in a row, got \(second)")
        row.newQuestion()
        check(ladderRun(&row, .beginner, .friendly).map(\.1).contains(.reassure), "ladder: the third question reassures again")
        // 11: caps per call.
        var caps = L()
        var reassures = 0, offers = 0
        for _ in 0..<5 {
            caps.newQuestion()
            let r = ladderRun(&caps, .beginner, .friendly).map(\.1)
            reassures += r.filter { $0 == .reassure }.count
            offers += r.filter { $0 == .offer }.count
        }
        check(reassures <= L.reassureCap && offers <= L.offerCap && offers == 2, "ladder: caps (\(reassures) reassures, \(offers) offers)")
        // 12: after a rephrase, nod then the last rung.
        var re = L()
        re.newQuestion(afterRephrase: true)
        check(same(ladderRun(&re, .beginner, .friendly), [(4, .nod), (20, .openHints)]), "ladder: after a rephrase")
        // 13: no to the offer: only the last rung.
        var no = L()
        var t = 0.0
        while t <= 15 { _ = no.step(elapsed: t, level: .beginner, mode: .friendly); t += 0.25 }
        no.declined()
        var rest: [L.Action] = []
        while t <= 40 { let a = no.step(elapsed: t, level: .beginner, mode: .friendly); if a != .none { rest.append(a) }; t += 0.25 }
        check(rest == [.openHints], "ladder: declined leaves the last rung, got \(rest)")
        // 14: finish.
        var done = L()
        done.finish()
        check(ladderRun(&done, .beginner, .friendly).isEmpty, "ladder: finish stops it")
        // 15: an auto-open closed twice turns into a pulse.
        var closed = L()
        closed.helpDeclined()
        closed.helpDeclined()
        check(ladderRun(&closed, .beginner, .friendly).last?.1 == .pulseHint, "ladder: declined help pulses")
        // 16: lines.
        for mode in [L.Mode.friendly, .realistic, .tough] {
            for line in L.reassure(mode) + L.offer(mode) + L.okay(mode) {
                let lower = line.lowercased()
                check(line.split(separator: " ").count <= 8, "ladder line short: \(line)")
                check(!["great", "good job", "well done", "perfect", "amazing", "!"].contains { lower.contains($0) }, "ladder line no praise: \(line)")
            }
        }
        var bag = L()
        var prev = ""
        for _ in 0..<12 {
            let line = bag.line("reassure", from: L.reassure(.friendly))
            check(line != prev, "ladder: no line twice in a row")
            prev = line
        }
        // 17-19: answers to the offer.
        for yes in ["yes", "Yeah.", "okay please", "haan ji", "yes, another way please", "can you repeat", "say it again"] {
            check(L.isYes(yes), "isYes: \(yes)")
        }
        for not in ["Yes, I work in Pune.", "yes I like cricket a lot", "no", "umm"] { check(!L.isYes(not), "not isYes: \(not)") }
        for no in ["no", "No, it's okay.", "wait", "ek minute"] { check(L.isNo(no), "isNo: \(no)") }
        check(!L.isNo("no idea what to say about my job"), "an answer isn't a no")
        check(L.wantsOther("something else") && L.wantsOther("ask another question"), "wantsOther")
        check(!L.wantsOther("I want to talk about something else in my job"), "a long answer isn't wantsOther")
        // 20: the repeat.
        check(L.lastQuestion(in: "That sounds fun. What do you do on weekends?") == "What do you do on weekends?", "lastQuestion")
        check(L.lastQuestion(in: "That sounds fun.") == nil, "lastQuestion: none")
        check(L.rephraseNote(lesson: true).hasSuffix("stay in the scene.") && !L.rephraseNote(lesson: false).contains("\""), "rephrase note")
    }
}
