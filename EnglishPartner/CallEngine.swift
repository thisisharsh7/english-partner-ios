import FluidAudio
import Foundation
import os
import FoundationModels
import Observation

/// Every log line in the app carries the wall-clock time to the millisecond ("[13:28:19.846] ..."), so
/// the gaps between her audio ending, the learner's first voiced chunk, a turn starting and the first
/// words can be read from a device log (missed_first_words_2.md).
func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    let ms = Int(((Date().timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT())) * 1000).rounded(.down))
    let stamp = String(format: "[%02d:%02d:%02d.%03d] ", ms / 3_600_000 % 24, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    Swift.print(stamp + items.map { "\($0)" }.joined(separator: separator), terminator: terminator)
}

/// Runs a call: listens (voice detection + Smart Turn + live transcription), thinks (Apple's
/// on-device model), speaks (Kokoro), and lets the learner interrupt. Mirrors run_duplex in the
/// Mac app's partner.py.
@MainActor @Observable
final class CallEngine {
    enum Phase: Equatable { case idle, loading(String), listening, thinking, speaking, failed(String) }
    /// `safety`: a learner line that got a fixed safety reply (Safety.swift); it and her reply are left
    /// out of the recap, "say it better" and englishCheck. In memory only, like every line.
    struct Line: Identifiable { let id = UUID(); let fromLearner: Bool; var text: String; var safety = false }

    var phase: Phase = .idle { didSet { avatarState() } }
    let avatar = Avatar()
    var downloadedMB = 0  // grows while first-time models download, so the learner sees progress
    var lines: [Line] = []
    var partial = ""
    /// The character on screen, remembered across launches (a setting: Reset clears it, Forget keeps it).
    var voiceId = UserDefaults.standard.string(forKey: "voiceId").flatMap { id in Persona.voices.contains { $0.id == id } ? id : nil }
        ?? "af_heart" {
        didSet {
            avatar.voice = voiceId
            UserDefaults.standard.set(voiceId, forKey: "voiceId")
        }
    }
    enum BrainChoice: String { case standard, smarter }
    /// Remembered across launches (it used to reset to Standard every time the app restarted).
    /// A phone too small for Smarter never keeps it: Settings doesn't offer it there (BrainPick).
    var brainChoice = {
        let saved = BrainChoice(rawValue: UserDefaults.standard.string(forKey: "brain") ?? "") ?? .standard
        return saved == .smarter && !CallEngine.offersSmarter ? .standard : saved
    }() {
        didSet { UserDefaults.standard.set(brainChoice.rawValue, forKey: "brain") }
    }
    /// This phone has the memory for Smarter at all (about 8 GB); checked again for room at each call.
    static var offersSmarter: Bool { BrainPick.offersSmarter(physicalMemory: ProcessInfo.processInfo.physicalMemory) }
    /// Which brain this call is actually using, shown in the call header.
    var usingSmarter = false

