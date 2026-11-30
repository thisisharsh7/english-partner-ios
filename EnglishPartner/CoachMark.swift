import SwiftUI

/// The drawn half of a coach mark (Coach.swift has the rule): a rough loop round the target button
/// and an arrow down from the sign, laid out from anchor preferences. It stays between the sign and
/// the control bar, so it never reaches her face (hand_drawn_coach_marks.md 3). Mark C's target (the gear)
/// is above its sign, at the far corner: the loop alone, no arrow (it would cross the faces row and the room).
enum CoachPart: Hashable { case hint, mic, gear, sign }

struct CoachTargets: PreferenceKey {
    static var defaultValue: [CoachPart: Anchor<CGRect>] = [:]
    static func reduce(value: inout [CoachPart: Anchor<CGRect>], nextValue: () -> [CoachPart: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks this view as a coach mark's target (or its sign).
    func coachTarget(_ part: CoachPart) -> some View {
        anchorPreference(key: CoachTargets.self, value: .bounds) { [part: $0] }
    }
}

/// The strokes: arrow first, then the loop (so a draw-on trim reads as one hand drawing it). Seeded
/// from the mark's kind, so the wobble is the same every frame and never "boils".
struct CoachStrokes: Shape {
    let target: CGRect
    let sign: CGRect
    let seed: UInt64

    func path(in rect: CGRect) -> Path {
        var rng = Jitter(seed: seed)
        var path = Path()
        let loop = target.insetBy(dx: -4, dy: -4)  // 8 pt larger than the target
        // Arrow: a quad curve from the sign's bottom edge to the loop's top, bowed sideways.
        let startX = min(max(target.midX + (sign.midX - target.midX) * 0.35, sign.minX + 20), sign.maxX - 20)
        let start = CGPoint(x: startX, y: sign.maxY + 3)
        let end = CGPoint(x: target.midX + rng.next(-3, 3), y: loop.minY - 3)
        if end.y - start.y > 8 {
            let bow: CGFloat = target.midX < sign.midX ? -10 : 10
            let control = CGPoint(x: (start.x + end.x) / 2 + bow, y: (start.y + end.y) / 2)
            path.move(to: start)
            path.addQuadCurve(to: end, control: control)
            // Two-stroke head, along the curve's last tangent.
            let angle = atan2(end.y - control.y, end.x - control.x)
            for side in [-1.0, 1.0] {
                let a = angle + .pi - side * 0.5 + rng.next(-0.08, 0.08)
                path.move(to: end)
                path.addLine(to: CGPoint(x: end.x + cos(a) * 8, y: end.y + sin(a) * 8))
            }
        }
        // Loop: 1.1 turns from ~300 degrees with radius noise, then a lighter second pass ~1 pt off.
        for (turns, offset) in [(1.1, CGPoint.zero), (1.0, CGPoint(x: 1, y: -0.8))] {
            let n = 13
            let points = (0...n).map { i -> CGPoint in
                let a = (300.0 / 180 * .pi) + Double(i) / Double(n) * turns * 2 * .pi
                let rx = loop.width / 2 + rng.next(-2, 2), ry = loop.height / 2 + rng.next(-2, 2)
                return CGPoint(x: loop.midX + offset.x + rx * cos(a), y: loop.midY + offset.y + ry * sin(a))
            }
            path.move(to: points[0])
            for i in 1..<n {
                let mid = CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2)
                path.addQuadCurve(to: mid, control: points[i])
            }
            path.addLine(to: points[n])
        }
        return path
    }
}

/// SplitMix64: a small seeded generator, so the same mark draws the same wobble.
struct Jitter {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return lo + (hi - lo) * CGFloat(Double(z >> 11) / Double(1 << 53))
    }
}

/// The strokes over the call's bottom area, read from the anchors. Never takes a tap.
struct CoachOverlay: View {
    let kind: Coach.Kind?
    let anchors: [CoachPart: Anchor<CGRect>]
    let progress: CGFloat

    var body: some View {
        GeometryReader { geo in
            if let kind, let t = anchors[Self.part(kind)], let s = anchors[.sign] {
                CoachStrokes(target: geo[t], sign: geo[s], seed: Self.seed(kind))
                    .trim(from: 0, to: progress)
                    .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .shadow(color: .black.opacity(0.5), radius: 4)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func part(_ kind: Coach.Kind) -> CoachPart {
        switch kind {
        case .hint: .hint
        case .talkOver: .mic
        case .remembers: .gear
        }
    }

    static func seed(_ kind: Coach.Kind) -> UInt64 {
        switch kind {
        case .hint: 1
        case .talkOver: 2
        case .remembers: 3
        }
    }
}
