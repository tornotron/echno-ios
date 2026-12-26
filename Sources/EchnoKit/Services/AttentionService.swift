import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Counts what waits on the signed-in user, for Home's Needs Attention.
///
/// Three operations from three modules — leave, attendance, assets — none of
/// which the app has ported yet. Gathered here because Home needs only their
/// counts; each moves to its module's service when that module arrives.
/// Follows ``ProjectService``'s shape otherwise.
public actor AttentionService {

    private let client: any AttentionEndpoint

    package init(client: any AttentionEndpoint) {
        self.client = client
    }

    /// Leave requests waiting on the user's decision.
    ///
    /// - Throws: ``APIError``, 403 when the user has no such queue.
    public func pendingLeaveApprovals() async throws -> Int {
        let output: Operations.LeaveRequestController_getPendingApprovalCount.Output
        do {
            output = try await client.LeaveRequestController_getPendingApprovalCount(.init())
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.leaveFailure
        switch output {
        case .ok(let response):
            return try Attention.pendingCount(
                try await ResponseBody.decode(try response.body.any, as: [String: Int64].self)
            )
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

    /// Attendance records waiting on the user's approval.
    ///
    /// - Throws: ``APIError``, 403 when the user has no such queue.
    public func pendingAttendanceApprovals() async throws -> Int {
        let output: Operations.AttendanceController_getPendingApprovalCount.Output
        do {
            output = try await client.AttendanceController_getPendingApprovalCount(.init())
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.attendanceFailure
        switch output {
        case .ok(let response):
            return try Attention.pendingCount(
                try await ResponseBody.decode(try response.body.any, as: [String: Int64].self)
            )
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

    /// Asset documents that have lapsed, or lapse within `withinDays` days.
    ///
    /// The backend sends the documents themselves, soonest first and at most
    /// 500. Only how many is read: each is decoded as an element and nothing
    /// more, so a field nobody shows cannot fail the count.
    ///
    /// - Throws: ``APIError``, 403 when the user may not read assets.
    ///
    /// TODO(echno-backend#1130): a stopgap. The count should come from an
    /// asset document stats endpoint, which would also lift the 500-row cap.
    public func expiringDocuments(withinDays: Int) async throws -> Int {
        let output: Operations.AssetController_readExpiringDocuments.Output
        do {
            output = try await client.AssetController_readExpiringDocuments(
                .init(
                    query: .init(withinDays: Int32(clamping: withinDays))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.documentsFailure
        switch output {
        case .ok(let response):
            return try await ResponseBody.decode(try response.body.any, as: [Element].self).count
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

    /// One element of a JSON array, read for counting and nothing else.
    private struct Element: Decodable {
        init(from decoder: any Decoder) throws {}
    }

    // The messages only these operations can give.
    private static let leaveFailure = ResponseFailure(
        "pending leave approvals",
        messages: [
            403: "Your account has no leave requests to approve in this organization."
        ])
    private static let attendanceFailure = ResponseFailure(
        "pending attendance approvals",
        messages: [
            403: "Your account has no attendance to approve in this organization."
        ])
    private static let documentsFailure = ResponseFailure(
        "expiring asset documents",
        messages: [
            403: "Your account does not have access to this organization's assets."
        ])
}
