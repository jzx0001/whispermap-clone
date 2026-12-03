import SwiftUI
import WebKit

/// Full-screen WKWebView shell for the WhisperMap replica (standalone web
/// export bundled under www/). All navigation logic lives in the web app;
/// this shell only hosts it and forwards device capabilities.
struct WebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Local storage / IndexedDB stay enabled by default so favorites
        // and trip history persist inside the app.
        let webView = WKWebView(frame: .zero, configuration: config)
        // isInspectable only exists from iOS 16.4; the app supports iOS 15.6,
        // so guard it instead of crashing on older systems.
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        if let url = Bundle.main.url(
            forResource: "index", withExtension: "html", subdirectory: "www"
        ) {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
