// Stand-in for LlamaBrain at the call LessonJudge makes (answer(system:user:)), for model-free runs of the
// corrections harness and tests/judge_check: a known-wrong brain the checks must catch (checks_can_fail.md).
// Mode from the model path: stub:unchanged (copies every line back), stub:empty (every call fails, like
// "recap failed"), stub:overcorrect (rewrites every line, correct Indian English included), stub:invent
// (adds "at Google in London since 2019"; for an upgrade, "I also led a team of 40 people at Google in London"),
// stub:lazy (fixes only tell -> told, enough for the brain canary, and copies the rest), stub:short (copies every
// line but leaves the last number out, an answer that doesn't parse).
// Compiled instead of EnglishPartner/LlamaBrain.swift (no llama framework needed).
import Foundation

final class LlamaBrain {
    let mode: String
    init(modelPath: String, name: String, goal: String? = nil, greeting: String, lesson: Lesson? = nil,
         contextSize: Int32 = 4096, thinkingModel: Bool = false) throws { mode = String(modelPath.dropFirst(5)) }
    /// With `grammar` (LessonJudge.recapGrammar) the answer is shaped the way constrained decoding would force it:
    /// every number in order (a line this brain leaves out comes back as OK), ending in a newline. An emulation for
    /// the model-free checks, not llama.cpp's grammar engine.
    func answer(system: String, user: String, maxTokens: Int = 160, grammar: String? = nil) async -> String? {
        guard let text = free(system: system, user: user) else { return nil }
        guard grammar != nil, user.hasPrefix("1. ") else { return text }
        let asked = user.split(separator: "\n").count
        var by: [Int: String] = [:]
        for raw in text.split(separator: "\n") {
            if let m = String(raw).firstMatch(of: /^(\d+)\. (\S.*)$/), let n = Int(m.1) { by[n] = String(m.2.prefix(200)) }
        }
        return (1...asked).map { "\($0). \(by[$0] ?? "OK")\n" }.joined()
    }
    private func free(system: String, user: String) -> String? {
        if mode == "empty" { return nil }
        if !user.hasPrefix("1. ") { return mode == "invent" ? user + " I also led a team of 40 people at Google in London." : user }
        let asked = user.split(separator: "\n")
        return (mode == "short" ? asked.dropLast() : asked[...]).compactMap { raw -> String? in
            guard let m = String(raw).firstMatch(of: /^(\d+)\. (.*)$/) else { return nil }
            var line = String(m.2)
            if mode == "overcorrect" { line = Self.overcorrect(line) }
            if mode == "lazy" { line = line.replacingOccurrences(of: " tell ", with: " told ") }
            if mode == "invent" { line = line.trimmingCharacters(in: CharacterSet(charactersIn: ".?! ")) + " at Google in London since 2019." }
            return "\(m.1). \(line)"
        }.joined(separator: "\n")
    }
    static func overcorrect(_ s: String) -> String {  // Indianisms "fixed", else one grammar-word swap
        var t = s
        for (a, b) in [(" only", ""), (" itself", ""), ("prepone", "move up"), ("revert back", "reply"),
                       ("today morning", "this morning"), ("native place", "hometown")] where t.contains(a) {
            return t.replacingOccurrences(of: a, with: b)
        }
        for (a, b) in [(" is ", " are "), (" am ", " is "), (" are ", " is "), (" was ", " were "), (" the ", " a "), (" a ", " the "), (" I ", " me ")] {
            if let r = t.range(of: a) { t.replaceSubrange(r, with: b); return t }
        }
        if let sp = t.firstIndex(of: " ") { t.insert(contentsOf: " the", at: sp) }
        return t
    }
}
