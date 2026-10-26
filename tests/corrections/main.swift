// Correction-quality check for the recap's "say it better" lines: runs the app's own LessonJudge
// code (same prompts, same filters) over tests/corrections/sentences.json and scores it.
// Run: scripts/check_corrections.sh (it compiles this with LessonJudge, Lesson, LlamaBrain, Persona, Brain).
//   main <sentences.json> apple            Apple's on-device model (FoundationModels)
//   main <sentences.json> <model.gguf>     a Qwen brain through llama.cpp (--thinking for Qwen3-1.7B)
//   main <sentences.json> stub:<mode>      a known-wrong brain (StubLlama.swift compiled instead of LlamaBrain.swift;
//                                          scripts/check_corrections_stub.sh), no model needed
//   main <sentences.json> replay:<file>    a brain's recorded answers fed back (Recording below), no model needed
//   --record <file>  save the brain's raw answers for this set into a recording (scripts/record_recap.sh)
//   --baseline   the recap code as it was before this check (kept below for before/after numbers)
//   --verbose    print every line the brain flagged
// A set labelled skip / fix / fine (spoken.json: run-on, misheard phone lines) is scored as the recap
// shows it, through SayBetter.sift with the app's word list: garbled pairs shown, pairs whose changed
// words are under 10% of the text, recall on fix lines and false corrections on fine lines.
// Exit: 0 PASS, 1 FAIL, 2 bad input (fewer lines than the set has), 3 STALE (a replay whose recording doesn't
// match today's prompts, rules or questions), 77 SKIP (no model, Apple's model not available). A model call
// that gives nothing back counts as a failure: a dead brain is not a clean one.
import CryptoKit
import Foundation
import FoundationModels

/// LessonJudge asks CallEngine which brain to use; the harness decides that itself.
enum CallEngine { @MainActor static var appleBrainAvailable = true }

struct Item: Decodable {
    let id: Int
    let context: String
    let text: String
    let label: String
    let type: String
    let fix: [String]?
    let bad: [String]?
    let accept: [String]?
    var hasError: Bool { label == "has_error" }
}
struct SentenceFile: Decodable { let items: [Item] }

// MARK: - Recorded answers (known_good_references_for_agents.md R4)

/// A brain's raw recap answers on labelled sets (tests/corrections/recorded/<brain>.json), saved with `--record`
/// and fed back with `replay:<file>` through LessonJudge.replay, so the code after the model (agreement, sift,
/// rank, keepsFacts) is checked against real answers in seconds. Per set: when and at which commit, and two
/// hashes of what the model was asked. A replay whose hashes differ from today's, or that asks a question the
/// recording lacks, prints STALE and exits 3, never PASS. No second check is recorded: a replay has none.
struct Recording: Codable {
    struct Answer: Codable { let ask: String; let answer: [String] }
    struct Part: Codable {
        var made: String, commit: String
        var promptHash: String  // the recap prompts for the set's scenes (promptHash below)
        var rulesHash: String   // the code rules' fix of every line, which is what the model is shown (rulesHash)
        var answers: [Answer]
        enum CodingKeys: String, CodingKey { case made, commit, promptHash = "prompt_hash", rulesHash = "rules_hash", answers }
    }
    var format = 1
    var brain: String
    var path: String  // "text": a Qwen brain's numbered answer (one element); "lines": Apple's guided list
    var note: String?
    var sets: [String: Part]
}

/// Recording and replay state shared with LessonJudge's hooks.
final class Tape: @unchecked Sendable {
    var heard: [Recording.Answer] = []
    var misses = 0
}

func sha(_ s: String) -> String { String(SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16)) }