    /// Apple's on-device model can run here (Apple Intelligence phone, turned on and ready). The
    /// "forceBasic" launch argument (`-forceBasic YES`) pretends it can't, to test the Basic brain on a
    /// newer iPhone.
    static var appleBrainAvailable: Bool {
        guard !UserDefaults.standard.bool(forKey: "forceBasic") else { return false }
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    /// No brain can run yet: no Apple Intelligence, and neither Basic nor a ready Smarter downloaded.
    var needsBasic: Bool {
        !Self.appleBrainAvailable && ModelStore.basic.state != .ready
            && !(brainChoice == .smarter && ModelStore.shared.state == .ready)
    }

    /// Why Apple's model can't run, in words the learner can act on.
    static var appleBrainProblem: String {
        if UserDefaults.standard.bool(forKey: "forceBasic") { return "Test mode: acting like an iPhone without Apple Intelligence." }
        return switch SystemLanguageModel.default.availability {
        case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence is off."
        case .unavailable(.modelNotReady): "Apple Intelligence is still setting up."
        case .unavailable(.deviceNotEligible): "This iPhone can't use Apple Intelligence."
        default: "Apple Intelligence isn't available right now."
        }
    }
    var notice: String?  // e.g. why the smarter brain couldn't be used this time
    /// The helpline card after a self-harm or harm line (Safety.swift): it stays up until closed, through
    /// the rest of the call and on the recap, and goes when the next call starts. Never saved or counted.
    var safetyCard: SafetyCard?
    /// A safety turn happened this call: she stays at the friendly level (avatar.level 0) until it ends.
    private var calmCall = false
    var startedAt: Date?  // for the call timer
    /// The phone has the audio (a phone call, Siri, an alarm; AudioIO.onPause) until AudioIO brings it
    /// back: the silence ladder waits.
    private var audioPaused = false
    /// Mute: the mic keeps running (echo cancellation needs it) but nothing is listened to.
    var muted = false {
        didSet {
            muteFlag.set(muted ? "1" : "")
            audio?.inputMuted = muted
        }
    }
    private let muteFlag = LatestText()
    private var mutedCueAt = Date.distantPast
    /// In-call hints ("What could I say?"), for free talk and lessons.
    let hints = HintEngine()
    /// A hint is playing. The mic stays on (the pre-roll keeps a repeat's first words) and the clip is
    /// guarded like her voice: speech over it is a candidate, its words are her echo words.
    private(set) var hintPlaying = false
    /// The hint clip's words with when each is heard, for the echo check while it plays.
    private var hintSchedule: [(word: String, at: Date)] = []
    private var hintTask: Task<Void, Never>?
    private var hintLevel: HintLevel = .b1
    var micLevel: Double = 0  // 0-1, for the level meter while the learner talks
    var voiceActive = false  // the mic hears a voice right now (from loudness, not the recognizer, so no lag)
    /// The turn logic is taking the learner's speech (TurnGate.hearing): the mic button's bars follow
    /// this, not loudness, so they never move for sound that won't become words.
    var hearing = false
    private var lastLevelUpdate = Date.distantPast
    /// Quietest level (dB) that counts as the learner (their level minus the gate's margin), so a TV
    /// doesn't light the meter or block the lesson's closing line; nil until their level is known.
    private var learnerFloor: Float?

    /// Hold to talk (Settings, for noisy rooms): read when the call starts. The mic button is then
    /// press-and-hold; only what's said while it's held is heard, with no loudness check.
    private(set) var holdMode = false
    /// How long she waits in the learner's pauses: Settings > Listening > Give Me More Time, plus
    /// the level and lesson type. Read when the call starts.
    private(set) var pacing = TurnPacing(patience: .standard)
    /// The learner's last words, while her reply to them is being prepared.
    private var lastPrompt: String?
    /// Her reply to these words was cancelled before she said anything, because the learner went
    /// on talking. The brain forgot them (`interrupted(heard: "")`), so they're sent again with the
    /// learner's next words; if those were only "umm", she answers these words after all.
    private var lostReply: String?
    /// When the learner's last answered turn ended, and whether this turn resumed it within
    /// `TurnPacing.resumeSecs` before she said a word: then its pauses get `pacing.resumed`.
    private var lastTurnEnd: Date?
    private var resumedTurn = false
    /// What she's saying: a reply, or a lesson's closing line (both in the brain's history, so an
    /// interruption cuts them there too), or anything else (the greeting, left as it is).
    private enum SpokenLine { case other, reply, closer }
    private var speaking = SpokenLine.other
    /// Every piece of the current reply is in `schedule` (the brain has finished writing it).
    private var replyWritten = true
    /// The learner cut her off mid-line this turn: a turn of only "mm-hmm" or "yeah" then isn't answered.
    private var cutHer = false
    /// The learner is holding the mic button (hold-to-talk calls).
    var holding = false { didSet { holdFlag.set(holding ? "1" : "") } }
    private let holdFlag = LatestText()
    /// Turns dropped this call for being quieter than the learner (a TV or people nearby).
    private var quietDrops = 0
    /// This call's numbers for practice_log.json (PracticeLog.swift); never any text.
    private var replyTimes: [Double] = []
    private var callHintsOpened = 0
    private var callHintVerbatim = 0
    private var callBargeIns = 0
    private var callLessons: [String] = []
    private var callCompleted: [String] = []
    private var callStartedAt: Date?
    /// HintEngine.generatedTotal when the call started: the call's generated hint sets are the rest.
    private var callHintsBase = 0
    /// Suggest Voice Isolation in the call (after background voices were ignored twice).
    var micTip = false
    private var micTipShown = false
    /// Coach marks (Coach.swift; ContentView decides and draws them): the mark up now, the mark shown
    /// this call (its line is the target button's VoiceOver hint until hang-up), calls logged before
    /// this one, and whether the learner opened hints themselves this call.
    var coach: Coach.Kind?
    var coachShown: Coach.Kind?
    private(set) var coachCallIndex = 0
    var hintsOpenedSelf = false
    /// Bumped when she starts a reply that runs over ~6 s or 2+ pieces (mark B's moment).
    private(set) var longReply = 0
    var bargedIn: Bool { callBargeIns > 0 }

    private var audio: AudioIO?
    private var voice: Voice?
    private var vad: VadManager?
    private var smartTurn: SmartTurn?
    /// The learner said bye: she waves as her next piece starts (Intent.farewell).
    private var waveOnNext = false
    /// The Call tap and whether speech and voice were already loaded then, until her first word's timing line.
    private var callTap: (at: Date, warm: Bool)?
    private var brain: SpeakingBrain?
    private var llamaBrain: LlamaBrain?  // kept loaded between calls (loading takes a few seconds)
    /// Free talk only: her recent questions and the topic pool, for a note when she repeats herself or
    /// the answers go short (Variety.swift). Nil in a lesson.
    private var variety: ChatVariety?
    private var listener: Task<Void, Never>?
    private var replyTask: Task<Void, Never>?
    private var revealTask: Task<Void, Never>?
    /// Maya's words with the moment each one is heard, so the transcript shows them as she says them.
    private var schedule: [(word: String, at: Date)] = []
    /// Fixed lines said as beats (bridge, then opener): where each piece starts in `schedule`, so the
    /// caption shows the piece being said, not a 3-line block. Words of the last line to skip.
    private var pieceStarts: [Int] = []
    private var beats = false
    private(set) var captionSkip = 0

    #if DEBUG
    /// -saybolFixture (Fixture.swift): the call screen with no audio, mic or brain behind it.
    var fixtureCall = false
    var inCall: Bool { audio != nil || fixtureCall }
    #else
    var inCall: Bool { audio != nil }
    #endif

    init() { avatar.voice = voiceId }  // the remembered character is the first one the page shows

    // MARK: Lesson state (research notes: lessons_implementation.md, seamless_lessons_flow.md)

    /// The lesson running in this call right now; nil = free talk. Every call starts as free talk and
    /// turns into a lesson mid-call (her offer, the Practise menu or a spoken request).
    private(set) var lesson: Lesson?
    /// When the current lesson started: its clock, pacing, goals and recap count from here.
    private(set) var lessonStartedAt: Date?
    /// The learner's own speaking time this call, from voice detection (every call; feeds the day count).
    private(set) var spokenSeconds = 0.0
    /// Learner stopped -> her first word, per reply this call (speed_budget.md): median and p90 at hang-up.
    private var firstWordTimes: [Double] = []
    private var spokenAtLessonStart = 0.0
    /// The learner's own speaking since the lesson started.
    var lessonSpoken: Double { spokenSeconds - spokenAtLessonStart }
    /// Seconds since the lesson started.
    var lessonElapsed: Double { lessonStartedAt.map { Date().timeIntervalSince($0) } ?? 0 }
    /// Lines before this index were said before the lesson (free talk or an earlier lesson).
    private var lessonLineStart = 0
    /// The learner's turns this call, for the recap's "You spoke N times" (Recap.swift TurnTally).
    private var turnLog: [SpokenTurn] = []
    /// The recogniser's confidence per learner turn of 3+ words this call (numbers only), for the poorly heard recap.
    private var heardConfidence: [Double] = []
    /// Turns before this index came before the lesson.
    private var lessonTurnStart = 0

    // MARK: Silence ladder (spec_silence_ladder.md)

    /// The silence ladder for the current wait: after her question, a nod, "Take your time", an offer
    /// to ask it another way, then the hints (A1/A2) or a bulb pulse (SilenceLadder.swift).
    private var ladder = SilenceLadder()
    private var ladderArmed = false
    /// A turn started during the wait; if it's dropped (a TV, "umm"), the wait carries on.
    private var ladderHeld = false
    private var ladderQuiet = false          // her line had no question: pulse only
    private var ladderElapsed = 0.0          // seconds of eligible quiet since her line ended
    private var ladderTickAt: Date?
    private var ladderTask: Task<Void, Never>?
    private var ladderSpeaking = false       // a ladder line is being synthesized or played
    private var ladderAsked: SilenceLadder.Mode?  // she offered to ask again; the next learner turn answers it
    private var rephrased = false            // the next arm is after a rephrase/repeat
    private var slowerOnce = false           // the next spoken reply is one speed step slower (not saved)
    private var replayedLast = false         // the last turn was a repeat request answered with her line again
    private var missedLast = false           // she said "Sorry, I missed that" and no words have come since (MissedTurn)
    private var missedCount = 0              // times she has said it this call
    private var wrappedUp = false            // she has said the call length's wrap-up this call (CallLength)
    /// Waits in this lesson that reached the last rung (for the persona ladder, item 7).
    private(set) var ladderTops = 0
    /// The ladder's last rung: ContentView bounces the bulb when this changes.
    private(set) var hintNudge = 0
    /// A ladder line being said, for the caption area (not in `lines`, not in the recap).
    private(set) var ladderCaption: String?
    /// ContentView's cue card is up (its minute of preparation is meant to be quiet).
    var cardUp = false
    private var ladderMode: SilenceLadder.Mode {
        if holdMode || ladderQuiet { return .quiet }
        return [.friendly, .realistic, .tough][min(max(watchLevel, 0), 2)]
    }
    private var ladderLevel: SilenceLadder.Level {
        .init(cefr: (lesson?.level ?? ProgressStore.shared.progress.level)?.rawValue)
    }
    /// One speed step slower than the setting, for the reply after a "yes" to the ladder's offer.
    private var slower: Float {
        (SpeakingSpeed.current().stepped(.slower) ?? .current()).voiceSpeed(a1: lesson?.level == .a1)
    }
    private(set) var goalsMet: Set<String> = []
    /// The lesson's conditions were met and she's saying (or has said) its closing line; the call carries on.
    private(set) var lessonDone = false
    /// Her closing line has finished: the completion moment ("Lesson done", one pulse, a success
    /// haptic), then her next-lesson line as herself (lesson_start_end_ux.md 4.1).
    private(set) var lessonFinished = false
    /// "Lesson done" stays in the header for 2 s after a finished lesson ends, then the call timer
    /// fades back (no snap when the learner talks over the next offer).
    private(set) var doneHold = false
    private var doneHoldTask: Task<Void, Never>?
    /// The lesson after the finished one (the header menu keeps it after the chips expire).
    private(set) var nextLesson: Lesson?
    /// The learner said no to this next lesson in the call (the recap doesn't offer it again).
    private var declinedNext: String?
    /// A goal just ticked, shown briefly in the call.
    private(set) var lastTicked: Lesson.Goal?
    /// A short note in the goals slot for 3 s: the first goal at the switch ("Next: …"), or what's
    /// missing once the time is up ("Talk 20 s more"). Each once per lesson.
    private(set) var peek: String?
    private var peekTask: Task<Void, Never>?
    private var missingShown = false
    /// Chat dividers at the lesson's edges: "Lesson · Tell me about yourself", "Lesson done", "Lesson
    /// stopped", before the line at `index`.
    struct Mark: Identifiable { let id = UUID(); let index: Int; let text: String }
    private(set) var marks: [Mark] = []
    /// After a call: the one recap (the call's last lesson, or the free-talk recap).
    var recap: CallRecap?
    /// The last lesson that ended in this call, with the learner's lines in it, for the recap at hang-up.
    private var endedLesson: (recap: CallRecap, said: [String])?
    /// A lesson ran at some point in this call (then only the lesson recap, as before).
    private var hadLesson = false
    /// The recap during the call (RecapAhead.swift; speed_budget.md 2): the learner's lines are checked six at a
    /// time as the call goes, for the scene the recap at hang-up would be about, so hang-up waits for the batch
    /// still running and the lines after it, not for the whole recap. Apple's model only (`reviewAhead`).
    private var ahead = RecapAhead(scene: "")
    private var aheadTask: Task<Void, Never>?

    /// A lesson she offered (chips under the captions or at the end of the chat), until the learner's
    /// next turn answers it. `mention`: a suggestion after the learner named one ("I have an interview
    /// tomorrow"); `auto`: the lesson started by itself (Settings) and the chip offers to just chat.
    struct Offer: Equatable {
        typealias Kind = OfferKind
        let lesson: Lesson
        let kind: Kind
    }
    private(set) var offer: Offer?
    private var offerExpiry: Task<Void, Never>?
    /// Lessons already suggested from a mention this call (each once).
    private var mentioned: Set<String> = []
    private var callName = "Maya"
    private var turnsSinceTick = 0
    private var turnsSinceSteer = 0
    private var judging = false
    private var lessonTimer: Task<Void, Never>?
    private var clip: ClipPlayer?
    private var clipTask: Task<Void, Never>?
    /// The recap line playing now, if any (tap again stops it).
    private(set) var playingLine: String?

    /// Seconds since the call started.
    var elapsed: Double { startedAt.map { Date().timeIntervalSince($0) } ?? 0 }
    /// Settings > Listening > Speaking Speed (or "slow down" in a call), a step slower for beginners.
    private var speed: Float { SpeakingSpeed.current().voiceSpeed(a1: lesson?.level == .a1) }

    /// Settings > Start Practice Automatically (UserDefaults, so Reset clears it).
    static let autoPracticeKey = "autoPractice"

    /// Starts a call. It opens as free talk; on the first call of the day her greeting offers the
    /// next lesson (or, with Start Practice Automatically, starts it). `practise`: a call placed from
    /// the recap (Try again, Next lesson), which starts that lesson right after the greeting.
    func start(practise: Lesson? = nil) async {
        // Timing (delight_without_friction.md 5.1): where the wait between the tap and her first word goes.
        let t0 = Date()
        var mark = t0
        func lap() -> Double { defer { mark = Date() }; return Date().timeIntervalSince(mark) }
        callTap = (t0, voice != nil && voice?.isFallback == false && vad != nil && smartTurn != nil)
        stopClip()  // a long-press hello still playing: the call never waits for it
        waveOnNext = false
        coach = nil
        coachShown = nil
        hintsOpenedSelf = false
        coachCallIndex = PracticeLogStore.shared.log.calls.count
        do {
            notice = nil
            let brainFor = { (failed: Bool) in
                BrainPick.choose(wantsSmarter: self.brainChoice == .smarter, smarterReady: ModelStore.shared.state == .ready,
                                 physicalMemory: ProcessInfo.processInfo.physicalMemory, apple: Self.appleBrainAvailable,
                                 basicReady: ModelStore.basic.state == .ready, smarterFailed: failed)
            }
            let useSmarter = brainFor(false) == .smarter
            // No Apple Intelligence on this phone: the Basic brain (downloaded once) instead.
            if brainFor(false) == nil {
                phase = .failed(Self.appleBrainProblem)
                return
            }
            if let warming {  // the start screen (or the Welcome sheet) is already loading it
                phase = .loading("Getting ready…")
                await warming.value
                self.warming = nil
            }
            let meter = Task { [weak self] in
                let start = Self.modelBytes()
                while !Task.isCancelled {
                    self?.downloadedMB = Int((Self.modelBytes() - start) / 1_000_000)
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            defer { meter.cancel() }
            phase = .loading("Step 1 of 4: speech recognition model…")
            try await Transcriber.prepare()
            if vad == nil {
                phase = .loading("Step 2 of 4: voice detection…")
                vad = try await VadManager()
            }
            if smartTurn == nil {  // separately: the tune step may have loaded voice detection already
                phase = .loading("Step 3 of 4: end-of-sentence detection…")
                smartTurn = try await SmartTurn.load()
            }
            let modelSecs = lap()
            if let v = voice, !v.isFallback, v.name != voiceId {
                v.name = voiceId  // Kokoro already holds every voice (Voice.load preloads them all): no reload
            } else if voice == nil || voice?.name != voiceId || voice?.isFallback == true {
                let who = Persona.voices.first { $0.id == voiceId }?.name ?? "Maya"
                phase = .loading("Step 4 of 4: \(who)'s voice (first time only)…")
                voice = try await Voice.load(voice: voiceId)
            }
            let voiceSecs = lap()
            let name = Persona.voices.first { $0.id == voiceId }?.name ?? "Maya"
            if voice?.isFallback == true { notice = "\(name)'s voice didn't load. Using an iPhone voice for now." }
            // Her greeting: an offer on the first call of the day (not after two declines in a row,
            // for 3 days; later calls too with an interview or exam goal), or the lesson straight away with Start Practice Automatically.
            let progress = ProgressStore.shared.progress
            let firstEver = progress.days.isEmpty && progress.lessons.isEmpty
            let goal = progress.learnerGoal
            // The learner's name and goal for every brain; the name also biases the recogniser.
            let brainNote = Persona.learnerNote(progress.learnerName, goal: goal?.brainNote)
            Transcriber.vocabulary = Transcriber.words(learner: progress.learnerName, characters: Persona.voices.map(\.name))
            let days = progress.goalDaysLeft()
            let pick = LessonCatalog.shared.pick(completed: progress.completed, goal: goal, daysLeft: days)
            let lastGreeting = UserDefaults.standard.string(forKey: "lastGreeting")
            var greeting = Persona.greeting(name: name, voice: voiceId, last: lastGreeting,
                                            returning: progress.offers?.lastCallDay != nil)
            var autoLesson = practise
            var offerNow: Offer?
            var followedUp = false
            if let practise {
                let retry = (ProgressStore.shared.record(practise.id)?.attempts ?? 0) > 0
                greeting = Practice.again(practise, retry: retry)
            } else if let goal, let d = days, d < 0 {
                // The interview or exam day has passed: "How did it go?", once (the date is cleared).
                greeting = Practice.followUp(goal, days: d, today: Date())
                followedUp = true
            } else if progress.firstCallToday(), let pick {
                if UserDefaults.standard.bool(forKey: Self.autoPracticeKey) {
                    autoLesson = pick
                    greeting = Practice.autoStart(pick, name: name, firstEver: firstEver,
                                                  lead: goal.flatMap { Practice.lead($0, days: days) })
                } else if progress.offerDue() {
                    let tried = (ProgressStore.shared.record(pick.id)?.attempts ?? 0) > 0
                    greeting = goal.map { Practice.goalOffer(pick, goal: $0, days: days, name: name, firstEver: firstEver, triedBefore: tried) }
                        ?? Practice.offer(pick, name: name, firstEver: firstEver, triedBefore: tried)
                    offerNow = Offer(lesson: pick, kind: .start)
                }
            } else if let goal, goal.event != nil, let pick, progress.laterOfferDue() {
                // A later call today with an interview or exam ahead: offer its next lesson again,
                // unless they said no today or offers are paused (goal_carryover.md).
                let tried = (ProgressStore.shared.record(pick.id)?.attempts ?? 0) > 0
                greeting = Practice.goalReturn(pick, goal: goal, triedBefore: tried)
                offerNow = Offer(lesson: pick, kind: .start)
            }
            if autoLesson == nil, offerNow == nil {
                UserDefaults.standard.set(greeting, forKey: "lastGreeting")  // never the same opener two calls running
            }
            variety = ChatVariety(voice: voiceId, greeting: greeting)
            ProgressStore.shared.update {
                $0.callStarted()
                if followedUp { $0.goalFollowedUp() }
            }
            callName = name
            stopClip()
            brain = nil
            usingSmarter = false
            if useSmarter {
                // A 4B model needs ~3 GB; check there's room (with Kokoro and speech running).
                if os_proc_available_memory() > 3_200_000_000 || llamaBrain != nil {
                    phase = .loading("Loading the Smarter brain…")
                    let path = ModelStore.shared.fileURL.path
                    let t0 = Date(), free = os_proc_available_memory()
                    llamaBrain = nil
                    do {
                        // `-forceSmarterFail YES` makes the load throw, to test the fall back on the phone.
                        if UserDefaults.standard.bool(forKey: "forceSmarterFail") { throw CocoaError(.fileReadCorruptFile) }
                        llamaBrain = try await Task.detached {
                            try LlamaBrain(modelPath: path, name: name, goal: brainNote, greeting: greeting, firstCap: Brain.smarterFirstCap)
                        }.value
                        brain = llamaBrain
                        usingSmarter = true
                    } catch {
                        // Never end the call over it: Standard (or Basic) with a notice (BrainPick).
                        llamaBrain = nil
                        let fallback = brainFor(true)
                        print("brain: Smarter couldn't load (\(error.localizedDescription)), using \(fallback?.rawValue ?? "nothing")")
                        if let fallback { notice = BrainPick.fallbackNotice(fallback, noRoom: false) }
                    }
                    print(String(format: "timing: Smarter load %.2f s, free memory %d -> %d MB%@", Date().timeIntervalSince(t0),
                                 free / 1_000_000, os_proc_available_memory() / 1_000_000, usingSmarter ? "" : " (failed)"))
                } else if let fallback = brainFor(true) {
                    print("brain: no room for Smarter (free memory \(os_proc_available_memory() / 1_000_000) MB), using \(fallback.rawValue)")
                    notice = BrainPick.fallbackNotice(fallback, noRoom: true)
                }
            } else {
                llamaBrain = nil  // free its memory
            }
            if brain == nil && !Self.appleBrainAvailable && ModelStore.basic.state == .ready {
                phase = .loading("Loading the Basic brain…")
                let path = ModelStore.basic.fileURL.path
                llamaBrain = nil
                llamaBrain = try await Task.detached {
                    try LlamaBrain(modelPath: path, name: name, goal: brainNote, greeting: greeting, contextSize: 2048, thinkingModel: true)
                }.value
                brain = llamaBrain
            }
            if brain == nil {
                guard Self.appleBrainAvailable else {
                    phase = .failed("Apple Intelligence is off.")
                    return
                }
                brain = Brain(name: name, goal: brainNote, greeting: greeting)
            }
            hints.backend = brain is LlamaBrain ? .canned : .apple
            let brainSecs = lap()
            self.lesson = nil
            lessonStartedAt = nil
            endedLesson = nil
            hadLesson = false
            ahead = RecapAhead(scene: "")
            aheadTask?.cancel()  // a batch from the last call: its answer is for another batch now, so ignored
            offer = nil
            mentioned = []
            applyLevel()
            hints.reset()
            hints.phrases = []
            hints.warmUp(level: hintLevel)
            // A new call is a new conversation: nothing carries over from the last one.
            lines = []
            safetyCard = nil
            calmCall = false
            turnLog = []
            heardConfidence = []
            lessonTurnStart = 0
            schedule = []
            revealTask?.cancel()
            revealTask = nil
            partial = ""
            mayaStoppedAt = .distantPast
            spokenSeconds = 0
            goalsMet = []
            lessonDone = false
            lessonFinished = false
            doneHold = false
            nextLesson = nil
            declinedNext = nil
            lastTicked = nil
            peek = nil
            marks = []
            captionSkip = 0
            recap = nil
            turnsSinceTick = 0
            turnsSinceSteer = 0
            holdMode = UserDefaults.standard.bool(forKey: "holdToTalk")
            lastPrompt = nil
            lostReply = nil
            lastTurnEnd = nil
            resumedTurn = false
            holding = false
            learnerFloor = VoiceLevel.current().map { $0 - TurnGate.marginDb }
            quietDrops = 0
            replyTimes = []
            callHintsOpened = 0
            callHintVerbatim = 0
            callBargeIns = 0
            callHintsBase = hints.generatedTotal
            callLessons = []
            callCompleted = []
            micTip = false
            micTipShown = false
            let audio = AudioIO()
            let (frames, sink) = AsyncStream<[Float]>.makeStream(bufferingPolicy: .unbounded)
            let muteFlag = self.muteFlag
            audio.onMic = { [weak self] samples in
                guard muteFlag.get().isEmpty else { return }
                sink.yield(samples)
                let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
                Task { @MainActor in self?.updateLevel(Double(rms)) }
            }
            audio.onPause = { [weak self] in Task { @MainActor in self?.audioWasPaused() } }
            audio.onResume = { [weak self] in Task { @MainActor in self?.audioResumed() } }
            audio.onLost = { [weak self] in Task { @MainActor in self?.audioLost() } }
            audio.onMutedSpeech = { [weak self] in Task { @MainActor in self?.mutedSpeech() } }
            try audio.start()
            print(String(format: "timing: call start: models %.2f s, voice %.2f s, brain %.2f s, audio %.2f s",
                         modelSecs, voiceSecs, brainSecs, lap()))
            self.audio = audio
            audioPaused = false
            startedAt = Date()
            callStartedAt = startedAt
            muted = false
            listener = Task.detached { [weak self] in await self?.listen(frames) }
            ladder = SilenceLadder()
            disarmLadder()
            ladderAsked = nil
            rephrased = false
            slowerOnce = false
            replayedLast = false
            missedLast = false
            missedCount = 0
            wrappedUp = false
            ladderTops = 0
            ladderCaption = nil
            ladderTask?.cancel()
            ladderTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                    self?.ladderTick()
                    self?.lengthTick()
                }
            }
            if let autoLesson {
                startLesson(autoLesson, lead: greeting, great: false)
                if practise == nil { show(Offer(lesson: autoLesson, kind: .auto)) }
            } else {
                speakGreeting(Persona.pieces(greeting))  // her first word waits only for the first sentence
                if let offerNow { show(offerNow) }
            }
        } catch {
            // A first call that couldn't download its models is almost always no internet.
            phase = .failed(Self.firstDownloadNeeded
                ? "Couldn't download voices. Check your internet."
                : "Couldn't start the call: \(error.localizedDescription)")
            end()
        }
    }

    /// Loading what every call needs while the start screen is up (delight_without_friction.md 5.2).
    private var warming: Task<Void, Never>?

    /// Loads speech recognition, voice detection, Smart Turn and Kokoro (plus one synthesis, Kokoro's first-run
    /// cost) while the start screen is up, so a tap on Call gets her first word in about 2 s; `start()` waits
    /// for it instead of loading. Never a Qwen brain: on an 8 GB iPhone those load only when a call needs them.
    /// A failed warm-up leaves `start()` to load as before. Safe to call often. `download`: also before the
    /// first download (the Welcome questions are on screen), with the `downloadedMB` meter.
    func warmUp(download: Bool = false) {
        guard warming == nil, !inCall, download || !Self.firstDownloadNeeded, !needsBasic,
              ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else { return }
        let id = voiceId, speed = self.speed
        warming = Task { [weak self] in
            let t0 = Date(), free = os_proc_available_memory()
            let meter = download ? Task { [weak self] in
                let start = Self.modelBytes()
                while !Task.isCancelled {
                    self?.downloadedMB = Int((Self.modelBytes() - start) / 1_000_000)
                    try? await Task.sleep(for: .seconds(1))
                }
            } : nil
            defer { meter?.cancel() }
            do {
                try await Transcriber.prepare()
                guard let self else { return }
                if self.vad == nil { self.vad = try await VadManager() }
                if self.smartTurn == nil { self.smartTurn = try await SmartTurn.load() }
                if self.voice == nil || self.voice?.isFallback == true { self.voice = try await Voice.load(voice: id) }
                _ = try? await self.voice?.synthesize("Hi there, good to see you.", speed: speed)
                print(String(format: "timing: warm-up %.2f s, free memory %d -> %d MB", Date().timeIntervalSince(t0),
                             free / 1_000_000, os_proc_available_memory() / 1_000_000))
            } catch {
                print("warm-up: \(error.localizedDescription) (the call loads it instead)")
            }
            self?.warming = nil
        }
    }

    /// The start screen or the Welcome sheet is loading the call (`warmUp`).
    var isWarming: Bool { warming != nil }

    private var voiceWarming: Task<Void, Never>?

    /// The voice's first run at a new length is slow (2.4 s on the Mac after install; speed_budget.md 3), and
    /// `warmUp` runs one length only. So while she says a fixed line (the greeting first), once its pieces are
    /// made, a dummy piece of each size her replies come in (Persona.voiceWarmUps) is synthesised and thrown
    /// away, once per loaded voice. Skipped like `warmUp` on a hot phone, and with the system voice (nothing to
    /// warm). It stops when the learner is heard or she starts a reply, and carries on at her next fixed line.
    private func warmVoiceLengths() {
        guard let voice, !voice.isFallback, voiceWarming == nil, inCall, voice.warmedLengths < Persona.voiceWarmUps.count,
              ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else { return }
        let speed = self.speed
        voiceWarming = Task { [weak self] in
            let t0 = Date()
            var times: [String] = []
            for text in Persona.voiceWarmUps.dropFirst(voice.warmedLengths) {
                guard let self, self.inCall, !self.hearing, self.phase != .thinking else { break }
                let t = Date()
                guard (try? await voice.synthesize(text, speed: speed)) != nil else { break }
                voice.warmedLengths += 1
                times.append(String(format: "%d words %.2f s", text.split(separator: " ").count, Date().timeIntervalSince(t)))
            }
            print(String(format: "timing: voice warm-up %.2f s while she speaks (%@; %d of %d lengths done)", Date().timeIntervalSince(t0),
                         times.joined(separator: ", "), voice.warmedLengths, Persona.voiceWarmUps.count))
            self?.voiceWarming = nil
        }
    }

    /// Smoothed mic level for the meter, updated at most ~15 times a second.
    private var lastLoud = Date.distantPast
    private func updateLevel(_ rms: Double) {
        guard Date().timeIntervalSince(lastLevelUpdate) > 0.066 else { return }
        lastLevelUpdate = Date()
        micLevel = micLevel * 0.5 + min(1, rms * 12) * 0.5
        // Only a voice at the learner's level counts (any voice while hold-to-talk is held).
        let learner = holdMode || learnerFloor.map { TurnGate.db(rms: Float(rms)) >= $0 } ?? true
        if rms * 12 > 0.15 && learner {
            lastLoud = Date()
            voiceActive = true
        } else if Date().timeIntervalSince(lastLoud) > 0.4 {
            voiceActive = false
        }
    }

    /// Voice detection for the "Tune to your voice" step (loaded once and kept, like in a call).
    func voiceDetector() async throws -> VadManager {
        if let warming { await warming.value }  // the first download may be fetching it right now
        if let vad { return vad }
        let loaded = try await VadManager()
        vad = loaded
        return loaded
    }

    /// Settings > Reset Saybol: back to a fresh install. Deletes every downloaded model (brains,
    /// voices, voice and end-of-sentence detection) and the app's settings, and drops anything still
    /// loaded, so the next call downloads what it needs again. The system's speech recognition model
    /// is iOS's own and stays.
    func resetEverything() {
        guard !inCall else { return }
        ModelStore.shared.cancel()
        ModelStore.basic.cancel()
        brain = nil
        llamaBrain = nil
        warming?.cancel()
        warming = nil
        voice = nil
        vad = nil
        smartTurn = nil
        let fm = FileManager.default
        let roots: [URL?] = [fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                     fm.urls(for: .cachesDirectory, in: .userDomainMask).first, fm.temporaryDirectory]
        for root in roots.compactMap({ $0 }) {
            (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil))?.forEach { try? fm.removeItem(at: $0) }
        }
        ModelStore.shared.delete()
        ModelStore.basic.delete()
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        brainChoice = .standard
        ProgressStore.shared.reset()
        PracticeLogStore.shared.reset()
        RecapCacheStore.shared.reset()
        InterviewReminder.sync()  // the setting and the date are gone: nothing stays pending
        lesson = nil
        notice = nil
        phase = .idle
    }

