import SwiftUI

/// Three screens, following common call-app layouts (research notes: call_ui_patterns.md):
/// a start screen (character portrait, faces to pick from, mode, brain, a big call button),
/// a video call (face full screen, name/status/timer on top, captions, labeled controls), and a
/// chat (header, bubbles that follow the newest message). One avatar view is shared by all of
/// them so it never reloads.
struct ContentView: View {
    @State private var call = CallEngine()
    @State private var models = ModelStore.shared
    @State private var showBrainSheet = false
    @AppStorage("videoMode") private var videoMode = true
    @AppStorage("captions") private var captions = true

    private var name: String { Persona.voices.first { $0.id == call.voiceId }?.name ?? "Maya" }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color(red: 0.06, green: 0.07, blue: 0.10).ignoresSafeArea()
                avatar(in: geo)
                if call.inCall {
                    if videoMode { videoCall } else { chat }
                } else {
                    setup(in: geo)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showBrainSheet) { brainSheet.presentationDetents([.medium]) }
        // Keep the screen on during setup and calls: if the phone locks, iOS pauses the app.
        .onChange(of: call.inCall || call.isLoading) { _, busy in UIApplication.shared.isIdleTimerDisabled = busy }
        .onChange(of: avatarShown, initial: true) { _, on in call.avatar.visible(on) }
    }

    private var avatarShown: Bool { !call.inCall || videoMode }

    /// The one avatar: a portrait card on the start screen, full screen in a video call.
    private func avatar(in geo: GeometryProxy) -> some View {
        let full = call.inCall && videoMode
        return AvatarView(avatar: call.avatar)
            .frame(width: full ? geo.size.width : geo.size.width - 32,
                   height: full ? geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom : geo.size.height * 0.5)
            .clipShape(.rect(cornerRadius: full ? 0 : 28))
            .padding(.top, full ? -geo.safeAreaInsets.top : 56)
            .opacity(avatarShown ? 1 : 0)
            .animation(.easeInOut(duration: 0.35), value: full)
    }

    // MARK: - Start screen

    private func setup(in geo: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            Text("English Partner").font(.title2.bold()).padding(.top, 12)
            Spacer().frame(height: geo.size.height * 0.5 + 24)  // the portrait card sits here
            characterPicker
            Spacer(minLength: 12)
            VStack(spacing: 12) {
                Picker("Mode", selection: $videoMode) {
                    Label("Video call", systemImage: "video.fill").tag(true)
                    Label("Chat", systemImage: "text.bubble.fill").tag(false)
                }
                .pickerStyle(.segmented)
                Button { showBrainSheet = true } label: {
                    HStack {
                        Image(systemName: "brain")
                        Text("Brain")
                        Spacer()
                        Text(brainLabel).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                if let notice = call.notice {
                    Text(notice).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                }
                callButton
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
    }

    private var characterPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(Persona.voices, id: \.id) { v in
                    Button { call.voiceId = v.id } label: {
                        VStack(spacing: 6) {
                            Text(String(v.name.prefix(1)))
                                .font(.title2.bold())
                                .frame(width: 56, height: 56)
                                .background(Self.color(for: v.id).gradient, in: .circle)
                                .overlay(Circle().stroke(.white, lineWidth: call.voiceId == v.id ? 3 : 0))
                            Text(v.name).font(.caption)
                            Text(v.label.contains("British") ? "British" : "American")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    static func color(for voice: String) -> Color {
        switch voice {
        case "af_heart": .pink
        case "af_bella": .purple
        case "bf_emma": .orange
        case "am_michael": .blue
        default: .teal
        }
    }

    private var brainLabel: String {
        if call.brainChoice == .smarter {
            if case .downloading(let p) = models.state { return "Smarter · downloading \(Int(p * 100))%" }
            return models.state == .ready ? "Smarter" : "Smarter (not downloaded)"
        }
        return "Standard"
    }

    /// The main button; while getting ready it shows progress inside it, never over the face.
    private var callButton: some View {
        Button { Task { await call.start() } } label: {
            HStack(spacing: 10) {
                if call.isLoading { ProgressView().tint(.white) }
                VStack(spacing: 2) {
                    Text(call.isLoading ? loadingText : "Call \(name)").font(.headline).lineLimit(1)
                    if call.isLoading {
                        Text("Downloaded \(call.downloadedMB) MB · keep this screen open").font(.caption2).opacity(0.8)
                    }
                }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
        }
        .buttonStyle(.borderedProminent)
        .tint(.green)
        .disabled(call.isLoading)
        .overlay(alignment: .top) {
            if case .failed(let msg) = call.phase {
                Text(msg).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center).offset(y: -36)
            }
        }
    }

    private var loadingText: String {
        if case .loading(let msg) = call.phase { return msg }
        return "Connecting…"
    }

    private var brainSheet: some View {
        NavigationStack {
            VStack(spacing: 14) {
                brainCard(.standard, title: "Standard", detail: "Apple's built-in model. No download, fastest replies.")
                brainCard(.smarter, title: "Smarter", detail: "Qwen3 4B. Better at conversation. One-time \(ModelStore.sizeText) download.")
                if call.brainChoice == .smarter { downloadControls }
                Spacer()
            }
            .padding()
            .navigationTitle("Brain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showBrainSheet = false } }
        }
    }

    private func brainCard(_ choice: CallEngine.BrainChoice, title: String, detail: String) -> some View {
        Button { call.brainChoice = choice } label: {
            HStack(alignment: .top) {
                Image(systemName: call.brainChoice == choice ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(call.brainChoice == choice ? .green : .secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var downloadControls: some View {
        switch models.state {
        case .ready:
            HStack {
                Label("Downloaded", systemImage: "checkmark").font(.caption).foregroundStyle(.green)
                Spacer()
                Button("Delete", role: .destructive) { models.delete() }.font(.caption)
            }
        case .downloading(let p):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: p)
                HStack {
                    Text("Downloading \(Int(p * 100))% of \(ModelStore.sizeText). Calls use Standard until it's done.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { models.cancel() }.font(.caption)
                }
            }
        case .missing, .failed:
            VStack(spacing: 8) {
                if case .failed(let msg) = models.state {
                    Text(msg).font(.caption).foregroundStyle(.orange)
                }
                Button("Download (\(ModelStore.sizeText))") { models.download() }.buttonStyle(.bordered)
                Toggle("Wi-Fi only", isOn: $models.wifiOnly).font(.caption)
            }
        }
    }

    // MARK: - Video call

    private var videoCall: some View {
        VStack(spacing: 10) {
            callHeader
            Spacer()
            if captions, let text = currentCaption, !text.isEmpty {
                Text(text)
                    .font(.title3)
                    .lineLimit(3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.black.opacity(0.55), in: .rect(cornerRadius: 14))
                    .padding(.horizontal)
            }
            controls
        }
    }

    /// What's being said right now: the learner's live words, or Maya's current line.
    private var currentCaption: String? {
        if !call.partial.isEmpty { return call.partial }
        guard let last = call.lines.last else { return nil }
        return last.fromLearner ? (call.phase == .thinking ? last.text : nil) : last.text
    }

    private var callHeader: some View {
        VStack(spacing: 6) {
            Text(name).font(.title3.bold())
            HStack(spacing: 8) {
                Text(statusString)
                if let startedAt = call.startedAt {
                    Text(startedAt, style: .timer).monospacedDigit()
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(.ultraThinMaterial, in: .capsule)
        }
        .padding(.top, 8)
    }

    private var controls: some View {
        HStack(spacing: 18) {
            control(call.muted ? "mic.slash.fill" : "mic.fill", call.muted ? "Unmute" : "Mute", active: call.muted) {
                call.muted.toggle()
            }
            if videoMode {
                control(captions ? "captions.bubble.fill" : "captions.bubble", "Captions", active: captions) {
                    captions.toggle()
                }
            }
            control(videoMode ? "text.bubble.fill" : "video.fill", videoMode ? "Chat" : "Video", active: false) {
                withAnimation { videoMode.toggle() }
            }
            VStack(spacing: 6) {
                Button { call.end() } label: {
                    Image(systemName: "phone.down.fill").font(.title2).frame(width: 64, height: 64)
                        .background(.red, in: .circle).foregroundStyle(.white)
                }
                Text("End").font(.caption)
            }
        }
        .padding(.bottom, 10)
    }

    private func control(_ icon: String, _ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Image(systemName: icon).font(.title3).frame(width: 56, height: 56)
                    .background(active ? AnyShapeStyle(.white) : AnyShapeStyle(.ultraThinMaterial), in: .circle)
                    .foregroundStyle(active ? .black : .white)
            }
            Text(label).font(.caption)
        }
    }

    // MARK: - Chat

    @State private var position = ScrollPosition(edge: .bottom)
    @State private var atBottom = true

    private var chat: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(String(name.prefix(1))).font(.headline).frame(width: 38, height: 38)
                    .background(Self.color(for: call.voiceId).gradient, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline)
                    Text(statusString).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let startedAt = call.startedAt {
                    Text(startedAt, style: .timer).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal).padding(.vertical, 10)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(call.lines) { line in bubble(line) }
                    if !call.partial.isEmpty {
                        Text(call.partial).italic().padding(10)
                            .background(Color.green.opacity(0.12), in: .rect(cornerRadius: 12))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding()
            }
            .scrollPosition($position)
            .defaultScrollAnchor(.bottom)
            // Follow new words while they stream in, unless the learner scrolled up to read.
            .onScrollGeometryChange(for: Bool.self) { g in
                g.contentOffset.y + g.containerSize.height >= g.contentSize.height - 60
            } action: { _, bottom in atBottom = bottom }
            .onChange(of: chatVersion) {
                if atBottom { withAnimation(.easeOut(duration: 0.2)) { position.scrollTo(edge: .bottom) } }
            }
            .overlay(alignment: .bottom) {
                if !atBottom {
                    Button { withAnimation { position.scrollTo(edge: .bottom) } } label: {
                        Label("Latest", systemImage: "arrow.down").font(.caption.bold())
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: .capsule)
                    }
                    .padding(.bottom, 8)
                }
            }
            controls
        }
    }

    /// Changes whenever anything visible in the chat changes (new line, streamed word, live words).
    private var chatVersion: Int {
        call.lines.count * 10_000 + (call.lines.last?.text.count ?? 0) * 10 + call.partial.count
    }

    private func bubble(_ line: CallEngine.Line) -> some View {
        Text(line.text)
            .padding(10)
            .background(line.fromLearner ? Color.green.opacity(0.28) : Color.white.opacity(0.1), in: .rect(cornerRadius: 14))
            .frame(maxWidth: .infinity, alignment: line.fromLearner ? .trailing : .leading)
            .opacity(line.text.isEmpty ? 0 : 1)
    }

    private var statusString: String {
        if call.muted { return "Muted" }
        switch call.phase {
        case .idle: return "Ready"
        case .loading(let msg): return msg
        case .listening: return "Listening"
        case .thinking: return "Thinking…"
        case .speaking: return "Speaking"
        case .failed(let msg): return msg
        }
    }
}
