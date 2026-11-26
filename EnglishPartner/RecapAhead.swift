import Foundation

/// The recap during the call (speed_budget.md 2): the learner's lines are checked six at a time while the call
/// goes on, so hang-up waits for the batch still running and the few lines after it, not for the whole recap.
/// Pure: which lines are due, when a batch may start, what its answer becomes and what is left at hang-up.
/// CallEngine runs the batches (LessonJudge.reviewAhead) and LessonJudge.sayItBetter(early:) uses the verdicts.
/// A verdict is for the exact line, in one scene (lesson id, "" for free talk), in one call: nothing is saved
/// here (the recap cache keeps what the recap showed, as before).
struct RecapAhead: Equatable {
    /// Lines per batch, the number LessonJudge.review sends the model at a time.
    static let size = 6
    /// Batches in a row that failed before the call stops trying (hang-up asks instead).
    static let maxMisses = 3

    /// Who checks the lines: Apple's model runs out of process; a Qwen brain is the call's own, in the app's memory.
    enum Brain { case apple, qwen }

    /// What a batch found for one line: the line review gave back for it (a copy included; nil: none), and
    /// whether its fix was left out as not sure.
    struct Verdict: Equatable {
        var better: String?
        var unsure = false
    }

    let scene: String
    private(set) var verdicts: [String: Verdict] = [:]
    /// The batch being checked now.
    private(set) var flying: [String] = []
    private(set) var misses = 0

    init(scene: String) { self.scene = scene }

    /// The lines the recap would still have to ask if the call ended now: of `said` (the learner's lines so
    /// far), the ones a recap looks at (SayBetter.recapLines: 3+ words, no repeats, the last 12, heard clearly)
    /// that the recap cache doesn't know (`known`), no batch has checked and none is checking.
    func waiting(_ said: [String], known: Set<String> = []) -> [String] {
        SayBetter.recapLines(said).clear.filter { !known.contains($0) && verdicts[$0] == nil && !flying.contains($0) }
    }

    /// The next batch: the first six waiting lines, once six are waiting. Fewer wait for hang-up.
    func due(_ said: [String], known: Set<String> = []) -> [String]? {
        let lines = waiting(said, known: known)
        return lines.count >= Self.size ? Array(lines.prefix(Self.size)) : nil
    }

    /// A batch may start: none is running, the call hasn't given up, the phone isn't hot (`hot`: thermal state
    /// serious or worse, as for the warm-up) and she isn't writing a reply (`thinking`: her reply comes first).
    /// A Qwen brain only while the learner is talking: it is the brain that answers them, on one queue, and an
    /// 8 GB phone has no room for a second one. Apple's model at any other time too (she is speaking or waiting).
    func mayStart(brain: Brain, learnerTalking: Bool, thinking: Bool, hot: Bool) -> Bool {
        guard flying.isEmpty, misses < Self.maxMisses, !hot, !thinking else { return false }
        return brain == .apple || learnerTalking
    }

    mutating func started(_ batch: [String]) { flying = batch }

    /// The batch's answer: `fixes` (line -> the line review gave back for it), `doubted` (fixes left out as not
    /// sure). `failed` (the model gave nothing or the answer didn't parse): nothing is kept, so its lines wait
    /// again and a failed answer never passes as clean; it counts as a miss. `cut` (the batch was stopped
    /// because the learner's turn ended and her reply comes first): nothing is kept either, but it isn't a miss.
    /// An answer for a batch that isn't the one running (an earlier call's) is ignored.
    mutating func finished(_ batch: [String], fixes: [String: String], doubted: [String], failed: Bool, cut: Bool = false) {
        guard batch == flying, !batch.isEmpty else { return }
        flying = []
        guard !cut else { return }
        guard !failed else { misses += 1; return }
        misses = 0
        for line in batch { verdicts[line] = Verdict(better: fixes[line], unsure: doubted.contains(line)) }
    }

    /// For LessonJudge.sayItBetter at hang-up: each checked line with the line review gave back (nil: none),
    /// and the ones left out as not sure.
    var early: [String: String?] { verdicts.mapValues(\.better) }
    var doubted: Set<String> { Set(verdicts.filter(\.value.unsure).keys) }
}