/// Every prompt the recap sends for this set: the check's instructions per scene (and free talk, for the
/// canaries) for both brains, the worked example, and the upgrade rewrite's.
func promptHash(_ items: [Item], _ catalog: LessonCatalog) -> String {
    var contexts: [String] = []
    for i in items where !contexts.contains(i.context) { contexts.append(i.context) }
    let lessons: [Lesson?] = [nil] + contexts.map { catalog.lesson($0) }
    let parts = lessons.flatMap { [LessonJudge.system(LessonJudge.instructions($0, apple: false)), LessonJudge.instructions($0, apple: true)] }
    return sha((parts + [LessonJudge.upgradeInstructions]).joined(separator: "\n--\n"))
}

/// What the code rules make of every line (the canaries' too) before the model sees it.
func rulesHash(_ items: [Item]) -> String {
    let lines = canaryLines.map { SayBetter.ruleFix($0) ?? "-" }
        + items.map { SayBetter.ruleFix($0.text, global: Lesson.globalCalls.contains($0.context)) ?? "-" }
    return sha(lines.joined(separator: "\n"))
}

/// Lowercase, contractions expanded, punctuation gone, padded with spaces for whole-word matching.
func norm(_ s: String) -> String {
    var t = " " + s.lowercased().replacingOccurrences(of: "’", with: "'") + " "
    for (a, b) in [("can't", "can not"), ("won't", "will not"), ("n't", " not"), ("'m", " am"), ("'re", " are"),
                   ("'ve", " have"), ("'ll", " will"), ("'d", " would"), ("cannot", "can not"),
                   ("what's", "what is"), ("that's", "that is"), ("it's", "it is"), ("there's", "there is")] {
        t = t.replacingOccurrences(of: a, with: b)
    }
    t = String(t.map { $0.isLetter || $0.isNumber || $0 == "'" ? $0 : " " })
    return " " + t.split(separator: " ").joined(separator: " ") + " "
}
let fillers: Set<String> = ["um", "umm", "uh", "uhh", "er", "erm", "hmm", "ah", "so", "basically", "like", "well", "oh"]
let stop: Set<String> = ["a", "an", "the", "to", "of", "in", "on", "at", "for", "is", "am", "are", "was", "were", "be",
                         "been", "i", "you", "he", "she", "it", "we", "they", "my", "your", "me", "and", "do", "does",
                         "did", "have", "has", "had", "will", "would", "can", "could", "not", "please", "this", "that",
                         "with", "by", "some", "any", "one", "about", "very", "really", "just", "there", "all"]

struct Outcome {
    var raw: String?      // what the model proposed for this line (before the code filters)
    var final: String?    // what the recap would show
    var shownSaid: String?  // spoken sets: the trimmed clause the card shows under I heard
}

struct Score {
    var correct = 0, errors = 0
    var falseRaw = 0, falseFinal = 0
    var flaggedFinal = 0, valid = 0, invented = 0, fillerRaw = 0, fillerFinal = 0
    var brainErrors = 0, brainValid = 0  // error lines no code rule fixes: what the brain adds
    var failures: [String] = []
}

func words(_ s: String) -> [String] { norm(s).split(separator: " ").map(String.init) }

/// The correction only removes fillers or changes punctuation/case.
func onlyFillers(_ said: String, _ better: String) -> Bool {
    words(said).filter { !fillers.contains($0) } == words(better).filter { !fillers.contains($0) }
}

/// New content words the correction brings in that neither the line nor any accepted fix has.
func inventedWords(_ item: Item, _ better: String) -> [String] {
    var known = Set(words(item.text))
    for f in (item.fix ?? []) + (item.accept ?? []) { known.formUnion(words(f)) }
    return words(better).filter { !known.contains($0) && !stop.contains($0) && !fillers.contains($0) }
}

func isValid(_ item: Item, _ better: String) -> Bool {
    let b = norm(better)
    let fixed = (item.fix ?? []).contains { b.contains(" " + norm($0).trimmingCharacters(in: .whitespaces) + " ") || b.contains(norm($0)) }
    let clean = !(item.bad ?? []).contains { b.contains(norm($0)) }
    return fixed && clean && inventedWords(item, better).count < 3
}

