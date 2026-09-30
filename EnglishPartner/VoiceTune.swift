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
                    self.state = .failed("I didn't hear enough. Read the sentences out loud, in your normal voice.")
                }
            } catch {
                self?.stopAudio()
                self?.state = .failed(Self.firstUse
                    ? "Couldn't download voice detection. Check your internet and try again."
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
    let finish: () -> Void
    @State private var tune = VoiceTune()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("So \(name) answers only you, not a TV or people nearby. Sit where you usually do, hold the phone as in a call, and read these out loud in your normal voice.")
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
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 16))
                    status
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) { buttons.padding(20) }
            .navigationTitle("Tune to Your Voice")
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
                Label("Already tuned. Do it again if you moved somewhere else or it misses you.", systemImage: "checkmark.circle")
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
            Label("Done. \(name) now listens for a voice as loud as yours.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed(let msg):
            Text(msg).font(.subheadline).foregroundStyle(.orange)
        }
    }

    @ViewBuilder private var buttons: some View {
        switch tune.state {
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
            .buttonStyle(.glassProminent).tint(Color(red: 0.13, green: 0.55, blue: 0.25))
        }
    }

    private func close() {
        tune.cancel()
        finish()
    }
}
