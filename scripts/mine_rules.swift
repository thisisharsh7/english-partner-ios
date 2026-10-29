import Foundation

/// For scripts/mine_rules.py: a recording's raw recap answers read the app's way. Reads [{ask, answer, path}] as JSON
/// on stdin (ask: the numbered list the model was shown; answer: its raw answer, "text" a Qwen brain's numbered
/// text, "lines" Apple's guided list) and prints, per line the model changed: the line, its fix, whether
/// SayBetter.keepsMeaning holds and what today's code rules (SayBetter.ruleFix) make of the line (null: nothing).
@main enum MineRules {
    struct Answer: Decodable { let ask: String; let answer: [String]; let path: String }

    static func main() {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        guard let answers = try? JSONDecoder().decode([Answer].self, from: data) else {
            FileHandle.standardError.write("mine_rules: bad input\n".data(using: .utf8)!)
            exit(2)
        }
        var out: [[String: Any]] = []
        for (i, a) in answers.enumerated() {
            let lines = a.ask.split(whereSeparator: \.isNewline).compactMap { raw -> String? in
                guard let m = String(raw).firstMatch(of: /^(\d+)\. (.+)$/) else { return nil }
                return String(m.2)
            }
            guard !lines.isEmpty else { continue }  // an upgrade answer, not a numbered list
            let pairs = a.path == "lines" ? SayBetter.listed(a.answer, lines) ?? [] : SayBetter.numbered(a.answer.first ?? "", lines)
            for p in pairs where SayBetter.plain(p.said) != SayBetter.plain(p.better) {
                out.append(["answer": i, "said": p.said, "better": p.better,
                            "keeps": SayBetter.keepsMeaning(from: p.said, to: p.better),
                            "ruled": SayBetter.ruleFix(p.said) as Any? ?? NSNull()])
            }
        }
        let json = try! JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])
        FileHandle.standardOutput.write(json)
    }
}
