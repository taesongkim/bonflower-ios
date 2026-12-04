import SwiftUI
import WebKit
import BonflowerKit

struct WebScreen: UIViewRepresentable {
    static let home = URL(string: "https://bonflower.com/")!
    static let hosts: Set<String> = ["bonflower.com", "www.bonflower.com"]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()   // persistent: you stay signed in between launches
        config.applicationNameForUserAgent = "BonflowerApp/\(Bundle.main.shortVersion)"
        config.allowsInlineMediaPlayback = true
        TokenBridge.install(on: config.userContentController, handler: context.coordinator)

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false                       // no white flash before the dark page paints
        web.backgroundColor = UIColor(Palette.bg)
        web.scrollView.backgroundColor = UIColor(Palette.bg)
        web.scrollView.contentInsetAdjustmentBehavior = .never   // the page uses viewport-fit=cover and its own safe areas
        #if DEBUG
        if #available(iOS 16.4, *) { web.isInspectable = true }   // Safari → Develop → this phone
        #endif
        web.load(URLRequest(url: Self.home))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        // Sign-in from the page (TokenBridge's script). Only bonflower.com's own frames are listened to.
        func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let host = message.frameInfo.request.url?.host, WebScreen.hosts.contains(host) else { return }
            TokenBridge.received(message.body)
        }

        // Links off bonflower.com open in Safari; everything on it stays here.
        func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { return decisionHandler(.allow) }
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "mailto" || scheme == "tel" || scheme == "sms" {
                UIApplication.shared.open(url); return decisionHandler(.cancel)
            }
            if action.targetFrame?.isMainFrame != false, scheme.hasPrefix("http"),
               let host = url.host, !WebScreen.hosts.contains(host), action.navigationType == .linkActivated {
                UIApplication.shared.open(url); return decisionHandler(.cancel)
            }
            decisionHandler(.allow)
        }

        // target=_blank: on bonflower.com it opens here, elsewhere in Safari.
        func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url {
                if let host = url.host, WebScreen.hosts.contains(host) { web.load(action.request) } else { UIApplication.shared.open(url) }
            }
            return nil
        }

        // The web content process can be killed in the background; reload instead of showing a blank page.
        func webViewWebContentProcessDidTerminate(_ web: WKWebView) { web.reload() }
    }
}

extension Bundle {
    var shortVersion: String { (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0" }
}
