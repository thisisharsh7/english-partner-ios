import Foundation

/// A call length the learner chooses for free talk (duolingo_video_call.md 3.5: "I never know how long the
/// chat will be"; one goodbye line, never a loop of them). Settings > Listening > Call Length: Off (the
/// default, so nothing changes), 5, 10 or 15 minutes. When the time is nearly up and nobody is mid-sentence,
/// she says one fixed wrap-up line and the call ends into the recap as a hang-up does. Said once: a learner
/// who talks over it wants to go on, so the call carries on and she doesn't try again. A lesson keeps its
/// own clock: the wrap-up waits until the call is free talk again. After a safety reply she never ends the
/// call herself. Pure, checked by scripts/check_lessons.sh.
enum CallLength {
    /// Minutes, in UserDefaults; 0 or absent is Off. A plain setting, not something kept about the learner:
    /// Reset clears it with the rest, Forget leaves it.
    static let key = "callLength"
    static let choices = [0, 5, 10, 15]
    /// She starts the wrap-up this long before the time is up, so her goodbye ends about on it.
    static let lead = 15.0

    /// The stored value as one of the choices (anything else reads as Off).
    static func minutes(_ stored: Int) -> Int { choices.contains(stored) ? stored : 0 }

    static func current(_ defaults: UserDefaults = .standard) -> Int { minutes(defaults.integer(forKey: key)) }

    static func title(_ minutes: Int) -> String { minutes == 0 ? "Off" : "\(minutes) minutes" }

    struct State {
        var minutes: Int       // the setting; 0 is Off
        var elapsed: Double    // seconds since the call started
        var inLesson = false   // a lesson is running
        var busy = false       // she is speaking or preparing a line, or the learner is talking
        var wrapped = false    // she has said it this call
        var calm = false       // a safety reply was given this call (Safety.swift): ending it is the learner's to do
    }

    /// She says the wrap-up now.
    static func wrapsUp(_ s: State) -> Bool {
        guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }
        return s.elapsed >= Double(s.minutes) * 60 - lead
    }

    /// One goodbye, in her voice: no question (nothing to answer), no praise.
    static let wrapUp = "That's our time for today. It was nice talking with you. Bye for now!"
}
