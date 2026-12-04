import SwiftUI

/// The chat side of a call (research notes: chat_screen_design.md). The header and control bar are
/// the video call's own, passed in, so both views look the same and the Video/Chat switch never moves
/// (research: controls layout option 1). Bubbles grouped by speaker with the tutor's photo beside her
/// last bubble; a "..." bubble
/// while she thinks; the learner's live words in a faded bubble. It follows the
/// newest words unless the learner has scrolled up to read.
struct ChatView<Header: View, Controls: View>: View {
    @Bindable var call: CallEngine
    let name: String
    /// The offer chips have the one transient slot (nothing more important is up).
    var showOffer = true
    @ViewBuilder let header: () -> Header
    @ViewBuilder let controls: () -> Controls

    @State private var position = ScrollPosition(edge: .bottom)
    /// Follow the newest words until the learner drags up to read; back on at the bottom or on "Latest".
    /// Decided by what the learner did, not by distance alone: new lines grow the content faster than
    /// any distance threshold, which used to switch following off and leave the button stuck.
    @State private var following = true
    @State private var phase: ScrollPhase = .idle
    @State private var endVisible = true

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if call.lines.isEmpty && call.partial.isEmpty {
                    emptyState
                }
                ForEach(Array(call.lines.enumerated()), id: \.element.id) { i, line in
                    let lastOfGroup = i == call.lines.count - 1 || call.lines[i + 1].fromLearner != line.fromLearner
                    let firstOfGroup = i == 0 || call.lines[i - 1].fromLearner != line.fromLearner
                    ForEach(call.marks.filter { $0.index == i }) { LessonDivider(text: $0.text) }
                    MessageRow(line: line, voice: call.voiceId, firstOfGroup: firstOfGroup, lastOfGroup: lastOfGroup)
                        .padding(.top, firstOfGroup ? 14 : 3)
                }
                ForEach(call.marks.filter { $0.index >= call.lines.count }) { LessonDivider(text: $0.text) }
                if call.phase == .thinking, call.partial.isEmpty {
                    HStack(alignment: .bottom, spacing: 8) {
                        Portrait(voice: call.voiceId, size: 28)
                        TypingDots()
                    }
                    .padding(.top, 14)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(name) is thinking")
                }
                if !call.partial.isEmpty {
                    LiveBubble(text: call.partial).padding(.top, 14)
                }
                // A silence-ladder line ("Take your time."): a grey row, not a bubble, never saved.
                if let line = call.ladderCaption, call.partial.isEmpty {
                    Text(line).font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 10)
                }
                // One transient at a time: the offer steps aside while the hints (or an error) are up,
                // and comes back after.
                if showOffer, let offer = call.offer {
                    OfferChips(offer: offer, accept: call.acceptOffer, decline: call.declineOffer)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 14)
                }
                if call.hints.isOpen && call.partial.isEmpty {
                    HintGhostBubble(engine: call.hints, learnerSpeaking: call.voiceActive, onHear: call.playHint)
                        .padding(.top, 14)
                }
                // Marks the end of the chat: while it's on screen the newest line is visible. More
                // reliable than measuring distance, which uses the lazy stack's estimated height and
                // left "Latest" stuck after scrolling up and back down.
                Color.clear.frame(height: 1)
                    .onScrollVisibilityChange(threshold: 0.01) { visible in
                        endVisible = visible
                        if visible { following = true }
                    }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .onScrollPhaseChange { _, new in phase = new }
        // Only the learner's own drag moves the end off screen and stops following; new lines don't.
        .onChange(of: endVisible) { _, visible in
            if !visible && (phase == .interacting || phase == .decelerating) { following = false }
        }
        .onChange(of: version) {
            if following { withAnimation(.easeOut(duration: 0.2)) { position.scrollTo(edge: .bottom) } }
        }
        // Bars (not insets): iOS fades and blurs the messages scrolling under the name and the
        // controls, so text never overlaps them.
        .safeAreaBar(edge: .top) { header() }
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 8) {
                // Always laid out, only faded in: showing it must not change the inset (that moved the
                // content, which read as "not at the bottom" and kept the button up).
                Button {
                    following = true
                    withAnimation { position.scrollTo(edge: .bottom) }
                } label: {
                    Label("Latest", systemImage: "arrow.down").font(.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .glassEffect(.regular.tint(.black.opacity(0.35)), in: .capsule)
                        .padding(.vertical, 8)  // 44 pt to tap, the small pill to see
                }
                .buttonStyle(PressStyle())
                .padding(.vertical, -8)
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
            + (call.phase == .thinking ? 1 : 0) + (call.hints.isOpen ? 2 : 0) + (call.offer != nil ? 4 : 0)
            + call.marks.count * 100
    }

    private var emptyState: some View {
        // She always greets first, so no instructions: just her photo until the first line.
        Portrait(voice: call.voiceId, size: 80)
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }
}