    /// Settings > What {name} Remembers > Forget Everything About Me: the learner's files and personal
    /// settings go (Remembered.forgetFiles / forgetKeys); the downloaded models and other settings stay.
    func forgetLearner() {
        guard !inCall else { return }
        Remembered.forget(root: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                          defaults: .standard)
        ProgressStore.shared.reset()
        PracticeLogStore.shared.reset()
        RecapCacheStore.shared.reset()
        InterviewReminder.sync()  // the date and the reminder's key are gone: the pending one is cancelled
    }

    /// The voices and speech tools (~140 MB, from Hugging Face) aren't on the phone yet, so the next
    /// call downloads them first. Checked by folder, not by name: FluidAudio picks its own file names.
    static var firstDownloadNeeded: Bool {
        guard let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return true }
        let fluid = root.appendingPathComponent("fluidaudio/Models")
        let hasVoices = !((try? FileManager.default.contentsOfDirectory(atPath: fluid.path)) ?? []).isEmpty
        let hasTurn = FileManager.default.fileExists(atPath: root.appendingPathComponent("smart-turn/smart_turn.mlmodelc").path)
        return !(hasVoices && hasTurn)
    }

    /// Bytes of models the app downloaded (Application Support). Not Caches: iOS keeps its own
    /// compiled copies of the voice models there (e5rt cache, a fresh one per app install), which
    /// isn't a download and made "Downloaded" read 11 GB.
    nonisolated static func modelBytes() -> Int64 {
        bytes(in: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask))
    }

    /// iOS's compiled-model cache plus unfinished download pieces in tmp; iOS clears these when
    /// space runs low, and Reset deletes them.
    nonisolated static func cacheBytes() -> Int64 {
        bytes(in: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
              + [FileManager.default.temporaryDirectory])
    }

    nonisolated private static func bytes(in roots: [URL]) -> Int64 {
        var total: Int64 = 0
        for root in roots {
            guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { continue }
            for case let url as URL in files {
                total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        return total
    }

    var isLoading: Bool { if case .loading = phase { return true } else { return false } }

    func end() {
        let wasInCall = inCall
        lessonTimer?.cancel()
        lessonTimer = nil
        ladderTask?.cancel()
        ladderTask = nil
        disarmLadder()
        ladderSpeaking = false
        ladderAsked = nil
        ladderCaption = nil
        cardUp = false
        offer = nil
        offerExpiry?.cancel()
        listener?.cancel()
        hearing = false
        replyTask?.cancel()
        replyTask = nil
        revealTask?.cancel()  // stop revealing the last reply's words
        revealTask = nil
        schedule = []
        partial = ""
        showPartial = false
        hints.cancel()
        hints.close()
        hintTask?.cancel()
        hintTask = nil
        hintPlaying = false
        holding = false
        micTip = false
        coach = nil
        notice = nil  // it was about this call
        avatar.interrupt()
        let callSeconds = elapsed
        startedAt = nil
        audio?.stop()
        audio = nil
        if case .failed = phase {} else { phase = .idle }
        if wasInCall { finishCall(seconds: callSeconds) }
    }

    /// Saves the call's speaking time for the day count and ends a lesson still running (saving its
    /// attempt); then the recap for the call's last lesson, if the learner said enough in it, or
    /// after a call that stayed free talk, the light "say it better" recap (ChatTips).
    private func finishCall(seconds: Double) {
        let spoken = spokenSeconds
        ProgressStore.shared.update { $0.addSpoken(spoken) }
        let times = firstWordTimes.sorted()
        let firstWord = CallLog.median(times)
        let replies = times.count
        firstWordTimes = []
        if !times.isEmpty {
            print(String(format: "timing: call first word median %.2f s, p90 %.2f s over %d replies",
                         times[times.count / 2], times[min(times.count - 1, Int(Double(times.count) * 0.9))], times.count))
        }
        if lesson != nil { endLesson() }
        let logged = logCall(seconds: seconds, spoken: spoken, replies: replies, firstWord: firstWord)
        let days = ProgressStore.shared.progress.daysSpoken
        guard let ended = endedLesson else { return finishChat(seconds: seconds, spoken: spoken, days: days, logged: logged) }
        endedLesson = nil
        var result = ended.recap
        let said = ended.said
        result.daysSpoken = days
        result.clearLine = SayBetter.clearLine(said, isWord: LessonJudge.isWord)
        result.note = SpeechHabits.note(lines: said, interview: result.lesson?.lesson.coachesLength ?? false)
        recap = result
        guard let lesson = result.lesson?.lesson else { return }
        let llama = brain is LlamaBrain ? llamaBrain : nil
        let confidence = heardConfidence
        let version = recapVersion(llama: llama)
        let known = RecapCacheStore.shared.known(said, version, scene: lesson.id)
        let running = aheadTask
        Task { [weak self] in
            let early = await self?.checkedAhead(running, scene: lesson.id)
            let r = await LessonJudge.sayItBetter(said, lesson: lesson, llama: llama, confidence: confidence, known: known,
                                                  early: early?.early ?? [:], doubted: early?.doubted ?? [])
            let pairs = r.pairs
            if !pairs.isEmpty {
                ProgressStore.shared.update { $0.lessons[lesson.id]?.lastBetter = pairs.map { [$0.said, $0.better] } }
            }
            PracticeLogStore.shared.addRecapHits(r.hits, call: logged)
            guard let self, self.recap?.id == result.id else { return }
            self.recap?.skipped = r.skipped
            self.recap?.unsure = r.unsure
            self.recap?.better = pairs
            RecapCacheStore.shared.remember(r.checked, version, scene: lesson.id)  // shown: kept for the next recap
            // Interview lessons: the longest answer of 30+ words, rewritten now / before / next.
            guard lesson.isInterview, let answer = said.max(by: { $0.split(separator: " ").count < $1.split(separator: " ").count }),
                  let upgrade = await LessonJudge.upgrade(answer, facts: said, llama: llama),
                  self.recap?.id == result.id else { return }
            self.recap?.upgrade = upgrade
        }
        pairsTimeout(result.id)
    }

    /// One record in practice_log.json: numbers, lesson ids and the brain word, never what was said. Returns
    /// the record's date, which the recap's cache hits are added under (PracticeLogStore.addRecapHits).
    private func logCall(seconds: Double, spoken: Double, replies: Int, firstWord: Double?) -> Date {
        let turns = lines.filter { $0.fromLearner && !$0.text.isEmpty }.count
        let entry = CallLog(date: callStartedAt ?? Date().addingTimeInterval(-seconds), seconds: seconds,
                            spoken: spoken, turns: turns, ownTurns: max(0, turns - callHintVerbatim),
                            hintsOpened: callHintsOpened, hintVerbatim: callHintVerbatim,
                            lessons: callLessons, completed: callCompleted,
                            brain: usingSmarter ? "smarter" : (brain is LlamaBrain ? "basic" : "standard"),
                            replies: replies, firstWord: firstWord,
                            replyAfter: CallLog.median(replyTimes),
                            bargeIns: callBargeIns, droppedTurns: quietDrops,
                            routes: CallLog.routes(turnLog), echoRetries: brain?.takeEchoRetries() ?? 0,
                            hintsGenerated: max(0, hints.generatedTotal - callHintsBase))
        PracticeLogStore.shared.append(entry)
        return entry.date
    }

    /// What the recap cache's verdicts are tied to: the code rules, and the brain that checks the lines (its word,
    /// its model, whether the second check runs, the recap prompts). Any change drops the cache (RecapCache.use).
    private func recapVersion(llama: LlamaBrain?) -> RecapCache.Version {
        let word = llama == nil ? "standard" : (usingSmarter ? "smarter" : "basic")
        let model = llama == nil ? ProcessInfo.processInfo.operatingSystemVersionString
            : (usingSmarter ? ModelStore.smarterSpec.url.absoluteString : ModelStore.basicSpec.url.absoluteString)
        let example = LessonJudge.example.map { "\($0.0) -> \($0.1 ?? "OK")" }
        let prompts = [LessonJudge.instructions(nil, apple: llama == nil), LessonJudge.verifyInstructions,
                       LessonJudge.useGrammar ? "grammar" : "no grammar"] + example
        return RecapCache.Version(rules: RecapCache.rulesVersion,
                                  brain: RecapCache.brainVersion(brain: word, model: model, checked: Self.appleBrainAvailable, prompts: prompts))
    }

    /// The free-talk recap: the same correction pipeline as lessons (rules, model, filters) over the
    /// learner's lines, with no scene. Nothing is saved: the pairs and the transcript live on the screen only.
    private func finishChat(seconds: Double, spoken: Double, days: Int, logged: Date) {
        let kept = Safety.withoutSafetyTurns(lines, learner: \.fromLearner, flagged: \.safety)
        let said = kept.filter(\.fromLearner).map(\.text)
        let pref = ChatTips.current()
        let words = said.reduce(0) { $0 + $1.split(separator: " ").count }
        guard ChatTips.shows(pref, hadLesson: hadLesson, learnerTurns: said.count, spoken: spoken, learnerWords: words) else { return }
        var result = CallRecap(voiceId: voiceId, name: callName, seconds: seconds, spoken: spoken, asks: pref.asks)
        result.transcript = kept.filter { !$0.text.isEmpty }.map { CallRecap.Turn(fromLearner: $0.fromLearner, text: $0.text) }
        result.turns = TurnTally.count(turnLog)
        result.daysSpoken = days
        result.clearLine = SayBetter.clearLine(said, isWord: LessonJudge.isWord)
        result.note = SpeechHabits.note(lines: said, interview: false)
        recap = result
        let llama = brain is LlamaBrain ? llamaBrain : nil
        let confidence = heardConfidence
        let version = recapVersion(llama: llama)
        let known = RecapCacheStore.shared.known(said, version, scene: "")
        let running = aheadTask
        Task { [weak self] in
            let early = await self?.checkedAhead(running, scene: "")
            let r = await LessonJudge.sayItBetter(said, lesson: nil, llama: llama, confidence: confidence, known: known,
                                                  early: early?.early ?? [:], doubted: early?.doubted ?? [])
            PracticeLogStore.shared.addRecapHits(r.hits, call: logged)
            guard let self, self.recap?.id == result.id else { return }
            self.recap?.skipped = r.skipped
            self.recap?.unsure = r.unsure
            self.recap?.better = r.pairs
            RecapCacheStore.shared.remember(r.checked, version, scene: "")  // shown: kept for the next recap
        }
        pairsTimeout(result.id)
    }

    /// The learner's lines the recap would be about if the call ended now, as endLesson and finishChat collect
    /// them, with the lesson (nil: a call that stayed free talk). Nil once a lesson has ended and the call went
    /// back to free talk (that lesson's lines are fixed). A last line she hasn't answered yet is left out: the
    /// learner's next words may still join it.
    private func recapLinesNow() -> (said: [String], lesson: Lesson?)? {
        guard lesson != nil || !hadLesson else { return nil }
        let part = lesson == nil ? lines : Array(lines.suffix(from: min(lessonLineStart, lines.count)))
        var kept = Safety.withoutSafetyTurns(part, learner: \.fromLearner, flagged: \.safety)
        if kept.last?.fromLearner == true { kept.removeLast() }
        return (kept.filter(\.fromLearner).map(\.text), lesson)
    }

    /// Starts the next batch of the recap during the call, if six lines are waiting and one may start
    /// (RecapAhead). Called when she has finished a line (the hints for it are written by then) and when the
    /// learner starts talking; `respond` cuts a batch still running when the turn ends, so her reply never
    /// waits for it. Apple's model only (Standard): it runs out of process, in a session of its own. A Qwen
    /// brain isn't asked mid-call: LlamaBrain.answer clears the call's history from its KV cache, so on Basic
    /// and Smarter the whole recap still runs at hang-up.
    private func reviewAhead(learnerTalking: Bool) {
        guard inCall, aheadTask == nil, brain is Brain, let now = recapLinesNow() else { return }
        let scene = now.lesson?.id ?? ""
        if ahead.scene != scene { ahead = RecapAhead(scene: scene) }  // another lesson: its lines start again
        let hot = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        guard ahead.mayStart(brain: .apple, learnerTalking: learnerTalking, thinking: replyTask != nil && !replyWritten, hot: hot)
        else { return }
        let known = RecapCacheStore.shared.known(now.said, recapVersion(llama: nil), scene: scene)
        guard let batch = ahead.due(now.said, known: Set(known.keys)) else { return }
        ahead.started(batch)
        let lesson = now.lesson
        aheadTask = Task { [weak self] in
            let t0 = Date()
            let r = await LessonJudge.reviewAhead(batch, lesson: lesson, llama: nil)
            let cut = Task.isCancelled
            guard let self else { return }
            self.aheadTask = nil
            self.ahead.finished(batch, fixes: r.fixes, doubted: r.doubted, failed: r.failed, cut: cut)
            print(String(format: "timing: recap batch %.1f s for %d lines during the call (%@)", Date().timeIntervalSince(t0),
                         batch.count, cut ? "cut short, the turn ended" : r.failed ? "failed" : "kept"))
        }
    }

    /// What the batches during the call found for `scene`, once the one still running at hang-up (`running`)
    /// has finished: the recap waits for it rather than asking its lines again.
    private func checkedAhead(_ running: Task<Void, Never>?, scene: String) async -> RecapAhead {
        if let running {
            let t0 = Date()
            await running.value
            print(String(format: "timing: recap waited %.1f s for the batch still running", Date().timeIntervalSince(t0)))
        }
        return ahead.scene == scene ? ahead : RecapAhead(scene: scene)
    }

    /// The pairs can take a while on a slow phone: after 30 s the screen says there's nothing to fix
    /// instead of spinning (pairs that arrive later still fill in).
    private func pairsTimeout(_ id: UUID) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(CallRecap.pairsTimeout))
            guard let self, self.recap?.id == id, self.recap?.better == nil else { return }
            self.recap?.better = []
        }
    }

    // MARK: - Lessons

    /// Once a second in a lesson call: when the lesson is complete, wait for a natural gap (she's
    /// quiet, the learner isn't talking), then she says the closing line alone and progress is saved
    /// at once. When it ends: the completion moment, and 0.8 s later her next-lesson line as herself
    /// with the chips. The call carries on until the learner ends it.
    /// Time up but not complete: what's missing shows once in the goals slot.
    private func lessonTick() {
        guard let lesson, inCall, !lessonDone else { return }
        if !missingShown, let missing = lesson.missing(elapsed: lessonElapsed, spoken: lessonSpoken, goalsMet: goalsMet.count) {
            missingShown = true
            showPeek(missing)
        }
        guard lesson.isComplete(elapsed: lessonElapsed, spoken: lessonSpoken, goalsMet: goalsMet.count) else { return }
        guard phase == .listening, replyTask == nil, partial.isEmpty, !voiceActive, !hintPlaying,
              Date().timeIntervalSince(mayaStoppedAt) > 1 else { return }
        lessonDone = true
        let goals = goalsMet.count, spoken = lessonSpoken
        ProgressStore.shared.update { $0.markCompleted(lesson, goals: goals, spoken: spoken) }
        nextLesson = LessonCatalog.shared.next(after: lesson.id, completed: ProgressStore.shared.progress.completed,
                                               goal: ProgressStore.shared.progress.learnerGoal)
        let closer = Lesson.named(lesson.closer, callName)
        brain?.said(closer)
        speakGreeting([closer], inBrain: true) { [weak self] in self?.lessonCompleted(offer: true) }
    }

    /// The closer has ended (or was cut off: then no offer line, the learner is talking): "Lesson
    /// done" in the header, the divider in the chat, then after 0.8 s her line as herself.
    private func lessonCompleted(offer: Bool) {
        guard let lesson, lessonDone, !lessonFinished else { return }
        lessonFinished = true
        peek = nil
        marks.append(Mark(index: lines.count, text: "Lesson done"))
        guard offer else { return }
        let next = nextLesson
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.8))
            // The learner started talking in the gap: they're chatting, no offer.
            guard let self, self.inCall, self.lesson?.id == lesson.id, self.phase == .listening,
                  self.replyTask == nil, self.partial.isEmpty, !self.voiceActive else { return }
            let goal = ProgressStore.shared.progress.learnerGoal
            self.speakGreeting([next.map { Practice.nextOffer($0, goal: goal) } ?? Practice.noNext])
            if let next { self.show(Offer(lesson: next, kind: .next)) }
        }
    }

    /// A note in the goals slot for 3 s.
    private func showPeek(_ text: String) {
        peek = text
        peekTask?.cancel()
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, self?.peek == text { self?.peek = nil }
        }
    }

    /// The level that sets pacing, hints and her speed: the lesson's, else the learner's (B1 if unset).
    private func applyLevel() {
        let level = lesson?.level ?? ProgressStore.shared.progress.level
        hintLevel = HintLevel(cefr: level?.rawValue ?? "B1")
        pacing = TurnPacing(patience: .current(), beginner: level == .a1 || level == .a2,
                            highStakes: lesson?.highStakes ?? false)
        // How closely she watches: friendly in free talk and everyday lessons, a realistic (neutral)
        // interviewer in interview and exam lessons.
        watchLevel = lesson?.highStakes == true && !calmCall ? 1 : 0
        avatar.level(watchLevel)
    }
    /// 0 friendly, 1 realistic, 2 tough but polite (Web/avatar.js LEVELS).
    private var watchLevel = 0
    /// At level 1+ her first word comes at least this long after the turn ended, so the noting glance
    /// shows; at level 0 nothing waits. The pipeline's median is already ~1.1 s, so this rarely adds time.
    private var minReplyGap: Double { [0, 1.2, 1.6][watchLevel] }

    /// The same call turns into `next`: the brain starts again from the lesson's instructions (nothing
    /// from before carries over) while she says the bridge line and the lesson's opener, and the
    /// clock, goals, pacing, hints and recap count from now. The character stays the one called.
    /// `lead`: a line she says first (the greeting, when the lesson starts with the call).
    /// `great`: the learner said yes (a chip, "yes", a spoken request), so the bridge starts "Great,".
    func startLesson(_ next: Lesson, lead: String? = nil, great: Bool) {
        guard inCall, let brain else { return }
        hush()
        if lesson != nil { endLesson() }  // another lesson was running: its attempt is saved
        hideOffer()
        doneHoldTask?.cancel()
        doneHold = false
        marks.append(Mark(index: lines.count, text: "Lesson · \(next.title)"))
        ProgressStore.shared.update { $0.offerAccepted() }
        lesson = next
        callLessons.append(next.id)
        lessonStartedAt = Date()
        hadLesson = true
        spokenAtLessonStart = spokenSeconds
        lessonLineStart = lines.count
        lessonTurnStart = turnLog.count
        ladderTops = 0
        goalsMet = []
        lessonDone = false
        lessonFinished = false
        nextLesson = nil
        declinedNext = nil
        missingShown = false
        lastTicked = nil
        turnsSinceTick = 0
        turnsSinceSteer = 0
        lastPrompt = nil
        lostReply = nil
        resumedTurn = false
        applyLevel()
        // The first goal peeks for 3 s while she says the bridge (not with a cue card: that is the task).
        if next.card == nil, let first = next.goals.first { showPeek("Next: \(Lesson.named(first.text, callName))") }
        hints.reset()
        hints.phrases = next.phrases.map { HintOption(intent: .repair, starter: "", frame: "", full: $0.text) }
        hints.warmUp(level: hintLevel)
        let opener = Lesson.named(next.opener, callName)
        let bridge = next.bridge(great: great && lead == nil)
        variety = nil
        brain.restart(lesson: next, name: callName, opening: Practice.switchPrompt(next),
                      greeting: bridge + " " + opener)
        speakGreeting((lead.map { [$0] } ?? []) + [bridge, opener], beats: true)
        lessonTimer?.cancel()
        lessonTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.lessonTick()
            }
        }
        print("lesson: switched to \(next.id)")
    }

    /// The lesson is over (finished, stopped, another one started, or the call ended): its attempt is
    /// saved, and what the recap shows is kept (its lines, goals and time since it started).
    private func endLesson() {
        guard let lesson else { return }
        let seconds = lessonElapsed, spoken = lessonSpoken, goals = goalsMet.count
        let completed = lessonDone || lesson.isComplete(elapsed: seconds, spoken: spoken, goalsMet: goals)
        if completed { callCompleted.append(lesson.id) }
        ProgressStore.shared.update { $0.finishAttempt(lesson, completed: completed, goals: goals, spoken: spoken) }
        let part = Safety.withoutSafetyTurns(Array(lines.suffix(from: min(lessonLineStart, lines.count))),
                                             learner: \.fromLearner, flagged: \.safety).filter { !$0.text.isEmpty }
        let said = part.filter(\.fromLearner).map(\.text)
        if completed || said.count >= 3 {
            let next = LessonCatalog.shared.next(after: lesson.id, completed: ProgressStore.shared.progress.completed,
                                                 goal: ProgressStore.shared.progress.learnerGoal)
            var result = CallRecap(voiceId: voiceId, name: callName, seconds: seconds, spoken: spoken)
            result.lesson = CallRecap.LessonPart(lesson: lesson, completed: completed, goalsMet: goalsMet, next: next,
                                                 nextDeclined: next != nil && declinedNext == next?.id)
            result.transcript = part.map { CallRecap.Turn(fromLearner: $0.fromLearner, text: $0.text) }
            result.turns = TurnTally.count(Array(turnLog.suffix(from: min(lessonTurnStart, turnLog.count))))
            endedLesson = (result, said)
        }
        if inCall {
            if lessonFinished {
                // "Lesson done" holds 2 s more, then the call timer fades back.
                doneHold = true
                doneHoldTask?.cancel()
                doneHoldTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { self?.doneHold = false }
                }
            } else if !completed {
                marks.append(Mark(index: lines.count, text: "Lesson stopped"))
            }
        }
        print("lesson: \(lesson.id) ended (\(completed ? "complete" : "practised"), \(goals) goals, \(Int(spoken)) s spoken)")
        self.lesson = nil
        lessonStartedAt = nil
        lessonTimer?.cancel()
        lessonTimer = nil
        goalsMet = []
        lessonDone = false
        lessonFinished = false
        nextLesson = nil
        lastTicked = nil
        peek = nil
        peekTask?.cancel()
        hints.phrases = []
        applyLevel()
    }

    /// Back to free talk in the same call: the lesson (if any) ends, the brain starts again as the
    /// friendly partner, and she says `line`.
    private func backToChat(saying line: String) {
        hush()
        hideOffer()
        if lesson != nil { endLesson() }
        brain?.restart(lesson: nil, name: callName, opening: Practice.chatPrompt, greeting: line)
        variety = ChatVariety(voice: voiceId, greeting: line)
        speakGreeting([line])
    }

    /// A lesson picked from the header menu.
    func practise(_ next: Lesson) {
        guard next.id != lesson?.id else { return }
        startLesson(next, great: false)
    }

    /// "Stop Lesson" in the header menu.
    func stopPractice() {
        guard lesson != nil else { return }
        backToChat(saying: Practice.stopped(spoken: lessonSpoken))
    }

    /// The "Start lesson" / "Next lesson" / "Try …?" chip.
    func acceptOffer() {
        guard let offer else { return }
        startLesson(offer.lesson, great: true)
    }

    /// The "Just chat" chip.
    func declineOffer() {
        guard let offer else { return }
        if offer.kind == .start { ProgressStore.shared.update { $0.offerDeclined() } }
        if offer.kind == .next { declinedNext = offer.lesson.id }
        if offer.kind == .mention { return hideOffer() }
        backToChat(saying: Practice.declined)
    }

    private func show(_ new: Offer) {
        offer = new
        offerExpiry?.cancel()
        // Only the first-call offer waits for an answer; the others go after 20 s (OfferKind.expiry).
        guard let expiry = new.kind.expiry else { return }
        offerExpiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(expiry))
            if !Task.isCancelled, self?.offer == new { self?.offer = nil }
        }
    }

    private func hideOffer() {
        offer = nil
        offerExpiry?.cancel()
    }

    /// The learner's finished line, before the brain sees it: an answer to her offer, a request to
    /// practise a lesson, or to stop one. True if it was handled here (she says a fixed line and the
    /// brain doesn't answer it). Anything else goes to the brain as usual; a lesson only mentioned
    /// shows a suggestion chip.
    private func practiceTurn(_ text: String, alternatives: [String] = []) -> Bool {
        let catalog = LessonCatalog.shared
        let completed = ProgressStore.shared.progress.completed
        if let offer {
            hideOffer()
            if offer.kind == .start || offer.kind == .next {
                let said = intent(text, alternatives, "offer") { Practice.answer($0) != .other }
                let answer = Practice.answer(said)
                if answer == .yes {
                    startLesson(offer.lesson, great: true)
                    return true
                }
                // Only a no counts toward pausing the offers ("hi Maya" over her greeting doesn't).
                if offer.kind == .start, answer == .no { ProgressStore.shared.update { $0.offerDeclined() } }
                if offer.kind == .next, answer == .no { declinedNext = offer.lesson.id }
                if Practice.isBareNo(said) {
                    backToChat(saying: Practice.declined)
                    return true
                }
            }
        }
        if lessonFinished, lesson != nil {
            // Talk after the finished lesson (over her offer, after it expired, or with no next
            // lesson): free talk again, and the new brain answers it.
            let herLine = lines.last { !$0.fromLearner }?.text ?? ""
            endLesson()
            brain?.restart(lesson: nil, name: callName, opening: Practice.chatPrompt, greeting: herLine)
            variety = ChatVariety(voice: voiceId, greeting: herLine)
        }
        if lesson != nil, Practice.wantsStop(intent(text, alternatives, "stop") { Practice.wantsStop($0) }) {
            backToChat(saying: Practice.stopped(spoken: lessonSpoken))
            return true
        }
        if let wanted = Practice.request(text, in: catalog.ordered, completed: completed), wanted.id != lesson?.id {
            startLesson(wanted, great: true)
            return true
        }
        if lesson == nil, let named = Practice.mention(text, in: catalog.ordered, completed: completed),
           mentioned.insert(named.id).inserted {
            show(Offer(lesson: named, kind: .mention))
        }
        return false
    }

    /// What an intent check acts on: the turn, or for a short turn the recogniser's alternative that passes
    /// (Intent.choose), logged with both strings. Never used for words that are shown, judged or answered.
    private func intent(_ text: String, _ alternatives: [String], _ what: String, where check: (String) -> Bool) -> String {
        guard let chosen = Intent.choose(text, alternatives: alternatives, where: check) else { return text }
        if chosen != text { print("intent: alternative used (\(what)): \"\(text)\" -> \"\(chosen)\"") }
        return chosen
    }

    /// The learner asked her to speak slower or faster: one step, saved as the setting. True if the
    /// turn was only that (she answers with a fixed line at the new speed, the brain never sees it).
    private func speedTurn(_ text: String) -> Bool {
        guard let request = SpeakingSpeed.request(text, name: callName) else { return false }
        let next = SpeakingSpeed.current().stepped(request.change)
        if let next { UserDefaults.standard.set(next.rawValue, forKey: SpeakingSpeed.key) }
        print("speed: \(SpeakingSpeed.current().rawValue)\(request.alsoAsks ? " (and a question)" : "")")
        guard !request.alsoAsks else { return false }
        speakGreeting([SpeakingSpeed.line(request.change, moved: next != nil)])
        return true
    }

    /// She stops talking at once (a chip or a switch): her bubble keeps only the words heard, and any
    /// reply being written is dropped. The caller starts the brain again, so its history doesn't matter.
    private func hush() {
        disarmLadder()
        ladderSpeaking = false
        ladderCaption = nil
        ladderAsked = nil
        replyTask?.cancel()
        replyTask = nil
        revealTask?.cancel()
        revealTask = nil
        let now = Date()
        let heardCount = schedule.prefix { $0.at <= now }.count
        if heardCount < schedule.count, let last = lines.last, !last.fromLearner {
            if heardCount == 0 {
                lines.removeLast()
            } else {
                lines[lines.count - 1].text = schedule.prefix(heardCount).map(\.word).joined(separator: " ") + "…"
            }
        }
        schedule = []
        if audio?.isSpeaking == true {
            avatar.interrupt()
            audio?.stopPlayback()
            mayaStoppedAt = Date()
        }
        speaking = .other
        replyWritten = true
        phase = .listening
    }

    /// Goals met by the learner's line (keywords), and a plain steer for the brain when no goal has
    /// ticked for 3 turns (at most once every 3 turns; more makes her pushy).
    private func steer(for text: String) -> String? {
        guard let lesson else { return nil }
        if !tick(Lesson.goalsMet(by: text, in: lesson.bankGoals)) { turnsSinceTick += 1 }  // a bank's keywords too
        turnsSinceSteer += 1
        guard !lessonDone, turnsSinceTick >= 3, turnsSinceSteer >= 3 else { return nil }
        turnsSinceSteer = 0
        if let next = lesson.goals.first(where: { !goalsMet.contains($0.id) }) {
            return "For reference, the scene still needs the learner to: \(Lesson.named(next.text, callName).lowercased())."
        }
        return "For reference, keep the scene going with a new question for the learner."
    }

    /// Adds newly met goals; true if any was new.
    @discardableResult
    private func tick(_ ids: Set<String>) -> Bool {
        let new = ids.subtracting(goalsMet)
        guard let lesson, !new.isEmpty else { return false }
        goalsMet.formUnion(new)
        turnsSinceTick = 0
        let shown = lesson.goals.first { new.contains($0.id) }
        lastTicked = shown
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if self?.lastTicked == shown { self?.lastTicked = nil }
        }
        return true
    }

    /// Goals the keywords missed, checked by Apple's model in its own short session after her reply
    /// is written (so it never delays it). Standard brain only: the Qwen brains run one generation at
    /// a time, and the small one judges poorly.
    private func judge(_ line: String, herLine: String) {
        guard let lesson, brain is Brain, !judging, line.split(separator: " ").count >= 3 else { return }
        let open = lesson.goals.filter { $0.judge && !goalsMet.contains($0.id) }
        guard !open.isEmpty else { return }
        judging = true
        let name = callName
        Task { [weak self] in
            let done = await LessonJudge.check(open, name: name, herLine: herLine, learnerLine: line)
            guard let self else { return }
            self.judging = false
            if self.inCall, self.lesson?.id == lesson.id { self.tick(done) }
        }
    }

    /// Plays a recap line in the call's voice (the call is over, so no mic). Tapping the playing
    /// line again stops it.
    func speakOnce(_ text: String) {
        guard !inCall, let voice else { return }
        let again = playingLine == text
        stopClip()
        guard !again else { return }
        playingLine = text
        let speed = self.speed
        clipTask = Task { [weak self] in
            guard let (samples, _) = try? await voice.synthesize(text, speed: speed), !Task.isCancelled, let self else { return }
            let clip = self.clip ?? ClipPlayer()
            self.clip = clip
            clip.play(samples)
            try? await Task.sleep(for: .seconds(Double(samples.count) / Voice.sampleRate + 0.2))
            if !Task.isCancelled, self.playingLine == text { self.playingLine = nil }
        }
    }

    /// Long-press on a face: she waves and says a short hello in her own voice (a voice preview). Start screen
    /// only, never in a call or while one starts; Call cuts it (`start` stops the clip first).
    private var hellosSaid = 0
    func sayHello() {
        guard !inCall, !isLoading, let voice, let line = Persona.hello(voiceId, turn: hellosSaid) else { return }
        hellosSaid += 1
        stopClip()
        voice.name = voiceId  // Kokoro holds every voice; the system voice picks hers by name too
        avatar.hello()
        let speed = self.speed
        clipTask = Task { [weak self] in
            guard let (samples, visemes) = try? await voice.synthesize(line, speed: speed), !Task.isCancelled, let self else { return }
            let clip = self.clip ?? ClipPlayer()
            self.clip = clip
            clip.play(samples)
            self.avatar.say(visemes, heardAt: Date())
        }
    }

    func stopClip() {
        clipTask?.cancel()
        clipTask = nil
        clip?.stop()
        clip = nil
        playingLine = nil
    }

    // MARK: - Listening (off the main actor)

    /// Voice detection works in 256 ms chunks; TurnGate decides what they mean (research:
    /// text_sync_barge_in.md, tv_background_voices.md). When Maya is quiet, a turn starts after ~0.5 s
    /// of speech at the learner's level (~0.8 s while she's thinking, since it cancels her reply).
    /// While she talks, some of her own voice leaks from the iPhone speaker back into the mic, so an
    /// interruption is confirmed in two steps: on speech she lowers her volume and transcribes; she
    /// stops once there are 2 words that aren't what she just said, spoken at the learner's level.
    /// At the first pause Smart Turn guesses whether the sentence is finished; with the words so far
    /// that sets how long she waits (TurnPacing: ~1 s after a finished sentence, up to ~3-4 s after
    /// "umm" or "went to the"). A turn mostly quieter than the learner (a TV, people nearby) or only
    /// fillers is ignored.
    nonisolated private func listen(_ frames: AsyncStream<[Float]>) async {
        guard let (vad, smartTurn, level, hold, holdFlag, pacing) = await MainActor.run(body: {
            () -> (VadManager, SmartTurn, Float?, Bool, LatestText, TurnPacing)? in
            guard let v = self.vad, let s = self.smartTurn else { return nil }
            return (v, s, VoiceLevel.current(), self.holdMode, self.holdFlag, self.pacing)
        }) else { return }
        let transcriber = Transcriber()
        let heard = LatestText()
        transcriber.onPartial = { text in
            if heard.get().isEmpty && !text.isEmpty { print("listen: first words") }
            heard.set(text)
            Task { @MainActor in if self.showPartial { self.partial = text } }
        }

        let chunkSize = 4_096
        var pending: [Float] = []
        var state = await vad.makeStreamState()
        // The 2-3 speech chunks it takes to start a turn plus ~1 s before them, so the learner's
        // first syllables aren't lost.
        let preRollSize = chunkSize * TurnGate.preRollChunks
        var preRoll: [Float] = []
        var turnAudio: [Float] = []
        var startedWhilePlaying = false  // her audio was still coming out when this turn began
        var turnStartedAt = Date()
        var tailPeak: Float?
        var candidateShown = false  // this candidate's words show (she had finished when it began)
        var hearingNow = false
        var gate = TurnGate(level: level, pacing: pacing)
        if let level {
            let samples = VoiceLevel.enrolled() != nil ? "tuned"
                : "turns " + VoiceLevel.samples().map { String(format: "%.1f", $0) }.joined(separator: " ")
            print(String(format: "learner level %.1f dB (%@)", level, samples))
        }
        print(String(format: "pacing step %d: %.2f s after a finished sentence, up to %.2f s mid-thought",
                     pacing.step, TurnPacing.quick[pacing.step], TurnPacing.stuck[pacing.step]))
        await transcriber.prewarm()
        #if DEBUG
        let trace = TurnTrace.Writer(level: level, hold: hold, now: Date().timeIntervalSinceReferenceDate)  // numbers only
        if let url = trace.url { print("trace: \(url.lastPathComponent)") }
        #endif

        for await frame in frames {
            if Task.isCancelled { break }
            pending += frame
            while pending.count >= chunkSize {
                let chunk = Array(pending.prefix(chunkSize))
                pending.removeFirst(chunkSize)
                guard let result = try? await vad.processStreamingChunk(
                    chunk, state: state, config: .default, returnSeconds: true, timeResolution: 2) else { continue }
                state = result.state
                let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))
                let (mayaTalking, thinking, pace, sinceEnd) = await MainActor.run {
                    (self.mayaTalking, self.replyTask != nil, self.resumedTurn ? self.pacing.resumed : self.pacing, self.sinceHerEnd)
                }
                // Her echo after her sound ends, for tuning echoWindow: the loudest chunk in the 1 s
                // after it, while nobody has started talking.
                if sinceEnd >= 0 && sinceEnd < 1 {
                    if gate.mode == .idle { tailPeak = max(tailPeak ?? -120, TurnGate.db(rms: rms)) }
                } else if let peak = tailPeak, sinceEnd >= 1 {
                    print(String(format: "echo: tail peak %.1f dB in the 1 s after her line (learner level %@)",
                                 peak, gate.level.map { String(format: "%.1f dB", $0) } ?? "unknown"))
                    tailPeak = nil
                }
                if gate.pacing != pace { gate.pacing = pace }  // a lesson started or ended mid-call
                // Always keep the last ~2 s, so a turn never starts with stale audio.
                if gate.mode != .turn { preRoll = Array((preRoll + chunk).suffix(preRollSize)) }
                if gate.mode != .idle { turnAudio += chunk }
                let text = gate.mode == .idle ? "" : heard.get()
                let words = Self.words(text)
                let mayaWords = gate.mode == .candidate ? await MainActor.run { self.mayaHeardWords(last: 3, hint: true) } : []
                let input = TurnGate.Chunk(prob: result.probability, rms: rms, mayaTalking: mayaTalking, thinking: thinking,
                                           words: words, text: text, mayaWords: mayaWords,
                                           held: hold ? !holdFlag.get().isEmpty : nil, now: Date().timeIntervalSinceReferenceDate)
                let wasEarly = gate.early
                let voiceBefore = (seconds: gate.speakingSeconds, share: gate.share)  // a no-words drop clears the counts
                #if DEBUG
                let levelIn = gate.level
                var finished: Bool?
                #endif
                let action = gate.step(input) {
                    let p = (try? smartTurn.probability(turnAudio)) ?? 1
                    print(String(format: "pause: smart turn %.2f after \"%@\"", p, text))
                    #if DEBUG
                    finished = p >= 0.5
                    #endif
                    return p >= 0.5
                }
                #if DEBUG
                // The recogniser's words as they are (the replay hides them while idle, as here) and the pacing
                // step before a resumed turn's extra one (the replay decides resumes itself).
                var traced = input
                traced.text = heard.get()
                traced.words = Self.words(traced.text)
                trace.write(traced, level: levelIn, step: await MainActor.run { self.pacing.step }, smartTurn: finished, action: action)
                #endif
                if action == .startCandidate { candidateShown = await MainActor.run { !self.mayaPlaying } }
                let hear = gate.hearing(mayaTalking: mayaTalking, candidateShown: candidateShown)
                if hear != hearingNow {
                    hearingNow = hear
                    await MainActor.run { self.hearing = hear }
                }
                // Sound at the learner's level that never became a turn: the only drop with no other line.
                if !gate.unheard.isEmpty {
                    let u = gate.unheard
                    print("listen: unheard \(u.count) chunks, prob " + u.map { String(format: "%.2f", $0.prob) }.joined(separator: " ")
                          + ", dB " + u.map { String(format: "%.0f", $0.db) }.joined(separator: " ")
                          + ", floor " + (gate.level.map { String(format: "%.0f", $0 - TurnGate.marginDb) } ?? "none"))
                }

                // The recogniser starts on the learner's first voiced chunk, with the pre-roll, so the
                // words are there when the turn starts; nothing shows until then (showPartial).
                if action == .none {
                    if gate.early && !wasEarly {
                        print("listen: recogniser started early")
                        heard.set("")
                        await transcriber.feed(preRoll)
                    } else if gate.early {
                        await transcriber.feed(chunk)
                    } else if wasEarly {
                        print("listen: early start dropped (no turn)")
                        await transcriber.cancel()
                        await transcriber.prewarm()
                    }
                }

                switch action {
                case .none:
                    continue
                case .startTurn, .startCandidate:
                    turnAudio = hold ? chunk : preRoll
                    turnStartedAt = Date()
                    startedWhilePlaying = !hold && action == .startCandidate ? await MainActor.run { self.mayaPlaying } : false
                    if wasEarly && action == .startTurn {
                        await transcriber.feed(chunk)  // it already has the pre-roll and every chunk since
                    } else {
                        if wasEarly { await transcriber.cancel() }  // she began talking: a candidate starts afresh
                        heard.set("")
                        await transcriber.feed(turnAudio)
                    }
                    if action == .startCandidate {
                        let after = await MainActor.run { self.sinceHerEnd }
                        print(String(format: "listen: candidate %.2f s after she stopped", after))
                        // Her voice dips and her face shows she heard (brows, eyes, calmer mouth).
                        await MainActor.run {
                            if self.ladderSpeaking {
                                self.cutLadderLine()
                                self.disarmLadder()
                            } else {
                                self.audio?.duck(true)
                                self.avatar.heard()
                            }
                            // She has finished (her echo window): the learner's words show at once
                            // ("I heard ..."), so even a dropped one doesn't look like a dead mic.
                            if !self.mayaPlaying { self.showPartial = true }
                        }
                    } else {
                        print("listen: turn started" + (wasEarly ? " (recogniser already running)" : ""))
                        let soFar = heard.get()
                        await MainActor.run {
                            self.learnerStarted()
                            if self.showPartial && !soFar.isEmpty { self.partial = soFar }  // the words so far, at once
                        }
                    }
                case .feed:
                    await transcriber.feed(chunk)
                    if gate.mode == .turn && gate.silentChunks == 1 && !hold {
                        // A natural pause: a small nod only if the words so far end a clause (never after "umm").
                        let kind = switch TurnPacing.tail(text) {
                        case .complete: "complete"
                        case .filler, .fillersOnly: "filler"
                        case .unfinished: "unfinished"
                        case .none: "none"
                        }
                        await MainActor.run { self.avatar.pause(kind) }
                    }
                    // A thinking pause: after ~1 s she looks back at the learner, waiting for them.
                    if gate.mode == .turn && gate.silentChunks == 4 && gate.patient && !hold {
                        print("pause: waiting (\"\(text)\")")
                        await MainActor.run { self.avatar.state("listening") }
                    }
                case .bargeIn:
                    await transcriber.feed(chunk)
                    print("barge-in: stop (heard \"\(words.joined(separator: " "))\"; \(gate.why))")
                    await MainActor.run {
                        self.learnerStarted()
                        self.audio?.duck(false)
                        self.avatar.relax()  // if she had already finished (no stop, so no nod)
                    }
                case .dropCandidate:
                    print("barge-in: ignored (heard \"\(words.joined(separator: " "))\"; \(gate.why))")
                    gate.turnUsed()
                    await transcriber.cancel()
                    await transcriber.prewarm()
                    await MainActor.run {
                        self.audio?.duck(false)
                        self.avatar.relax()
                        if self.showPartial {
                            self.partial = ""
                            self.showPartial = false
                        }
                    }
                case .dropTurn(let why):
                    let reason = switch why { case .quiet: "quieter voice"; case .noWords: "no words"; case .fillers: "only fillers" }
                    print(String(format: "ignored a turn (%@, %.0f%% at the learner's level, heard \"%@\")",
                                 reason, gate.share * 100, text))
                    gate.turnUsed()
                    preRoll = []
                    await transcriber.cancel()
                    await MainActor.run { self.turnIgnored(quiet: why == .quiet, fillers: why == .fillers) }
                    if why == .noWords {
                        // Long enough at the learner's level and not one word: she asks for it again (MissedTurn).
                        let missed = MissedTurn.Turn(words: words.count, seconds: voiceBefore.seconds, share: voiceBefore.share,
                                                     levelKnown: gate.level != nil, held: hold)
                        await MainActor.run { self.turnMissed(missed) }
                    }
                    await transcriber.prewarm()
                case .endTurn:
                    await transcriber.feed(chunk)
                    preRoll = []
                    let turnEnd = Date()
                    let pace = Double(gate.silentChunks) * TurnGate.chunkSecs  // quiet before the turn ended
                    print(String(format: "timing: learner stopped, turn end decided after %.2f s (pacing wait)", pace))
                    var text = await transcriber.finish()
                    let alternatives = transcriber.alternatives  // intent checks only
                    let confidence = transcriber.confidence
                    let asrSecs = Date().timeIntervalSince(turnEnd)
                    // Her words from just before the turn began (the pre-roll) to now.
                    let mayaWords = await MainActor.run { self.mayaHeardWords(last: Date().timeIntervalSince(turnStartedAt) + 1.5) }
                    let said = Self.words(text)
                    if TurnGate.herOwnWords(said, mayaWords: mayaWords, startedWhilePlaying: startedWhilePlaying) {
                        print("ignored a turn (her own words, heard \"\(text)\")")
                        text = ""  // her own voice picked up by the mic, not the learner
                    }
                    await MainActor.run { self.partial = "" }
                    // She was cut off by only "mm-hmm" or "yeah" (loud enough to stop her before the
                    // words were clear): a backchannel, not something to answer.
                    let cutHer = await MainActor.run { self.cutHer }
                    // The final words were only "umm" or "haan": nothing to answer.
                    if TurnPacing.isFillerOnly(text) || (cutHer && !hold && TurnGate.isBackchannel(said)) {
                        print("ignored a turn (only fillers or backchannels, heard \"\(text)\")")
                        await MainActor.run { self.turnIgnored(quiet: false, fillers: true) }
                    } else if !text.isEmpty {
                        // Only the learner's own voice counts as speaking time, not a TV behind it.
                        let spoken = gate.speakingSeconds
                        print(String(format: "turn: %.2f s spoken (%.2f s over 0.5), %d words", spoken, gate.learnerSeconds, said.count))
                        if let confidence {
                            print(String(format: "turn: recogniser confidence %.2f", confidence))
                            if said.count >= 3 { await MainActor.run { self.heardConfidence.append(confidence) } }
                        }
                        if !hold, let db = gate.turnDb {
                            VoiceLevel.record(turnDb: db, words: said.count, seconds: gate.learnerSeconds, startedDuringMaya: gate.startedDuringMaya)
                            gate.level = VoiceLevel.current()
                        }
                        let floor = gate.level.map { $0 - TurnGate.marginDb }
                        await MainActor.run {
                            self.learnerFloor = floor
                            self.respond(to: text, show: true, turnEnd: turnEnd, asrSecs: asrSecs, spoken: spoken, pace: pace,
                                         alternatives: alternatives)
                        }
                    } else {
                        if said.isEmpty { print("ignored a turn (no words from the recogniser)") }
                        // Her own echo and "umm" have words, so only a turn with none at all can ask (MissedTurn).
                        let missed = MissedTurn.Turn(words: said.count, seconds: gate.speakingSeconds, share: gate.share,
                                                     levelKnown: gate.level != nil, held: hold)
                        await MainActor.run {
                            self.showPartial = false
                            self.turnMissed(missed)
                        }
                    }
                    gate.turnUsed()
                    await transcriber.prewarm()
                }
            }
        }
        await transcriber.cancel()
    }

    nonisolated private static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
    }

    /// A turn was dropped (a quieter voice, talk too far away to make out, or only "umm"/"haan").
    /// Nothing is answered; if it had cancelled her reply (it began while she was preparing it), she
    /// answers the learner's earlier words after all instead of waiting in silence.
    /// After two quieter voices in a call, the call suggests Voice Isolation once.
    private func turnIgnored(quiet: Bool, fillers: Bool = false) {
        partial = ""
        showPartial = false
        // The wait carries on: after "umm" it counts again from the end of it (rungs already fired stay
        // fired); a quieter voice or no words change nothing.
        if ladderHeld, phase == .listening, replyTask == nil {
            ladderHeld = false
            ladderArmed = true
            ladderTickAt = nil
            if fillers { ladderElapsed = 0 }
        }
        if quiet { quietDrops += 1 }
        if quietDrops >= 2, !micTipShown, !MicMode.isolating {
            micTipShown = true
            micTip = true
        }
        if let prompt = lostReply, replyTask == nil {
            lostReply = nil
            resumedTurn = false
            respond(to: prompt, show: false)
        }
    }

    /// The learner clearly spoke and the recogniser gave no words (MissedTurn.asks): she asks for it again with
    /// a fixed line, said like a silence-ladder line (no bubble, no hints, not in the brain), so a "say that
    /// again" after it still replays her last real line and the brain's history is untouched. Never twice in a
    /// row. The wait for her question starts again from here, with the rungs already fired left fired.
    /// The voice in the turn isn't added to the speaking time: no words came, and the recap's pace divides by it.
    private func turnMissed(_ turn: MissedTurn.Turn) {
        guard inCall, replyTask == nil, audio?.isSpeaking != true, !muted, !audioPaused,
              MissedTurn.asks(turn, lastMissed: missedLast, asked: missedCount) else { return }
        missedLast = true
        missedCount += 1
        turnLog.append(SpokenTurn(route: .control, help: .none, kind: .missed))
        print(String(format: "learner: (missed: %.1f s of voice and no words; asked to say it again)", turn.seconds))
        if ladderHeld {
            ladderHeld = false
            ladderArmed = true
            ladderTickAt = nil
        }
        if ladderArmed { ladderElapsed = 0 }
        speakLadder(ladder.line("missed", from: MissedTurn.lines), reply: true)
    }

    private func avatarState() {
        switch phase {
        case .listening: avatar.state("listening")
        case .thinking: avatar.state("thinking")
        case .speaking: avatar.state("speaking")
        default: avatar.state("idle")
        }
    }

    /// Maya's voice is playing, or its sound ended under `echoWindow` ago (it can still echo in the
    /// room). Not while she's only thinking: then there's no echo, and talking just carries on the turn.
    private var mayaTalking: Bool {
        mayaPlaying || Date().timeIntervalSince(mayaStoppedAt) < Self.echoWindow
    }
    /// Voice processing leaves ~0.1-0.3 s of her echo after her sound ends; it was 1 s from a 100 ms
    /// poll of the scheduled end, which made prompt answers barge-in candidates (missed_first_words.md).
    /// Tune it with the `echo: tail peak` log on speaker and AirPods.
    static let echoWindow = 0.6
    /// When her sound actually stopped coming out: the end of the queued audio plus the output latency.
    private var herAudioEnd: Date {
        guard let audio, audio.playingUntil > .distantPast else { return Date() }
        return audio.playingUntil.addingTimeInterval(audio.outputLatency)
    }
    private var mayaStoppedAt = Date.distantPast
    /// Her audio is still coming out of the speaker (queued audio plus the output latency).
    private var mayaPlaying: Bool {
        guard let audio else { return false }
        return Date() < audio.playingUntil.addingTimeInterval(audio.outputLatency)
    }
    /// Seconds since her audio ended; negative while it still plays (for the log).
    private var sinceHerEnd: Double {
        guard let audio, audio.isSpeaking else { return Date().timeIntervalSince(mayaStoppedAt) }
        return Date().timeIntervalSince(audio.playingUntil)
    }
    private var showPartial = false  // only show live words once it's really the learner's turn
    /// Words Maya has actually said in the last few seconds, to recognise her own voice leaking into
    /// the mic. Not her whole queued reply: that made ordinary interruptions look like echo.
    /// `hint`: the hint clip's words count too (while a candidate is checked; never for the end-of-turn
    /// blank, since repeating the hint is the point).
    private func mayaHeardWords(last seconds: Double, hint: Bool = false) -> Set<String> {
        let now = Date()
        let heard = schedule + (hint ? hintSchedule : [])
        return Set(heard.filter { $0.at <= now && $0.at > now.addingTimeInterval(-seconds) }
            .map { $0.word.lowercased().filter { $0.isLetter || $0 == "'" } })
    }

    /// A phone call, Siri or an alarm took the audio: what was queued is gone, so she stops where she
    /// was, as on a barge-in (the brain keeps only the words that were heard), without counting one.
    private func audioWasPaused() {
        guard inCall, !audioPaused else { return }
        audioPaused = true
        if audio?.isSpeaking == true || replyTask != nil || ladderSpeaking {
            let bargeIns = callBargeIns
            learnerStarted()
            callBargeIns = bargeIns
            cutHer = false
            showPartial = false
        }
    }

    /// The audio is back on a rebuilt engine: listening again (the silence ladder counts from zero).
    private func audioResumed() {
        guard inCall else { return }
        audioPaused = false
        print("audio: back in the call")
    }

    /// The audio couldn't be brought back: the call ends with a short reason on the start screen.
    private func audioLost() {
        guard inCall else { return }
        phase = .failed("The call stopped because the phone needed its audio. Start a new one any time.")
        end()
    }

    /// Speech while muted (voice processing's own detector): a notice in the transient slot, at most
    /// every 20 s.
    private func mutedSpeech() {
        guard inCall, muted, Date().timeIntervalSince(mutedCueAt) > 20 else { return }
        mutedCueAt = Date()
        print("audio: speech while muted")
        notice = "You're muted. Tap Unmute to talk."
    }

    /// The learner started talking: if Maya is talking, she stops (barge-in).
    private func learnerStarted() {
        let waiting = ladderArmed
        disarmLadder()
        ladderHeld = waiting
        guard let audio else { return }
        defer {  // after anything of hers has been stopped
            brain?.learnerTalking()
            reviewAhead(learnerTalking: true)
        }
        showPartial = true
        // Talking over the hint clip (repeating it): the clip stops, nothing of hers is cut.
        if hintPlaying {
            hintTask?.cancel()
            hintTask = nil
            hintPlaying = false
            audio.stopPlayback()
        }
        if !hints.isOpen { hints.cancel() }
        cutHer = false
        // Over a ladder line (optional, so it just stops): not a barge-in, so cutHer stays false and a
        // "yes" said over the offer is still heard; the brain never had the line.
        if ladderSpeaking {
            cutLadderLine()
            return
        }
        if audio.isSpeaking || replyTask != nil {
            let wasSpeaking = audio.isSpeaking
            let hasBubble = revealTask != nil
            replyTask?.cancel()
            replyTask = nil
            revealTask?.cancel()  // the transcript stops at the word she reached
            revealTask = nil
            avatar.interrupt()
            audio.stopPlayback()
            if wasSpeaking { avatar.stopped() }  // a small nod: she heard you
            // What the learner actually heard: the words whose sound had started. The rest never
            // happened, for the chat, the echo check, the hints and the brain.
            let now = Date()
            let heardCount = schedule.prefix { $0.at <= now }.count
            let cut = heardCount < schedule.count || !replyWritten
            schedule = Array(schedule.prefix(heardCount))
            var heard = schedule.map(\.word).joined(separator: " ")
            if cut, let end = heard.last, !".!?".contains(end) {
                heard = heard.trimmingCharacters(in: CharacterSet(charactersIn: ",;:")) + "…"
            }
            if cut, speaking == .closer { lessonCompleted(offer: false) }  // the moment still happens, without her offer
            if cut {
                cutHer = wasSpeaking
                if wasSpeaking { callBargeIns += 1 }
                print("barge-in: she was cut off, heard \"\(heard)\"")
                if speaking != .other {
                    // Nothing of a reply heard: the brain forgets the learner's words too, and gets
                    // them again with what the learner says next.
                    if speaking == .reply, heardCount == 0 {
                        lostReply = lastPrompt
                        // Went on within 1.5 s of their turn's end: one answer, and more patience this time.
                        if let end = lastTurnEnd, TurnPacing.resumes(after: now.timeIntervalSince(end), heard: heard) {
                            resumedTurn = true
                            print(String(format: "turn: resumed %.2f s after it ended; one answer to both", now.timeIntervalSince(end)))
                        }
                    }
                    brain?.interrupted(heard: heardCount == 0 ? "" : heard)
                }
                if heardCount > 0 { hintsAfterCut(heard) }
            }
            speaking = .other
            // Her bubble ends at the word she reached; cut off before her first word: no bubble.
            if hasBubble, let last = lines.last, !last.fromLearner {
                if heardCount == 0 { lines.removeLast() } else { lines[lines.count - 1].text = heard }
            }
        }
        phase = .listening
    }

    // MARK: - Replying

    /// Maya opens the call with a fixed greeting using her name (it's also her first reply in
    /// the brain's history), so it's instant and always right.
    /// `inBrain`: the brain already has the line (a lesson's closing line, via `said`).
    /// `pieces` are said one after another in one bubble (a switch: the bridge line, then the opener);
    /// with `beats` the caption shows one piece at a time. `then` runs when she has finished (not
    /// when she was cut off).
    /// `hints: false` (a safety line): no reply hints and no silence ladder after it.
    private func speakGreeting(_ pieces: [String], inBrain: Bool = false, beats: Bool = false, hints: Bool = true, then: (() -> Void)? = nil) {
        guard let voice, let audio else { return }
        let speed = slowerOnce ? slower : self.speed
        slowerOnce = false
        speaking = inBrain ? .closer : .other
        replyWritten = true
        // A new bubble: the last reply's words are no longer hers to reveal in it.
        if revealTask == nil { schedule = [] }
        self.beats = beats
        replyTask = Task { [weak self] in
            var said: [String] = []
            for text in pieces {
                guard !Task.isCancelled, let (samples, visemes) = try? await voice.synthesize(text, speed: speed),
                      !Task.isCancelled, let self else { break }
                let start = audio.play(samples)
                if let tap = self.callTap {
                    self.callTap = nil
                    print(String(format: "timing: tap to first word %.2f s (warm: %@)", start.timeIntervalSince(tap.at), tap.warm ? "yes" : "no"))
                }
                self.scheduleWords(text, start: start, seconds: Double(samples.count) / Voice.sampleRate, visemes: visemes)
                self.phase = .speaking
                said.append(text)
            }
            guard !Task.isCancelled, let self else { return }
            self.warmVoiceLengths()  // her pieces are made: the voice is free while they play
            if hints, !said.isEmpty { self.prepareHints(for: said.joined(separator: " ")) }
            while !Task.isCancelled, audio.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled {
                self.replyTask = nil
                self.revealTask = nil
                self.speaking = .other
                self.mayaStoppedAt = self.herAudioEnd
                self.phase = .listening
                if hints { self.armLadder(after: said.joined(separator: " ")) }
                then?()
                self.reviewAhead(learnerTalking: false)
            }
        }
    }

    /// Spread a spoken piece's words over its audio (longer words take longer) and reveal them
    /// in the transcript as they are heard.
    /// `transcript: false` (a ladder line): the echo check and her mouth only, no chat line.
    private func scheduleWords(_ piece: String, start: Date, seconds: Double, visemes: [Voice.Viseme] = [], transcript: Bool = true) {
        let heard = start.addingTimeInterval(audio?.outputLatency ?? 0)  // when the sound reaches the ear
        let words = piece.split(separator: " ").map(String.init)
        if transcript, revealTask == nil { pieceStarts = [] }
        if transcript, beats { pieceStarts.append(schedule.count) }
        let weights = words.map { Double($0.count + 1) }
        let total = weights.reduce(0, +)
        var t = 0.0
        for (w, weight) in zip(words, weights) {
            schedule.append((w, heard.addingTimeInterval(t)))
            t += seconds * weight / total
        }
        avatar.say(visemes, heardAt: heard)
        if waveOnNext {
            waveOnNext = false
            avatar.wave(at: heard)
        }
        if transcript, revealTask == nil {
            captionSkip = 0
            lines.append(Line(fromLearner: false, text: ""))
            let index = lines.count - 1
            revealTask = Task { [weak self] in
                while !Task.isCancelled, let self {
                    let count = self.schedule.prefix { $0.at <= Date() }.count
                    let heard = self.schedule.prefix(count).map(\.word).joined(separator: " ")
                    if self.lines.indices.contains(index), self.lines[index].text != heard { self.lines[index].text = heard }
                    // Beats: the caption starts at the piece being said.
                    let skip = self.beats ? (self.pieceStarts.last { $0 < count } ?? 0) : 0
                    if self.captionSkip != skip { self.captionSkip = skip }
                    if self.replyTask == nil && heard.count >= self.schedule.map(\.word).joined(separator: " ").count { break }
                    try? await Task.sleep(for: .milliseconds(60))
                }
            }
        }
    }

    private static func help(_ match: HintMatch?) -> SpokenTurn.Help {
        switch match {
        case nil: .none
        case .verbatim?: .read
        case .adapted?, .own?: .used
        }
    }

    /// `alternatives`: the recogniser's other readings of the turn, only for the intent checks (Intent).
    private func respond(to heard: String, show: Bool, turnEnd: Date? = nil, asrSecs: Double = 0, spoken: Double = 0, pace: Double = 0,
                         alternatives: [String] = []) {
        guard let brain, let voice, let audio else { return }
        // "I'm Hersh." for Harsh: the stored name put back in a self-introduction, before the bubble,
        // the brain or anything else sees it (names aren't judged).
        let text = show ? NameRepair.fix(heard, name: ProgressStore.shared.progress.learnerName) : heard
        if text != heard { print("name: put the learner's name back in their introduction") }
        ladderHeld = false  // a real turn: the wait is over
        let afterReplay = replayedLast  // the turn before was a repeat request she answered with her line again
        if show { replayedLast = false }
        if show { missedLast = false }  // words came: she may ask again after a later miss
        // Self-harm, harm or violent role-play: decided by code before anything else sees the words
        // (safety_policy_offline.md 5.4). The hint log gets an empty line instead.
        let safety = show ? Safety.check(text) : nil
        let match = hints.learnerFinished(safety == nil ? text : "")
        if match != nil {
            callHintsOpened += 1
            if match == .verbatim { callHintVerbatim += 1 }
        }
        let help = Self.help(match)
        spokenSeconds += spoken
        let continued = show && lines.last?.fromLearner == true  // before the bubble is appended or merged
        // Kept talking while she was thinking (her reply was cancelled before a word): one bubble in
        // the chat, but the brain only gets the new words (it already has the earlier ones).
        if show, let last = lines.last, last.fromLearner {
            lines[lines.count - 1].text = last.text + " " + text
        } else if show {
            lines.append(Line(fromLearner: true, text: text))
        }
        if let safety {
            lines[lines.count - 1].safety = true
            turnLog.append(SpokenTurn(route: .control, help: help, kind: .safety))
            showPartial = false
            print("learner: (safety turn)")  // never the words
            hideOffer()
            let line = Safety.line(for: safety)
            brain.said(line)  // the brain hears her line, not the learner's
            speakGreeting([line], hints: false)
            if let title = Safety.cardTitle(for: safety) {
                safetyCard = SafetyCard(title: title, helpline: Helpline.for(region: Locale.current.region?.identifier))
            }
            calmCall = true
            watchLevel = 0
            avatar.level(0)
            return
        }
        if show, Intent.farewell(text) { waveOnNext = true }  // "bye": she waves back as her reply starts
        // "Slow down" / "speak faster": the speed changes at once and she says a fixed line at it; a
        // question said with it still goes on to the brain, which answers at the new speed.
        if show, speedTurn(intent(text, alternatives, "speed") { SpeakingSpeed.request($0, name: callName) != nil }) {
            turnLog.append(SpokenTurn(route: .control, help: help, kind: .speed))
            showPartial = false
            print("learner: \(text) (speed)")
            return
        }
        // "Is my English good?": an honest line from code with one thing they really said; every brain
        // flatters here. The brain hears it as her line.
        if show, let answer = Persona.englishCheck(text, recent: Safety.withoutSafetyTurns(lines, learner: \.fromLearner, flagged: \.safety)
            .filter(\.fromLearner).dropLast().suffix(8).map(\.text)) {
            turnLog.append(SpokenTurn(route: .control, help: help, kind: .englishCheck))
            showPartial = false
            print("learner: \(text) (english check)")
            brain.said(answer)
            speakGreeting([answer])
            return
        }
        // The answer to the ladder's "Want me to ask it another way?" (only the first turn after it).
        var ladderNote: String?
        var brainKind = TurnRoute.brain  // which path the brain's reply counts as in the practice log
        if show, let asked = ladderAsked {
            ladderAsked = nil
            let answer = intent(text, alternatives, "silence answer") { SilenceLadder.isYes($0) || SilenceLadder.isNo($0) }
            if SilenceLadder.isYes(answer) {
                print("learner: \(text) (silence: yes, ask again)")
                rephrased = true
                slowerOnce = true
                if asked == .friendly {
                    ladderNote = SilenceLadder.rephraseNote(lesson: lesson != nil)  // falls through to the brain
                    brainKind = .ladder
                } else if let q = SilenceLadder.lastQuestion(in: lines.last { !$0.fromLearner }?.text ?? "") {
                    turnLog.append(SpokenTurn(route: .control, help: help, kind: .ladder))
                    showPartial = false
                    speakGreeting([q])  // repeated as heard; no brain
                    return
                }
            } else if SilenceLadder.isNo(answer) {
                print("learner: \(text) (silence: no)")
                turnLog.append(SpokenTurn(route: .control, help: help, kind: .ladder))
                showPartial = false
                ladder.declined()
                ladderArmed = true  // only the last rung is left
                ladderTickAt = nil
                speakLadder(ladder.line("okay-\(asked)", from: SilenceLadder.okay(asked)), reply: true)
                return
            } else if lesson == nil, SilenceLadder.wantsOther(text) {
                ladderNote = variety?.note(for: text) ?? "For reference, the learner wants a different question. Move to a new topic."
            }
        }
        // "Sorry?" / "Pardon?" / "Say that again?" (SpeakingSpeed.lost, decided by code): her last line again,
        // as heard and one speed step slower, without the brain (ai_once_replay_as_code.md R1). The brain's
        // history already ends with that line and never gets this turn, so nothing is added to it; the line
        // is spoken as `.other`, so a barge-in over it leaves the history alone too. Before the lesson hooks,
        // so an offer or a finished lesson is still waiting, as it was, for the next turn. A second request
        // in a row, "I don't understand", or nothing to replay goes to the brain's simpler line below.
        let herIndex = lines.indices.last { !lines[$0].fromLearner }
        let replay = herIndex.flatMap { SpeakingSpeed.replayable(lines[$0].text) }
        let lost = show && ladderNote == nil
            ? SpeakingSpeed.lost(intent(text, alternatives, "didn't hear or understand") {
                  SpeakingSpeed.lost($0, name: callName, afterReplay: false, canReplay: true) != nil
              }, name: callName, afterReplay: afterReplay, canReplay: replay != nil && !continued && lostReply == nil)
            : nil
        if lost == .replay, let replay, let herIndex {
            turnLog.append(SpokenTurn(route: .control, help: help, kind: .repeatAsk))
            showPartial = false
            print("learner: \(text) (repeat: her last line again, slower)")
            replayedLast = true
            rephrased = true
            slowerOnce = true
            // A safety line is said again as one: no hints or silence ladder after it.
            let safetyLine = herIndex > 0 && lines[herIndex - 1].fromLearner && lines[herIndex - 1].safety
            speakGreeting(Persona.pieces(Brain.spokenOnly(replay)), hints: !safetyLine)
            return
        }
        // Yes to her offer, "let's practise an HR round", "stop the practice": handled without the brain.
        if show, practiceTurn(text, alternatives: alternatives) {
            turnLog.append(SpokenTurn(route: .control, help: help, kind: .practice))  // after: lands in a new lesson's slice, not counted
            showPartial = false
            print("learner: \(text) (practice)")
            return
        }
        // "I don't understand" / "What do you mean?", or a second "Sorry?" in a row: decided by code, not the
        // brain. Her last line again in simpler words (the ladder's rephrase path, its own note) and one
        // speed step slower for that reply, without changing the setting.
        // Her line was a question from the lesson's bank: its authored simpler line, slower, without the brain.
        if lost == .simpler, let herLine = lines.last(where: { !$0.fromLearner })?.text,
           let simpler = lesson?.bankQuestion(for: herLine)?.simpler {
            turnLog.append(SpokenTurn(route: .control, help: help, kind: .notUnderstood))
            showPartial = false
            print("learner: \(text) (didn't understand: the lesson's simpler line, slower)")
            rephrased = true
            slowerOnce = true
            brain.said(simpler)
            speakGreeting(Persona.pieces(simpler))
            return
        }
        if lost == .simpler {
            print("learner: \(text) (didn't understand: simpler, slower)")
            rephrased = true
            slowerOnce = true
            ladderNote = SilenceLadder.simplerNote(lesson: lesson != nil)
            brainKind = .notUnderstood
        }
        if show { turnLog.append(SpokenTurn(route: continued ? .continued : .brain, help: help, kind: continued ? .continued : brainKind)) }
        let herLine = lines.last { !$0.fromLearner }?.text ?? ""
        // A lesson with a question bank: her next authored question as the note (no bank: nil, as before).
        let note = ladderNote ?? steer(for: text) ?? lesson?.askNext(asked: variety?.asked ?? [], met: goalsMet)
            ?? variety?.note(for: text)
        let speed = slowerOnce ? slower : self.speed
        slowerOnce = false
        phase = .thinking
        aheadTask?.cancel()  // her reply comes first: a recap batch still running is cut short, its lines wait
        schedule = []
        beats = false
        // Her reply to the learner's earlier words was cut before a word was heard, so the brain
        // forgot them: it gets them again with these (never twice).
        let prompt = lostReply.map { $0 + " " + text } ?? text
        lastPrompt = prompt
        lostReply = nil
        resumedTurn = false
        if let turnEnd { lastTurnEnd = turnEnd }
        speaking = .reply
        replyWritten = false
        print("learner: \(text)")
        showPartial = false
        // A1/A2: at most two short sentences, whatever the brain writes (ReplyCap); B1/B2 and unset: three
        // and 40 words (LongCap). The level comes from the lesson, else the learner's (the same one applyLevel uses).
        // In free talk, a sentence correcting the learner's English or making up her own hometown or family goes
        // first (Persona.corrects, Persona.inventsLife).
        let name = callName
        let cap = Self.capped(brain.reply(to: prompt, note: note), level: lesson?.level ?? ProgressStore.shared.progress.level,
                              learner: text, freeTalk: lesson == nil)
        replyTask = Task { [weak self] in
            let askedAt = Date()
            var first = true
            var spokenPieces: [String] = []  // her whole reply, for the hints
            var replySecs = 0.0, longMarked = false  // her reply's sound so far, for mark B (a long reply)
            do {
                for try await raw in cap.stream {
                    if Task.isCancelled { break }
                    // She has already greeted the learner (call greeting or lesson opener): no "I'm Maya" again.
                    let piece = Persona.withoutIntro(raw, name: name, learner: text)
                    guard piece.contains(where: \.isLetter) else { continue }  // nothing to say aloud
                    print("maya: \(piece)")
                    let thinkSecs = Date().timeIntervalSince(askedAt)
                    let voiceStart = Date()
                    // One piece the voice can't say shouldn't throw away the whole reply.
                    guard let (samples, visemes) = try? await voice.synthesize(piece, speed: speed) else {
                        print("voice failed on piece: \(piece)")
                        continue
                    }
                    let voiceSecs = Date().timeIntervalSince(voiceStart)
                    if Task.isCancelled { break }
                    if first, let turnEnd, let floor = self?.minReplyGap, floor > Date().timeIntervalSince(turnEnd) {
                        let beat = floor - Date().timeIntervalSince(turnEnd)
                        print(String(format: "timing: beat %.2f s (noting floor)", beat))
                        try? await Task.sleep(for: .seconds(beat))
                        if Task.isCancelled { break }
                    }
                    let startsAt = audio.play(samples)
                    guard let self else { return }
                    if first, let turnEnd {
                        print(String(format: "reply after %.1fs (words %.1f, thinking %.1f, voice %.1f)",
                                     startsAt.timeIntervalSince(turnEnd), asrSecs, thinkSecs, voiceSecs))
                        let total = pace + startsAt.timeIntervalSince(turnEnd)
                        print(String(format: "timing: first word %.2f s after the learner stopped (wait %.2f, words %.2f, first piece %.2f, voice %.2f)",
                                     total, pace, asrSecs, thinkSecs, voiceSecs))
                        self.firstWordTimes.append(total)
                        self.replyTimes.append(startsAt.timeIntervalSince(turnEnd))
                    }
                    first = false
                    spokenPieces.append(piece)
                    let pieceSecs = Double(samples.count) / Voice.sampleRate
                    self.scheduleWords(piece, start: startsAt, seconds: pieceSecs, visemes: visemes)
                    self.phase = .speaking
                    replySecs += pieceSecs
                    if !longMarked, spokenPieces.count >= 2 || replySecs > 6 { longMarked = true; self.longReply += 1 }
                }
                if !Task.isCancelled { self?.replyWritten = true }
                self?.variety?.heard(spokenPieces.joined(separator: " "))
            } catch {
                // The brain itself failed. Say so out loud (never a silent line in the chat), but only
                // if she hadn't started this reply.
                print("reply failed (\(self?.usingSmarter == true ? "smarter" : "standard")): \(error)")
                guard let self, !Task.isCancelled, first else { return }
                let sorry = "Sorry, could you say that again?"
                if let (samples, visemes) = try? await voice.synthesize(sorry, speed: speed), !Task.isCancelled {
                    self.scheduleWords(sorry, start: audio.play(samples),
                                       seconds: Double(samples.count) / Voice.sampleRate, visemes: visemes)
                    self.phase = .speaking
                    spokenPieces = [sorry]
                }
                self.replyWritten = true
            }
            if !Task.isCancelled { self?.judge(prompt, herLine: herLine) }
            if !Task.isCancelled, !spokenPieces.isEmpty { self?.prepareHints(for: spokenPieces.joined(separator: " ")) }
            // Wait for the audio to finish, then it's the learner's turn.
            while !Task.isCancelled, audio.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled, let self {
                // The cap left words out: the brain keeps only what she said (a barge-in did this already
                // through learnerStarted, and cancelled this task).
                if cap.cut.on {
                    print("brain: reply cut in code (\(spokenPieces.joined(separator: " ").split(separator: " ").count) words said)")
                    brain.interrupted(heard: spokenPieces.joined(separator: " "))
                }
                self.replyTask = nil
                self.revealTask = nil
                self.speaking = .other
                self.mayaStoppedAt = self.herAudioEnd
                self.phase = .listening
                self.armLadder(after: spokenPieces.joined(separator: " "))
                self.reviewAhead(learnerTalking: false)
            }
        }
    }

    /// Set once the cap has left something out.
    final class CapFlag: @unchecked Sendable { var on = false }

    /// The brain's reply through `ReplyCap` (A1/A2) or `LongCap` (B1/B2, unset) for `level`, and in free talk
    /// without sentences that correct the learner or invent her a life (`ReplyChain.freeTalk`).
    private static func capped(_ reply: AsyncThrowingStream<String, Error>, level: Level?, learner: String, freeTalk: Bool)
        -> (stream: AsyncThrowingStream<String, Error>, cut: CapFlag) {
        let flag = CapFlag()
        var cap = ReplyChain(filters: (freeTalk ? ReplyChain.freeTalk(learner: learner) : []) + [ReplyChain.lengthCap(level)])
        let stream = AsyncThrowingStream<String, Error> { cont in
            let task = Task {
                do {
                    for try await piece in reply {
                        cap.pass(piece).forEach { cont.yield($0) }
                    }
                    cap.finish().forEach { cont.yield($0) }
                    flag.on = cap.cut
                    cont.finish()
                } catch {
                    cont.finish(throwing: error)
                }
            }
            cont.onTermination = { _ in task.cancel() }
        }
        return (stream, flag)
    }
}

