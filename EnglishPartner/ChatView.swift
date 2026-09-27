import SwiftUI

/// The chat side of a call (research notes: chat_screen_design.md). Glass only on the floating
/// header; bubbles grouped by speaker with the tutor's photo beside her last bubble; a "..." bubble
/// while she thinks; the learner's live words in a faded bubble. It follows the
/// newest words unless the learner has scrolled up to read.
struct ChatView<Controls: View>: View {
    @Bindable var call: CallEngine
    let name: String
    let status: String
    let switchToVideo: () -> Void
    @ViewBuilder let controls: () -> Controls

    @State private var position = ScrollPosition(edge: .bottom)
    /// Follow the newest words until the learner drags up to read; back on at the bottom or on "Latest".
    /// Decided by what the learner did, not by distance alone: new lines grow the content faster than
    /// any distance threshold, which used to switch following off and leave the button stuck.
    @State private var following = true
    @State private var phase: ScrollPhase = .idle

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if call.lines.isEmpty && call.partial.isEmpty {
                    emptyState
                }
                ForEach(Array(call.lines.enumerated()), id: \.element.id) { i, line in
                    let lastOfGroup = i == call.lines.count - 1 || call.lines[i + 1].fromLearner != line.fromLearner
                    let firstOfGroup = i == 0 || call.lines[i - 1].fromLearner != line.fromLearner
                    MessageRow(line: line, voice: call.voiceId, lastOfGroup: lastOfGroup)
                        .padding(.top, firstOfGroup ? 14 : 3)
                }
                if call.phase == .thinking, call.partial.isEmpty {
                    HStack(alignment: .bottom, spacing: 8) {
                        Portrait(voice: call.voiceId, size: 28)
                        TypingDots()
                    }
                    .padding(.top, 14)
                }
                if !call.partial.isEmpty {
                    LiveBubble(text: call.partial).padding(.top, 14)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .onScrollPhaseChange { _, new in phase = new }
        .onScrollGeometryChange(for: [CGFloat].self) { g in
            let visible = g.containerSize.height - g.contentInsets.top - g.contentInsets.bottom
            // [how far the newest line is below the visible area, how much the chat overflows it]
            return [g.contentSize.height - (g.contentOffset.y + g.containerSize.height - g.contentInsets.bottom),
                    g.contentSize.height - visible]
        } action: { _, v in
            let distance = v[0], overflow = v[1]
            if overflow <= 0 || distance < 24 {
                following = true  // everything fits, or back at the newest line: no "Latest"
            } else if distance > 80 && (phase == .interacting || phase == .decelerating) {
                following = false
            }
        }
        .onChange(of: version) {
            if following { withAnimation(.easeOut(duration: 0.2)) { position.scrollTo(edge: .bottom) } }
        }
        .safeAreaInset(edge: .top) { header }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                // Always laid out, only faded in: showing it must not change the inset (that moved the
                // content, which read as "not at the bottom" and kept the button up).
                Button {
                    following = true
                    withAnimation { position.scrollTo(edge: .bottom) }
                } label: {
                    Label("Latest", systemImage: "arrow.down").font(.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                }
                .buttonStyle(PressStyle())
                .glassEffect(.regular.tint(.black.opacity(0.35)), in: .capsule)
                .opacity(following ? 0 : 1)
                .allowsHitTesting(!following)
                .animation(.easeInOut(duration: 0.2), value: following)
                controls()
            }
        }
    }

    /// Changes whenever anything visible changes (new line, streamed word, live words).
    private var version: Int {
        call.lines.count * 10_000 + (call.lines.last?.text.count ?? 0) * 10 + call.partial.count
            + (call.phase == .thinking ? 1 : 0)
    }

    /// Name capsule and the Video button side by side. The button is its own glass circle, not
    /// nested inside the capsule's glass (nested glass swallowed its taps).
    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Portrait(voice: call.voiceId, size: 38, ring: ringColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.headline).fontDesign(.rounded)
                    HStack(spacing: 4) {
                        Text(status)
                        if let startedAt = call.startedAt {
                            Text("·")
                            Text(startedAt, style: .timer).monospacedDigit()
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
            Button(action: switchToVideo) {
                Image(systemName: "video.fill").font(.title3).foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .contentShape(.circle)
            }
            .buttonStyle(PressStyle())
            .glassEffect(.regular.tint(.black.opacity(0.35)), in: .circle)
            .accessibilityLabel("Switch to video")
        }
        .padding(.horizontal, 10)
    }


    private var ringColor: Color? {
        if call.muted { return .red }
        switch call.phase {
        case .listening: return .green
        case .speaking: return .accentColor
        default: return nil
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Portrait(voice: call.voiceId, size: 80)
            Text("Say hi to \(name) to start").font(.headline).fontDesign(.rounded)
            Text("Just talk. Your words appear here as you speak.").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }
}

