import SwiftUI

/// The helpline card after a self-harm or harm line (safety_policy_offline.md 5.3): the region's line
/// with tap-to-call (a phone call, not the internet), the number large enough to dial from another
/// phone, the emergency number, and findahelpline.com for anyone elsewhere. The one transient that
/// outranks everything; it stays until closed. Nothing about it is saved or sent. Settings > About >
/// Safety shows the same card with no close button (`close` nil) and no announcement.
struct HelplineCard: View {
    let card: SafetyCard
    var close: (() -> Void)? = nil

    var body: some View {
        let line = card.helpline
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(card.title).font(.headline)
                Spacer(minLength: 8)
                if let close {
                    Button(action: close) {
                        Image(systemName: "xmark").font(.subheadline.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(PressStyle())
                    .padding(.vertical, -12).padding(.trailing, -12)
                    .accessibilityLabel("Close")
                }
            }
            if let url = line.callURL, let name = line.name, let shown = line.shown {
                Link(destination: url) {
                    Label(name == shown ? "Call \(shown)" : "Call \(name) \(shown)", systemImage: "phone.fill")
                        .font(.headline).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.accentColor, in: .capsule)
                }
                .buttonStyle(PressStyle())
                Text(shown).font(.largeTitle.bold()).monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("Free, any time of day.").font(.footnote).foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity)
            } else {
                Link(destination: Helpline.findURL) {
                    Label("Find a helpline near you", systemImage: "globe")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.accentColor, in: .capsule)
                }
                .buttonStyle(PressStyle())
            }
            if let emergency = line.emergency, let url = line.emergencyURL {
                Link("In danger now? Call \(emergency)", destination: url)
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            } else {
                Text("In danger now? Call your local emergency number.").font(.subheadline)
            }
            if let country = line.country {
                Link("Not in \(country)? Find a helpline", destination: Helpline.findURL)
                    .font(.subheadline).frame(minHeight: 44)
            }
            Text("Saybol doesn't save or send this.").font(.caption).foregroundStyle(.white.opacity(0.7))
        }
        .foregroundStyle(.white)
        .tint(.white)
        .padding(16)
        .background(.black.opacity(0.55), in: .rect(cornerRadius: 20))
        .onAppear {
            guard close != nil else { return }
            let call = line.name.map { " Call \($0) at \(line.shown ?? "")." } ?? ""
            AccessibilityNotification.Announcement(card.title + call).post()
        }
    }
}
