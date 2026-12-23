import Foundation

/// Signed identity produced by the app's own backend:
/// userHash = hex(HMAC-SHA256(identitySecret, "\(userId)|\(email)|\(issuedAt)")), issuedAt in seconds.
public struct CobideskIdentity {
    public let userId: String
    public let email: String?
    public let name: String?
    public let issuedAt: Int
    public let userHash: String

    public init(userId: String, email: String?, name: String?, issuedAt: Int, userHash: String) {
        self.userId = userId
        self.email = email
        self.name = name
        self.issuedAt = issuedAt
        self.userHash = userHash
    }

    var json: [String: Any] {
        var d: [String: Any] = ["userId": userId, "email": email ?? "", "issuedAt": issuedAt, "userHash": userHash]
        if let name = name { d["name"] = name }
        return d
    }
}

/// Data carried by a Cobidesk chat push (FCM data payload).
public struct CobideskPush {
    public let conversationId: String
    public let widgetKey: String
}

protocol CobideskChatScreen: AnyObject {
    func closeChat()
}

/// Entry point. Hosts the Cobidesk live chat panel (same as the website widget) in a WKWebView,
/// so conversations land in the same inbox and every widget setting applies unchanged.
public enum CobideskChat {
    static private(set) var widgetKey = ""
    static private(set) var baseURL = URL(string: "https://cobidesk.com")!
    private static var visitorToken: String?
    static weak var openScreen: CobideskChatScreen?

    private static let store = UserDefaults.standard
    private static let pushTokenKey = "com.cobidesk.chat.pushToken"
    private static let signedOutAtKey = "com.cobidesk.chat.signedOutAt"
    private static let unregisterPendingKey = "com.cobidesk.chat.unregisterPending"
    // One serial queue keeps registration and removal in call order.
    private static let network = DispatchQueue(label: "com.cobidesk.chat.push")
    private static var pushToken: String? { store.string(forKey: pushTokenKey) }

    /// Called whenever the chat needs a fresh signed identity; pass nil for signed-out users.
    public static var identityProvider: ((@escaping (CobideskIdentity?) -> Void) -> Void)?

    /// Unread agent replies while the chat is not visible (absolute count).
    public static var onUnread: ((Int) -> Void)?

    /// Call once per launch, in application(_:didFinishLaunchingWithOptions:).
    public static func configure(widgetKey: String, baseURL: URL = URL(string: "https://cobidesk.com")!) {
        precondition(!widgetKey.isEmpty, "widgetKey is required")
        self.widgetKey = widgetKey
        self.baseURL = baseURL
        if store.bool(forKey: unregisterPendingKey) { unregisterPush() }
    }

    /// FCM registration token (MessagingDelegate). Registered once a chat session exists.
    public static func setPushToken(_ token: String) {
        store.set(token, forKey: pushTokenKey)
        registerPush()
    }

    /// Call when the user signs out of your app: this device stops receiving the previous user's reply
    /// notifications and the next chat starts with a new session. Closes the chat screen if it is open.
    /// If the device is offline the unregistration is retried on the next configure(). Main thread only.
    public static func signOut() {
        precondition(!widgetKey.isEmpty, "Call CobideskChat.configure() first")
        visitorToken = nil
        store.set(String(Int(Date().timeIntervalSince1970 * 1000)), forKey: signedOutAtKey)
        store.set(pushToken != nil, forKey: unregisterPendingKey)
        unregisterPush()
        openScreen?.closeChat()
    }

    /// Returns chat push data when the notification came from Cobidesk, else nil.
    public static func parsePush(_ userInfo: [AnyHashable: Any]) -> CobideskPush? {
        guard userInfo["source"] as? String == "cobidesk", userInfo["type"] as? String == "chat_reply",
              let conversationId = userInfo["conversationId"] as? String else { return nil }
        return CobideskPush(conversationId: conversationId, widgetKey: userInfo["widgetKey"] as? String ?? "")
    }

    static var host: String {
        guard let h = baseURL.host else { return "" }
        if let port = baseURL.port { return "\(h):\(port)" }
        return h
    }

    static var origin: String { "\(baseURL.scheme ?? "https")://\(host)" }

    static func isCobidesk(scheme: String?, host: String?, port: Int?) -> Bool {
        scheme?.lowercased() == baseURL.scheme?.lowercased() && host?.lowercased() == baseURL.host?.lowercased() && port == baseURL.port
    }

    /// `signout` makes the panel drop the session it stored before the last sign-out.
    static func widgetURL() -> URL {
        var c = URLComponents(url: baseURL.appendingPathComponent("widget").appendingPathComponent(widgetKey), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "host", value: host)]
        if let signedOutAt = store.string(forKey: signedOutAtKey) { c.queryItems?.append(URLQueryItem(name: "signout", value: signedOutAt)) }
        return c.url!
    }

    static func onSession(_ token: String) {
        visitorToken = token
        registerPush()
    }

    static func requestIdentity(_ deliver: @escaping (CobideskIdentity?) -> Void) {
        guard let provider = identityProvider else { return }
        provider { identity in DispatchQueue.main.async { deliver(identity) } }
    }

    private static func registerPush() {
        guard let token = pushToken, let visitor = visitorToken else { return }
        // Registration moves the device to the current visitor, so an old pending removal must not undo it.
        store.set(false, forKey: unregisterPendingKey)
        sendPushToken("POST", ["visitorToken": visitor, "host": host, "platform": "ios", "token": token])
    }

    private static func unregisterPush() {
        guard let token = pushToken else { return }
        sendPushToken("DELETE", ["token": token]) {
            DispatchQueue.main.async { if visitorToken == nil { store.set(false, forKey: unregisterPendingKey) } }
        }
    }

    private static func sendPushToken(_ method: String, _ body: [String: String], onSuccess: @escaping () -> Void = {}) {
        let url = baseURL.appendingPathComponent("api/chat").appendingPathComponent(widgetKey).appendingPathComponent("push-token")
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let request = req
        network.async {
            let finished = DispatchSemaphore(value: 0)
            URLSession.shared.dataTask(with: request) { _, response, error in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if (200...299).contains(status) {
                    onSuccess()
                } else {
                    NSLog("CobideskChat: push token \(method) failed: \(error.map { "\($0)" } ?? "HTTP \(status)")")
                }
                finished.signal()
            }.resume()
            finished.wait()
        }
    }
}
