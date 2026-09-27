import AVFoundation

/// Mic and speaker on one AVAudioEngine with voice processing (echo cancellation), so the mic
/// can stay open while Maya talks. Same design as the Mac app's duplex_audio.py.
/// Order matters: connect the player, enable voice processing, install the tap, start.
final class AudioIO {
    static let micRate = 16_000.0
    static let outRate = 24_000.0

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let outFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.outRate, channels: 1)!
    private var converter: AVAudioConverter?
    private let lock = NSLock()
    private var busyUntil = Date.distantPast

    /// Called on the audio thread with 16 kHz mono Float samples.
    var onMic: (([Float]) -> Void)?

    func start() throws {
        let session = AVAudioSession.sharedInstance()
        // .voiceChat keeps echo cancellation on (.default silently turns it off).
        try session.setCategory(.playAndRecord, mode: .voiceChat,
                                options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
        try session.setActive(true)

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: outFormat)
        try engine.inputNode.setVoiceProcessingEnabled(true)

        let input = engine.inputNode
        let hwFormat = input.outputFormat(forBus: 0)
        let tapFormat = AVAudioFormat(standardFormatWithSampleRate: hwFormat.sampleRate, channels: 1)!
        let micFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.micRate, channels: 1)!
        converter = AVAudioConverter(from: tapFormat, to: micFormat)
        input.installTap(onBus: 0, bufferSize: 1024, format: tapFormat) { [weak self] buffer, _ in
            self?.handleMic(buffer, micFormat: micFormat)
        }
        engine.prepare()
        try engine.start()
        player.play()
    }

    private func handleMic(_ buffer: AVAudioPCMBuffer, micFormat: AVAudioFormat) {
        guard let converter else { return }
        let ratio = micFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: micFormat, frameCapacity: capacity) else { return }
        var given = false
        converter.convert(to: out, error: nil) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return buffer
        }
        guard let data = out.floatChannelData?[0], out.frameLength > 0 else { return }
        onMic?(Array(UnsafeBufferPointer(start: data, count: Int(out.frameLength))))
    }

    /// Queue 24 kHz audio. Returns when it will start playing.
    @discardableResult
    func play(_ samples: [Float]) -> Date {
        guard !samples.isEmpty, let buf = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: AVAudioFrameCount(samples.count))
        else { return Date() }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        lock.lock()
        let start = max(Date(), busyUntil)
        busyUntil = start.addingTimeInterval(Double(samples.count) / AudioIO.outRate)
        player.scheduleBuffer(buf, completionHandler: nil)
        lock.unlock()
        return start
    }

    /// Seconds from queuing audio to hearing it (the hardware reports this on iOS).
    var outputLatency: Double {
        let s = AVAudioSession.sharedInstance()
        return s.outputLatency + s.ioBufferDuration
    }

    var isSpeaking: Bool { lock.withLock { Date() < busyUntil } }

    /// Stop instantly and drop everything queued (the learner interrupted).
    func stopPlayback() {
        lock.withLock {
            player.stop()
            player.play()
            busyUntil = .distantPast
        }
        player.volume = 1
    }

    func duck(_ on: Bool) { player.volume = on ? 0.3 : 1 }

    func stop() {
        player.stop()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