private struct MessageRow: View {
    /// Darker than the accent coral so white text passes contrast (5:1; the accent is 3:1).
    static let bubbleCoral = Color(red: 0.79, green: 0.23, blue: 0.16)
    /// Near-solid so text stays readable over the blurred character (not glass: HIG keeps glass out
    /// of content, and a blur per bubble costs frames while scrolling).
    static let tutorBubble = Color(white: 0.15).opacity(0.78)
    let line: CallEngine.Line
    let voice: String
    let lastOfGroup: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if line.fromLearner { Spacer(minLength: 48) } else {
                // The tutor's photo only beside the last bubble of her group.
                Portrait(voice: voice, size: 28).opacity(lastOfGroup ? 1 : 0)
            }
            Text(line.text)
                .font(.body)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(line.fromLearner ? Self.bubbleCoral : Self.tutorBubble, in: shape)
                .foregroundStyle(.white)
                .frame(maxWidth: 300, alignment: line.fromLearner ? .trailing : .leading)
                .opacity(line.text.isEmpty ? 0 : 1)
            if !line.fromLearner { Spacer(minLength: 48) }
        }
    }

    /// Rounded bubble; the corner nearest the speaker is tighter on the last bubble of a group.
    private var shape: UnevenRoundedRectangle {
        let tight: CGFloat = lastOfGroup ? 5 : 18
        return line.fromLearner
            ? UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: tight, topTrailingRadius: 18)
            : UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: tight, bottomTrailingRadius: 18, topTrailingRadius: 18)
    }
}

/// The learner's words as they speak: a faded bubble with a small level meter.
/// The learner's words as they're recognised (faded until the turn ends). The mic level shows only
/// on the Mute button, not here.
private struct LiveBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(MessageRow.bubbleCoral.opacity(0.55), in: .rect(cornerRadius: 18))
            .frame(maxWidth: 300, alignment: .trailing)
        }
    }
}

/// Tap feedback for buttons on dark glass: a slight shrink. Interactive glass flashed white instead.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct LevelBars: View {
    let level: Double

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .frame(width: 3, height: 5 + 13 * max(0, min(1, level * 1.4 - Double(i) * 0.15)))
            }
        }
        .frame(height: 18)
        .animation(.easeOut(duration: 0.1), value: level)
    }
}

/// "..." while the tutor is thinking.
private struct TypingDots: View {
    @State private var phase = 0.0

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle().frame(width: 7, height: 7)
                    .opacity(0.35 + 0.65 * max(0, sin(phase - Double(i) * 0.8)))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(MessageRow.tutorBubble, in: .rect(cornerRadius: 18))
        .onAppear { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = .pi * 2 } }
    }
}

/// A character's profile picture: the bundled portrait if there is one, else their initial.
struct Portrait: View {
    let voice: String
    let size: CGFloat
    var ring: Color? = nil

    var body: some View {
        Group {
            if let image = UIImage(named: "portrait_\(voice)") {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(String((Persona.voices.first { $0.id == voice }?.name ?? "?").prefix(1))).fontDesign(.rounded)
                    .font(.system(size: size * 0.45, weight: .bold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.gray.gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .overlay(Circle().stroke(ring ?? .clear, lineWidth: 2.5).padding(-3))
        .animation(.easeInOut(duration: 0.25), value: ring)
    }
}
