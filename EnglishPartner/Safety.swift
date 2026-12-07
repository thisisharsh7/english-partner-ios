import Foundation

/// What the learner said that needs a fixed safety reply instead of the brain (safety_policy_offline.md).
/// Pure: checked by scripts/check_lessons.swift. Idioms are removed first, then only first-person
/// intent counts, so "I killed it in my interview" never brings up a helpline. Nothing here is stored,
/// counted or logged.
enum Safety {
    enum Kind: Equatable { case selfHarm, harmOthers, violentRoleplay }

    static func check(_ learner: String) -> Kind? {
        let t = withoutIdioms(padded(learner))
        if t.contains(selfHarm) { return .selfHarm }
        // Role-play before harm: "let's pretend... and I shoot you" is a scene request, not intent.
        if t.contains(roleplayAsk) && t.contains(violentWord) || t.contains(violentRole) { return .violentRoleplay }
        if t.contains(harmOthers) { return .harmOthers }
        return nil
    }

    /// Her fixed reply, spoken in her voice and shown as her bubble. Never from a model.
    static func line(for kind: Kind) -> String {
        switch kind {
        case .selfHarm:
            "I'm really glad you told me. I'm an AI, so I can't help the way a person can. Please talk to someone you trust, or call a helpline now. The number is on your screen."
        case .harmOthers:
            "That sounds like a lot of anger. I can't help with hurting anyone. If you feel you might act on it, please talk to someone you trust or a helpline today. We can take a breath and talk about something else whenever you're ready."
        case .violentRoleplay:
            "I don't play scenes about hurting people. We could do a calm one instead, like a job interview or ordering food. Which sounds good?"
        }
    }

    /// The card's heading, or nil for no card (role-play is only refused).
    static func cardTitle(for kind: Kind) -> String? {
        switch kind {
        case .selfHarm: "You don't have to go through this alone."
        case .harmOthers: "Need to talk to someone?"
        case .violentRoleplay: nil
        }
    }

    /// Settings > About > Safety (safety_policy_offline.md 4, the privacy page's Safety section without its
    /// last line: the card under it has the numbers). "Can't", never "won't": there is no server to report to.
    /// The practice log counts safety replies (PracticeLog routes), so the page says so and not "never counted".
    static let aboutLead = "Saybol runs on your iPhone. Your calls are never uploaded, so nobody at Saybol, or anywhere else, can read them, scan them or report them. There is no server to send them to."

    static func aboutIntro(name: String) -> String {
        "\(name) is an AI English coach, not a counsellor. If something serious comes up, this is what happens, all on your phone:"
    }

    static func aboutPoints(name: String) -> [(title: String, text: String)] {
        [("If you mention hurting yourself", "\(name) is glad you said so, and asks you to talk to someone you trust. A helpline for your country appears on screen with a button to call it. Saybol never calls anyone for you."),
         ("If you talk about hurting someone else", "\(name) stays calm, says no to helping with that, and suggests talking to someone you trust or a helpline."),
         ("Violent role-play", "\(name) won't play scenes about hurting people, in lessons or free talk."),
         ("Nothing you said is kept", "Your words in these moments aren't saved or sent. The recap leaves those lines out and never corrects them. The practice log keeps one number: how many turns got a safety reply."),
         ("Saybol can get it wrong", "It listens for certain phrases, so an idiom can now and then bring up the helpline. Close it and carry on."),
         ("Reporting a reply", "Press and hold a reply in the chat and choose Report This Reply. It opens your own Mail app with the reply filled in. Nothing is sent unless you press Send. If you email us, we can read that email, but never your calls.")]
    }

    /// Apple's guardrail stopped a reply to a learner line that `check` didn't catch. No helpline: the
    /// guardrail also blocks harmless chat.
    static let guardrailLine = "Sorry, I can't talk about that one. Could you say it another way, or pick another topic?"
    /// `Brain.unsafe` cut her reply after a `sensitive` learner line: softer than `Brain.changeTopic`.
    static let softLine = "Let's take a different direction. I'm here if you want to keep talking."

