import SwiftUI

struct ContentView: View {
    @State private var call = CallEngine()

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                AvatarView(avatar: call.avatar)
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                    .clipShape(.rect(cornerRadius: 20))
                    .padding(.horizontal)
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
        Text(line.text)
            .padding(10)
            .background(line.fromLearner ? Color.green.opacity(0.2) : Color.blue.opacity(0.2), in: .rect(cornerRadius: 12))
            .frame(maxWidth: .infinity, alignment: line.fromLearner ? .trailing : .leading)
            .opacity(line.text.isEmpty ? 0 : 1)
    }

    @State private var models = ModelStore.shared

    /// Standard = Apple's built-in model (no download). Smarter = Qwen3 4B (one-time download).
    private var brainPicker: some View {
        VStack(spacing: 6) {
            Picker("Brain", selection: $call.brainChoice) {
                Text("Standard").tag(CallEngine.BrainChoice.standard)
                Text("Smarter").tag(CallEngine.BrainChoice.smarter)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 280)
            if call.brainChoice == .smarter {
                switch models.state {
                case .ready:
                    HStack {
                        Text("Smarter brain ready").font(.caption).foregroundStyle(.secondary)
                        Button("Delete", role: .destructive) { models.delete() }.font(.caption)
                    }
                case .downloading(let p):
                    VStack(spacing: 4) {
                        ProgressView(value: p).frame(maxWidth: 240)
                        HStack {
                            Text("Downloading \(Int(p * 100))% of \(ModelStore.sizeText)").font(.caption).foregroundStyle(.secondary)
                            Button("Cancel") { models.cancel() }.font(.caption)
                        }
                    }
                case .missing, .failed:
                    VStack(spacing: 4) {
                        if case .failed(let msg) = models.state {
                            Text(msg).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                        }
                        Button("Download Smarter brain (\(ModelStore.sizeText))") { models.download() }.font(.callout)
                        Toggle("Wi-Fi only", isOn: $models.wifiOnly).font(.caption).frame(maxWidth: 200)
                        Text("Until it's downloaded, calls use Standard.").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if !call.inCall {
                Picker("Voice", selection: $call.voiceId) {
                    ForEach(Persona.voices, id: \.id) { Text($0.label).tag($0.id) }
                }
                .pickerStyle(.menu)
                brainPicker
            }
            if let notice = call.notice {
                Text(notice).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.horizontal)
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
