import Foundation
import Testing
@testable import EchnoKit

/// Decodes one page as the service does, through the app's own decoder.
private func page(_ json: String) throws -> Page<InboxNotification> {
    try Page(JSONDecoder.echno.decode(NotificationPageRecord.self, from: Data(json.utf8)))
}

/// A backend time as the app's decoder reads it, so the test does not
/// restate the zone rule.
private func date(_ text: String) throws -> Date {
    try JSONDecoder.echno.decode(Date.self, from: Data("\"\(text)\"".utf8))
}

private func one(_ fields: String) throws -> InboxNotification {
    try #require(try page(#"{"content":[{"id":7710\#(fields)}],"number":0,"last":true}"#).items.first)
}

@Suite("Inbox notification")
struct InboxNotificationTests {

    @Test("A notification is read from the backend's fields")
    func mapsFields() throws {
        let notification = try one(
            #"""
            ,"notificationType":"LEAVE_APPROVED","title":"Leave approved",\#
            "message":"Your leave from 14 Sep was approved","entityType":"LEAVE_REQUEST",\#
            "entityId":241,"actionUrl":"/leave-requests/241","isRead":false,\#
            "createdAt":"2026-08-30T09:16:00"
            """#)
        #expect(notification.id == 7710)
        #expect(notification.kind == .leaveApproved)
        #expect(notification.title == "Leave approved")
        #expect(notification.message == "Your leave from 14 Sep was approved")
        #expect(notification.subject == NotificationSubject(type: "LEAVE_REQUEST", id: 241))
        #expect(!notification.isRead)
        #expect(notification.createdAt == (try date("2026-08-30T09:16:00")))
    }

    @Test("A type the app does not know yet leaves the notification without a kind, not the page broken")
    func unknownKind() throws {
        // The schema lists the types as a closed enum; the backend adds to it.
        let notification = try one(#","notificationType":"SAFETY_INCIDENT_RAISED","title":"Incident""#)
        #expect(notification.kind == nil)
        #expect(notification.title == "Incident")
    }

    @Test("A blank title or message is no title or message")
    func blankText() throws {
        let notification = try one(#","title":"  ","message":"""#)
        #expect(notification.title == nil)
        #expect(notification.message == nil)
    }

    @Test("A notification that does not say whether it was read counts as read")
    func missingIsReadIsRead() throws {
        // So it never holds the bell's count up.
        #expect(try one("").isRead)
    }

    @Test("A time that cannot be read is no time, not a broken page")
    func unreadableTime() throws {
        #expect(try one(#","createdAt":"yesterday""#).createdAt == nil)
    }

    @Test("No entity type is no subject")
    func noSubject() throws {
        #expect(try one(#","entityId":241"#).subject == nil)
    }

    @Test("A page says whether more follow, and how many there are")
    func pageEnvelope() throws {
        let result = try page(#"{"content":[{"id":1},{"id":2}],"number":3,"last":false,"totalElements":90}"#)
        #expect(result.items.map(\.id) == [1, 2])
        #expect(result.number == 3)
        #expect(result.hasMore)
        #expect(result.totalCount == 90)
    }

    @Test("A page that does not say it is the last is read as the last")
    func pageWithoutLast() throws {
        // Asking for a page that may not exist would loop on an empty list.
        #expect(try !page(#"{"content":[]}"#).hasMore)
    }

    @Test("Every kind belongs to a part of the app", arguments: NotificationKind.allCases)
    func categories(kind: NotificationKind) {
        let expected: NotificationCategory =
            switch kind.rawValue {
            case let raw where raw.hasPrefix("LEAVE_"): .leave
            case "APPROVAL_DELEGATED": .approvals
            case "MATERIAL_LOW_STOCK": .materials
            default: .documents
            }
        #expect(kind.category == expected)
    }

    @Test("The app knows every type the contract lists")
    func kindsMatchContract() throws {
        let document = try OpenAPIDocumentFixture.load()
        let listed = try #require(document.enumValues(ofProperty: "notificationType", inSchema: "NotificationDto"))
        #expect(Set(NotificationKind.allCases.map(\.rawValue)) == Set(listed))
    }
}
