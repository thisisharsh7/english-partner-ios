import SwiftUI

struct ContentView: View {
    @State private var call = CallEngine()
    @State private var models = ModelStore.shared
    @AppStorage("videoMode") private var videoMode = true
    @AppStorage("captions") private var captions = true

    var body: some View {
        ZStack {
            // One avatar for the whole app, so switching modes never reloads it.
            AvatarView(avatar: call.avatar)
                .ignoresSafeArea()
                .opacity(showAvatar ? 1 : 0)
            if call.inCall {
                if videoMode { videoCall } else { chat }
            } else {
                setup
            }
        }
        .background(Color(red: 0.07, green: 0.08, blue: 0.11))
        .preferredColorScheme(.dark)
        // Keep the screen on during setup and calls: if the phone locks, iOS pauses the app.
        .onChange(of: call.inCall || call.isLoading) { _, busy in UIApplication.shared.isIdleTimerDisabled = busy }
        .onChange(of: showAvatar, initial: true) { _, on in call.avatar.visible(on) }
    }

    private var showAvatar: Bool { !call.inCall || videoMode }

    // MARK: - Before the call

    private var setup: some View {
        VStack(spacing: 14) {
            Text("English Partner").font(.largeTitle.bold()).padding(.top, 8)
            Spacer()
            statusText
            VStack(spacing: 12) {
                Picker("Mode", selection: $videoMode) {
                    Label("Video call", systemImage: "video.fill").tag(true)
                    Label("Chat", systemImage: "text.bubble.fill").tag(false)
                }
                .pickerStyle(.segmented)
                Picker("Voice", selection: $call.voiceId) {
                    ForEach(Persona.voices, id: \.id) { Text($0.label).tag($0.id) }
                }
                .pickerStyle(.menu)
                brainPicker
                if let notice = call.notice {
                    Text(notice).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                }
                Button { Task { await call.start() } } label: {
                    Text("Start call").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(call.isLoading)
            }
            .padding(16)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: 20))
            .padding(.horizontal)
            .padding(.bottom)
        }
    }

    /// Standard = Apple's built-in model (no download). Smarter = Qwen3 4B (one-time download).
    private var brainPicker: some View {
        VStack(spacing: 6) {
            Picker("Brain", selection: $call.brainChoice) {
                Text("Standard brain").tag(CallEngine.BrainChoice.standard)
                Text("Smarter brain").tag(CallEngine.BrainChoice.smarter)
            }
            .pickerStyle(.segmented)
            if call.brainChoice == .smarter {
                switch models.state {
                case .ready:
                    HStack {
                        Text("Smarter brain ready").font(.caption).foregroundStyle(.secondary)
                        Button("Delete", role: .destructive) { models.delete() }.font(.caption)
                    }
                case .downloading(let p):
                    VStack(spacing: 4) {
                        ProgressView(value: p)
                        HStack {
                            Text("Downloading \(Int(p * 100))% of \(ModelStore.sizeText)").font(.caption).foregroundStyle(.secondary)
                            Button("Cancel") { models.cancel() }.font(.caption)
                        }
                    }
                case .missing, .failed:
                    VStack(spacing: 4) {
                        if case .failed(let msg) = models.state {
                            Text(msg).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                        }
                        Button("Download Smarter brain (\(ModelStore.sizeText))") { models.download() }.font(.callout)
                        Toggle("Wi-Fi only", isOn: $models.wifiOnly).font(.caption)
                        Text("Until it's downloaded, calls use the Standard brain.").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Video call: the face fills the screen, captions at the bottom

    private var videoCall: some View {
        VStack {
            statusPill.padding(.top, 8)
            Spacer()
            if captions, let text = currentCaption, !text.isEmpty {
                Text(text)
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.black.opacity(0.55), in: .rect(cornerRadius: 14))
                    .padding(.horizontal)
                    .animation(.easeOut(duration: 0.15), value: text)
            }
            callControls
        }
    }

    /// What's being said right now: the learner's live words, or Maya's current line.
    private var currentCaption: String? {
        if !call.partial.isEmpty { return call.partial }
        guard let last = call.lines.last else { return nil }
        return last.fromLearner && call.phase == .thinking ? last.text : (last.fromLearner ? nil : last.text)
    }

    // MARK: - Chat: just the conversation

    private var chat: some View {
        VStack(spacing: 8) {
            statusPill.padding(.top, 8)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(call.lines) { line in bubble(line).id(line.id) }
                        if !call.partial.isEmpty {
                            Text(call.partial).italic().opacity(0.6).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal)
                }
                .onChange(of: call.lines.last?.text) { if let last = call.lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
            callControls
        }
    }

    private func bubble(_ line: CallEngine.Line) -> some View {
        Text(line.text)
            .padding(10)
            .background(line.fromLearner ? Color.green.opacity(0.25) : Color.blue.opacity(0.25), in: .rect(cornerRadius: 12))
            .frame(maxWidth: .infinity, alignment: line.fromLearner ? .trailing : .leading)
            .opacity(line.text.isEmpty ? 0 : 1)
    }

    // MARK: - Shared pieces

    private var callControls: some View {
        HStack(spacing: 22) {
            if videoMode {
                roundButton(captions ? "captions.bubble.fill" : "captions.bubble", "Captions") { captions.toggle() }
            }
            roundButton(videoMode ? "text.bubble.fill" : "video.fill", videoMode ? "Chat" : "Video") { videoMode.toggle() }
            Button { call.end() } label: {
                Image(systemName: "phone.down.fill").font(.title2).frame(width: 64, height: 64)
                    .background(.red, in: .circle).foregroundStyle(.white)
            }
            .accessibilityLabel("End call")
        }
        .padding(.vertical, 14)
    }

    private func roundButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3).frame(width: 52, height: 52)
                .background(.ultraThinMaterial, in: .circle)
        }
        .accessibilityLabel(label)
    }

    private var statusPill: some View {
        Text(statusString)
            .font(.subheadline)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: .capsule)
    }

    private var statusText: some View {
        VStack(spacing: 6) {
            if call.isLoading { ProgressView() }
            Text(statusString).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if call.isLoading {
                Text("Downloaded \(call.downloadedMB) MB · keep this screen open on Wi-Fi").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var statusString: String {
        switch call.phase {
        case .idle: "Ready when you are"
        case .loading(let msg): msg
        case .listening: "Your turn: just talk"
        case .thinking: "Thinking…"
        case .speaking: "Speaking"
        case .failed(let msg): msg
        }
    }
}
