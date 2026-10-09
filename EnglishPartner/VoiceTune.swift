import AVFoundation
import FluidAudio
import Observation
import SwiftUI

/// "Tune to your voice": the learner reads a few sentences and Saybol saves how loud they usually
/// are, so calls only answer voices about that loud (not a TV or people across the room). A port of
/// the Mac app's voice setup (partner.py enroll_voice, speaker.py LoudnessGate).
@MainActor @Observable
final class VoiceTune {
    enum State: Equatable { case ready, preparing, listening, done, failed(String) }
    private(set) var state = State.ready
    /// Seconds of the learner's speech heard so far.
    private(set) var heard = 0.0
    private var audio: AudioIO?
    private var task: Task<Void, Never>?

    static let sentences = [
        "Hello, my name is ___ and I'm practising my English with Saybol.",
        "Every morning I drink tea, check my phone, and get ready for the day.",
        "Last weekend I watched a movie with my family and we ate dinner together.",
    ]

    func start(detector: @escaping () async throws -> VadManager) {
        guard state != .preparing, state != .listening else { return }
        state = .preparing
        heard = 0
        task = Task { [weak self] in
            do {
                let vad = try await detector()
                guard let self, !Task.isCancelled else { return }
                // The same audio path as a call (voice processing, same gain setting), so the level
                // matches what calls measure.
                let audio = AudioIO()
                let (frames, sink) = AsyncStream<[Float]>.makeStream(bufferingPolicy: .unbounded)
                audio.onMic = { sink.yield($0) }
                try audio.start()
                self.audio = audio
                self.state = .listening
                let dbs = await self.measure(frames, vad: vad)
                self.stopAudio()
                guard !Task.isCancelled else { return }
                if self.heard >= VoiceLevel.tuneMin, let level = VoiceLevel.enroll(dbs) {
                    print(String(format: "tuned: learner level %.1f dB", level))
                    self.state = .done
                } else {
                    self.state = .failed("Didn't hear enough. Read them out loud.")
                }
            } catch {
                self?.stopAudio()
                self?.state = .failed(Self.firstUse
                    ? "No internet. Try again when online."
                    : "Couldn't use the microphone: \(error.localizedDescription)")
            }
        }
    }

    /// Levels of the speech chunks, until ~8 s of speech and a pause (at most 15 s of speech, 60 s).
    private func measure(_ frames: AsyncStream<[Float]>, vad: VadManager) async -> [Float] {
        let chunkSize = 4_096
        var pending: [Float] = []
        var dbs: [Float] = []
        var silent = 0
        var state = await vad.makeStreamState()
        let began = Date()
        for await frame in frames {
            if Task.isCancelled { break }
            pending += frame
            while pending.count >= chunkSize {
                let chunk = Array(pending.prefix(chunkSize))
                pending.removeFirst(chunkSize)
                guard let result = try? await vad.processStreamingChunk(
                    chunk, state: state, config: .default, returnSeconds: true, timeResolution: 2) else { continue }
                state = result.state
                if result.probability > TurnGate.speechProb {
                    let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))
                    dbs.append(TurnGate.db(rms: rms))
                    silent = 0
                } else {
                    silent += 1
                }
                heard = Double(dbs.count) * TurnGate.chunkSecs
                if (heard >= VoiceLevel.tuneTarget && silent >= 4) || heard >= VoiceLevel.tuneMax
                    || Date().timeIntervalSince(began) > 60 {
                    return dbs
                }
            }
        }
        return dbs
    }

    func cancel() {
        task?.cancel()
        task = nil
        stopAudio()
        if state != .done { state = .ready }
    }

    private func stopAudio() {
        audio?.stop()
        audio = nil
    }

    /// Voice detection isn't on the phone yet (it comes with the first call's download).
    private static var firstUse: Bool { CallEngine.firstDownloadNeeded }
}

/// The iPhone's microphone mode for Saybol (Standard, Voice Isolation, Wide Spectrum). Apps can't
/// set it; they can only open the system picker (Control Center's Mic Mode).
@MainActor
enum MicMode {
    static var name: String {
        switch AVCaptureDevice.preferredMicrophoneMode {
        case .voiceIsolation: "Voice Isolation"
        case .wideSpectrum: "Wide Spectrum"
        default: "Standard"
        }
    }

    static var isolating: Bool { AVCaptureDevice.preferredMicrophoneMode == .voiceIsolation }

    private static var probe: AudioIO?
    private static var observer: NSObjectProtocol?

