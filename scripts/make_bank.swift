import Foundation

/// For scripts/make_bank.py: draft bank questions checked the app's way. Reads [BankQuestion] as JSON on stdin and
/// prints, per draft, Lesson.bankProblems for that draft alone, then for the drafts together (repeats), plus
/// Brain.unsafe on its lines. Usage: make_bank <lessons.json> <lesson id>
@main enum MakeBank {
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 3, let data = FileManager.default.contents(atPath: args[1]),
              let catalog = LessonCatalog.load(data), let lesson = catalog.lesson(args[2]) else {
            FileHandle.standardError.write("make_bank: usage make_bank <lessons.json> <lesson id>\n".data(using: .utf8)!)
            exit(2)
        }
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard let drafts = try? JSONDecoder().decode([Lesson.BankQuestion].self, from: input) else {
            FileHandle.standardError.write("make_bank: bad drafts\n".data(using: .utf8)!)
            exit(2)
        }
        func with(_ bank: [Lesson.BankQuestion]) -> Lesson { var l = lesson; l.questions = bank; return l }
        var out: [[String]] = drafts.map { q in
            with([q]).bankProblems().map { String($0.split(separator: ":", maxSplits: 1).last ?? "").trimmingCharacters(in: .whitespaces) }
                + (([q.question, q.simpler] + q.hints).contains(where: Brain.unsafe) ? ["an unsafe word"] : [])
        }
        for p in with(drafts).bankProblems() where p.hasSuffix("asks an earlier question again") {
            if let n = p.firstMatch(of: /question (\d+):/).flatMap({ Int($0.1) }), n <= out.count { out[n - 1].append("asks an earlier question again") }
        }
        FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: out))
    }
}
