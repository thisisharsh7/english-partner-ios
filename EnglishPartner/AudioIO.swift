import AVFoundation

/// Plays one clip through the speaker when no call is running (the lesson recap's "say it better"
/// lines, in the character's voice).
final class ClipPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: AudioIO.outRate, channels: 1)!

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func play(_ samples: [Float]) {
        guard !samples.isEmpty, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))
        else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        if !engine.isRunning { try? engine.start() }
        player.stop()
        player.scheduleBuffer(buf, completionHandler: nil)
        player.play()
    }

    func stop() {
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Mic and speaker on one AVAudioEngine with voice processing (echo cancellation), so the mic
/// can stay open while Maya talks. Same design as the Mac app's duplex_audio.py.
/// Order matters: connect the player, enable voice processing, install the tap, start.
final class AudioIO {
    static let micRate = 16_000.0
    static let outRate = 24_000.0
    /// Voice processing's automatic gain control (see start()). The "Tune to your voice" level is
    /// measured with the same setting, so changing it means tuning again.
    static let gainControl = false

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
        // Automatic gain control off: it raises a far-away TV while the learner is quiet and evens
        // out loudness, which is what tells the learner (close) from other voices (far). Echo
        // cancellation and noise suppression stay on. To verify on the phone: recognition of a quiet
        // learner, and the learner-vs-TV gap in the "learner level" / "ignored a turn" logs.
        engine.inputNode.isVoiceProcessingAGCEnabled = AudioIO.gainControl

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

    /// Her volume while a possible interruption is checked (about -16 dB), and how long volume
    /// changes take: a ~40 ms ramp instead of a step, which can click.
    static let duckVolume: Float = 0.15
    static let fade = 0.04
    private var rampID = 0
    private var stopping = false

    /// Stop and drop everything queued (the learner interrupted): a ~40 ms fade, then silence.
    func stopPlayback() {
        lock.withLock { busyUntil = .distantPast }
        stopping = true
        ramp(to: 0) { [weak self] in
            guard let self else { return }
            self.lock.withLock {
                self.player.stop()
                if self.engine.isRunning { self.player.play() }
            }
            self.player.volume = 1
            self.stopping = false
        }
    }

    func duck(_ on: Bool) {
        guard !stopping else { return }  // the fade out wins; volume is back to 1 once stopped
        ramp(to: on ? Self.duckVolume : 1)
    }

    /// Moves the player's volume to `target` in 8 steps over `fade` (main queue); a newer ramp
    /// replaces an unfinished one.
    private func ramp(to target: Float, then done: (() -> Void)? = nil) {
        rampID += 1
        let id = rampID, from = player.volume, steps = 8
        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.fade * Double(i) / Double(steps)) { [weak self] in
                guard let self, self.rampID == id else { return }
                self.player.volume = from + (target - from) * Float(i) / Float(steps)
                if i == steps { done?() }
            }
        }
    }

    func stop() {
        player.stop()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
