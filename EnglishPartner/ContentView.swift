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
    @State private var confirmReset = false
    @State private var storageBytes: Int64 = 0
    @State private var cacheBytes: Int64 = 0
    @State private var chatStill: UIImage?  // blurred room + character behind the chat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var videoMode = true
    @State private var hintPulse = false  // nudges the Hint button after a long silence
    @AppStorage("captions") private var captions = true
    @AppStorage("holdToTalk") private var holdToTalk = false
    @AppStorage(CallEngine.autoPracticeKey) private var autoPractice = false
    @AppStorage(TurnPacing.Patience.key) private var patience = TurnPacing.Patience.standard.rawValue
    @AppStorage(VoiceLevel.enrolledKey) private var tunedLevel: Double?
    @State private var tuneBeforeCall = false  // the one-time "Tune to your voice" before the first call
    @State private var pendingCall: (() -> Void)?
    @State private var tuneInSettings = false
    @State private var micMode = MicMode.name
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
                if call.inCall && !videoMode {
                    chatBackdrop.transition(.opacity)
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
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)  // the grab bar says "swipe down to close"
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        // Keep the screen on during setup and calls: if the phone locks, iOS pauses the app.
        .onChange(of: call.inCall || call.isLoading) { _, busy in UIApplication.shared.isIdleTimerDisabled = busy }
        .onChange(of: avatarShown, initial: true) { _, on in call.avatar.visible(on) }
        .onChange(of: background, initial: true) { _, bg in call.avatar.background = bg }
        .onChange(of: call.inCall, initial: true) { _, inCall in
            call.avatar.frame(inCall ? "call" : "start")
            if !inCall { chatStill = nil }
        }
        .onAppear { call.avatar.onStill = { still in withAnimation(.easeInOut(duration: 0.3)) { chatStill = still } } }
        .sheet(isPresented: $tuneBeforeCall, onDismiss: {
            let go = pendingCall
            pendingCall = nil
            go?()  // the call starts whether they tuned or skipped
        }) {
            TuneView(call: call, beforeCall: true) { tuneBeforeCall = false }
                .presentationDetents([.large])
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            micMode = MicMode.name  // may have changed in Control Center
        }
        .fullScreenCover(item: $call.recap, onDismiss: { call.stopClip() }) { recap in
            RecapView(recap: recap, playing: call.playingLine, play: { call.speakOnce($0) },
                      tryAgain: { startCall(practise: recap.lesson) },
                      next: LessonCatalog.shared.next(after: recap.lesson.id, completed: ProgressStore.shared.progress.completed),
                      startNext: { startCall(practise: $0) },
                      done: { call.recap = nil })
        }
    }

    /// Every call opens as a video call with the chosen character; `practise` (from the recap) starts
    /// that lesson right after her greeting. Before the very first call, "Tune to your voice" is
    /// offered once (skippable).
    private func startCall(practise: Lesson? = nil) {
        call.recap = nil
        videoMode = true
        let go = { Task { await call.start(practise: practise) } }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: VoiceLevel.offeredKey), VoiceLevel.enrolled() == nil else { _ = go(); return }
        defaults.set(true, forKey: VoiceLevel.offeredKey)
        pendingCall = { _ = go() }
        tuneBeforeCall = true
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
        .contentShape(.rect)
        // Settings slide up from the bottom, so a swipe up anywhere here opens them too.
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { g in
            if g.translation.height < -60 && abs(g.translation.height) > abs(g.translation.width) * 1.5 {
                showSettings = true
            }
        })
    }

    private var topBar: some View {
        HStack {
            // Same width on both sides so the logo is truly centred.
            Color.clear.frame(width: 72, height: 44)
            Spacer()
            // Wordmark: Leckerli One outlines (OFL, design/wordmark.svg) with the icon's smile.
            Image("Wordmark").resizable().renderingMode(.original).scaledToFit().frame(height: 34)
                .shadow(color: .black.opacity(0.4), radius: 6)
                .accessibilityLabel("Saybol")
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { showSettings.toggle() } label: {
                Image(systemName: "gearshape.fill").font(.title3).foregroundStyle(.white).frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if call.needsBasic {  // something to do in Settings
                            Circle().fill(Color.accentColor).frame(width: 10, height: 10).offset(x: -6, y: 6)
                        }
                    }
            }
            .buttonStyle(PressStyle())
            // Dark glass without the interactive press glow, which flashed the circle white.
            .glassEffect(.regular.tint(.black.opacity(0.35)), in: .circle)
            .accessibilityLabel("Settings")
            .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 16).padding(.top, 4)
    }

    /// Name, faces, call: everything below the face, about a quarter of the screen.
    private var dock: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(name).font(.title.bold()).fontDesign(.rounded)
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
            if call.needsBasic {
                basicCard.padding(.horizontal, 16)
            } else if case .failed(let msg) = call.phase {
                Text(msg).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            // Apple asks apps to say before a large download: the first call fetches the voices.
            if CallEngine.firstDownloadNeeded && !call.isLoading && !call.needsBasic {
                Text("First call downloads about 150 MB of voices. Use Wi-Fi.")
                    .font(.caption).foregroundStyle(.white.opacity(0.8))
            }
            callButton.padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    /// On an iPhone without Apple Intelligence, the reason and the fix in one place: download the
    /// Basic brain right here, with progress, instead of a message to go and find it in Settings.
    private var basicCard: some View {
        let basic = ModelStore.basic
        return VStack(spacing: 10) {
            Text(CallEngine.appleBrainProblem).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
            switch basic.state {
            case .downloading(let p):
                ProgressView(value: p).tint(.accentColor)
                Text(basic.waitingForWiFi ? "Waiting for Wi-Fi to download the Basic brain (\(basic.sizeText))."
                     : "Downloading the Basic brain · \(Int(p * 100))% of \(basic.sizeText)")
                    .font(.caption).foregroundStyle(.secondary)
            default:
                if case .failed(let msg) = basic.state {
                    Text(msg).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                }
                Button { basic.download() } label: {
                    Label("Download the Basic brain (\(basic.sizeText))", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .tint(.accentColor)
                Text("Once, on Wi-Fi. Then calls work offline.").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.black.opacity(0.45), in: .rect(cornerRadius: 18))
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
                                .contentShape(.rect)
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
        Button { startCall() } label: {
            HStack(spacing: 10) {
                if call.isLoading { ProgressView().tint(.white) }
                VStack(spacing: 2) {
                    if call.isLoading {
                        Text(loadingText).font(.headline).fontDesign(.rounded).lineLimit(1)
                    } else {
                        Label("Call \(name)", systemImage: "phone.fill").font(.headline).fontDesign(.rounded).lineLimit(1)
                    }
                    if call.isLoading && firstTimeDownload {
                        Text("First time only · \(call.downloadedMB) MB").font(.caption2).opacity(0.8)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(Color(red: 0.13, green: 0.55, blue: 0.25))  // darker than system green: white text stays readable
        .disabled(call.isLoading || call.needsBasic)
    }

    /// Like a phone call: just "Calling Priya…". The engine's internal steps (speech model, voice
    /// detection, …) aren't shown; only a first-time download says why it's taking longer.
    private var loadingText: String { firstTimeDownload ? "Getting \(name) ready…" : "Calling \(name)…" }
    private var firstTimeDownload: Bool { call.downloadedMB > 5 }

    /// Set-once options, behind the gear: brain, background, captions. Dropdowns keep it short
    /// enough to fit the half-height sheet without scrolling.
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section {
                    // Without Apple Intelligence, the first choice is the downloadable Basic brain.
                    Picker("Brain", selection: $call.brainChoice) {
                        Text(apple ? "Standard" : "Basic").tag(CallEngine.BrainChoice.standard)
                        Text("Smarter").tag(CallEngine.BrainChoice.smarter)
                    }
                    .pickerStyle(.menu)
                    if call.brainChoice == .smarter {
                        downloadControls(models, fallback: apple ? "Standard" : "Basic")
                    } else if !apple {
                        downloadControls(ModelStore.basic, fallback: nil)
                    }
                } footer: {
                    Text(call.brainChoice == .smarter
                         ? "Qwen3 4B. Better at conversation. One-time \(models.sizeText) download."
                         : apple ? "Apple's built-in model. No download, fastest replies."
                         : "Qwen3 1.7B, for iPhones without Apple Intelligence. One-time \(ModelStore.basic.sizeText) download.")
                }
                Section {
                    Picker("Background", selection: $background) {
                        ForEach(Self.backgrounds, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .pickerStyle(.menu)
                    Toggle("Captions in Calls", isOn: $captions)
                }
                Section {
                    Button { tuneInSettings = true } label: {
                        LabeledContent("Tune to My Voice", value: tunedLevel == nil ? "Not yet" : "Done")
                    }
                    .foregroundStyle(.primary)
                    Button { MicMode.showPicker(inCall: call.inCall) } label: {
                        LabeledContent("Microphone Mode", value: micMode)
                    }
                    .foregroundStyle(.primary)
                    Picker("Give Me More Time", selection: $patience) {
                        ForEach(TurnPacing.Patience.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.menu)
                    Toggle("Hold to Talk (Noisy Rooms)", isOn: $holdToTalk)
                } header: {
                    Text("Listening")
                } footer: {
                    Text("\(name) only answers a voice about as loud as yours, so a TV or people nearby don't count. Voice Isolation, in Microphone Mode, also filters them out. More Time lets you pause to think or say \"umm\" without \(name) jumping in; beginner, interview and exam lessons add a little more. With Hold to Talk, hold the mic button while you speak.")
                }
                Section {
                    Toggle("Start Practice Automatically", isOn: $autoPractice)
                } header: {
                    Text("Practice")
                } footer: {
                    Text("On the first call of the day, \(name) offers a lesson (job interviews first). With this on, she starts it right after hello instead of asking. Say \"let's just chat\" to stop any time, or pick a lesson from Practise in a call.")
                }
                Section {
                    LabeledContent("Downloaded Models", value: storageBytes.formatted(.byteCount(style: .file)))
                    LabeledContent("Cache and Temporary Files", value: cacheBytes.formatted(.byteCount(style: .file)))
                    Button("Reset Saybol…", role: .destructive) { confirmReset = true }
                        .disabled(call.inCall)
                } header: {
                    Text("Storage")
                } footer: {
                    Text("iOS clears the cache when space runs low. Reset deletes everything above, your settings and your lesson progress and streak, like a fresh install. English speech recognition is part of iOS and stays.")
                }
                // Apple asks for the privacy policy inside the app too (guideline 5.1.1).
                Section {
                    Link("Privacy Policy", destination: URL(string: "https://saybol.pages.dev/privacy")!)
                    Link("Website", destination: URL(string: "https://saybol.pages.dev")!)
                    NavigationLink("Acknowledgements") { AcknowledgementsView() }
                } header: {
                    Text("About")
                } footer: {
                    // Testers can say exactly which build they're on.
                    Text(appVersion).frame(maxWidth: .infinity).textSelection(.enabled)
                }
            }
            .onAppear {
                refreshStorage()
                micMode = MicMode.name
            }
            .sheet(isPresented: $tuneInSettings) {
                TuneView(call: call) { tuneInSettings = false }
                    .presentationDetents([.large])
            }
            .confirmationDialog("Reset Saybol?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Delete \((storageBytes + cacheBytes).formatted(.byteCount(style: .file))) and Reset", role: .destructive) {
                    call.resetEverything()
                    refreshStorage()
                }
            } message: {
                Text("This deletes all downloaded brains and voices, your settings, and your lesson progress and streak. Saybol downloads what it needs again the next time you call.")
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var apple: Bool { CallEngine.appleBrainAvailable }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Saybol \(version) (\(build))"
    }

    private func refreshStorage() {
        storageBytes = CallEngine.modelBytes()
        cacheBytes = CallEngine.cacheBytes()
    }

    /// Download state and buttons for one brain; `fallback` is what calls use until it's ready.
    @ViewBuilder private func downloadControls(_ models: ModelStore, fallback: String?) -> some View {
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
                         ? "Waiting for Wi-Fi to download \(models.sizeText)."
                         : "Downloading \(Int(p * 100))% of \(models.sizeText)." + (fallback.map { " Calls use \($0) until it's done." } ?? ""))
                        .font(.caption).foregroundStyle(models.waitingForWiFi ? .orange : .secondary)
                    Spacer()
                    Button("Cancel") { models.cancel() }.font(.caption)
                }
                if models.waitingForWiFi {
                    Button("Use Mobile Data") {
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
                Button("Download (\(models.sizeText))") { models.download() }.buttonStyle(.bordered)
                Toggle("Wi-Fi Only", isOn: Binding(get: { models.wifiOnly }, set: { models.wifiOnly = $0 })).font(.caption)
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
                if let offer = call.offer {
                    OfferChips(offer: offer, accept: call.acceptOffer, decline: call.declineOffer)
                        .padding(.horizontal)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                if call.hints.isOpen {
                    HintsPanel(engine: call.hints, herLine: captions ? nil : call.hints.hints?.herLine,
                               learnerSpeaking: call.voiceActive, onHear: call.playHint)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                controls
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: call.hints.isOpen)
            .animation(.easeInOut(duration: 0.25), value: call.offer)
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
            Text(name).font(.title3.bold()).fontDesign(.rounded)
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    if call.usingSmarter {
                        Image(systemName: "sparkles").foregroundStyle(Color.accentColor)
                            .accessibilityLabel("Smarter brain")
                    }
                    Text(statusString)
                    if let startedAt = call.startedAt {
                        if let lesson = call.lesson, let lessonStart = call.lessonStartedAt {
                            LessonClock(lesson: lesson, startedAt: lessonStart, spoken: call.lessonSpoken,
                                        goalsMet: call.goalsMet.count, done: call.lessonDone)
                        } else {
                            Text(startedAt, style: .timer).monospacedDigit()
                        }
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .glassEffect(.regular.tint(.black.opacity(0.35)), in: .capsule)
                practiseMenu
            }
            if let lesson = call.lesson {
                GoalsPill(lesson: lesson, name: name, met: call.goalsMet, ticked: call.lastTicked)
                    .id(lesson.id)
            }
        }
        .padding(.top, 8)
    }

    /// The Practise menu beside the status pill: the lessons (interviews first, a tick on the ones done)
    /// and, in a lesson, Stop Practice. Picking one turns this call into it (a native menu, so the
    /// call keeps listening).
    private var practiseMenu: some View {
        let catalog = LessonCatalog.shared
        let done = ProgressStore.shared.progress.completed
        return Menu {
            if call.lesson != nil {
                Button("Stop Practice", systemImage: "stop.circle") { call.stopPractice() }
            }
            ForEach([true, false], id: \.self) { interviews in
                Section(interviews ? "Job Interviews" : "More Practice") {
                    ForEach(catalog.ordered.filter { $0.isInterview == interviews }) { lesson in
                        Button { call.practise(lesson) } label: {
                            Label {
                                Text(lesson.title)
                                Text("\(lesson.minutes) min" + (done.contains(lesson.id) ? " · Done" : ""))
                            } icon: {
                                Image(systemName: done.contains(lesson.id) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                        .disabled(call.lesson?.id == lesson.id)
                    }
                }
            }
        } label: {
            Label("Practise", systemImage: "book.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 12).frame(minHeight: 34)
        }
        .glassEffect(.regular.tint(.black.opacity(0.35)), in: .capsule)
        .accessibilityHint("Pick a lesson to practise in this call")
    }

    /// The same control bar in video and chat, five slots that never move: captions (dimmed in chat,
    /// which already shows every line), hint, mute (a big mic showing the learner's level), the
    /// Chat/Video switch (named for where it takes you), end.
    private var controls: some View {
        HStack(alignment: .bottom, spacing: 14) {
            control(captions ? "captions.bubble.fill" : "captions.bubble", "Captions", active: captions && videoMode) {
                captions.toggle()
            }
            .disabled(!videoMode)
            .opacity(videoMode ? 1 : 0.35)
            .accessibilityHint(videoMode ? "" : "Chat already shows every line")
            HintButton(isOpen: call.hints.isOpen, enabled: call.phase == .listening || call.hints.isOpen,
                       pulse: hintPulse) {
                withAnimation(.easeInOut(duration: 0.25)) { call.hints.toggle() }
            }
            // After 8 s of listening with no voice, a single bounce says help is there.
            .task(id: call.phase) {
                guard call.phase == .listening else { return }
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled, call.phase == .listening, !call.voiceActive, call.partial.isEmpty,
                   !call.hints.isOpen, call.hints.hints != nil { hintPulse.toggle() }
            }
            if call.holdMode {
                holdButton
            } else {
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
                    .buttonStyle(PressStyle())
                    .glassEffect(call.muted ? .regular.tint(.red.opacity(0.35)) : .regular.tint(.black.opacity(0.35)), in: .circle)
                    .accessibilityLabel(call.muted ? "Unmute" : "Mute")
                    Text(call.muted ? "Unmute" : "Mute").font(.caption)
                }
            }
            control(videoMode ? "text.bubble.fill" : "video.fill", videoMode ? "Chat" : "Video", active: false) {
                withAnimation { videoMode.toggle() }
            }
            .accessibilityLabel(videoMode ? "Show chat" : "Show video")
            VStack(spacing: 6) {
                Button { call.end() } label: {
                    Image(systemName: "phone.down.fill").font(.title3).frame(width: 54, height: 54)
                        .background(.red, in: .circle).foregroundStyle(.white)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("End call")
                Text("End").font(.caption)
            }
        }
        .padding(.bottom, 10)
        .overlay(alignment: .top) {
            // After background voices were ignored: Voice Isolation, one tap away (once per call).
            if call.micTip { micTip.alignmentGuide(.top) { $0[.bottom] + 8 }.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.25), value: call.micTip)
    }

    /// Hold-to-talk calls: the big mic is held while speaking (no loudness check then) and released
    /// to send. Same size and glass as the mute button it replaces; white while held.
    private var holdButton: some View {
        VStack(spacing: 6) {
            ZStack {
                if call.holding && call.voiceActive {
                    LevelBars(level: call.micLevel).foregroundStyle(.black)
                } else {
                    Image(systemName: "mic.fill").font(.title2)
                }
            }
            .frame(width: 72, height: 72)
            .foregroundStyle(call.holding ? .black : .white)
            .contentShape(.circle)
            .glassEffect(call.holding ? .regular.tint(.white) : .regular.tint(.black.opacity(0.35)), in: .circle)
            .scaleEffect(call.holding ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: call.holding)
            .onLongPressGesture(minimumDuration: 0, maximumDistance: 60, perform: {}) { pressing in
                call.holding = pressing
            }
            .sensoryFeedback(.impact(weight: .light), trigger: call.holding)
            .accessibilityElement()
            .accessibilityLabel(call.holding ? "Send" : "Talk")
            .accessibilityHint("Hold while you speak, then let go")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { call.holding.toggle() }  // VoiceOver: tap to talk, tap again to send
            Text(call.holding ? "Let go to send" : "Hold to talk").font(.caption).lineLimit(1).fixedSize()
                .frame(width: 72)
        }
    }

    private var micTip: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.2.wave.2").foregroundStyle(.white.opacity(0.8))
            Text("Voices nearby? Voice Isolation helps.").font(.footnote)
            Button("Mic Mode") {
                call.micTip = false
                MicMode.showPicker(inCall: true)
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(PressStyle())
            Button { call.micTip = false } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 28, height: 28)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Close tip")
        }
        .foregroundStyle(.white)
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 4)
        .glassEffect(.regular.tint(.black.opacity(0.35)), in: .capsule)
    }

    private func control(_ icon: String, _ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Image(systemName: icon).font(.title3).frame(width: 54, height: 54)
                    .foregroundStyle(active ? .black : .white)
            }
            .buttonStyle(PressStyle())
            .glassEffect(active ? .regular.tint(.white) : .regular.tint(.black.opacity(0.35)), in: .circle)
            Text(label).font(.caption)
        }
    }

    // MARK: - Chat

    /// The character as a soft wallpaper behind the chat: a still taken when switching from video,
    /// blurred, dimmed, and darkest behind the bubbles and controls (research: option B). The 3D view
    /// stays paused, so this costs nothing while chatting. Plain dark with Reduce Transparency.
    @ViewBuilder private var chatBackdrop: some View {
        if let chatStill, !reduceTransparency {
            ZStack {
                // In an overlay on a clear view, so the fill never grows the layout (a bare
                // scaledToFill image made the screen taller and pushed the controls off).
                Color.clear.overlay { Image(uiImage: chatStill).resizable().scaledToFill() }.clipped()
                Color.black.opacity(0.35)
                LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                       .init(color: .clear, location: 0.22),
                                       .init(color: .clear, location: 0.38),
                                       .init(color: .black.opacity(0.55), location: 0.72),
                                       .init(color: .black.opacity(0.75), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var chat: some View {
        ChatView(call: call, name: name, header: { callHeader }) { controls }
    }

    private var statusString: String {
        if call.muted { return "Muted" }
        if call.holdMode, call.phase == .listening, !call.holding { return "Hold the mic to talk" }
        switch call.phase {
        case .idle: return "Ready"
        case .loading: return "Connecting…"
        case .listening: return "Listening"
        case .thinking: return "Thinking…"
        case .speaking: return "Speaking"
        case .failed(let msg): return msg
        }
    }
}
