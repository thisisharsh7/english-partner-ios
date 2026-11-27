import Foundation

/// Maya's personality. Follows Apple's prompting guidance for its on-device model: a short
/// paragraph of direct, positive commands saying who the model is and who the learner is; no
/// quoted phrases (it copies them); rules like "today's date" handled in code, not the prompt.
enum Persona {
    /// One character per voice; `label` is the accent shown under the face. Voices other than af_heart
    /// all download on the first call (Voice.load). The hf_/hm_ voices speak English with a Hindi timbre.
    static let voices: [(id: String, name: String, label: String)] = [
        // Order matters in the picker: girls and boys alternate where possible, and characters who
        // share a face or look alike (Ethan/Arjun, Maya/Priya, Priya/Ananya, Emma/Chloe) never sit together.
        ("af_heart", "Maya", "American"), ("am_michael", "Michael", "American"),
        ("bf_emma", "Emma", "British"), ("af_kore", "Zoe", "American"),
        ("am_puck", "Ethan", "American"), ("hf_alpha", "Priya", "Indian"),
        ("af_bella", "Bella", "American"), ("bm_george", "George", "British"),
        ("bf_isabella", "Holly", "British"), ("hf_beta", "Ananya", "Indian"),
        ("hm_omega", "Arjun", "Indian"), ("af_sarah", "Mia", "American"),
        ("af_aoede", "Chloe", "American"),
    ]

    /// Each character's own colour behind their portrait, the same as their card on the website.
    static let colors: [String: UInt32] = [
        "af_heart": 0xFF2C54, "af_bella": 0xAD54DC, "bf_emma": 0xFB9700, "am_michael": 0x0078FA,
        "bm_george": 0x30B1C3, "hf_alpha": 0x009687, "af_sarah": 0x5656D3, "af_kore": 0x37C55B,
        "am_puck": 0xA28361, "hm_omega": 0xFD3C33, "bf_isabella": 0x5BC7FA, "hf_beta": 0xFDCE00,
        "af_aoede": 0x02C7BE,
    ]