// MARK: - The recap code before this check (verbatim), for the "before" numbers

@Generable
struct OldRecapLines {
    @Guide(description: "Up to three of the learner's lines that had a real mistake or sounded unnatural", .maximumCount(3))
    var lines: [OldBetterLine]
}
@Generable
struct OldBetterLine {
    @Guide(description: "The learner's line, exactly as it was said")
    var said: String
    @Guide(description: "The same meaning said naturally and correctly, short and simple")
    var better: String
}

enum Baseline {
    /// Parses the Qwen brains' plain format: "You said: ..." then "Better: ..." lines.
    static func parse(_ text: String) -> [SayBetter] {
        var pairs: [SayBetter] = []
        var said: String?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw).replacing(/^[\s\-*•\d.)]+/, with: "").trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            let value = { (prefix: String) in
                String(line.dropFirst(prefix.count)).trimmingCharacters(in: CharacterSet(charactersIn: " :*\"“”"))
            }
            if lower.hasPrefix("you said") {
                said = value("you said")
            } else if lower.hasPrefix("better"), let s = said {
                pairs.append(SayBetter(said: s, better: value("better")))
                said = nil
            }
        }
        return pairs
    }

    static func useful(_ pairs: [SayBetter]) -> [SayBetter] {
        var seen = Set<String>()
        var out: [SayBetter] = []
        for p in pairs {
            let said = p.said.trimmingCharacters(in: .whitespacesAndNewlines)
            let better = p.better.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !said.isEmpty, !better.isEmpty, SayBetter.distance(said, better) >= 2,
                  seen.insert(Lesson.normalized(said).joined(separator: " ")).inserted else { continue }
            out.append(SayBetter(said: said, better: better))
            if out.count == 3 { break }
        }
        return out
    }

    /// Raw pairs and filtered pairs for one recap over `lines`.
    static func sayItBetter(_ lines: [String], llama: LlamaBrain?) async -> ([SayBetter], [SayBetter]) {
        let list = lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let rules = """
            You are a kind English teacher. From the learner's lines in a speaking practice call, pick up \
            to three that have a real mistake or sound unnatural, and give a short, natural way to say \
            each. Indian English forms like only, itself or isn't it are fine. Skip lines that are fine.
            """
        if llama == nil {
            do {
                let session = LanguageModelSession(instructions: rules)
                let answer = try await session.respond(to: "The learner's lines:\n\(list)", generating: OldRecapLines.self)
                let raw = answer.content.lines.map { SayBetter(said: $0.said, better: $0.better) }
                return (raw, useful(raw))
            } catch {
                print("recap failed: \(error)")
                return ([], [])
            }
        }
        let text = await llama!.answer(system: rules + " Answer only with pairs of lines: You said: then Better:.",
                                       user: "The learner's lines:\n\(list)")
        let raw = parse(text ?? "")
        return (raw, useful(raw))
    }
}

/// Which input line a pair is about (the old format quotes the line back, sometimes loosely).
func match(_ said: String, _ lines: [Item]) -> Item? {
    let s = words(said).filter { !fillers.contains($0) }
    return lines.min { a, b in
        SayBetter.distance(s.joined(separator: " "), words(a.text).filter { !fillers.contains($0) }.joined(separator: " "))
            < SayBetter.distance(s.joined(separator: " "), words(b.text).filter { !fillers.contains($0) }.joined(separator: " "))
    }.flatMap { best in
        SayBetter.distance(said, best.text) <= max(2, words(best.text).count / 2) ? best : nil
    }
}

