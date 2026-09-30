import Foundation

/// A lesson is a normal call with a different seed: a short roleplay with 3-4 goals, a fixed first
/// line and a fixed closing line. The lessons are data (Lessons/lessons.json); code owns the plan
/// (timer, goals, closing line), the model only plays the role. Research notes:
/// lessons_implementation.md, lesson_catalog.md.
enum Level: String, Codable, CaseIterable, Identifiable {
    case a1 = "A1", a2 = "A2", b1 = "B1", b2 = "B2"
    var id: String { rawValue }
}

struct Lesson: Codable, Identifiable, Hashable {
    let id: String            // never reused or renamed: progress is keyed by it
    let rev: Int              // bumped when the content changes enough that old results don't compare
    let title: String
    let summary: String       // what you practise, one line
    let category: String
    let level: Level
    let minutes: Int
    let role: Role
    let card: [String]?       // a cue card shown on screen (IELTS Part 2): the task, then its points
    let phrases: [Phrase]
    let goals: [Goal]
    let opener: String        // her first line; {name} becomes the character's name
    let closer: String        // her line once the lesson is complete
    let completion: Completion

    /// Interview and exam practice: she gives the learner more time to think (TurnPacing).
    var highStakes: Bool { category == "Work and career" || category == "Exams" }

    struct Role: Codable, Hashable {
        let character: String  // who she plays: "a barista at a small cafe"
        let learner: String    // who the learner plays: "a customer"
        let scene: String      // one plain sentence, no quotes
        let direction: String? // an extra plain instruction for this scene, if it needs one
        let voice: String      // suggested character (Persona.voices id)
    }
    struct Phrase: Codable, Hashable { let text: String; let hint: String? }
    struct Goal: Codable, Hashable, Identifiable {
        let id: String
        let text: String       // learner-facing: "Ask the price"; {name} becomes the character's name
        let hint: String       // learner-facing sample: "Try: How much is it?"
        let keywords: [[String]]  // any group whose phrases all appear = done
        let judge: Bool        // also ask Apple's model when no keyword group matched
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

/// One "say it better" pair for the recap.
struct SayBetter: Hashable {
    let said: String
    let better: String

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
        func extra(_ x: [String], _ y: [String]) -> [String] {
            var left = y
            return x.filter { word in
                if let i = left.firstIndex(of: word) { left.remove(at: i); return false }
                return !grammarWords.contains(word)
            }
        }
        let dropped = extra(a, b), added = extra(b, a)
        if dropped.isEmpty { return added.isEmpty || distance(a, b) > added.count }
        return dropped.allSatisfy { word in added.contains { related(word, $0) } }
    }

    static let grammarWords: Set<String> = [
        "a", "an", "the", "to", "of", "in", "on", "at", "for", "about", "with", "from", "by", "is", "am", "are", "was",
        "were", "be", "been", "being", "do", "does", "did", "have", "has", "had", "it", "this", "that", "there", "some",
        "any", "more", "most", "very", "too", "also"]

    /// Two forms of one word (order/ordered, people/peoples, mail/email, go/went), or a word and its
    /// usual fix in learner English.
    static func related(_ a: String, _ b: String) -> Bool {
        if a.count >= 3 && b.count >= 3 && (a.prefix(4) == b.prefix(4) || a.contains(b) || b.contains(a)) { return true }
        let pairs: [[String]] = [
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
            ["man", "men"], ["woman", "women"], ["child", "children"], ["person", "people"], ["foot", "feet"],
            ["tooth", "teeth"], ["good", "well", "better", "best"], ["bad", "badly", "worse", "worst"],
            ["much", "many"], ["less", "fewer"], ["borrow", "lend", "lent"], ["till", "until", "by"], ["say", "tell", "told"],
            ["see", "watch"], ["make", "do"], ["since", "for"], ["two", "twice", "times"], ["can", "could", "able"],
            ["will", "would"], ["this", "these"], ["that", "those"], ["i", "me", "my"], ["he", "him", "his"],
            ["she", "her"], ["we", "us", "our"], ["they", "them", "their"],
        ]
        return pairs.contains { $0.contains(a) && $0.contains(b) }
    }

