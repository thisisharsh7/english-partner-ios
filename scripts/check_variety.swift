// Checks the free-talk variety logic (ChatVariety, Persona.greeting): repeated-question detection,
// the topic rotation and the greeting rotation. Run: scripts/check_variety.sh
import Foundation

@main
struct CheckVariety {
    static var failures = 0, checks = 0
    static let minChecks = 662  // the cases this file has today; raise it when adding some
    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    static func main() {
        // Questions in a line.
        check(ChatVariety.questions(in: "Nice! What do you do for work? I love that.") == ["What do you do for work?"], "one question")
        check(ChatVariety.questions(in: "Okay. Where? And why?").count == 2, "two questions")
        check(ChatVariety.questions(in: "Glad to hear it.").isEmpty, "no question")

        // Near-duplicate questions.
        let same = [("What's your favorite color?", "What is your favourite colour?"),
                    ("What do you do for work?", "What kind of work do you do?"),
                    ("Do you like cricket?", "So, do you like cricket?"),
                    ("What are your plans for the weekend?", "Any plans this weekend?"),
                    ("How are you doing?", "How are you doing?")]
        for (a, b) in same { check(ChatVariety.sameQuestion(a, b), "same: \(a) / \(b)") }
        let different = [("What's your favorite movie?", "What's your favorite food?"),
                         ("Do you like cricket?", "Who is your favourite player?"),
                         ("How are you doing?", "What did you eat today?"),
                         ("Where do you live?", "What do you study?")]
        for (a, b) in different { check(!ChatVariety.sameQuestion(a, b), "different: \(a) / \(b)") }

        // A repeated question gives one note on the next turn, then none.
        var v = ChatVariety(voice: "af_heart", greeting: "Hi, I'm Maya! How's your day going?")
        v.heard("Nice! What do you do for work?")
        check(v.note(for: "I work in a bank and I like it a lot.") == nil, "no note without a repeat")
        v.heard("Cool. What kind of work do you do there?")
        let n = v.note(for: "I'm a cashier, I count money all day.")
        check(n?.contains("asked your last question before") == true && n?.contains("simple question about") == true,
              "repeat note offers a new topic: \(n ?? "nil")")
        check(n?.contains("work") == false, "repeat note doesn't name the old question (the models copy it)")
        check(v.note(for: "It is a busy job but fine.") == nil, "the repeat note comes once")
        check(!(n ?? "").contains("\""), "no quoted phrases in the note")

        // Short answers: a topic after two in a row, or one dead end; questions don't count.
        v = ChatVariety(voice: "hf_alpha", greeting: "Hi! Priya here. How are you doing?")
        check(v.note(for: "I'm a student and I live in Pune.") == nil, "a real answer: no topic")
        let t1 = v.note(for: "Good.")
        check(t1?.contains("simple question about") == true, "a short answer: a topic")
        let t2 = v.note(for: "Okay.")
        check(t2?.contains("one more simple question about") == true, "a bland answer after a topic: one more on it")
        check(v.note(for: "Yes.")?.contains("Change the subject") == true, "then a new topic")
        check(v.note(for: "What do you like?") == nil, "a question isn't a short answer")
        var w = ChatVariety(voice: "hf_alpha", greeting: "Hey!")
        check(w.note(for: "I don't know.")?.contains("their answers are short") == true, "a dead end gets a topic at once")
        check(ChatVariety.bland("Yes.") && ChatVariety.bland("It's okay.") && ChatVariety.bland("I'm good.")
              && !ChatVariety.bland("Biryani.") && !ChatVariety.bland("I like cricket."), "bland answers")
        check(w.note(for: "Virat Kohli.") == nil && w.note(for: "Biryani.") == nil, "a short real answer gets no topic")
        check(ChatVariety.deadEnd("Nothing much.") && ChatVariety.deadEnd("not really") && !ChatVariety.deadEnd("I know a lot of songs"), "dead ends")
        check(w.note(for: "You're cute.") == nil, "no topic over a flirt (the coach note handles it)")

        // Topic rotation: no topic twice in a call, and never one she already raised.
        w = ChatVariety(voice: "hm_omega", greeting: "Hi! Arjun here. Do you like cricket?")
        var suggested: [String] = []
        for _ in 0..<60 {
            if let note = w.note(for: "I don't know."), note.contains("Change the subject"), let r = note.range(of: "question about ") {
                suggested.append(String(note[r.upperBound...].dropLast()))
            }
        }
        check(Set(suggested).count == suggested.count, "no topic twice: \(suggested)")
        check(!suggested.contains("cricket"), "a topic she already asked about is skipped")
        check(suggested.count >= 10, "the pool lasts a long call: \(suggested.count)")
        for voice in Persona.voices {
            check(Persona.topics(voice: voice.id).count >= 3, "\(voice.name) has topics")
        }

        // Greetings: never the same as the last call's, and all of them get used.
        var last: String?
        var seen = Set<String>()
        for _ in 0..<300 {
            let g = Persona.greeting(name: "Emma", voice: "bf_emma", last: last)
            check(g != last, "greeting repeated the last call's: \(g)")
            check(g.contains("Emma") && !g.contains("\""), "greeting has her name: \(g)")
            seen.insert(g)
            last = g
        }
        check(seen.count >= 8, "greetings vary: \(seen.count)")

        // A reply that starts like an earlier one (Apple's model copies whole replies).
        let earlier = ["So, you like to go on road trips, huh? What's your favorite destination?"]
        check(ChatVariety.echoes("So, you like to go on road trips,", of: earlier), "echo of an earlier reply")
        check(!ChatVariety.echoes("That's okay.", of: ["That's okay. What do you do?"]), "a short opener isn't an echo")
        check(!ChatVariety.echoes("Do you like to cook at home?", of: earlier), "a new line isn't an echo")
        check(ChatVariety.echoes("What's your favourite podcast?", of: ["What's your favourite podcast?"]), "a repeated short question is an echo")
        check(!ChatVariety.echoes("What's your favourite song?", of: ["What's your favourite podcast?"]), "a different question isn't an echo")
        check(ChatVariety.echoes("So what's your favourite type of cake?", of: ["What's your favourite type of cake?"]), "a lead-in doesn't hide a repeat")
        check(ChatVariety.echoes("Yes. Do you have any plans for the weekend?", of: ["Do you have any plans for the weekend?"]), "Yes. doesn't hide a repeat")
        check(!ChatVariety.echoes("So what?", of: ["What do you do?"]), "a lead-in alone isn't an echo")

        // EchoGate: a short opener waits for the next piece; an echo is caught before anything is said.
        var e = EchoGate(earlier: ["Okay. Do you use any apps a lot?"], on: true)
        check(e.pass("Okay.") == [], "a one-word opener is held")
        check(e.pass("Do you use any apps a lot?") == nil, "opener plus a repeated question is an echo")
        e = EchoGate(earlier: ["Okay. Do you use any apps a lot?"], on: true)
        check(e.pass("Okay.") == [] && e.pass("Do you like cricket?") == ["Okay.", "Do you like cricket?"], "held opener goes out with a new line")
        check(e.pass("Who's your favourite player?") == ["Who's your favourite player?"], "after that, pieces pass straight through")
        e = EchoGate(earlier: ["What's your favourite type of cake?"], on: true)
        check(e.pass("That's great!") == [] && e.pass("What's your favourite type of cake?") == nil, "a repeat behind a new opener is an echo")
        e = EchoGate(earlier: [], on: true)
        check(e.pass("Sure!") == [] && e.finish() == ["Sure!"], "a reply that was only a short opener is still said")
        e = EchoGate(earlier: ["Okay. Do you use any apps a lot?"], on: false)
        check(e.pass("Do you use any apps a lot?") == ["Do you use any apps a lot?"], "off on the second try")

        // Long-call summary: questions asked and what the learner told her, in plain lines.
        let log: [(learner: String, reply: String)] = [
            ("I study computer science in Pune.", "Nice! What's your favourite subject?"),
            ("Yes.", "Okay! Do you like cricket?"),
            ("My exams are next month and I'm nervous.", "That's normal. Which exam worries you most?"),
        ]
        let s = ChatVariety.summary(of: log) ?? ""
        check(s.hasPrefix("For reference") && s.contains("computer science") && s.contains("cricket"), "summary: \(s)")
        check(!s.contains("Yes"), "summary skips one-word answers")
        check(ChatVariety.summary(of: []) == nil, "no summary of nothing")

        // A check that ran fewer cases than it has (an emptied list, a skipped block) fails.
        print("\(checks) checks")
        if checks < minChecks { print("FAIL: only \(checks) checks ran, expected at least \(minChecks)"); exit(1) }
        print(failures == 0 ? "variety checks passed" : "\(failures) variety checks failed")
        exit(failures == 0 ? 0 : 1)
    }
}
