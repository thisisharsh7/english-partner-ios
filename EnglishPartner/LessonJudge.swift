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
    /// finds nothing worth fixing. `lesson` gives the scene; `confidence` the call's turn confidences (Transcriber).
    /// `known`: the recap cache's verdicts for some of the lines (line -> nil when clean, or the whole-line fix shown
    /// before; RecapCacheStore). Those lines skip the model, and a known fix still goes through sift with the rest.
    /// `checked`: the new verdicts worth keeping: lines the model answered with no failure, no fix and no doubt
    /// (clean), and fixes sift kept (shown). `hits`: lines answered from `known`.
    /// `early`, `doubted`: what the batches during the call found (RecapAhead): each checked line with the line
    /// review gave back for it (nil: none), and the ones left out as not sure. Those lines aren't asked again and
    /// count as if asked now, so the recap is the one hang-up alone would have made.
    static func sayItBetter(_ said: [String], lesson: Lesson? = nil, llama: LlamaBrain?, confidence: [Double] = [],
                            known: [String: String?] = [:], early: [String: String?] = [:], doubted: Set<String> = []) async
        -> (pairs: [SayBetter], skipped: Int, unsure: Int, checked: [String: String?], hits: Int) {
        // Skip 1-2 word turns, drop repeats, keep the last 12; misheard lines (fragments) never go to the model.
        let (all, lines) = SayBetter.recapLines(said)
        guard !lines.isEmpty else { return ([], all.count, 0, [:], 0) }
        let started = Date()  // speed budget (speed_budget.md)
        // A poorly heard call (a third of its lines misheard, or the recogniser unsure of a third of its turns):
        // stricter garble filter, one pair at most.
        let byText = SayBetter.poorlyHeard(Array(all), isWord: isWord)
        let byConfidence = SayBetter.poorlyHeard(confidence: confidence)
        let strict = byText || byConfidence
        // Lines the cache knows skip the model, and so do lines checked during the call; a recap where every
        // line is one or the other asks nothing.
        let ahead = lines.filter { known[$0] == nil && early[$0] != nil }
        let ask = lines.filter { known[$0] == nil && early[$0] == nil }
        let global = lesson.map { Lesson.globalCalls.contains($0.id) } ?? false
        let remembered = lines.compactMap { line -> SayBetter? in
            guard let fix = (known[line] ?? early[line]) ?? nil else { return nil }
            return SayBetter(said: line, better: fix, global: global && SayBetter.ruleFix(line) == nil && SayBetter.ruleFix(line, global: true) == fix)
        }
        let failures = modelFailures + parseFailures
        let reviewed = ask.isEmpty ? (pairs: [], unsure: 0, unsureLines: [])
            : await review(Array(ask), lesson: lesson, llama: llama, verify: await verifier())
        let failed = modelFailures + parseFailures != failures
        let order = Dictionary(lines.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let merged = (reviewed.pairs + remembered).sorted { (order[$0.said] ?? 0) < (order[$1.said] ?? 0) }
        let result = SayBetter.sift(merged, isWord: isWord, strict: strict)
        let skipped = result.skipped + all.count - lines.count
        let unsure = reviewed.unsure + ahead.filter(doubted.contains).count
        var checked: [String: String?] = [:]
        let shown = Set(result.pairs.map(\.line))
        // The answers now and the ones from the call, as (line, the line review gave back).
        let answers = reviewed.pairs.map { (said: $0.said, better: $0.better) }
            + ahead.compactMap { line in (early[line] ?? nil).map { (said: line, better: $0) } }
        for pair in answers where shown.contains(pair.said) { checked[pair.said] = .some(pair.better) }
        if !failed {  // a failed or unreadable answer looks clean, so nothing from this recap is kept as clean
            // review hands back copies too (said == better): only a real fix makes a line not clean.
            let fixed = Set(answers.filter { SayBetter.isFix(said: $0.said, better: $0.better) }.map(\.said))
            let unsureLines = Set(reviewed.unsureLines).union(doubted)
            for line in ask + ahead where !fixed.contains(line) && !unsureLines.contains(line) { checked[line] = .some(nil) }
        }
        let hits = lines.count - ask.count - ahead.count
        print(String(format: "timing: recap ready %.1f s for %d lines (%d pairs, %d unclear, %d not sure, %d already checked, %d checked in the call)",
                     Date().timeIntervalSince(started), lines.count, result.pairs.count, skipped, unsure, hits, ahead.count))
        if strict {
            print("recap: poorly heard call (\(byText ? "text" : "")\(byText && byConfidence ? ", " : "")\(byConfidence ? "recogniser confidence" : "")), strict garble filter and one pair at most")
        }
        return (result.pairs, skipped, unsure, checked, hits)
    }

    /// One batch of the recap during the call (RecapAhead): `review` over its lines, as the recap at hang-up
    /// asks them, with the same second check. `fixes`: line -> the line review gave back for it (a copy
    /// included); `doubted`: fixes left out as not sure; `failed`: the model gave nothing or the answer didn't parse.
    static func reviewAhead(_ lines: [String], lesson: Lesson?, llama: LlamaBrain?) async
        -> (fixes: [String: String], doubted: [String], failed: Bool) {
        let failures = modelFailures + parseFailures
        let reviewed = await review(lines, lesson: lesson, llama: llama, verify: await verifier())
        let fixes = Dictionary(reviewed.pairs.map { ($0.said, $0.better) }, uniquingKeysWith: { first, _ in first })
        return (fixes, reviewed.unsureLines, modelFailures + parseFailures != failures)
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
        if let replay { return replay(answer)?.first }
        let apple = llama == nil ? await MainActor.run(body: { CallEngine.appleBrainAvailable }) : false
        var text: String?
        if apple {
            do {
                let session = LanguageModelSession(instructions: upgradeInstructions)
                text = try await session.respond(to: answer, options: GenerationOptions(temperature: 0)).content
            } catch {
                print("recap: upgrade failed: \(error)")
            }
        } else {
            text = await llama?.answer(system: upgradeInstructions, user: answer, maxTokens: 120)
        }
        if let text { heard?(answer, [text]) }
        return text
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

    /// Answers that came back but didn't give a line for every line asked (a number missing from Qwen's text,
    /// a wrong count or unreadable list from Apple): those lines lose their check silently otherwise. Numbers
    /// only; tests/corrections prints it next to model failures (small_model_code_does_the_work.md 2.1).
    nonisolated(unsafe) static var parseFailures = 0

    /// Off by default: a Qwen brain's recap answer constrained by `recapGrammar` (SAYBOL_RECAP_GRAMMAR=1 for the
    /// harnesses, the -saybolRecapGrammar launch argument on the phone), compared on `parseFailures` before it's
    /// switched on (small_model_code_does_the_work.md 2.2). Apple's model has guided generation instead.
    nonisolated(unsafe) static var useGrammar = ProcessInfo.processInfo.environment["SAYBOL_RECAP_GRAMMAR"] == "1"
        || CommandLine.arguments.contains("-saybolRecapGrammar")

    /// GBNF (llama.cpp's grammar format) for a Qwen answer to `count` numbered lines: exactly "1. " to "count. ",
    /// in order, each OK or one line of text starting with a non-space, at most 200 characters, and nothing else
    /// (no thinking, bullets, notes or a missing number). Repetition as {0,199}, never optional chains, which
    /// llama.cpp's docs call very slow. `fitsRecapGrammar` is the same language in code, for the checks.
    static func recapGrammar(_ count: Int) -> String {
        let n = max(count, 1)
        var g = "root ::= " + (1...n).map { "line\($0)" }.joined(separator: " ") + "\n"
        for k in 1...n { g += "line\(k) ::= \"\(k). \" body \"\\n\"\n" }
        g += "body ::= \"OK\" | [^\\n ] [^\\n]{0,199}\n"
        return g
    }

    /// An answer `recapGrammar(count)` allows: every number in order, each line's text non-empty, starting with a
    /// non-space and at most 200 characters, ending in a newline.
    static func fitsRecapGrammar(_ answer: String, count: Int) -> Bool {
        guard count >= 1, answer.hasSuffix("\n") else { return false }
        let rows = answer.dropLast().split(separator: "\n", omittingEmptySubsequences: false)
        return rows.count == count && rows.enumerated().allSatisfy { i, row in
            let head = "\(i + 1). "
            guard row.hasPrefix(head) else { return false }
            let body = row.dropFirst(head.count)
            return (1...200).contains(body.count) && body.first != " "
        }
    }

    /// The model's fixes, one per line it found a mistake in, before the code filters
    /// (tests/corrections scores this). `said` is always the learner's own line.
    /// Both brains get the same numbered list and one worked example. Apple writes every line back, fixed or
    /// copied, as a fixed-count list (guided generation); Qwen answers each number with OK or the fixed line as
    /// text (`numbered`). Code then keeps real changes only.
    /// `verify` (`verifier()`) is the second check a model-only fix needs; nil keeps them all. `unsure` counts
    /// the fixes left out because the checks disagreed.
    static func review(_ lines: [String], lesson: Lesson?, llama: LlamaBrain?, verify: Verify? = nil) async
        -> (pairs: [SayBetter], unsure: Int, unsureLines: [String]) {
        // The call's Qwen brain when there is one: Smarter (Qwen3-4B) corrects better than Apple's model
        // (correction_quality.md), and Basic only runs where Apple's model can't.
        let apple = llama == nil ? await MainActor.run(body: { CallEngine.appleBrainAvailable }) : false
        let rules = instructions(lesson, apple: apple)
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
            if apple {  // guided generation: one line back per line, copied or fixed (no text to parse)
                pairs += await askApple(part, rules: rules) ?? []
                continue
            }
            let answer = await ask(part, rules: rules, llama: llama) ?? ""
            pairs += SayBetter.numbered(answer, part)
            let got = SayBetter.answered(answer, part.count)
            for n in got { model[start + n - 1] = part[n - 1] }  // OK or a copy
            if !answer.isEmpty && got.count < part.count {
                parseFailures += 1
                print("recap: an answer didn't parse (\(got.count) of \(part.count) lines)")
            }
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
        var unsureLines: [String] = []
        for i in lines.indices {
            guard let better = fixed[i] else { continue }
            if sources[i] == .conflict { fixed[i] = nil; unsure += 1; unsureLines.append(lines[i]) }
            if sources[i] == .model, let verify, await !verify(lines[i], better) { fixed[i] = nil; unsure += 1; unsureLines.append(lines[i]) }
        }
        print("recap: sources " + SayBetter.Source.allCases.map { s in "\(s.rawValue) \(sources.filter { $0 == s }.count)" }
            .joined(separator: ", ") + ", not sure \(unsure)\(verify == nil ? " (no second check)" : "")")
        return (lines.indices.compactMap { i in
            fixed[i].map { SayBetter(said: lines[i], better: $0, global: globalOnly[i] && $0 == ruled[i]) }
        }, unsure, unsureLines)
    }

    /// The recap check's instructions for a call in `lesson` (nil: free talk), for Apple's model or a Qwen brain.
    static func instructions(_ lesson: Lesson?, apple: Bool) -> String {
        let scene = lesson.map { " Scene: \($0.role.scene) The learner is \($0.role.learner)." } ?? ""
        return """
            You check lines a learner said out loud in an English speaking practice call.\(scene) \
            The lines come from speech recognition, so punctuation, capital letters and filler words \
            like um or uh don't matter, and casual spoken English is fine. \(apple ? copyTask : okTask)
            """
    }

    /// tests/corrections only, nil in the app (known_good_references_for_agents.md R4): `replay` answers a recap
    /// question in place of the model from a recording (nil: not in it), `heard` sees each raw answer for one.
    /// The question is the numbered list (or the answer to rewrite); the answer is Qwen's text as one element,
    /// or Apple's lines.
    nonisolated(unsafe) static var replay: ((_ question: String) -> [String]?)?
    nonisolated(unsafe) static var heard: ((_ question: String, _ answer: [String]) -> Void)?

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

    /// Apple's answer by guided generation (small_model_code_does_the_work.md 2.1): the schema asks for exactly
    /// as many lines as were sent, each copied or fixed, so no "OK", markdown or missing number gets through.
    /// The worked example is seeded as a structured answer. Nil when the call fails (modelFailures) or the list
    /// can't be read or has the wrong count (parseFailures).
    private static func askApple(_ lines: [String], rules: String) async -> [SayBetter]? {
        let exampleLines = GeneratedContent(properties: ["lines": example.map { $0.1 ?? $0.0 }])
        let session = LanguageModelSession(transcript: Transcript(entries: [
            .instructions(Transcript.Instructions(segments: [.text(.init(content: rules))], toolDefinitions: [])),
            .prompt(Transcript.Prompt(segments: [.text(.init(content: numberedList(example.map(\.0))))])),
            .response(Transcript.Response(assetIDs: [], segments: [.structure(.init(source: "RecapLines", content: exampleLines))])),
        ]))
        let answer: [String]
        if let replay {
            guard let recorded = replay(numberedList(lines)) else { modelFailures += 1; return nil }
            answer = recorded
        } else {
            do {
                let response = try await session.respond(to: numberedList(lines), schema: try lineSchema(lines.count),
                                                          options: GenerationOptions(temperature: 0))
                answer = (try? response.content.value([String].self, forProperty: "lines")) ?? []
            } catch {
                print("recap failed: \(error)")
                modelFailures += 1
                return nil
            }
        }
        heard?(numberedList(lines), answer)
        guard let pairs = SayBetter.listed(answer, lines) else {
            parseFailures += 1
            print("recap: an answer didn't parse (\(answer.count) of \(lines.count) lines)")
            return nil
        }
        return pairs
    }

    /// The recap's answer shape for Apple: `lines`, a list of exactly `count` strings.
    static func lineSchema(_ count: Int) throws -> GenerationSchema {
        let lines = DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(type: String.self), minimumElements: count, maximumElements: count)
        return try GenerationSchema(root: DynamicGenerationSchema(name: "RecapLines", properties: [
            .init(name: "lines", description: "Every line in order, copied exactly or with its mistake fixed.", schema: lines)]),
                                    dependencies: [])
    }

    private static func ask(_ lines: [String], rules: String, llama: LlamaBrain?) async -> String? {
        let answer = if let replay { replay(numberedList(lines))?.first } else {
            await llama?.answer(system: system(rules), user: numberedList(lines), maxTokens: 30 * lines.count + 20,
                                grammar: useGrammar ? recapGrammar(lines.count) : nil)
        }
        if answer == nil { modelFailures += 1 }
        if let answer { heard?(numberedList(lines), [answer]) }
        return answer
    }

    /// A Qwen brain's system prompt for the recap check: the instructions and the worked example.
    static func system(_ rules: String) -> String {
        rules + "\n\nExample lines:\n\(numberedList(example.map(\.0)))\n\nExample answer:\n\(exampleAnswer())"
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
        Write every line back in order, without its number. If it has a grammar or word mistake, fix it and \
        change as few words as you can; otherwise copy it exactly.
        """
    static let okTask = """
        Answer every line with its number and OK if it is correct English, or its number and the line \
        with the mistake fixed, changing as few words as you can.
        """
    static func exampleAnswer() -> String {
        example.enumerated().map { "\($0.offset + 1). \($0.element.1 ?? "OK")" }.joined(separator: "\n")
    }
    static func numberedList(_ lines: [String]) -> String {
        lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    }
}