extension CallEngine {
    // MARK: - Silence ladder

    /// Her line has ended: the learner's wait starts (a line with no question: the bulb pulse only).
    private func armLadder(after line: String) {
        ladderQuiet = !SilenceLadder.isQuestion(line)
        ladder.newQuestion(afterRephrase: rephrased)
        rephrased = false
        ladderAsked = nil
        ladderElapsed = 0
        ladderTickAt = nil
        ladderHeld = false
        ladderArmed = true
    }

    private func disarmLadder() {
        ladderArmed = false
        ladderHeld = false
        ladderTickAt = nil
    }

    /// The learner closed hints the ladder opened, without speaking: after twice, only the pulse.
    func autoHintsClosed() { ladder.helpDeclined() }

    /// Every 250 ms in a call: counts eligible quiet and runs the rung that's due.
    private func ladderTick() {
        guard ladderArmed, inCall else { return }
        let now = Date()
        let dt = min(0.5, ladderTickAt.map { now.timeIntervalSince($0) } ?? 0)
        ladderTickAt = now
        if muted || audioPaused { ladderElapsed = 0; return }
        if hints.isOpen { ladder.finish(); return }
        guard phase == .listening, replyTask == nil, !ladderSpeaking, !hintPlaying, !holding,
              !voiceActive, now.timeIntervalSince(lastLoud) > 1.0, partial.isEmpty,
              offer == nil, !lessonDone, !cardUp else { return }
        ladderElapsed += dt
        let mode = ladderMode
        switch ladder.step(elapsed: ladderElapsed, level: ladderLevel, mode: mode) {
        case .none:
            return
        case .nod:
            print(String(format: "silence: nod at %.1f s", ladderElapsed))
            avatar.nudge()
        case .reassure:
            speakLadder(ladder.line("reassure-\(mode)", from: SilenceLadder.reassure(mode)))
        case .offer:
            speakLadder(ladder.line("offer-\(mode)", from: SilenceLadder.offer(mode)), asks: mode)
        case .openHints:
            print(String(format: "silence: hints opened at %.1f s", ladderElapsed))
            ladderTops += 1
            hints.open(auto: true)
        case .pulseHint:
            print(String(format: "silence: hint pulse at %.1f s", ladderElapsed))
            ladderTops += 1
            if hints.hints != nil { hintNudge += 1 }
        }
    }

