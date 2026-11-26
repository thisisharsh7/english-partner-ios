// Model-free checks of LessonJudge (the code around the model): the word list the garble filter needs,
// and review() with known-wrong stub brains (tests/corrections/StubLlama.swift), so the code rules,
// keepsMeaning and the failure count are exercised without a model (checks_can_fail.md 5.2-5.3).
// Run: scripts/check_judge.sh
import Foundation

/// LessonJudge asks CallEngine which brain to use; the stub brain is always passed in.
enum CallEngine { @MainActor static var appleBrainAvailable = false }

@main
struct CheckJudge {
    static var failures = 0, checks = 0
    nonisolated(unsafe) static var asked: [String] = []  // the numbered lists the brain was asked (LessonJudge.heard)
    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    static func review(_ lines: [String], _ mode: String) async -> [SayBetter] { await reviewed(lines, mode).pairs }

    static func reviewed(_ lines: [String], _ mode: String, verify: LessonJudge.Verify? = nil) async -> (pairs: [SayBetter], unsure: Int) {
        let brain = try! LlamaBrain(modelPath: "stub:\(mode)", name: "Maya", greeting: "Hi!")
        // review hands back copies too (the brain wrote every line back); the recap keeps real fixes only.
        let out = await LessonJudge.review(lines, lesson: nil, llama: brain, verify: verify)
        return (out.pairs.filter { SayBetter.isFix(said: $0.said, better: $0.better) }, out.unsure)
    }

