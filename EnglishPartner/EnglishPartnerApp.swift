import FluidAudio
import SwiftUI

@main
struct EnglishPartnerApp: App {
    init() {
        // FluidAudio downloads Kokoro and the VAD from Hugging Face `main` unless told otherwise; pin both to
        // commits (`main` on 9 Oct 2026), like ModelStore's Qwen files. The prefix covers ANE/ and voices/;
        // fetch_vendor.sh patches FluidAudio so its direct file downloads use these pins too.
        ModelRegistry.revisionOverrides = [
            "FluidInference/kokoro-82m-coreml": "d93c5f3eed11847fb81bd6d6a76665e133d7ca77",
            "FluidInference/silero-vad-coreml": "b419383c55c110e2c9271fa6ee0ea83d03c70d96",
        ]
        #if DEBUG
        Fixture.current?.install()  // -saybolFixture <name>: made-up data before any view reads it
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
