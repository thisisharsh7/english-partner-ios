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
    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    static func review(_ lines: [String], _ mode: String) async -> [SayBetter] {
        let brain = try! LlamaBrain(modelPath: "stub:\(mode)", name: "Maya", greeting: "Hi!")
        // review hands back copies too (the brain wrote every line back); the recap keeps real fixes only.
        return await LessonJudge.review(lines, lesson: nil, llama: brain).filter { SayBetter.isFix(said: $0.said, better: $0.better) }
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

        // A dead brain: counted, not silently scored as "nothing to fix".
        LessonJudge.modelFailures = 0
        pairs = await review(lines, "empty")
        check(LessonJudge.modelFailures == 1, "a dead brain is counted, got \(LessonJudge.modelFailures)")
        check(pairs.map(\.said) == [rule], "the code rules still work without a brain")

        print("\(checks) checks")
        if checks < 11 { print("FAIL: only \(checks) checks ran (expected 11+)"); exit(1) }
        print(failures == 0 ? "judge checks passed" : "\(failures) judge check(s) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