/// Known-wrong lines checked first on every run (checks_can_fail.md 5.6), printed as "canary ok" lines: a miss
/// fails the run whatever the averages say. The brain must fix a mistake no code rule catches and leave valid
/// Indian English alone; the garble filter must skip the misheard weekend line.
let canaryLines = ["Yesterday my sister tell me a funny story.", "My native place is Pune."]
func canaries(llama: LlamaBrain?) async -> Bool {
    var ok = true
    func report(_ pass: Bool, _ what: String) { print(pass ? "canary ok: \(what)" : "CANARY MISS: \(what)"); ok = ok && pass }
    let brainLine = canaryLines[0], indian = canaryLines[1]
    let pairs = await LessonJudge.review([brainLine, indian], lesson: nil, llama: llama).pairs
        .filter { SayBetter.isFix(said: $0.said, better: $0.better) }
    report(SayBetter.ruleFix(brainLine) == nil && pairs.contains { $0.said == brainLine && $0.better.lowercased().contains("told") },
           "the brain fixes \"\(brainLine)\"")
    report(!pairs.contains { $0.said == indian }, "Indian English is left alone: \"\(indian)\"")
    let weekend = "Yeah, generate, I already tell you, genres are like, to the rhyme. FaceTime, I will, capital."
    report(SayBetter.sift([SayBetter(said: weekend, better: weekend.replacingOccurrences(of: "tell", with: "told"))],
                          isWord: LessonJudge.isWord).pairs.isEmpty, "the misheard weekend line is skipped")
    return ok
}

/// The upgrade card's canary: a rewrite naming a company the learner never said is dropped.
func upgradeCanary() -> Bool {
    let ok = !LessonJudge.keepsFacts("I build apps at Google in London.", from: ["I build apps for small shops."])
    print(ok ? "canary ok: a rewrite with a new company is dropped" : "CANARY MISS: a rewrite with a new company was kept")
    return ok
}

@main
struct CheckCorrections {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count >= 3 else { print("usage: main <sentences.json> apple|<model.gguf> [--baseline] [--thinking]"); exit(2) }
        let items = try! JSONDecoder().decode(SentenceFile.self, from: Data(contentsOf: URL(fileURLWithPath: args[1]))).items
        // Each set has at least the lines it has today, per label: an empty or mislabelled file is bad
        // input (exit 2), never a pass (`allSatisfy` on nothing is true; 85% of 0 errors is 0).
        let floors: [String: [String: Int]] = [
            "sentences.json": ["has_error": 45, "correct": 45], "heldout.json": ["has_error": 17, "correct": 19],
            "fresh.json": ["has_error": 23, "correct": 24], "spoken.json": ["skip": 14, "fix": 16, "fine": 18],
            "upgrade.json": ["upgrade": 10]]
        for (label, floor) in floors[URL(fileURLWithPath: args[1]).lastPathComponent] ?? ["": 1] {
            let n = label.isEmpty ? items.count : items.filter { $0.label == label }.count
            guard n >= floor else { print("BAD INPUT: \(n) '\(label)' items in \(args[1]), expected at least \(floor)"); exit(2) }
        }
        let baseline = args.contains("--baseline"), verbose = args.contains("--verbose")
        let setName = URL(fileURLWithPath: args[1]).lastPathComponent
        let recordTo = args.firstIndex(of: "--record").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        let tape = Tape()
        let spoken = items.contains { ["skip", "fix", "fine"].contains($0.label) }
        let catalog = LessonCatalog.load(try! Data(contentsOf: URL(fileURLWithPath: "EnglishPartner/Lessons/lessons.json")))!

