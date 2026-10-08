import Foundation

/// Which English the speech recogniser listens for: Settings > Listening > My Accent, or Automatic
/// (the phone's region, then its preferred languages). Pure, checked in scripts/check_lessons.swift;
/// Transcriber.prepare reads it at the start of each call, so a change takes effect on the next call.
enum SpeechAccent: String, CaseIterable, Identifiable {
    case automatic, indian, american, british, australian

    static let key = "speechAccent"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .indian: "Indian"
        case .american: "American"
        case .british: "British"
        case .australian: "Australian"
        }
    }

    /// The recogniser locale for an override; nil for Automatic.
    var locale: String? {
        switch self {
        case .automatic: nil
        case .indian: "en-IN"
        case .american: "en-US"
        case .british: "en-GB"
        case .australian: "en-AU"
        }
    }

    static func current(_ defaults: UserDefaults = .standard) -> SpeechAccent {
        defaults.string(forKey: key).flatMap(SpeechAccent.init) ?? .automatic
    }

    /// The BCP-47 locale to listen with. An override wins when the recogniser supports it; otherwise
    /// English for the phone's region (en-IN in India, en-GB in the UK, en-AU, en-CA...), then the
    /// first English variant in the preferred languages, else en-US. `supported` holds BCP-47 ids.
    static func choose(_ accent: SpeechAccent, region: String?, preferred: [String], supported: Set<String>) -> String {
        if let id = accent.locale, supported.contains(id) { return id }
        if let region, supported.contains("en-\(region.uppercased())") { return "en-\(region.uppercased())" }
        for lang in preferred {
            let parts = lang.split(separator: "-")
            guard parts.first == "en", let r = parts.last, parts.count > 1 else { continue }
            if supported.contains("en-\(r.uppercased())") { return "en-\(r.uppercased())" }
        }
        return "en-US"
    }
}