/// Where a lesson starts or ends in the conversation ("Lesson · Tell me about yourself", "Lesson
/// done", "Lesson stopped"): a centred caption between thin lines. Content, not chrome.
private struct LessonDivider: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
            Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                .layoutPriority(1)
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
        }
        .padding(.top, 18).padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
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
    var firstOfGroup = false
    let lastOfGroup: Bool

    var body: some View {
        // The learner's lines are what speech recognition heard, labelled once per group so a misheard
        // word reads as the app's hearing, not their mistake.
        VStack(alignment: .trailing, spacing: 3) {
            if line.fromLearner && firstOfGroup && !line.text.isEmpty {
                Text("I heard").font(.caption2).foregroundStyle(.secondary).padding(.trailing, 6)
                    .accessibilityHidden(true)
            }
            row
        }
    }

    private var row: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if line.fromLearner { Spacer(minLength: 48) } else {
                // The tutor's photo only beside the last bubble of her group.
                Portrait(voice: voice, size: 28).opacity(lastOfGroup ? 1 : 0)
            }
            Text(line.text)
                .accessibilityLabel(line.fromLearner ? "I heard: \(line.text)" : line.text)
                .font(.body)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(line.fromLearner ? Self.bubbleCoral : Self.tutorBubble, in: shape)
                .foregroundStyle(.white)
                .frame(maxWidth: 300, alignment: line.fromLearner ? .trailing : .leading)
                .opacity(line.text.isEmpty ? 0 : 1)
                .contextMenu {
                    // Press and hold her reply to report it (Apple asks AI chat apps for a way to report).
                    if !line.fromLearner, let url = Self.reportURL(line.text) {
                        Link(destination: url) { Label("Report This Reply", systemImage: "exclamationmark.bubble") }
                    }
                }
            if !line.fromLearner { Spacer(minLength: 48) }
        }
    }

    static func reportURL(_ reply: String) -> URL? {
        var c = URLComponents(string: "mailto:9u.harsh@gmail.com")
        c?.queryItems = [URLQueryItem(name: "subject", value: "Saybol: report a reply"),
                         URLQueryItem(name: "body", value: "What was wrong with this reply?\n\n\"\(reply)\"")]
        return c?.url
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
            Text("\(Text("I heard").font(.caption).foregroundStyle(.white.opacity(0.7)))  \(text)")
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(MessageRow.bubbleCoral.opacity(0.55), in: .rect(cornerRadius: 18))
            .frame(maxWidth: 300, alignment: .trailing)
        }
    }
}

/// Tap feedback for buttons on dark glass: a slight shrink. Interactive glass flashed white instead.
/// The whole frame is tappable: without contentShape only the icon's own pixels took taps, and the
/// glass circle around it (outside the button) felt dead.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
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
        .accessibilityHidden(true)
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
                Image(uiImage: image).resizable().scaledToFill().background(backdrop)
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
        .animation(.easeInOut(duration: 0.2), value: ring)
    }

    /// The character's colour as a soft vertical gradient (top mixed 45% toward white), like the
    /// website's character cards. Portraits are rendered on a transparent background.
    private var backdrop: LinearGradient {
        let hex = Persona.colors[voice] ?? 0x8E8E93
        let rgb = [Double((hex >> 16) & 0xFF), Double((hex >> 8) & 0xFF), Double(hex & 0xFF)].map { $0 / 255 }
        let top = rgb.map { $0 + (1 - $0) * 0.45 }
        return LinearGradient(colors: [Color(red: top[0], green: top[1], blue: top[2]),
                                       Color(red: rgb[0], green: rgb[1], blue: rgb[2])],
                              startPoint: .top, endPoint: .bottom)
    }
}
