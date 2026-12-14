import Foundation
import OpenAPIRuntime
import Testing
@testable import EchnoKit
import EchnoAPI

typealias IssueStats = Operations.IssueControllerWeb_readIssueStats

/// Answers the one operation the issue service calls, and keeps what it was
/// asked.
final class StubIssueEndpoint: IssueEndpoint, @unchecked Sendable {
    private let lock = NSLock()
    private var _queries: [IssueStats.Input.Query] = []
    let result: @Sendable () throws -> IssueStats.Output

    init(result: @escaping @Sendable () throws -> IssueStats.Output) {
        self.result = result
    }

    var queries: [IssueStats.Input.Query] {
        lock.withLock { _queries }
    }

    func IssueControllerWeb_readIssueStats(_ input: IssueStats.Input) async throws -> IssueStats.Output {
        lock.withLock { _queries.append(input.query) }
        return try result()
    }

    /// Counts per status, encoded as the backend sends them.
    static func stats(_ byStatus: [String: Int64]) -> IssueStats.Output {
        let dto = Components.Schemas.IssueStatsDto(
            byStatus: .init(additionalProperties: byStatus),
            total: byStatus.values.reduce(0, +)
        )
        let data = try! JSONEncoder.echno.encode(dto)
        return .ok(.init(body: .any(HTTPBody(data))))
    }
}

@Suite("Issue service")
struct IssueServiceTests {

    @Test("The counts are fetched and mapped into the domain")
    func fetchesCounts() async throws {
        let endpoint = StubIssueEndpoint { StubIssueEndpoint.stats(["open": 2, "blocked": 1, "closed": 4]) }
        let counts = try await IssueService(client: endpoint).issueCounts(projectID: nil)
        #expect(counts == IssueCounts(open: 3, blocked: 1))
    }

    @Test("One project's counts ask for that project", arguments: [Int64(7), nil])
    func sendsTheProject(projectID: Int64?) async throws {
        let endpoint = StubIssueEndpoint { StubIssueEndpoint.stats([:]) }
        _ = try await IssueService(client: endpoint).issueCounts(projectID: projectID)
        #expect(endpoint.queries.first?.projectId == projectID)
    }

    @Test("Nothing narrows the counts but the project")
    func noOtherFilters() async throws {
        let endpoint = StubIssueEndpoint { StubIssueEndpoint.stats([:]) }
        _ = try await IssueService(client: endpoint).issueCounts(projectID: 7)
        let query = try #require(endpoint.queries.first)
        #expect(query.search == nil)
        #expect(query._type == nil)
    }

    @Test("A refusal says the account cannot see the issues")
    func forbidden() async {
        let endpoint = StubIssueEndpoint { .forbidden(.init(body: .any(HTTPBody("")))) }
        await #expect(throws: APIError(message: "Your account does not have access to this organization's issues.", status: 403)) {
            _ = try await IssueService(client: endpoint).issueCounts(projectID: nil)
        }
    }

    @Test("An ended session reads as one, though the document does not declare it")
    func unauthorized() async {
        let endpoint = StubIssueEndpoint { .undocumented(statusCode: 401, .init()) }
        await #expect(throws: APIError(message: ResponseFailure.message(for: 401), status: 401)) {
            _ = try await IssueService(client: endpoint).issueCounts(projectID: nil)
        }
    }

    @Test("A server failure gets the shared wording")
    func serverFailure() async {
        let endpoint = StubIssueEndpoint { .internalServerError(.init(body: .any(HTTPBody("")))) }
        await #expect(throws: APIError(message: ResponseFailure.message(for: 500), status: 500)) {
            _ = try await IssueService(client: endpoint).issueCounts(projectID: nil)
        }
    }

    @Test("A transport failure is an APIError")
    func transportFailure() async {
        let endpoint = StubIssueEndpoint { throw URLError(.notConnectedToInternet) }
        await #expect(throws: APIError.self) {
            _ = try await IssueService(client: endpoint).issueCounts(projectID: nil)
        }
    }
}
