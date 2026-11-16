import CryptoKit
import Foundation
import Observation

/// The recap's verdict cache (ai_once_replay_as_code.md R4): a line the learner says again in a later call
/// (the same self-introduction in an interview lesson) gets the verdict it got before, without the model.
/// Key: SHA-256 of the normalised line, the rules version, the brain version and the scene (lesson id), so
/// a match is exact text only, never an embedding or fuzzy match. Value: clean, or the whole-line fix, kept
/// only when that fix passed `SayBetter.sift` and was shown in a recap; a hit still goes through sift.
/// Any change to the rules or the brain drops every entry (`use`). Forget and Reset delete the file.
struct RecapCache: Codable, Equatable {
    /// One checked line: its key, and nil when the line was clean or the fix shown for it.
    struct Entry: Codable, Equatable {
        var key: String
        var fix: String?
    }

    enum Verdict: Equatable {
        case clean
        case fix(String)
    }

    /// What the entries were made with: a change to either drops them all.
    struct Version: Equatable {
        var rules: String
        var brain: String
        var stamp: String { rules + " " + brain }
    }

    var schema = 1
    var stamp = ""
    var entries: [Entry] = []
    static let cap = 500

    init() {}

    /// Bump when ruleFix, keepsMeaning, sift or LessonJudge.review change in code without a rule text changing.
    static let edition = 1

    /// The code rules (every pattern and template, the Indian English ones too), the word forms keepsMeaning
    /// reads and `edition`, as one hash.
    static func rulesVersion(rules: [(String, String)], global: [(String, String)], forms: [[String]], edition: Int) -> String {
        var text = "edition \(edition)\n"
        for (pattern, template) in rules { text += "r \(pattern)\t\(template)\n" }
        for (pattern, template) in global { text += "g \(pattern)\t\(template)\n" }
        for f in forms { text += "f " + f.joined(separator: " ") + "\n" }
        return hash(text)
    }

    static var rulesVersion: String {
        rulesVersion(rules: SayBetter.ruleTexts, global: SayBetter.globalRuleTexts, forms: SayBetter.meaningForms, edition: edition)
    }

    /// The brain that checked the lines: its word (standard, basic, smarter), the model (iOS version for Apple's,
    /// the pinned GGUF for Qwen), whether the second check ran, and the recap prompts.
    static func brainVersion(brain: String, model: String, checked: Bool, prompts: [String]) -> String {
        "\(brain) " + hash(([model, checked ? "second check" : "no second check"] + prompts).joined(separator: "\n"))
    }

    /// Lowercase, straight apostrophes, single spaces, no full stop, comma or ! at the ends. A question
    /// mark stays: "you are coming?" and "you are coming" can need different fixes.
    static func normalised(_ line: String) -> String {
        let words = line.lowercased().replacingOccurrences(of: "’", with: "'").split(whereSeparator: \.isWhitespace)
        return words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,!"))
    }

    static func key(_ line: String, _ v: Version, scene: String) -> String {
        hash([normalised(line), v.rules, v.brain, scene].joined(separator: "\n"))
    }

    /// Starts using `v`: entries made with other rules or another brain are all dropped.
    mutating func use(_ v: Version) {
        guard stamp != v.stamp else { return }
        stamp = v.stamp
        entries = []
    }

    /// The verdict for `line`, or nil when it hasn't been checked with `v` in this scene.
    func verdict(_ line: String, _ v: Version, scene: String) -> Verdict? {
        guard stamp == v.stamp else { return nil }
        let k = Self.key(line, v, scene: scene)
        guard let e = entries.last(where: { $0.key == k }) else { return nil }
        return e.fix.map(Verdict.fix) ?? .clean
    }

    /// Keeps a verdict (the newest last; the oldest go past `cap`).
    mutating func remember(_ line: String, _ verdict: Verdict, _ v: Version, scene: String) {
        use(v)
        let k = Self.key(line, v, scene: scene)
        entries.removeAll { $0.key == k }
        if case .fix(let better) = verdict { entries.append(Entry(key: k, fix: better)) } else { entries.append(Entry(key: k, fix: nil)) }
        if entries.count > Self.cap { entries.removeFirst(entries.count - Self.cap) }
    }

    static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func decode(_ data: Data) -> RecapCache? { try? JSONDecoder().decode(RecapCache.self, from: data) }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

/// Application Support/recap_cache.json, loaded at launch and saved after a recap (mirrors PracticeLogStore).
/// It stays on the phone with the learner's other files; nothing uploads it.
@MainActor @Observable
final class RecapCacheStore {
    static let shared: RecapCacheStore = {
        #if DEBUG
        if Fixture.current != nil { return RecapCacheStore(url: nil) }  // test screens never touch the file
        #endif
        return RecapCacheStore()
    }()
    private(set) var cache: RecapCache
    private let url: URL?

    init(url: URL? = RecapCacheStore.defaultURL) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url) {
            cache = RecapCache.decode(data) ?? RecapCache()
        } else {
            cache = RecapCache()
        }
    }

    nonisolated static var defaultURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("recap_cache.json")
    }

    /// The known verdicts for `lines` (line -> nil clean, or the fix), after dropping entries made with other
    /// rules or another brain.
    func known(_ lines: [String], _ v: RecapCache.Version, scene: String) -> [String: String?] {
        if cache.stamp != v.stamp {
            cache.use(v)
            save()
        }
        var out: [String: String?] = [:]
        for line in lines {
            switch cache.verdict(line, v, scene: scene) {
            case .clean: out[line] = .some(nil)
            case .fix(let better): out[line] = .some(better)
            case nil: break
            }
        }
        return out
    }

    func remember(_ verdicts: [String: String?], _ v: RecapCache.Version, scene: String) {
        guard !verdicts.isEmpty else { return }
        for (line, fix) in verdicts.sorted(by: { $0.key < $1.key }) {
            cache.remember(line, fix.map(RecapCache.Verdict.fix) ?? .clean, v, scene: scene)
        }
        save()
    }

    /// Forget, Reset or the line's Remove: the file goes and the copy in memory is emptied.
    func reset() {
        cache = RecapCache()
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    private func save() {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try cache.encoded().write(to: url, options: .atomic)
        } catch {
            print("recap cache not saved: \(error)")
        }
    }
}