    /// Every 250 ms in a call: the learner's chosen call length (Settings > Listening > Call Length, Off by
    /// default). Near the time, in free talk, once she has finished her line and the learner isn't talking,
    /// she says one fixed goodbye and the call ends into the recap as a hang-up does. Said once: talking over
    /// it cuts it like any fixed line and the call carries on.
    private func lengthTick() {
        guard inCall, !wrappedUp else { return }
        let busy = phase != .listening || replyTask != nil || ladderSpeaking || hintPlaying || holding || voiceActive
            || !partial.isEmpty || Date().timeIntervalSince(lastLoud) <= 1.0 || audioPaused
        guard CallLength.wrapsUp(.init(minutes: CallLength.current(), elapsed: elapsed, inLesson: lesson != nil,
                                       busy: busy, wrapped: wrappedUp, calm: calmCall)) else { return }
        wrappedUp = true
        print(String(format: "call length: wrap-up at %.0f s (%d minutes chosen)", elapsed, CallLength.current()))
        disarmLadder()
        hideOffer()
        waveOnNext = true  // she waves as she says it
        speakGreeting(Persona.pieces(CallLength.wrapUp), hints: false) { [weak self] in self?.end() }
    }

    /// A ladder line: no bubble, no new hints, not in the brain, no re-arm (the wait carries on).
    /// `reply`: it answers the learner ("Okay, no rush."), so it isn't dropped for their just-ended turn.
    private func speakLadder(_ text: String, asks: SilenceLadder.Mode? = nil, reply: Bool = false) {
        guard let voice, let audio else { return }
        let speed = self.speed
        ladderSpeaking = true
        replyTask = Task { [weak self] in
            guard let (samples, visemes) = try? await voice.synthesize(text, speed: speed), !Task.isCancelled,
                  let self else {
                if !Task.isCancelled { self?.replyTask = nil; self?.ladderSpeaking = false }
                return
            }
            // The learner may have started during the ~0.2 s of synthesis: then say nothing.
            guard reply || (self.ladderArmed && self.phase == .listening && !self.voiceActive
                            && Date().timeIntervalSince(self.lastLoud) > 1.0) else {
                print("silence: line dropped, the learner started")
                self.replyTask = nil
                self.ladderSpeaking = false
                return
            }
            print(String(format: "silence: \"%@\" at %.1f s", text, self.ladderElapsed))
            if self.revealTask == nil { self.schedule = [] }
            let start = audio.play(samples)
            self.scheduleWords(text, start: start, seconds: Double(samples.count) / Voice.sampleRate,
                               visemes: visemes, transcript: false)  // echo check + mouth only
            self.ladderCaption = text
            self.phase = .speaking
            if let asks { self.ladderAsked = asks }
            while !Task.isCancelled, audio.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled else { return }
            self.replyTask = nil
            self.ladderSpeaking = false
            self.mayaStoppedAt = self.herAudioEnd
            self.phase = .listening  // the ladder stays armed; ladderElapsed carries on
            try? await Task.sleep(for: .seconds(1.5))
            if self.ladderCaption == text { self.ladderCaption = nil }
        }
    }

