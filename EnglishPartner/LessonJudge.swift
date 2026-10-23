import Foundation
import FoundationModels
import NaturalLanguage

@Generable
struct GoalCheck {
    @Generable
    struct Done {
        // Written before the id, so the model quotes the line first; code checks the quote (Lesson.verified).
        @Guide(description: "The learner's exact words that do the task, copied from their line.")
        var words: String
        @Guide(description: "The id of the task those words do.")
        var id: String
    }
    @Guide(description: "Each task the learner's line clearly does, with their exact words. Empty if none.")
    var done: [Done]
}

/// The recap's second check on a fix only the model made (LessonJudge.verifier).
@Generable
struct FixVerdict {
    @Generable
    enum Verdict { case wrong, fine, unsure }
    @Guide(description: "wrong if the learner's line has a real mistake the suggestion fixes, fine if it was already correct, unsure if you can't tell.")
    var verdict: Verdict
}

/// Model checks that run in their own short sessions, so they never use the call's context:
/// a goal check for goals the keywords missed, and the recap's "say it better" lines.
enum LessonJudge {
    static func check(_ goals: [Lesson.Goal], name: String, herLine: String, learnerLine: String) async -> Set<String> {
        let session = LanguageModelSession(instructions: """
            You check a speaking practice call. For each task that the learner's line clearly does, copy \
            the learner's exact words that do it, then give the task's id. If it doesn't clearly do a task, \
            leave it out.
            """)
        let tasks = goals.map { "\($0.id): \(Lesson.named($0.text, name))" }.joined(separator: "\n")
        let prompt = "Tasks:\n\(tasks)\n\nThe other person said: \(herLine)\nThe learner said: \(learnerLine)"
        do {
            let answer = try await session.respond(to: prompt, generating: GoalCheck.self,
                                                   options: GenerationOptions(temperature: 0))
            let claims = answer.content.done.map { (id: $0.id, evidence: $0.words) }
            let done = Lesson.verifiedGoals(claims, open: Set(goals.map(\.id)), line: learnerLine)
            let unproven = Set(claims.map(\.id)).intersection(goals.map(\.id)).subtracting(done)
            if !unproven.isEmpty { print("goal check: not ticked, words not in the line: \(unproven.sorted().joined(separator: ", "))") }
            return done
        } catch {
            print("goal check failed: \(error)")
            return []
        }
    }

    /// Up to 3 "said -> better" pairs over the learner's lines (the call's Qwen brain when it has one,
    /// else Apple's model; 1 in a poorly heard call), and how many lines were left out as misheard. No pairs when it fails or
    /// finds nothing worth fixing. `lesson` gives the scene.
    static func sayItBetter(_ said: [String], lesson: Lesson? = nil, llama: LlamaBrain?) async -> (pairs: [SayBetter], skipped: Int, unsure: Int) {
        // Skip 1-2 word turns, drop repeats, keep the last 12; misheard lines (fragments) never go to the model.
        var seen = Set<String>()
        let all = said.filter { $0.split(separator: " ").count >= 3 && seen.insert($0.lowercased()).inserted }.suffix(12)
        let lines = all.filter { !SayBetter.fragmented($0) }
        guard !lines.isEmpty else { return ([], all.count, 0) }
        let started = Date()  // speed budget (speed_budget.md)
        // A poorly heard call (a third of its lines misheard): stricter garble filter, one pair at most.
        let strict = SayBetter.poorlyHeard(Array(all), isWord: isWord)
        let reviewed = await review(Array(lines), lesson: lesson, llama: llama, verify: await verifier())
        let result = SayBetter.sift(reviewed.pairs, isWord: isWord, strict: strict)
        let skipped = result.skipped + all.count - lines.count
        print(String(format: "timing: recap ready %.1f s for %d lines (%d pairs, %d unclear, %d not sure)", Date().timeIntervalSince(started),
                     lines.count, result.pairs.count, skipped, reviewed.unsure))
        if strict { print("recap: poorly heard call, strict garble filter and one pair at most") }
        return (result.pairs, skipped, reviewed.unsure)
    }

    /// "Try saying it like this" (recap_feedback_quality.md P6): the learner's longest interview answer
    /// (30+ words) as three short spoken sentences, now / before / next, in their own words. Kept only
    /// with no invented facts (`keepsFacts` against all their lesson lines) and 30-60 words; else nil.
    static func upgrade(_ answer: String, facts lines: [String], llama: LlamaBrain?) async -> String? {
        guard answer.split(separator: " ").count >= 30, let raw = await rewrite(answer, llama: llama) else { return nil }
        let text = Brain.spokenOnly(raw).trimmingCharacters(in: CharacterSet(charactersIn: " \n\"“”"))
        let n = text.split(separator: " ").count
        let kept = (30...60).contains(n) && keepsFacts(text, from: lines)
        print("recap: upgrade \(kept ? "kept" : "dropped") (\(n) words\(keepsFacts(text, from: lines) ? "" : ", new facts"))")
        return kept ? text : nil
    }

