import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Reads how many issues the organization, or one of its projects, has open.
///
/// Follows ``ProjectService``'s shape: an `actor`, a narrow endpoint protocol,
/// domain types out, and every failure status through ``ResponseFailure``.
/// Scoped to the selected organization by `X-Organization-Id`, which the
/// client adds.
public actor IssueService {

    private let client: any IssueEndpoint

    package init(client: any IssueEndpoint) {
        self.client = client
    }

    /// The open and blocked issues in one project, or in the whole
    /// organization when `projectID` is `nil`.
    ///
    /// The whole organization is one request, counted by the backend, so it
    /// covers every project, not only the newest the portfolio holds.
    ///
    /// - Throws: ``APIError``, or ``MappingError`` when the counts are
    ///   incomplete.
    public func issueCounts(projectID: Int64?) async throws -> IssueCounts {
        let output: Operations.IssueControllerWeb_readIssueStats.Output
        do {
            output = try await client.IssueControllerWeb_readIssueStats(
                .init(
                    query: .init(projectId: projectID)
                ))
        } catch {
            throw APIError.from(error)
        }

        switch output {
        case .ok(let response):
            let dto = try await ResponseBody.decode(
                try response.body.any,
                as: Components.Schemas.IssueStatsDto.self
            )
            return try IssueCounts(dto)
        case .forbidden(let response):
            throw await Self.failure.error(403, body: try? response.body.any)
        case .notFound(let response):
            throw await Self.failure.error(404, body: try? response.body.any)
        case .badRequest(let response):
            throw await Self.failure.error(400, body: try? response.body.any)
        case .conflict(let response):
            throw await Self.failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response):
            throw await Self.failure.error(422, body: try? response.body.any)
        case .code402(let response):
            throw await Self.failure.error(402, body: try? response.body.any)
        case .internalServerError(let response):
            throw await Self.failure.error(500, body: try? response.body.any)
        case .badGateway(let response):
            throw await Self.failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _):
            throw await Self.failure.error(statusCode)
        }
    }

    /// The messages only this operation can give.
    private static let failure = ResponseFailure(
        "issue counts",
        messages: [
            403: "Your account does not have access to this organization's issues."
        ])
}
