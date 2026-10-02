import SwiftUI

/// In a lesson: a small ring and "Goals 1/3" inside the call's one header capsule (its menu lists
/// the goals and the time left); an exam cue card that closes itself; her lesson offer as chips.
/// The same in video and chat. Research notes: lessons_implementation.md 4.4,
/// seamless_lessons_flow.md, ui_details_audit.md (C1, C6), lesson_start_end_ux.md.

enum LessonStyle {
    /// The call button's green (darker than system green, so white text stays readable).
    static let green = Color(red: 0.13, green: 0.55, blue: 0.25)
    static let glass = Glass.regular.tint(.black.opacity(0.35))

    static func time(_ seconds: Double) -> String { CallRecap.clock(seconds) }
}

/// Her offer as one line of chips: "Start lesson" / "Next lesson" and "Just chat" ("Try HR round?"
/// alone after a mention, "Just chat" alone after an automatic start). Her spoken line carries the
/// title and length; the chips carry only the decision. Saying yes or no works too. No haptic when
/// they appear: the haptic is at the switch.
struct OfferChips: View {
    let offer: CallEngine.Offer
    let accept: () -> Void
    let decline: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let label = offer.kind.accept(offer.lesson) {
                Button(action: accept) {
                    Label(label, systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                }
                .buttonStyle(PressStyle())
                .glassEffect(.regular.tint(Color.accentColor.opacity(0.75)), in: .capsule)
                .accessibilityHint("\(offer.lesson.title), \(offer.lesson.minutes) minutes")
            }
            if let label = offer.kind.decline {
                Button(action: decline) {
                    Text(label)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                }
                .buttonStyle(PressStyle())
                .glassEffect(LessonStyle.glass, in: .capsule)
            }
        }
        .fontDesign(.rounded)
    }
}

/// The lesson ring: empty at the switch, filled with a check when the lesson is done.
struct LessonRing: View {
    let progress: Double
    let done: Bool

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 3)
            Circle().trim(from: 0, to: done ? 1 : progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if done {
                Image(systemName: "checkmark").font(.system(size: 8, weight: .black)).foregroundStyle(Color.accentColor)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 16, height: 16)
        .animation(.easeInOut(duration: 0.3), value: progress)
        .animation(.easeInOut(duration: 0.3), value: done)
        .accessibilityHidden(true)  // the header's label says it
    }
}

/// The ring fills as far as the slower of time and the learner's own speaking, so staying quiet
/// doesn't fill it. No countdown: time up doesn't end the lesson, so ticking digits would promise an
/// ending that doesn't come. The time left is a row in the header menu.
struct LessonClock: View {
    let lesson: Lesson
    let startedAt: Date
    let spoken: Double
    let done: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = context.date.timeIntervalSince(startedAt)
            LessonRing(progress: Lesson.ringProgress(elapsed: elapsed, minutes: lesson.minutes, spoken: spoken,
                                                     speakSeconds: lesson.completion.speakSeconds), done: done)
        }
    }
}

/// "Goals 1/3" inside the header capsule; a goal that just ticked shows by name for a moment, and a
/// peek ("Next: Talk about your studies…", "Talk 20 s more") takes the same slot for 3 s. The
/// checklist itself is in the header menu.
struct GoalsPill: View {
    let lesson: Lesson
    let name: String
    let met: Set<String>
    let ticked: Lesson.Goal?
    var peek: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let ticked {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                // The longest goal fits at 375 pt only slightly smaller.
                Text(Lesson.named(ticked.text, name)).lineLimit(1).minimumScaleFactor(0.75)
            } else if let peek {
                Text(peek).lineLimit(1).minimumScaleFactor(0.75)
            } else {
                Text("Goals \(met.count)/\(lesson.goals.count)").monospacedDigit()
            }
        }
        .contentTransition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: ticked)
        .animation(.easeInOut(duration: 0.3), value: peek)
        .sensoryFeedback(.success, trigger: met.count)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(ticked.map { "Goal done: \(Lesson.named($0.text, name))" }
                            ?? peek ?? "\(met.count) of \(lesson.goals.count) goals")
    }
}

/// An exam cue card (IELTS Part 2): the task, then the points to cover. Its own card, shown for the
/// preparation and closed by `hide` (or by the call when the learner starts talking).
struct CueCard: View {
    let lines: [String]
    var hide: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                if let first = lines.first { Text(first).font(.headline).fontDesign(.rounded) }
                Spacer(minLength: 8)
                if let hide {
                    Button(action: hide) {
                        Text("Hide").font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Hide cue card")
                        .padding(.vertical, -12)  // 44 pt to tap without making the card taller
                }
            }
            ForEach(Array(lines.dropFirst().enumerated()), id: \.offset) { i, line in
                Text(i == 0 ? line : "·  \(line)").font(.subheadline).foregroundStyle(.white.opacity(i == 0 ? 0.7 : 0.9))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.accentColor.opacity(0.5), lineWidth: 1))
    }
}