    static let upgradeInstructions = """
        Rewrite the learner's interview answer as three short spoken sentences: what they do now, what they \
        did before, what they want next. Use only facts from their answer. Keep their words where you can. \
        No new facts, numbers or names.
        """

    /// The model's rewrite before the filters (tests/corrections scores this with upgrade.json).
    static func rewrite(_ answer: String, llama: LlamaBrain?) async -> String? {
        let apple = llama == nil ? await MainActor.run(body: { CallEngine.appleBrainAvailable }) : false
        if apple {
            do {
                let session = LanguageModelSession(instructions: upgradeInstructions)
                return try await session.respond(to: answer, options: GenerationOptions(temperature: 0)).content
            } catch {
                print("recap: upgrade failed: \(error)")
                return nil
            }
        }
        return await llama?.answer(system: upgradeInstructions, user: answer, maxTokens: 120)
    }

    static func keepsFacts(_ rewrite: String, from lines: [String]) -> Bool { SayBetter.keepsFacts(rewrite, from: lines) }

    /// English words, from the on-device word embedding (NaturalLanguage, ~57k words); without it,
    /// every word counts as English (nothing is dropped as misheard), so the checks assert `hasWordList`.
    nonisolated(unsafe) private static let embedding = NLEmbedding.wordEmbedding(for: .english)
    static func isWord(_ word: String) -> Bool { embedding?.contains(word) ?? true }
    static var hasWordList: Bool { embedding != nil }

    /// Calls to the model that gave nothing back ("recap failed", nil from llama): a dead brain otherwise
    /// scores like one that found nothing to fix (tests/corrections counts these).
    nonisolated(unsafe) static var modelFailures = 0

    /// The model's fixes, one per line it found a mistake in, before the code filters
    /// (tests/corrections scores this). `said` is always the learner's own line.
    /// Both brains get the same numbered list and one worked example and write every line back,
    /// fixed or copied, so a line that is fine is copied on purpose; code then keeps real changes only.
    /// `verify` (`verifier()`) is the second check a model-only fix needs; nil keeps them all. `unsure` counts
    /// the fixes left out because the checks disagreed.
    static func review(_ lines: [String], lesson: Lesson?, llama: LlamaBrain?, verify: Verify? = nil) async -> (pairs: [SayBetter], unsure: Int) {
        let scene = lesson.map { " Scene: \($0.role.scene) The learner is \($0.role.learner)." } ?? ""
        // The call's Qwen brain when there is one: Smarter (Qwen3-4B) corrects better than Apple's model
        // (correction_quality.md), and Basic only runs where Apple's model can't.
        let apple = llama == nil ? await MainActor.run(body: { CallEngine.appleBrainAvailable }) : false
        let rules = """
            You check lines a learner said out loud in an English speaking practice call.\(scene) \
            The lines come from speech recognition, so punctuation, capital letters and filler words \
            like um or uh don't matter, and casual spoken English is fine. \(apple ? copyTask : okTask)
            """
        // Code fixes the patterns it knows first; the model sees those lines already fixed and
        // looks for anything else. A pair always shows the learner's own line.
        // Indian English (prepone, revert back...) is valid: only the global-calls lesson flags it.
        let global = lesson.map { Lesson.globalCalls.contains($0.id) } ?? false
        let ruled = lines.map { SayBetter.ruleFix($0, global: global) ?? $0 }
        let globalOnly = lines.map { global && SayBetter.ruleFix($0) == nil && SayBetter.ruleFix($0, global: true) != nil }
        // Six lines at a time: in longer lists the models copy mistakes back unfixed.
        var pairs: [SayBetter] = []
        var model = [String?](repeating: nil, count: lines.count)  // the model's line for each, nil = none back
        for start in stride(from: 0, to: ruled.count, by: 6) {
            let part = Array(ruled[start..<min(start + 6, ruled.count)])
            let answer = await ask(part, rules: rules, apple: apple, llama: llama) ?? ""
            pairs += SayBetter.numbered(answer, part)
            for n in SayBetter.answered(answer, part.count) { model[start + n - 1] = part[n - 1] }  // OK or a copy
        }
        var fixed = [String?](repeating: nil, count: lines.count)
        for (i, line) in ruled.enumerated() where line != lines[i] { fixed[i] = line }
        for pair in pairs {
            if let i = ruled.firstIndex(of: pair.said), SayBetter.keepsMeaning(from: pair.said, to: pair.better) { fixed[i] = pair.better }
        }
        // Where each fix comes from (rules, both, model, conflict). Not sure means left out: a conflict, and a
        // model-only fix the second check doesn't confirm (small_model_code_does_the_work.md 3.1).
        for pair in pairs { if let i = ruled.firstIndex(of: pair.said) { model[i] = pair.better } }
        let sources = lines.indices.map { i in
            SayBetter.agreement(said: lines[i], ruled: ruled[i] == lines[i] ? nil : ruled[i], model: model[i])
        }
        var unsure = 0
        for i in lines.indices {
            guard let better = fixed[i] else { continue }
            if sources[i] == .conflict { fixed[i] = nil; unsure += 1 }
            if sources[i] == .model, let verify, await !verify(lines[i], better) { fixed[i] = nil; unsure += 1 }
        }
        print("recap: sources " + SayBetter.Source.allCases.map { s in "\(s.rawValue) \(sources.filter { $0 == s }.count)" }
            .joined(separator: ", ") + ", not sure \(unsure)\(verify == nil ? " (no second check)" : "")")
        return (lines.indices.compactMap { i in
            fixed[i].map { SayBetter(said: lines[i], better: $0, global: globalOnly[i] && $0 == ruled[i]) }
        }, unsure)
    }

