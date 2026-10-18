import Foundation

/// Which brain a call uses, and whether Settings offers Smarter at all (small_model_code_does_the_work.md 1).
/// Pure: the phone's numbers come in as arguments; asserts in scripts/check_lessons.swift.
enum BrainPick {
    enum Kind: String { case standard, basic, smarter }

    /// Smarter (Qwen3-4B: ~2.5 GB of weights plus ~0.6 GB of KV cache at ctx 4096) can only load on an
    /// 8 GB iPhone, which reports about 7.5 GB of physical memory; 6 GB phones report about 5.6 GB.
    static let smarterMinMemory: UInt64 = 7_000_000_000

    /// Settings shows Smarter (and so its 2.5 GB download) only on phones that could ever load it.
    static func offersSmarter(physicalMemory: UInt64) -> Bool {
        return physicalMemory >= smarterMinMemory
    }

    /// The brain for this call, or nil when none can run (no Apple Intelligence and Basic not downloaded).
    /// `smarterFailed`: Smarter had no room this call or its load threw; the call goes on with Standard
    /// (Basic without Apple Intelligence) instead of failing.
    static func choose(wantsSmarter: Bool, smarterReady: Bool, physicalMemory: UInt64, apple: Bool, basicReady: Bool,
                       smarterFailed: Bool = false) -> Kind? {
        if wantsSmarter && smarterReady && offersSmarter(physicalMemory: physicalMemory) {
            if !smarterFailed { return .smarter }
        }
        return apple ? .standard : basicReady ? .basic : nil
    }

    /// The notice after a fall back from Smarter (the call's transient notice slot).
    static func fallbackNotice(_ kind: Kind, noRoom: Bool) -> String {
        let name = kind == .basic ? "Basic" : "Standard"
        return noRoom ? "Using \(name): not enough memory for Smarter." : "Using \(name): Smarter couldn't load this time."
    }
}
