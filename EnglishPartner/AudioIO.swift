import AVFoundation
import UIKit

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

    /// Replaced by a fresh pair when the audio has to be rebuilt (a route change, the end of an
    /// interruption, a media services reset); swapped under `lock`.
    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private let outFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.outRate, channels: 1)!
    private var converter: AVAudioConverter?
    private var tapRate = 0.0
    private let lock = NSLock()
    private var busyUntil = Date.distantPast

    /// Called on the audio thread with 16 kHz mono Float samples.
    var onMic: (([Float]) -> Void)?
    /// Main queue. The phone took the audio (a phone call, Siri, an alarm): anything queued is gone.
    var onPause: (() -> Void)?
    /// Main queue. The audio is back after a pause, on a rebuilt engine.
    var onResume: (() -> Void)?
    /// Main queue. The audio couldn't be brought back; the call should end.
    var onLost: (() -> Void)?
    /// Main queue. Voice processing heard speech while the input is muted (`inputMuted`).
    var onMutedSpeech: (() -> Void)?
    /// The call's mute, also set on voice processing (its input mute keeps echo cancellation running), so
    /// its muted-speech listener can tell the learner they're talking while muted.
    var inputMuted = false { didSet { engine.inputNode.isVoiceProcessingInputMuted = inputMuted } }

    private var observers: [NSObjectProtocol] = []
    private var configObserver: NSObjectProtocol?
    private var paused = false
    private var broken = false  // a rebuild failed while the app wasn't active: try again when it is
    private var stopped = false
    private var rebuilds: [Date] = []
    private var checkID = 0

    func start() throws {
        try configureSession()
        try build()
        let nc = NotificationCenter.default, session = AVAudioSession.sharedInstance()
        observers = [
            nc.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] in
                self?.interruption($0)
            },
            nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] in
                self?.routeChanged($0)
            },
            nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { [weak self] _ in
                self?.restore("media services reset", session: true)
            },
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.becameActive()
            },
        ]
    }

    private func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        // .voiceChat keeps echo cancellation on (.default silently turns it off).
        try session.setCategory(.playAndRecord, mode: .voiceChat,
                                options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
        try session.setActive(true)
    }

    /// A new engine and player, wired in the order that matters (connect, voice processing, tap, start).
    private func build() throws {
        let engine = AVAudioEngine(), player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: outFormat)
        try engine.inputNode.setVoiceProcessingEnabled(true)
        // Automatic gain control off: it raises a far-away TV while the learner is quiet and evens
        // out loudness, which is what tells the learner (close) from other voices (far). Echo
        // cancellation and noise suppression stay on. To verify on the phone: recognition of a quiet
        // learner, and the learner-vs-TV gap in the "learner level" / "ignored a turn" logs.
        engine.inputNode.isVoiceProcessingAGCEnabled = AudioIO.gainControl
        engine.inputNode.isVoiceProcessingInputMuted = inputMuted
        _ = engine.inputNode.setMutedSpeechActivityEventListener { [weak self] event in
            guard event == .started else { return }
            DispatchQueue.main.async { self?.onMutedSpeech?() }
        }

        let input = engine.inputNode
        let hwFormat = input.outputFormat(forBus: 0)
        let tapFormat = AVAudioFormat(standardFormatWithSampleRate: hwFormat.sampleRate, channels: 1)!
        let micFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.micRate, channels: 1)!
        converter = AVAudioConverter(from: tapFormat, to: micFormat)
        tapRate = hwFormat.sampleRate
        input.installTap(onBus: 0, bufferSize: 1024, format: tapFormat) { [weak self] buffer, _ in
            self?.handleMic(buffer, micFormat: micFormat)
        }
        engine.prepare()
        try engine.start()
        player.play()
        lock.withLock {
            self.engine = engine
            self.player = player
        }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.checkSoon("configuration change")
        }
    }

    /// Stops the current engine. After a media services reset its objects are dead: only drop them.
    private func teardown(dead: Bool) {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        lock.withLock { busyUntil = .distantPast }
        guard !dead else { return }
        player.stop()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// A fresh engine in place of one that stopped or changed under us. False if the audio can't be
    /// taken yet (the app isn't active, or another app holds it) or it keeps failing.
    @discardableResult
    private func rebuild(_ why: String, session: Bool = false) -> Bool {
        guard !stopped else { return false }
        let now = Date()
        rebuilds = rebuilds.filter { now.timeIntervalSince($0) < 10 } + [now]
        guard rebuilds.count <= 4 else {
            print("audio: gave up after \(rebuilds.count) rebuilds in 10 s (\(why))")
            return false
        }
        teardown(dead: session)
        do {
            try configureSession()
            try build()
            broken = false
            print("audio: rebuilt after \(why), input \(Int(tapRate)) Hz, route \(Self.route)")
            return true
        } catch {
            print("audio: couldn't rebuild after \(why): \(error.localizedDescription)")
            return false
        }
    }

    /// Rebuilds, and if that fails: ends the call while the app is in front, else waits for it to be.
    private func restore(_ why: String, session: Bool = false) {
        guard !stopped else { return }
        if rebuild(why, session: session) {
            if paused { paused = false; onResume?() }
        } else if UIApplication.shared.applicationState == .active {
            lose()
        } else {
            broken = true
        }
    }

    private func lose() {
        guard !stopped else { return }
        stopped = true
        onLost?()
    }

    private func interruption(_ note: Notification) {
        guard !stopped, let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            print("audio: interrupted")
            paused = true
            lock.withLock { busyUntil = .distantPast }
            onPause?()
        case .ended:
            // Resumed whether or not iOS says .shouldResume: a call app takes its audio back. If that
            // isn't allowed yet (the app is in the background), it's tried again when it's active.
            print("audio: interruption ended")
            guard paused else { return }
            restore("an interruption")
        @unknown default:
            break
        }
    }

    private func routeChanged(_ note: Notification) {
        guard !stopped, let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        print("audio: route change \(reason.rawValue), now \(Self.route)")
        switch reason {
        case .newDeviceAvailable, .oldDeviceUnavailable, .override, .categoryChange, .routeConfigurationChange:
            checkSoon("a route change")
        default:
            break
        }
    }

    /// After a route or configuration change: the engine stops itself when the hardware's format
    /// changes (AirPods in or out), so rebuild it if it isn't running or the mic's rate moved.
    /// Debounced: several notifications arrive for one change.
    private func checkSoon(_ why: String) {
        checkID += 1
        let id = checkID
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.checkID == id, !self.stopped, !self.paused else { return }
            let rate = self.engine.inputNode.outputFormat(forBus: 0).sampleRate
            guard !self.engine.isRunning || rate != self.tapRate else { return }
            self.restore(why)
        }
    }

    /// Back in front: finish a pause the end of which never came (or couldn't resume in the
    /// background), or an engine iOS stopped while the app was away.
    private func becameActive() {
        guard !stopped else { return }
        if paused || broken || !engine.isRunning { restore("returning to the app") }
    }

    private static var route: String {
        let r = AVAudioSession.sharedInstance().currentRoute
        return (r.inputs.map(\.portName) + ["->"] + r.outputs.map(\.portName)).joined(separator: " ")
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
    /// When the queued audio ends (distant past after a stop).
    var playingUntil: Date { lock.withLock { busyUntil } }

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
        stopped = true
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        teardown(dead: false)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
