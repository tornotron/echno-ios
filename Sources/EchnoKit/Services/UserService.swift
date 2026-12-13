import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Reads the signed-in user.
///
/// ## The convention this file establishes
///
/// - **An `actor`**, so concurrent callers cannot interleave on shared state.
/// - **Takes a narrow endpoint protocol**, never the generated `APIProtocol`,
///   so a test double implements a handful of methods rather than every
///   operation in the document.
/// - **Returns domain types only.** No `Components.Schemas.*` escapes; mapping
///   failures name the DTO and the field.
/// - **Maps transport and status failures onto ``APIError``**, so callers have
///   one error type to switch on.
///
/// ## Why responses are decoded by hand
///
/// The backend declares response content as `*/*` rather than
/// `application/json`. `swift-openapi-generator` cannot produce a typed body
/// from that, so 129 of the 133 generated response bodies are raw
/// `HTTPBody` — including every one here. The schemas themselves are still
/// generated and typed, so the work is to decode the bytes into
/// `Components.Schemas.UserDto` and map from there. Tracked as backend ask #19;
/// when responses are declared `application/json` these decodes collapse into
/// `response.body.json`.
public actor UserService {

    private let client: any UserEndpoint

    package init(client: any UserEndpoint) {
        self.client = client
    }

    /// The signed-in user.
    ///
    /// Calls `GET /api/v1/user/web`, which `TenantFilter` exempts from tenant
    /// scoping. The mobile twin `GET /api/v1/user` is not exempt and answers
    /// 400 for anyone belonging to more than one organization — which is every
    /// bootstrap. See `backend-mobile-api-gaps.md` §2.
    public func currentUser() async throws -> User {
        let output: Operations.UserControllerWeb_getCurrentUser.Output
        do {
            output = try await client.UserControllerWeb_getCurrentUser(.init())
        } catch {
            throw APIError.from(error)
        }

        switch output {
        case .ok(let response):
            return try User(await Self.decode(try response.body.any))

        // Every status the document declares is named, so a status it adds
        // later is a compile error here, not a silent fallthrough.
        case .unauthorized(let response):
            throw await Self.failure.error(401, body: try? response.body.any)
        case .forbidden(let response):
            // The likeliest cause on a fresh Keycloak client: the access token
            // carries no `groups` claim, so the backend can derive no
            // organization membership and refuses. See keycloak-setup.md §4.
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
        case .undocumented(let statusCode, _):
            throw await Self.failure.error(statusCode)
        }
    }

    /// The messages only this operation can give; every other status gets
    /// ``ResponseFailure``'s shared wording.
    private static let failure = ResponseFailure("getCurrentUser", messages: [
        403: "Your account does not have access to this profile.",
        404: "No profile exists for this account.",
    ])

    /// Reads a raw response body — see ``ResponseBody/decode(_:as:)``.
    ///
    /// Kept as a shim so the call sites in this file read unchanged; the
    /// implementation moved out when a second service needed it.
    static func decode<T: Decodable>(
        _ body: HTTPBody,
        as type: T.Type = T.self
    ) async throws -> T {
        try await ResponseBody.decode(body, as: type)
    }
}

// MARK: - Updating a profile
//
// Deliberately not implemented. `PATCH /api/v1/user/web/{id}` takes a
// multipart body, and the document describes it in a way the generator cannot
// model: `Operations.UserControllerWeb_partialUpdateAUser.Input` has no `body` property at all,
// so calling the generated operation would send an empty request and silently
// change nothing.
//
// This is not something the client can work around by encoding more carefully —
// the capability is absent from the generated surface. It needs the backend to
// declare the multipart body so it can be modelled. Tracked as ask #20 in
// `local-docs/backend-mobile-api-gaps.md`.
//
// The store's replace-on-full-Dto rule is exercised directly in the meantime,
// since that discipline is about caching and does not depend on the request
// shape.
