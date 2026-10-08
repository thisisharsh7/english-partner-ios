// Speed bench (speed_budget.md): the app's own Brain / LlamaBrain / LessonJudge code on this Mac.
// Run: scripts/bench_latency.sh (compiles this with LessonJudge, Lesson, LlamaBrain, Persona, Brain).
//   bench apple            Apple's on-device model (FoundationModels)
//   bench <model.gguf> [--thinking] [--ctx N]   a Qwen brain via llama.cpp
// Per turn: time to the first spoken piece (what CallEngine calls "thinking"), the whole reply,
// plus the brains' own "timing:" lines (first token, tok/s). Then a lesson switch and the recap.
import Foundation
import FoundationModels

enum CallEngine { @MainActor static var appleBrainAvailable = true }

let args = CommandLine.arguments
let which = args[1]
let thinking = args.contains("--thinking")
let ctx = args.firstIndex(of: "--ctx").map { Int32(args[$0 + 1])! } ?? 4096
let root = FileManager.default.currentDirectoryPath  // the repo root (bench_latency.sh cds there)
let catalog = LessonCatalog.load(try! Data(contentsOf: URL(fileURLWithPath: root + "/EnglishPartner/Lessons/lessons.json")))!
setvbuf(stdout, nil, _IOLBF, 0)

// A realistic free-talk call: an Indian learner, B1, typical ASR text (no punctuation at times).
let turns = [
    "hi Maya I am fine I just came back from office",
    "I work as a software tester in a company in Pune, it is a product company",
    "actually I am preparing for interviews because I want to switch my job this year",
    "yes I have three years of experience in manual testing and some automation with selenium",
    "the problem is I get nervous when I speak in English with the interviewer",
    "on weekends I usually play cricket with my friends and sometimes we go for a movie",
    "what about you, what do you like to do on weekends",
    "okay I think I should practise more, can you ask me some interview questions",
]
let recapLines = [
    "I am working in this company since three years",
    "my manager gave me good feedback last month",
    "I am having experience in manual testing and selenium",
    "I want to switch because there is less growth here",
    "I can join after one month notice period",
    "yes I have did one project on API testing",
    "my strength is I am very hard working person",
    "in my free time I like to play cricket with my friends",
    "I don't have much knowledge about performance testing",
    "I worked on a banking application for two years",
    "can you tell me about the team size",
    "thank you for giving me this opportunity",
]

func ms(_ t: Double) -> String { String(format: "%.2f", t) }

@MainActor func run() async {
    let name = "Maya", greeting = "Hi, I'm Maya! How was your day?"
    let t0 = Date()
    let brain: SpeakingBrain
    var llama: LlamaBrain?
    if which == "apple" {
        guard case .available = SystemLanguageModel.default.availability else {
            print("SKIP apple: \(SystemLanguageModel.default.availability)"); return
        }
        brain = Brain(name: name, greeting: greeting)
        CallEngine.appleBrainAvailable = true
    } else {
        let l = try! LlamaBrain(modelPath: which, name: name, greeting: greeting, contextSize: ctx, thinkingModel: thinking)
        llama = l
        brain = l
        CallEngine.appleBrainAvailable = false
    }
    print("RESULT load \(ms(Date().timeIntervalSince(t0))) s (model load + seeded prefill)")
    // The greeting plays for ~3 s before the learner's first turn.
    try? await Task.sleep(for: .seconds(3))

    func reply(_ text: String, note: String? = nil, tag: String) async {
        let asked = Date()
        var firstPiece: Double?
        var pieces: [String] = []
        do {
            for try await p in brain.reply(to: text, note: note) {
                if firstPiece == nil { firstPiece = Date().timeIntervalSince(asked) }
                pieces.append(p)
            }
        } catch { print("error \(error)") }
        let total = Date().timeIntervalSince(asked)
        let first = pieces.first ?? ""
        print("RESULT \(tag) firstPiece \(ms(firstPiece ?? -1)) s  whole \(ms(total)) s  firstWords \(first.split(separator: " ").count)  allWords \(pieces.joined(separator: " ").split(separator: " ").count)  | \(first)")
        // She speaks for a few seconds; the learner then answers (idle time between turns).
        try? await Task.sleep(for: .seconds(1))
    }

    for (i, t) in turns.enumerated() { await reply(t, tag: "turn\(i + 1)") }

    // Lesson switch: interview lesson ("Tell me about yourself").
    let lesson = catalog.lesson("b1-tell-me-about-yourself")!
    let rs = Date()
    brain.restart(lesson: lesson, name: name, opening: Practice.switchPrompt(lesson),
                  greeting: lesson.bridge + " " + Lesson.named(lesson.opener, name))
    print("RESULT restartCall \(ms(Date().timeIntervalSince(rs))) s (returns at once; work is on the brain queue)")
    // The learner's first lesson answer right away (worst case: no bridge audio to hide the restart).
    await reply("my name is Harsh and I am a software tester with three years of experience", tag: "lesson1-immediate")
    await reply("I like testing because I enjoy finding bugs before the customers find them", tag: "lesson2")

    // Recap: 6 and 12 learner lines, the app's own LessonJudge path.
    for n in [6, 12] {
        let s = Date()
        let pairs = await LessonJudge.sayItBetter(Array(recapLines.prefix(n)), lesson: lesson, llama: llama).pairs
        print("RESULT recap\(n) \(ms(Date().timeIntervalSince(s))) s  pairs \(pairs.count)")
    }
}

await run()
