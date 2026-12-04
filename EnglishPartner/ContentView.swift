import SwiftUI

/// Three screens, following common call-app layouts (research notes: call_ui_patterns.md,
/// start_screen_layout.md): a start screen (the character with her face in the top third, her name,
/// a row of faces, a big call button; settings behind a gear),
/// a video call (face full screen, one header capsule with name/timer/lesson menu, captions, one
/// transient slot, four labeled controls), and a chat (the same header, bubbles that follow the
/// newest message). One avatar view is shared by all of them so it never reloads.
/// Details budget (ui_details_audit.md 5): one primary action per screen; in a call at most a header
/// capsule, captions, one transient and a 4-button bar.
struct ContentView: View {
    @State private var call = CallEngine()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var models = ModelStore.shared
    @State private var showSettings = false
    @State private var confirmReset = false
    @State private var confirmForget = false  // What {name} Remembers > Forget Everything About Me
    @State private var rememberedTick = 0  // redraws that page after a removal (UserDefaults isn't observed)
    @State private var nameEdit = false  // that page's name line (or "Tell her your name")
    @State private var nameDraft = ""
    @State private var storageBytes: Int64 = 0
    @State private var cacheBytes: Int64 = 0
    @State private var chatStill: UIImage?  // blurred room + character behind the chat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var videoMode = true
    @State private var hintPulse = false  // nudges the Hint button after a long silence
    @State private var coachDraw: CGFloat = 0  // a coach mark's strokes drawing on (0-1)
    @State private var coachSayLater = false  // VoiceOver: mark B's tip waits until she finishes her line
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var hintWanted = false  // Hint tapped while she talks: the hints open when she's done
    @State private var cueShown = false  // the lesson's cue card (IELTS Part 2) is up
    @State private var thinkingLong = false  // she's been thinking for over 1.5 s (worth a word)
    @State private var pokes = 0  // taps on her on the start screen, in a row (avatar.poke)
    @State private var pokedAt = Date.distantPast
    @State private var pulse = false  // the header capsule's one accent pulse (lesson switch, lesson done)
    @State private var offlineNote = false  // "works offline now", once after the first call (UserDefaults, so Reset clears it)
    private static let offlineNoteKey = "offlineNoteShown"
    @State private var goalSheet = false  // the "Up next" card's pencil: the Welcome goal question again
    #if DEBUG
    @State private var fixtureRemembered = false  // -saybolFixture remembered: Settings opens on that page
    #endif
    @AppStorage("captions") private var captions = true
    @AppStorage("holdToTalk") private var holdToTalk = false
    @AppStorage(CallEngine.autoPracticeKey) private var autoPractice = false
    @AppStorage(ChatTips.key) private var chatTips = ChatTips.notAsked
    @AppStorage(TurnPacing.Patience.key) private var patience = TurnPacing.Patience.standard.rawValue
    @AppStorage(SpeakingSpeed.key) private var speakingSpeed = SpeakingSpeed.normal.rawValue
    @AppStorage(CallLength.key) private var callLength = 0  // minutes; 0 is Off
    @AppStorage(VoiceLevel.enrolledKey) private var tunedLevel: Double?
    @State private var tuneBeforeCall = false  // the one-time "Tune to your voice" before the first call
    @State private var askName = false  // that sheet starts with the one-time "What should she call you?"
    @State private var askLevel = false  // then the one-time level question
    @State private var askGoal = false  // then the one-time "What are you practising for?"
    @State private var tuneAfter = true  // and goes on to tuning (not when that was offered before)
    @AppStorage(SpeechAccent.key) private var speechAccent = SpeechAccent.automatic
    @State private var speechLocales: Set<String> = []  // the recogniser's English variants, for My Accent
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
        .onChange(of: reduceMotion, initial: true) { _, reduce in call.avatar.motion(!reduce) }
        .onChange(of: call.inCall, initial: true) { _, inCall in
            call.avatar.frame(inCall ? "call" : "start")
            if !inCall {
                chatStill = nil
                call.warmUp()  // the start screen is up: load the call so Call is instant
            }
        }
        .onAppear { call.avatar.onStill = { still in withAnimation(.easeInOut(duration: 0.3)) { chatStill = still } } }
        #if DEBUG
        .task { if let fixture = Fixture.current { openFixture(fixture) } }
        #endif
        .sheet(isPresented: $tuneBeforeCall, onDismiss: {
            let go = pendingCall
            pendingCall = nil
            go?()  // the call starts whether they tuned or skipped
        }) {
            TuneView(call: call, beforeCall: true, askName: askName, askLevel: askLevel, askGoal: askGoal, tuneAfter: tuneAfter) { tuneBeforeCall = false }
                .presentationDetents([.large])
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            micMode = MicMode.name  // may have changed in Control Center
            call.warmUp()  // back from the background: reload anything iOS dropped
        }
        // Hint tapped while she was talking: open once it's the learner's turn and the hints are in.
        .onChange(of: call.phase == .listening && call.hints.hints != nil) { _, ready in
            if ready, hintWanted {
                hintWanted = false
                call.hints.open()
            }
        }
        .onChange(of: call.inCall) { _, inCall in if !inCall { hintWanted = false } }
        // The cue card opens with its lesson and closes itself after the minute of preparation.
        .onChange(of: call.lesson?.id, initial: true) { _, _ in cueShown = call.lesson?.card != nil }
        .onChange(of: cueShown, initial: true) { _, up in call.cardUp = up }  // the silence ladder waits
        .onChange(of: call.hints.isOpen) { _, open in
            if open, call.hints.autoOpened { AccessibilityNotification.Announcement("Hints open").post() }
        }
        .task(id: cueShown) {
            guard cueShown else { return }
            try? await Task.sleep(for: .seconds(60))
            if !Task.isCancelled { cueShown = false }
        }
        .task(id: call.phase) {
            thinkingLong = false
            guard call.phase == .thinking else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { thinkingLong = true }
        }
        // Status words are mostly gone (the face shows them), so VoiceOver hears the changes instead.
        .onChange(of: call.muted) { _, muted in
            if call.inCall { AccessibilityNotification.Announcement(muted ? "Muted" : "Unmuted").post() }
        }
        .onChange(of: call.lastTicked) { _, goal in
            if let goal { AccessibilityNotification.Announcement("Goal done: \(Lesson.named(goal.text, name))").post() }
        }
        // The switch into a lesson and its completion: one pulse each (the haptics are on the header).
        .onChange(of: call.lessonStartedAt) { _, started in
            guard started != nil, let lesson = call.lesson else { return }
            firePulse()
            AccessibilityNotification.Announcement("Lesson started: \(lesson.title). \(lesson.goals.count) goals.").post()
        }
        .onChange(of: call.lessonFinished) { _, finished in
            guard finished else { return }
            firePulse()
            AccessibilityNotification.Announcement("Lesson done.").post()
        }
        .onChange(of: thinkingLong) { _, long in
            if long, call.inCall { AccessibilityNotification.Announcement("\(name) is thinking").post() }
        }
        // Back on the start screen (after any recap) from the first call that got as far as her
        // greeting, with the models downloaded: the offline promise, once.
        .onChange(of: call.inCall || call.recap != nil) { _, busy in
            guard !busy else { return }
            let defaults = UserDefaults.standard
            var failed = false
            if case .failed = call.phase { failed = true }
            if !failed, !call.lines.isEmpty, !CallEngine.firstDownloadNeeded, !defaults.bool(forKey: Self.offlineNoteKey) {
                defaults.set(true, forKey: Self.offlineNoteKey)
                offlineNote = true
            }
            coachMoment(.startScreen)  // mark C; never on the offline note's visit (it holds the slot)
        }
        // At launch too, once the start screen has settled.
        .task {
            try? await Task.sleep(for: .seconds(1))
            coachMoment(.startScreen)
        }
        .onChange(of: showSettings) { _, open in
            if open, call.coach == .remembers { call.coach = nil }
        }
        // The one pending reminder follows the date: a changed, cleared, passed or forgotten date cancels it.
        .onChange(of: ProgressStore.shared.progress.goalDay, initial: true) { _, _ in InterviewReminder.sync() }
        // One recap after a lesson or a free-talk call; the free-talk one asks about tips the first time.
        .fullScreenCover(item: $call.recap, onDismiss: { call.stopClip(); call.safetyCard = nil }) { recap in
            CallRecapView(recap: recap, playing: call.playingLine, play: { call.speakOnce($0) },
                          answer: { chatTips = $0 ? .on : .off },
                          act: { action in
                              switch action {
                              case .next(let lesson): startCall(practise: lesson)
                              case .tryAgain: if let lesson = recap.lesson?.lesson { startCall(practise: lesson) }
                              case .done:
                                  // Seen and not declined: the default stays on.
                                  if recap.lesson == nil, chatTips == .notAsked { chatTips = .on }
                                  call.recap = nil
                              }
                          },
                          safetyCard: call.safetyCard, closeCard: { call.safetyCard = nil })
        }
        // A helpline card still open when a call with no recap ends: it stays on screen until closed.
        .sheet(item: Binding(get: { !call.inCall && call.recap == nil ? call.safetyCard : nil },
                             set: { if $0 == nil { call.safetyCard = nil } })) { card in
            HelplineCard(card: card) { call.safetyCard = nil }
                .padding(16)
                .presentationDetents([.medium])
                .preferredColorScheme(.dark)
        }
    }

    private func firePulse() {
        withAnimation(.easeInOut(duration: 0.3)) { pulse = true }
        Task {
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(.easeInOut(duration: 0.3)) { pulse = false }
        }
    }

    /// Every call opens as a video call with the chosen character; `practise` (from the recap) starts
    /// that lesson right after her greeting. Before the first call, one sheet asks the learner's name, level
    /// and what they're practising for, then offers "Tune to your voice", each once and skippable.
    private func startCall(practise: Lesson? = nil) {
        call.recap = nil
        if call.coach == .remembers { call.coach = nil }
        videoMode = true
        let go = { Task { await call.start(practise: practise) } }
        let defaults = UserDefaults.standard
        let needsName = ProgressStore.shared.progress.nameAsked != true
        let needsLevel = ProgressStore.shared.progress.level == nil
        let needsGoal = ProgressStore.shared.progress.goalAsked != true
        let needsTune = !defaults.bool(forKey: VoiceLevel.offeredKey) && VoiceLevel.enrolled() == nil
        guard needsName || needsLevel || needsGoal || needsTune else { _ = go(); return }
        if needsTune { defaults.set(true, forKey: VoiceLevel.offeredKey) }
        askName = needsName
        askLevel = needsLevel
        askGoal = needsGoal
        tuneAfter = needsTune
        pendingCall = { _ = go() }
        call.warmUp(download: true)  // the first download runs while the Welcome questions are on screen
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
                // Hidden extra: tap her (the space above the dock) and she reacts; the avatar layer takes no taps.
                Color.clear.contentShape(.rect).onTapGesture { poke() }
                dock
            }
        }
        .overlayPreferenceValue(CoachTargets.self) { anchors in
            if coachStrokes, call.coach == .remembers {
                CoachOverlay(kind: .remembers, anchors: anchors, progress: coachDraw)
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
            .coachTarget(.gear)
            .accessibilityLabel("Settings")
            .accessibilityValue(call.needsBasic ? "Needs attention" : "")
            .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 16).padding(.top, 4)
    }

    /// Name, faces, call: everything below the face, about a quarter of the screen.
    private var dock: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(name).font(.title.bold()).fontDesign(.rounded)
                    .accessibilityAction(named: "Say hi to \(name)") { poke() }
                Text("\(accent) accent").font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
            .shadow(color: .black.opacity(0.5), radius: 8)
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.2), value: call.voiceId)
            characterPicker
            if call.needsBasic {
                // The reason in one line; the button below is the fix.
                if case .failed(let msg) = ModelStore.basic.state {
                    errorLine(msg).padding(.horizontal, 16)
                } else {
                    Text("\(CallEngine.appleBrainProblem) Calls can use the free Basic brain instead.").font(.caption).foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center).padding(.horizontal, 16)
                        .shadow(color: .black.opacity(0.5), radius: 6)
                }
            } else if case .failed(let msg) = call.phase {
                errorLine(msg).padding(.horizontal, 16)
            } else if offlineNote {
                Label("Saybol works offline now. Try a call in airplane mode.", systemImage: "airplane")
                    .font(.subheadline).foregroundStyle(.white).lineLimit(2)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
                    .padding(.horizontal, 16)
                    .transition(.opacity)
                    .task {
                        try? await Task.sleep(for: .seconds(6))
                        withAnimation(.easeInOut(duration: 0.3)) { offlineNote = false }
                    }
            } else if call.coach == .remembers {
                coachSign(.remembers)  // mark C borrows the Up next card's slot for one visit
            } else if !call.isLoading, let card = returnCard {
                ReturnCardView(card: card, start: { startCall(practise: card.lesson) }, edit: { goalSheet = true })
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
            callButton.padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
        .sheet(isPresented: $goalSheet) {
            TuneView(call: call, askGoal: true, tuneAfter: false, title: "Your Goal") { goalSheet = false }
                .presentationDetents([.large])
        }
    }

    /// From the second visit: the learner's goal and the next lesson (returning_start_competitors.md).
    /// Both stores are @Observable, so it updates after a call and after a goal change.
    private var returnCard: ReturnCard? {
        ReturnCard.make(ProgressStore.shared.progress, last: PracticeLogStore.shared.log.calls.last,
                        catalog: LessonCatalog.shared)
    }

    /// An error on its own scrim (orange text straight on the room photo was hard to read).
    private func errorLine(_ text: String) -> some View {
        Label {
            Text(text).foregroundStyle(.white)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .font(.subheadline)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
    }

    /// The "Up next" card: the whole card starts the lesson; the pencil reopens the goal question.
    /// No accent colour, so Call stays the one prominent button.
    private struct ReturnCardView: View {
        let card: ReturnCard
        let start: () -> Void
        let edit: () -> Void

        var body: some View {
            HStack(spacing: 8) {
                Button(action: start) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").font(.footnote)
                            .frame(width: 32, height: 32)
                            .glassEffect(.regular.tint(.black.opacity(0.35)), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.title).font(.subheadline.weight(.semibold))
                            Text(card.detail).font(.caption).foregroundStyle(.white.opacity(0.7))
                        }
                        .lineLimit(1).minimumScaleFactor(0.9)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.white)
                }
                .buttonStyle(PressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(card.retry ? "Try \(card.lesson.title) again"
                                               : "Start lesson: \(card.lesson.title), \(card.lesson.minutes) minutes")
                .accessibilityValue(card.title)
                .accessibilityAddTraits(.isButton)
                Button(action: edit) {
                    Image(systemName: "pencil").font(.body.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .padding(.vertical, -3)  // a 44 pt target inside a 62 pt card
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Change goal")
            }
            .fontDesign(.rounded)
            .padding(12)
            .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
        }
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
                        // Hidden extra: a long-press gets a wave and a hello in her own voice (a voice preview).
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in hello(v.id) })
                        .id(v.id)
                        .accessibilityLabel("\(v.name), \(v.label) accent")
                        .accessibilityAction(named: "Hear \(v.name) say hello") { hello(v.id) }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .animation(.spring(duration: 0.3), value: call.voiceId)
            }
            .onAppear { proxy.scrollTo(call.voiceId, anchor: .center) }
            .onChange(of: call.voiceId) { _, id in withAnimation { proxy.scrollTo(id, anchor: .center) } }
        }
        .sensoryFeedback(.selection, trigger: call.voiceId)
    }

    /// Taps on her within 4 s of each other count up; the third gets her own gesture, then it starts again.
    private func poke() {
        pokes = Date().timeIntervalSince(pokedAt) < 4 ? pokes + 1 : 1
        pokedAt = Date()
        call.avatar.poke(pokes)
        if pokes >= 3 { pokes = 0 }
    }

    private func hello(_ id: String) {
        call.voiceId = id
        call.sayHello()
    }

    /// The one primary button; while getting ready it shows progress inside it, never over the face.
    /// On an iPhone without Apple Intelligence it is the Basic brain's download instead (with its
    /// progress), so there's never a second, dead button.
    @ViewBuilder private var callButton: some View {
        if call.needsBasic {
            basicButton
        } else {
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
                        // Apple asks apps to say before a large download: the first call fetches the voices.
                        if call.isLoading && firstTimeDownload {
                            Text("First time · \(call.downloadedMB) MB").font(.caption2).opacity(0.8)
                        } else if !call.isLoading && CallEngine.firstDownloadNeeded {
                            Text("150 MB first time").font(.caption2).opacity(0.8)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(LessonStyle.green)
            .disabled(call.isLoading)
        }
    }

    private var basicButton: some View {
        let basic = ModelStore.basic
        let progress: Double? = if case .downloading(let p) = basic.state { p } else { nil }
        return Button { basic.download() } label: {
            VStack(spacing: 6) {
                if let progress {
                    Text(basic.waitingForWiFi ? "Waiting for Wi-Fi" : "Downloading · \(Int(progress * 100))%")
                        .font(.headline).fontDesign(.rounded).lineLimit(1)
                    ProgressView(value: progress).tint(.white).frame(maxWidth: 220)
                } else {
                    Label("Get Basic brain · \(basic.sizeText)", systemImage: "arrow.down.circle.fill")
                        .font(.headline).fontDesign(.rounded).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(LessonStyle.green)
        .disabled(progress != nil)
    }

    /// Like a phone call: just "Calling Priya…". The engine's internal steps (speech model, voice
    /// detection, …) aren't shown; only a first-time download says why it's taking longer.
    private var loadingText: String { firstTimeDownload ? "Getting \(name) ready…" : "Calling \(name)…" }
    private var firstTimeDownload: Bool { call.downloadedMB > 5 }

    /// Set-once options, behind the gear: seven rows; Listening, About and What {name} Remembers are one
    /// level down.
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section {
                    // Without Apple Intelligence, the first choice is the downloadable Basic brain.
                    // Smarter only on phones with about 8 GB: elsewhere its 2.5 GB could never load (BrainPick).
                    if CallEngine.offersSmarter {
                        Picker("Brain", selection: $call.brainChoice) {
                            Text(apple ? "Standard" : "Basic").tag(CallEngine.BrainChoice.standard)
                            Text("Smarter").tag(CallEngine.BrainChoice.smarter)
                        }
                        .pickerStyle(.menu)
                    } else {
                        LabeledContent("Brain", value: apple ? "Standard" : "Basic")
                    }
                    if call.brainChoice == .smarter {
                        downloadControls(models, fallback: apple ? "Standard" : "Basic")
                    } else if !apple {
                        downloadControls(ModelStore.basic, fallback: nil)
                    }
                } footer: {
                    Text(call.brainChoice == .smarter ? "Better replies. \(models.sizeText) download."
                         : apple ? "Built in. Fastest."
                         : "For iPhones without Apple Intelligence. \(ModelStore.basic.sizeText).")
                }
                Section {
                    Picker("Background", selection: $background) {
                        ForEach(Self.backgrounds, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .pickerStyle(.menu)
                    Toggle("Captions", isOn: $captions)
                    Toggle("Tips After Chats", isOn: Binding(get: { chatTips.isOn }, set: { chatTips = $0 ? .on : .off }))
                    Toggle("Start Lessons Automatically", isOn: $autoPractice)
                } footer: {
                    Text("Starts the day's lesson after hello. Say \"let's just chat\" to stop.")
                }
                Section {
                    NavigationLink("Listening") { listeningSettings }
                    NavigationLink("About") { aboutSettings }
                    NavigationLink("What \(name) Remembers") { rememberedSettings }
                }
            }
            .onAppear { micMode = MicMode.name }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            #if DEBUG
            .navigationDestination(isPresented: $fixtureRemembered) { rememberedSettings }
            #endif
        }
        .sheet(isPresented: $tuneInSettings) {
            TuneView(call: call) { tuneInSettings = false }
                .presentationDetents([.large])
        }
    }

    /// How she listens: one row per section, each with a one-line footer.
    private var listeningSettings: some View {
        Form {
            Section {
                Button { tuneInSettings = true } label: {
                    LabeledContent("Tune to My Voice", value: tunedLevel == nil ? "Not yet" : "Done")
                }
                .foregroundStyle(.primary)
            } footer: {
                Text("\(name) only answers a voice as loud as yours.")
            }
            Section {
                Picker("My Accent", selection: $speechAccent) {
                    ForEach(SpeechAccent.allCases.filter { a in
                        a == speechAccent || a.locale.map { speechLocales.contains($0) } ?? true
                    }) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Helps \(name) understand you, from the next call.")
            }
            Section {
                Picker("My Level", selection: Binding(
                    get: { SpeakingComfort(ProgressStore.shared.progress.level) },
                    set: { c in ProgressStore.shared.update { $0.level = c.level } })) {
                    ForEach(SpeakingComfort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Sets the hints and how long \(name) waits.")
            }
            Section {
                NavigationLink { GoalSettingsView() } label: {
                    LabeledContent("What I'm Practising For", value: ProgressStore.shared.progress.learnerGoal?.short ?? "Not set")
                }
            } footer: {
                Text("Lessons \(name) offers start with this.")
            }
            Section {
                Button { MicMode.showPicker(inCall: call.inCall) } label: {
                    LabeledContent("Mic Mode", value: micMode)
                }
                .foregroundStyle(.primary)
            } footer: {
                Text("Voice Isolation filters out voices nearby.")
            }
            Section {
                Picker("Give Me More Time", selection: $patience) {
                    ForEach(TurnPacing.Patience.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Time to pause or say \"umm\" before \(name) answers.")
            }
            Section {
                Picker("Speaking Speed", selection: $speakingSpeed) {
                    ForEach(SpeakingSpeed.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Or say \"slow down\" or \"speak faster\" in a call.")
            }
            Section {
                Toggle("Hold to Talk", isOn: $holdToTalk)
            } footer: {
                Text("For noisy rooms: hold the mic while you speak.")
            }
            Section {
                Picker("Call Length", selection: $callLength) {
                    ForEach(CallLength.choices, id: \.self) { Text(CallLength.title($0)).tag($0) }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("In a chat, \(name) says goodbye near this time. Lessons keep their own.")
            }
        }
        .onAppear { micMode = MicMode.name }
        .task { speechLocales = await Transcriber.supported() }
        .navigationTitle("Listening")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var aboutSettings: some View {
        Form {
            // Apple asks for the privacy policy inside the app too (guideline 5.1.1).
            Section {
                Link("Privacy Policy", destination: URL(string: "https://saybol.pages.dev/privacy")!)
                Link("Website", destination: URL(string: "https://saybol.pages.dev")!)
                NavigationLink("Safety") { SafetyView(name: name) }
                NavigationLink("Acknowledgements") { AcknowledgementsView() }
                NavigationLink("Copy My Practice Stats") { PracticeStatsView(call: call) }
            }
            Section {
                LabeledContent("Downloaded Models", value: storageBytes.formatted(.byteCount(style: .file)))
                LabeledContent("Cache", value: cacheBytes.formatted(.byteCount(style: .file)))
                Button("Reset Saybol…", role: .destructive) { confirmReset = true }
                    .disabled(call.inCall)
            } header: {
                Text("Storage")
            } footer: {
                VStack(spacing: 16) {
                    Text("Reset deletes everything, downloads included. To keep the downloads, use What \(name) Remembers > Forget Everything About Me.")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // Testers can say exactly which build they're on.
                    Text(appVersion).frame(maxWidth: .infinity).textSelection(.enabled)
                }
            }
        }
        .onAppear { refreshStorage() }
        .confirmationDialog("Reset Saybol?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Delete \((storageBytes + cacheBytes).formatted(.byteCount(style: .file))) and Reset", role: .destructive) {
                call.resetEverything()
                refreshStorage()
            }
        } message: {
            Text("Deletes brains, voices, settings, lesson progress and your practice log. Saybol downloads what it needs on the next call.")
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Everything kept about the learner, in plain sentences (spec_what_maya_remembers.md). Each line opens
    /// its picker where there is one and swipes away; Forget deletes it all but keeps the downloads.
    private var rememberedSettings: some View {
        let _ = (rememberedTick, tunedLevel, speechAccent)
        let lines = Remembered.lines(ProgressStore.shared.progress, log: PracticeLogStore.shared.log,
                                     facts: .current(), name: name, title: { LessonCatalog.shared.lesson($0)?.title },
                                     checked: RecapCacheStore.shared.cache.entries.count)
        return Form {
            Section {
                Text("All of this stays on this iPhone. Nothing is sent anywhere, and \(name) can't send messages, call anyone or do anything outside Saybol.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section {
                if lines.isEmpty {
                    Text("Nothing yet. After your first call, what \(name) keeps shows here.").foregroundStyle(.secondary)
                }
                if ProgressStore.shared.progress.learnerName == nil {
                    Button("Tell \(name) Your Name") { editName() }
                }
                ForEach(lines) { line in
                    rememberedRow(line)
                        .swipeActions { Button("Remove", role: .destructive) { forget(line.kind) } }
                        .accessibilityAction(named: "Remove") { forget(line.kind) }
                }
            } footer: {
                if !lines.isEmpty { Text("Tap a line to change it. Swipe left to remove it.") }
            }
            Section {
                Button("Forget Everything About Me", role: .destructive) { confirmForget = true }
                    .disabled(call.inCall || lines.isEmpty)
            } footer: {
                Text("Deletes everything above. Keeps the downloaded brains and voices, so calls still work offline.")
            }
        }
        .task { speechLocales = await Transcriber.supported() }
        .onAppear {
            #if DEBUG
            if Fixture.current != nil { return }
            #endif
            Coach.markDone(.remembers)  // found: mark C has nothing left to show
        }
        .confirmationDialog("Forget everything about you?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget Everything", role: .destructive) {
                call.forgetLearner()
                rememberedTick += 1
            }
        } message: {
            Text("Your name, goal, level, accent, voice level, lessons, days spoken, practice log and checked lines are deleted. Downloads stay.")
        }
        .alert("What should \(name) call you?", isPresented: $nameEdit) {
            TextField("Your name", text: $nameDraft)
                .textContentType(.givenName)
                .autocorrectionDisabled()
            Button("Save") {
                if let clean = LearnerName.clean(nameDraft) {
                    ProgressStore.shared.update { $0.learnerName = clean; $0.nameAsked = true }
                    rememberedTick += 1
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It stays on this iPhone.")
        }
        .navigationTitle("What \(name) Remembers")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func editName() {
        nameDraft = ProgressStore.shared.progress.learnerName ?? ""
        nameEdit = true
    }

    /// One remembered line: the name, goal, level, accent and voice lines open what changes them.
    @ViewBuilder private func rememberedRow(_ line: Remembered.Line) -> some View {
        switch line.kind {
        case .name:
            Button { editName() } label: { Text(line.text).multilineTextAlignment(.leading) }
                .foregroundStyle(.primary)
        case .goal:
            NavigationLink { GoalSettingsView() } label: { Text(line.text) }
        case .level:
            Menu {
                Picker("My Level", selection: Binding(
                    get: { SpeakingComfort(ProgressStore.shared.progress.level) },
                    set: { c in ProgressStore.shared.update { $0.level = c.level } })) {
                    ForEach(SpeakingComfort.allCases) { Text($0.title).tag($0) }
                }
            } label: { Text(line.text).foregroundStyle(.primary).multilineTextAlignment(.leading) }
        case .accent:
            Menu {
                Picker("My Accent", selection: Binding(get: { speechAccent }, set: { speechAccent = $0; rememberedTick += 1 })) {
                    ForEach(SpeechAccent.allCases.filter { a in
                        a == speechAccent || a.locale.map { speechLocales.contains($0) } ?? true
                    }) { Text($0.title).tag($0) }
                }
            } label: { Text(line.text).foregroundStyle(.primary).multilineTextAlignment(.leading) }
        case .voice:
            Button { tuneInSettings = true } label: { Text(line.text).multilineTextAlignment(.leading) }
                .foregroundStyle(.primary)
        default:
            Text(line.text)
        }
    }

    private func forget(_ kind: Remembered.Kind) {
        if kind == .log {
            PracticeLogStore.shared.reset()
        } else if kind == .recapChecked {
            RecapCacheStore.shared.reset()
        } else {
            ProgressStore.shared.update { Remembered.remove(kind, from: &$0, defaults: .standard) }
            if kind == .reminder { InterviewReminder.sync() }
        }
        rememberedTick += 1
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
                Label("Downloaded", systemImage: "checkmark").font(.caption).foregroundStyle(Color.accentColor)
                Spacer()
                Button("Delete", role: .destructive) { models.delete() }.font(.caption)
            }
        case .downloading(let p):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: p)
                HStack {
                    Text(models.waitingForWiFi
                         ? "Waiting for Wi-Fi"
                         : "\(Int(p * 100))% of \(models.sizeText)." + (fallback.map { " Calls use \($0) until then." } ?? ""))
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
                if showCaption, let text = currentCaption, !text.isEmpty {
                    VStack(spacing: 4) {
                        // The learner's words carry "I heard" so a misheard word reads as the app's
                        // hearing, not their mistake (inline, so the caption doesn't grow a line).
                        Group {
                            if learnerCaption {
                                Text("\(Text("I heard").font(.subheadline).foregroundStyle(.white.opacity(0.65)))  \(text)")
                            } else {
                                Text(text)
                            }
                        }
                        .font(.title3)
                        .lineLimit(3)
                        // A silence-ladder line ("Take your time."): under her question, never over it.
                        if let ladder = call.ladderCaption, call.partial.isEmpty {
                            Text(ladder).font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
                    .padding(.horizontal, 16)
                }
                transientSlot(video: true)
                controls
            }
            .frame(maxWidth: .infinity)
            .overlayPreferenceValue(CoachTargets.self) { coachOverlay($0) }
            .animation(.easeInOut(duration: 0.3), value: transient)
        }
    }

    /// While the hint panel is up it shows her line itself, so the caption steps aside (it comes back
    /// with the learner's live words when they speak).
    private var showCaption: Bool {
        captions && !(transient == .hints && call.partial.isEmpty)
    }

    /// The caption shows the learner's words (live, or their last line while she thinks), not hers.
    private var learnerCaption: Bool {
        !call.partial.isEmpty || (call.lines.last?.fromLearner == true && call.phase == .thinking)
    }

    /// What's being said right now: the learner's live words, or Maya's current line (one piece of
    /// it while she says fixed lines as beats: the bridge, then the opener).
    private var currentCaption: String? {
        if !call.partial.isEmpty { return call.partial }
        guard let last = call.lines.last else { return nil }
        if last.fromLearner { return call.phase == .thinking ? last.text : nil }
        guard call.captionSkip > 0 else { return last.text }
        let words = last.text.split(separator: " ")
        return words.dropFirst(min(call.captionSkip, max(words.count - 1, 0))).joined(separator: " ")
    }

    // MARK: Transient slot

    /// The one transient above the control bar. Several can be due at once; the most important one
    /// shows and the rest wait (an offer comes back when the hints close, if it hasn't expired).
    private enum Transient: Equatable { case safety, error(String), hints, cueCard, offer, notice(String), coach(Coach.Kind), tip }

    /// Priority: safety > error > hints (asked for) > cue card (the lesson's task) > offer > notice > coach > tip.
    /// The helpline card (safety_policy_offline.md 5.3) is the one deliberate break of the details
    /// budget: it outranks everything and stays until closed.
    /// Exception: after an automatic start, "Just chat instead" (a 20 s way out) goes before the
    /// cue card, which would otherwise hide it until it expires.
    private var transient: Transient? {
        if let above = aboveCoach { return above }
        if let kind = call.coach { return .coach(kind) }
        if call.micTip { return .tip }
        return nil
    }

    /// The transients that outrank a coach mark (a mark that's due waits for its next moment).
    private var aboveCoach: Transient? {
        if call.safetyCard != nil { return .safety }
        if case .failed(let msg) = call.phase { return .error(msg) }
        if call.hints.isOpen { return .hints }
        if call.offer?.kind == .auto { return .offer }
        if cueShown, call.lesson?.card != nil { return .cueCard }
        if call.offer != nil { return .offer }
        if let notice = call.notice { return .notice(notice) }
        return nil
    }

    /// In chat the hints (ghost bubble) and the offer chips sit at the end of the conversation, so
    /// the slot above the bar only shows the others.
    @ViewBuilder private func transientSlot(video: Bool) -> some View {
        switch transient {
        case .safety:
            if let card = call.safetyCard {
                HelplineCard(card: card) { call.safetyCard = nil }
                    .padding(.horizontal, 16)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        case .error(let msg):
            errorLine(msg).padding(.horizontal, 16).transition(.opacity)
        case .hints:
            if video {
                HintsPanel(engine: call.hints, herLine: call.hints.hints?.herLine,
                           learnerSpeaking: call.voiceActive, onHear: call.playHint)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        case .cueCard:
            if let card = call.lesson?.card {
                CueCard(lines: card) { cueShown = false }
                    .padding(.horizontal, 16)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        case .offer:
            if video, let offer = call.offer {
                OfferChips(offer: offer, accept: call.acceptOffer, decline: call.declineOffer)
                    .padding(.horizontal, 16)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        case .notice(let text):
            Label(text, systemImage: "info.circle")
                .font(.subheadline).foregroundStyle(.white).lineLimit(2)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
                .padding(.horizontal, 16)
                .transition(.opacity)
                .task(id: text) {
                    try? await Task.sleep(for: .seconds(4))
                    if !Task.isCancelled, call.notice == text { call.notice = nil }
                }
        case .coach(let kind):
            coachSign(kind)
        case .tip:
            micTip.transition(.opacity)
        case nil:
            EmptyView()
        }
    }

    // MARK: Coach marks (Coach.swift, CoachMark.swift; hand_drawn_coach_marks.md)

    /// The strokes are drawn only with the sign on screen, and not at accessibility text sizes (the
    /// sign alone, two lines allowed) or with VoiceOver (it hears the tip instead).
    private var coachStrokes: Bool { !typeSize.isAccessibilitySize && !voiceOver }

    /// The sign: the normal transient capsule, upright rounded type; only the strokes are hand-drawn.
    /// With strokes it keeps room below for the arrow, so nothing is drawn above the slot.
    private func coachSign(_ kind: Coach.Kind) -> some View {
        HStack(spacing: 6) {
            if kind == .remembers { Image(systemName: "gearshape.fill") }  // no arrow reaches the gear: the sign shows it
            Text(Coach.text(kind))
        }
            .font(.subheadline).fontDesign(.rounded).foregroundStyle(.white)
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
            .coachTarget(.sign)
            .padding(.bottom, coachStrokes && kind != .remembers ? 26 : 0)
            .padding(.horizontal, 16)
            .transition(.opacity)
            .accessibilityHidden(true)  // the tip was announced, and is the button's hint for this call
    }

    @ViewBuilder private func coachOverlay(_ anchors: [CoachPart: Anchor<CGRect>]) -> some View {
        if coachStrokes, case .coach(let kind) = transient {
            CoachOverlay(kind: kind, anchors: anchors, progress: coachDraw)
        }
    }

    /// A coach moment: shows the mark if `Coach.next` says so. Returns the mark shown.
    @discardableResult private func coachMoment(_ moment: Coach.Moment) -> Coach.Kind? {
        let calls = PracticeLogStore.shared.log.calls
        let today = Coach.day(Date())
        let start = moment == .startScreen
        if start {
            #if DEBUG
            if Fixture.current != nil { return nil }  // test screens set their mark themselves and save nothing
            #endif
            guard !call.inCall, call.recap == nil, !showSettings, !tuneBeforeCall else { return nil }
        }
        let state = Coach.State(moment: moment, callIndex: start ? calls.count : call.coachCallIndex,
                                hintsEverOpened: call.hintsOpenedSelf || calls.contains { $0.hintsOpened > 0 },
                                bargedInEver: call.bargedIn || calls.contains { $0.bargeIns > 0 },
                                seen: Coach.seen(), lastDay: Coach.lastDay(), today: today,
                                shownThisCall: !start && call.coachShown != nil,
                                outranked: start ? startSlotTaken : aboveCoach != nil,
                                remembered: start && somethingRemembered)
        guard let kind = Coach.next(state) else { return nil }
        Coach.markShown(kind, today: today)
        if !start { call.coachShown = kind }
        print("coach: \(kind.rawValue)")
        if voiceOver {
            // No drawing: the tip once, never over her voice, and never moving focus.
            if kind == .talkOver, call.phase == .speaking { coachSayLater = true } else { announceCoach(kind) }
            return kind
        }
        coachDraw = reduceMotion ? 1 : 0
        call.coach = kind
        if !reduceMotion {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(30))
                withAnimation(.easeOut(duration: 0.3)) { coachDraw = 1 }
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            if call.coach == kind { call.coach = nil }
        }
        return kind
    }

    /// The start screen's dock slot is taken by something that outranks mark C: the Basic brain line, an
    /// error, the offline note, or the call getting ready.
    private var startSlotTaken: Bool {
        if case .failed = call.phase { return true }
        return call.needsBasic || offlineNote || call.isLoading
    }

    /// What Maya Remembers has at least one line (mark C has something to point at).
    private var somethingRemembered: Bool {
        !Remembered.lines(ProgressStore.shared.progress, log: PracticeLogStore.shared.log, facts: .current(), name: name,
                          title: { LessonCatalog.shared.lesson($0)?.title },
                          checked: RecapCacheStore.shared.cache.entries.count).isEmpty
    }

    private func announceCoach(_ kind: Coach.Kind) {
        AccessibilityNotification.Announcement(Coach.spoken(kind, name: name)).post()
    }

    /// After background voices were ignored: Voice Isolation, one tap away (once per call). One
    /// line, the whole capsule is the button, and it goes away by itself after 8 s on screen.
    private var micTip: some View {
        Button {
            call.micTip = false
            MicMode.showPicker(inCall: true)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "person.2.wave.2").foregroundStyle(.white.opacity(0.8))
                Text("Voices nearby? Try Voice Isolation")
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).opacity(0.7)
            }
            .font(.subheadline).foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.85)
            .padding(.horizontal, 16).frame(minHeight: 44)
        }
        .buttonStyle(PressStyle())
        .glassEffect(LessonStyle.glass, in: .capsule)
        .padding(.horizontal, 16)
        .accessibilityHint("Opens Mic Mode")
        .task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { call.micTip = false }
        }
    }

    // MARK: Header

    /// One glass capsule: her name, a status word only when the face can't show it (muted, a long
    /// think), the call timer or the lesson ring and "Goals 1/3". Tap it for the lessons menu (a native
    /// menu, so the call keeps listening). A goal that just ticked takes the capsule for a moment; the
    /// first goal and a missing piece peek in the goals slot. At the switch and at "Lesson done" the
    /// capsule pulses once, with a haptic (lesson_start_end_ux.md 3.2, 4.1).
    private var callHeader: some View {
        Menu {
            headerMenu
        } label: {
            HStack(spacing: 8) {
                if call.lesson == nil || call.lastTicked == nil {
                    Text(name).fontWeight(.semibold).fontDesign(.rounded)
                    if call.muted {
                        Label("Muted", systemImage: "mic.slash.fill").foregroundStyle(Color(red: 1, green: 0.45, blue: 0.42))
                    } else if let word = statusWord {
                        Text(word).opacity(0.85)
                    }
                    if let lesson = call.lesson, let lessonStart = call.lessonStartedAt {
                        LessonClock(lesson: lesson, startedAt: lessonStart, spoken: call.lessonSpoken, done: call.lessonFinished)
                            .transition(.opacity)
                    } else if call.doneHold {
                        LessonRing(progress: 1, done: true).transition(.opacity)
                        Text("Lesson done").transition(.opacity)
                    } else if let startedAt = call.startedAt {
                        Text(startedAt, style: .timer).monospacedDigit().opacity(0.85).transition(.opacity)
                    }
                }
                if let lesson = call.lesson {
                    if call.lessonFinished && call.lastTicked == nil {
                        Text("Lesson done").transition(.opacity)
                    } else {
                        GoalsPill(lesson: lesson, name: name, met: call.goalsMet, ticked: call.lastTicked, peek: call.peek)
                            .id(lesson.id)
                            .transition(.opacity)
                    }
                }
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).opacity(0.7)
            }
            .font(.subheadline).foregroundStyle(.white).lineLimit(1)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .contentShape(.capsule)
        }
        .glassEffect(pulse ? .regular.tint(Color.accentColor.opacity(0.45)) : LessonStyle.glass, in: .capsule)
        .animation(.easeInOut(duration: 0.2), value: call.lastTicked)
        .animation(.easeInOut(duration: 0.2), value: statusWord)
        .animation(.easeInOut(duration: 0.3), value: call.lesson?.id)
        .animation(.easeInOut(duration: 0.3), value: call.lessonFinished)
        .animation(.easeInOut(duration: 0.3), value: call.doneHold)
        .animation(.easeInOut(duration: 0.3), value: call.peek)
        .sensoryFeedback(.impact(weight: .medium), trigger: call.lessonStartedAt) { _, new in new != nil }
        .sensoryFeedback(.success, trigger: call.lessonFinished) { _, new in new }
        .padding(.horizontal, 16).padding(.top, 8)
        .accessibilityLabel(headerLabel)
        .accessibilityHint("Opens the lessons menu")
    }

    /// Only for states the face can't show: muted, and a think long enough to wonder about.
    private var statusWord: String? {
        if call.muted { return "Muted" }
        if call.phase == .thinking && thinkingLong { return "Thinking…" }
        return nil
    }

    private var headerLabel: String {
        var parts = [name]
        if let statusWord { parts.append(statusWord) }
        if let lesson = call.lesson {
            if call.lessonFinished {
                parts.append("Lesson done")
            } else {
                var lessonPart = "Lesson"
                if let left = lesson.minutesLeft(elapsed: call.lessonElapsed) {
                    lessonPart += left == 1 ? ", about 1 minute left" : ", about \(left) minutes left"
                }
                parts.append(lessonPart)
                parts.append("\(call.goalsMet.count) of \(lesson.goals.count) goals")
            }
        } else {
            parts.append("\(Int(call.elapsed / 60)) min")
        }
        return parts.joined(separator: ", ")
    }

    /// In a lesson: its goals (ticked or not, plus what's still missing once time is up), the cue card,
    /// Stop Lesson and the other lessons. In free talk: the lessons, interviews first.
    @ViewBuilder private var headerMenu: some View {
        if let lesson = call.lesson {
            Section("Goals") {
                if !call.lessonFinished, let left = lesson.minutesLeft(elapsed: call.lessonElapsed) {
                    Button("About \(left) min left", systemImage: "clock") {}.disabled(true)
                }
                ForEach(lesson.goals) { goal in
                    Button {} label: {
                        Label(Lesson.named(goal.text, name),
                              systemImage: call.goalsMet.contains(goal.id) ? "checkmark.circle.fill" : "circle")
                    }
                    .disabled(true)
                }
                if !call.lessonDone, let missing = lesson.missing(elapsed: call.lessonElapsed, spoken: call.lessonSpoken,
                                                                   goalsMet: call.goalsMet.count) {
                    Button(missing, systemImage: "hourglass") {}.disabled(true)
                }
            }
            // After a finished lesson the next one stays here once its chips have gone.
            if call.lessonFinished, let next = call.nextLesson {
                Button("Next Lesson: \(next.title)", systemImage: "play.circle") { call.practise(next) }
            }
            if lesson.card != nil {
                Button("Show Cue Card", systemImage: "rectangle.portrait.on.rectangle.portrait") { cueShown = true }
            }
            Button("Stop Lesson", systemImage: "stop.circle") { call.stopPractice() }
            Menu("Other Lessons", systemImage: "book") { lessonList }
        } else {
            lessonList
        }
    }

    /// Every lesson (interviews first, a tick on the ones done). Picking one turns this call into it.
    @ViewBuilder private var lessonList: some View {
        let catalog = LessonCatalog.shared
        let done = ProgressStore.shared.progress.completed
        ForEach([true, false], id: \.self) { interviews in
            Section(interviews ? "Job Interviews" : "More Lessons") {
                ForEach(catalog.ordered.filter { $0.isInterview == interviews }) { lesson in
                    Button { call.practise(lesson) } label: {
                        Label {
                            Text(lesson.title)
                            Text("\(lesson.minutes) min")
                        } icon: {
                            Image(systemName: done.contains(lesson.id) ? "checkmark.circle.fill" : "circle")
                        }
                    }
                    .disabled(call.lesson?.id == lesson.id)
                }
            }
        }
    }

    // MARK: Controls

    /// The same control bar in video and chat, four slots that never move: hint, mute (a big mic
    /// showing the learner's level), the Chat/Video switch (named for where it takes you), end.
    /// Captions are a setting, not a button.
    private var controls: some View {
        HStack(alignment: .bottom, spacing: 32) {
            HintButton(isOpen: call.hints.isOpen || hintWanted, pulse: hintPulse,
                       coachHint: call.coachShown == .hint ? Coach.spoken(.hint, name: name) : nil, action: hintTapped)
            // The silence ladder's last rung for B1+ (and the only rung in Hold to Talk or after a line
            // with no question): a single bounce says help is there. The first time, mark A replaces it.
            .onChange(of: call.hintNudge) { _, _ in
                guard coachMoment(.hintPulse) == nil else { return }
                hintPulse.toggle()
                AccessibilityNotification.Announcement("Hint available").post()
            }
            if call.holdMode {
                holdButton
            } else {
                VStack(spacing: 6) {
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        call.muted.toggle()
                    } label: {
                        ZStack {
                            if !call.muted && call.hearing {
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
                    .coachTarget(.mic)
                    .accessibilityLabel(call.muted ? "Unmute" : "Mute")
                    .accessibilityHint(call.coachShown == .talkOver ? Coach.spoken(.talkOver, name: name) : "")
                    Text(call.muted ? "Unmute" : "Mute").font(.caption).accessibilityHidden(true)
                }
            }
            control(videoMode ? "text.bubble.fill" : "video.fill", videoMode ? "Chat" : "Video") {
                UISelectionFeedbackGenerator().selectionChanged()
                withAnimation(.easeInOut(duration: 0.3)) { videoMode.toggle() }
            }
            .accessibilityLabel(videoMode ? "Show chat" : "Show video")
            VStack(spacing: 6) {
                Button {
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                    call.end()
                } label: {
                    Image(systemName: "phone.down.fill").font(.title3).frame(width: 54, height: 54)
                        .background(.red, in: .circle).foregroundStyle(.white)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("End call")
                Text("End").font(.caption).accessibilityHidden(true)
            }
        }
        .padding(.bottom, 10)
        // Mark B: her long reply is the moment; the marks go when the learner talks, when her line
        // ends (B), or after 6 s (coachMoment).
        .onChange(of: call.longReply) { _, _ in coachMoment(.longReply) }
        .onChange(of: call.voiceActive) { _, active in
            if active, call.coach == .hint { call.coach = nil }
        }
        .onChange(of: call.hearing) { _, hearing in
            if hearing, call.coach == .talkOver { call.coach = nil }
        }
        .onChange(of: call.phase) { _, phase in
            guard phase != .speaking else { return }
            if call.coach == .talkOver { call.coach = nil }
            if coachSayLater {
                coachSayLater = false
                if phase == .listening { announceCoach(.talkOver) }
            }
        }
    }

    /// The Hint button works at any time: while she's talking it lights up and the hints open when
    /// she's done (so it doesn't flicker between enabled and dimmed on every turn).
    private func hintTapped() {
        withAnimation(.easeInOut(duration: 0.3)) {
            if call.coach == .hint { call.coach = nil }  // mark A has done its job
            if call.hints.isOpen || hintWanted {
                hintWanted = false
                let auto = call.hints.isOpen && call.hints.autoOpened
                if auto { call.autoHintsClosed() }  // the ladder opened it
                call.hints.close()
                if auto { coachMoment(.autoHintsClosed) }  // A1/A2: mark A shows where that help came from
            } else {
                // The learner found Hint on their own: mark A never shows.
                call.hintsOpenedSelf = true
                Coach.markDone(.hint)
                if call.phase == .listening, call.hints.hints != nil {
                    call.hints.open()
                } else {
                    hintWanted = true
                }
            }
        }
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
            .coachTarget(.mic)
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
                .accessibilityHidden(true)
        }
    }

    private func control(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Image(systemName: icon).font(.title3).frame(width: 54, height: 54).foregroundStyle(.white)
            }
            .buttonStyle(PressStyle())
            .glassEffect(.regular.tint(.black.opacity(0.35)), in: .circle)
            Text(label).font(.caption).accessibilityHidden(true)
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
        ChatView(call: call, name: name, showOffer: transient == .offer, header: { callHeader }) {
            VStack(spacing: 8) {
                transientSlot(video: false)
                controls
            }
            .overlayPreferenceValue(CoachTargets.self) { coachOverlay($0) }
            .animation(.easeInOut(duration: 0.3), value: transient)
        }
    }
}

/// Settings > About > Copy My Practice Stats: the exact text that gets copied or shared, from the
/// practice log (numbers only). One primary Copy button; Share in the toolbar. Nothing is sent by the app.
struct PracticeStatsView: View {
    let call: CallEngine
    @State private var copied = false

    var body: some View {
        let text = PracticeSummary.text(log: PracticeLogStore.shared.log,
                                        progressDays: ProgressStore.shared.progress.days, env: .current(call))
        Form {
            Section {
                Text(text).font(.footnote.monospaced()).textSelection(.enabled)
            } header: {
                Text("This is everything that will be shared")
            } footer: {
                Text("Numbers only, no transcripts or names. Saybol doesn't send it; you choose where to paste or share it.")
            }
            Section {
                Button(copied ? "Copied" : "Copy") {
                    UIPasteboard.general.string = text
                    copied = true
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { copied = false }
        .toolbar { ShareLink(item: text) }
        .navigationTitle("Practice Stats")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension PracticeSummary.Env {
    /// The app, iPhone model, iOS and the listening settings, as Settings shows them.
    @MainActor static func current(_ call: CallEngine) -> Self {
        let info = Bundle.main.infoDictionary
        var model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
        if model.isEmpty {
            var u = utsname()
            uname(&u)
            model = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        let brain = call.brainChoice == .smarter ? "Smarter" : (CallEngine.appleBrainAvailable ? "Standard" : "Basic")
        let level = ProgressStore.shared.progress.level?.rawValue ?? "B1 (not set)"
        let accent = SpeechAccent.current().title
        return Self(version: info?["CFBundleShortVersionString"] as? String ?? "?",
                    build: info?["CFBundleVersion"] as? String ?? "?",
                    model: model, os: UIDevice.current.systemVersion, brain: brain, level: level,
                    accent: accent, patience: TurnPacing.Patience.current().title,
                    speed: SpeakingSpeed.current().title, micMode: MicMode.name,
                    holdToTalk: UserDefaults.standard.bool(forKey: "holdToTalk"))
    }
}

/// Settings > Listening > What I'm Practising For: the goal, and the date for interviews and exams.
private struct GoalSettingsView: View {
    /// The date "Remind me the day before" was turned on for (InterviewReminder.swift); nil is off.
    @AppStorage(InterviewReminder.key) private var reminderDay: String?
    @State private var reminderRefused = false  // iOS said no to notifications

    var body: some View {
        let progress = ProgressStore.shared.progress
        let today = Calendar.current.startOfDay(for: Date())
        let soon = Calendar.current.date(byAdding: .day, value: 3, to: today) ?? today
        let range = today...(Calendar.current.date(byAdding: .day, value: 365, to: today) ?? today)
        let day = progress.goalDay.flatMap { LearnerProgress.date(fromKey: $0) }
        Form {
            Section {
                Picker("Practising For", selection: Binding(
                    get: { ProgressStore.shared.progress.learnerGoal },
                    set: { g in ProgressStore.shared.update { $0.setGoal(g, day: day) } })) {
                    Text("Not set").tag(LearnerGoal?.none)
                    ForEach(LearnerGoal.allCases) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } footer: {
                if progress.learnerGoal?.hasDate != true { Text("Stays on this iPhone.") }
            }
            if let goal = progress.learnerGoal, goal.hasDate {
                Section {
                    Toggle("I know the date", isOn: Binding(
                        get: { ProgressStore.shared.progress.goalDay != nil },
                        set: { on in ProgressStore.shared.update { $0.setGoal(goal, day: on ? soon : nil) } }))
                    if let day {
                        DatePicker("Date", selection: Binding(
                            get: { day },
                            set: { d in ProgressStore.shared.update { $0.setGoal(goal, day: d) } }),
                                   in: range, displayedComponents: .date)
                        // Off until turned on, for this date only; iOS asks for permission at that moment.
                        Toggle("Remind me the day before", isOn: Binding(
                            get: { reminderDay != nil && reminderDay == progress.goalDay },
                            set: { on in
                                reminderRefused = false
                                guard on else {
                                    reminderDay = nil
                                    InterviewReminder.sync()
                                    return
                                }
                                Task {
                                    if await InterviewReminder.allow() {
                                        reminderDay = ProgressStore.shared.progress.goalDay
                                        InterviewReminder.sync()
                                    } else {
                                        reminderRefused = true
                                    }
                                }
                            }))
                    }
                } header: {
                    Text("When is it?")
                } footer: {
                    if reminderRefused {
                        Text("Notifications are off for Saybol. Turn them on in the Settings app to get the reminder.")
                    } else {
                        Text(InterviewReminder.note(agreed: reminderDay, goalDay: progress.goalDay) ?? "Stays on this iPhone.")
                    }
                }
            }
        }
        .navigationTitle("Practising For")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
extension ContentView {
    /// -saybolFixture <name> (Fixture.swift): the screen in its set state, the avatar stopped on one frame.
    fileprivate func openFixture(_ fixture: Fixture) {
        call.avatar.freeze()
        switch fixture {
        case .start, .startReturning:
            break
        case .recapLesson, .recapFree, .recapEmpty:
            call.recap = fixture.recap(voiceId: call.voiceId ?? Persona.voices[0].id, name: name)
        case .coachRemembers:
            coachDraw = 1
            call.coach = .remembers
        case .coachHint, .coachMic:
            call.fixtureCall = true
            call.lines = fixture.lines
            call.phase = fixture == .coachMic ? .speaking : .listening
            coachDraw = 1
            call.coach = fixture == .coachMic ? .talkOver : .hint
        case .remembered, .rememberedEmpty:
            showSettings = true
            fixtureRemembered = true
        }
    }
}
#endif