    /// The learner made a sound over a ladder line: it stops at once (it's optional; the learner is not).
    private func cutLadderLine() {
        guard ladderSpeaking else { return }
        print("silence: line cut, the learner started")
        replyTask?.cancel()
        replyTask = nil
        ladderSpeaking = false
        ladderCaption = nil
        avatar.interrupt()
        audio?.stopPlayback()
        avatar.stopped()  // the small "I heard you" nod
        schedule = []
        mayaStoppedAt = Date().addingTimeInterval(-1)  // short line, cut: no echo window, so a lone "yes" counts
        phase = .listening
    }
}

extension CallEngine {
    // MARK: - Hints

    /// Her line is complete: hints for the learner's reply to it (canned at once, better ones in the
    /// background). In a lesson the first unmet goal's hint leads.
    fileprivate func prepareHints(for herLine: String) {
        // The last few lines before her current one (which is still being revealed in `lines`).
        var earlier = lines
        if let last = earlier.last, !last.fromLearner { earlier.removeLast() }
        let recent: [HintTurn] = earlier.suffix(3).map { (fromLearner: $0.fromLearner, text: $0.text) }
        let goalHint = lessonDone ? nil : lesson?.goals.first { !goalsMet.contains($0.id) }?.hint
        // Her line asks a question from the lesson's bank: its authored hints (none in a file without banks).
        let authored = lesson?.bankQuestion(for: herLine).map { Hints.authored($0, herLine: herLine) }
        hints.prepare(lastTutorLine: herLine, recentTurns: recent, level: hintLevel, lessonGoalHint: goalHint, authored: authored)
    }

