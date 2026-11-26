import Foundation

/// A lesson is a normal call with a different seed: a short roleplay with 3-4 goals, a fixed first
/// line and a fixed closing line. The lessons are data (Lessons/lessons.json); code owns the plan
/// (timer, goals, closing line), the model only plays the role. Research notes:
/// lessons_implementation.md, lesson_catalog.md.
enum Level: String, Codable, CaseIterable, Identifiable {
    case a1 = "A1", a2 = "A2", b1 = "B1", b2 = "B2"
    var id: String { rawValue }
}

/// "What are you practising for?" (Welcome sheet, Settings > Listening). It picks the lesson order and
/// her greeting. Stored in progress.json as a raw string, so an unknown value from a newer build can't
/// break decoding. Here, not in Progress.swift, because the lesson order and lines in this file use it
/// and check_variety / hints_check compile this file without Progress.swift.
enum LearnerGoal: String, CaseIterable, Identifiable {
    case jobInterview, admissionInterview, exam, workCalls, everyday, fun
    var id: String { rawValue }

    /// Welcome buttons and the Settings picker.
    var title: String {
        switch self {
        case .jobInterview: "A job interview"
        case .admissionInterview: "A college or visa interview"
        case .exam: "An exam like IELTS"
        case .workCalls: "Work calls and meetings"
        case .everyday: "Everyday English"
        case .fun: "Just for fun"
        }
    }

    /// The value in the Settings row.
    var short: String {
        switch self {
        case .jobInterview: "Job interview"
        case .admissionInterview: "College or visa"
        case .exam: "Exam"
        case .workCalls: "Work calls"
        case .everyday: "Everyday"
        case .fun: "For fun"
        }
    }

    /// Only these ask "When is it?".
    var hasDate: Bool { self == .jobInterview || self == .admissionInterview || self == .exam }

    /// The word in the date lines: "Your {event} is in three days."
    var event: String? {
        switch self {
        case .jobInterview, .admissionInterview: "interview"
        case .exam: "exam"
        default: nil
        }
    }

    var isInterview: Bool { self == .jobInterview || self == .admissionInterview }

    /// One sentence for every brain's free-talk instructions (goal_carryover.md). nil: free talk stays neutral.
    var brainNote: String? {
        switch self {
        case .jobInterview: "They're preparing for a job interview; help them practise it whenever they like."
        case .admissionInterview: "They're preparing for a college interview; help them practise it whenever they like."
        case .exam: "They're preparing for an English speaking exam; help them practise it whenever they like."
        case .workCalls: "They want to speak well on work calls."
        case .everyday, .fun: nil
        }
    }

    /// Lessons offered first, in this order. Each key is a lesson id or a category. The rest of the
    /// catalogue follows in its default order.
    var firsts: [String] {
        switch self {
        case .jobInterview: ["Work and career", "Fix common mistakes"]
        case .admissionInterview: ["b1-tell-me-about-yourself", "b1-ielts-part1", "b2-hr-round", "a2-airport-checkin"]
        case .exam: ["Exams", "Social"]
        case .workCalls: ["b1-office-english", "b1-booking-phone", "b1-complaint", "Work and career"]
        case .everyday: ["Everyday", "Social"]
        case .fun: ["Social", "Everyday"]
        }
    }
}

struct Lesson: Codable, Identifiable, Hashable {
    let id: String            // never reused or renamed: progress is keyed by it
    let rev: Int              // bumped when the content changes enough that old results don't compare
    let title: String
    let summary: String       // what you practise, one line
    let category: String
    let level: Level
    let minutes: Int
    let aliases: [String]?    // what a learner may call it ("hr round", "cue card"), for spoken requests
    let role: Role
    let card: [String]?       // a cue card shown on screen (IELTS Part 2): the task, then its points
    let phrases: [Phrase]
    let goals: [Goal]
    let opener: String        // her first line; {name} becomes the character's name
    let closer: String        // her line once the lesson is complete
    let tip: String?          // one line for the recap (how to shape an answer), optional
    let completion: Completion
    /// Her authored questions for the scene (lessons.json schema 2, optional; nil in a schema 1 file).
    var questions: [BankQuestion]?

    /// Interview and exam practice: she gives the learner more time to think (TurnPacing).
    var highStakes: Bool { category == "Work and career" || category == "Exams" }
    /// Job interview practice, offered before everything else (interview_first_plan.md).
    var isInterview: Bool { category == "Work and career" }
    /// Interview and IELTS lessons: the recap notes answer length (SpeechHabits.note).
    var coachesLength: Bool { isInterview || id.contains("ielts") }

    /// Her line when a call turns into this lesson: who plays whom, from the role ("Great, I'll be the
    /// barista at a small cafe, and you're the customer."), unless the lesson has its own.
    var bridge: String { bridge(great: true) }

    /// `great: false` when nobody said yes (an automatic start, a menu pick, a call from the recap):
    /// the same line without "Great, ".
    func bridge(great: Bool) -> String {
        func the(_ who: String) -> String {
            for a in ["a ", "an "] where who.hasPrefix(a) { return "the " + who.dropFirst(a.count) }
            return who
        }
        let line = role.bridge ?? "Great, I'll be \(the(role.character)), and you're \(the(role.learner))."
        guard !great, line.hasPrefix("Great, ") else { return line }
        let rest = line.dropFirst("Great, ".count)
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }

    /// Whole minutes left, rounded up (for "About 2 min left"); nil once the time is up.
    func minutesLeft(elapsed: Double) -> Int? {
        let left = Double(minutes * 60) - elapsed
        return left > 0 ? Int((left / 60).rounded(.up)) : nil
    }

    /// What the lesson still needs once its time is up ("Talk 20 s more", "1 goal left").
    func missing(elapsed: Double, spoken: Double, goalsMet: Int) -> String? {
        guard elapsed >= Double(minutes * 60) else { return nil }
        let speakLeft = Double(completion.speakSeconds) - spoken
        if speakLeft > 0 { return "Talk \(Int(speakLeft.rounded(.up))) s more" }
        let goalsLeft = completion.goals - goalsMet
        if goalsLeft > 0 { return goalsLeft == 1 ? "1 goal left" : "\(goalsLeft) goals left" }
        return nil
    }

    struct Role: Codable, Hashable {
        let character: String  // who she plays: "a barista at a small cafe"
        let learner: String    // who the learner plays: "a customer"
        let scene: String      // one plain sentence, no quotes
        let direction: String? // an extra plain instruction for this scene, if it needs one
        let bridge: String?    // her line when the call switches to this lesson, when the role doesn't read well
    }
    struct Phrase: Codable, Hashable { let text: String; let hint: String? }
    struct Goal: Codable, Hashable, Identifiable {
        let id: String
        let text: String       // learner-facing: "Ask the price"; {name} becomes the character's name
        let hint: String       // learner-facing sample: "Try: How much is it?"
        let keywords: [[String]]  // any group whose phrases all appear = done
        let judge: Bool        // also ask Apple's model when no keyword group matched
    }
    /// One authored question for the scene (ai_once_replay_as_code.md R2): her question, a simpler way to ask it
    /// (said for "I don't understand"), two hints the learner could say (full sentences, first person, at most
    /// 10 words) and the goal it leads to, with keywords in the goals' format. The owner writes or approves each
    /// one; scripts/make_bank.py only drafts them, and nothing generated is committed.
    struct BankQuestion: Codable, Hashable {
        let question: String
        let simpler: String
        let hints: [String]
        let goal: String
        let keywords: [[String]]
    }

    /// The bank question her line asks, if any: one of its questions is `ChatVariety.sameQuestion` as it.
    func bankQuestion(for herLine: String) -> BankQuestion? {
        guard let bank = questions, !bank.isEmpty else { return nil }
        let asked = ChatVariety.questions(in: herLine)
        return bank.first { q in asked.contains { ChatVariety.sameQuestion($0, q.question) } }
    }

    /// The goals with the bank's keywords joined to their own lists (ai_once_replay_as_code.md R2), so an answer to a
    /// bank question ticks its goal by keyword and the model's goal check runs less. No bank: the goals as they are.
    var bankGoals: [Goal] {
        guard let bank = questions, !bank.isEmpty else { return goals }
        return goals.map { g in
            var keywords = g.keywords
            for group in bank.filter({ $0.goal == g.id }).flatMap(\.keywords) where !keywords.contains(group) { keywords.append(group) }
            return Goal(id: g.id, text: g.text, hint: g.hint, keywords: keywords, judge: g.judge)
        }
    }

    /// The lesson brain's note when the bank has a question she hasn't asked yet (`asked`: her questions so far,
    /// ChatVariety.asked): one for a goal not met yet first, else any unasked one. Nil with no bank or when she has
    /// asked them all. One sentence naming the new question only (CLAUDE.md: notes never name the old one).
    func askNext(asked: [String], met: Set<String> = []) -> String? {
        let open = (questions ?? []).filter { q in !asked.contains { ChatVariety.sameQuestion($0, q.question) } }
        guard let q = open.first(where: { !met.contains($0.goal) }) ?? open.first else { return nil }
        return "For reference, ask next: \(q.question)"
    }

    /// What's wrong with this lesson's question bank, a line each; empty when it's fine or there is none.
    /// scripts/check_lessons.swift requires it empty for every lesson in the bundled file, and checks each
    /// line with Brain.unsafe there (Lesson.swift is built without Brain.swift in some checks).
    func bankProblems() -> [String] {
        let bank = questions ?? []
        var out: [String] = []
        func words(_ s: String) -> Int { s.split(separator: " ").count }
        for (i, q) in bank.enumerated() {
            let tag = "\(id) question \(i + 1)"
            let spoken = [q.question, q.simpler] + q.hints
            if !q.question.hasSuffix("?") { out.append("\(tag): not a question") }
            if q.simpler.isEmpty || words(q.simpler) >= words(q.question) { out.append("\(tag): the simpler line isn't shorter") }
            if q.hints.count != 2 { out.append("\(tag): \(q.hints.count) hints, not 2") }
            for h in q.hints where !(1...10).contains(words(h)) || !Self.firstPerson(h) {
                out.append("\(tag): a hint isn't a first-person line of 1-10 words: \(h)")
            }
            if spoken.contains(where: { $0.contains(where: { "\"()[]*{}".contains($0) }) }) {
                out.append("\(tag): a quote or bracket")
            }
            if bank.prefix(i).contains(where: { ChatVariety.sameQuestion($0.question, q.question) }) { out.append("\(tag): asks an earlier question again") }
            guard let goal = goals.first(where: { $0.id == q.goal }) else { out.append("\(tag): no goal \(q.goal)"); continue }
            let probe = Goal(id: goal.id, text: goal.text, hint: goal.hint, keywords: q.keywords, judge: false)
            if q.keywords.isEmpty || q.keywords.contains(where: \.isEmpty)
                || !q.hints.contains(where: { !Self.goalsMet(by: $0, in: [probe]).isEmpty }) {
                out.append("\(tag): its keywords don't match either hint")
            }
        }
        return out
    }

