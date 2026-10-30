import Foundation

/// Replays turn traces (EnglishPartner/TurnTrace.swift; known_good_references_for_agents.md R2) through today's TurnGate and
/// TurnPacing and diffs the turns and drops against the expected.json next to them. Run by scripts/check_traces.sh.
///
/// The chunk stream is fixed and every decision is made again: the gate's actions, and CallEngine's two around it,
/// the recogniser's words hidden while the gate is idle, her words only in a candidate, and an answer resumed within
/// TurnPacing.resumeSecs of its end before any of her reply was audible joined to it (one turn, one step more
/// patient). A turn starts at its startTurn or bargeIn chunk and ends at its endTurn chunk; drops are dropCandidate
/// ("candidate") and dropTurn ("quiet", "noWords", "fillers"). Smart Turn answers what the trace recorded on that
/// chunk (none recorded: finished). Exit 0 every trace as expected, 1 a difference, 2 bad input, 3 STALE (written with
/// another vocabulary), 77 no trace with expectations.
@main enum CheckTraces {
    struct Turn: Codable, Equatable { var start: Double; var end: Double? }
    struct Drop: Codable, Equatable { var t: Double; var why: String }
    struct Expected: Decodable { var turns: [Turn]; var drops: [Drop] }

    static func fail(_ message: String, _ code: Int32) -> Never { print(message); exit(code) }

    static func number(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }

