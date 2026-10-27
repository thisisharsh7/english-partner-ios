import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import WebKit

/// Sends commands to the avatar page (Web/avatar.js).
@MainActor
final class Avatar {
    fileprivate weak var webView: WKWebView?
    fileprivate var ready = false
    /// Gets a blurred still of the room and character each time video switches to chat.
    var onStill: ((UIImage) -> Void)?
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
    /// The learner's first quiet moment in a turn: "complete" (the words end a clause) gets a small nod,
    /// "filler" or "unfinished" never do.
    func pause(_ kind: String) { run("avatar.pause('\(kind)')") }
    /// How closely she watches and how much she reacts: 0 friendly, 1 realistic, 2 tough but polite.
    func level(_ n: Int) { run("avatar.level(\(n))") }
    /// A possible interruption: brows up a little, eye contact, a calmer mouth (her voice is ducked).
    func heard() { run("avatar.heard()") }
    /// It wasn't one (a cough, "mm-hmm", a TV): back to normal.
    func relax() { run("avatar.relax()") }
    /// She stopped for the learner: a small nod.
    func stopped() { run("avatar.stopped()") }
    /// A silence-ladder rung (the learner hasn't started): a soft "go on" nod, or at level 2 a slow blink and tilt.
    func nudge() { run("avatar.nudge()") }
    /// Long-press hello on the start screen: a wave and eye contact (after any character switch).
    func hello() { run("avatar.hello()") }
    /// The learner said bye: a wave as her reply is heard (skipped if that reply is cut off first).
    func wave(at heardAt: Date) { run("avatar.wave(\(heardAt.timeIntervalSince1970 * 1000))") }
    /// A tap on her on the start screen (`n`: taps in a row): a look and a smile, her own gesture on the third.
    func poke(_ n: Int) { run("avatar.poke(\(n))") }
    /// Reduce Motion: no gestures (waves, head tilts); face reactions (smile, eye contact) stay.
    func motion(_ on: Bool) { run("avatar.motion(\(on))") }
    /// Camera framing: "start" keeps the face in the top third, "call" zooms in a little.
    func frame(_ name: String) { run("avatar.frame('\(name)')") }
    /// Pause the 3D animation while it's hidden (chat mode) to save battery and GPU.
    func visible(_ on: Bool) { run("avatar.visible(\(on))") }
    #if DEBUG
    /// -saybolFixture (Fixture.swift): no gestures, and the page stops drawing once she has stood still.
    func freeze() { run("avatar.freeze()") }
    #endif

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
        private static let context = CIContext()

        /// Decodes the page's JPEG data URL and blurs it once here (cheaper than a live SwiftUI blur
        /// re-filtering while the chat scrolls). Edges are clamped so the blur doesn't fade to black.
        static func blurred(_ dataURL: String) -> UIImage? {
            guard let comma = dataURL.firstIndex(of: ","),
                  let data = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])),
                  let input = CIImage(data: data) else { return nil }
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = input.clampedToExtent()
            blur.radius = 14
            guard let output = blur.outputImage?.cropped(to: input.extent),
                  let cg = context.createCGImage(output, from: input.extent) else { return nil }
            return UIImage(cgImage: cg)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            MainActor.assumeIsolated {
                if type == "ready" {
                    avatar.pageReady()
                } else if type == "snapshot", let url = body["detail"] as? String, let still = Self.blurred(url) {
                    avatar.onStill?(still)
                } else {
                    print("avatar: \(type)")
                }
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
