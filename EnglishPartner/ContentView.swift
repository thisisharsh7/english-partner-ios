import SwiftUI

struct ContentView: View {
    @State private var call = CallEngine()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                status
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(call.lines) { line in
                                bubble(line).id(line.id)
                            }
                            if !call.partial.isEmpty {
                                Text(call.partial).italic().opacity(0.6)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .onChange(of: call.lines.count) { if let last = call.lines.last { proxy.scrollTo(last.id) } }
                }
                controls
            }
            .navigationTitle("English Partner")
            // Keep the screen on during setup and calls: if the phone locks, iOS pauses the app
            // and first-time downloads stop.
            .onChange(of: call.inCall || call.isLoading) { _, busy in UIApplication.shared.isIdleTimerDisabled = busy }
        }
    }

    private var status: some View {
        let text: String = switch call.phase {
        case .idle: "Ready"
        case .loading(let msg): msg
        case .listening: "Your turn: just talk"
        case .thinking: "Thinking…"
        case .speaking: "Speaking"
        case .failed(let msg): msg
        }
        return VStack(spacing: 6) {
            if call.isLoading {
                ProgressView()
            }
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if call.isLoading {
                Text("Downloaded \(call.downloadedMB) MB · keep this screen open on Wi-Fi")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private func bubble(_ line: CallEngine.Line) -> some View {
        VStack(alignment: line.fromLearner ? .trailing : .leading, spacing: 2) {
            Text(line.text + (line.cut ? " (you cut in)" : ""))
                .padding(10)
                .background(line.fromLearner ? Color.green.opacity(0.2) : Color.blue.opacity(0.2), in: .rect(cornerRadius: 12))
            if let timing = line.timing {
                Text(timing).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: line.fromLearner ? .trailing : .leading)
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if !call.inCall {
                Picker("Voice", selection: $call.voiceId) {
                    ForEach(Persona.voices, id: \.id) { Text($0.label).tag($0.id) }
                }
                .pickerStyle(.menu)
            }
            Button(call.inCall ? "End call" : "Start call") {
                if call.inCall { call.end() } else { Task { await call.start() } }
            }
            .buttonStyle(.borderedProminent)
            .tint(call.inCall ? .red : .accentColor)
            .controlSize(.large)
        }
        .padding(.bottom)
    }
}
