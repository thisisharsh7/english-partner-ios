import SwiftUI
import WebKit

/// Sends commands to the avatar page (Web/avatar.js).
@MainActor
final class Avatar {
    fileprivate weak var webView: WKWebView?
    fileprivate var ready = false
    private var queued: [String] = []
    var voice = "af_heart" { didSet { if voice != oldValue { run("avatar.character('\(voice)')") } } }
    /// Room photo behind the character (cafe, lounge, reading) or plain.
    var background = "cafe" { didSet { if background != oldValue { run("avatar.background('\(background)')") } } }

    /// Mouth shapes for one spoken piece, timed from when its sound reaches the speaker. The
    /// start is sent as an absolute time so the page can schedule it exactly (same device clock).
    func say(_ visemes: [Voice.Viseme], heardAt: Date) {
        guard !visemes.isEmpty else { return }
        let json = { (v: Any) in String(data: try! JSONSerialization.data(withJSONObject: v), encoding: .utf8)! }
        run("avatar.say(\(json(visemes.map(\.shape))), \(json(visemes.map { $0.start * 1000 })), "
            + "\(json(visemes.map { $0.duration * 1000 })), \(heardAt.timeIntervalSince1970 * 1000))")
    }

    func interrupt() { run("avatar.interrupt()") }
    func state(_ s: String) { run("avatar.state('\(s)')") }
    func nod() { run("avatar.nod()") }
    /// Camera framing: "start" keeps the face in the top third, "call" zooms in a little.
    func frame(_ name: String) { run("avatar.frame('\(name)')") }
    /// Pause the 3D animation while it's hidden (chat mode) to save battery and GPU.
    func visible(_ on: Bool) { run("avatar.visible(\(on))") }

    private func run(_ js: String) {
        guard ready, let webView else { queued.append(js); return }
        webView.evaluateJavaScript(js)
    }

    fileprivate func pageReady() {
        ready = true
        run("avatar.character('\(voice)')")
        run("avatar.background('\(background)')")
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
        web.scrollView.contentInsetAdjustmentBehavior = .never  // else the page stops above the home bar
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
                                "json": "application/json", "glb": "model/gltf-binary", "css": "text/css",
                                "jpg": "image/jpeg"]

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
