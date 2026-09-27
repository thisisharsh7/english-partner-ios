import Foundation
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
    var wifiOnly = true
    private var session: URLSession?

    let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("qwen3-4b-instruct-2507-q4_k_m.gguf")
    }()

    override init() {
        super.init()
        state = FileManager.default.fileExists(atPath: fileURL.path) ? .ready : .missing
        _ = backgroundSession()  // reconnect to a download that was running when the app closed
    }

    private func backgroundSession() -> URLSession {
        if let session { return session }
        let config = URLSessionConfiguration.background(withIdentifier: "englishpartner.model")
        config.allowsCellularAccess = !wifiOnly
        config.isDiscretionary = false
        let s = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        session = s
        return s
    }

    func download() {
        let free = (try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? 0
        guard free > 3_500_000_000 else {
            state = .failed("Not enough space: \(Self.sizeText) is needed plus some room. Free up space and try again.")
            return
        }
        session?.invalidateAndCancel()
        session = nil
        state = .downloading(0)
        backgroundSession().downloadTask(with: Self.url).resume()
    }

    func cancel() {
        session?.invalidateAndCancel()
        session = nil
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
        let dest = MainActor.assumeIsolated { fileURL }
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

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, (error as NSError).code != NSURLErrorCancelled else { return }
        Task { @MainActor in self.state = .failed("Download stopped: \(error.localizedDescription). Tap Download to resume.") }
    }
}
