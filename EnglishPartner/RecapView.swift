import SwiftUI

/// The one recap after a call, for a lesson (the lesson part only, from the switch) and for free talk:
/// a headline from facts, one stats line, at most 2 "I heard / Better" pairs to play in her voice,
/// the unmet goals after an unfinished lesson, the lesson's phrases and the conversation behind
/// disclosures, an honest footer, and one prominent button. Fits one screen in the common case.
/// Rules in CallRecap (Recap.swift). Research notes: lesson_start_end_ux.md 4.2,
/// lessons_implementation.md 4.5, competitor_lessons_improvements.md 4.
struct CallRecapView: View {
    let recap: CallRecap
    let playing: String?
    let play: (String) -> Void
    /// The learner's answer to "Want tips after chats?" (true = Yes).
    let answer: (Bool) -> Void
    let act: (CallRecap.Action) -> Void
    /// The helpline card from the call, if it was still open: kept at the top (a person in crisis may
    /// hang up first).
    var safetyCard: SafetyCard? = nil
    var closeCard: () -> Void = {}
    @State private var answered: Bool?
    @State private var showPhrases = false
    @State private var showTranscript = false
    @State private var showInfo = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let safetyCard { HelplineCard(card: safetyCard, close: closeCard) }
                header
                if !recap.nextTime.isEmpty { nextTime }
                sayItBetter
                VStack(spacing: 0) {
                    if let lesson = recap.lesson?.lesson, !lesson.phrases.isEmpty {
                        disclosure("Lesson phrases", open: $showPhrases) { phrases(lesson) }
                    }
                    if !recap.transcript.isEmpty {
                        disclosure("Your conversation", open: $showTranscript) { transcript }
                    }
                }
                if recap.asks { question }
                Text("Practice feedback from on-device AI. It can be wrong, and it isn't a score.")
                    .font(.caption).foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Opt-in, in the footer (details budget: no new card): opens Mail, sends nothing by itself.
                if let mail = recap.interviewFeedback {
                    Link("How did your interview go? Tell us", destination: mail)
                        .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                        .frame(minHeight: 44).padding(.top, -16)
                        .accessibilityHint("Opens Mail. Nothing is sent unless you send it.")
                }
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 16)
        }
        .scrollContentBackground(.hidden)
        .background(backdrop)
        .safeAreaBar(edge: .bottom) { buttons }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(spacing: 6) {
            Portrait(voice: recap.voiceId, size: 64,
                     ring: recap.lesson?.completed == true ? Color.accentColor : .white.opacity(0.4))
                .padding(.bottom, 6)
            Text(recap.headline).font(.title2.bold()).fontDesign(.rounded)
            Text(recap.subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            Text(recap.stats).font(.footnote).monospacedDigit().foregroundStyle(.white.opacity(0.8)).padding(.top, 2)
            if let line = recap.turnsLine {
                Text(line).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// An unfinished lesson: the goals still open (at most 2), each with its "Try:" line.
    private var nextTime: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Next time")
            ForEach(recap.nextTime) { goal in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "circle").foregroundStyle(.white.opacity(0.5))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Lesson.named(goal.text, recap.name))
                        Text(goal.hint).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Written after the call by a short model session; while waiting, a placeholder (the call gives
    /// up after 30 s). Nothing found: said plainly, never made-up corrections.
    private var sayItBetter: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                sectionLabel("Say it better")
                Button { showInfo.toggle() } label: {
                    Image(systemName: "info.circle").font(.subheadline).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(PressStyle())
                .padding(.vertical, -12)  // 44 pt to tap without making the row taller
                .accessibilityLabel("About these suggestions")
                .popover(isPresented: $showInfo) {
                    Text("Suggestions, not the only right way. Regional English, like Indian English, is fine.")
                        .font(.subheadline).padding(16).frame(width: 260)
                        .presentationCompactAdaptation(.popover)
                }
            }
            if recap.better == nil {
                HStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("\(recap.name) is reading your lines…").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            } else if recap.shownPairs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(recap.emptyLines, id: \.self) { line in
                        Text(line).font(.body).foregroundStyle(.white.opacity(0.8))
                    }
                }
            } else {
                ForEach(recap.shownPairs, id: \.self) { pair in
                    let marks = SayBetter.changes(said: pair.said, better: pair.better)
                    HStack(alignment: .center, spacing: 12) {
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 4) {
                            GridRow {
                                Text("I heard").font(.caption).foregroundStyle(.secondary)
                                Text(Self.marked(pair.said, marks.removed, added: false)).font(.subheadline).foregroundStyle(.white.opacity(0.6))
                            }
                            GridRow {
                                Text(pair.global ? "Global calls" : "Better").font(.caption).foregroundStyle(.secondary)
                                Text(Self.marked(pair.better, marks.added, added: true)).font(.body.weight(.semibold))
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Self.spoken(pair))
                        Spacer(minLength: 0)
                        playButton(pair.better)
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 14))
                    .accessibilityElement(children: .contain)
                }
            }
            if recap.better != nil, let upgrade = recap.upgrade {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Try saying it like this").font(.caption).foregroundStyle(.secondary)
                        Text(upgrade).font(.body)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    playButton(upgrade)
                }
                .padding(12)
                .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 14))
                .accessibilityElement(children: .contain)
            }
            // One note on how they spoke, under the pairs (or the empty state), once the pairs are in.
            if recap.better != nil, let note = recap.noteLine {
                Text(note).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.25), value: recap.better)
        .animation(.easeInOut(duration: 0.25), value: recap.upgrade)
    }

    /// A pair's line with the changed words marked: new words in Better bold in the accent colour,
    /// words taken out of I heard struck through (recap_feedback_quality.md P1).
    static func marked(_ text: String, _ ranges: [Range<String.Index>], added: Bool) -> AttributedString {
        var out = AttributedString(text)
        for range in ranges {
            guard let r = Range(range, in: out) else { continue }
            if added {
                out[r].foregroundColor = .accentColor
                out[r].inlinePresentationIntent = .stronglyEmphasized
            } else {
                out[r].strikethroughStyle = .single
            }
        }
        return out
    }

    /// VoiceOver: "I heard: ... Better: ... Changed: built."
    static func spoken(_ pair: SayBetter) -> String {
        let new = SayBetter.added(said: pair.said, better: pair.better)
        let label = pair.global ? "Global calls" : "Better"
        return "I heard: \(pair.said) \(label): \(pair.better)" + (new.isEmpty ? "" : " Changed: \(new.joined(separator: ", ")).")
    }

    private func phrases(_ lesson: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lesson.phrases, id: \.text) { phrase in
                HStack(spacing: 12) {
                    Text(phrase.text).font(.body.weight(.medium))
                    Spacer(minLength: 0)
                    if !phrase.text.contains("...") { playButton(phrase.text) }  // "..." can't be said aloud
                }
                .frame(minHeight: 44)
            }
        }
    }

    /// Her lines and the learner's, with a fix under the learner's line when there is one (the pairs
    /// past the first two only show here).
    private var transcript: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(recap.transcript.enumerated()), id: \.offset) { _, turn in
                VStack(alignment: .leading, spacing: 2) {
                    Text(turn.fromLearner ? "You" : recap.name).font(.caption).foregroundStyle(.secondary)
                    Text(turn.text).font(.subheadline).foregroundStyle(.white.opacity(turn.fromLearner ? 0.95 : 0.7))
                    if turn.fromLearner, let fix = recap.fix(for: turn.text) {
                        HStack(spacing: 8) {
                            Text("\(fix.global ? "On global calls" : "Better"): \(fix.better)").font(.subheadline.weight(.semibold))
                            Spacer(minLength: 0)
                            playButton(fix.better)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// A collapsed row (44 pt) with a chevron that turns when it opens.
    private func disclosure<Content: View>(_ title: String, open: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open.wrappedValue.toggle() }
            } label: {
                HStack {
                    Text(title).font(.body.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open.wrappedValue ? 90 : 0))
                }
                .foregroundStyle(.white)
                .frame(minHeight: 44)
            }
            .buttonStyle(PressStyle())
            .accessibilityValue(open.wrappedValue ? "Open" : "Closed")
            if open.wrappedValue {
                content().padding(.bottom, 8).transition(.opacity)
            }
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
    }

    /// Asked once, inline, after the first free-talk recap; the answer is stored at once (Settings >
    /// Tips After Chats changes it).
    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let answered {
                Text(answered ? "Tips after chats are on." : "No tips after chats. Turn them on in Settings.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("Want tips after chats?").font(.subheadline.weight(.semibold))
                HStack(spacing: 12) {
                    ForEach([true, false], id: \.self) { yes in
                        Button(yes ? "Yes" : "Not now") {
                            answered = yes
                            answer(yes)
                        }
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                        .frame(minWidth: 88, minHeight: 44)
                        .buttonStyle(PressStyle())
                        .glassEffect(LessonStyle.glass, in: .capsule)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 14))
        .animation(.easeInOut(duration: 0.2), value: answered)
    }

    private func playButton(_ text: String) -> some View {
        let on = playing == text
        return Button { play(text) } label: {
            Image(systemName: on ? "stop.fill" : "play.fill").font(.body).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressStyle())
        .glassEffect(on ? .regular.tint(Color.accentColor.opacity(0.7)) : LessonStyle.glass, in: .circle)
        .accessibilityLabel(on ? "Stop" : "Play in \(recap.name)'s voice")
    }

    /// One prominent button, the rest plain text.
    private var buttons: some View {
        VStack(spacing: 6) {
            Button { act(recap.primary) } label: {
                Text(CallRecap.label(recap.primary))
                    .font(.headline).fontDesign(.rounded).lineLimit(1).minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(LessonStyle.green)
            .accessibilityHint(hint(recap.primary))
            if !recap.secondary.isEmpty {
                HStack(spacing: 24) {
                    ForEach(recap.secondary, id: \.self) { action in
                        Button(CallRecap.label(action)) { act(action) }
                            .font(.headline).foregroundStyle(.white.opacity(0.85))
                            .frame(minWidth: 88, minHeight: 44)
                            .buttonStyle(PressStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 4)
    }

    private func hint(_ action: CallRecap.Action) -> String {
        if case .next(let lesson) = action { return "\(lesson.title), \(lesson.minutes) minutes" }
        return ""
    }

    /// The character's colour fading into the app's dark background, like their card on the website.
    private var backdrop: some View {
        let hex = Persona.colors[recap.voiceId] ?? 0x8E8E93
        let color = Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                          blue: Double(hex & 0xFF) / 255)
        return ZStack {
            Color(red: 0.06, green: 0.07, blue: 0.10)
            LinearGradient(colors: [color.opacity(0.45), .clear], startPoint: .top, endPoint: .center)
        }
        .ignoresSafeArea()
    }
}
