import FoundationModels
import Speech
import SwiftUI

/// First screen: checks that this iPhone has what English Partner needs.
struct ContentView: View {
    @State private var checks: [(String, String, Bool)] = []

    var body: some View {
        NavigationStack {
            List {
                Section("This iPhone") {
                    ForEach(checks, id: \.0) { name, detail, ok in
                        HStack(alignment: .top) {
                            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(ok ? .green : .red)
                            VStack(alignment: .leading) {
                                Text(name)
                                Text(detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("English Partner")
            .task { checks = await runChecks() }
        }
    }

    func runChecks() async -> [(String, String, Bool)] {
        var out: [(String, String, Bool)] = []

        switch SystemLanguageModel.default.availability {
        case .available:
            out.append(("Apple on-device brain", "Available", true))
        case .unavailable(let reason):
            out.append(("Apple on-device brain", "Unavailable: \(reason)", false))
        }

        let india = Locale(identifier: "en-IN")
        let supported = await SpeechTranscriber.supportedLocales.contains { $0.identifier(.bcp47) == "en-IN" }
        let installed = await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == "en-IN" }
        out.append(("Indian English speech model",
                    supported ? (installed ? "Installed" : "Supported, will download on first use") : "Not supported on this device",
                    supported))
        _ = india
        return out
    }
}