    /// She was cut off: the hints are about only what the learner heard of her line.
    fileprivate func hintsAfterCut(_ heard: String) {
        let goalHint = lessonDone ? nil : lesson?.goals.first { !goalsMet.contains($0.id) }?.hint
        hints.herLineCut(to: heard, lessonGoalHint: goalHint)
    }

    /// Plays a hint in a neutral voice (not the character's, so it never sounds like her talking),
    /// slower, while the mic is ignored. Never part of her words, the avatar or the echo check, so
    /// the learner repeating it counts as their own turn. Only while listening.
    func playHint(_ text: String) {
        guard phase == .listening, !hintPlaying, let voice, let audio else { return }
        hints.used()
        let male = voiceId.dropFirst().hasPrefix("m_")
        let hintVoice = male ? "af_heart" : "am_michael"
        hintPlaying = true
        hintTask = Task { [weak self] in
            guard let samples = try? await voice.synthesizeSamples(text, voice: hintVoice, speed: 0.85),
                  !Task.isCancelled, let self, self.phase == .listening else {
                if !Task.isCancelled { self?.hintPlaying = false }
                return
            }
            let start = audio.play(samples).addingTimeInterval(audio.outputLatency)
            let secs = Double(samples.count) / Voice.sampleRate
            let words = text.split(separator: " ").map(String.init)
            self.hintSchedule = words.enumerated().map { (word: $1, at: start.addingTimeInterval(secs * Double($0) / Double(words.count))) }
            print(String(format: "hint: playing %.2f s, mic on", secs))
            try? await Task.sleep(for: .seconds(secs + audio.outputLatency))
            if !Task.isCancelled {
                self.hintPlaying = false
                self.mayaStoppedAt = self.herAudioEnd  // its echo window, as after her lines
            }
        }
    }
}

/// The newest partial transcript, readable from the listening loop (set on the recogniser's task).
final class LatestText: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""
    func set(_ t: String) { lock.withLock { text = t } }
    func get() -> String { lock.withLock { text } }
}