    static func main() async {
        // The word list (NaturalLanguage's English embedding). Without it isWord says yes to everything and
        // the garble filter is off with no message.
        check(LessonJudge.hasWordList, "no English word list (NLEmbedding): the garble filter would be off")
        check(!LessonJudge.isWord("selfiest") && !LessonJudge.isWord("genres-ish"), "isWord rejects words that aren't English")
        check(LessonJudge.isWord("cricket") && LessonJudge.isWord("market"), "isWord knows English words")

        let rule = "I am working here since two years."        // a code rule fixes it
        let indian = "I'm from Chennai only."                     // valid Indian English
        let brainOnly = "Yesterday my sister tell me a funny story."  // only a brain can fix it
        check(SayBetter.ruleFix(rule) == "I have been working here for two years." && SayBetter.ruleFix(brainOnly) == nil,
              "the lines mean what this check assumes")
        let lines = [rule, indian, brainOnly]

        // A brain that copies every line back: only the code rule's fix comes out.
        var pairs = await review(lines, "unchanged")
        check(pairs.map(\.better) == ["I have been working here for two years."], "copy brain: the rule's fix only, got \(pairs.map(\.better))")
        check(pairs.allSatisfy { lines.contains($0.said) }, "a pair always shows the learner's own line")

        // A brain that invents facts: keepsMeaning drops every padded addition; the rule's fix stays.
        pairs = await review(lines, "invent")
        check(!pairs.contains { $0.better.contains("Google") }, "invented facts never come out of review: \(pairs.map(\.better))")
        check(pairs.contains { $0.said == rule }, "the rule's fix survives an inventing brain")

        // A brain that "fixes" correct Indian English by deleting a word: not kept.
        pairs = await review(lines, "overcorrect")
        check(!pairs.contains { $0.said == indian }, "dropping only from valid Indian English isn't a fix: \(pairs.map(\.better))")

        // Not sure (small_model_code_does_the_work.md 3.1): a model-only fix shows only when the second check
        // confirms it, and a brain that changes a ruled line further is a conflict; both are left out and counted.
        var out = await reviewed(lines, "lazy", verify: { _, _ in false })
        check(out.pairs.map(\.said) == [rule] && out.unsure == 1, "an unconfirmed model fix is left out and counted: \(out)")
        out = await reviewed(lines, "lazy", verify: { said, _ in said == brainOnly })
        check(out.pairs.map(\.said) == [rule, brainOnly] && out.unsure == 0, "a confirmed model fix shows: \(out)")
        out = await reviewed(lines, "lazy")
        check(out.pairs.map(\.said) == [rule, brainOnly] && out.unsure == 0, "no second check: model fixes show as before: \(out)")
        out = await reviewed(lines, "overcorrect", verify: { _, _ in true })
        check(!out.pairs.contains { $0.said == rule } && out.unsure >= 1, "a brain that changes the rule's fix is a conflict, left out: \(out)")

        // A dead brain: counted, not silently scored as "nothing to fix".
        LessonJudge.modelFailures = 0
        pairs = await review(lines, "empty")
        check(LessonJudge.modelFailures == 1, "a dead brain is counted, got \(LessonJudge.modelFailures)")
        check(pairs.map(\.said) == [rule], "the code rules still work without a brain")

        // The recap grammar (off by default): the GBNF for three lines, and its language in code. Anything it
        // allows parses in full (no parse failure); what today's parser loses (a missing number, a thinking
        // line, a blank line body) it doesn't allow. The hand-made sample recording's answers fit it as they are.
        let gbnf = LessonJudge.recapGrammar(3)
        check(gbnf.hasPrefix("root ::= line1 line2 line3\n") && gbnf.contains("line3 ::= \"3. \" body \"\\n\"")
              && gbnf.contains("{0,199}") && !gbnf.contains("?"), "recapGrammar(3): \(gbnf)")
        check(!LessonJudge.useGrammar || ProcessInfo.processInfo.environment["SAYBOL_RECAP_GRAMMAR"] == "1", "the grammar is off by default")
        for good in ["1. OK\n2. I went home.\n3. OK\n", "1. Yesterday my sister told me a story.\n2. OK\n3. OK\n"] {
            check(LessonJudge.fitsRecapGrammar(good, count: 3) && SayBetter.answered(good, 3).count == 3, "allowed and parsed: \(good)")
        }
        for bad in ["1. OK\n2. OK\n", "<think>\n</think>\n1. OK\n2. OK\n3. OK\n", "1. OK\n2.  \n3. OK\n", "1. OK\n3. OK\n2. OK\n",
                    "1. OK\n2. OK\n3. OK", "- OK\n- OK\n- OK\n"] {
            check(!LessonJudge.fitsRecapGrammar(bad, count: 3), "not allowed: \(bad.debugDescription)")
        }
        check(!LessonJudge.fitsRecapGrammar("1. OK\n2. OK\n", count: 3) && SayBetter.answered("1. OK\n2. OK\n", 3).count == 2,
              "a missing number: a parse failure today, impossible under the grammar")
        if let data = FileManager.default.contents(atPath: "tests/corrections/recorded/sample.json"),
           let rec = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let sets = rec["sets"] as? [String: [String: Any]] {
            var numbered = 0, fit = 0
            for set in sets.values {
                for a in set["answers"] as? [[String: Any]] ?? [] {
                    guard let ask = a["ask"] as? String, ask.hasPrefix("1. "), let answer = (a["answer"] as? [String])?.first else { continue }
                    numbered += 1
                    if LessonJudge.fitsRecapGrammar(answer + "\n", count: ask.split(separator: "\n").count) { fit += 1 }
                }
            }
            check(numbered > 0 && fit == numbered, "the sample recording's numbered answers fit the grammar: \(fit)/\(numbered)")
        } else {
            check(false, "tests/corrections/recorded/sample.json readable")
        }
        // A stub brain that leaves the last number out: a parse failure today, none with the grammar's shape.
        LessonJudge.parseFailures = 0
        _ = await review(lines, "short")
        let free = LessonJudge.parseFailures
        LessonJudge.useGrammar = true
        LessonJudge.parseFailures = 0
        _ = await review(lines, "short")
        LessonJudge.useGrammar = false
        check(free > 0 && LessonJudge.parseFailures == 0, "parse failures with a short brain: \(free) free, \(LessonJudge.parseFailures) with the grammar")

        // The recap cache's side of sayItBetter (RecapCache.swift; ai_once_replay_as_code.md R4): known lines skip the
        // model, a known fix still goes through sift, and clean verdicts come only from an answer that worked.
        let clean = "We went to the market on Sunday."
        let three = [rule, clean, brainOnly]
        let lazy = try! LlamaBrain(modelPath: "stub:lazy", name: "Maya", greeting: "Hi!")
        LessonJudge.heard = { question, _ in CheckJudge.asked.append(question) }
        asked = []
        let first = await LessonJudge.sayItBetter(three, llama: lazy)
        check(first.hits == 0 && asked.count == 1 && first.checked.count == 3 && first.checked[clean] == .some(nil)
              && first.checked[rule] == .some("I have been working here for two years.")
              && first.checked[brainOnly] == .some("Yesterday my sister told me a funny story."),
              "a new recap keeps the clean line and the shown fixes: \(first.checked)")
        asked = []
        let again = await LessonJudge.sayItBetter(three, llama: lazy, known: first.checked)
        check(again.hits == 3 && asked.isEmpty && again.checked.isEmpty && again.pairs == first.pairs,
              "every line known: no model call, the same pairs in the same order: \(again.pairs.map(\.said))")
        asked = []
        let some = await LessonJudge.sayItBetter(three, llama: lazy, known: [clean: nil, "I like tea a lot.": nil])
        check(some.hits == 1 && asked.count == 1 && !asked[0].contains("market") && some.pairs.count == 2,
              "a known clean line isn't asked again: \(asked)")
        let notFix = await LessonJudge.sayItBetter(three, llama: lazy, known: [clean: clean.lowercased(), rule: nil, brainOnly: nil])
        check(notFix.pairs.isEmpty && notFix.hits == 3, "a known fix still goes through sift: \(notFix.pairs)")
        let dead = await LessonJudge.sayItBetter(three, llama: try! LlamaBrain(modelPath: "stub:empty", name: "Maya", greeting: "Hi!"))
        check(!dead.checked.keys.contains(clean) && !dead.checked.keys.contains(brainOnly)
              && dead.checked[rule] == .some("I have been working here for two years."),
              "a dead brain's lines aren't kept as clean: \(dead.checked)")

        // The recap during the call (RecapAhead.swift; speed_budget.md 2): lines checked six at a time as they are
        // said give the recap that asking them all at hang-up gives, and hang-up asks only the lines left over.
        let cached = "I have a meeting at ten tomorrow."
        let misheard = "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital."
        let said = [rule, "Yes please.", clean, brainOnly, indian, "I like to play cricket with my friends.",
                    "My manager tell me to finish the report.", clean, misheard, "The food at that place was very good.",
                    "I want to improve my English for interviews.", "My mother tell me to study every day.",
                    "I usually wake up at six in the morning.", "I am knowing him since two years.",
                    "They tell me the train was late again.", "I think the weather is nice today.", cached,
                    "My friends tell me about a new job."]
        let last = ["I think the weather is nice today.", "My friends tell me about a new job."]
        check(SayBetter.fragmented(misheard) && SayBetter.recapLines(said).clear.count == 11 && SayBetter.recapLines(said).all.count == 12,
              "the call's lines mean what this check assumes: \(SayBetter.recapLines(said).clear)")
        for mode in ["lazy", "overcorrect", "unchanged", "invent", "empty", "short"] {
            let brain = try! LlamaBrain(modelPath: "stub:\(mode)", name: "Maya", greeting: "Hi!")
            let after = await LessonJudge.sayItBetter(said, llama: brain, known: [cached: nil])
            // The call, a line at a time: every batch RecapAhead makes due is checked as CallEngine checks it.
            var ahead = RecapAhead(scene: "")
            var batches = 0
            for n in 1...said.count {
                guard ahead.mayStart(brain: .qwen, learnerTalking: true, thinking: false, hot: false),
                      let batch = ahead.due(Array(said.prefix(n)), known: [cached]) else { continue }
                ahead.started(batch)
                let r = await LessonJudge.reviewAhead(batch, lesson: nil, llama: brain)
                ahead.finished(batch, fixes: r.fixes, doubted: r.doubted, failed: r.failed)
                batches += 1
            }
            asked = []
            let during = await LessonJudge.sayItBetter(said, llama: brain, known: [cached: nil], early: ahead.early, doubted: ahead.doubted)
            check(during.pairs == after.pairs && during.skipped == after.skipped && during.unsure == after.unsure
                  && during.checked == after.checked && during.hits == after.hits,
                  "\(mode): the recap is the same with batches during the call: \(during) vs \(after)")
            let dead = mode == "empty" || mode == "short"  // every batch fails: nothing is kept, hang-up asks it all
            check(batches == (dead ? RecapAhead.maxMisses : 2) && ahead.verdicts.count == (dead ? 0 : 12)
                  && ahead.waiting(said, known: [cached]) == (dead ? SayBetter.recapLines(said).clear.filter { $0 != cached } : last),
                  "\(mode): \(batches) batches in the call, left for hang-up: \(ahead.waiting(said, known: [cached]))")
            if mode == "overcorrect" {
                check(ahead.doubted == [rule, "I am knowing him since two years."] && during.unsure == 1,
                      "a line left out as not sure in the call is counted at hang-up if the recap still looks at it: \(ahead.doubted), \(during.unsure)")
            }
            if mode == "empty" { continue }  // a dead brain's answers are never heard
            check(asked == (dead ? asked : [LessonJudge.numberedList(last)]) && asked.count == (dead ? 2 : 1),
                  "\(mode): hang-up asks only the lines left over: \(asked)")
        }
        LessonJudge.heard = nil

        print("\(checks) checks")
        if checks < 52 { print("FAIL: only \(checks) checks ran (expected 52+)"); exit(1) }
        print(failures == 0 ? "judge checks passed" : "\(failures) judge check(s) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