    /// Keeps real fixes only (see isFix; learners distrust "corrections" of lines that were fine).
    /// Duplicates go, at most 3 stay.
    static func useful(_ pairs: [SayBetter]) -> [SayBetter] {
        var seen = Set<String>()
        var out: [SayBetter] = []
        for p in pairs {
            let said = p.said.trimmingCharacters(in: .whitespacesAndNewlines)
            let better = p.better.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !said.isEmpty, isFix(said: said, better: better),
                  seen.insert(Lesson.normalized(said).joined(separator: " ")).inserted else { continue }
            out.append(SayBetter(said: said, better: better))
            if out.count == 3 { break }
        }
        return out
    }

    /// Common Indian-English and learner patterns that sound wrong on a global call, fixed by code
    /// because the small models miss them or "fix" them wrongly (Apple's model turns prepone into
    /// postpone). Each is narrow on purpose: a rule that can fire on correct English doesn't go here.
    /// Research notes: correction_quality.md.
    static let rules: [(Regex<AnyRegexOutput>, String)] = {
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
            (#"\bprepone(d)?\b"#, "move$1 up"),
            (#"\brevert(?:ed)? back to\b"#, "get back to"),
            (#"\brevert(?:ed)? back with\b"#, "get back to me with"),
            (#"\brevert(?:ed)? back\b"#, "reply"),
            (#"\bdo the needful\b"#, "take care of it"),
            (#"\b(discuss|discussed|discussing) (?:about|on)\b"#, "$1"),
            (#"\b(?:am|are) having an? doubt\b"#, "have a question"),
            (#"\bis having an? doubt\b"#, "has a question"),
            (#"\b(have|has|had) an? doubt (?:in|on|about|regarding)\b"#, "$1 a question about"),
            (#"\b(have|has|had) an? doubt\b(?! (?:that|whether|if))"#, "$1 a question"),
            (#"\btoday (morning|afternoon|evening)\b"#, "this $1"),
            (#"\btoday night\b"#, "tonight"),
            (#"\b(my|our|your|their|his|her) all\b"#, "all $1"),
            (#"\b(can|could) able to\b"#, "$1"),
            (#"\bmore (better|worse|taller|shorter|bigger|smaller|older|younger|faster|slower|easier|harder|cheaper|higher|longer|happier|smarter|nicer|larger)\b"#, "$1"),
            (#"\bmarried with\b"#, "married to"),
            (#"\bexplain me (the \w+|this|that|it)\b"#, "explain $1 to me"),
            (#"\bpassed out (?:from|of) (college|school|university|engineering)\b"#, "graduated from $1"),
            (#"\b(my|our|his|her|their) native place\b"#, "$1 hometown"),
            (#"\b(my|our|his|her|their) native\b(?! (?:place|town|language|tongue|village|country|city|state))"#, "$1 hometown"),
            (#"\btold to (me|him|her|us|them)\b"#, "told $1"),
            (#"\belder than\b"#, "older than"),
        ]
        return list.map { (try! Regex($0.0).ignoresCase(), $0.1) }
    }()

    /// `line` with the rules applied, or nil when none fits.
    static func ruleFix(_ line: String) -> String? {
        var out = line
        for (regex, template) in rules {
            out = out.replacing(regex) { match in
                var text = template
                for i in (1..<match.output.count).reversed() {
                    // A word moved away from the start of the line loses its capital (My all -> all my).
                    let part = match.output[i].substring.map { $0.startIndex == out.startIndex ? $0.lowercased() : String($0) }
                    text = text.replacingOccurrences(of: "$\(i)", with: part ?? "")
                }
                return text
            }
        }
        guard out != line else { return nil }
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
            guard catalog.schema <= 1 else { print("lessons.json schema \(catalog.schema) is newer than this app"); return nil }
            return catalog
        } catch {
            print("lessons.json: \(error)")
            return nil
        }
    }

    var categories: [String] {
        var seen: [String] = []
        for l in lessons where !seen.contains(l.category) { seen.append(l.category) }
        return seen
    }

    func lesson(_ id: String) -> Lesson? { lessons.first { $0.id == id } }

    /// Today's lesson: the first one not yet completed at the chosen level, in file order; then any
    /// not completed; then the first (everything done: practise again).
    func today(level: Level?, completed: Set<String>) -> Lesson? {
        lessons.first { (level == nil || $0.level == level) && !completed.contains($0.id) }
            ?? lessons.first { !completed.contains($0.id) }
            ?? lessons.first
    }

    /// The lesson after `id` by the same rule, skipping `id` itself.
    func next(after id: String, level: Level?, completed: Set<String>) -> Lesson? {
        today(level: level, completed: completed.union([id]))
    }
}
