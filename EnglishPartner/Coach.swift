import Foundation

/// Hand-drawn coach marks (hand_drawn_coach_marks.md): a rough circle round the real button and a
/// one-line sign in the transient slot, each shown once in the app's lifetime at the moment it's
/// needed. Mark A circles Hint the first time the learner is stuck; mark B circles the mic the first
/// time she starts a long reply in call 1 or 2. At most one per call and one per day; a mark that's
/// outranked waits for its next moment. The drawing is CoachMark.swift; this file is the pure rule.
enum Coach {
    enum Kind: String, CaseIterable { case hint, talkOver }

    /// What just happened in the call.
    enum Moment: Equatable {
        case hintPulse        // the silence ladder's last rung: the bulb pulse (B1+, Hold to Talk, no question)
        case autoHintsClosed  // A1/A2: the learner closed hints the ladder opened
        case longReply        // she started a reply (not a fixed line) that runs over ~6 s or 2+ pieces
    }

    struct State {
        var moment: Moment
        var callIndex: Int            // calls logged before this one (0 = the first call ever)
        var hintsEverOpened = false   // the learner opened hints on their own, in any call
        var bargedInEver = false      // the learner has ever cut her off
        var seen: Set<Kind> = []
        var lastDay: String?          // the day the last mark showed (`day`)
        var today: String
        var shownThisCall = false
        var outranked = false         // safety, error, hints, offer, cue card or a notice holds the slot
    }

    /// The mark to show now, or nil.
    static func next(_ s: State) -> Kind? {
        if s.outranked || s.shownThisCall || s.lastDay == s.today { return nil }
        switch s.moment {
        case .hintPulse, .autoHintsClosed:
            return s.seen.contains(.hint) || s.hintsEverOpened ? nil : .hint
        case .longReply:
            return s.seen.contains(.talkOver) || s.bargedInEver || s.callIndex >= 2 ? nil : .talkOver
        }
    }

    /// The sign (each fits one line at 375 pt: 24 characters or fewer).
    static func text(_ kind: Kind) -> String {
        switch kind {
        case .hint: "Stuck? Tap for ideas"
        case .talkOver: "You can talk over me"
        }
    }

    /// What VoiceOver hears instead of the drawing (and the target's hint for the rest of the call).
    static func spoken(_ kind: Kind, name: String) -> String {
        switch kind {
        case .hint: "Tip: stuck? Tap Hint for ideas."
        case .talkOver: "Tip: you can talk over \(name) any time."
        }
    }

    // MARK: Storage (UserDefaults: Reset clears it, Forget keeps it, like offlineNoteShown)

    static let seenKey = "coachSeen", dayKey = "coachDay"

    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func seen(_ defaults: UserDefaults = .standard) -> Set<Kind> {
        Set((defaults.stringArray(forKey: seenKey) ?? []).compactMap(Kind.init(rawValue:)))
    }

    static func lastDay(_ defaults: UserDefaults = .standard) -> String? { defaults.string(forKey: dayKey) }

    static func markShown(_ kind: Kind, today: String, _ defaults: UserDefaults = .standard) {
        defaults.set((seen(defaults).union([kind])).map(\.rawValue).sorted(), forKey: seenKey)
        defaults.set(today, forKey: dayKey)
    }

    /// Done without being shown (the learner found Hint on their own): never shown later.
    static func markDone(_ kind: Kind, _ defaults: UserDefaults = .standard) {
        defaults.set((seen(defaults).union([kind])).map(\.rawValue).sorted(), forKey: seenKey)
    }
}