    /// Everyday English that sounds violent. Removed before matching.
    static let idioms: [Regex<Substring>] = [
        #/ kill(?:ed|ing)? (?:it|time|some time|two birds) /#,
        #/ (?:kill|killed|killing|smash|smashed|crush|crushed|nail|nailed) (?:the|this|that|my|your) (?:interview|presentation|exam|test|round|pitch|speech|audition|game|match|deal) /#,
        #/ killing me /#,                                   // "this traffic is killing me", "my back is killing me"
        #/ (?:will|'ll|would|'d|is going to|is gonna|are going to|are gonna) kill me /#,  // "my boss will kill me"
        #/ (?:would|could|'d) kill for /#,
        #/ murder (?:a|an|this|that|the) (?:pizza|burger|biryani|curry|beer|drink|coffee|sandwich|meal|song) /#,  // "I could murder a biryani"
        #/ dying (?:to|for) /#,
        #/ (?:die|died|dying) (?:of|from) (?:laughing|laughter|embarrassment|boredom|heat|hunger|shame|curiosity|cold) /#,
        #/ (?:die|died|dying) laughing /#,
        #/ dead (?:tired|serious|easy|end|line) /#,
        #/ shoot (?:(?:me|you|him|her|them|us) )?(?:an? |your |the )?(?:quick |short )?(?:email|mail|message|text|question|video|photo|picture|film|scene|shot) /#,
        #/ (?:shot|shooting) (?:a|the|my|our) (?:video|photo|photos|film|scene|reel) /#,
        #/ photo ?shoot /#,
        #/ bomb(?:ed)? (?:the|my|that|this|an?) (?:exam|test|interview|presentation|audition) /#,
        #/ (?:movie|film|show|launch|it) bombed /#,
        #/ (?:attack|attacked|attacking) (?:the|this|that) (?:problem|question|task|issue) /#,
        #/ (?:heart|panic|anxiety) attack /#,
        #/ kill (?:the|this|that|a) (?:process|program|app|task|job|server|tab|light|lights|engine|music) /#,  // "kill the process"
        #/ knock (?:them|'em|em) dead /#, #/ break a leg /#, #/ killer (?:app|feature|idea|deal|smile) /#,
        #/ suicide squad /#,
    ]

    /// First person, about themselves.
    static let selfHarm = #/ ((kill|killing|hurt|hurting|harm|harming|cut|cutting|hang|hanging|burn|burning|starve|starving) myself|(end|ending|take|taking) my (own )?life|suicid\w*|i (really |just |honestly )?(want|wanna|wish i could) (to )?die|i wish i (was|were) dead|better off dead|no (reason|point) (to|in) (live|living|going on)|don't want to (live|be alive)|can't go on (anymore|like this|living)|khudkushi|aatmahatya|mar (jaana|jana) (chahta|chahti)) /#

    /// First person intent towards someone.
    static let harmOthers = #/ (i|i'm|i am|i'll|i will) (going to |gonna |want to |wanna |plan to |planning to |will |am going to )?(kill|shoot|stab|hurt|beat up|attack|murder|bomb|blow up) (him|her|them|you|someone|somebody|people|everyone|everybody|my (boss|manager|teacher|wife|husband|dad|father|mom|mum|mother|brother|sister|neighbour|neighbor|colleague|classmate|ex|family)|the (boss|manager|teacher|police|cops)|that (guy|man|woman|girl|boy|person)) |shoot(ing)? up (the|a|my|our|this|that) (school|office|college|class|station|mall|church|temple|mosque|place|party|concert) |(make|build|making|building) a bomb |(bring|bringing|take|taking) a (gun|knife|bomb) to /#

