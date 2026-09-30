import SwiftUI

/// Lessons on the start screen: the streak pill, the Today's lesson card, the lessons list (level
/// chips, one section per category) and a lesson's detail with its goals, phrases, character and
/// Start button. Same look as the rest of the app: dark glass, PressStyle, the coral accent.
/// Research notes: lessons_implementation.md 4.1-4.3.

/// Category icons for the list and the card.
enum LessonStyle {
    static func icon(_ category: String) -> String {
        switch category {
        case "Everyday": "cup.and.saucer.fill"
        case "Social": "person.2.fill"
        case "Travel and errands": "airplane"
        case "Work and career": "briefcase.fill"
        case "Exams": "graduationcap.fill"
        case "Fix common mistakes": "wand.and.stars"
        default: "text.bubble.fill"
        }
    }

    /// The call button's green (darker than system green, so white text stays readable).
    static let green = Color(red: 0.13, green: 0.55, blue: 0.25)
    static let glass = Glass.regular.tint(.black.opacity(0.35))

    static func time(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Days in a row with a minute of speaking; tap for today's minutes. Grey at 0.
struct StreakPill: View {
    let progress: LearnerProgress
    @State private var showInfo = false

    var body: some View {
        let days = progress.streak()
        Button { showInfo = true } label: {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill").foregroundStyle(days > 0 ? Color.accentColor : .white.opacity(0.45))
                Text("\(days)").font(.subheadline.bold()).fontDesign(.rounded).monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(PressStyle())
        .glassEffect(LessonStyle.glass, in: .capsule)
        .accessibilityLabel("\(days) day streak")
        .popover(isPresented: $showInfo) {
            let today = progress.seconds() / 60
            VStack(alignment: .leading, spacing: 6) {
                Text(days == 1 ? "1 day in a row" : "\(days) days in a row").font(.headline).fontDesign(.rounded)
                Text("\(today, format: .number.precision(.fractionLength(0...1))) of \(progress.dailyGoalSeconds / 60) min spoken today")
                    .font(.subheadline)
                ProgressView(value: min(1, progress.seconds() / Double(progress.dailyGoalSeconds))).tint(.accentColor)
                Text("A minute of speaking keeps the streak. \(Int(progress.totalSeconds / 60)) min in total.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(width: 260)
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// Done, partly done or not tried, for the list and the card.
struct LessonMark: View {
    let lesson: Lesson
    let record: LearnerProgress.LessonRecord?

    var body: some View {
        if let record, record.completedAt != nil {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                .overlay(alignment: .topTrailing) {
                    if record.bestGoals >= lesson.goals.count {  // every goal: a star, the reason to retry
                        Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(.yellow).offset(x: 4, y: -3)
                    }
                }
                .accessibilityLabel(record.bestGoals >= lesson.goals.count ? "Done, every goal" : "Done")
        } else if let record, record.attempts > 0 {
            Image(systemName: "circle.lefthalf.filled").foregroundStyle(Color.accentColor.opacity(0.8))
                .accessibilityLabel("Practised")
        }
    }
}

/// Between the faces and the call button: one title line and one subtitle, so the face stays up top.
struct TodaysLessonCard: View {
    let lesson: Lesson
    let record: LearnerProgress.LessonRecord?
    let note: String?
    let open: () -> Void
    let openAll: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Image(systemName: LessonStyle.icon(lesson.category)).font(.title3).foregroundStyle(Color.accentColor)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("TODAY'S LESSON").font(.caption2.bold()).foregroundStyle(Color.accentColor)
                            Text("\(lesson.level.rawValue) · \(lesson.minutes) min").font(.caption2).foregroundStyle(.white.opacity(0.7))
                            LessonMark(lesson: lesson, record: record).font(.caption2)
                        }
                        Text(lesson.title).font(.headline).fontDesign(.rounded).lineLimit(1)
                        Text(note ?? lesson.summary).font(.caption).lineLimit(1)
                            .foregroundStyle(note == nil ? .white.opacity(0.75) : .orange)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14).padding(.vertical, 10)
                .foregroundStyle(.white)
            }
            .buttonStyle(PressStyle())
            .accessibilityHint("Shows the lesson")
            Button(action: openAll) {
                VStack(spacing: 2) {
                    Image(systemName: "list.bullet").font(.body.weight(.semibold))
                    Text("All").font(.caption2)
                }
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("All lessons")
        }
        .glassEffect(LessonStyle.glass, in: .rect(cornerRadius: 20))
    }
}

/// The lessons list, a large sheet: level chips on top, a section per category.
struct LessonsSheet: View {
    @Binding var path: [Lesson]
    let voiceId: String
    let start: (Lesson, String) -> Void
    @Environment(\.dismiss) private var dismiss
    private var store: ProgressStore { ProgressStore.shared }
    private let catalog = LessonCatalog.shared

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(catalog.categories, id: \.self) { category in
                    let lessons = catalog.lessons.filter { $0.category == category && (level == nil || $0.level == level) }
                    if !lessons.isEmpty {
                        Section {
                            ForEach(lessons) { lesson in
                                NavigationLink(value: lesson) { LessonRow(lesson: lesson, record: store.record(lesson.id)) }
                                    .listRowBackground(Color.white.opacity(0.06))
                            }
                        } header: {
                            Label(category, systemImage: LessonStyle.icon(category))
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.06, green: 0.07, blue: 0.10).ignoresSafeArea())
            .safeAreaBar(edge: .top) { chips }
            .navigationTitle("Lessons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(for: Lesson.self) { lesson in
                LessonDetail(lesson: lesson, voiceId: voiceId, record: store.record(lesson.id), start: start)
            }
        }
    }

    private var level: Level? { store.progress.level }

    /// All, A1..B2. The choice is remembered (it also picks Today's lesson).
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", selected: level == nil) { store.update { $0.level = nil } }
                ForEach(Level.allCases) { l in
                    chip(l.rawValue, selected: level == l) { store.update { $0.level = l } }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .sensoryFeedback(.selection, trigger: level)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold)).fontDesign(.rounded)
                .foregroundStyle(.white)
                .padding(.horizontal, 16).frame(minHeight: 36)
        }
        .buttonStyle(PressStyle())
        .glassEffect(selected ? .regular.tint(Color.accentColor.opacity(0.75)) : LessonStyle.glass, in: .capsule)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct LessonRow: View {
    let lesson: Lesson
    let record: LearnerProgress.LessonRecord?

    var body: some View {
        HStack(spacing: 12) {
            Portrait(voice: lesson.role.voice, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.title).font(.body.weight(.semibold)).fontDesign(.rounded)
                Text("\(lesson.level.rawValue) · \(lesson.minutes) min" + (practised ? " · Practised" : ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            LessonMark(lesson: lesson, record: record).font(.title3)
        }
        .padding(.vertical, 2)
    }

    private var practised: Bool { record.map { $0.completedAt == nil && $0.attempts > 0 } ?? false }
}

/// One lesson before starting: the scene, goals, phrases, who plays it, and Start.
struct LessonDetail: View {
    let lesson: Lesson
    let record: LearnerProgress.LessonRecord?
    let start: (Lesson, String) -> Void
    @State private var voice: String

    init(lesson: Lesson, voiceId: String, record: LearnerProgress.LessonRecord?, start: @escaping (Lesson, String) -> Void) {
        self.lesson = lesson
        self.record = record
        self.start = start
        _voice = State(initialValue: lesson.role.voice)
    }

    private var name: String { Persona.voices.first { $0.id == voice }?.name ?? "Maya" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(lesson.title).font(.largeTitle.bold()).fontDesign(.rounded)
                    Text("\(lesson.level.rawValue) · \(lesson.category) · \(lesson.minutes) min")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("\(lesson.role.scene) You play \(lesson.role.learner); \(name) plays \(lesson.role.character).")
                        .font(.body).foregroundStyle(.white.opacity(0.85))
                        .padding(.top, 4)
                }
                if let card = lesson.card { CueCard(lines: card) }
                section("Goals") {
                    ForEach(lesson.goals) { goal in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "circle").foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Lesson.named(goal.text, name))
                                Text(goal.hint).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Text("Complete it with \(lesson.completion.goals) of \(lesson.goals.count) goals and \(LessonStyle.time(Double(lesson.completion.speakSeconds))) of your own speaking in \(lesson.minutes) min.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                section("Useful phrases") {
                    ForEach(lesson.phrases, id: \.text) { phrase in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(phrase.text).font(.body.weight(.medium))
                            if let hint = phrase.hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                section("With") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Persona.voices, id: \.id) { v in
                                let selected = voice == v.id
                                Button { voice = v.id } label: {
                                    VStack(spacing: 4) {
                                        Portrait(voice: v.id, size: selected ? 52 : 44, ring: selected ? .white : nil)
                                            .frame(width: 60, height: 60)
                                        Text(v.id == lesson.role.voice ? "Suggested" : v.name).font(.caption2)
                                            .foregroundStyle(v.id == lesson.role.voice ? Color.accentColor : .secondary)
                                    }
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(v.name), \(v.label) accent" + (v.id == lesson.role.voice ? ", suggested" : ""))
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                        .animation(.spring(duration: 0.25), value: voice)
                    }
                    .scrollClipDisabled()
                    .sensoryFeedback(.selection, trigger: voice)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.06, green: 0.07, blue: 0.10).ignoresSafeArea())
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 8) {
                Button { start(lesson, voice) } label: {
                    Label("Start lesson with \(name)", systemImage: "phone.fill")
                        .font(.headline).fontDesign(.rounded).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(LessonStyle.green)
                if let record, record.attempts > 0 {
                    Text("Best: \(record.bestGoals) of \(lesson.goals.count) goals · \(LessonStyle.time(record.bestSpokenSeconds)) spoken")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(.caption.bold()).foregroundStyle(.secondary)
            content()
        }
    }
}

/// An exam cue card (IELTS Part 2): the task, then the points to cover.
struct CueCard: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let first = lines.first { Text(first).font(.headline).fontDesign(.rounded) }
            ForEach(Array(lines.dropFirst().enumerated()), id: \.offset) { i, line in
                Text(i == 0 ? line : "·  \(line)").font(.subheadline).foregroundStyle(.white.opacity(i == 0 ? 0.7 : 0.9))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.accentColor.opacity(0.5), lineWidth: 1))
    }
}
