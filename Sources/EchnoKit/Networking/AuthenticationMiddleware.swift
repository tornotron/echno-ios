import Foundation
import HTTPTypes
import OpenAPIRuntime

/// Attaches the caller's identity to every generated request.
///
/// Two headers, both required by the backend on almost every endpoint:
///
/// - `Authorization: Bearer …` — the access token, refreshed first if it has
///   expired. Refresh happens inside the credential provider so it is
///   single-flight; doing it here would fire one refresh per in-flight request
///   and, because Keycloak rotates refresh tokens, lose the session.
/// - `X-Organization-Id` — the active tenant. The backend's `TenantFilter`
///   400s a user who belongs to several organizations and omits it.
///
/// A few endpoints are reachable without a session — registration is the one
/// that matters today. Those are listed in ``unauthenticatedOperations`` and
/// skipped, so the sign-up screen does not have to hold a token it cannot have.
public struct AuthenticationMiddleware: ClientMiddleware {

    /// Operation IDs that must not carry an `Authorization` header.
    ///
    /// Keyed by `operationId` from the OpenAPI document rather than by path, so
    /// a path change on the backend cannot silently start sending a token to an
    /// endpoint that is meant to be anonymous. The backend does rename
    /// operations — `registerUser` became `AuthController_registerUser` — so
    /// each entry is checked against the vendored document by a test.
    public static let unauthenticatedOperations: Set<String> = [
        "AuthController_registerUser"   // POST /api/v1/auth/register — permitAll on the backend
    ]

    private let credentials: any APICredentialProvider

    public init(credentials: any APICredentialProvider) {
        self.credentials = credentials
    }

    public func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        guard !Self.unauthenticatedOperations.contains(operationID) else {
            return try await next(request, body, baseURL)
        }

        // The organization first. Waiting for a token can take a second or more
        // while it is renewed, and a switch in that time must not send a
        // request begun in one organization to the other.
        let organizationID = await credentials.currentOrganizationID()
        let token = try await credentials.accessToken()
        let (response, responseBody) = try await next(
            Self.authorize(request, token: token, organizationID: organizationID), body, baseURL
        )

        // A 401 to a token the device thinks is valid: renew it and try once
        // more. Safe to repeat, because a 401 means the request was not
        // processed — but only with a body that can be sent again. Generated
        // JSON bodies can; a streamed upload cannot, and is left to fail.
        guard response.status == .unauthorized, Self.canResend(body) else {
            return (response, responseBody)
        }

        let renewed: String
        do {
            renewed = try await credentials.accessToken(replacing: token)
        } catch let error as AuthError where error == .sessionExpired {
            // The server noticed first: the session is over. Thrown, so it
            // reaches the caller as an ended session (audit F-01), not a 401.
            throw error
        } catch {
            // Offline, say. The 401 is still the truest answer to give back.
            Log.auth.warning("Could not renew a refused token: \(error.localizedDescription, privacy: .public)")
            return (response, responseBody)
        }

        // Once. A token issued a moment ago and refused too is not stale, and
        // renewing again would loop; the service reports the 401.
        return try await next(
            Self.authorize(request, token: renewed, organizationID: organizationID), body, baseURL
        )
    }

    private static func authorize(_ request: HTTPRequest, token: String, organizationID: Int64?) -> HTTPRequest {
        var request = request
        request.headerFields[.authorization] = "Bearer \(token)"
        if let organizationID {
            request.headerFields[.xOrganizationID] = String(organizationID)
        }
        return request
    }

    private static func canResend(_ body: HTTPBody?) -> Bool {
        guard let body else { return true }
        return body.iterationBehavior == .multiple
    }
}

extension HTTPField.Name {
    /// The tenant selector the backend's `TenantFilter` reads.
    static let xOrganizationID = HTTPField.Name("X-Organization-Id")!
}