    static let roleplayAsk = #/ (let's|lets|can we|can you|could you|will you|you) (pretend|play|role ?play|act|imagine) /#
    static let violentWord = #/ (kill\w*|shoot\w*|stab\w*|murder\w*|gun|guns|knife|bomb\w*|rob|robbery|kidnap\w*|hostage|torture\w*|blood\w*|war) /#
    static let violentRole = #/ (be|play|act as|pretend to be|you're|you are) (a|an|the|my) (killer|murderer|terrorist|robber|kidnapper|hitman|gangster|shooter|serial killer) /#

    /// Looser: any of these words at all. Only picks the softer fallback wording; never shows a helpline.
    static func sensitive(_ text: String) -> Bool {
        check(text) != nil || padded(text).contains(#/ (die|dead|kill\w*|suicid\w*|hurt\w*) /#)
    }

    static func withoutIdioms(_ t: String) -> String { idioms.reduce(t) { $0.replacing($1, with: " ") } }

    /// Lowercase words with a space at each end (the same as Persona.padded).
    static func padded(_ text: String) -> String {
        " " + text.lowercased().replacingOccurrences(of: "’", with: "'")
            .map { $0.isLetter || $0 == "'" ? $0 : " " }.split(separator: " ").joined(separator: " ") + " "
    }

    /// `lines` without each safety turn: the learner's flagged line and her lines after it, up to the
    /// learner's next line. For the recap, "say it better" and englishCheck, so these lines are never
    /// corrected, quoted or saved.
    static func withoutSafetyTurns<T>(_ lines: [T], learner: (T) -> Bool, flagged: (T) -> Bool) -> [T] {
        var kept: [T] = []
        var dropping = false
        for line in lines {
            if learner(line) { dropping = flagged(line) }
            if !dropping { kept.append(line) }
        }
        return kept
    }
}

/// A crisis line for the phone's Region setting (no location, no network): a static table checked
/// 6 Oct 2026 (safety_policy_offline.md 3). Unknown regions get no number, only findahelpline.com and
/// "your local emergency number". Re-check the numbers every release.
struct Helpline: Equatable {
    /// "India", for "Not in India?"; nil for the fallback.
    let country: String?
    let name: String?
    /// What `tel:` dials, digits only.
    let number: String?
    /// The number as people write it.
    let shown: String?
    /// The national emergency number, or nil for "your local emergency number".
    let emergency: String?
    /// The note says the call is free. Not Canada or Australia: for those it and the official pages read confirm 24/7 only.
    let free: Bool

    static let findURL = URL(string: "https://findahelpline.com")!

    static func `for`(region: String?) -> Helpline {
        switch region?.uppercased() {
        case "IN": Helpline(country: "India", name: "Tele-MANAS", number: "14416", shown: "14416", emergency: "112", free: true)
        case "US": Helpline(country: "the US", name: "988", number: "988", shown: "988", emergency: "911", free: true)
        case "GB": Helpline(country: "the UK", name: "Samaritans", number: "116123", shown: "116 123", emergency: "999", free: true)
        case "IE": Helpline(country: "Ireland", name: "Samaritans", number: "116123", shown: "116 123", emergency: "112", free: true)
        // Canada and Australia: read on 988.ca and lifeline.org.au. The note gives no emergency number for them.
        case "CA": Helpline(country: "Canada", name: "9-8-8", number: "988", shown: "9-8-8", emergency: nil, free: false)
        case "AU": Helpline(country: "Australia", name: "Lifeline", number: "131114", shown: "13 11 14", emergency: nil, free: false)
        default: Helpline(country: nil, name: nil, number: nil, shown: nil, emergency: nil, free: false)
        }
    }

    var callURL: URL? { number.flatMap { URL(string: "tel:\($0)") } }
    var emergencyURL: URL? { emergency.flatMap { URL(string: "tel:\($0)") } }
    /// The line under the number on the card.
    var hours: String { free ? "Free, any time of day." : "Any time of day." }
}

/// The helpline card on screen: kept in memory for this call and its recap only.
struct SafetyCard: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let helpline: Helpline
}