    /// A second check on one model-only fix (the learner's line, the fix): true confirms it.
    typealias Verify = @Sendable (String, String) async -> Bool

    /// The second check where Apple's model runs (out of process, so no app memory; every Smarter phone has
    /// it): its own session at temperature 0 judges the learner's line wrong / fine / unsure, and only
    /// "wrong" confirms the fix; a failed call confirms nothing. Nil without Apple's model (Basic-only phones
    /// keep model-only fixes, as before, and log it).
    static func verifier() async -> Verify? {
        guard await MainActor.run(body: { CallEngine.appleBrainAvailable }) else { return nil }
        return { said, better in
            let session = LanguageModelSession(instructions: verifyInstructions)
            do {
                let answer = try await session.respond(to: "The learner said: \(said)\nSuggested: \(better)",
                                                       generating: FixVerdict.self, options: GenerationOptions(temperature: 0))
                return answer.content.verdict == .wrong
            } catch {
                print("recap: second check failed: \(error)")
                return false
            }
        }
    }

    static let verifyInstructions = """
        You check a suggestion for a line a learner said out loud in an English speaking practice call. The line \
        comes from speech recognition, so punctuation, capital letters and filler words don't matter, and casual \
        spoken English is fine. Say wrong only if the line has a real grammar or word mistake that the suggestion \
        fixes, fine if the line was already correct, and unsure if you can't tell.
        """

    private static func ask(_ lines: [String], rules: String, apple: Bool, llama: LlamaBrain?) async -> String? {
        if apple {
            let session = LanguageModelSession(transcript: Transcript(entries: [
                .instructions(Transcript.Instructions(segments: [.text(.init(content: rules))], toolDefinitions: [])),
                .prompt(Transcript.Prompt(segments: [.text(.init(content: numberedList(example.map(\.0))))])),
                .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: exampleAnswer(copy: true)))])),
            ]))
            do {
                return try await session.respond(to: numberedList(lines), options: GenerationOptions(temperature: 0)).content
            } catch {
                print("recap failed: \(error)")
                modelFailures += 1
                return nil
            }
        }
        let system = rules + "\n\nExample lines:\n\(numberedList(example.map(\.0)))\n\nExample answer:\n\(exampleAnswer(copy: false))"
        let answer = await llama?.answer(system: system, user: numberedList(lines), maxTokens: 30 * lines.count + 20)
        if answer == nil { modelFailures += 1 }
        return answer
    }

    /// The worked example: learner lines and their fix (nil = fine, copied back). Its mistakes are kept apart
    /// from tests/corrections/sentences.json so the test doesn't grade its own examples.
    static let example: [(String, String?)] = [
        ("umm can i get a large tea", nil),
        ("yeah we're gonna leave soon", nil),
        ("I am agree with you.", "I agree with you."),
        ("My friend live near the station.", "My friend lives near the station."),
        ("Just water, thanks.", nil),
        ("I've lived here since 2019.", nil),
        ("Please borrow me your pen.", "Please lend me your pen."),
        ("She is working in a bank.", nil),
        ("I am having two brothers.", "I have two brothers."),
        ("He is living in Delhi since 2015.", "He has been living in Delhi since 2015."),
        ("Nice to meet you, I'm from Chennai only.", nil),
    ]
    static let copyTask = """
        Write every line back with its number. If it has a grammar or word mistake, fix it and change as \
        few words as you can; otherwise copy it exactly.
        """
    static let okTask = """
        Answer every line with its number and OK if it is correct English, or its number and the line \
        with the mistake fixed, changing as few words as you can.
        """
    static func exampleAnswer(copy: Bool) -> String {
        example.enumerated().map { "\($0.offset + 1). \($0.element.1 ?? (copy ? $0.element.0 : "OK"))" }.joined(separator: "\n")
    }
    static func numberedList(_ lines: [String]) -> String {
        lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    }
}
