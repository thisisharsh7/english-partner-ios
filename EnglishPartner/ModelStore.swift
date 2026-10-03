import Foundation
import Network
import Observation

/// Downloads and keeps a downloadable brain (4-bit GGUF): the optional "Smarter" one
/// (Qwen3-4B-Instruct-2507, ~2.5 GB) and "Basic" (Qwen3-1.7B, ~1.1 GB) for iPhones without Apple
/// Intelligence. Each uses its own background URLSession, so a download continues while the phone
/// is locked.
@MainActor @Observable
final class ModelStore: NSObject {
    enum State: Equatable { case missing, downloading(Double), ready, failed(String) }

    struct Spec: Sendable {
        let sessionID: String
        let url: URL
        let fileName: String
        let resumeName: String
        let sizeText: String
        let spaceNeeded: Int64  // free disk space needed before starting
    }

    // Both URLs are pinned to a Hugging Face commit, not `main`: a re-upload upstream must not change
    // what users download (same files as `main` had on 3 Oct 2026, checked by size and SHA-256).
    // Smarter keeps its original session id, file and resume names, so existing downloads carry on.
    static let smarterSpec = Spec(
        sessionID: "saybol.model",
        url: URL(string: "https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/a06e946bb6b655725eafa393f4a9745d460374c9/Qwen3-4B-Instruct-2507-Q4_K_M.gguf")!,
        fileName: "qwen3-4b-instruct-2507-q4_k_m.gguf", resumeName: "download.resume",
        sizeText: "2.5 GB", spaceNeeded: 3_500_000_000)
    static let basicSpec = Spec(
        sessionID: "saybol.model.basic",
        url: URL(string: "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/d7f544eead698dbd1f15126ef60b45a1e1933222/Qwen3-1.7B-Q4_K_M.gguf")!,
        fileName: "qwen3-1.7b-q4_k_m.gguf", resumeName: "download-basic.resume",
        sizeText: "1.1 GB", spaceNeeded: 1_600_000_000)

    static let shared = ModelStore(spec: smarterSpec)
    static let basic = ModelStore(spec: basicSpec)

    let spec: Spec
    var sizeText: String { spec.sizeText }

    var state: State = .missing
    var wifiOnly = UserDefaults.standard.object(forKey: "wifiOnly") as? Bool ?? true {
        didSet { UserDefaults.standard.set(wifiOnly, forKey: "wifiOnly") }
    }
    /// On mobile data with "Wi-Fi only" on, the download waits silently; the settings say so.
    private(set) var onWiFi = true
    var waitingForWiFi: Bool { wifiOnly && !onWiFi }
    private let monitor = NWPathMonitor()
    /// One background session for the app's lifetime. Invalidating it and making a new one with the
    /// same identifier right away leaves the new one dead, so downloads never started.
    private var session: URLSession!

    /// Where a stopped download's resume data is kept, so it continues instead of starting over.
    nonisolated let resumeURL: URL
    nonisolated let fileURL: URL

    init(spec: Spec) {
        self.spec = spec
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent(spec.fileName)
        resumeURL = dir.appendingPathComponent(spec.resumeName)
        super.init()
        state = FileManager.default.fileExists(atPath: fileURL.path) ? .ready : .missing
        let config = URLSessionConfiguration.background(withIdentifier: spec.sessionID)
        config.isDiscretionary = false
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        // Reconnect to a download that was running when the app closed.
        session.getAllTasks { tasks in
            guard !tasks.isEmpty else { return }
            Task { @MainActor in if self.state == .missing { self.state = .downloading(0) } }
        }
        monitor.pathUpdateHandler = { path in
            let wifi = path.status == .satisfied && path.usesInterfaceType(.wifi)
            Task { @MainActor in self.onWiFi = wifi }
        }
        monitor.start(queue: DispatchQueue(label: "saybol.path"))
    }

    func download() {
        let free = (try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? 0
        guard free > spec.spaceNeeded else {
            state = .failed("Needs \(spec.sizeText) free.")
            return
        }
        session.getAllTasks { $0.forEach { $0.cancel() } }
        state = .downloading(0)
        if let resume = try? Data(contentsOf: resumeURL) {
            try? FileManager.default.removeItem(at: resumeURL)
            session.downloadTask(withResumeData: resume).resume()  // carries on from where it stopped
            return
        }
        var request = URLRequest(url: spec.url)
        request.allowsCellularAccess = !wifiOnly  // per request, so changing the switch needs no new session
        session.downloadTask(with: request).resume()
    }

    func cancel() {
        session.getAllTasks { $0.forEach { $0.cancel() } }
        try? FileManager.default.removeItem(at: resumeURL)
        state = .missing
    }

    func delete() {
        try? FileManager.default.removeItem(at: fileURL)
        try? FileManager.default.removeItem(at: resumeURL)
        state = .missing
    }
}

extension ModelStore: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                                totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in self.state = .downloading(p) }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let dest = fileURL  // this runs on the session's queue, not the main thread
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var d = dest
            try? d.setResourceValues(values)
            Task { @MainActor in self.state = .ready }
        } catch {
            Task { @MainActor in self.state = .failed("Couldn't save the model: \(error.localizedDescription)") }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didResumeAtOffset fileOffset: Int64, expectedTotalBytes: Int64) {
        guard expectedTotalBytes > 0 else { return }
        let p = Double(fileOffset) / Double(expectedTotalBytes)
        Task { @MainActor in self.state = .downloading(p) }
    }

    /// iOS cancels background downloads when the app is swiped away, but hands back resume data the
    /// next time the app opens. Keep it and carry on, instead of starting the 2.5 GB again.
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error as NSError? else { return }
        let resume = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        if let resume { try? resume.write(to: resumeURL) }
        let forceQuit = (error.userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] as? Int)
            == NSURLErrorCancelledReasonUserForceQuitApplication
        if forceQuit, resume != nil {
            Task { @MainActor in self.download() }
            return
        }
        guard error.code != NSURLErrorCancelled else { return }  // our own Cancel
        Task { @MainActor in
            self.state = .failed(resume != nil
                ? "Download paused. Tap Download to resume."
                : "Download stopped: \(error.localizedDescription). Tap Download to try again.")
        }
    }
}
