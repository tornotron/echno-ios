import Foundation
import OpenAPIRuntime
import EchnoAPI

/// The signed-in user's notification inbox in the selected organization.
///
/// Every operation answers about the caller. Each answers 403 when the user
/// has no employee record in the organization, which is no inbox rather than
/// a failure; ``NotificationInboxStore`` and the bell tell the two apart.
public actor NotificationService {

    /// The page size the inbox asks for, as Android does.
    public static let defaultPageSize = 20

    /// What a 403 on the inbox means, said once for every operation.
    static let noInboxMessage =
        "Notifications go to employees of this organization. Ask your admin to add you as an employee."

    private let client: any NotificationEndpoint

    package init(client: any NotificationEndpoint) {
        self.client = client
    }

    /// One page of the user's notifications, newest first, or only the
    /// unread ones. `page` counts from 0.
    ///
    /// - Throws: ``APIError``, 403 when the user has no inbox here.
    public func notifications(page: Int, size: Int, unreadOnly: Bool) async throws -> Page<InboxNotification> {
        let pageNo = Int32(clamping: page)
        let pageSize = Int32(clamping: size)
        let failure = Self.listFailure
        if unreadOnly {
            let output: Operations.NotificationController_getUnreadNotifications.Output
            do {
                output = try await client.NotificationController_getUnreadNotifications(
                    .init(
                        query: .init(pageNo: pageNo, pageSize: pageSize)
                    ))
            } catch {
                throw APIError.from(error)
            }
            switch output {
            case .ok(let response): return try await Self.page(try response.body.any)
            case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
            case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
            case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
            case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
            case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
            case .code402(let response): throw await failure.error(402, body: try? response.body.any)
            case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
            case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
            // A 401 lands here: the document does not declare it.
            case .undocumented(let statusCode, _): throw await failure.error(statusCode)
            }
        }
        let output: Operations.NotificationController_getNotifications.Output
        do {
            output = try await client.NotificationController_getNotifications(
                .init(
                    query: .init(pageNo: pageNo, pageSize: pageSize)
                ))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let response): return try await Self.page(try response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// How many notifications are unread, for the bell. `{"count": 3}`.
    ///
    /// - Throws: ``APIError``, 403 when the user has no inbox here.
    public func unreadCount() async throws -> Int {
        let output: Operations.NotificationController_getUnreadCount.Output
        do {
            output = try await client.NotificationController_getUnreadCount(.init())
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.countFailure
        switch output {
        case .ok(let response):
            let body = try await ResponseBody.decode(try response.body.any, as: [String: Int64].self)
            return max(0, Int(clamping: body["count"] ?? 0))
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Marks one notification read.
    ///
    /// Answers an acknowledgement (`ApiResponse`), not the notification, so
    /// there is nothing to merge: the caller already shows it read.
    ///
    /// - Throws: ``APIError``, 403 when it is addressed to someone else, 404
    ///   when there is no such notification here.
    public func markAsRead(_ id: Int64) async throws {
        let output: Operations.NotificationController_markAsRead.Output
        do {
            output = try await client.NotificationController_markAsRead(.init(path: .init(notificationId: id)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.markFailure
        switch output {
        case .ok: return
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Marks every unread notification read, and answers how many there
    /// were. `{"markedAsRead": 4}`: a count, not the notifications.
    ///
    /// - Throws: ``APIError``, 403 when the user has no inbox here.
    public func markAllAsRead() async throws -> Int {
        let output: Operations.NotificationController_markAllAsRead.Output
        do {
            output = try await client.NotificationController_markAllAsRead(.init())
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.markAllFailure
        switch output {
        case .ok(let response):
            let body = try await ResponseBody.decode(try response.body.any, as: [String: Int].self)
            return max(0, body["markedAsRead"] ?? 0)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    private static func page(_ body: HTTPBody) async throws -> Page<InboxNotification> {
        Page(try await ResponseBody.decode(body, as: NotificationPageRecord.self))
    }

    // The messages only these operations can give.
    private static let listFailure = ResponseFailure("notifications", messages: [403: noInboxMessage])
    private static let countFailure = ResponseFailure("unread notification count", messages: [403: noInboxMessage])
    private static let markFailure = ResponseFailure(
        "mark notification read",
        messages: [
            403: "This notification is addressed to someone else.",
            404: "This notification no longer exists.",
        ])
    private static let markAllFailure = ResponseFailure("mark all notifications read", messages: [403: noInboxMessage])
}
