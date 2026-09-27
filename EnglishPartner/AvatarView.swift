import SwiftUI
import WebKit

/// Sends commands to the avatar page (Web/avatar.js).
@MainActor
final class Avatar {
    fileprivate weak var webView: WKWebView?
    fileprivate var ready = false
    private var queued: [String] = []
    var voice = "af_heart" { didSet { if voice != oldValue { run("avatar.character('\(voice)')") } } }

    /// Lip movements for one spoken piece: word start times/durations (seconds) from `start`.
    func say(words: [String], times: [Double], durations: [Double], start: Date) {
        let json = { (v: Any) in String(data: try! JSONSerialization.data(withJSONObject: v), encoding: .utf8)! }
        let delay = Int(start.timeIntervalSinceNow * 1000)
        run("avatar.say(\(json(words)), \(json(times.map { $0 * 1000 })), \(json(durations.map { $0 * 1000 })), \(delay))")
    }

    func interrupt() { run("avatar.interrupt()") }
    func state(_ s: String) { run("avatar.state('\(s)')") }
    func nod() { run("avatar.nod()") }

    private func run(_ js: String) {
        guard ready, let webView else { queued.append(js); return }
        webView.evaluateJavaScript(js)
    }

    fileprivate func pageReady() {
        ready = true
        run("avatar.character('\(voice)')")
        queued.forEach { webView?.evaluateJavaScript($0) }
        queued = []
    }
}

/// The avatar in a WKWebView. Bundled files are served through an app:// scheme, because
/// WebKit blocks ES modules and model fetches from file:// URLs.
struct AvatarView: UIViewRepresentable {
    let avatar: Avatar

    func makeCoordinator() -> Coordinator { Coordinator(avatar: avatar) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(BundleSchemeHandler(), forURLScheme: "app")
        config.userContentController.add(context.coordinator, name: "avatar")
        config.mediaTypesRequiringUserActionForPlayback = .all  // the page never plays sound
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        avatar.webView = web
        web.load(URLRequest(url: URL(string: "app://local/index.html")!))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let avatar: Avatar
        init(avatar: Avatar) { self.avatar = avatar }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            MainActor.assumeIsolated {
                if type == "ready" { avatar.pageReady() } else { print("avatar: \(body)") }
            }
        }
    }
}

/// Serves files from the app bundle's Web folder for app://local/<path>.
final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    private static let types = ["html": "text/html", "js": "text/javascript", "mjs": "text/javascript",
                                "json": "application/json", "glb": "model/gltf-binary", "css": "text/css"]

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url,
              let root = Bundle.main.url(forResource: "Web", withExtension: nil) else { return }
        let file = root.appendingPathComponent(url.path)
        guard let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let type = Self.types[file.pathExtension] ?? "application/octet-stream"
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                        headerFields: ["Content-Type": type, "Access-Control-Allow-Origin": "*"])!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
