// Checks "slow down" / "speak faster" matching (SpeakingSpeed.request), "say that again" / "I don't understand"
// (repeatAsk, notUnderstood, lost) and the speed steps.
// Run: scripts/check_speed.sh
import Foundation

@main
struct CheckSpeed {
    static var failures = 0, checks = 0
    static let minChecks = 224  // the cases this file has today; raise it when adding some
    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    static func main() {
        let slower = ["slow down", "Slow down please.", "please slow down", "can you slow down", "speak slowly",
                      "speak slower", "slower please", "Slower, please!", "too fast", "you're too fast",
                      "You are speaking too fast.", "that's too fast for me", "dheere", "dheere bolo", "thoda dheere bolo",
                      "Can you speak slower?", "could you please talk a bit slower", "a little slower",
                      "speak more slowly", "more slowly please", "not so fast", "don't talk so fast", "slow it down",
                      "Maya, slow down.", "a bit slower Maya", "you are talking too fast I can't follow",
                      "say it slowly", "go slower", "hey can you speak a little slowly"]
        for t in slower {
            check(SpeakingSpeed.request(t, name: "Maya")?.change == .slower, "slower: \(t)")
        }
        let faster = ["speak faster", "a bit faster", "you can go faster", "faster please", "can you speak faster",
                      "talk a little faster", "speed up", "you can speed up a bit", "speak a bit quicker", "jaldi bolo",
                      "tez bolo", "you're speaking too slowly", "go faster please", "please speak more quickly"]
        for t in faster {
            check(SpeakingSpeed.request(t, name: "Maya")?.change == .faster, "faster: \(t)")
        }
        // Ordinary uses: no command.
        let none = ["the car was slow", "I like fast food", "I speak slowly", "my brother talks too fast",
                    "I want to go faster in my career", "the economy will slow down", "I need to slow down at work",
                    "the car was too fast", "this bus is faster than the train", "people speak fast in Mumbai",
                    "she runs faster than me", "I'm a slow learner", "time goes fast", "fast", "slow",
                    "breakfast was quick", "main dheere dheere seekh raha hoon", "my internet is slow today",
                    "I can speak faster now", "we should go fast", "you're too slow", "I drove slowly",
                    "he says it slowly", "it was a slow day", "I go there fast", "that was quick"]
        for t in none {
            check(SpeakingSpeed.request(t, name: "Maya") == nil, "no command: \(t)")
        }
        // A real question as well: the speed changes and the brain still answers.
        check(SpeakingSpeed.request("Slow down. What is your favourite food?")?.alsoAsks == true, "question after")
        check(SpeakingSpeed.request("can you speak slower and tell me about cricket")?.alsoAsks == true, "tell me")
        check(SpeakingSpeed.request("speak a bit faster, do you like movies?")?.alsoAsks == true, "yes/no question")
        for t in ["can you speak slower", "slow down please Maya", "you're speaking too fast I can't follow you",
                  "slower please", "dheere bolo"] {
            check(SpeakingSpeed.request(t, name: "Maya")?.alsoAsks == false, "only a command: \(t)")
        }

        // "Sorry?" / "Say that again?": her last line again, a step slower, no brain (repeatAsk).
        let again = ["Sorry?", "What?", "Sorry, what?", "Pardon?", "Pardon me?", "I beg your pardon?", "Can you repeat?",
                     "Could you repeat that please?", "Can you please repeat the question?", "repeat please",
                     "I didn't catch that, Maya.", "Say that again?", "Can you say it again?", "Come again?", "Excuse me?",
                     "Excuse me, what?", "Huh?", "dobara bolo", "phir se bolo", "Maya, can you repeat that?",
                     "Sorry, I didn't hear you.", "I didn't hear that", "What did you say?", "What was that?",
                     "Sorry, say again?", "I couldn't hear you, sorry.", "kya bola"]
        for t in again {
            check(SpeakingSpeed.repeatAsk(t, name: "Maya"), "repeat request: \(t)")
            check(!SpeakingSpeed.notUnderstood(t, name: "Maya"), "a repeat request isn't 'didn't understand': \(t)")
        }
        // "I don't understand": the brain says it again simpler and a step slower (notUnderstood).
        let lost = ["I don't understand.", "Sorry, I didn't understand.", "I didn't understand that",
                    "I didn't get that.", "Sorry, I didn't get you.", "What do you mean?", "What does that mean?",
                    "What do you mean by that?", "Um, I don't get it.", "samajh nahi aaya",
                    "Sorry ma'am, I didn't understand what you said.", "It's too difficult.", "Can you say it simply?",
                    "I didn\u{2019}t understand", "Simpler please.", "Say it simpler, Maya."]
        for t in lost {
            check(SpeakingSpeed.notUnderstood(t, name: "Maya"), "not understood: \(t)")
            check(!SpeakingSpeed.repeatAsk(t, name: "Maya"), "'didn't understand' isn't a repeat request: \(t)")
        }
        let understood = ["I don't understand physics.", "I didn't understand the movie's ending",
                          "What is your name?", "What time is it?", "Sorry I'm late.", "Sorry.", "sorry",
                          "Sorry, my mistake.", "I didn't get the job.", "I didn't get time to cook",
                          "Can you repeat after me?", "I repeat the same mistakes", "Say hello to your mother",
                          "Can you say something about cricket?", "What do you mean by success?",
                          "Pardon my English.", "I missed you", "I don't get why people do that",
                          "What a day!", "Come here.", "I said it again and again", "I understand.",
                          "I don't understand why my boss shouts at me every day", "Excuse me, where is the station?",
                          "Yes, I understand you.", "I didn't hear the alarm this morning", "What about you?",
                          "It's too difficult to find a job in Pune", "I didn't catch the bus",
                          // Look-alikes of a repeat request: the brain answers them.
                          "Say it again in past tense.", "I didn't hear about that news.", "I repeat the class",
                          "What did you say to your boss?", "What was that movie called?", "Come again tomorrow.",
                          "Can you say it again in a question?", "I didn't hear from him for a week", "kya baat hai"]
        for t in understood {
            check(!SpeakingSpeed.notUnderstood(t, name: "Maya") && !SpeakingSpeed.repeatAsk(t, name: "Maya"),
                  "an ordinary turn: \(t)")
        }
        // What each gets: a first repeat request replays her line (no brain); a second in a row, no line to
        // replay, or not understanding goes to the brain's simpler line; anything else is an ordinary turn.
        check(SpeakingSpeed.lost("Pardon?", afterReplay: false, canReplay: true) == .replay, "first repeat: replay")
        check(SpeakingSpeed.lost("Say that again?", afterReplay: true, canReplay: true) == .simpler, "second repeat in a row: brain")
        check(SpeakingSpeed.lost("Sorry?", afterReplay: false, canReplay: false) == .simpler, "nothing to replay: brain")
        check(SpeakingSpeed.lost("I don't understand.", afterReplay: false, canReplay: true) == .simpler, "not understood: brain")
        check(SpeakingSpeed.lost("What do you mean?", afterReplay: true, canReplay: true) == .simpler, "not understood after a replay: brain")
        check(SpeakingSpeed.lost("Say it again in past tense.", afterReplay: false, canReplay: true) == nil, "look-alike: ordinary")
        check(SpeakingSpeed.lost("I like cricket.", afterReplay: true, canReplay: true) == nil, "an answer after a replay: ordinary")
        // The line replayed: the words heard, without a barge-in's "…"; nothing to say gives nil.
        check(SpeakingSpeed.replayable("What do you do on weekends?") == "What do you do on weekends?", "whole line replayed")
        check(SpeakingSpeed.replayable("So tell me about your…") == "So tell me about your", "cut line loses its ellipsis")
        check(SpeakingSpeed.replayable("") == nil && SpeakingSpeed.replayable(" … ") == nil, "nothing to replay")
        // A speed request is never also read as "didn't understand".
        for t in slower + faster where SpeakingSpeed.notUnderstood(t, name: "Maya") || SpeakingSpeed.repeatAsk(t, name: "Maya") {
            check(false, "speed line read as not understood: \(t)")
        }

        // Steps and Kokoro values.
        check(SpeakingSpeed.normal.stepped(.slower) == .slower && SpeakingSpeed.normal.stepped(.faster) == .faster, "steps")
        check(SpeakingSpeed.slower.stepped(.slower) == nil && SpeakingSpeed.faster.stepped(.faster) == nil, "ends")
        check(abs(SpeakingSpeed.normal.voiceSpeed(a1: false) - 0.95) < 0.001 && abs(SpeakingSpeed.normal.voiceSpeed(a1: true) - 0.85) < 0.001,
              "normal is 0.95, A1 0.85 (unchanged)")
        check(SpeakingSpeed.allCases.allSatisfy { $0.voiceSpeed(a1: true) < $0.voiceSpeed(a1: false) }, "A1 always slower")
        check(SpeakingSpeed.allCases.allSatisfy { (0.75...1.1).contains($0.voiceSpeed(a1: true)) && (0.75...1.1).contains($0.voiceSpeed(a1: false)) },
              "within Kokoro's natural range")
        let d = UserDefaults(suiteName: "check_speed")!
        d.removePersistentDomain(forName: "check_speed")
        check(SpeakingSpeed.current(d) == .normal, "default Normal")
        d.set("slower", forKey: SpeakingSpeed.key)
        check(SpeakingSpeed.current(d) == .slower, "stored setting read back")
        d.removePersistentDomain(forName: "check_speed")

        // n-best for intent turns (Intent.swift): an alternative counts only for a short turn.
        let speed = { (s: String) in SpeakingSpeed.request(s) != nil }
        check(Intent.pick("Says.", alternatives: ["Slower."], when: speed), "misheard 'slower' found in the alternatives")
        check(Intent.choose("Says.", alternatives: ["Slower."], where: speed) == "Slower.", "the alternative is what acts")
        check(!Intent.pick("Says it like you mean it and talk about it more", alternatives: ["Slower."], when: speed),
              "a long turn never uses an alternative")
        check(!Intent.pick("Says.", alternatives: [], when: speed), "no alternatives, no command")
        let notHeard = { (s: String) in SpeakingSpeed.notUnderstood(s) }
        check(Intent.pick("I don't understanding.", alternatives: ["I don't understand."], when: notHeard), "didn't understand via an alternative")
        check(!Intent.pick("I'm a software engineer.", alternatives: ["I'm a software engineer"], when: notHeard), "an answer stays an answer")

        // A check that ran fewer cases than it has (an emptied list, a skipped block) fails.
        print("\(checks) checks")
        if checks < minChecks { print("FAIL: only \(checks) checks ran, expected at least \(minChecks)"); exit(1) }
        print(failures == 0 ? "speed checks passed" : "\(failures) speed check(s) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
