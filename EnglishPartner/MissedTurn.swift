import Foundation

/// "Sorry, I missed that" (duolingo_video_call.md 3.1: never go silent when the recogniser returns nothing).
/// The learner clearly spoke and no words came back, so she asks for it again with a fixed line instead of
/// waiting. Pure, checked by scripts/check_turn_gate.sh. CallEngine says the line like a silence-ladder line:
/// no bubble, no brain, and it is never her "last line" for a repeat request.
enum MissedTurn {
    /// The learner's voice in the turn before she asks: 4 chunks. A cough or a door is one or two.
    static let minSeconds = 1.0
    /// At most this many a call: where the recogniser keeps failing, she shouldn't say it all call.
    static let maxPerCall = 3

    /// A turn the gate ended (or dropped for having no words), as the recogniser left it.
    struct Turn {
        var words: Int        // words from the recogniser; her own echo and "umm" are words, so they never ask
        var seconds: Double   // TurnGate.speakingSeconds: the learner's voice in the turn
        var share: Double     // TurnGate.share: how much of the turn's speech was at the learner's level
        var levelKnown: Bool  // false: no loudness check ran, so a TV can't be told from the learner
        var held = false      // Hold to Talk: the button was held, so it was the learner
    }

    /// `lastMissed`: she asked after the turn before this one and no words have come since (never twice in
    /// a row); `asked`: times she has asked this call.
    static func asks(_ t: Turn, lastMissed: Bool, asked: Int) -> Bool {
        guard t.words == 0, t.seconds >= minSeconds else { return false }
        guard t.held || (t.levelKnown && t.share >= TurnGate.loudShare) else { return false }
        return !lastMissed && asked < maxPerCall
    }

    /// Short, A2-simple, and each asks for one thing only.
    static let lines = ["Sorry, I missed that. Can you say it again?", "Sorry, I didn't catch that. One more time?"]
}