        var llama: LlamaBrain?
        let brainName: String
        var replayApple: Bool?  // a replay: whether the recording is Apple's (guided lines) or a Qwen brain's
        if args[2].hasPrefix("replay:") {
            let file = String(args[2].dropFirst(7))
            guard !baseline, recordTo == nil, let data = FileManager.default.contents(atPath: file),
                  let rec = try? JSONDecoder().decode(Recording.self, from: data) else {
                print("BAD INPUT: no recording at \(file) (or --baseline / --record with a replay)"); exit(2)
            }
            guard let part = rec.sets[setName] else { print("STALE: \(file) has no answers for \(setName); record them"); exit(3) }
            let (prompts, rules) = (promptHash(items, catalog), rulesHash(items))
            if part.promptHash != prompts || part.rulesHash != rules {
                let what = [part.promptHash != prompts ? "the recap prompts" : nil, part.rulesHash != rules ? "the code rules" : nil]
                print("STALE: \(what.compactMap { $0 }.joined(separator: " and ")) changed since \(file) was recorded for \(setName) "
                      + "(\(part.made), \(part.commit)); re-record with scripts/record_recap.sh \(rec.brain)")
                exit(3)
            }
            var answers: [String: [String]] = [:]
            for a in part.answers where answers[a.ask] == nil { answers[a.ask] = a.answer }
            LessonJudge.replay = { question in
                if let a = answers[question] { return a }
                tape.misses += 1
                return nil
            }
            replayApple = rec.path == "lines"
            brainName = "replay of \(rec.brain) (\(part.made), \(part.commit))"
        } else if args[2] == "apple" {
            guard case .available = SystemLanguageModel.default.availability else {
                print("SKIP apple: \(SystemLanguageModel.default.availability)"); exit(77)
            }
            brainName = "Apple FM"
        } else if args[2].hasPrefix("stub:") {
            llama = try! LlamaBrain(modelPath: args[2], name: "Maya", greeting: "Hi!")
            brainName = args[2]
        } else {
            guard FileManager.default.fileExists(atPath: args[2]) else { print("SKIP: no model at \(args[2])"); exit(77) }
            let thinking = args.contains("--thinking")
            llama = try! LlamaBrain(modelPath: args[2], name: "Maya", greeting: "Hi!", contextSize: thinking ? 2048 : 4096,
                                    thinkingModel: thinking)
            brainName = URL(fileURLWithPath: args[2]).lastPathComponent
        }
        let useApple = llama == nil && replayApple != false
        await MainActor.run { CallEngine.appleBrainAvailable = useApple }
        if recordTo != nil { LessonJudge.heard = { tape.heard.append(.init(ask: $0, answer: $1)) } }

        /// Saves the recording (with --record), then the verdict: STALE when a replay asked anything its
        /// recording lacks, else PASS / FAIL.
        func finish(_ pass: Bool) -> Never {
            if let file = recordTo {
                var rec = FileManager.default.contents(atPath: file).flatMap { try? JSONDecoder().decode(Recording.self, from: $0) }
                    ?? Recording(brain: URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent, path: "", sets: [:])
                rec.path = args[2] == "apple" ? "lines" : "text"
                let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
                rec.sets[setName] = .init(made: day, commit: ProcessInfo.processInfo.environment["SAYBOL_COMMIT"] ?? "unknown",
                                          promptHash: promptHash(items, catalog), rulesHash: rulesHash(items), answers: tape.heard)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                try! encoder.encode(rec).write(to: URL(fileURLWithPath: file))
                print("\nrecorded \(tape.heard.count) answers for \(setName) in \(file)")
            }
            if tape.misses > 0 {
                print("\nSTALE: \(tape.misses) question(s) not in the recording (the harness or the recap asks differently now); re-record")
                exit(3)
            }
            print(pass ? "\nPASS" : "\nFAIL")
            exit(pass ? 0 : 1)
        }

