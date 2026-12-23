import XCTest
@testable import CobideskChat

final class CobideskChatTests: XCTestCase {
    func testParsePushAcceptsOnlyCobideskChatReplies() {
        let push = CobideskChat.parsePush(["source": "cobidesk", "type": "chat_reply", "conversationId": "c1", "widgetKey": "w1"])
        XCTAssertEqual(push?.conversationId, "c1")
        XCTAssertEqual(push?.widgetKey, "w1")
        XCTAssertNil(CobideskChat.parsePush(["source": "other", "type": "chat_reply", "conversationId": "c1"]))
        XCTAssertNil(CobideskChat.parsePush(["source": "cobidesk", "type": "chat_reply"]))
    }

    func testIdentityJSONOmitsMissingName() {
        let json = CobideskIdentity(userId: "u1", email: nil, name: nil, issuedAt: 5, userHash: "h").json
        XCTAssertEqual(json["userId"] as? String, "u1")
        XCTAssertEqual(json["email"] as? String, "")
        XCTAssertEqual(json["issuedAt"] as? Int, 5)
        XCTAssertNil(json["name"])
    }
}
