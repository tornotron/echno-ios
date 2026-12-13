import Foundation
import OpenAPIRuntime
import Testing
@testable import EchnoKit
import EchnoAPI

private typealias Summaries = Operations.ProjectControllerWeb_readAllProjectSummaries

/// Answers the one operation the project service calls, and keeps what it was
/// asked.
final class StubProjectEndpoint: ProjectEndpoint, @unchecked Sendable {
    private let lock = NSLock()
    private var _queries: [Operations.ProjectControllerWeb_readAllProjectSummaries.Input.Query] = []
    let result: @Sendable () throws -> Operations.ProjectControllerWeb_readAllProjectSummaries.Output

    init(result: @escaping @Sendable () throws -> Operations.ProjectControllerWeb_readAllProjectSummaries.Output) {
        self.result = result
    }

    var queries: [Operations.ProjectControllerWeb_readAllProjectSummaries.Input.Query] {
        lock.withLock { _queries }
    }

    func ProjectControllerWeb_readAllProjectSummaries(
        _ input: Operations.ProjectControllerWeb_readAllProjectSummaries.Input
    ) async throws -> Operations.ProjectControllerWeb_readAllProjectSummaries.Output {
        lock.withLock { _queries.append(input.query) }
        return try result()
    }

    /// A page of summaries, encoded as the backend sends it.
    static func page(ids: [Int64], last: Bool = true) -> Operations.ProjectControllerWeb_readAllProjectSummaries.Output {
        let dto = Components.Schemas.PageProjectSummaryDto(
            content: ids.map {
                .init(id: $0, memberCount: 3, progress: 10, projectName: "Project \($0)", status: .open, taskCount: 4)
            },
            last: last,
            number: 0,
            totalElements: Int64(ids.count)
        )
        let data = try! JSONEncoder.echno.encode(dto)
        return .ok(.init(body: .any(HTTPBody(data))))
    }
}

@Suite("Project service")
struct ProjectServiceTests {

    @Test("A page of projects is fetched and mapped into the domain")
    func fetchesAPage() async throws {
        let endpoint = StubProjectEndpoint { StubProjectEndpoint.page(ids: [1, 2], last: false) }
        let page = try await ProjectService(client: endpoint).projects(page: 0)
        #expect(page.items.map(\.id) == [1, 2])
        #expect(page.hasMore)
    }

    @Test("The page, its size and the search are sent")
    func sendsTheQuery() async throws {
        let endpoint = StubProjectEndpoint { StubProjectEndpoint.page(ids: []) }
        _ = try await ProjectService(client: endpoint).projects(page: 2, size: 25, search: "tower")
        let query = try #require(endpoint.queries.first)
        #expect(query.pageNo == 2)
        #expect(query.pageSize == 25)
        #expect(query.search == "tower")
    }

    @Test("A blank search is not sent", arguments: [nil, "", "   "])
    func blankSearchIsOmitted(search: String?) async throws {
        // An empty search parameter would ask the backend to match "", which
        // is a different question from not searching at all.
        let endpoint = StubProjectEndpoint { StubProjectEndpoint.page(ids: []) }
        _ = try await ProjectService(client: endpoint).projects(page: 0, search: search)
        #expect(endpoint.queries.first?.search == nil)
    }

    @Test("A search is sent trimmed")
    func searchIsTrimmed() async throws {
        let endpoint = StubProjectEndpoint { StubProjectEndpoint.page(ids: []) }
        _ = try await ProjectService(client: endpoint).projects(page: 0, search: "  tower  ")
        #expect(endpoint.queries.first?.search == "tower")
    }

    @Test("A refusal says the account cannot see the projects")
    func forbidden() async {
        let endpoint = StubProjectEndpoint { .forbidden(.init(body: .any(HTTPBody("")))) }
        await #expect(throws: APIError(message: "Your account does not have access to this organization's projects.", status: 403)) {
            _ = try await ProjectService(client: endpoint).projects(page: 0)
        }
    }

    @Test("An ended session reads as one, though the document does not declare it")
    func unauthorized() async {
        let endpoint = StubProjectEndpoint { .undocumented(statusCode: 401, .init()) }
        await #expect(throws: APIError(message: ResponseFailure.message(for: 401), status: 401)) {
            _ = try await ProjectService(client: endpoint).projects(page: 0)
        }
    }

    @Test("A server failure gets the shared wording")
    func serverFailure() async {
        let endpoint = StubProjectEndpoint { .internalServerError(.init(body: .any(HTTPBody("")))) }
        await #expect(throws: APIError(message: ResponseFailure.message(for: 500), status: 500)) {
            _ = try await ProjectService(client: endpoint).projects(page: 0)
        }
    }

    @Test("A transport failure is an APIError")
    func transportFailure() async {
        let endpoint = StubProjectEndpoint { throw URLError(.notConnectedToInternet) }
        await #expect(throws: APIError.self) {
            _ = try await ProjectService(client: endpoint).projects(page: 0)
        }
    }
}