    /// Opens the picker. Control Center only offers Mic Mode while the app is using the mic, so
    /// outside a call the mic is opened (voice processing, like a call) until the learner comes back.
    static func showPicker(inCall: Bool) {
        guard !inCall else {
            AVCaptureDevice.showSystemUserInterface(.microphoneModes)
            return
        }
        let audio = AudioIO()
        do { try audio.start() } catch {
            AVCaptureDevice.showSystemUserInterface(.microphoneModes)
            return
        }
        probe = audio
        Task {
            try? await Task.sleep(for: .milliseconds(300))  // let voice processing start first
            AVCaptureDevice.showSystemUserInterface(.microphoneModes)
            // Close the mic once the learner is back in the app (or after a minute).
            observer = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                Task { @MainActor in closeProbe() }
            }
            try? await Task.sleep(for: .seconds(60))
            closeProbe()
        }
    }

    private static func closeProbe() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        probe?.stop()
        probe = nil
    }
}

/// The "Tune to your voice" screen: before the first call (skippable) and from Settings.
struct TuneView: View {
    let call: CallEngine
    /// Before the first call: "Skip" and "Start the call" instead of "Cancel" and "Done".
    var beforeCall = false
    /// Before the first call: "What should {name} call you?" comes first (once, skippable).
    var askName = false
    /// Then "How comfortable are you speaking English?" (once, skippable).
    var askLevel = false
    /// Then "What are you practising for?" (once, skippable).
    var askGoal = false
    /// After the questions, go on to tuning (false when tuning was offered before).
    var tuneAfter = true
    /// The goal step's title: "Welcome" before the first call, "Your Goal" from the start screen's card.
    var title = "Welcome"
    let finish: () -> Void
    @State private var tune = VoiceTune()
    @State private var nameAnswered = false
    @State private var nameDraft = ProgressStore.shared.progress.learnerName ?? ""
    @FocusState private var nameFocused: Bool
    @State private var levelAnswered = false
    @State private var goalAnswered = false
    @State private var pendingGoal: LearnerGoal?  // tapped, waiting for "When is it?"
    @State private var goalDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()

    var body: some View {
        if askName && !nameAnswered { nameStep } else if askLevel && !levelAnswered { levelStep } else if askGoal && !goalAnswered { goalStep } else { tuneStep }
    }

