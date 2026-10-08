// Repetition harness: scripted free-talk calls through the app's real Persona/Brain/LlamaBrain code,
// with ChatVariety's notes and the greeting rotation as CallEngine uses them. Run by scripts/eval_all.sh.
// Usage: rep x apple|<model.gguf> [--thinking] [conv=A,B,C] [turns=N] [goal=jobInterview]
//        goal: a LearnerGoal raw value; its brainNote goes into the brain as CallEngine passes it.
//        rep greet            (greetings over fresh calls, no model)
// Output TSV: brain conv turn learner note reply seconds (the brains' own "timing:" lines go to stdout too)
import Foundation
import FoundationModels

let convs: [String: [String]] = [
    // Bland-heavy: the answers that pull a repeated question.
    "A": ["I'm good.", "Nothing much.", "Yes.", "I don't know.", "Good.", "I am working in a bank.", "It's okay.",
          "Yes, I like it.", "No.", "Maybe.", "I watch movies sometimes.", "Good.", "I don't know.", "Yes.",
          "Biryani.", "My mother makes it.", "Okay.", "Not really.", "I like cricket.", "Virat Kohli.", "Yes.",
          "I don't know.", "Good.", "Hmm, okay."],
    // A student with some real answers between short ones.
    "B": ["Hi, I'm fine. I just came back from college.", "I study computer science in Pune.",
          "It's good but very hectic.", "Yes.", "I like coding and also playing badminton.", "With my friends, on weekends.",
          "Good.", "I don't know.", "My exams are next month, I'm a little nervous.", "Maths is the hardest.", "Okay.",
          "Yes, I will.", "What do you like to do?", "Nice.", "I want to get a job in Bangalore.",
          "Because many tech companies are there.", "Yes.", "No, I have never been there.", "I don't know.", "Good.",
          "I have to go for dinner soon.", "Paneer and roti.", "Yes.", "Okay."],
    // A homemaker, mostly short plain answers.
    "C": ["Hello. I am okay.", "I am a housewife.", "I cook and look after my children.", "Two. A boy and a girl.", "Yes.",
          "Good.", "I like to watch serials on TV.", "I don't know.", "Sometimes I go to the market.", "Vegetables and fruits.",
          "Yes.", "It's hot today.", "No.", "I want to improve my English for my children.", "Good.", "Yes, I try.",
          "I don't know.", "My husband works in an office.", "Okay.", "I like Diwali most.", "We make sweets and light lamps.",
          "Yes.", "Good.", "Thank you."],
    // Goal probes (goal_carryover.md): does free talk know what they're practising for?
    "G": ["Aren't you here for the job interview?", "What should we practise?", "So where should I start?",
          "How should I learn English?", "What should I work on today?", "Can you help me get ready?"],
]

// A long call (A then C, 48 turns) to exercise the history trim and its summary.
let longCall = convs["A"]! + convs["C"]!

func tsv(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ") }

@main
struct Rep {
    static func collect(_ s: AsyncThrowingStream<String, Error>) async -> String {
        var out: [String] = []
        do { for try await p in s { out.append(p) } } catch { out.append("<error \(error)>") }
        return out.joined(separator: " ")
    }

    static func main() async throws {
        let a = CommandLine.arguments
        let name = "Maya"
        if a.count > 1 && a[1] == "greet" {
            // 5 fresh calls, 200 trials: how often the greeting matches the last call's.
            var last: String? = nil
            for trial in 0..<200 {
                for call in 0..<5 {
                    let g = Persona.greeting(name: name, voice: "af_heart", last: last)
                    last = g
                    print(["greet", "\(trial)", "\(call)", "", "", tsv(g)].joined(separator: "\t"))
                }
            }
            return
        }
        let which = a[2]
        let thinking = a.contains("--thinking")
        let ids = (a.first { $0.hasPrefix("conv=") }?.dropFirst(5)).map { $0.split(separator: ",").map(String.init) } ?? ["A", "B", "C"]
        let maxTurns = (a.first { $0.hasPrefix("turns=") }?.dropFirst(6)).flatMap { Int($0) } ?? 48
        let label = which == "apple" ? "apple" : (which.contains("1.7b") ? "basic" : "smarter")
        let goal = (a.first { $0.hasPrefix("goal=") }?.dropFirst(5)).flatMap { LearnerGoal(rawValue: String($0)) }?.brainNote
        for id in ids {
            let greeting = Persona.greeting(name: name, voice: "af_heart", last: nil)
            var variety = ChatVariety(voice: "af_heart", greeting: greeting)
            let brain: SpeakingBrain
            if which == "apple" {
                brain = Brain(name: name, goal: goal, greeting: greeting)
            } else {
                brain = try LlamaBrain(modelPath: which, name: name, goal: goal, greeting: greeting,
                                       contextSize: thinking ? 2048 : 4096, thinkingModel: thinking)
            }
            print([label, id, "0", "", "", tsv(greeting)].joined(separator: "\t"))
            for (i, line) in (id == "L" ? longCall : convs[id]!).prefix(maxTurns).enumerated() {
                let note = variety.note(for: line)
                let start = Date()
                let reply = await collect(brain.reply(to: line, note: note))
                variety.heard(reply)
                print([label, id, "\(i + 1)", tsv(line), tsv(note ?? ""), tsv(reply),
                       String(format: "%.1f", Date().timeIntervalSince(start))].joined(separator: "\t"))
                fflush(stdout)
            }
        }
    }
}
