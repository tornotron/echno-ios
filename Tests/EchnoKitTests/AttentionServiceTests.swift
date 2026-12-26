import Foundation
import OpenAPIRuntime
import Testing
@testable import EchnoKit
import EchnoAPI

typealias LeaveCount = Operations.LeaveRequestController_getPendingApprovalCount
typealias AttendanceCount = Operations.AttendanceController_getPendingApprovalCount
typealias ExpiringDocuments = Operations.AssetController_readExpiringDocuments

/// Answers the three operations from fixed results, and keeps the expiring
/// documents' queries.
final class StubAttentionEndpoint: AttentionEndpoint, @unchecked Sendable {
    private let lock = NSLock()
    private var _documentQueries: [ExpiringDocuments.Input.Query] = []
    var leave: @Sendable () throws -> LeaveCount.Output = { .ok(.init(body: .any(json(["count": 0])))) }
    var attendance: @Sendable () throws -> AttendanceCount.Output = { .ok(.init(body: .any(json(["count": 0])))) }
    var documents: @Sendable () throws -> ExpiringDocuments.Output = { .ok(.init(body: .any(HTTPBody("[]")))) }

    var documentQueries: [ExpiringDocuments.Input.Query] { lock.withLock { _documentQueries } }

    func LeaveRequestController_getPendingApprovalCount(_ input: LeaveCount.Input) async throws -> LeaveCount.Output {
        try leave()
    }

    func AttendanceController_getPendingApprovalCount(_ input: AttendanceCount.Input) async throws -> AttendanceCount.Output {
        try attendance()
    }

    func AssetController_readExpiringDocuments(_ input: ExpiringDocuments.Input) async throws -> ExpiringDocuments.Output {
        lock.withLock { _documentQueries.append(input.query) }
        return try documents()
    }
}

private func json(_ map: [String: Int64]) -> HTTPBody {
    HTTPBody(try! JSONEncoder().encode(map))
}

@Suite("Attention service")
struct AttentionServiceTests {

    @Test("Pending leave approvals are read from the count")
    func leave() async throws {
        let endpoint = StubAttentionEndpoint()
        endpoint.leave = { .ok(.init(body: .any(json(["count": 3])))) }
        #expect(try await AttentionService(client: endpoint).pendingLeaveApprovals() == 3)
    }

    @Test("Pending attendance approvals are read from the count")
    func attendance() async throws {
        let endpoint = StubAttentionEndpoint()
        endpoint.attendance = { .ok(.init(body: .any(json(["count": 5])))) }
        #expect(try await AttentionService(client: endpoint).pendingAttendanceApprovals() == 5)
    }

    @Test("Expiring documents are counted, whatever fields they carry")
    func documents() async throws {
        // Only the number is shown: a field nobody reads must not fail it.
        let endpoint = StubAttentionEndpoint()
        endpoint.documents = { .ok(.init(body: .any(HTTPBody(#"[{"id":1,"fileName":"Insurance.pdf"},{"id":2,"unexpected":[1,2]},{}]"#)))) }
        #expect(try await AttentionService(client: endpoint).expiringDocuments(withinDays: 7) == 3)
    }

    @Test("The documents are asked for within the given days")
    func documentsWindow() async throws {
        let endpoint = StubAttentionEndpoint()
        _ = try await AttentionService(client: endpoint).expiringDocuments(withinDays: 7)
        #expect(endpoint.documentQueries.first?.withinDays == 7)
    }

    @Test("A user with no queue gets a 403", arguments: [0, 1, 2])
    func forbidden(which: Int) async {
        let endpoint = StubAttentionEndpoint()
        endpoint.leave = { .forbidden(.init(body: .any(HTTPBody("")))) }
        endpoint.attendance = { .forbidden(.init(body: .any(HTTPBody("")))) }
        endpoint.documents = { .forbidden(.init(body: .any(HTTPBody("")))) }
        let service = AttentionService(client: endpoint)
        do {
            switch which {
            case 0: _ = try await service.pendingLeaveApprovals()
            case 1: _ = try await service.pendingAttendanceApprovals()
            default: _ = try await service.expiringDocuments(withinDays: 7)
            }
            Issue.record("Expected a 403")
        } catch {
            #expect((error as? APIError)?.status == 403)
        }
    }

    @Test("An ended session reads as one, though the document does not declare it")
    func unauthorized() async {
        let endpoint = StubAttentionEndpoint()
        endpoint.leave = { .undocumented(statusCode: 401, .init()) }
        await #expect(throws: APIError(message: ResponseFailure.message(for: 401), status: 401)) {
            _ = try await AttentionService(client: endpoint).pendingLeaveApprovals()
        }
    }

    @Test("A count without its field fails")
    func malformedCount() async {
        let endpoint = StubAttentionEndpoint()
        endpoint.attendance = { .ok(.init(body: .any(json(["total": 5])))) }
        await #expect(throws: MappingError.self) {
            _ = try await AttentionService(client: endpoint).pendingAttendanceApprovals()
        }
    }

    @Test("A transport failure is an APIError")
    func transportFailure() async {
        let endpoint = StubAttentionEndpoint()
        endpoint.documents = { throw URLError(.notConnectedToInternet) }
        await #expect(throws: APIError.self) {
            _ = try await AttentionService(client: endpoint).expiringDocuments(withinDays: 7)
        }
    }
}

@Suite("Attention endpoints")
struct AttentionEndpointTests {

    @Test(
        "Each figure comes from its own path",
        arguments: [
            ("LeaveRequestController_getPendingApprovalCount", "/api/v1/leave-requests/pending-approvals/count"),
            ("AttendanceController_getPendingApprovalCount", "/api/v1/attendance/pending-approvals/count"),
            ("AssetController_readExpiringDocuments", "/api/v1/assets/documents/expiring"),
        ])
    func paths(operation: String, path: String) throws {
        let document = try OpenAPIDocumentFixture.load()
        #expect(document.path(forOperation: operation) == path)
    }
}