    /// The turns and drops of one trace, and how many recorded actions the replay changed (nil: none recorded).
    static func replay(_ path: String) -> (turns: [Turn], drops: [Drop], changed: Int?, chunks: Int) {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fail("BAD INPUT: can't read \(path)", 2) }
        let rows = text.split(whereSeparator: \.isNewline).map { line -> [String: Any] in
            guard let row = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
                fail("BAD INPUT: \(path): a line isn't JSON", 2)
            }
            return row
        }
        guard let header = rows.first, number(header["trace"]) == 1 else { fail("BAD INPUT: \(path) has no trace 1 header", 2) }
        guard number(header["vocab"]).map(Int.init) == TurnTrace.vocabHash else {
            fail("STALE: \(path) was written with another word list (vocab \(header["vocab"] ?? "none"), now \(TurnTrace.vocabHash))", 3)
        }
        var gate = TurnGate(level: number(header["level"]).map(Float.init), pacing: TurnPacing(step: 1))
        var turns: [Turn] = [], drops: [Drop] = []
        var lastEnd: Double?, herSince = false, resumed = false
        var changed = 0, recorded = 0
        let decode = { (v: Any?) in ((v as? [NSNumber]) ?? []).map { TurnTrace.Words.decode($0.intValue) } }
        for row in rows.dropFirst() {
            guard let t = number(row["t"]), let p = number(row["p"]), let db = number(row["db"]) else {
                fail("BAD INPUT: \(path): a chunk without t, p or db", 2)
            }
            gate.level = number(row["lv"]).map(Float.init)
            var pace = TurnPacing(step: Int(number(row["ps"]) ?? 1))
            if resumed { pace = pace.resumed }
            if gate.pacing != pace { gate.pacing = pace }
            let words = gate.mode == .idle ? [] : decode(row["w"])
            let mayaWords = gate.mode == .candidate ? Set(decode(row["mw"])) : []
            let h = Int(number(row["h"]) ?? -1)
            let chunk = TurnGate.Chunk(prob: Float(p), rms: Float(pow(10, db / 20)), mayaTalking: number(row["m"]) == 1,
                                       thinking: number(row["k"]) == 1, words: words,
                                       text: TurnTrace.text(words, ending: Int(number(row["e"]) ?? 0)), mayaWords: mayaWords,
                                       held: h < 0 ? nil : h == 1, now: t)
            let action = gate.step(chunk) { number(row["st"]).map { $0 == 1 } ?? true }
            if let a = number(row["a"]) {
                recorded += 1
                if Int(a) != TurnTrace.code(action) { changed += 1 }
            }
            if chunk.mayaTalking, lastEnd != nil { herSince = true }
            switch action {
            case .startTurn, .bargeIn:
                if let end = lastEnd, TurnPacing.resumes(after: t - end, heard: herSince ? "her" : ""), !turns.isEmpty {
                    turns[turns.count - 1].end = nil  // the same answer, resumed
                    resumed = true
                } else {
                    turns.append(Turn(start: t, end: nil))
                }
                lastEnd = nil
            case .dropCandidate:
                drops.append(Drop(t: t, why: "candidate"))
            case .dropTurn(let why):
                drops.append(Drop(t: t, why: "\(why)"))
                if let last = turns.last, last.end == nil { turns.removeLast() }
                resumed = false
            case .endTurn:
                if !turns.isEmpty { turns[turns.count - 1].end = t }
                lastEnd = t
                herSince = false
                resumed = false
            default:
                break
            }
        }
        return (turns, drops, recorded > 0 ? changed : nil, rows.count - 1)
    }

    static func show(_ turns: [Turn]) -> String {
        turns.map { String(format: "%.3f-", $0.start) + ($0.end.map { String(format: "%.3f", $0) } ?? "open") }.joined(separator: ", ")
    }

    static func show(_ drops: [Drop]) -> String { drops.map { String(format: "%.3f ", $0.t) + $0.why }.joined(separator: ", ") }

    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--vocab-hash") { print(TurnTrace.vocabHash); return }
        // Every word the gate and pacing read must be in the vocabulary, or a trace turns it into a stand-in.
        let read = TurnPacing.fillers.union(TurnPacing.continuing).union(TurnPacing.linking).union(TurnPacing.pronouns)
            .union(TurnPacing.fillerOnlyWords).union(TurnPacing.continuingPairs.flatMap { $0.split(separator: " ").map(String.init) })
            .union(["think", "hope", "guess", "believe", "said", "do", "see"]).union(TurnGate.backchannelWords)
            .union(TurnGate.stopPhrases.joined()).union(TurnGate.stopwords)
        let missing = read.subtracting(TurnTrace.vocabulary).sorted()
        if !missing.isEmpty { fail("BAD INPUT: words the gate reads aren't in TurnTrace.vocabulary: \(missing)", 2) }
        let dirs = args.isEmpty ? ["tests/traces"] : args
        var checked = 0, failed = 0
        for dir in dirs {
            let expectedPath = (dir as NSString).appendingPathComponent("expected.json")
            guard let data = FileManager.default.contents(atPath: expectedPath),
                  let all = try? JSONDecoder().decode([String: Expected].self, from: data) else {
                print("SKIP \(dir): no expected.json"); continue
            }
            let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".jsonl") }.sorted()
            for file in files {
                guard let want = all[file] else { print("SKIP \(file): no expected turns in expected.json"); continue }
                let got = replay((dir as NSString).appendingPathComponent(file))
                checked += 1
                let round = { (x: Double) in (x * 1000).rounded() / 1000 }
                let gotTurns = got.turns.map { Turn(start: round($0.start), end: $0.end.map(round)) }
                let gotDrops = got.drops.map { Drop(t: round($0.t), why: $0.why) }
                let ok = gotTurns == want.turns && gotDrops == want.drops
                let note = got.changed.map { ", \($0) recorded decisions changed" } ?? ""
                print("\(ok ? "ok  " : "DIFF") \(file): \(got.chunks) chunks, \(gotTurns.count) turns, \(gotDrops.count) drops\(note)")
                if !ok {
                    failed += 1
                    print("     turns: want \(show(want.turns))\n            got  \(show(gotTurns))")
                    print("     drops: want \(show(want.drops))\n            got  \(show(gotDrops))")
                }
            }
        }
        if checked == 0 { print("SKIP: no trace with expected turns"); exit(77) }
        print(failed == 0 ? "\(checked) traces as expected" : "\(failed) of \(checked) traces differ")
        exit(failed == 0 ? 0 : 1)
    }
}
