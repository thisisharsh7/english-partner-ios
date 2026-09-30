import SwiftUI

/// After a call with a lesson, about the lesson part only (from the switch): completed or practised,
/// time and own speaking, goals met, up to 3 "say it better" lines to play in the character's voice,
/// the lesson's phrases, the streak, then Try again / Next lesson / Done.
/// Research notes: lessons_implementation.md 4.5, seamless_lessons_flow.md.
struct RecapView: View {
    let recap: LessonRecap
    let playing: String?
    let play: (String) -> Void
    let tryAgain: () -> Void
    let next: Lesson?
    let startNext: (Lesson) -> Void
    let done: () -> Void

    private var lesson: Lesson { recap.lesson }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                header
                HStack(spacing: 10) {
                    tile(LessonStyle.time(recap.seconds), "Time")
                    tile(LessonStyle.time(recap.spoken), "You spoke")
                    tile("\(recap.goalsMet.count) of \(lesson.goals.count)", "Goals")
                }
                if recap.hintsUsed > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Hints used: \(recap.hintsUsed)", systemImage: "lightbulb").font(.subheadline)
                        if !recap.hintsVerbatim.isEmpty {
                            Text("You read \(recap.hintsVerbatim.count == 1 ? "a hint" : "\(recap.hintsVerbatim.count) hints") word for word. Next time, try saying it in your own words.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(lesson.goals) { goal in
                        let met = recap.goalsMet.contains(goal.id)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(met ? Color.accentColor : .white.opacity(0.5))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Lesson.named(goal.text, recap.name))
                                if !met { Text(goal.hint).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(met ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                sayItBetter
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 16)
        }
        .scrollContentBackground(.hidden)
        .background(backdrop)
        .safeAreaBar(edge: .bottom) { buttons }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Portrait(voice: recap.voiceId, size: 84, ring: recap.completed ? Color.accentColor : .white.opacity(0.4))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: recap.completed ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                        .font(.title2).foregroundStyle(Color.accentColor)
                        .background(Circle().fill(Color(red: 0.06, green: 0.07, blue: 0.10)).padding(2))
                        .offset(x: 6, y: 6)
                }
                .padding(.bottom, 6)
            Text(recap.completed ? "Lesson complete" : "Practised").font(.title.bold()).fontDesign(.rounded)
            Text(recap.completed ? lesson.title : "\(lesson.title): good try. Once more to finish it.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
            let streak = ProgressStore.shared.progress.streak()
            if streak > 0 {
                Label(streak == 1 ? "1 day of speaking" : "\(streak) days in a row", systemImage: "flame.fill")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).fontDesign(.rounded).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    /// Written after the call by a short model session; while waiting, a placeholder. If it found
    /// nothing (or failed), no section: never made-up corrections. The lesson's phrases always follow.
    @ViewBuilder private var sayItBetter: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let better = recap.better, !better.isEmpty {
                Text("SAY IT BETTER").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(better, id: \.self) { pair in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("You: \(pair.said)").font(.subheadline).foregroundStyle(.white.opacity(0.6))
                            Text(pair.better).font(.body.weight(.semibold))
                        }
                        Spacer(minLength: 0)
                        playButton(pair.better)
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 14))
                }
            } else if recap.better == nil {
                Text("SAY IT BETTER").font(.caption.bold()).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("\(recap.name) is looking over what you said…").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            Text("PHRASES TO TRY NEXT TIME").font(.caption.bold()).foregroundStyle(.secondary)
                .padding(.top, recap.better?.isEmpty == false ? 10 : 0)
            ForEach(lesson.phrases, id: \.text) { phrase in
                HStack(spacing: 12) {
                    Text(phrase.text).font(.body.weight(.medium))
                    Spacer(minLength: 0)
                    if !phrase.text.contains("...") { playButton(phrase.text) }  // "..." can't be said aloud
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.25), value: recap.better)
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

    private var buttons: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button(action: tryAgain) {
                    Label("Try again", systemImage: "arrow.counterclockwise")
                        .font(.headline).fontDesign(.rounded).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
                }
                .buttonStyle(PressStyle())
                .glassEffect(LessonStyle.glass, in: .capsule)
                if let next {
                    Button { startNext(next) } label: {
                        Label("Next lesson", systemImage: "chevron.right")
                            .labelStyle(TrailingIcon())
                            .font(.headline).fontDesign(.rounded)
                            .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(LessonStyle.green)
                    .accessibilityHint(next.title)
                }
            }
            Button("Done", action: done)
                .font(.headline).foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: 88, minHeight: 44)
                .buttonStyle(PressStyle())
        }
        .padding(.horizontal, 16).padding(.bottom, 4)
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

/// Title first, icon after ("Next lesson >").
private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.title; configuration.icon }
    }
}
