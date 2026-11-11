// Checks the hint logic that needs no model: tier progression, fuzzy credit, canned fallback, parsing.
// Run on the Mac from the repo root:
//   xcrun swiftc -swift-version 5 -enable-bare-slash-regex -parse-as-library -o /tmp/hints_check tests/hints_check/main.swift \
//     EnglishPartner/Hints.swift EnglishPartner/Safety.swift EnglishPartner/Brain.swift EnglishPartner/Persona.swift EnglishPartner/Lesson.swift EnglishPartner/Variety.swift && /tmp/hints_check
import Foundation

@main
struct HintsCheck {
    @MainActor static func main() {
        var failures = 0, checks = 0
        let minChecks = 43  // the cases this file has today; raise it when adding some
        func check(_ ok: Bool, _ what: String, line: Int = #line) {
            checks += 1
            if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
        }

        // Starters and frames made in code.
        check(Hints.starter(from: "I usually play cricket with my friends.") == "I usually...", "starter 2 words")
        check(Hints.starter(from: "Not much, I just relax at home.") == "Not much, ...", "starter ends at comma")
        check(Hints.starter(from: "What about you?") == "What about...?", "starter of a question")
        check(Hints.frame(from: "I'd like a coffee, please.") == "I'd like ___.", "frame from sentence")

        // Tiers: tap = starter, again = frame, again = full, then it stays.
        let o = HintOption(intent: .answer, starter: "I usually...", frame: "I usually ___ with my friends.",
                           full: "I usually play cricket with my friends.")
        var tiers = HintTiers(start: .starter)
        check(tiers.tier(for: o) == .starter, "starts at starter")
        check(tiers.advance(o) == .frame, "second tap frame")
        check(tiers.advance(o) == .full, "third tap full")
        check(tiers.advance(o) == .full, "stays at full")
        check(tiers.deepest == .full, "deepest tier tracked")
        // A1 starts at the frame; tiers are per chip.
        var a1 = HintTiers(start: HintLevel.a1.startTier)
        let other = HintOption(intent: .detail, full: "My city is very hot today.")
        check(a1.tier(for: o) == .frame, "A1 starts at frame")
        a1.advance(o)
        check(a1.tier(for: other) == .frame, "other chip unaffected")
        // A tier with nothing new is skipped.
        let flat = HintOption(intent: .ask, starter: "What about you?", frame: "What about you?", full: "What about you?")
        check(flat.tiers == [.starter], "identical tiers collapse")

        // Fuzzy credit.
        let shown = ["I usually play cricket with my friends.", "Not much, I just relax at home."]
        check(Hints.classify("I usually play cricket with my friends", against: shown) == .verbatim, "verbatim")
        check(Hints.classify("I usually played cricket with my friend", against: shown) == .verbatim, "verbatim with stems")
        check(Hints.classify("Usually I play football with my brother and cousins near our school", against: shown) == .adapted,
              "adapted")
        check(Hints.classify("I went to the market with my mother", against: shown) == .own, "own words")
        check(Hints.classify("Could you say that again?", against: Hints.repairs) == .verbatim, "repair phrase verbatim")
        check(Hints.classify("sorry what does kabaddi mean", against: Hints.repairs) == .verbatim, "repair frame verbatim")

        // Canned fallback by the shape of her line.
        let yesNo = Hints.canned(for: "Do you like cricket?")
        check(yesNo.map(\.intent) == [.answer, .detail, .ask], "yes/no intents")
        check(yesNo[0].full == "Yes, I think so.", "yes/no answer")
        check(Hints.canned(for: "What do you usually do on weekends?")[0].starter == "I think...", "wh question")
        check(Hints.canned(for: "Hi, I'm Maya! How's your day going?")[0].full.hasPrefix("I'm good"), "greeting")
        check(Hints.canned(for: "I love rainy days.").last?.full == "Oh, why is that?", "statement ask-back")
        let lesson = Hints.canned(for: "What would you like?", lessonGoalHint: "Try: I'd like a coffee, please.")
        check(lesson.first?.fromLesson == true && lesson.first?.full == "I'd like a coffee, please.", "lesson goal first")
        check(lesson.first?.starter == "I'd like...", "lesson goal starter")
        check(lesson.count == 3 && !lesson.dropFirst().contains { $0.intent == .answer }, "lesson replaces answer")

        // Parsing a plain-text model (Qwen) and the safety filter.
        let parsed = Hints.parseLines("<think>\n\n</think>\n1. I usually play cricket. | I usually play ___.\n2. I just stay home 😊\n")
        check(parsed.count == 2, "two parsed lines")
        check(parsed.first?.frame == "I usually play ___.", "parsed frame kept")
        check(parsed.last?.full == "I just stay home", "emoji removed")
        check(parsed.last?.frame.contains("___") == true, "missing frame derived")
        check(Hints.parseLines("I like sex talk | ___").isEmpty, "unsafe line dropped")

        // The engine's canned path: instant hints, tiers by level, credit only when opened.
        let engine = HintEngine(backend: .canned)
        engine.prepare(lastTutorLine: "Do you like cricket?", recentTurns: [], level: .a2)
        check(engine.hints?.options.count == 3 && engine.hints?.generated == false, "canned ready at once")
        check(engine.learnerFinished("Yes I do") == nil, "no credit without opening")
        engine.prepare(lastTutorLine: "Do you like cricket?", recentTurns: [], level: .a2)
        engine.open()
        let first = engine.hints!.options[0]
        check(engine.text(for: first) == "Yes, ...", "engine starter")
        engine.advance(first)
        engine.advance(first)
        check(engine.text(for: first) == "Yes, I think so.", "engine full")
        check(engine.learnerFinished("Yes, I think so.") == .verbatim, "engine credit")
        check(engine.hintsUsed == 1 && engine.events.first?.tierReached == .full, "event logged")
        check(!engine.isOpen, "panel closes after the turn")
        // She was cut off: the hints are about only what the learner heard (not while the panel is open).
        engine.prepare(lastTutorLine: "Do you like cricket? I watched a great match in Mumbai yesterday.", recentTurns: [], level: .b1)
        engine.herLineCut(to: "Do you like cricket? I watched a…")
        check(engine.hints?.herLine == "Do you like cricket? I watched a…" && engine.hints?.generated == false, "cut: heard line only")
        engine.open()
        engine.herLineCut(to: "Do you…")
        check(engine.hints?.herLine == "Do you like cricket? I watched a…", "cut: panel open keeps the hints")
        engine.close()

        // A lesson bank's question (lessons.json schema 2): its authored hints, then the ask-back, and nothing is
        // generated for it (a model backend stays idle); without a bank the model is asked as before.
        let bankQ = Lesson.BankQuestion(question: "What would you like to drink today?", simpler: "What drink do you want?",
                                        hints: ["I'd like a small latte, please.", "Can I have a cold coffee?"], goal: "order",
                                        keywords: [["latte"]])
        let mine = Hints.authored(bankQ, herLine: "Hi! What would you like to drink today?")
        check(mine.map(\.full) == ["I'd like a small latte, please.", "Can I have a cold coffee?", "What about you?"]
              && mine.map(\.intent) == [.answer, .detail, .ask], "authored hints, then the ask-back: \(mine.map(\.full))")
        let model = HintEngine(backend: .text { _, _ in "Yes, a latte. | Yes, a ___." })
        model.prepare(lastTutorLine: "What would you like to drink today?", recentTurns: [], level: .b1, authored: mine)
        check(model.hints?.options.map(\.full) == mine.map(\.full) && !model.isGenerating, "authored: shown at once, no model call")
        model.prepare(lastTutorLine: "What would you like to drink today?", recentTurns: [], level: .b1)
        check(model.isGenerating, "no bank: the model writes hints as before")
        model.cancel()

        // A check that ran fewer cases than it has (an emptied list, a skipped block) fails.
        print("\(checks) checks")
        if checks < minChecks { print("FAIL: only \(checks) checks ran, expected at least \(minChecks)"); exit(1) }
        print(failures == 0 ? "hints_check: all passed" : "hints_check: \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
