#if canImport(UIKit)
import UIKit
import WebKit

/// Full-screen chat. Dismiss it to close; the panel's own close button also dismisses it.
open class CobideskChatViewController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate, CobideskChatScreen {
    private var webView: WKWebView!

    open override func loadView() {
        precondition(!CobideskChat.widgetKey.isEmpty, "Call CobideskChat.configure() first")
        let config = WKWebViewConfiguration()
        // The panel page forwards its window messages here when it runs top-level in a WebView.
        config.userContentController.add(WeakHandler(self), name: "cobidesk")
        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        CobideskChat.openScreen = self
        view = webView
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        webView.load(URLRequest(url: CobideskChat.widgetURL()))
    }

    public func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        // WebKit reports port 0 for the scheme's default port.
        let source = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame,
              CobideskChat.isCobidesk(scheme: source.`protocol`, host: source.host, port: source.port == 0 ? nil : source.port) else { return }
        guard let text = message.body as? String, let data = text.data(using: .utf8),
              let msg = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        switch msg["type"] as? String {
        case "session":
            if let token = msg["visitorToken"] as? String, !token.isEmpty { CobideskChat.onSession(token) }
            sendIdentity()
        case "identity_request":
            sendIdentity()
        case "close":
            closeChat()
        case "unread":
            CobideskChat.onUnread?(msg["count"] as? Int ?? 0)
        default:
            break
        }
    }

    public func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, action.targetFrame?.isMainFrame == true, url.scheme != "about",
              !CobideskChat.isCobidesk(scheme: url.scheme, host: url.host, port: url.port) else {
            decisionHandler(.allow)
            return
        }
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    /// target="_blank" links (attachments, channel links) ask for a new web view; they open in the browser.
    public func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { UIApplication.shared.open(url) }
        return nil
    }

    func closeChat() {
        dismiss(animated: true)
    }

    private func sendIdentity() {
        CobideskChat.requestIdentity { [weak self] identity in
            let payload: [String: Any] = ["source": "cobidesk-parent", "type": "identify", "data": identity?.json ?? ["signedOut": true]]
            guard let data = try? JSONSerialization.data(withJSONObject: payload), let json = String(data: data, encoding: .utf8) else { return }
            self?.webView.evaluateJavaScript("window.postMessage(\(json), '\(CobideskChat.origin)');", completionHandler: nil)
        }
    }

    deinit {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "cobidesk")
    }
}

/// WKUserContentController retains its handlers; this breaks the cycle with the view controller.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        target?.userContentController(c, didReceive: m)
    }
}
#endif