        // upgrade.json: the "Try saying it like this" rewrites, before and after the code filters.
        if items.allSatisfy({ $0.label == "upgrade" }) {
            let canaryOK = upgradeCanary()
            var kept = 0, invented = 0, length = 0, failed = 0, copied = 0
            var sizes: [Int] = []
            let start = Date()
            for it in items {
                guard let raw = await LessonJudge.rewrite(it.text, llama: llama) else { failed += 1; continue }
                let text = Brain.spokenOnly(raw).trimmingCharacters(in: CharacterSet(charactersIn: " \n\"“”"))
                let n = text.split(separator: " ").count
                sizes.append(n)
                // The answer handed back is not a rewrite (it would always keep its facts).
                if Lesson.normalized(text) == Lesson.normalized(it.text) { copied += 1; continue }
                let facts = LessonJudge.keepsFacts(text, from: [it.text])
                if !facts { invented += 1 }
                if !(30...60).contains(n) { length += 1 }
                if facts && (30...60).contains(n) { kept += 1 }
                if verbose { print("#\(it.id) \(n) words\(facts ? "" : ", NEW FACTS")\n    \(text)") }
            }
            sizes.sort()
            print("\n== \(brainName) (upgrade) — \(items.count) answers, \(String(format: "%.0f", Date().timeIntervalSince(start))) s")
            print("| metric | result | target |")
            print("|---|---|---|")
            print("| rewrites shown (facts kept, 30-60 words) | \(kept)/\(items.count) | - |")
            print("| dropped for new facts | \(invented) | - |")
            print("| dropped for length | \(length) | - |")
            print("| median length (words) | \(sizes.isEmpty ? 0 : sizes[sizes.count / 2]) | 30-60 |")
            print("| answers copied back (not a rewrite) | \(copied) | 0 |")
            print("| model failures | \(failed) | 0 |")
            // Kept at least half: provisional until a model run sets it (none measured on 9 Oct).
            let pass = failed == 0 && copied == 0 && kept * 2 >= items.count && canaryOK
            llama = nil
            finish(pass)
        }

        let canaryOK = await canaries(llama: llama)

        // One "call" per lesson context, its lines mixed (errors and correct ones interleaved).
        var outcomes: [Int: Outcome] = [:]
        let start = Date()
        var contexts: [String] = []
        var unsure = 0  // fixes review left out as not sure (a conflict, or a model fix the second check didn't confirm)
        let verify = replayApple == nil ? await LessonJudge.verifier() : nil  // a replay has no second check
        var calls = 0, poorCalls: [String] = []  // spoken: chunks judged poorly heard (strict recap, one pair)
        for i in items where !contexts.contains(i.context) { contexts.append(i.context) }
        for ctx in contexts {
            let group = items.filter { $0.context == ctx }
            let good = group.filter { !$0.hasError }, bad = group.filter(\.hasError)
            var mixed: [Item] = []
            for k in 0..<max(good.count, bad.count) {
                if k < bad.count { mixed.append(bad[k]) }
                if k < good.count { mixed.append(good[k]) }
            }
            let lesson = catalog.lesson(ctx)
            if baseline {
                // The old recap looked at a call's lines at once and kept at most 3: 4-line calls.
                for chunk in stride(from: 0, to: mixed.count, by: 4).map({ Array(mixed[$0..<min($0 + 4, mixed.count)]) }) {
                    let (raw, final) = await Baseline.sayItBetter(chunk.map(\.text), llama: llama)
                    for p in raw { if let it = match(p.said, chunk) { outcomes[it.id, default: Outcome()].raw = p.better } }
                    for p in final { if let it = match(p.said, chunk) { outcomes[it.id, default: Outcome()].final = p.better } }
                }
            } else {
                for chunk in stride(from: 0, to: mixed.count, by: 12).map({ Array(mixed[$0..<min($0 + 12, mixed.count)]) }) {
                    let t0 = Date()
                    let reviewed = await LessonJudge.review(chunk.map(\.text), lesson: lesson, llama: llama, verify: verify)
                    let raw = reviewed.pairs
                    unsure += reviewed.unsure
                    FileHandle.standardError.write("\(ctx): \(chunk.count) lines in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s\n".data(using: .utf8)!)
                    for p in raw {
                        guard let it = chunk.first(where: { $0.text == p.said }) else { continue }
                        outcomes[it.id, default: Outcome()].raw = p.better
                        if !spoken, SayBetter.isFix(said: p.said, better: p.better) { outcomes[it.id, default: Outcome()].final = p.better }
                    }
                    if spoken {
                        // As LessonJudge.sayItBetter: a poorly heard call gets the strict filter and one pair.
                        let strict = SayBetter.poorlyHeard(chunk.map(\.text), isWord: LessonJudge.isWord)
                        calls += 1
                        if strict { poorCalls.append(ctx) }
                        for p in SayBetter.sift(raw, isWord: LessonJudge.isWord, strict: strict).pairs {
                            guard let it = chunk.first(where: { $0.text == p.line }) else { continue }
                            outcomes[it.id, default: Outcome()].final = p.better
                            outcomes[it.id, default: Outcome()].shownSaid = p.said
                        }
                    }
                }
            }
        }
        let seconds = Date().timeIntervalSince(start)

