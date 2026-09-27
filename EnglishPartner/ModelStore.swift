import Foundation
import Network
import Observation

/// Downloads and keeps the optional "Smarter" brain (Qwen3-4B-Instruct-2507, 4-bit GGUF, ~2.5 GB).
/// Uses a background URLSession so the download continues while the phone is locked.
@MainActor @Observable
final class ModelStore: NSObject {
    enum State: Equatable { case missing, downloading(Double), ready, failed(String) }

    static let shared = ModelStore()
    static let sizeText = "2.5 GB"
    private static let url = URL(string:
        "https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf")!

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
    nonisolated let resumeURL: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("models/download.resume")

    nonisolated let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("qwen3-4b-instruct-2507-q4_k_m.gguf")
    }()

    override init() {
        super.init()
        state = FileManager.default.fileExists(atPath: fileURL.path) ? .ready : .missing
        let config = URLSessionConfiguration.background(withIdentifier: "englishpartner.model")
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
        monitor.start(queue: DispatchQueue(label: "englishpartner.path"))
    }

    func download() {
        let free = (try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? 0
        guard free > 3_500_000_000 else {
            state = .failed("Not enough space: \(Self.sizeText) is needed plus some room. Free up space and try again.")
            return
        }
        session.getAllTasks { $0.forEach { $0.cancel() } }
        state = .downloading(0)
        if let resume = try? Data(contentsOf: resumeURL) {
            try? FileManager.default.removeItem(at: resumeURL)
            session.downloadTask(withResumeData: resume).resume()  // carries on from where it stopped
            return
        }
        var request = URLRequest(url: Self.url)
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
                ? "Download paused (\(error.localizedDescription)). Tap Download to continue."
                : "Download stopped: \(error.localizedDescription). Tap Download to try again.")
        }
    }
}
