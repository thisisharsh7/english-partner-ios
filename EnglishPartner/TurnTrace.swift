import Foundation

/// One shared trace format for the turn gate (known_good_references_for_agents.md R2; the Mac's turn_trace.py writes
/// and reads the same): a JSON line per 256 ms chunk with TurnGate's inputs and the action taken, numbers only.
/// Debug builds write one per call (TurnTrace.Writer, from CallEngine.listen); scripts/check_traces.sh replays each
/// through today's TurnGate and TurnPacing and diffs the turns and drops against expected.json.
///
/// The first line is a header: `{"trace": 1, "vocab": <hash of vocabulary>, "level": dB or null, "hold": 0/1}`. Each
/// chunk: `t` seconds since the call began, `p` voice probability, `db` loudness, `m` her voice audible (0/1), `k`
/// her reply being prepared (0/1), `w` the recogniser's words so far, `e` how its text ends (0 plain, 1 comma, 2
/// ellipsis, 3 dash), `mw` her recent words, `h` hold-to-talk button (-1 off, 0 up, 1 held), `lv` the learner's
/// level (null: unknown), `ps` the pacing step before a resumed turn's extra step, `st` Smart Turn's answer when
/// it was asked (0/1), `a` the action (`Action.code`). Words are numbers: the small words the gate reads (fillers,
/// backchannels, stop phrases, stopwords, endings) are -1-index into `vocabulary`; any other word gets its own
/// number in this call (1, 2, ...), the same for the learner's words and hers, so echo tests replay but no text is
/// kept.
enum TurnTrace {
    /// Append only: a trace's header holds the hash of the list it was written with, and a replay with another
    /// list is refused (the small words would read differently).
    static let vocabulary: [String] = [
        "a", "about", "accha", "acha", "achcha", "achha", "ah", "ahh", "am", "an", "and", "are", "at", "because", "believe",
        "but", "can", "do", "eh", "er", "erm", "err", "excuse", "for", "from", "guess", "haa", "haan", "han", "he", "his",
        "hm", "hmm", "hmmm", "hold", "hope", "how", "i", "i'm", "if", "in", "into", "is", "it", "it's", "kind", "know",
        "like", "matlab", "me", "mean", "mhm", "mm", "mmm", "my", "no", "of", "oh", "ok", "okay", "on", "one", "or", "our",
        "pardon", "please", "repeat", "right", "said", "sec", "second", "see", "she", "so", "sorry", "sort", "stop",
        "than", "that", "the", "their", "there", "they", "think", "this", "to", "uh", "uhh", "uhm", "um", "umm", "ummm",
        "very", "wait", "want", "was", "we", "were", "what", "who", "with", "yaani", "yeah", "yes", "you", "your",
    ]

    /// FNV-1a (32 bit) of the vocabulary, one word per line: the same number in both ports.
    static let vocabHash: Int = {
        var h: UInt32 = 2_166_136_261
        for byte in vocabulary.joined(separator: "\n").utf8 { h = (h ^ UInt32(byte)) &* 16_777_619 }
        return Int(h)
    }()

    /// The actions in code order (`a` in a trace line).
    static let actions: [TurnGate.Action] = [.none, .startTurn, .startCandidate, .feed, .bargeIn, .dropCandidate,
                                             .dropTurn(.quiet), .dropTurn(.noWords), .dropTurn(.fillers), .endTurn]

    static func code(_ action: TurnGate.Action) -> Int { actions.firstIndex(of: action) ?? 0 }

    /// How a text ends, the one thing TurnPacing.tail reads from it beyond its words.
    static func ending(_ text: String) -> Int {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.hasSuffix(",") { return 1 }
        if t.hasSuffix("…") || t.hasSuffix("...") { return 2 }
        if t.hasSuffix("-") { return 3 }
        return 0
    }

    /// Words as numbers, for one call.
    struct Words {
        private var ids: [String: Int] = [:]
        private static let index = Dictionary(uniqueKeysWithValues: vocabulary.enumerated().map { ($1, $0) })

        mutating func encode(_ word: String) -> Int {
            if let i = Self.index[word] { return -1 - i }
            if let id = ids[word] { return id }
            ids[word] = ids.count + 1
            return ids.count
        }

        /// A number back to a word the gate can read: a small word as itself, any other as a stand-in made of
        /// letters ("qqb"), equal to itself only, which TurnPacing's tokenizer keeps whole.
        static func decode(_ code: Int) -> String {
            if code < 0 { return vocabulary.indices.contains(-1 - code) ? vocabulary[-1 - code] : "qq" }
            var n = code, s = ""
            repeat { s = String(UnicodeScalar(UInt8(97 + n % 26))) + s; n /= 26 } while n > 0
            return "qq" + s
        }
    }

    /// The text a chunk's words and ending stand for.
    static func text(_ words: [String], ending: Int) -> String {
        words.isEmpty ? "" : words.joined(separator: " ") + ["", ",", "…", "-"][max(0, min(3, ending))]
    }

    static func number(_ x: Double, _ places: Int) -> String {
        x.isFinite ? String(format: "%.\(places)f", x) : "null"
    }
}

#if DEBUG
extension TurnTrace {
    /// Writes one call's trace to Application Support/traces/<start time>.jsonl (Debug builds only; numbers only).
    final class Writer {
        private let handle: FileHandle?
        private var words = Words()
        private let start: Double
        let url: URL?

        init(level: Float?, hold: Bool, now: Double) {
            start = now
            let dir = URL.applicationSupportDirectory.appending(path: "traces")
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let file = dir.appending(path: "\(stamp).jsonl")
            let header = "{\"trace\": 1, \"vocab\": \(TurnTrace.vocabHash), \"level\": "
                + (level.map { TurnTrace.number(Double($0), 1) } ?? "null") + ", \"hold\": \(hold ? 1 : 0)}\n"
            if (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil,
               FileManager.default.createFile(atPath: file.path(), contents: Data(header.utf8)) {
                handle = try? FileHandle(forWritingTo: file)
                _ = try? handle?.seekToEnd()
                url = file
            } else {
                handle = nil
                url = nil
            }
        }

        func write(_ c: TurnGate.Chunk, level: Float?, step: Int, smartTurn: Bool?, action: TurnGate.Action) {
            guard let handle else { return }
            let w = c.words.map { words.encode($0) }
            let mw = c.mayaWords.map { words.encode($0) }.sorted()
            var line = "{\"t\": \(TurnTrace.number(c.now - start, 3)), \"p\": \(TurnTrace.number(Double(c.prob), 3)), "
                + "\"db\": \(TurnTrace.number(Double(c.db), 1)), \"m\": \(c.mayaTalking ? 1 : 0), \"k\": \(c.thinking ? 1 : 0), "
                + "\"w\": [\(w.map(String.init).joined(separator: ", "))], \"e\": \(TurnTrace.ending(c.text)), "
                + "\"mw\": [\(mw.map(String.init).joined(separator: ", "))], \"h\": \(c.held.map { $0 ? 1 : 0 } ?? -1), "
                + "\"lv\": \(level.map { TurnTrace.number(Double($0), 1) } ?? "null"), \"ps\": \(step)"
            if let smartTurn { line += ", \"st\": \(smartTurn ? 1 : 0)" }
            line += ", \"a\": \(TurnTrace.code(action))}\n"
            try? handle.write(contentsOf: Data(line.utf8))
        }

        deinit { try? handle?.close() }
    }
}
#endif