    /// One optional field: she says the name, and a misheard "I'm Hersh" is put right (NameRepair).
    /// Skip or a swipe stores "asked" with no name, so it doesn't come back; What {name} Remembers can set it.
    private var nameStep: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("What should \(name) call you?").font(.title2.bold())
                Text("It stays on this iPhone. You can change it in Settings.").foregroundStyle(.secondary)
                TextField("Your name", text: $nameDraft)
                    .textContentType(.givenName)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($nameFocused)
                    .onSubmit { answerName() }
                    .padding(14)
                    .background(.white.opacity(0.08), in: .capsule)
                Button { answerName() } label: {
                    Text("Next").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent).tint(.accentColor)
                .disabled(LearnerName.clean(nameDraft) == nil)
                Spacer()
            }
            .padding(20)
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Skip") { nameDraft = ""; answerName() } }
            }
            .onAppear { nameFocused = true }
        }
        .onDisappear { if ProgressStore.shared.progress.nameAsked == nil { ProgressStore.shared.update { $0.nameAsked = true } } }
    }

    private func answerName() {
        let clean = LearnerName.clean(nameDraft)
        ProgressStore.shared.update {
            $0.nameAsked = true
            if let clean { $0.learnerName = clean }
        }
        if askLevel || askGoal || tuneAfter { nameAnswered = true } else { finish() }
    }

    /// Three answers, no test: sets the level for hints and pacing. Skip keeps the default (B1).
    private var levelStep: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("How comfortable are you speaking English?").font(.title2.bold())
                Text("\(name) will match your pace. You can change this in Settings.").foregroundStyle(.secondary)
                VStack(spacing: 12) {
                    ForEach(SpeakingComfort.allCases) { c in
                        Button { answer(c) } label: {
                            Text(c.title).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glass)
                    }
                }
                Spacer()
            }
            .padding(20)
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Skip") { answer(.gettingThere) } }
            }
        }
        // Swiped away: the default, so the question doesn't come back.
        .onDisappear { if ProgressStore.shared.progress.level == nil { ProgressStore.shared.update { $0.level = .b1 } } }
    }

    private func answer(_ c: SpeakingComfort) {
        ProgressStore.shared.update { $0.level = c.level }
        if askGoal || tuneAfter { levelAnswered = true } else { finish() }
    }

    /// Six answers; the interview and exam ones ask for the date next (same view, no push). Skip or a
    /// swipe stores "asked" with no goal, so it doesn't come back; Settings can set it later.
    private var goalStep: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let goal = pendingGoal {
                        Text("When is it?").font(.title2.bold())
                        DatePicker("", selection: $goalDate,
                                   in: Calendar.current.startOfDay(for: Date())...(Calendar.current.date(byAdding: .day, value: 365, to: Date()) ?? Date()),
                                   displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                        VStack(spacing: 12) {
                            Button { answerGoal(goal, day: goalDate) } label: {
                                Text("Next").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.glassProminent).tint(.accentColor)
                            Button { answerGoal(goal, day: nil) } label: {
                                Text("I'm not sure").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.glass)
                        }
                    } else {
                        Text("What are you practising for?").font(.title2.bold())
                        Text("\(name) will pick lessons for it. You can change this in Settings.").foregroundStyle(.secondary)
                        VStack(spacing: 12) {
                            ForEach(LearnerGoal.allCases) { g in
                                Button { g.hasDate ? (pendingGoal = g) : answerGoal(g, day: nil) } label: {
                                    Text(g.title).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                                        .overlay(alignment: .trailing) {
                                            if g == ProgressStore.shared.progress.learnerGoal { Image(systemName: "checkmark") }
                                        }
                                }
                                .accessibilityAddTraits(g == ProgressStore.shared.progress.learnerGoal ? .isSelected : [])
                                .buttonStyle(.glass)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // On the date part the learner did answer the main question: keep it, with no day.
                    // From the start screen it's Cancel: the goal stays as it was.
                    if beforeCall {
                        Button("Skip") { if let goal = pendingGoal { answerGoal(goal, day: nil) } else { skipGoal() } }
                    } else {
                        Button("Cancel") { finish() }
                    }
                }
            }
        }
        // Swiped away: asked, so the question doesn't come back.
        .onDisappear { if ProgressStore.shared.progress.goalAsked == nil { ProgressStore.shared.update { $0.goalAsked = true } } }
    }

    private func answerGoal(_ g: LearnerGoal, day: Date?) {
        ProgressStore.shared.update { $0.setGoal(g, day: day) }
        goalDone()
    }

    private func skipGoal() {
        ProgressStore.shared.update { $0.goalAsked = true }
        goalDone()
    }

    private func goalDone() {
        if tuneAfter { goalAnswered = true } else { finish() }
    }

    private var tuneStep: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Read these out loud, holding the phone as in a call. Then \(name) ignores a TV or people nearby.")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(VoiceTune.sentences.enumerated()), id: \.offset) { i, line in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(i + 1)").font(.headline).foregroundStyle(Color.accentColor)
                                Text(line).font(.title3)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 20))
                    status
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) { buttons.padding(20) }
            .navigationTitle("Tune to My Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(beforeCall ? "Skip" : "Cancel") { close() }
                }
            }
        }
        .interactiveDismissDisabled(tune.state == .listening)
        .onDisappear { tune.cancel() }
    }

    private var name: String { Persona.voices.first { $0.id == call.voiceId }?.name ?? "Maya" }

    @ViewBuilder private var status: some View {
        switch tune.state {
        case .ready:
            if VoiceLevel.enrolled() != nil {
                Label("Tuned. Redo it if \(name) misses you.", systemImage: "checkmark.circle")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        case .preparing:
            HStack(spacing: 8) { ProgressView(); Text("Getting ready…") }.foregroundStyle(.secondary)
        case .listening:
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: min(tune.heard / VoiceLevel.tuneTarget, 1)).tint(.accentColor)
                Text(tune.heard < 1 ? "Listening… start reading." : "Listening… keep reading.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        case .done:
            Label("Done. \(name) now listens for your voice.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(Color.accentColor)
        case .failed(let msg):
            Label(msg, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(.orange)
        }
    }

    @ViewBuilder private var buttons: some View {
        switch tune.state {
        case .ready where beforeCall, .failed where beforeCall:
            // Before the first call the call is the one primary action; tuning is the extra.
            VStack(spacing: 12) {
                Button { tune.start(detector: call.voiceDetector) } label: {
                    Label(tune.state == .ready ? "Tune to My Voice first" : "Try Again", systemImage: "mic.fill")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glass)
                Button { close() } label: {
                    Text("Start the Call").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent).tint(LessonStyle.green)
                if call.isWarming && call.downloadedMB > 5 {
                    Text("Getting \(name) ready · \(call.downloadedMB) MB").font(.caption).foregroundStyle(.secondary)
                }
            }
        case .ready, .failed:
            Button { tune.start(detector: call.voiceDetector) } label: {
                Label(tune.state == .ready ? "Start Reading" : "Try Again", systemImage: "mic.fill")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.glassProminent).tint(.accentColor)
        case .preparing, .listening:
            Button { tune.cancel() } label: {
                Text("Stop").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.glass)
        case .done:
            Button { close() } label: {
                Text(beforeCall ? "Start the Call" : "Done").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.glassProminent).tint(LessonStyle.green)
        }
    }

    private func close() {
        tune.cancel()
        finish()
    }
}
