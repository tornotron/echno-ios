import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Reads the organization's projects.
///
/// Follows the shape ``UserService`` establishes: an `actor`, a narrow
/// endpoint protocol, domain types out, ``APIError`` for every failure, and
/// every failure status through ``ResponseFailure``. Scoped to the selected
/// organization by `X-Organization-Id`, which the client adds.
public actor ProjectService {

    /// How many projects a page holds unless asked otherwise: a screenful and
    /// a little more, so a list scrolls before it has to ask again.
    public static let defaultPageSize = 30

    private let client: any ProjectEndpoint

    package init(client: any ProjectEndpoint) {
        self.client = client
    }

    /// One page of the organization's projects, newest first.
    ///
    /// - Parameters:
    ///   - page: The page, counting from 0.
    ///   - size: Projects per page. The backend clamps it to 500.
    ///   - search: Matched against the projects by the backend. A blank one is
    ///     not sent: an empty search asks a different question from none.
    /// - Throws: ``APIError``, or ``MappingError`` when a project breaks an
    ///   invariant.
    public func projects(
        page: Int,
        size: Int = ProjectService.defaultPageSize,
        search: String? = nil
    ) async throws -> Page<ProjectSummary> {
        let trimmed = search?.trimmingCharacters(in: .whitespacesAndNewlines)
        let output: Operations.ProjectControllerWeb_readAllProjectSummaries.Output
        do {
            output = try await client.ProjectControllerWeb_readAllProjectSummaries(
                .init(
                    query: .init(
                        pageNo: Int32(clamping: page),
                        pageSize: Int32(clamping: size),
                        search: (trimmed?.isEmpty ?? true) ? nil : trimmed
                    )
                ))
        } catch {
            throw APIError.from(error)
        }

        switch output {
        case .ok(let response):
            let dto = try await ResponseBody.decode(
                try response.body.any,
                as: Components.Schemas.PageProjectSummaryDto.self
            )
            return try Page(dto)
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
        "projects",
        messages: [
            403: "Your account does not have access to this organization's projects."
        ])
}
