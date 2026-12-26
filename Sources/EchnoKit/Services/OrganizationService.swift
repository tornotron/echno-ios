import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Reads the organizations the signed-in user belongs to.
///
/// Follows the shape ``UserService`` establishes: an `actor`, a narrow endpoint
/// protocol, domain types out, `APIError` for every failure. Responses are
/// decoded by hand for the same reason — the document declares `*/*`, so the
/// generator emits a raw body.
public actor OrganizationService {

    private let client: any OrganizationEndpoint

    package init(client: any OrganizationEndpoint) {
        self.client = client
    }

    /// Every organization `userID` is a member of.
    ///
    /// This is the multi-org bootstrap: until it answers, the app has no
    /// legitimate value for `X-Organization-Id` and must not invent one.
    ///
    /// - Throws: ``APIError``, with the status preserved so a failure can be
    ///   told apart from an empty membership list.
    public func organizations(forUser userID: Int64) async throws -> [Organization] {
        let output: Operations.UserController_readAllOrganizationsForCurrentUser.Output
        do {
            output = try await client.UserController_readAllOrganizationsForCurrentUser(
                .init(path: .init(userId: userID))
            )
        } catch {
            throw APIError.from(error)
        }

        switch output {
        case .ok(let response):
            let dtos = try await ResponseBody.decode(
                try response.body.any,
                as: [Components.Schemas.OrganizationDto].self
            )
            // Mapped eagerly, so one malformed row fails the call. Skipping it
            // would be kinder to the list and wrong: this list *is* the tenant
            // switcher, and someone shown one organization when they belong to
            // two will act in the wrong tenant believing they had no choice.
            return try dtos.map(Organization.init)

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
        case .internalServerError(let response):
            throw await Self.failure.error(500, body: try? response.body.any)
        case .badGateway(let response):
            throw await Self.failure.error(502, body: try? response.body.any)

        // Generated as `code402`, not `paymentRequired` — the generator names a
        // status it has no vocabulary for by its number. Easy to miss when
        // scanning the Output for a word.
        case .code402(let response):
            throw await Self.failure.error(402, body: try? response.body.any)

        // A 401 lands here: the document does not declare it for this
        // operation, so the generator emits no case. ResponseFailure words it
        // as the session ending, the same as an operation that declares it.
        case .undocumented(let statusCode, _):
            throw await Self.failure.error(statusCode)
        }
    }

    /// The messages only this operation can give; every other status gets
    /// ``ResponseFailure``'s shared wording.
    private static let failure = ResponseFailure(
        "organizations",
        messages: [
            402: "This organization's subscription has lapsed.",
            403: "Your account does not have access to these organizations.",
            409: "Your organization memberships are being changed. Try again.",
        ])
}
