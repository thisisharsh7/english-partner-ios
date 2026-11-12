import Foundation

/// For scripts/make_bank.py: one answer from a Qwen GGUF through LlamaBrain.answer (a clean context, the app's
/// plain sampler). Usage: make_bank_ask <model.gguf> <max tokens>, with {"system", "user"} as JSON on stdin.
@main enum MakeBankAsk {
    static func main() async throws {
        let args = CommandLine.arguments
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard args.count == 3, let max = Int(args[2]),
              let ask = try? JSONSerialization.jsonObject(with: input) as? [String: String],
              let system = ask["system"], let user = ask["user"] else {
            FileHandle.standardError.write("make_bank_ask: usage make_bank_ask <model.gguf> <max tokens>\n".data(using: .utf8)!)
            exit(2)
        }
        let brain = try LlamaBrain(modelPath: args[1], name: "Maya", greeting: "Hi!", contextSize: 4096)
        guard let answer = await brain.answer(system: system, user: user, maxTokens: max) else { exit(1) }
        print(answer)
    }
}
