import SwiftUI

/// Three screens, following common call-app layouts (research notes: call_ui_patterns.md,
/// start_screen_layout.md): a start screen (the character with her face in the top third, her name,
/// a row of faces, a big call button; settings behind a gear),
/// a video call (face full screen, name/status/timer on top, captions, labeled controls), and a
/// chat (header, bubbles that follow the newest message). One avatar view is shared by all of
/// them so it never reloads.
struct ContentView: View {
    @State private var call = CallEngine()
    @State private var models = ModelStore.shared
    @State private var showSettings = false
    @State private var videoMode = true
    @AppStorage("captions") private var captions = true
    @AppStorage("background") private var background = "cafe"
    private static let backgrounds = [("cafe", "Café"), ("lounge", "Lounge"), ("reading", "Reading room"), ("plain", "Plain")]

    private var name: String { Persona.voices.first { $0.id == call.voiceId }?.name ?? "Maya" }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color(red: 0.06, green: 0.07, blue: 0.10).ignoresSafeArea()
                avatar(in: geo)
                if call.inCall && videoMode {
                    // A soft dark fade down to the very bottom edge so captions and buttons stay
                    // readable over any outfit. Laid out full screen, not inside the safe area,
                    // or it stops above the home bar with a hard line.
                    VStack(spacing: 0) {
                        Spacer()
                        LinearGradient(colors: [.clear, .black.opacity(0.45), .black.opacity(0.8)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: 340)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
                if call.inCall {
                    if videoMode { videoCall } else { chat }
                } else {
                    setup(in: geo)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            // Half height leaves the character visible, so a new background shows live.
            settingsSheet
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        // Keep the screen on during setup and calls: if the phone locks, iOS pauses the app.
        .onChange(of: call.inCall || call.isLoading) { _, busy in UIApplication.shared.isIdleTimerDisabled = busy }
        .onChange(of: avatarShown, initial: true) { _, on in call.avatar.visible(on) }
        .onChange(of: background, initial: true) { _, bg in call.avatar.background = bg }
        .onChange(of: call.inCall, initial: true) { _, inCall in call.avatar.frame(inCall ? "call" : "start") }
    }

    private var avatarShown: Bool { !call.inCall || videoMode }

    /// The one avatar, full screen on the start screen and in a video call.
    private func avatar(in geo: GeometryProxy) -> some View {
        AvatarView(avatar: call.avatar)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .opacity(avatarShown ? 1 : 0)
    }

    // MARK: - Start screen

    private func setup(in geo: GeometryProxy) -> some View {
        ZStack {
            // Same full-width fade as the video call, down to the bottom edge.
            VStack(spacing: 0) {
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.35), .black.opacity(0.75)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 320)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            VStack(spacing: 0) {
                topBar
                Spacer()
                dock
            }
        }
    }

    private var topBar: some View {
        HStack {
            Text("Speaky").font(.title3.bold()).shadow(color: .black.opacity(0.5), radius: 6)
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.title3).foregroundStyle(.white).frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 16).padding(.top, 4)
    }

    /// Name, faces, call: everything below the face, about a quarter of the screen.
    private var dock: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(name).font(.title.bold())
                Text("\(accent) accent").font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
            .shadow(color: .black.opacity(0.5), radius: 8)
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.2), value: call.voiceId)
            characterPicker
            if call.brainChoice == .smarter, case .downloading(let p) = models.state {
                Text("Smarter brain downloading · \(Int(p * 100))%").font(.caption).foregroundStyle(.secondary)
            }
            if let notice = call.notice {
                Text(notice).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            if case .failed(let msg) = call.phase {
                Text(msg).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            callButton.padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    private var accent: String { Persona.voices.first { $0.id == call.voiceId }?.label ?? "American" }

    /// Faces only (the chosen one's name is shown above); the chosen face stays centred.
    private var characterPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Persona.voices, id: \.id) { v in
                        let selected = call.voiceId == v.id
                        Button { call.voiceId = v.id } label: {
                            Portrait(voice: v.id, size: selected ? 56 : 48, ring: selected ? .white : nil)
                                .frame(width: 64, height: 64)
                        }
                        .buttonStyle(.plain)
                        .id(v.id)
                        .accessibilityLabel("\(v.name), \(v.label) accent")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .animation(.spring(duration: 0.25), value: call.voiceId)
            }
            .onAppear { proxy.scrollTo(call.voiceId, anchor: .center) }
            .onChange(of: call.voiceId) { _, id in withAnimation { proxy.scrollTo(id, anchor: .center) } }
        }
        .sensoryFeedback(.selection, trigger: call.voiceId)
    }

    /// The main button; while getting ready it shows progress inside it, never over the face.
    private var callButton: some View {
        // Every call opens as a video call; the learner can switch to chat inside the call.
        Button { videoMode = true; Task { await call.start() } } label: {
            HStack(spacing: 10) {
                if call.isLoading { ProgressView().tint(.white) }
                VStack(spacing: 2) {
                    if call.isLoading {
                        Text(loadingText).font(.headline).lineLimit(1)
                    } else {
                        Label("Call \(name)", systemImage: "phone.fill").font(.headline).lineLimit(1)
                    }
                    if call.isLoading {
                        Text("Downloaded \(call.downloadedMB) MB · keep this screen open").font(.caption2).opacity(0.8)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(.green)
        .disabled(call.isLoading)
    }

    private var loadingText: String {
        if case .loading(let msg) = call.phase { return msg }
        return "Connecting…"
    }

    /// Set-once options, behind the gear: brain, background, captions.
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Brain") {
                    brainCard(.standard, title: "Standard", detail: "Apple's built-in model. No download, fastest replies.")
                    brainCard(.smarter, title: "Smarter", detail: "Qwen3 4B. Better at conversation. One-time \(ModelStore.sizeText) download.")
                    if call.brainChoice == .smarter { downloadControls }
                }
                Section("Background") {
                    Picker("Background", selection: $background) {
                        ForEach(Self.backgrounds, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section("During calls") {
                    Toggle("Show captions", isOn: $captions)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showSettings = false } }
            }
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
            .contentShape(.rect)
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
                    Text(models.waitingForWiFi
                         ? "Waiting for Wi-Fi to download \(ModelStore.sizeText)."
                         : "Downloading \(Int(p * 100))% of \(ModelStore.sizeText). Calls use Standard until it's done.")
                        .font(.caption).foregroundStyle(models.waitingForWiFi ? .orange : .secondary)
                    Spacer()
                    Button("Cancel") { models.cancel() }.font(.caption)
                }
                if models.waitingForWiFi {
                    Button("Use mobile data instead") {
                        models.wifiOnly = false
                        models.download()
                    }
                    .font(.caption)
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
        ZStack(alignment: .bottom) {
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
            .frame(maxWidth: .infinity)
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

    /// The same control bar in video and chat: mute (a big mic showing the learner's level),
    /// captions (video only), switch view, end.
    private var controls: some View {
        HStack(spacing: 18) {
            if videoMode {
                control(captions ? "captions.bubble.fill" : "captions.bubble", "Captions", active: captions) {
                    captions.toggle()
                }
            }
            VStack(spacing: 6) {
                Button { call.muted.toggle() } label: {
                    ZStack {
                        if !call.muted && call.voiceActive {
                            LevelBars(level: call.micLevel).foregroundStyle(.white)
                        } else {
                            Image(systemName: call.muted ? "mic.slash.fill" : "mic.fill").font(.title2)
                        }
                    }
                    .frame(width: 72, height: 72)
                    .foregroundStyle(call.muted ? .red : .white)
                    .contentTransition(.symbolEffect(.replace))
                }
                .glassEffect(call.muted ? .regular.tint(.red.opacity(0.35)).interactive() : .regular.tint(.black.opacity(0.35)).interactive(), in: .circle)
                Text(call.muted ? "Unmute" : "Mute").font(.caption)
            }
            control(videoMode ? "text.bubble.fill" : "video.fill", videoMode ? "Chat" : "Video", active: false) {
                withAnimation { videoMode.toggle() }
            }
            VStack(spacing: 6) {
                Button { call.end() } label: {
                    Image(systemName: "phone.down.fill").font(.title2).frame(width: 60, height: 60)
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
                Image(systemName: icon).font(.title3).frame(width: 54, height: 54)
                    .foregroundStyle(active ? .black : .white)
            }
            .glassEffect(active ? .regular.tint(.white).interactive() : .regular.tint(.black.opacity(0.35)).interactive(), in: .circle)
            Text(label).font(.caption)
        }
    }

    // MARK: - Chat

    private var chat: some View {
        ChatView(call: call, name: name, status: statusString,
                 switchToVideo: { withAnimation { videoMode = true } }) { controls }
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
