import Foundation
import OpenAPIRuntime
import Testing
@testable import EchnoKit
import EchnoAPI

typealias AllNotifications = Operations.NotificationController_getNotifications
typealias UnreadNotifications = Operations.NotificationController_getUnreadNotifications
typealias UnreadCount = Operations.NotificationController_getUnreadCount
typealias MarkRead = Operations.NotificationController_markAsRead
typealias MarkAllRead = Operations.NotificationController_markAllAsRead

private let emptyPage = #"{"content":[],"number":0,"last":true,"totalElements":0}"#

/// Answers the five operations from fixed results, and keeps what was asked.
final class StubNotificationEndpoint: NotificationEndpoint, @unchecked Sendable {
    private let lock = NSLock()
    private var _allQueries: [AllNotifications.Input.Query] = []
    private var _unreadQueries: [UnreadNotifications.Input.Query] = []
    private var _markedRead: [Int64] = []

    var all: @Sendable () throws -> AllNotifications.Output = { .ok(.init(body: .any(HTTPBody(emptyPage)))) }
    var unread: @Sendable () throws -> UnreadNotifications.Output = { .ok(.init(body: .any(HTTPBody(emptyPage)))) }
    var count: @Sendable () throws -> UnreadCount.Output = { .ok(.init(body: .any(HTTPBody(#"{"count":0}"#)))) }
    var markRead: @Sendable () throws -> MarkRead.Output = {
        .ok(.init(body: .any(HTTPBody(#"{"message":"Notification marked as read"}"#))))
    }
    var markAll: @Sendable () throws -> MarkAllRead.Output = { .ok(.init(body: .any(HTTPBody(#"{"markedAsRead":0}"#)))) }

    var allQueries: [AllNotifications.Input.Query] { lock.withLock { _allQueries } }
    var unreadQueries: [UnreadNotifications.Input.Query] { lock.withLock { _unreadQueries } }
    var markedRead: [Int64] { lock.withLock { _markedRead } }

    func NotificationController_getNotifications(_ input: AllNotifications.Input) async throws -> AllNotifications.Output {
        lock.withLock { _allQueries.append(input.query) }
        return try all()
    }

    func NotificationController_getUnreadNotifications(_ input: UnreadNotifications.Input) async throws -> UnreadNotifications.Output {
        lock.withLock { _unreadQueries.append(input.query) }
        return try unread()
    }

    func NotificationController_getUnreadCount(_ input: UnreadCount.Input) async throws -> UnreadCount.Output {
        try count()
    }

    func NotificationController_markAsRead(_ input: MarkRead.Input) async throws -> MarkRead.Output {
        lock.withLock { _markedRead.append(input.path.notificationId) }
        return try markRead()
    }

    func NotificationController_markAllAsRead(_ input: MarkAllRead.Input) async throws -> MarkAllRead.Output {
        try markAll()
    }
}

@Suite("Notification service")
struct NotificationServiceTests {

    @Test("A page of every notification is asked for by number and size")
    func allPage() async throws {
        let endpoint = StubNotificationEndpoint()
        endpoint.all = { .ok(.init(body: .any(HTTPBody(#"{"content":[{"id":1},{"id":2}],"number":2,"last":false}"#)))) }

        let page = try await NotificationService(client: endpoint).notifications(page: 2, size: 20, unreadOnly: false)

        #expect(page.items.map(\.id) == [1, 2])
        #expect(page.hasMore)
        #expect(endpoint.allQueries.first?.pageNo == 2)
        #expect(endpoint.allQueries.first?.pageSize == 20)
        #expect(endpoint.unreadQueries.isEmpty)
    }

    @Test("Only the unread ones come from the unread listing")
    func unreadPage() async throws {
        let endpoint = StubNotificationEndpoint()
        _ = try await NotificationService(client: endpoint).notifications(page: 0, size: 20, unreadOnly: true)
        #expect(endpoint.unreadQueries.first?.pageSize == 20)
        #expect(endpoint.allQueries.isEmpty)
    }

    @Test("The unread count is read from the count")
    func unreadCount() async throws {
        let endpoint = StubNotificationEndpoint()
        endpoint.count = { .ok(.init(body: .any(HTTPBody(#"{"count":3}"#)))) }
        #expect(try await NotificationService(client: endpoint).unreadCount() == 3)
    }

    @Test("A negative count is none")
    func negativeCount() async throws {
        let endpoint = StubNotificationEndpoint()
        endpoint.count = { .ok(.init(body: .any(HTTPBody(#"{"count":-2}"#)))) }
        #expect(try await NotificationService(client: endpoint).unreadCount() == 0)
    }

    @Test("Marking one read names it")
    func markRead() async throws {
        let endpoint = StubNotificationEndpoint()
        try await NotificationService(client: endpoint).markAsRead(7710)
        #expect(endpoint.markedRead == [7710])
    }

    @Test("Marking all read says how many there were")
    func markAll() async throws {
        let endpoint = StubNotificationEndpoint()
        endpoint.markAll = { .ok(.init(body: .any(HTTPBody(#"{"markedAsRead":4}"#)))) }
        #expect(try await NotificationService(client: endpoint).markAllAsRead() == 4)
    }

    @Test("A user with no inbox in the organization gets a 403 that says so")
    func noInbox() async {
        let endpoint = StubNotificationEndpoint()
        endpoint.all = { .forbidden(.init(body: .any(HTTPBody("")))) }
        await #expect {
            _ = try await NotificationService(client: endpoint).notifications(page: 0, size: 20, unreadOnly: false)
        } throws: { error in
            let error = error as? APIError
            return error?.status == 403 && error?.errorDescription == NotificationService.noInboxMessage
        }
    }

    @Test("Marking someone else's notification read is a 403")
    func markOthers() async {
        let endpoint = StubNotificationEndpoint()
        endpoint.markRead = { .forbidden(.init(body: .any(HTTPBody("")))) }
        await #expect {
            try await NotificationService(client: endpoint).markAsRead(1)
        } throws: { ($0 as? APIError)?.status == 403 }
    }

    @Test("An undeclared status keeps its number")
    func undocumented() async {
        let endpoint = StubNotificationEndpoint()
        endpoint.count = { .undocumented(statusCode: 401, .init()) }
        await #expect {
            _ = try await NotificationService(client: endpoint).unreadCount()
        } throws: { ($0 as? APIError)?.status == 401 }
    }
}

@Suite("Notification endpoints")
struct NotificationEndpointTests {

    @Test(
        "Each notification operation the app calls is pinned to its mobile path",
        arguments: [
            ("NotificationController_getNotifications", "/api/v1/notifications"),
            ("NotificationController_getUnreadNotifications", "/api/v1/notifications/unread"),
            ("NotificationController_getUnreadCount", "/api/v1/notifications/unread-count"),
            ("NotificationController_markAsRead", "/api/v1/notifications/{notificationId}/read"),
            ("NotificationController_markAllAsRead", "/api/v1/notifications/mark-all-read"),
        ])
    func pinned(operationID: String, path: String) throws {
        #expect(try OpenAPIDocumentFixture.load().path(forOperation: operationID) == path)
    }

    // Through the real client: a renamed query parameter or a path pointed at
    // the web twin changes the URL, and only a test that reads it notices.
    @Test("The unread page is asked for at the mobile path, by page number and size")
    func unreadURL() async throws {
        let transport = RecordingTransport(status: 200, body: #"{"content":[],"last":true}"#)
        let service = NotificationService(client: EchnoClient.make(credentials: StubCredentials(), transport: transport))

        _ = try await service.notifications(page: 1, size: 20, unreadOnly: true)

        let url = try #require(await transport.recordedURL())
        let components = try #require(URLComponents(string: url))
        #expect(components.path == "/api/v1/notifications/unread")
        #expect(
            Set(components.queryItems ?? []) == [
                URLQueryItem(name: "pageNo", value: "1"), URLQueryItem(name: "pageSize", value: "20"),
            ])
    }
}