        if spoken {
            var garbled = 0, skips = 0, tiny = 0, shown = 0, valid = 0, fixes = 0, falseFine = 0, fines = 0
            var failures: [String] = []
            for it in items {
                let o = outcomes[it.id] ?? Outcome()
                if verbose, let r = o.raw { print("#\(it.id) [\(it.label)] \(it.text)\n    -> \(r)\(o.final.map { "\n    shown: \(o.shownSaid ?? "") -> \($0)" } ?? "   (not shown)")") }
                if let b = o.final, let said = o.shownSaid {
                    shown += 1
                    let c = SayBetter.changes(said: said, better: b)
                    if Double(c.removed.count + c.added.count) < 0.1 * Double(max(1, SayBetter.tokens(b).count)) {
                        tiny += 1; failures.append("TINY #\(it.id) \(said) -> \(b)")
                    }
                }
                switch it.label {
                case "skip":
                    skips += 1
                    if let b = o.final { garbled += 1; failures.append("GARBLED #\(it.id) \(o.shownSaid ?? "") -> \(b)") }
                case "fix":
                    fixes += 1
                    if let b = o.final, isValid(it, b) { valid += 1 } else {
                        failures.append("\(o.final == nil ? "MISSED" : "MISFIX") #\(it.id) \(it.text.prefix(80))\(o.final.map { " -> \($0)" } ?? "")")
                    }
                default:
                    fines += 1
                    if let b = o.final { falseFine += 1; failures.append("FALSE #\(it.id) \(o.shownSaid ?? "") -> \(b)") }
                }
            }
            let pct = { (a: Int, b: Int) in b == 0 ? "-" : String(format: "%.0f%%", 100 * Double(a) / Double(b)) }
            print("\n== \(brainName) (spoken) — \(items.count) lines, \(String(format: "%.0f", seconds)) s")
            print("| metric | result | target |")
            print("|---|---|---|")
            print("| garbled pairs shown | \(garbled)/\(skips) | 0 |")
            print("| shown pairs with changes under 10% of the text | \(tiny)/\(shown) | 0 |")
            print("| recall on fix lines | \(valid)/\(fixes) = \(pct(valid, fixes)) | - |")
            print("| false corrections on fine lines (shown) | \(falseFine)/\(fines) | <= 1 |")
            print("| model failures | \(LessonJudge.modelFailures) | 0 |")
            print("| answers that didn't parse | \(LessonJudge.parseFailures) | 0 |")
            print("| lines left out as not sure | \(unsure) | - |")
            print("| poorly heard calls (strict recap) | \(poorCalls.count)/\(calls)\(poorCalls.isEmpty ? "" : ": " + poorCalls.joined(separator: ", ")) | - |")
            print("\nfailures:")
            for f in failures { print("  " + f) }
            // Recall floor: twice what a brain that does nothing gets (code alone: 2/16 = 12%); provisional
            // until an Apple/Smarter spoken run sets it from their numbers minus a margin.
            let pass = garbled == 0 && tiny == 0 && falseFine <= 1 && valid * 4 >= fixes && LessonJudge.modelFailures == 0 && canaryOK
            llama = nil
            finish(pass)
        }