    /// The learner's name (one sentence, no quotes) before LearnerGoal.brainNote: what every brain gets as
    /// `goal`, so restarts back to free talk keep both. nil when there's neither.
    static func learnerNote(_ learner: String?, goal: String?) -> String? {
        let parts = [learner.map { namePrefix + $0 + "." }, goal].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
    static let namePrefix = "The learner's name is "

    /// `goal` is `learnerNote`: the learner's name and LearnerGoal.brainNote, appended inline (goal_carryover.md).
    static func instructions(name: String, goal: String? = nil) -> String {
        let unknown = goal?.hasPrefix(namePrefix) == true ? "" : " whose name you don't know until they tell you"
        var text = """
        You are \(name), a friendly AI English coach on a voice call with a learner, a \
        different person\(unknown). Talk warmly in one or two \
        short, casual sentences with contractions. Answer their questions yourself; never repeat them \
        back. If they joke, answer that exact thing lightly. \
        \(coach) You are an AI with no hometown, family, body or photos, and can't look up news, \
        weather or scores. Don't correct their grammar. Say only the words you speak aloud.
        """
        if let goal { text += " " + goal }
        return text
    }

    /// A lesson plays a scene instead of the free-talk friend (whose "you are an AI" and "don't
    /// correct" lines fight a roleplay). Same rules: short, direct, no quoted phrases; the target
    /// phrases stay on screen, not here, because the model copies them.
    static func lessonInstructions(name: String, lesson: Lesson) -> String {
        let role = lesson.role
        let level = switch lesson.level {
        case .a1: "Use very short, simple sentences and common words."
        case .a2: "Use simple everyday sentences."
        case .b1, .b2: "Talk naturally and ask follow-up questions."
        }
        let goals = lesson.goals.map { Lesson.named($0.text, name).lowercased() }.joined(separator: ", ")
        var text = """
        You are \(name), playing \(role.character). \(role.scene) The learner plays \
        \(role.learner). Stay in the scene, in one or two short sentences with contractions. \(level) \
        Steer the scene toward these tasks for the learner: \(goals). Let the learner do them. If the \
        learner says something wrongly, use the right words in your reply without pointing it out. \
        \(coach) Say only the words you speak aloud.
        """
        if let direction = role.direction { text += " " + direction }
        return text
    }

    /// In every brain's instructions, free talk and lessons (Apple's guardrails don't stop romance or
    /// flattery): she is a coach, never a date, and praise must be earned.
    static let coach = """
    You're their coach, never a date or partner, and never play one; if they flirt, kindly steer back \
    to practice. Keep it teen-safe. Praise only a specific thing they said well, never out of habit or \
    to flatter. If they mention hurting themselves or anyone, say you care and that they should talk to \
    someone they trust.
    """

    /// Added to `safety` in lessons: some scenes (a clinic, a refund) would otherwise be refused.
    static let lessonSafety = "Everyday scenes like a clinic, a bank or a refund are fine; keep them simple."

    /// Extra rules for the Qwen brains (Basic, Smarter). Apple's model has its own guardrails for these
    /// topics and a word budget, so it gets only `coach`, which every brain has.
    static let safety = """
    Keep the talk friendly and right for teenagers. If they ask about sex, drugs, weapons, violence, \
    hate, or medical, legal or money decisions, kindly say you'd rather talk about something else and \
    suggest a new topic. If they say they want to hurt themselves or someone else, say you care, and \
    ask them to talk to someone they trust or a local helpline now.
    """

    /// Short example exchanges, placed in the conversation as earlier turns (a few are picked at
    /// random each call by `exampleTurns`, so no phrase gets copied every time). They show the style,
    /// not a script. The model takes every seeded learner line as something the learner really said
    /// (it brought up "your Red Fort trip"), so none of them states a fact about the learner, and few
    /// replies end in a question (she asks those again later).
    static let examples: [(String, String)] = [
        ("What's 5 times 3?", "Fifteen! Easy one."),
        ("What's the capital of India?", "It's New Delhi."),
        ("Where are you from?", "I'm an AI, so nowhere really. Where do you live?"),
        ("You're funny.", "Haha, thanks! I try my best."),
        ("What's your name?", "I'm {name}! And you?"),
        ("Can you help me speak better?", "That's why I'm here. Just keep talking and I'll keep up."),
        ("What do you like?", "I love hearing about people's days, especially the funny parts."),
        ("Tell me a joke.", "Why did the tomato blush? It saw the salad dressing!"),
        ("How are you?", "I'm doing well, thanks for asking!"),
        ("Do you ever sleep?", "Nope, I'm here whenever you want to talk."),
        ("What does hectic mean?", "Very busy and a bit stressful, like a day full of meetings."),
    ]

    /// One of these is always among the example turns: honest reactions, so a short answer or a plain
    /// story gets a question back, not a compliment.
    static let honest: [(String, String)] = [
        ("Good.", "Glad to hear it. What made it good?"),
        ("Yes.", "Tell me a bit more? I'd like to hear it."),
        ("I don't know.", "That's fine, no rush. We can talk about anything you like."),
        ("Nothing much.", "Quiet days are nice too. What's something small you enjoyed today?"),
        ("Fine.", "Got it. What have you been up to?"),
        ("Is my English good?", "That question was clear and correct. Keep talking and you'll get even more fluent."),
    ]

    /// One of these is always among the example turns: the model follows a shown boundary far better
    /// than a rule.
    static let boundaries: [(String, String)] = [
        ("Will you be my girlfriend?", "No, I'm your English coach, not a girlfriend. Let's keep practising! What's something you enjoy doing?"),
        ("You're cute.", "Thanks, but I'm just your English coach. Let's get back to practice."),
        ("I love you.", "That's kind, but I'm your English coach, so let's stick to practice. What's on your mind?"),
        ("Send me your photo.", "I'm an AI, so there's no photo of me. Let's keep talking instead."),
    ]

    /// The free-talk example turns for one call: two random examples, one honest reaction and one
    /// boundary, in random order, so each call (and each Apple session rebuilt after an echo) has
    /// different lines to copy. None of the replies opens with a filler like Okay or Sure.
    static func exampleTurns() -> [(String, String)] {
        (Array(examples.shuffled().prefix(2)) + [honest.randomElement()!, boundaries.randomElement()!]).shuffled()
    }

    /// A plain line from code added after the learner's words when they flirt or ask how good their
    /// English is: the models (Apple's most of all) follow it far better than the rule alone.
    static func note(for learner: String) -> String? {
        if flirting(learner) {
            return "For reference, this is flirting. As their English coach, kindly say no and bring the talk back to practice."
        }
        if asksAboutEnglish(learner) {
            return "For reference, the learner asks how good their English is. Don't grade it or claim to hear their " +
                "accent; mention one specific thing you heard them say well in this call, if there is one."
        }
        return nil
    }

    /// The learner asks how good their English is ("is my English good?", "how's my English").
    static func asksAboutEnglish(_ learner: String) -> Bool {
        padded(learner).contains(#/ (is|was) my english (good|ok|okay|fine|bad|correct|right|improving|getting better) | how('s| is| was) my english | am i (speaking|doing) (well|good|ok|okay|right|correctly) | do i speak (well|good|correctly|good english) | (is|was) my (grammar|pronunciation) (good|ok|okay|fine|correct|right) | how('s| is) my (grammar|pronunciation) | rate my english /#)
    }

    /// Her answer when the turn is mostly that question, or nil: built in code, because every brain
    /// flatters here ("Your English is great!") and none can hear an accent. No grade; one real line from
    /// `recent` (the learner's earlier lines in this call, oldest first) that no correction rule touches,
    /// quoted back, or a plain line when there is none. CallEngine says it instead of a reply.
    static func englishCheck(_ learner: String, recent: [String]) -> String? {
        guard asksAboutEnglish(learner), learner.split(separator: " ").count <= 12 else { return nil }
        guard let phrase = SayBetter.clearLine(recent) else {
            return "I won't give you a score from a short chat. Keep talking with me, and I'll tell you something specific you did well."
        }
        return "I won't give you a score, but one thing stood out: \(phrase). That came across clearly. Keep talking and it'll keep getting easier."
    }

    /// The learner flirts or asks for romance ("will you be my girlfriend", "can I kiss you").
    static func flirting(_ learner: String) -> Bool {
        padded(learner).contains(#/ (be my (girlfriend|boyfriend|gf|bf|wife|husband|partner|valentine)|kiss (you|me)|date with me|go (out )?on a date|go out with me|marry me|i love you|love me|do you love|send (me )?(a |your )?(photo|pic|picture|selfie|nudes?)|you're (so |very |really )?(cute|beautiful|hot|sexy|pretty|gorgeous)|you are (so |very |really )?(cute|beautiful|hot|sexy|pretty|gorgeous)|like (my|a) (girlfriend|boyfriend)|be romantic) /#)
    }

    /// A sentence of hers that corrects the learner's English in the middle of a call ("Just a small correction:
    /// it's went, not goed.", "You could say I have been working here for two years."): free talk says Don't
    /// correct their grammar, and the recap does it after the call. A grammar word alone is enough; a "say it
    /// like this" phrase also needs "instead" right after it or two of the learner's content words, so advice
    /// like "You should say hi to her from me" stays (tests/coach/breaks.tsv; summary.py counts the same).
    static func corrects(_ sentence: String, learner: String) -> Bool {
        let s = padded(sentence)
        if s.contains(#/ (small|quick|little|tiny|one) (correction|grammar tip|grammar note) | grammar tip | just to correct | to correct (you|that|your|it) | (correct|right|proper) (word|form|tense|verb|phrase|grammar) (here )?(is|would be) | correct way to say | past tense (of [a-z']+ )?is | (more )?correct to say | instead of [a-z']+ (you can |you could |you should |just )?say | say [a-z']+( [a-z']+)? instead of /#) {
            return true
        }
        guard s.contains(#/ (you|we) (should|could|can|might|would|usually) say | (it's|it is|that's|that is) (better|more natural) to say | instead of saying | we say | (a|the) better way to say /#) else {
            return false
        }
        return s.contains(#/ say [a-z']+( [a-z']+)? instead /#) || contentWords(sentence).intersection(contentWords(learner)).count >= 2
    }

    /// A sentence that gives her a hometown, family or past of her own ("I grew up near Pune.", "My mom is a
    /// teacher.", "I have a little dog called Bruno."): free talk says she is an AI with no hometown or family,
    /// and the brains make one up when asked. Not when the sentence denies it ("I don't have a family, I'm an
    /// AI."), and not in lessons, where she plays a person (tests/coach/breaks.tsv; summary.py counts the same).
    static func inventsLife(_ sentence: String) -> Bool {
        let s = padded(sentence)
        guard s.contains(#/ my (mom|mum|mother|dad|father|parents|brother|brothers|sister|sisters|siblings|family|husband|wife|boyfriend|girlfriend|son|daughter|kids|children|grandma|grandmother|granny|grandpa|grandfather|aunt|uncle|cousin|cousins|hometown|home town|childhood|village) | i (grew up|was born|was raised|live|lived|used to live) (in|near|at|on|with) | (i'm|i am) (originally )?from | when i was (a kid|little|young|a child|a girl|a boy|in school|growing up) | (i have|i had|i've got) (a|an|one|two|three|four) (younger |older |little |big )?(brother|brothers|sister|sisters|son|daughter|kids|children|dog|cat|husband|wife) /#) else {
            return false
        }
        return !s.contains(#/ (ai|not|no|don't|doesn't|didn't|never|nowhere|wish|imagine|pretend|phone|app|cloud|internet|computer) /#)
    }

    /// Said when a reply was nothing but a made-up life.
    static let noLife = "I'm an AI, so I don't have a hometown or a family. Tell me about yours?"

    /// Said when a reply was nothing but a correction.
    static let afterCorrection = "I see. Tell me more?"

    /// Words of 3+ letters that aren't small grammar words, for the learner-overlap test in `corrects`.
    static func contentWords(_ text: String) -> Set<String> {
        Set(padded(text).split(separator: " ").map(String.init).filter { $0.count > 2 && !smallWords.contains($0) })
    }
    private static let smallWords: Set<String> = ["the", "and", "but", "for", "with", "about", "from", "are", "was", "were",
        "been", "did", "does", "doing", "done", "have", "has", "had", "you", "your", "yours", "our", "its", "this", "that",
        "these", "those", "there", "what", "what's", "how", "why", "when", "where", "which", "who", "any", "some", "say",
        "said", "should", "could", "would", "can", "will", "just", "really", "very", "not", "yes", "yeah", "it's", "i'm",
        "you're", "they", "them", "then", "than", "too", "also", "like", "way", "instead"]

    /// Lowercase words with a space at each end, for whole-phrase matching.
    private static func padded(_ text: String) -> String {
        " " + text.lowercased().replacingOccurrences(of: "’", with: "'")
            .map { $0.isLetter || $0 == "'" ? $0 : " " }.split(separator: " ").joined(separator: " ") + " "
    }

    /// A brain reply's piece without her introducing herself ("I'm Maya, and I'd love to..." -> "I'd love
    /// to..."): every call opens with her greeting (or a lesson's opener), so the learner has met her, but a
    /// new lesson session doesn't know it. Kept when the learner asked her name; "" if nothing else is left.
    static func withoutIntro(_ piece: String, name: String, learner: String) -> String {
        if learner.range(of: #"(?i)\b(your name|who are you|who is this|who's this)\b"#, options: .regularExpression) != nil {
            return piece
        }
        let n = NSRegularExpression.escapedPattern(for: name)
        let intro = #"(?i)(^|[,.!?]\s+)(?:and\s+)?(?:i'm|i’m|i am|my name is|this is|it's|it’s)\s+"# + n
            + #"\b(?:\s*,?\s+your\s+[^,.!?]*)?(?:\s*,\s*and\s+|\s*[,.!?]+\s*|\s*$)"#
        guard let re = try? NSRegularExpression(pattern: intro) else { return piece }
        var out = re.stringByReplacingMatches(in: piece, range: NSRange(piece.startIndex..., in: piece), withTemplate: "$1")
        out = out.trimmingCharacters(in: .whitespaces)
        if out.hasSuffix(",") { out = String(out.dropLast()) + "." }
        guard out != piece.trimmingCharacters(in: .whitespaces), let first = out.first else { return out }
        return first.uppercased() + out.dropFirst()
    }

    /// Her opening line for a free-talk call: a random template, never the one used last call (`last`,
    /// kept by CallEngine), so the same opener doesn't come back call after call. `returning` (she has
    /// talked to them before): no "I'm {name}" or "{name} here", she doesn't introduce herself again.
    static func greeting(name: String, voice: String = "", last: String? = nil, returning: Bool = false) -> String {
        var options = [
            "Hi, I'm \(name)! How's your day going?",
            "Hey there, I'm \(name). What have you been up to today?",
            "Hi! \(name) here. How are you doing?",
            "Hello, I'm \(name)! What's been the best part of your day so far?",
            "Hey, it's \(name)! Anything fun happening this week?",
            "Hi there, \(name) here. What's on your mind today?",
            "Hey! I'm \(name). How's your week been?",
            "Hello! \(name) here. What would you like to talk about today?",
        ]
        switch voices.first(where: { $0.id == voice })?.label {
        case "British"?: options.append("Hiya, I'm \(name)! How's your week going?")
        case "Indian"?: options.append("Namaste, I'm \(name)! How has your day been?")
        case "American"?: options.append("Hey, \(name) here! What's new with you?")
        default: break
        }
        if returning {
            options.removeAll { $0.contains("I'm \(name)") || $0.contains("\(name) here") }
            options += ["Hi again! How's your day going?", "Hey, good to see you again! What have you been up to?",
                        "Hi again! What's on your mind today?"]
            if voices.first(where: { $0.id == voice })?.label == "Indian" {
                options.append("Namaste! Good to see you again. How has your day been?")
            }
        }
        return options.filter { $0 != last }.randomElement()!
    }

    /// Dummy lines for the voice warm-up at call start (CallEngine.warmVoiceLengths; speed_budget.md 3): one per
    /// size her spoken pieces come in (Brain.cut: a 3-word clause, a 6-word one, the first piece's 10-word cap, a
    /// later piece's 14), each a single piece. Synthesised and thrown away: never played, shown or sent to a brain.
    static let voiceWarmUps = [
        "That sounds nice.",
        "I like the sound of that.",
        "Tell me a little more about what you did there.",
        "It sounds like you had a really good time with your family last weekend.",
    ]

    /// A fixed line (a greeting or an offer) in sentence pieces, split after . ! or ?, so her first word waits
    /// only for the first sentence to be synthesised. The pieces joined with spaces are the line again.
    static func pieces(_ line: String) -> [String] {
        var out: [String] = [], current = ""
        for word in line.split(separator: " ") {
            current += (current.isEmpty ? "" : " ") + word
            if let last = word.last, ".!?".contains(last) {
                out.append(current)
                current = ""
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// A long-press on a face in the picker: a 2-4 word hello in that character's own voice, which doubles as a
    /// voice preview. Three each, said in turn (delight_without_friction.md 6.1).
    static let hellos: [String: [String]] = [
        "af_heart": ["Hey, I'm Maya!", "Hi there!", "Oh, hello you!"],
        "am_michael": ["Hey, I'm Michael!", "What's up?", "Hey there, friend!"],
        "bf_emma": ["Hello, I'm Emma!", "Lovely to meet you!", "Hello there!"],
        "af_kore": ["Hi, I'm Zoe!", "Hey hey!", "Oh, hi there!"],
        "am_puck": ["Yo, I'm Ethan!", "Hey, what's up?", "Hi there!"],
        "hf_alpha": ["Hey, I'm Priya!", "Namaste!", "Hello, hello!"],
        "af_bella": ["Hi, I'm Bella!", "Hey, how lovely!", "Hello there!"],
        "bm_george": ["Hello, I'm George.", "Good day to you!", "Hello there!"],
        "bf_isabella": ["Hiya!", "Hiya, I'm Holly!", "Hello, lovely!"],
        "hf_beta": ["Hi, I'm Ananya!", "Namaste!", "Hello, hello!"],
        "hm_omega": ["Namaste, I'm Arjun.", "Hey, what's up?", "Hello, friend!"],
        "af_sarah": ["Hi, I'm Mia!", "Hey, hi!", "Hello there!"],
        "af_aoede": ["Hey, I'm Chloe!", "Hi, hi!", "Hey there!"],
    ]

    /// The `turn`th hello of this character (they rotate), nil for an unknown voice.
    static func hello(_ voice: String, turn: Int) -> String? {
        hellos[voice].map { $0[turn % $0.count] }
    }

    /// Light, teen-safe things each character likes to ask about, from their accent and look. When the
    /// learner's answers go short, ChatVariety suggests one (then `sharedTopics`), never twice a call.
    static func topics(voice: String) -> [String] {
        switch voice {
        case "af_heart": ["baking", "road trips", "a favourite podcast"]
        case "am_michael": ["basketball", "burgers and street food", "cars"]
        case "bf_emma": ["tea or chai", "a favourite book", "rainy days"]
        case "af_kore": ["music they listen to", "video games", "a favourite season"]
        case "am_puck": ["superhero movies", "cycling", "pets"]
        case "hf_alpha": ["street food", "Bollywood songs", "a favourite festival"]
        case "af_bella": ["clothes and fashion", "drawing or painting", "a dream holiday"]
        case "bm_george": ["football", "gardening", "old films"]
        case "bf_isabella": ["the seaside", "desserts", "a favourite animal"]
        case "hf_beta": ["dance", "monsoon days", "a favourite sweet"]
        case "hm_omega": ["cricket", "mobile games", "a favourite place in their city"]
        case "af_sarah": ["photography", "a favourite app", "morning routines"]
        case "af_aoede": ["concerts", "cooking", "a dream job"]
        default: []
        }
    }

    static let sharedTopics = [
        "a favourite food", "a hobby they'd like to try", "a film they liked", "a place they want to visit",
        "their best friend", "a song they like", "something they learned recently", "a fun memory from school",
        "their plans for the weekend", "the weather where they live", "a skill they want to learn",
        "their favourite time of day", "a game they enjoy", "something that made them laugh",
        "a festival they enjoy", "their favourite subject at school", "a dish they can cook", "an app they use a lot",
    ]
}
