import SwiftUI

// The hint views (research notes: in_call_hints.md 3.4). The owner decides what "hear it" does
// (a neutral voice with the mic paused), so each view takes an `onHear` closure with the text to say.

/// The lightbulb in the control bar, the same size and glass as the other 54 pt controls.
/// Filled and white while the hints are open (or waiting to open when she finishes); pulses once
/// when `pulse` turns true (a silence nudge). Always enabled, so it never flickers between turns.
struct HintButton: View {
    let isOpen: Bool
    var pulse = false
    var coachHint: String?  // a coach mark's line, as the hint for the rest of the call (Coach.swift)
    let action: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Image(systemName: isOpen ? "lightbulb.fill" : "lightbulb").font(.title3).frame(width: 54, height: 54)
                    .foregroundStyle(isOpen ? .black : .white)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: pulse)
            }
            .buttonStyle(PressStyle())
            .glassEffect(isOpen ? .regular.tint(.white) : .regular.tint(.black.opacity(0.35)), in: .circle)
            .coachTarget(.hint)
            .accessibilityLabel(isOpen ? "Hide hints" : "Hint")
            .accessibilityHint(coachHint ?? "Ideas for what you could say next")
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            Text("Hint").font(.caption).accessibilityHidden(true)
        }
    }
}

/// The hint list shared by the panel and the ghost bubble: two options, then one repair phrase
/// (the details budget; a lesson's phrases are on the recap, not in the call).
struct HintChips: View {
    let engine: HintEngine
    let onHear: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach((engine.hints?.options ?? []).prefix(2)) { option in
                HintChip(engine: engine, option: option, onHear: onHear)
            }
            ForEach(engine.repairs.prefix(1)) { option in
                HintChip(engine: engine, option: option, onHear: onHear, compact: true)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: engine.hints?.options.map(\.id))
    }
}

/// One option. Tapping the words shows more (starter, frame, full sentence); at the full sentence a
/// speaker button plays it.
struct HintChip: View {
    let engine: HintEngine
    let option: HintOption
    let onHear: (String) -> Void
    var compact = false

    var body: some View {
        let tier = engine.tier(for: option)
        let more = engine.canAdvance(option)
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { _ = engine.advance(option) }
            } label: {
                HStack(spacing: 6) {
                    Text(engine.text(for: option))
                        .font(compact ? .subheadline : .body)
                        .foregroundStyle(.white.opacity(compact ? 0.8 : 1))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if more {
                        Image(systemName: "plus.circle.fill").foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            .buttonStyle(PressStyle())
            .disabled(!more)
            .accessibilityLabel(engine.text(for: option))
            .accessibilityHint(more ? "Double tap for more help" : "")
            if tier == .full {
                Button { onHear(Hints.speakable(option.full)) } label: {
                    Image(systemName: "speaker.wave.2.fill").font(.subheadline).foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.18), in: .circle)
                        .frame(width: 44, height: 44)  // 44 pt to tap, 34 pt to see
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Hear it")
            }
        }
        .padding(.leading, compact ? 12 : 14).padding(.trailing, tier == .full ? 4 : (compact ? 12 : 14))
        .frame(minHeight: 44)
        // Concentric with the 20 pt panel around it (20 - 12 padding).
        .background(.white.opacity(compact ? 0.08 : 0.14), in: .rect(cornerRadius: 8))
    }
}

/// Video mode: a panel between the captions and the control bar. While the learner speaks it fades
/// to a small "Hint" chip, so they speak from memory; it comes back as it was when they stop.
struct HintsPanel: View {
    let engine: HintEngine
    /// Her last line, shown on top (the caption hides while the panel is up; a hint means nothing
    /// without the question).
    var herLine: String? = nil
    let learnerSpeaking: Bool
    let onHear: (String) -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                if let herLine, !herLine.isEmpty {
                    Text(herLine).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                }
                HintChips(engine: engine, onHear: onHear)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
            .opacity(learnerSpeaking ? 0 : 1)
            .allowsHitTesting(!learnerSpeaking)

            Label("Hint", systemImage: "lightbulb.fill").font(.caption.bold()).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(.black.opacity(0.55), in: .capsule)
                .opacity(learnerSpeaking ? 1 : 0)
                .accessibilityHidden(!learnerSpeaking)
        }
        .padding(.horizontal)
        .animation(.easeInOut(duration: 0.3), value: learnerSpeaking)
    }
}

/// Chat mode: a dashed bubble on the learner's side at the end of the chat, which the real live
/// bubble replaces when they speak (it fades while `learnerSpeaking`).
struct HintGhostBubble: View {
    let engine: HintEngine
    let learnerSpeaking: Bool
    let onHear: (String) -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            HintChips(engine: engine, onHear: onHear)
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 18)
                .strokeBorder(.white.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
            .frame(maxWidth: 300, alignment: .trailing)
        }
        .opacity(learnerSpeaking ? 0 : 1)
        .allowsHitTesting(!learnerSpeaking)
        .animation(.easeInOut(duration: 0.3), value: learnerSpeaking)
    }
}

// MARK: - Preview

private struct HintsPreview: View {
    @State private var engine: HintEngine = {
        let e = HintEngine(backend: .canned)
        e.prepare(lastTutorLine: "What do you usually do on weekends?", recentTurns: [], level: .a2)
        e.hints = HintSet(herLine: "What do you usually do on weekends?", options: [
            HintOption(intent: .answer, starter: "I usually...", frame: "I usually ___ with my friends.",
                       full: "I usually play cricket with my friends."),
            HintOption(intent: .detail, starter: "Not much, ...", frame: "Not much, I just ___ at home.",
                       full: "Not much, I just relax at home."),
            HintOption(intent: .ask, starter: "What about...?", frame: "What about ___?", full: "What about you?"),
        ], generated: true)
        e.open()
        return e
    }()
    @State private var speaking = false
    @State private var chat = false

    var body: some View {
        ZStack {
            Color(white: 0.2).ignoresSafeArea()
            VStack(spacing: 12) {
                Spacer()
                if !engine.isOpen {
                    EmptyView()
                } else if chat {
                    HintGhostBubble(engine: engine, learnerSpeaking: speaking) { print("hear: \($0)") }
                        .padding(.horizontal, 12)
                } else {
                    Text("What do you usually do on weekends?").font(.title3).foregroundStyle(.white)
                    HintsPanel(engine: engine, learnerSpeaking: speaking) { print("hear: \($0)") }
                }
                HStack(spacing: 14) {
                    HintButton(isOpen: engine.isOpen) { engine.toggle() }
                    Button(speaking ? "Stop talking" : "Talk") { speaking.toggle() }.buttonStyle(.bordered)
                    Button(chat ? "Video" : "Chat") { chat.toggle() }.buttonStyle(.bordered)
                }
                .foregroundStyle(.white)
            }
            .padding(.bottom, 10)
        }
    }
}

#Preview { HintsPreview() }
