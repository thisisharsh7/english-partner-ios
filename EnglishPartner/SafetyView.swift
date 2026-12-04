import SwiftUI

/// Settings > About > Safety (safety_policy_offline.md 4): what happens when something serious comes up
/// in a call, in the words of the privacy page's Safety section (`Safety.aboutPoints`), and the helpline
/// card for the phone's Region, the same one a call shows. Nothing is read, saved or sent by opening it.
struct SafetyView: View {
    let name: String

    var body: some View {
        Form {
            Section {
                Text(Safety.aboutLead)
                Text(Safety.aboutIntro(name: name))
            }
            Section {
                ForEach(Safety.aboutPoints(name: name), id: \.title) { point in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(point.title).font(.subheadline.weight(.semibold))
                        Text(point.text).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section {
                HelplineCard(card: SafetyCard(title: Safety.cardTitle(for: .harmOthers) ?? "",
                                              helpline: Helpline.for(region: Locale.current.region?.identifier)))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Safety")
        .navigationBarTitleDisplayMode(.inline)
    }
}
