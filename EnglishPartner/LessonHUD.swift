import SwiftUI

/// In a lesson call: a small ring with the time left in the header (in place of the call timer),
/// and a goals pill under it that opens to the checklist. The same in video and chat.
/// Research notes: lessons_implementation.md 4.4.

/// The ring fills as far as the slower of time and the learner's own speaking, so staying quiet
/// doesn't fill it; the label says what's missing.
struct LessonClock: View {
    let lesson: Lesson
    let startedAt: Date
    let spoken: Double
    let goalsMet: Int
    let done: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = context.date.timeIntervalSince(startedAt)
            let progress = done ? 1 : Lesson.ringProgress(elapsed: elapsed, minutes: lesson.minutes,
                                                          spoken: spoken, speakSeconds: lesson.completion.speakSeconds)
            HStack(spacing: 6) {
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                    Circle().trim(from: 0, to: progress)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if done { Image(systemName: "checkmark").font(.system(size: 8, weight: .black)).foregroundStyle(Color.accentColor) }
                }
                .frame(width: 16, height: 16)
                .animation(.easeInOut(duration: 0.4), value: progress)
                Text(label(elapsed: elapsed)).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func label(elapsed: Double) -> String {
        if done { return "Lesson complete" }
        let left = Double(lesson.minutes * 60) - elapsed
        if left > 0 { return "\(LessonStyle.time(left)) left" }
        let speakLeft = Double(lesson.completion.speakSeconds) - spoken
        if speakLeft > 0 { return "Keep talking: \(Int(speakLeft.rounded(.up))) s more" }
        if goalsMet < lesson.completion.goals { return "One more goal" }
        return "Almost done"
    }
}

/// "Goals 1/3", tap for the checklist (and the cue card, for a lesson that has one). A goal that
/// just ticked shows by name for a moment even while it's closed.
struct GoalsPill: View {
    let lesson: Lesson
    let name: String
    let met: Set<String>
    let ticked: Lesson.Goal?
    @State private var expanded: Bool

    init(lesson: Lesson, name: String, met: Set<String>, ticked: Lesson.Goal?) {
        self.lesson = lesson
        self.name = name
        self.met = met
        self.ticked = ticked
        _expanded = State(initialValue: lesson.card != nil)  // the cue card is needed from the start
    }

    var body: some View {
        Button { withAnimation(.spring(duration: 0.3)) { expanded.toggle() } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if let ticked {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                        Text(Lesson.named(ticked.text, name)).lineLimit(1)
                    } else {
                        Image(systemName: "checklist")
                        Text("Goals \(met.count)/\(lesson.goals.count)").monospacedDigit()
                    }
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .font(.subheadline)
                .contentTransition(.opacity)
                if expanded {
                    if let card = lesson.card { CueCard(lines: card) }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(lesson.goals) { goal in
                            let done = met.contains(goal.id)
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(done ? Color.accentColor : .white.opacity(0.6))
                                Text(Lesson.named(goal.text, name))
                                    .strikethrough(done, color: .white.opacity(0.6))
                                    .foregroundStyle(.white.opacity(done ? 0.6 : 1))
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(done ? .isSelected : [])
                        }
                    }
                }
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 12).padding(.vertical, expanded ? 10 : 5)
            .frame(maxWidth: expanded ? 340 : nil, alignment: .leading)
        }
        .buttonStyle(PressStyle())
        .glassEffect(LessonStyle.glass, in: .rect(cornerRadius: expanded ? 18 : 15))
        .animation(.easeInOut(duration: 0.25), value: ticked)
        .sensoryFeedback(.success, trigger: met.count)
        .accessibilityHint(expanded ? "Hides the goals" : "Shows the goals")
    }
}