    /// A line the learner says about themselves ("I work in a bank.", "My name is ...").
    static func firstPerson(_ line: String) -> Bool {
        let words = " " + line.lowercased().replacingOccurrences(of: "’", with: "'")
            .map { $0.isLetter || $0 == "'" ? $0 : " " }.split(separator: " ").joined(separator: " ") + " "
        return words.contains(#/ (i|i'm|i've|i'd|i'll|my|me|mine|we|we're|our) /#)
    }

    struct Completion: Codable, Hashable {
        let speakSeconds: Int  // the learner's own speech needed (voice detection seconds)
        let goals: Int         // goals needed for "completed" (most of them)
    }

    /// Opener, closer and goal texts may name the character, who the learner can swap.
    static func named(_ text: String, _ name: String) -> String { text.replacingOccurrences(of: "{name}", with: name) }

    // MARK: - Goals by keyword

    /// Lowercase words with punctuation gone, so "What's the Wi-Fi password?" and "whats the wifi
    /// password" compare equal. Apostrophes are dropped (i'm -> im), hyphens split words, and a few
    /// words the recogniser spells several ways are joined.
    static func normalized(_ text: String) -> [String] {
        var t = text.lowercased().replacingOccurrences(of: "’", with: "'")
        t = String(t.unicodeScalars.map { s -> Character in
            if s == "'" { return "\u{0}" }
            return CharacterSet.alphanumerics.contains(s) ? Character(s) : " "
        }).replacingOccurrences(of: "\u{0}", with: "")
        t = " " + t.split(separator: " ").joined(separator: " ") + " "
        for (from, to) in [(" wi fi ", " wifi "), (" check in ", " checkin "), (" e mail ", " email "),
                           (" ok ", " okay "), (" o k ", " okay ")] {
            t = t.replacingOccurrences(of: from, with: to)
        }
        return t.split(separator: " ").map(String.init)
    }

    /// `phrase` appears in `words` as whole words; its last word, if 4+ letters, may be the start of a
    /// longer one ("price" matches "prices", "how much" matches "how muchs"; "tea" doesn't match "team").
    static func contains(_ words: [String], phrase: [String]) -> Bool {
        guard !phrase.isEmpty, words.count >= phrase.count else { return false }
        for start in 0...(words.count - phrase.count) {
            var ok = true
            for (i, p) in phrase.enumerated() {
                let w = words[start + i]
                if i == phrase.count - 1 && p.count >= 4 ? !w.hasPrefix(p) : w != p { ok = false; break }
            }
            if ok { return true }
        }
        return false
    }

    /// Goals (ids) a learner line meets by keywords.
    static func goalsMet(by text: String, in goals: [Goal]) -> Set<String> {
        let words = normalized(text)
        var met = Set<String>()
        for goal in goals where goal.keywords.contains(where: { group in
            !group.isEmpty && group.allSatisfy { contains(words, phrase: normalized($0)) }
        }) {
            met.insert(goal.id)
        }
        return met
    }

    /// Small words that can't show a goal on their own: evidence needs two words beyond these.
    private static let evidenceFillers: Set<String> = [
        "i", "im", "you", "youre", "it", "its", "a", "an", "the", "is", "are", "am", "was", "be", "to", "of", "and",
        "or", "in", "on", "at", "that", "this", "so", "yes", "yeah", "no", "do", "me", "my", "your", "we", "oh",
        "um", "uh", "okay", "well", "like",
    ]

    /// The model's words for a goal really are the learner's (small_model_code_does_the_work.md 3.2): `evidence`,
    /// normalised, appears as a run of whole words in `line`, with at least two words that aren't fillers.
    static func verified(evidence: String, line: String) -> Bool {
        let said = normalized(evidence), words = normalized(line)
        guard said.filter({ !evidenceFillers.contains($0) }).count >= 2, words.count >= said.count else { return false }
        return (0...(words.count - said.count)).contains { Array(words[$0..<$0 + said.count]) == said }
    }

    /// The goal check's claims (id plus the learner's exact words) that tick: a real open goal id, and
    /// evidence that `verified` finds in the learner's line. A model "yes" alone never ticks a goal.
    static func verifiedGoals(_ claims: [(id: String, evidence: String)], open ids: Set<String>, line: String) -> Set<String> {
        var done = Set<String>()
        for claim in claims where ids.contains(claim.id) && verified(evidence: claim.evidence, line: line) {
            done.insert(claim.id)
        }
        return done
    }

    // MARK: - Completion

    /// Completed = the time is up (or every goal is done early), the learner spoke enough of it
    /// themselves, and most goals are met. Otherwise it's "Practised", never "failed".
    static func isComplete(elapsed: Double, minutes: Int, spoken: Double, completion: Completion,
                           goalsMet: Int, goalsTotal: Int) -> Bool {
        let timeUp = elapsed >= Double(minutes * 60) || (goalsTotal > 0 && goalsMet >= goalsTotal)
        return timeUp && spoken >= Double(completion.speakSeconds) && goalsMet >= min(completion.goals, goalsTotal)
    }

    /// 0-1 for the in-call ring: as far as the slower of time and own speaking.
    static func ringProgress(elapsed: Double, minutes: Int, spoken: Double, speakSeconds: Int) -> Double {
        let time = elapsed / Double(max(minutes * 60, 1))
        let speech = spoken / Double(max(speakSeconds, 1))
        return max(0, min(1, min(time, speech)))
    }

    func isComplete(elapsed: Double, spoken: Double, goalsMet: Int) -> Bool {
        Self.isComplete(elapsed: elapsed, minutes: minutes, spoken: spoken, completion: completion,
                        goalsMet: goalsMet, goalsTotal: goals.count)
    }
}

extension Lesson {
    /// Lessons about English for global calls: only these flag valid Indian English (SayBetter.globalRules).
    static let globalCalls: Set<String> = ["b1-office-english"]
}

/// One "say it better" pair for the recap: the clause that changed, not the whole line
/// (recap_feedback_quality.md P1).
struct SayBetter: Hashable {
    let said: String
    let better: String
    /// Valid Indian English, shown only in the global-calls lesson as what to say on a global call.
    var global = false
    /// The learner's whole line the clause came from ("" = `said` is the whole line), for the transcript.
    var full = ""
    var line: String { full.isEmpty ? said : full }

    /// One word of a line: its key (lowercase, curly apostrophe made straight), where it is, which
    /// clause it's in (clauses end at , . ? ! ; before a space), and where it ends with its . ? !.
    struct Token {
        let key: String
        let range: Range<String.Index>
        let clause: Int
        let end: String.Index
    }

    static func tokens(_ text: String) -> [Token] {
        var out: [Token] = []
        var clause = 0
        var i = text.startIndex
        while i < text.endIndex {
            guard !text[i].isWhitespace else { i = text.index(after: i); continue }
            var j = i
            while j < text.endIndex && !text[j].isWhitespace { j = text.index(after: j) }
            let run = text[i..<j]
            if let first = run.firstIndex(where: { $0.isLetter || $0.isNumber }),
               let last = run.lastIndex(where: { $0.isLetter || $0.isNumber }) {
                let core = first..<text.index(after: last)
                var end = core.upperBound
                while end < j, ".?!\"”')".contains(text[end]) { end = text.index(after: end) }
                let key = text[core].lowercased().replacingOccurrences(of: "’", with: "'")
                out.append(Token(key: key, range: core, clause: clause, end: end))
                if run[core.upperBound...].contains(where: { ",.?!;".contains($0) }) { clause += 1 }
            } else if run.contains(where: { ",.?!;".contains($0) }) {
                clause += 1
            }
            i = j
        }
        return out
    }

