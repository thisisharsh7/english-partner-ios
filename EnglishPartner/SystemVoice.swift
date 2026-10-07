import AVFoundation

/// Apple's own speech voice, used when Kokoro fails to download or load (Voice.load), so a call still
/// works. It renders to samples with AVSpeechSynthesizer.write (nothing plays on its own, so the audio
/// still goes through AudioIO and echo cancellation hears it) and the mouth follows its word markers.
/// The best installed English voice for the character's accent (en-US, en-GB, en-IN) and gender.
enum SystemVoice {
    /// For a Kokoro id like "bf_emma": accent from the character's label, gender from the second letter.
    static func voice(for id: String) -> AVSpeechSynthesisVoice? {
        let label = Persona.voices.first { $0.id == id }?.label
        let language = switch label { case "British": "en-GB"; case "Indian": "en-IN"; default: "en-US" }
        let gender: AVSpeechSynthesisVoiceGender = id.dropFirst().first == "m" ? .male : .female
        let english = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice)
                && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        // Gender first (a man's voice on Priya is worse than another accent), then accent (en-US if the
        // accent has none), then quality (premium > enhanced > default).
        let ranked = english.sorted { a, b in
            func score(_ v: AVSpeechSynthesisVoice) -> Int {
                (v.gender == gender ? 100 : 0) + (v.language == language ? 20 : v.language == "en-US" ? 10 : 0)
                    + v.quality.rawValue
            }
            return score(a) > score(b)
        }
        return ranked.first
    }

    static var available: Bool { voice(for: "af_heart") != nil }

    /// 24 kHz samples for `text` and mouth shapes from the word markers. `speed` is Kokoro's (1 = normal).
    static func synthesize(_ text: String, voice id: String, speed: Float) async throws -> (samples: [Float], visemes: [Voice.Viseme]) {
        guard let voice = voice(for: id) else { throw Failure() }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * speed)
        let render = Render()
        let synth = AVSpeechSynthesizer()
        synth.delegate = render  // word markers come through the delegate (write's marker callback stays silent)
        let (source, rate, marks): ([Float], Double, [AVSpeechSynthesisMarker]) = await withCheckedContinuation { cont in
            render.finish = { cont.resume(returning: ($0, $1, $2)) }
            // On the main thread: the delegate's callbacks need a run loop.
            DispatchQueue.main.async {
                synth.write(utterance, toBufferCallback: { render.add($0) }, toMarkerCallback: { render.mark($0) })
            }
            // A voice that never sends its last (empty) buffer mustn't hang the reply.
            DispatchQueue.global().asyncAfter(deadline: .now() + 5 + Double(text.count) * 0.15) { render.end() }
        }
        _ = synth  // kept alive until the render is done
        guard !source.isEmpty, rate > 0 else { throw Failure() }
        let samples = resample(source, from: rate)
        let seconds = Double(samples.count) / Voice.sampleRate
        // byteSampleOffset is in bytes of the rendered buffers.
        let frame = Double(max(render.bytesPerFrame, 1))
        var seen = Set<Int>()
        let words = marks.filter { $0.mark == .word && seen.insert($0.byteSampleOffset).inserted }
            .sorted { $0.byteSampleOffset < $1.byteSampleOffset }
        let starts = words.map { (range: $0.textRange, start: Double($0.byteSampleOffset) / frame / rate) }
        return (samples, visemes(text, words: starts, seconds: seconds))
    }

    struct Failure: Error {}

    /// Collects one utterance's buffers and markers; `end` hands them over once.
    private final class Render: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var samples: [Float] = []
        private var rate = 0.0
        private var marks: [AVSpeechSynthesisMarker] = []
        private var done = false
        var bytesPerFrame = 2
        var finish: (([Float], Double, [AVSpeechSynthesisMarker]) -> Void)?

        func add(_ buffer: AVAudioBuffer) {
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            guard pcm.frameLength > 0 else { end(); return }  // the last buffer is empty
            let n = Int(pcm.frameLength)
            var chunk: [Float] = []
            if let f = pcm.floatChannelData?[0] {
                chunk = Array(UnsafeBufferPointer(start: f, count: n))
            } else if let i = pcm.int16ChannelData?[0] {
                chunk = UnsafeBufferPointer(start: i, count: n).map { Float($0) / 32768 }
            }
            lock.withLock {
                rate = pcm.format.sampleRate
                bytesPerFrame = Int(pcm.format.streamDescription.pointee.mBytesPerFrame)
                samples += chunk
            }
        }

        func mark(_ markers: [AVSpeechSynthesisMarker]) { lock.withLock { marks += markers } }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeak marker: AVSpeechSynthesisMarker,
                               utterance: AVSpeechUtterance) { mark([marker]) }

        func end() {
            let out: ([Float], Double, [AVSpeechSynthesisMarker])? = lock.withLock {
                guard !done else { return nil }
                done = true
                return (samples, rate, marks)
            }
            if let out { finish?(out.0, out.1, out.2) }
        }
    }

    /// Mono Float at `rate` to 24 kHz (AudioIO.outRate).
    private static func resample(_ source: [Float], from rate: Double) -> [Float] {
        guard rate != Voice.sampleRate,
              let inFormat = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let outFormat = AVAudioFormat(standardFormatWithSampleRate: Voice.sampleRate, channels: 1),
              let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let input = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(source.count)),
              let output = AVAudioPCMBuffer(pcmFormat: outFormat,
                                            frameCapacity: AVAudioFrameCount(Double(source.count) * Voice.sampleRate / rate) + 64)
        else { return source }
        input.frameLength = AVAudioFrameCount(source.count)
        source.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: source.count) }
        var given = false
        converter.convert(to: output, error: nil) { _, status in
            if given { status.pointee = .endOfStream; return nil }
            given = true
            status.pointee = .haveData
            return input
        }
        guard let data = output.floatChannelData?[0] else { return source }
        return Array(UnsafeBufferPointer(start: data, count: Int(output.frameLength)))
    }

    /// Letters to the avatar's mouth shapes, a rough stand-in for Kokoro's phonemes.
    private static let shapeOf: [Character: String] = {
        var m: [Character: String] = [:]
        for (shape, chars) in ["PP": "pbm", "FF": "fv", "DD": "td", "kk": "kgcqxh", "CH": "j", "SS": "sz",
                               "nn": "nl", "RR": "r", "aa": "a", "E": "e", "I": "iy", "O": "o", "U": "uw"] {
            for c in chars { m[c] = shape }
        }
        return m
    }()

    /// Each word's letters spread over its time (from its marker to the next, at most ~a letter per
    /// 90 ms so the pause after it stays closed). No markers: words spread over the whole clip.
    static func visemes(_ text: String, words: [(range: NSRange, start: Double)], seconds: Double) -> [Voice.Viseme] {
        let ns = text as NSString
        var spans: [(word: String, start: Double, end: Double)] = []
        if words.isEmpty {
            let all = text.split(separator: " ").map(String.init)
            let total = Double(all.reduce(0) { $0 + $1.count + 1 })
            var t = 0.0
            for w in all {
                let d = seconds * Double(w.count + 1) / max(total, 1)
                spans.append((w, t, t + d))
                t += d
            }
        } else {
            for (i, w) in words.enumerated() where w.range.location != NSNotFound && NSMaxRange(w.range) <= ns.length {
                let next = i + 1 < words.count ? words[i + 1].start : seconds
                spans.append((ns.substring(with: w.range), w.start, max(w.start, next)))
            }
        }
        var out: [Voice.Viseme] = []
        for span in spans {
            var shapes: [String] = []
            let letters = Array(span.word.lowercased().filter(\.isLetter))
            var i = 0
            while i < letters.count {
                let pair = i + 1 < letters.count ? String(letters[i...(i + 1)]) : ""
                if pair == "th" { shapes.append("TH"); i += 2; continue }
                if pair == "sh" || pair == "ch" { shapes.append("CH"); i += 2; continue }
                if let s = shapeOf[letters[i]], shapes.last != s { shapes.append(s) }
                i += 1
            }
            guard !shapes.isEmpty else { continue }
            let length = min(span.end - span.start, Double(letters.count) * 0.09 + 0.08)
            let each = length / Double(shapes.count)
            for (k, s) in shapes.enumerated() {
                out.append(Voice.Viseme(shape: s, start: span.start + Double(k) * each, duration: each))
            }
        }
        return out
    }
}