        var s = Score()
        var byType: [String: (Int, Int)] = [:]
        var overridden = 0  // a code rule's fix shown changed by the model (a conflict that should be left out)
        for it in items {
            let o = outcomes[it.id] ?? Outcome()
            if let r = SayBetter.ruleFix(it.text, global: Lesson.globalCalls.contains(it.context)), let b = o.final,
               SayBetter.plain(b) != SayBetter.plain(r) { overridden += 1 }
            if verbose, let r = o.raw { print("#\(it.id) [\(it.label)] \(it.text)\n    -> \(r)\(o.final == nil ? "   (dropped by code)" : "")") }
            if it.hasError {
                s.errors += 1
                var t = byType[it.type] ?? (0, 0); t.1 += 1
                if let b = o.final {
                    s.flaggedFinal += 1
                    if isValid(it, b) { s.valid += 1; t.0 += 1 } else {
                        s.failures.append("MISFIX #\(it.id) \(it.text) -> \(b)")
                    }
                    if inventedWords(it, b).count >= 3 { s.invented += 1 }
                } else {
                    s.failures.append("MISSED #\(it.id) \(it.text)\(o.raw.map { "  (model: \($0), dropped)" } ?? "")")
                }
                byType[it.type] = t
                if SayBetter.ruleFix(it.text, global: Lesson.globalCalls.contains(it.context)) == nil {
                    s.brainErrors += 1
                    if let b = o.final, isValid(it, b) { s.brainValid += 1 }
                }
            } else {
                s.correct += 1
                if let r = o.raw, words(r) != words(it.text) { s.falseRaw += 1 }
                if let r = o.raw, onlyFillers(it.text, r) { s.fillerRaw += 1 }
                if let b = o.final {
                    s.falseFinal += 1
                    if onlyFillers(it.text, b) { s.fillerFinal += 1 }
                    s.failures.append("FALSE #\(it.id) \(it.text) -> \(b)")
                }
                if let b = o.final, inventedWords(it, b).count >= 3 { s.invented += 1 }
            }
        }
        let pct = { (a: Int, b: Int) in b == 0 ? "-" : String(format: "%.0f%%", 100 * Double(a) / Double(b)) }
        print("\n== \(brainName)\(baseline ? " (baseline: old prompt + filter)" : "") — \(items.count) lines, \(String(format: "%.0f", seconds)) s")
        print("| metric | result | target |")
        print("|---|---|---|")
        print("| false corrections on correct lines (shown) | \(s.falseFinal)/\(s.correct) | <= 1 |")
        print("| correct lines the model changed (before code filters) | \(s.falseRaw)/\(s.correct) | - |")
        print("| error recall (flagged with a valid fix) | \(s.valid)/\(s.errors) = \(pct(s.valid, s.errors)) | >= 85% |")
        print("| brain-only recall (error lines no code rule fixes) | \(s.brainValid)/\(s.brainErrors) = \(pct(s.brainValid, s.brainErrors)) | - |")
        print("| correction validity (valid / flagged) | \(s.valid)/\(s.flaggedFinal) = \(pct(s.valid, s.flaggedFinal)) | high |")
        print("| invented content (3+ new words) | \(s.invented) | 0 |")
        print("| filler/punctuation-only corrections (raw -> shown) | \(s.fillerRaw) -> \(s.fillerFinal) | 0 shown |")
        print("| model failures | \(LessonJudge.modelFailures) | 0 |")
        print("| answers that didn't parse | \(LessonJudge.parseFailures) | 0 |")
        print("| lines left out as not sure | \(unsure) | - |")
        print("| rule fixes the model changed (shown) | \(overridden) | 0 |")
        print("\nrecall by error type: " + byType.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.0)/\($0.value.1)" }.joined(separator: ", "))
        print("\nfailures:")
        for f in s.failures { print("  " + f) }
        let pass = s.falseFinal <= 1 && Double(s.valid) >= 0.85 * Double(s.errors) && LessonJudge.modelFailures == 0 && canaryOK
        llama = nil  // free llama.cpp before exit (Metal aborts on exit otherwise)
        finish(pass)
    }
}