    /// Word pairs (index in a, index in b) of the longest common subsequence, in order.
    static func common(_ a: [String], _ b: [String]) -> [(Int, Int)] {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        var t = [[Int]](repeating: [Int](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                t[i][j] = a[i] == b[j] ? t[i + 1][j + 1] + 1 : max(t[i + 1][j], t[i][j + 1])
            }
        }
        var out: [(Int, Int)] = []
        var i = 0, j = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] { out.append((i, j)); i += 1; j += 1 } else if t[i + 1][j] >= t[i][j + 1] { i += 1 } else { j += 1 }
        }
        return out
    }

    /// The words taken out of `said` and the words new in `better` (word-level, ignoring case and
    /// punctuation), as ranges of the two strings: what the card strikes through and highlights.
    static func changes(said: String, better: String) -> (removed: [Range<String.Index>], added: [Range<String.Index>]) {
        let a = tokens(said), b = tokens(better)
        let m = common(a.map(\.key), b.map(\.key))
        let inA = Set(m.map { $0.0 }), inB = Set(m.map { $0.1 })
        return (a.indices.filter { !inA.contains($0) }.map { a[$0].range },
                b.indices.filter { !inB.contains($0) }.map { b[$0].range })
    }

    /// The new words of a pair, for VoiceOver ("Changed: built.") and the checks.
    static func added(said: String, better: String) -> [String] {
        changes(said: said, better: better).added.map { String(better[$0]) }
    }

    /// The smallest run of clauses that holds every change, in both lines; nil when nothing but
    /// punctuation or case changed.
    static func clause(said: String, better: String) -> (said: String, better: String)? {
        trimmed(said: said, better: better, each: false).first
    }

    /// One trimmed pair per changed clause (a line with two separate changes gives two, judged on
    /// their own), or the one run of clauses that holds every change (`each: false`). A run under 4
    /// words takes in the clause before it (or after it); a leading and/so/but goes.
    static func trimmed(said: String, better: String, each: Bool) -> [(said: String, better: String)] {
        let a = tokens(said), b = tokens(better)
        guard !a.isEmpty, !b.isEmpty else { return [] }
        let m = common(a.map(\.key), b.map(\.key))
        var partnerA = [Int?](repeating: nil, count: a.count), partnerB = [Int?](repeating: nil, count: b.count)
        for (i, j) in m { partnerA[i] = j; partnerB[j] = i }
        var changed = Set(a.indices.filter { partnerA[$0] == nil }.map { a[$0].clause })
        for j in b.indices where partnerB[j] == nil {
            // A new word belongs to the clause of the matched word before it (else the one after).
            if let p = (0..<j).reversed().first(where: { partnerB[$0] != nil }) { changed.insert(a[partnerB[p]!].clause) }
            else if let n = (j..<b.count).first(where: { partnerB[$0] != nil }) { changed.insert(a[partnerB[n]!].clause) }
            else { changed.insert(0) }
        }
        guard let lo = changed.min(), let hi = changed.max() else { return [] }
        let runs = each ? changed.sorted().map { ($0, $0) } : [(lo, hi)]
        let lastClause = a.last!.clause
        return runs.compactMap { run in
            var (lo, hi) = run
            func count() -> Int { a.filter { (lo...hi).contains($0.clause) }.count }
            while count() < 4 && (lo > 0 || hi < lastClause) {
                if lo > 0 { lo -= 1 } else { hi += 1 }
            }
            guard let s0 = a.firstIndex(where: { $0.clause >= lo }), let s1 = a.lastIndex(where: { $0.clause <= hi }), s0 <= s1 else { return nil }
            let b0 = (0..<s0).reversed().first(where: { partnerA[$0] != nil }).map { partnerA[$0]! + 1 } ?? 0
            let b1 = (s1 + 1..<a.count).first(where: { partnerA[$0] != nil }).map { partnerA[$0]! - 1 } ?? b.count - 1
            guard b0 <= b1 else { return nil }
            let x = tidy(String(said[a[s0].range.lowerBound..<a[s1].end]))
            let y = tidy(String(better[b[b0].range.lowerBound..<b[b1].end]))
            return x.isEmpty || y.isEmpty ? nil : (x, y)
        }
    }

    /// A trimmed clause as a sentence: no leading and/so/but, a capital first letter.
    static func tidy(_ text: String) -> String {
        var t = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,;"))
        t = t.replacing(/^(?i:and|so|but)\s+/, with: "")
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// Words changed between two lines (word-level edit distance, ignoring case and punctuation).
    static func distance(_ a: String, _ b: String) -> Int { distance(Lesson.normalized(a), Lesson.normalized(b)) }

    static func distance(_ x: [String], _ y: [String]) -> Int {
        guard !x.isEmpty else { return y.count }
        guard !y.isEmpty else { return x.count }
        var row = Array(0...y.count)
        for i in 1...x.count {
            var prev = row[0]
            row[0] = i
            for j in 1...y.count {
                let cur = row[j]
                row[j] = x[i - 1] == y[j - 1] ? prev : min(prev, row[j], row[j - 1]) + 1
                prev = cur
            }
        }
        return row[y.count]
    }

    /// The words as the learner meant them: contractions and casual forms spelled out (gonna, wanna,
    /// yeah), fillers (um, uh) and words that only add politeness or tone left out. Two lines with the
    /// same plain words differ only in style, punctuation or recognition noise.
    static func plain(_ text: String) -> [String] {
        var t = " " + text.lowercased().replacingOccurrences(of: "’", with: "'") + " "
        for (from, to) in [("can't", "can not"), ("cannot", "can not"), ("won't", "will not"), ("n't", " not"),
                           ("'m ", " am "), ("'re ", " are "), ("'ve ", " have "), ("'ll ", " will "), ("'d ", " would "),
                           ("'s been", " has been"), ("'s got", " has got"), ("it's", "it is"), ("that's", "that is"), ("what's", "what is"), ("there's", "there is"),
                           ("he's", "he is"), ("she's", "she is"), ("here's", "here is"), ("where's", "where is"),
                           ("who's", "who is"), ("how's", "how is"), ("let's", "let us")] {
            t = t.replacingOccurrences(of: from, with: to)
        }
        let casual = ["gonna": ["going", "to"], "wanna": ["want", "to"], "gotta": ["got", "to"], "yeah": ["yes"],
                      "yep": ["yes"], "ya": ["yes"]]
        let skip: Set<String> = ["um", "umm", "uh", "uhh", "uhm", "er", "erm", "hmm", "mm", "ah", "oh", "well", "so",
                                 "basically", "actually", "just", "really", "please", "kindly", "thanks", "thank"]
        return Lesson.normalized(t).flatMap { casual[$0] ?? [$0] }.filter { !skip.contains($0) }
    }

    /// A real fix: it changes what the learner said beyond style, punctuation and fillers, and it isn't
    /// a rewrite (at most 4 words changed, or half the line if it is long).
    static func isFix(said: String, better: String) -> Bool {
        let a = plain(said), b = plain(better)
        guard !b.isEmpty, a != b else { return false }
        return distance(a, b) <= max(4, a.count / 2)
    }

    /// A model's edit that keeps the learner's meaning: it doesn't add or drop a negation, it doesn't
    /// only add words (three -> three o'clock), and every word it takes out comes back in another form
    /// (taste -> tastes, go -> went) or as its usual fix (borrow -> lend); small grammar words aside.
    /// Small models "fix" by deleting or swapping words (didn't ordered -> ordered, since morning ->
    /// since dawn, I did my B.Tech -> I completed my B.Tech).
    static func keepsMeaning(from line: String, to fixed: String) -> Bool {
        let a = plain(line), b = plain(fixed)
        let negations: Set<String> = ["not", "no", "never", "nothing", "nobody", "none"]
        guard a.filter(negations.contains).count == b.filter(negations.contains).count else { return false }
        func extra(_ x: [String], _ y: [String], grammar: Bool = false) -> [String] {
            var left = y
            return x.filter { word in
                if let i = left.firstIndex(of: word) { left.remove(at: i); return false }
                return grammar || !grammarWords.contains(word)
            }
        }
        let dropped = extra(a, b), added = extra(b, a)
        // Grammar words around pure additions don't make them a fix: 3+ new words with nothing taken out
        // is new content ("... and websites at Google in London since 2019").
        if dropped.isEmpty { return added.isEmpty || (added.count < 3 && distance(a, b) > added.count) }
        // A dropped word may come back as a grammar word that is its usual fix: "am working here since two
        // years" -> "have been working here for two years" (since -> for). Only a pair listed in `otherForms`,
        // not a look-alike spelling: since -> from and here -> there stay rejected.
        let grammarBack = extra(b, a, grammar: true).filter(grammarWords.contains)
        return dropped.allSatisfy { word in
            added.contains { related(word, $0) } || grammarBack.contains { g in otherForms.contains { $0.contains(word) && $0.contains(g) } }
        }
    }

    /// Where a recap line's fix comes from (small_model_code_does_the_work.md 3.1): the code rules only (`rule`:
    /// the model gave no line back for it, or its edit of the ruled line fails keepsMeaning), the rules and the
    /// model agree (`both`: the model copied the ruled line or answered OK), the model only (`model`: no rule
    /// fired), or a disagreement (`conflict`: the model changed a ruled line further and the edit keeps its
    /// meaning, or its edit of a line no rule fixed fails keepsMeaning).
    enum Source: String, CaseIterable { case rule, both, model, conflict }

    /// The source of one line's fix, nil when nothing changed the line. `said` is the learner's line, `ruled`
    /// the code rules' fix (nil when no rule fired), `model` the model's line for what it was shown (the ruled
    /// line, else `said`; nil when it gave none). A model line with the same plain words counts as a copy.
    static func agreement(said: String, ruled: String?, model: String?) -> Source? {
        let shown = ruled ?? said
        guard let model, plain(model) != plain(shown) else { return ruled == nil ? nil : (model == nil ? .rule : .both) }
        if let ruled { return keepsMeaning(from: ruled, to: model) ? .conflict : .rule }
        return keepsMeaning(from: said, to: model) ? .model : .conflict
    }

    /// A fix that brings in something the learner never said: a number or a capitalised name that isn't
    /// in their line, or 3+ new words (grammar words aside) with nothing taken out. Recap pairs with new
    /// facts never show, whatever `isFix` allows on a long line (checks_can_fail.md 5.7).
    static func addsFacts(said: String, better: String) -> Bool {
        let a = plain(said), b = plain(better)
        func extra(_ x: [String], _ y: [String]) -> [String] {
            var left = y
            return x.filter { word in
                if let i = left.firstIndex(of: word) { left.remove(at: i); return false }
                return !grammarWords.contains(word)
            }
        }
        if extra(a, b).isEmpty && extra(b, a).count >= 3 { return true }
        let numbers = Set(said.matches(of: /\d+/).map { String($0.output) })
        if better.matches(of: /\d+/).contains(where: { !numbers.contains(String($0.output)) }) { return true }
        let known = Set(tokens(said).map(\.key))
        let words = tokens(better)
        for (i, t) in words.enumerated() where better[t.range].first?.isUppercase == true && t.key != "i" && !t.key.hasPrefix("i'") {
            let opensSentence = i == 0 || better[words[i - 1].range.upperBound..<words[i - 1].end].contains(where: { ".?!".contains($0) })
            if !opensSentence && !known.contains(t.key) { return true }
        }
        return false
    }

    static let grammarWords: Set<String> = [
        "a", "an", "the", "to", "of", "in", "on", "at", "for", "about", "with", "from", "by", "is", "am", "are", "was",
        "were", "be", "been", "being", "do", "does", "did", "have", "has", "had", "it", "this", "that", "there", "some",
        "any", "more", "most", "very", "too", "also"]

    /// Two forms of one word (order/ordered, people/peoples, mail/email, go/went), or a word and its
    /// usual fix in learner English.
    static func related(_ a: String, _ b: String) -> Bool {
        if a.count >= 3 && b.count >= 3 && (a.prefix(4) == b.prefix(4) || a.contains(b) || b.contains(a)) { return true }
        if wrongPast(a)?.contains(b) == true || wrongPast(b)?.contains(a) == true { return true }
        return (verbForms + otherForms).contains { $0.contains(a) && $0.contains(b) }
    }

    /// A regular past made of an irregular verb ("buyed", "sleeped", "goed", "maked", "runned"): that verb's forms,
    /// so its fix ("bought", "slept") keeps the meaning (a loss found replaying recorded answers, 26 Oct). Only a
    /// verb's base form counts as the stem: "brought" for "buyed" is another verb and stays rejected.
    static func wrongPast(_ word: String) -> [String]? {
        guard word.count >= 4, word.hasSuffix("ed") else { return nil }
        let stem = String(word.dropLast(2))
        var stems = [stem]
        if !stem.hasSuffix("e") { stems.append(stem + "e") }  // maked -> make; not seed -> see
        if let last = stem.last, stem.count >= 3, stem.dropLast().last == last { stems.append(String(stem.dropLast())) }  // runned
        return verbForms.first { stems.contains($0[0]) }
    }

    /// The word forms keepsMeaning reads as the same word (`RecapCache.rulesVersion`).
    static var meaningForms: [[String]] { verbForms + otherForms }

    /// Irregular verbs, base form first.
    private static let verbForms: [[String]] = [
        ["go", "goes", "went", "gone"], ["come", "came"], ["do", "did", "done"], ["see", "saw", "seen"],
        ["eat", "ate", "eaten"], ["take", "took", "taken"], ["give", "gave", "given"], ["get", "got"],
        ["buy", "bought"], ["bring", "brought"], ["think", "thought"], ["teach", "taught"], ["catch", "caught"],
        ["make", "made"], ["say", "said"], ["tell", "told"], ["know", "knew", "known"], ["write", "wrote", "written"],
        ["speak", "spoke", "spoken"], ["run", "ran"], ["begin", "began", "begun"], ["drink", "drank", "drunk"],
        ["sing", "sang", "sung"], ["swim", "swam", "swum"], ["meet", "met"], ["leave", "left"], ["feel", "felt"],
        ["keep", "kept"], ["sleep", "slept"], ["send", "sent"], ["spend", "spent"], ["lose", "lost"],
        ["find", "found"], ["hear", "heard"], ["pay", "paid"], ["sit", "sat"], ["stand", "stood"],
        ["understand", "understood"], ["win", "won"], ["break", "broke", "broken"], ["choose", "chose", "chosen"],
        ["fall", "fell", "fallen"], ["forget", "forgot", "forgotten"], ["wear", "wore", "worn"], ["fly", "flew", "flown"],
        ["drive", "drove", "driven"], ["ride", "rode", "ridden"], ["rise", "rose", "risen"], ["grow", "grew", "grown"],
        ["throw", "threw", "thrown"], ["draw", "drew", "drawn"], ["build", "built"], ["lend", "lent"],
    ]
    private static let otherForms: [[String]] = [
        ["man", "men"], ["woman", "women"], ["child", "children"], ["person", "people"], ["foot", "feet"],
        ["tooth", "teeth"], ["good", "well", "better", "best"], ["bad", "badly", "worse", "worst"],
        ["much", "many"], ["less", "fewer"], ["borrow", "lend", "lent"], ["till", "until"], ["say", "tell", "told"],
        ["see", "watch"], ["make", "do"], ["since", "for"], ["two", "twice", "times"], ["can", "could", "able"],
        ["will", "would"], ["this", "these"], ["that", "those"], ["i", "me", "my"], ["he", "him", "his"],
        ["she", "her"], ["we", "us", "our"], ["they", "them", "their"],
    ]

    /// Keeps real fixes only (see isFix; learners distrust "corrections" of lines that were fine),
    /// each trimmed to the clause that changed (the whole line stays in `full`). Duplicates go, at
    /// most 3 stay. `isWord`: the app's English word list (LessonJudge.isWord); tests pass a set.
    static func useful(_ pairs: [SayBetter], isWord: (String) -> Bool = { _ in true }) -> [SayBetter] {
        sift(pairs, isWord: isWord).pairs
    }

    /// `useful` and how many fixed lines it left out because they weren't heard clearly (garbled):
    /// a fix to a misheard line only makes the nonsense look right (recap_feedback_quality.md P2).
    /// A fix that only adds or drops a/an/the ranks last, and never shows in a clause of 12+ words
    /// (recognition drops articles more often than learners do).
    /// `strict` (a poorly heard call, `poorlyHeard`): the whole line must be clear with its capitalised words
    /// checked too (no "Maria" passing as a name), no article-only fix, and at most one pair.
    static func sift(_ pairs: [SayBetter], isWord: (String) -> Bool = { _ in true }, strict: Bool = false) -> (pairs: [SayBetter], skipped: Int) {
        var seen = Set<String>()
        var out: [SayBetter] = []
        var skipped = 0
        for p in pairs {
            let said = p.said.trimmingCharacters(in: .whitespacesAndNewlines)
            let better = p.better.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !said.isEmpty, isFix(said: said, better: better), !addsFacts(said: said, better: better) else { continue }
            if fragmented(said) { skipped += 1; continue }
            if strict && garbled(said, isWord: isWord, strict: true) { skipped += 1; continue }
            let names = names(in: said)
            let candidates = trimmed(said: said, better: better, each: true).filter { isFix(said: $0.said, better: $0.better) }
            let clear = candidates.filter { c in !garbled(c.said, isWord: { names.contains($0) || isWord($0) }) }
            if clear.isEmpty && !candidates.isEmpty { skipped += 1 }
            let fixes = clear.filter { !articleOnly(said: $0.said, better: $0.better) || (!strict && words($0.said) < 12) }
                .map { SayBetter(said: $0.said, better: $0.better, global: p.global, full: said) }
            guard let c = rank(fixes).first,
                  seen.insert(Lesson.normalized(c.said).joined(separator: " ")).inserted else { continue }
            out.append(c)
        }
        return (Array(rank(out).prefix(strict ? 1 : 3)), skipped)
    }

    /// The lines a recap looks at: turns of 3+ words, repeats dropped, the last 12 (`all`), and of those the ones
    /// heard clearly enough to check (`clear`: misheard fragments never go to the model). One rule for the recap
    /// at hang-up (LessonJudge.sayItBetter) and the batches during the call (RecapAhead).
    static func recapLines(_ said: [String]) -> (all: [String], clear: [String]) {
        var seen = Set<String>()
        let all = Array(said.filter { $0.split(separator: " ").count >= 3 && seen.insert($0.lowercased()).inserted }.suffix(12))
        return (all, all.filter { !fragmented($0) })
    }

    /// A call the recogniser heard poorly, so the recap should say less (accents_narrowing_raw_text.md 8:
    /// conversational Nigerian, Kenyan and heavy L2 speech runs at 28-41% WER, half the clips over 30%): of the
    /// learner's lines of 3+ words, at least `poorMinLines`, a third or more are `garbled` (fragmented, or a
    /// lowercase non-word). The text signal; `poorlyHeard(confidence:)` is the recogniser's. Used as `sift(strict:)`.
    static let poorMinLines = 4
    static func poorlyHeard(_ lines: [String], isWord: (String) -> Bool = { _ in true }) -> Bool {
        let long = lines.filter { words($0) >= 3 }
        guard long.count >= poorMinLines else { return false }
        return long.filter { garbled($0, isWord: isWord) }.count * 3 >= long.count
    }

    /// The recogniser's own doubt: of the call's learner turns of 3+ words with a confidence (`turnConfidence`),
    /// at least `poorMinLines`, a third or more under `lowConfidence`. The text signal misses speech misheard as
    /// real words (Kenyan English at ~40% WER, accents_narrowing_raw_text.md 8); this one doesn't need a non-word.
    /// `lowConfidence` is provisional: no accent clip has been run through SpeechTranscriber yet.
    static let lowConfidence = 0.5
    static func poorlyHeard(confidence: [Double]) -> Bool {
        let known = confidence.filter(\.isFinite)
        guard known.count >= poorMinLines else { return false }
        return known.filter { $0 < lowConfidence }.count * 3 >= known.count
    }

    /// One turn's confidence from its final results' runs (SpeechTranscriber's transcriptionConfidence, 0-1):
    /// the mean weighted by each run's letters, nil when no run has one (an older recogniser, or no words).
    static func turnConfidence(_ runs: [(letters: Int, confidence: Double?)]) -> Double? {
        let known = runs.compactMap { r in r.confidence.map { (n: Double(r.letters), c: $0) } }.filter { $0.n > 0 && $0.c.isFinite }
        let total = known.reduce(0) { $0 + $1.n }
        return total > 0 ? known.reduce(0) { $0 + $1.n * $1.c } / total : nil
    }

    /// The clearest fixes first (recap_feedback_quality.md P3): the code rules' fixes, then word-form
    /// fixes (build -> built, excited -> exciting, tell -> told) in clauses of 4-15 words, then the
    /// rest, then article-only ones; the shorter clause first within each.
    static func rank(_ pairs: [SayBetter]) -> [SayBetter] {
        pairs.enumerated().sorted { x, y in
            let a = (x.element.tier, words(x.element.said), x.offset), b = (y.element.tier, words(y.element.said), y.offset)
            return a < b
        }.map(\.element)
    }

    var tier: Int {
        if articleOnly { return 3 }
        if Self.ruleFix(said, global: global) != nil { return 0 }
        return wordForm && (4...15).contains(Self.words(said)) ? 1 : 2
    }

    /// Every word taken out comes back as another form of itself, one for one.
    var wordForm: Bool {
        let c = Self.changes(said: said, better: better)
        let gone = c.removed.map { said[$0].lowercased() }, new = c.added.map { better[$0].lowercased() }
        return !gone.isEmpty && gone.count == new.count && zip(gone, new).allSatisfy { Self.related($0, $1) }
    }

    var articleOnly: Bool { Self.articleOnly(said: said, better: better) }

    /// The only change is adding or taking out a/an/the.
    static func articleOnly(said: String, better: String) -> Bool {
        let articles: Set<String> = ["a", "an", "the"]
        let a = plain(said), b = plain(better)
        return a != b && a.filter { !articles.contains($0) } == b.filter { !articles.contains($0) }
    }

    static func words(_ text: String) -> Int { text.split(separator: " ").count }

    /// Words that only open or fill a spoken sentence; a fragment of only these isn't counted.
    static let openers: Set<String> = ["yeah", "yes", "no", "okay", "ok", "so", "well", "um", "umm", "uh", "oh", "hmm",
                                       "mm", "wait", "right", "and", "but", "actually", "basically"]
    /// Spoken words a dictionary may lack (fillers, casual forms, Indian English).
    static let spokenWords: Set<String> = ["um", "umm", "uh", "uhh", "uhm", "er", "erm", "hmm", "hm", "mm", "ah", "oh",
                                           "okay", "ok", "yeah", "ya", "yep", "gonna", "wanna", "gotta", "prepone",
                                           "preponed", "haan", "acha", "achha"]

    /// Misrecognised speech: 4+ comma/period fragments (opening words like "Yeah" aside) with at
    /// least half of them 1-2 words ("Yeah, generate, I already tell you, genres are like, to the
    /// rhyme. FaceTime, I will, capital."), or a lowercase word that isn't English (not a number, not
    /// a name capitalised in the line, unknown to `isWord`).
    /// `strict`: capitalised words must be known words too (a poorly heard call; misheard words come back as names).
    static func garbled(_ clause: String, isWord: (String) -> Bool, strict: Bool = false) -> Bool {
        if fragmented(clause) { return true }
        let names = strict ? [] : names(in: clause)
        for token in tokens(clause) {
            guard let first = clause[token.range].first, strict || first.isLowercase,
                  !token.key.contains(where: \.isNumber) else { continue }
            for part in token.key.split(separator: "-").map(String.init) where !names.contains(part) {
                if !known(part, isWord) { return true }
            }
        }
        return false
    }

    static func fragmented(_ text: String) -> Bool {
        let parts = text.split(whereSeparator: { ",.?!;".contains($0) }).map { part in
            Lesson.normalized(String(part)).filter { !$0.isEmpty }
        }.filter { !$0.isEmpty && !$0.allSatisfy(openers.contains) }
        guard parts.count >= 4 else { return false }
        return parts.filter { $0.count <= 2 }.count * 2 >= parts.count
    }

    /// Lowercase forms of the words capitalised in a line (names: Pune, Infosys, B.Tech), "I" aside.
    static func names(in line: String) -> Set<String> {
        Set(tokens(line).filter { line[$0.range].first?.isUppercase == true && $0.key != "i" }.map(\.key))
    }

    static func known(_ word: String, _ isWord: (String) -> Bool) -> Bool {
        if word.count < 3 || spokenWords.contains(word) || isWord(word) { return true }
        if let apostrophe = word.firstIndex(of: "'") {  // i'm, don't, she's
            let base = String(word[..<apostrophe])
            return known(word.hasSuffix("n't") && base.hasSuffix("n") ? String(base.dropLast()) : base, isWord)
        }
        for suffix in ["s", "es", "ed", "d", "ing", "ly", "er"] where word.hasSuffix(suffix) && word.count > suffix.count + 2 {
            if isWord(String(word.dropLast(suffix.count))) { return true }
        }
        // British and Indian spellings (practise, colour, organise) against a US word list.
        for (uk, us) in [("practis", "practic"), ("ise", "ize"), ("isi", "izi"), ("isa", "iza"), ("yse", "yze"), ("our", "or"),
                         ("tre", "ter"), ("ogue", "og"), ("lled", "led"), ("lling", "ling")] where word.contains(uk) {
            let variant = word.replacingOccurrences(of: uk, with: us)
            if isWord(variant) || ["s", "es", "ed", "d", "ing"].contains(where: {
                variant.hasSuffix($0) && variant.count > $0.count + 2 && isWord(String(variant.dropLast($0.count)))
            }) { return true }
        }
        return false
    }

    /// Words a "Try saying it like this" rewrite may add: the three-part frame and its connectors.
    static let factConnectors: Set<String> = ["now", "currently", "before", "previously", "next", "want", "would", "like",
                                              "enjoy", "worked", "built", "also"]
    static let numberWords = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                              "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen",
                              "nineteen", "twenty"]

    /// A rewrite of the learner's answer that adds no facts (recap_feedback_quality.md P6): every word
    /// of 4+ letters is in their lines (or another form of one), the frame words aside, and it brings
    /// in no new number or capitalised name.
    static func keepsFacts(_ rewrite: String, from lines: [String]) -> Bool {
        let source = lines.flatMap { plain($0) }
        let sourceText = lines.joined(separator: " ")
        var numbers = Set(sourceText.matches(of: /\d+/).map { String($0.output) })
        for (n, word) in numberWords.enumerated() where source.contains(word) || numbers.contains(String(n)) {
            numbers.formUnion([String(n), word])
        }
        for word in plain(rewrite) where word.count >= 4 && !factConnectors.contains(word) && !grammarWords.contains(word) {
            if numberWords.contains(word) { if !numbers.contains(word) { return false }; continue }
            if !source.contains(word) && !source.contains(where: { related(word, $0) }) { return false }
        }
        for m in rewrite.matches(of: /\d+/) where !numbers.contains(String(m.output)) { return false }
        let names = Set(tokens(sourceText).map(\.key))
        let words = tokens(rewrite)
        for (i, t) in words.enumerated() where rewrite[t.range].first?.isUppercase == true && t.key != "i" && !t.key.hasPrefix("i'") {
            let opensSentence = i == 0 || rewrite[words[i - 1].range.upperBound..<words[i - 1].end].contains(where: { ".?!".contains($0) })
            if !opensSentence && !names.contains(t.key) { return false }
        }
        return true
    }

    /// One of the learner's lines that came across clearly, to quote back (her "Is my English good?"
    /// answer, and the recap when there's nothing to fix): the newest line of 4-14 words, 6+ if there
    /// is one, fillers and end punctuation taken out, that isn't a question, a line a rule corrects, a
    /// question about their English, a flirt or misheard. nil when there's none.
    static func clearLine(_ lines: [String], isWord: (String) -> Bool = { _ in true }) -> String? {
        let candidates = lines.reversed().map { line in
            line.replacing(/(?i)\b(um+|uh+|erm+|hmm+|ah+)\b[,.]?\s*/, with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        }.filter { line in
            let n = line.split(separator: " ").count
            return (4...14).contains(n) && !line.contains("?") && SayBetter.ruleFix(line) == nil
                && !Persona.asksAboutEnglish(line) && !Persona.flirting(line) && !garbled(line, isWord: isWord)
        }
        guard let best = candidates.first(where: { $0.split(separator: " ").count >= 6 }) ?? candidates.first else { return nil }
        return best.replacing(/\bi\b/, with: "I")  // speech recognition writes i
    }

    /// Common learner grammar patterns, fixed by code because the small models miss them or "fix" them
    /// wrongly. Each is narrow on purpose: a rule that can fire on correct English doesn't go here, and
    /// neither does valid Indian English (that is `globalRules`). Research notes: correction_quality.md.
    static let rules: [(Regex<AnyRegexOutput>, String)] = ruleTexts.map { (try! Regex($0.0).ignoresCase(), $0.1) }

    /// `rules` as (pattern, template) text, so a change to any rule changes `RecapCache.rulesVersion`.
    static let ruleTexts: [(String, String)] = {
        let be1: String = #"(?:\s+am|'m|’m|\s+are|'re|’re)"#, be3: String = #"(?:\s+is|'s|’s)"#
        let number: String = #"(one|two|three|four|five|six|seven|eight|nine|ten|twenty|thirty|\d+|many|several|a few)"#
        let duration: String = "since " + number + #" (years?|months?|weeks?|days?|hours?|minutes?)\b"#
        let point: String = #"since (morning|yesterday|last|childhood|then|school|college|(?:19|20)\d\d)\b"#
        var list: [(String, String)] = []
        func add(_ pattern: String, _ template: String) { list.append((pattern, template)) }
        // Stative verbs in -ing: I am knowing -> I know, she is not understanding -> she doesn't understand.
        let stative: [(String, String, String)] = [
            ("knowing", "know", "knows"), ("wanting", "want", "wants"), ("understanding", "understand", "understands"),
            ("needing", "need", "needs"), ("believing", "believe", "believes"), ("owning", "own", "owns"),
            ("preferring", "prefer", "prefers"), ("belonging", "belong", "belongs")]
        add(be1 + #"\s+knowing\b([^.?!,]{0,40}?)\bsince\b"#, " have known$1since")
        add(be3 + #"\s+knowing\b([^.?!,]{0,40}?)\bsince\b"#, " has known$1since")
        for (ing, base, third) in stative {
            let not: String = #"\s+not\s+"# + ing + #"\b"#, plain: String = #"\s+"# + ing + #"\b"#
            add(be1 + not, " don't " + base)
            add(be3 + not, " doesn't " + base)
            add(be1 + plain, " " + base)
            add(be3 + plain, " " + third)
        }
        // Having for owning: my father is having a big car -> has a big car (not: having lunch, a party).
        var owned: String = #"(?=(?:(?:a|an|any|no|one|two|three|four|five|many|some|much|big|small|new|old|good|nice)\s+)*"#
        owned += #"(?:cars?|bikes?|scooters?|house|flat|laptops?|computer|phones?|mobile|brothers?|sisters?|siblings?|"#
        owned += #"children|kids?|sons?|daughters?|money|soap|experience|knowledge|pets?|dogs?|cats?)\b)"#
        let notHaving: String = #"\s+not\s+having\s+"# + owned, having: String = #"\s+having\s+"# + owned
        add(be1 + notHaving, " don't have ")
        add(be3 + notHaving, " doesn't have ")
        add(be1 + having, " have ")
        add(be3 + having, " has ")
        // Present continuous with since: I am working here since two years -> have been working here for two years.
        let ing: String = #"\s+(\w+ing)\b([^.?!,]{0,40}?)\b"#
        add(be1 + ing + duration, " have been $1$2for $3 $4")
        add(be3 + ing + duration, " has been $1$2for $3 $4")
        add(be1 + ing + point, " have been $1$2since $3")
        add(be3 + ing + point, " has been $1$2since $3")
        add(#"\b"# + duration, "for $1 $2")
        list += [
            (#"\b(discuss|discussed|discussing) (?:about|on)\b"#, "$1"),
            (#"\b(my|our|your|their|his|her) all\b"#, "all $1"),
            (#"\b(can|could) able to\b"#, "$1"),
            (#"\bmore (better|worse|taller|shorter|bigger|smaller|older|younger|faster|slower|easier|harder|cheaper|higher|longer|happier|smarter|nicer|larger)\b"#, "$1"),
            (#"\bmarried with\b"#, "married to"),
            (#"\bexplain me (the \w+|this|that|it)\b"#, "explain $1 to me"),
            (#"\btold to (me|him|her|us|them)\b"#, "told $1"),
            (#"\belder than\b"#, "older than"),
        ]
        list += moreRules
        return list
    }()

    /// Indian English that is valid in India and understood there (prepone, revert back, do the needful,
    /// having a doubt, today morning, passed out, native place, a deadline with till), so it is never
    /// "corrected" in free talk or a general lesson. Only the Office English for global calls lesson
    /// (`Lesson.globalCalls`) shows these, framed as what to say on a global call (`SayBetter.global`).
    /// Don't add rules for other Indian English forms (hn_synthesis_mapping.md).
    static let globalRules: [(Regex<AnyRegexOutput>, String)] = globalRuleTexts.map { (try! Regex($0.0).ignoresCase(), $0.1) }

    /// `globalRules` as (pattern, template) text (`RecapCache.rulesVersion`).
    static let globalRuleTexts: [(String, String)] = {
        let list: [(String, String)] = [
            (#"\bprepone(d)?\b"#, "move$1 up"),
            (#"\brevert(?:ed)? back to\b"#, "get back to"),
            (#"\brevert(?:ed)? back with\b"#, "get back to me with"),
            (#"\brevert(?:ed)? back\b"#, "reply"),
            (#"\bdo the needful\b"#, "take care of it"),
            (#"\b(?:am|are) having an? doubt\b"#, "have a question"),
            (#"\bis having an? doubt\b"#, "has a question"),
            (#"\b(have|has|had) an? doubt (?:in|on|about|regarding)\b"#, "$1 a question about"),
            (#"\b(have|has|had) an? doubt\b(?! (?:that|whether|if))"#, "$1 a question"),
            (#"\btoday (morning|afternoon|evening)\b"#, "this $1"),
            (#"\btoday night\b"#, "tonight"),
            (#"\bpassed out (?:from|of) (college|school|university|engineering)\b"#, "graduated from $1"),
            (#"\b(my|our|his|her|their) native place\b"#, "$1 hometown"),
            (#"\b(my|our|his|her|their) native\b(?! (?:place|town|language|tongue|village|country|city|state))"#, "$1 hometown"),
            // A deadline with till: I will send it till evening -> by evening (I'll wait till evening is fine).
            (#"\b(send|submit|finish|complete|deliver|share|mail|email)\b([^.?!,;]{0,40}?)\b(?:till|until)\b"#, "$1$2by"),
        ]
        return list
    }()

    /// Rules for the misses left in correction_quality.md (3 Oct; the Basic brain misses a third of
    /// these): uncountable plurals, missing articles, statement-order questions, the present perfect
    /// with a finished time, deadline till, from + duration, verb forms after modals and did, he/she
    /// agreement, there is + plural, -ing feelings. Same policy as above: narrow, and each has a correct
    /// look-alike in scripts/check_lessons.swift that it must leave alone.
    static let moreRules: [(String, String)] = {
        var list: [(String, String)] = []
        func add(_ pattern: String, _ template: String) { list.append((pattern, template)) }
        let count: String = #"(two|three|four|five|six|seven|eight|nine|ten|\d+|many|several|a few|few|so many|too many)"#
        // Uncountables: two breads -> two pieces of bread, many advices -> a lot of advice, furnitures -> furniture.
        add(#"\b(two|three|four|five|\d+) breads\b"#, "$1 pieces of bread")
        add(#"\bbreads\b"#, "bread")
        for word in ["advice", "furniture", "information", "luggage", "baggage", "equipment", "homework", "jewellery",
                     "jewelry", "feedback", "software", "knowledge", "machinery", "scenery"] {
            add(#"\b(?:many|so many|too many|lots of|a lot of) "# + word + #"s\b"#, "a lot of " + word)
            add(#"\b"# + word + #"s\b"#, word)
        }
        add(#"\b"# + count + #" peoples\b"#, "$1 people")
        add(#"\b(the|these|those|other|all|some|most) peoples\b"#, "$1 people")
        // One + plural for things people order: one cheese sandwiches -> one cheese sandwich (not: no one books).
        add(#"(^|\b(?!no\b|any\b|every\b|some\b)\w+ |[,;] )one (?!of\b)(\w+ )?(sandwich|burger|pizza|samosa|coffee|cake|ticket|dosa|roti|bottle|plate|glass)(?:es|s)\b"#, "$1one $2$3")
        // Missing article before a job or role: I am engineer -> I am an engineer.
        let role: String = #"(engineer|developer|doctor|teacher|student|fresher|manager|nurse|tester|designer|accountant|analyst|lawyer|housewife|homemaker|graduate|programmer|banker|clerk|driver|farmer|businessman|consultant|intern|learner|person|chef|cook|pilot|employee|professor|architect|officer)\b"#
        let adjectives: String = #"((?:(?:software|civil|mechanical|electrical|computer|good|hard working|hard-working|new|big|small|young|senior|junior|quick|fast|recent|fresh|final year|first year|very|simple|friendly|bank|school|college|government|private|IT|data|web|team|sales)\s+)*)"#
        let subject: String = #"\b(I am|I'm|I’m|I was|he is|she is|he's|she's|he was|she was|my (?:father|mother|brother|sister|wife|husband|friend) is)\s+"#
        add(subject + #"(?=[aeio])"# + adjectives + role, "$1 an $2$3")
        add(subject + #"(?=[^aeio])"# + adjectives + role, "$1 a $2$3")
        // Statement order in a question: Where you are going? -> Where are you going?
        let aux: String = #"(are|is|am|was|were|will|would|can|could|should|did|do|does|have|has|had)"#
        let notAux: String = #"(?!(?:are|is|am|was|were|will|would|can|could|should|did|do|does|have|has|had|shall|may|might|must)\b)"#
        add(#"^((?:(?:so|and|but|okay|ok|um+|uh+)\s*,?\s+)*)(what|where|when|why|how|who|which)((?:\s+"# + notAux + #"\w+)?)\s+(you|we|they|I|he|she|it)\s+"# + aux + #"\b(?=[^.!?]*\?)"#,
            "$1$2$3 $5 $4")
        add(#"^((?:(?:so|and|but|um+|uh+)\s*,?\s+)*)(how) much (it|this|that) costs\b"#, "$1$2 much does $3 cost")
        // Present perfect with a finished time: I have sent the mail yesterday -> I sent the mail yesterday.
        // The time must be in the same clause, and not after since or for (I have worked here since last
        // year) or in "the last" (I have learned a lot in the last year).
        let finished: String = #"(?:yesterday|last (?:night|week|month|year|weekend|time|monday|tuesday|wednesday|thursday|friday|saturday|sunday)|(?:\w+ )?(?:years?|months?|weeks?|days?|hours?) ago|in (?:19|20)\d\d)\b"#
        let sameClause: String = #"(?=(?:(?!\bsince\b|\bthe last\b|\bfor\b)[^.?!,;])*\b"# + finished + ")"
        let who: String = #"\b(I|you|we|they|he|she)\s+(?:have|has|'ve|’ve)\s+"#
        let irregular: [(String, String)] = [
            ("sent", "sent"), ("seen", "saw"), ("done", "did"), ("gone", "went"), ("eaten", "ate"), ("taken", "took"),
            ("given", "gave"), ("written", "wrote"), ("met", "met"), ("bought", "bought"), ("told", "told"), ("made", "made"),
            ("got", "got"), ("come", "came"), ("spoken", "spoke"), ("heard", "heard"), ("left", "left"), ("lost", "lost"),
            ("paid", "paid"), ("found", "found"), ("forgotten", "forgot"), ("become", "became")]
        for (participle, past) in irregular + [(#"(\w{2,}ed)"#, "$2")] {
            add(who + participle + #"\b"# + sameClause, "$1 " + past)
        }
        for (participle, past) in irregular + [(#"(\w{2,}ed)"#, "$3")] {
            add(#"^("# + finished + #",?\s+)(I|you|we|they|he|she)\s+(?:have|has|'ve|’ve)\s+"# + participle + #"\b"#, "$1$2 " + past)
        }
        // Simple present after yesterday / last week at the start: Yesterday I go to the mall -> went.
        for (base, past) in [("go", "went"), ("come", "came"), ("see", "saw"), ("eat", "ate"), ("take", "took"),
                             ("give", "gave"), ("meet", "met"), ("buy", "bought"), ("get", "got"), ("have", "had"),
                             ("make", "made"), ("watch", "watched"), ("play", "played"), ("visit", "visited"), ("call", "called")] {
            add(#"^((?:yesterday|last (?:night|week|month|year|weekend|sunday|saturday)),?\s+(?:I|we|they|he|she)\s+)"# + base + #"\b"#, "$1" + past)
        }
        // From + a duration with a continuous or perfect verb: I am working here from two years -> for.
        let be1: String = #"(?:\s+am|'m|’m|\s+are|'re|’re)"#, be3: String = #"(?:\s+is|'s|’s)"#
        let span: String = "from " + count + #" (years?|months?|weeks?|days?|hours?)\b"#
        add(be1 + #"\s+(\w+ing)\b([^.?!,]{0,40}?)\b"# + span, " have been $1$2for $3 $4")
        add(be3 + #"\s+(\w+ing)\b([^.?!,]{0,40}?)\b"# + span, " has been $1$2for $3 $4")
        add(#"\b(have been|has been|'ve been|’ve been)\s+(\w+ing)\b([^.?!,]{0,40}?)\b"# + span, "$1 $2$3for $4 $5")
        // The verb after a modal or do/does/did: He can speaks -> can speak, did you went -> did you go.
        let modal: String = #"\b(can|could|will|would|should|must|might|cannot|can't|can’t|won't|won’t|couldn't|wouldn't|shouldn't|doesn't|doesn’t|does not|didn't|didn’t|did not|don't|don’t|do not)\s+((?:not|really|also|even|never|always|easily|well)\s+)?"#
        for (form, base) in [
            ("speaks", "speak"), ("goes", "go"), ("likes", "like"), ("wants", "want"), ("works", "work"), ("plays", "play"),
            ("comes", "come"), ("makes", "make"), ("takes", "take"), ("knows", "know"), ("writes", "write"),
            ("reads", "read"), ("says", "say"), ("gets", "get"), ("lives", "live"), ("eats", "eat"), ("drinks", "drink"),
            ("helps", "help"), ("needs", "need"), ("thinks", "think"), ("talks", "talk"), ("runs", "run"),
            ("watches", "watch"), ("teaches", "teach"), ("understands", "understand"), ("gives", "give"), ("sees", "see"),
            ("has", "have"), ("tells", "tell"), ("calls", "call"), ("sends", "send"), ("cooks", "cook"),
            ("sings", "sing"), ("dances", "dance"), ("studies", "study"), ("tries", "try"), ("buys", "buy"),
            ("drives", "drive"), ("walks", "walk"), ("finishes", "finish"), ("joins", "join"), ("stays", "stay")] {
            add(modal + form + #"\b"#, "$1 $2" + base)
        }
        for (past, base) in [
            ("went", "go"), ("came", "come"), ("saw", "see"), ("ate", "eat"), ("took", "take"), ("gave", "give"),
            ("told", "tell"), ("made", "make"), ("bought", "buy"), ("got", "get"), ("said", "say"), ("wrote", "write"),
            ("met", "meet"), ("sent", "send"), ("spoke", "speak"), ("knew", "know"), ("thought", "think"),
            ("brought", "bring"), ("felt", "feel"), ("found", "find"), ("heard", "hear"), ("paid", "pay"),
            ("ordered", "order"), ("watched", "watch"), ("called", "call"), ("played", "play"), ("worked", "work"),
            ("asked", "ask"), ("wanted", "want"), ("finished", "finish"), ("started", "start"), ("visited", "visit"),
            ("cooked", "cook"), ("talked", "talk"), ("helped", "help"), ("listened", "listen"), ("passed", "pass"),
            ("liked", "like"), ("loved", "love"), ("lived", "live"), ("used", "use"), ("arrived", "arrive"),
            ("tried", "try"), ("studied", "study"), ("received", "receive"), ("attended", "attend"), ("completed", "complete")] {
            add(#"\b(did|didn't|didn’t|did not)\s+((?:you|we|they|I|he|she|it)\s+)?((?:not|really|even|ever)\s+)?"# + past + #"\b"#, "$1 $2$3" + base)
        }
        // He/she + a bare verb at the start of a clause: She go to college -> She goes (not: did she go).
        let start: String = #"((?:^|[.?!,;]\s*|\b(?:and|but|so|because)\s+)(?:(?:um+|uh+|so|and|but|well)\s*,?\s+)*(?:my \w+ )?)"#
        for (base, form) in [
            ("go", "goes"), ("like", "likes"), ("want", "wants"), ("work", "works"), ("play", "plays"), ("live", "lives"),
            ("come", "comes"), ("need", "needs"), ("know", "knows"), ("eat", "eats"), ("speak", "speaks"),
            ("study", "studies"), ("teach", "teaches"), ("watch", "watches"), ("have", "has"), ("do", "does"),
            ("say", "says"), ("think", "thinks"), ("love", "loves"), ("cook", "cooks"), ("stay", "stays"), ("drive", "drives")] {
            add(start + #"(he|she)\s+"# + base + #"\b"#, "$1$2 " + form)
        }
        add(#"\b(he|she|it) don't\b"#, "$1 doesn't")
        add(#"\b(he|she|it) don’t\b"#, "$1 doesn’t")
        add(#"\b(he|she|it) do not\b"#, "$1 does not")
        add(#"\b(we|they|you) was\b"#, "$1 were")
        // There is + a plural: There is two cars -> There are two cars.
        add(#"\b(there)(?: is|'s|’s) "# + count + #"\b"#, "$1 are $2")
        add(#"\b(there) was "# + count + #"\b"#, "$1 were $2")
        add(#"\b((?:each|every one|either|neither) of (?:the |my |our |your |their |these |those )?\w+) have\b"#, "$1 has")
        add(#"\b(my|his|her|our|their|your) (hobbies|parents|friends|brothers|sisters|kids|colleagues|marks|results|exams|plans|eyes|shoes|clothes) is\b"#, "$1 $2 are")
        add(#"^((?:(?:um+|uh+)\s+)*)(the|this|that|my) (cake|food|coffee|tea|pizza|biryani|soup|dish|sandwich|milk) (taste|smell|look)\b"#, "$1$2 $3 $4s")
        // Feelings in -ing: I am boring in this class -> bored (a plain I'm boring is left alone).
        for (ing, ed) in [("boring", "bored"), ("interesting", "interested"), ("exciting", "excited"), ("confusing", "confused"), ("tiring", "tired")] {
            add(#"\b(I am|I'm|I’m|I was|we are|we were)\s+((?:very|really|so)\s+)?"# + ing + #"\b(?=\s+(?:in|with|about|for|at|because|during)\b)"#, "$1 $2" + ed)
        }
        // Verbs that are never passive: the server was crashed -> crashed.
        add(#"\b(?:was|were) (crashed|happened|occurred|died|disappeared)\b"#, "$1")
        add(#"\b(good|basic|strong|some|deep|little|much|no|great) knowledge in\b"#, "$1 knowledge of")
        return list
    }()

    /// `line` with the rules applied, or nil when none fits. `global`: also the global-call rules (the
    /// Office English for global calls lesson only).
    static func ruleFix(_ line: String, global: Bool = false) -> String? {
        var out = line
        for (regex, template) in rules + (global ? globalRules : []) {
            out = out.replacing(regex) { match in
                var text = template
                for i in (1..<match.output.count).reversed() {
                    // A word moved away from the start of the line loses its capital (My all -> all my).
                    // Only its first letter, and never the word I (Yesterday I go -> yesterday I went).
                    let part = match.output[i].substring.map { s in
                        guard s.startIndex == out.startIndex, !s.hasPrefix("I ") && !s.hasPrefix("I'") && !s.hasPrefix("I’") else { return String(s) }
                        return s.prefix(1).lowercased() + s.dropFirst()
                    }
                    text = text.replacingOccurrences(of: "$\(i)", with: part ?? "")
                }
                return text
            }
        }
        guard out != line else { return nil }
        out = out.replacing(/\s{2,}/, with: " ")  // an optional group that matched nothing
        if let first = line.first, first.isUppercase { out = out.prefix(1).uppercased() + out.dropFirst() }
        return out
    }

    /// Parses the Qwen brains' answer to a numbered list of `lines`: "2. OK" or "2. <fixed line>".
    static func numbered(_ text: String, _ lines: [String]) -> [SayBetter] {
        var pairs: [SayBetter] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            guard let m = String(raw).firstMatch(of: /^[\s*#]*(\d+)[.):]+\**\s*(.+)$/),
                  let n = Int(m.1), (1...lines.count).contains(n) else { continue }
            var fixed = String(m.2)
            if let arrow = fixed.range(of: "->") ?? fixed.range(of: "→") { fixed = String(fixed[arrow.upperBound...]) }
            fixed = fixed.replacing(/^\s*\**(fixed|fix|better|corrected)\**\s*:\s*\**/.ignoresCase(), with: "")
                .replacing(/\s*\([^)]*\)\s*$/, with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: " *\"“”"))
            let word = Lesson.normalized(fixed)
            guard !fixed.isEmpty, word != ["okay"], word.first != "okay" || word.count > 3 else { continue }
            pairs.append(SayBetter(said: lines[n - 1], better: fixed))
        }
        return pairs
    }

    /// The line numbers (1...count) an answer to a numbered list gave a line for, OK or a fix.
    static func answered(_ text: String, _ count: Int) -> Set<Int> {
        var out = Set<Int>()
        for raw in text.split(whereSeparator: \.isNewline) {
            if let m = String(raw).firstMatch(of: /^[\s*#]*(\d+)[.):]+\**\s*(.+)$/), let n = Int(m.1), n >= 1, n <= count { out.insert(n) }
        }
        return out
    }

    /// Pairs from Apple's guided answer (LessonJudge.lineSchema): one line back per line asked, in order, each
    /// copied or fixed. Nil when the count is wrong (a parse failure; the schema should make that impossible);
    /// an empty line is no answer for that line.
    static func listed(_ answer: [String], _ lines: [String]) -> [SayBetter]? {
        guard answer.count == lines.count else { return nil }
        return zip(lines, answer).compactMap { said, raw in
            let better = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \n*\"“”"))
            return better.isEmpty ? nil : SayBetter(said: said, better: better)
        }
    }
}

struct LessonCatalog: Codable {
    let schema: Int
    let version: String
    let lessons: [Lesson]

    /// The bundled lessons, in the order they're suggested.
    static let shared: LessonCatalog = {
        guard let url = Bundle.main.url(forResource: "lessons", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("lessons.json missing")
            return LessonCatalog(schema: 1, version: "", lessons: [])
        }
        return load(data) ?? LessonCatalog(schema: 1, version: "", lessons: [])
    }()

    static func load(_ data: Data) -> LessonCatalog? {
        do {
            let catalog = try JSONDecoder().decode(LessonCatalog.self, from: data)
            guard catalog.schema <= 2 else { print("lessons.json schema \(catalog.schema) is newer than this app"); return nil }
            // Question banks came with schema 2: a schema 1 file's are ignored, as an older app would.
            guard catalog.schema < 2 else { return catalog }
            return LessonCatalog(schema: catalog.schema, version: catalog.version,
                                 lessons: catalog.lessons.map { var l = $0; l.questions = nil; return l })
        } catch {
            print("lessons.json: \(error)")
            return nil
        }
    }

    func lesson(_ id: String) -> Lesson? { lessons.first { $0.id == id } }

    /// The order lessons are offered and listed in: interview lessons first, then the rest, each in
    /// file order.
    var ordered: [Lesson] { lessons.filter(\.isInterview) + lessons.filter { !$0.isInterview } }

    /// The lesson she offers: the first one not yet completed, in that order (an unfinished attempt
    /// counts as not completed, so it comes back); everything done: the first again.
    /// With a goal: its order. When an interview is today or tomorrow, the pick is always Tell me about
    /// yourself, done or not (task repetition, interview_first_plan.md quick mode).
    func pick(completed: Set<String>, goal: LearnerGoal? = nil, daysLeft: Int? = nil) -> Lesson? {
        if goal?.isInterview == true, let d = daysLeft, (0...1).contains(d), let intro = lesson("b1-tell-me-about-yourself") { return intro }
        let list = ordered(for: goal)
        return list.first { !completed.contains($0.id) } ?? list.first
    }

    /// The offer order for a goal: its `firsts` (each an id or a category, in file order within a category),
    /// then everything else in the default order. No goal: `ordered`.
    func ordered(for goal: LearnerGoal?) -> [Lesson] {
        guard let goal else { return ordered }
        var out: [Lesson] = []
        for key in goal.firsts {
            for l in lessons where (l.id == key || l.category == key) && !out.contains(l) { out.append(l) }
        }
        return out + ordered.filter { !out.contains($0) }
    }

    /// The lesson to offer after `id`: the next one not completed; everything done: the one after it.
    func next(after id: String, completed: Set<String>, goal: LearnerGoal? = nil) -> Lesson? {
        let list = ordered(for: goal)
        if let open = list.first(where: { $0.id != id && !completed.contains($0.id) }) { return open }
        guard let i = list.firstIndex(where: { $0.id == id }), list.count > 1 else { return list.first { $0.id != id } }
        return list[(i + 1) % list.count]
    }
}

/// Starting and leaving practice inside a call by voice, and the fixed lines she says for it
/// (research notes: seamless_lessons_flow.md). Keywords only, so it works the same on every brain;
/// checked by scripts/check_lessons.sh.
enum Practice {
    enum Answer: Equatable { case yes, no, other }

    private static let yes = ["yes", "yeah", "yep", "yup", "ya", "sure", "okay", "alright", "all right",
                              "lets do it", "lets do that", "lets do this", "lets go", "lets start", "lets begin",
                              "lets try", "lets practise", "lets practice", "practise", "practice", "start",
                              "haan", "haa", "haanji", "hanji", "han", "chalo", "theek hai", "thik hai", "why not",
                              "of course", "go ahead", "sounds good", "ready", "definitely", "no problem"]
    private static let no = ["no", "nope", "nah", "not now", "later", "just chat", "lets chat", "lets just talk",
                             "lets talk", "just talk", "nahi", "nahin", "something else", "not today", "not really",
                             "dont want", "skip", "another time"]

    /// The learner's answer to her offer. A yes counts only in a short line (6 words or fewer): a
    /// longer one is talk, and goes to the brain. A no wins over a yes ("no, let's just chat").
    static func answer(_ text: String) -> Answer {
        let words = Lesson.normalized(text)
        let cleaned = strip(words, ["no problem", "no worries"])
        if has(cleaned, no) { return .no }
        if words.count <= 6 && has(words, yes) { return .yes }
        return .other
    }

    /// Only a no ("no", "no thanks", "let's just chat"): she answers it with a fixed line.
    static func isBareNo(_ text: String) -> Bool {
        answer(text) == .no && Lesson.normalized(text).count <= 4
    }

    private static let verbs = ["practise", "practice", "practising", "practicing", "prepare for", "prepare me for",
                                "mock", "role play", "roleplay", "rehearse", "help me prepare"]
    /// Softer requests, which also come up in chat ("let's do coffee"): only for interview and exam lessons.
    private static let softVerbs = ["lets do", "can we do", "could we do", "lets try", "help me with"]
    /// Words that make a line about the past ("I had a mock interview yesterday"), not a request.
    private static let past: Set<String> = ["yesterday", "had", "did", "was", "were", "went", "ago", "last"]
    /// Aliases that name a kind of practice, not one lesson: the next unfinished lesson of that kind.
    private static let generic: Set<String> = ["interview", "interviews", "job interview", "ielts"]

    /// A spoken request to practise a lesson ("let's practise an HR round", "can we do a mock
    /// interview?"): a request verb and a lesson's name or alias. The longest alias wins.
    static func request(_ text: String, in lessons: [Lesson], completed: Set<String> = []) -> Lesson? {
        let words = Lesson.normalized(text)
        guard !words.contains(where: past.contains) else { return nil }
        if has(words, verbs) { return named(words, in: lessons, completed: completed) }
        if has(words, softVerbs) { return named(words, in: lessons.filter(\.highStakes), completed: completed) }
        return nil
    }

    /// A lesson mentioned without asking for it ("I have an interview tomorrow"): only a suggestion
    /// chip, never a switch. Interview and exam lessons only; everyday words (coffee, weekend) come up
    /// too often in chat to suggest anything.
    static func mention(_ text: String, in lessons: [Lesson], completed: Set<String> = []) -> Lesson? {
        guard request(text, in: lessons, completed: completed) == nil else { return nil }
        return named(Lesson.normalized(text), in: lessons.filter(\.highStakes), completed: completed)
    }

    private static let stops = ["stop the practice", "stop practice", "stop practising", "stop practicing",
                                "stop the lesson", "stop the interview", "stop the roleplay", "end the practice",
                                "end the lesson", "lets just chat", "can we just chat", "just chat", "lets stop",
                                "can we stop", "no more practice", "enough practice", "back to chatting"]

    /// In a lesson: the learner wants to stop it ("stop the practice", "let's just chat").
    static func wantsStop(_ text: String) -> Bool { has(Lesson.normalized(text), stops) }

    private static func named(_ words: [String], in lessons: [Lesson], completed: Set<String>) -> Lesson? {
        var best: (lesson: Lesson, alias: [String])?
        for lesson in lessons {
            for alias in [lesson.title] + (lesson.aliases ?? []) {
                let a = Lesson.normalized(alias)
                guard !a.isEmpty, Lesson.contains(words, phrase: a) else { continue }
                if let b = best, (b.alias.count, b.alias.joined().count) >= (a.count, a.joined().count) { continue }
                best = (lesson, a)
            }
        }
        guard let best else { return nil }
        if generic.contains(best.alias.joined(separator: " ")), completed.contains(best.lesson.id) {
            return lessons.first { $0.category == best.lesson.category && !completed.contains($0.id) } ?? best.lesson
        }
        return best.lesson
    }

    private static func has(_ words: [String], _ phrases: [String]) -> Bool {
        phrases.contains { Lesson.contains(words, phrase: Lesson.normalized($0)) }
    }

    private static func strip(_ words: [String], _ phrases: [String]) -> [String] {
        var text = " " + words.joined(separator: " ") + " "
        for p in phrases { text = text.replacingOccurrences(of: " \(p) ", with: " ") }
        return text.split(separator: " ").map(String.init)
    }

    // MARK: Her lines (fixed, so they are instant and always right)

    private static let numbers = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// A number as she says it: words to ten, digits after.
    private static func number(_ n: Int) -> String { n >= 0 && n < numbers.count ? numbers[n] : "\(n)" }
    private static func minutes(_ n: Int) -> String { number(n) }

    /// "Tell me about yourself, about six minutes." (a title that is a question ends its own sentence).
    private static func titled(_ lesson: Lesson) -> String {
        let length = "about \(minutes(lesson.minutes)) minutes."
        return lesson.title.hasSuffix("?") ? "\(lesson.title) It's \(length)" : "\(lesson.title), \(length)"
    }

    /// The first call of the day: her greeting offers one lesson.
    static func offer(_ lesson: Lesson, name: String, firstEver: Bool, triedBefore: Bool) -> String {
        if triedBefore { return "Hi again! Last time we started \(lesson.title). Want another go, or shall we just chat?" }
        if firstEver { return "Hi, I'm \(name)! Want to try a short lesson? \(titled(lesson)) Or we can just chat." }
        return "Hey, good to see you! Want to do a short lesson today? \(titled(lesson)) Or we can just chat."
    }

    /// "today", "tomorrow", "in three days", "in 12 days", "in about three weeks"; nil if it's 61+ days away or past.
    static func when(_ days: Int) -> String? {
        switch days {
        case 0: "today"
        case 1: "tomorrow"
        case 2...10: "in \(number(days)) days"
        case 11...13: "in \(days) days"
        case 14...60: "in about \(number((days + 3) / 7)) weeks"  // 14-17 = two weeks, 18-24 = three
        default: nil
        }
    }

    /// `when` for the screen, in digits: "today", "tomorrow", "in 3 days", "in 3 weeks"; nil if 61+ days or past.
    static func whenShort(_ days: Int) -> String? {
        switch days {
        case 0: "today"
        case 1: "tomorrow"
        case 2...13: "in \(days) days"
        case 14...60: "in \((days + 3) / 7) weeks"
        default: nil
        }
    }

    /// The goal sentence before the offer, or nil (Just for fun, which has no lead).
    static func lead(_ goal: LearnerGoal, days: Int?) -> String? {
        if let event = goal.event, let d = days, let w = when(d) { return "Your \(event) is \(w)." }
        switch goal {
        case .jobInterview: return "Let's get you ready for your job interview."
        case .admissionInterview: return "Let's get you ready for your interview."
        case .exam: return "Let's get you ready for your exam."
        case .workCalls: return "Let's get you ready for your work calls."
        case .everyday: return "Here's some everyday English for today."
        case .fun: return nil
        }
    }

    /// "Want to practise Tell me about yourself? It's about six minutes, or we can just chat."
    /// A title that's a question ends its own sentence.
    private static func ask(_ l: Lesson) -> String {
        let len = "about \(minutes(l.minutes)) minutes"
        return l.title.hasSuffix("?") ? "Want to try \(l.title) It's \(len), or we can just chat."
                                      : "Want to practise \(l.title)? It's \(len), or we can just chat."
    }

    /// The first call of the day, with a goal. With no lead (fun), it's `offer` unchanged.
    static func goalOffer(_ l: Lesson, goal: LearnerGoal, days: Int?, name: String, firstEver: Bool, triedBefore: Bool) -> String {
        guard let lead = lead(goal, days: days) else { return offer(l, name: name, firstEver: firstEver, triedBefore: triedBefore) }
        if triedBefore { return "Hi again! \(lead) Last time we started \(l.title). Want another go, or shall we just chat?" }
        let hello = firstEver ? "Hi, I'm \(name)!" : "Hey, good to see you!"
        if goal.isInterview, let d = days, d <= 1 {  // quick mode, interview_first_plan.md 5
            return "\(hello) \(lead) Let's warm up with \(titled(l)) Or we can just chat."
        }
        return "\(hello) \(lead) \(ask(l))"
    }

    /// A later call the same day, with a dated goal: short, no hello-again filler.
    static func goalReturn(_ l: Lesson, goal: LearnerGoal, triedBefore: Bool) -> String {
        let event = goal.event ?? "interview"
        if triedBefore { return "Hi again! More \(event) practice? We can redo \(l.title), or just chat." }
        return "Hi again! More \(event) practice? \(ask(l))"
    }

    /// The day after the interview or exam (or later): asked once, then the date is cleared. No offer.
    static func followUp(_ goal: LearnerGoal, days: Int, today: Date, calendar: Calendar = .current) -> String {
        let event = goal.event ?? "interview"
        switch days {
        case -1: return "Hey, good to see you! Your \(event) was yesterday. How did it go?"
        case -6 ... -2:
            let day = calendar.date(byAdding: .day, value: days, to: today)!
            return "Hey, good to see you! Your \(event) was on \(weekdays[calendar.component(.weekday, from: day) - 1]). How did it go?"
        default: return "Hey, good to see you! How did your \(event) go?"
        }
    }

    /// Start lessons automatically (Settings): the greeting before the lesson starts; with a goal,
    /// its lead goes between the hello and today's lesson.
    static func autoStart(_ lesson: Lesson, name: String, firstEver: Bool, lead: String? = nil) -> String {
        let hello = (firstEver ? "Hi, I'm \(name)!" : "Hey, good to see you!") + (lead.map { " \($0)" } ?? "")
        return lesson.title.hasSuffix("?") ? "\(hello) Today's lesson: \(titled(lesson))" : "\(hello) Today's lesson is \(titled(lesson))"
    }

    /// A call placed from the recap (Try again, Next lesson).
    static func again(_ lesson: Lesson, retry: Bool) -> String {
        retry ? "Hi again! Let's try \(lesson.title) once more." : "Hi again! Let's do \(lesson.title) now."
    }

    /// The learner's line that turns the brain's history into the lesson (the bridge and opener answer it).
    static func switchPrompt(_ lesson: Lesson) -> String { "Let's practise \(lesson.title)." }
    static let chatPrompt = "Let's just chat now."

    static let declined = "Sure, let's just chat. How's your day going?"
    /// Stopping a lesson early: no praise (a stop isn't a success); after a minute or more of the
    /// learner's own speech, the fact of it.
    static func stopped(spoken: Double) -> String {
        guard spoken >= 60 else { return "Sure, let's stop there. What would you like to chat about?" }
        let n = Int(spoken / 60)
        let time = n == 1 ? "a minute" : "\(minutes(n)) minutes"
        return "Sure, let's stop there. You spoke for over \(time). What would you like to chat about?"
    }
    /// After a finished lesson, as herself, 0.8 s after the closer: the next lesson, or none.
    /// ("Nice," marks a real event, the lesson finished, and is said only then.)
    /// With a goal, it's named when the next lesson is one of the goal's firsts.
    static func nextOffer(_ next: Lesson, goal: LearnerGoal? = nil) -> String {
        if let goal, goal.event != nil || goal == .workCalls,
           goal.firsts.contains(where: { $0 == next.id || $0 == next.category }) {
            return "Nice, that's the lesson done. Want to try \(next.title) next for your \(goal.event ?? "work calls"), or just chat?"
        }
        return "Nice, that's the lesson done. Want to try \(next.title) next, or just chat?"
    }
    static let noNext = "Nice, that's the lesson done. We can keep chatting, or hang up whenever you like."
}
