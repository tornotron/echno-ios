import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing
@testable import EchnoKit
import EchnoAPI

/// Records the request it is handed and answers with a canned response, so a
/// middleware can be tested without a backend.
actor RecordingTransport: ClientTransport {
    private(set) var lastRequest: HTTPRequest?
    private(set) var lastBaseURL: URL?
    private let status: Int
    private let body: String

    init(status: Int = 201, body: String = "{}") {
        self.status = status
        self.body = body
    }

    func send(
        _ request: HTTPRequest,
        body requestBody: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        lastRequest = request
        lastBaseURL = baseURL
        return (
            HTTPResponse(
                status: .init(code: status),
                headerFields: [.contentType: "application/json"]
            ),
            HTTPBody(body)
        )
    }

    func recorded() -> HTTPRequest? { lastRequest }

    /// The URL the transport would actually fetch.
    func recordedURL() -> String? {
        guard let base = lastBaseURL, let path = lastRequest?.path else { return nil }
        return base.absoluteString + path
    }
}

struct StubCredentials: APICredentialProvider {
    var token = "test-token"
    var organizationID: Int64? = 42

    func accessToken() async throws -> String { token }
    func accessToken(replacing refused: String) async throws -> String { token }
    func currentOrganizationID() async -> Int64? { organizationID }
}

private struct FailingCredentials: APICredentialProvider {
    func accessToken() async throws -> String {
        throw APIError(message: "Session expired", status: 401)
    }
    func accessToken(replacing refused: String) async throws -> String {
        throw APIError(message: "Session expired", status: 401)
    }
    func currentOrganizationID() async -> Int64? { nil }
}

/// Switches organization while a token is being renewed, as a tap in Switch
/// Workspace does when it lands during the renewal.
private actor SwitchingCredentials: APICredentialProvider {
    private var organizationID: Int64 = 1

    func accessToken() async throws -> String {
        organizationID = 2
        return "test-token"
    }
    func accessToken(replacing refused: String) async throws -> String { "test-token" }
    func currentOrganizationID() async -> Int64? { organizationID }
}

@Suite("Authentication middleware")
struct AuthenticationMiddlewareTests {

    private func send(
        operationID: String,
        credentials: any APICredentialProvider = StubCredentials()
    ) async throws -> HTTPRequest? {
        let transport = RecordingTransport()
        let middleware = AuthenticationMiddleware(credentials: credentials)
        _ = try await middleware.intercept(
            HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/thing"),
            body: nil,
            baseURL: URL(string: "https://backend.echno.in/api/v1")!,
            operationID: operationID
        ) { request, body, url in
            try await transport.send(request, body: body, baseURL: url, operationID: operationID)
        }
        return await transport.recorded()
    }

    @Test("An authenticated operation carries the bearer token and the tenant")
    func attachesCredentials() async throws {
        let request = try #require(await send(operationID: "getEmployeeById"))
        #expect(request.headerFields[.authorization] == "Bearer test-token")
        #expect(request.headerFields[.xOrganizationID] == "42")
    }

    @Test("Registration is exempt — it is permitAll on the backend")
    func skipsUnauthenticatedOperations() async throws {
        // Credentials that would throw if consulted, proving the exemption is
        // checked before the token is requested rather than after.
        let request = try #require(
            await send(operationID: "AuthController_registerUser", credentials: FailingCredentials())
        )
        #expect(request.headerFields[.authorization] == nil)
        #expect(request.headerFields[.xOrganizationID] == nil)
    }

    @Test(
        "Every exempt operation is one the contract still has, at the path that is open to all",
        arguments: [("AuthController_registerUser", "/api/v1/auth/register")]
    )
    func exemptionsMatchTheContract(operationID: String, path: String) throws {
        // The exemption is keyed by operationId, and the backend renames them:
        // its WorkOS work changed `registerUser` to `AuthController_registerUser`.
        // A stale entry fails no other test — the middleware would just start
        // asking for a token the person signing up cannot have, and every
        // registration would fail. Read off the vendored document, so a sync
        // that renames one fails here instead.
        let document = try OpenAPIDocumentFixture.load()
        #expect(AuthenticationMiddleware.unauthenticatedOperations.contains(operationID))
        #expect(document.path(forOperation: operationID) == path)
    }

    @Test("No exemption names an operation the contract does not have")
    func noStaleExemptions() throws {
        let document = try OpenAPIDocumentFixture.load()
        for operationID in AuthenticationMiddleware.unauthenticatedOperations {
            #expect(document.path(forOperation: operationID) != nil, "\(operationID) is not in openapi.json")
        }
    }

    @Test("No tenant header when no organization is selected yet")
    func omitsTenantDuringBootstrap() async throws {
        let credentials = StubCredentials(organizationID: nil)
        let request = try #require(await send(operationID: "UserControllerWeb_getCurrentUser", credentials: credentials))
        #expect(request.headerFields[.authorization] == "Bearer test-token")
        #expect(request.headerFields[.xOrganizationID] == nil)
    }

    @Test("A request is sent to the organization it was begun in")
    func keepsItsOrganization() async throws {
        // Waiting for the token can take a second or more on a poor network.
        // A switch in that time must not redirect a save already made.
        let request = try #require(
            await send(operationID: "NotificationController_markAllAsRead", credentials: SwitchingCredentials())
        )
        #expect(request.headerFields[.xOrganizationID] == "1")
    }

    @Test("A failed refresh surfaces as an auth error, not a silent 401 later")
    func propagatesCredentialFailure() async {
        await #expect(throws: APIError.self) {
            _ = try await send(operationID: "getEmployeeById", credentials: FailingCredentials())
        }
    }
}

/// Answers each request with the next status in a script, and records what it
/// was sent — the token, and the body as it arrived.
private actor ScriptedTransport {
    private var statuses: [Int]
    private(set) var tokens: [String?] = []
    private(set) var bodies: [String?] = []

    init(_ statuses: [Int]) {
        self.statuses = statuses
    }

    func send(_ request: HTTPRequest, body: HTTPBody?) async throws -> (HTTPResponse, HTTPBody?) {
        tokens.append(request.headerFields[.authorization])
        if let body {
            bodies.append(try await String(collecting: body, upTo: 1024))
        } else {
            bodies.append(nil)
        }
        let status = statuses.isEmpty ? 200 : statuses.removeFirst()
        return (HTTPResponse(status: .init(code: status)), HTTPBody("{}"))
    }
}

/// Hands out `test-token`, and on being told it was refused, a renewal from a
/// script — recording which token it was told about.
private actor RenewingCredentials: APICredentialProvider {
    private let renewal: Result<String, any Error>
    private(set) var refusedTokens: [String] = []

    init(renewal: Result<String, any Error> = .success("renewed-token")) {
        self.renewal = renewal
    }

    func accessToken() async throws -> String { "test-token" }

    func accessToken(replacing refused: String) async throws -> String {
        refusedTokens.append(refused)
        return try renewal.get()
    }

    func currentOrganizationID() async -> Int64? { 42 }
}

@Suite("A refused token is renewed once")
struct UnauthorizedRetryTests {

    private struct Outcome {
        let status: Int
        let transport: ScriptedTransport
    }

    private func send(
        answering statuses: [Int],
        credentials: any APICredentialProvider = RenewingCredentials(),
        operationID: String = "UserControllerWeb_getCurrentUser",
        body: HTTPBody? = nil
    ) async throws -> Outcome {
        let transport = ScriptedTransport(statuses)
        let (response, _) = try await AuthenticationMiddleware(credentials: credentials).intercept(
            HTTPRequest(method: .post, scheme: nil, authority: nil, path: "/thing"),
            body: body,
            baseURL: URL(string: "https://backend.echno.in")!,
            operationID: operationID
        ) { request, body, _ in
            try await transport.send(request, body: body)
        }
        return Outcome(status: response.status.code, transport: transport)
    }

    @Test("A 401 is retried once with a renewed token")
    func retriesWithRenewedToken() async throws {
        // F-06: a token the device's clock calls valid can still be refused —
        // a skewed clock, a session ended elsewhere. Nothing renewed it, so
        // every request failed until the cached expiry passed.
        let credentials = RenewingCredentials()
        let outcome = try await send(answering: [401, 200], credentials: credentials)

        #expect(outcome.status == 200)
        #expect(await outcome.transport.tokens == ["Bearer test-token", "Bearer renewed-token"])
        // Told which token was refused, so a renewal another request already
        // made is reused rather than repeated.
        #expect(await credentials.refusedTokens == ["test-token"])
    }

    @Test("The retry carries the same body")
    func replaysBody() async throws {
        let payload = #"{"code":"ABC123"}"#
        let outcome = try await send(answering: [401, 200], body: HTTPBody(payload))
        #expect(await outcome.transport.bodies == [payload, payload])
    }

    @Test("A second 401 is returned rather than retried again")
    func retriesOnlyOnce() async throws {
        // A freshly issued token refused too is not a stale token. Renewing
        // again would loop; the service maps the 401 like any other.
        let credentials = RenewingCredentials()
        let outcome = try await send(answering: [401, 401], credentials: credentials)

        #expect(outcome.status == 401)
        #expect(await outcome.transport.tokens.count == 2)
        #expect(await credentials.refusedTokens.count == 1)
    }

    @Test("A body that can be read only once is not retried")
    func singleUseBodyIsNotRetried() async throws {
        // Replaying it would send an empty body — or fail mid-request.
        let stream = AsyncStream<ArraySlice<UInt8>> { continuation in
            continuation.yield(ArraySlice("upload".utf8))
            continuation.finish()
        }
        let credentials = RenewingCredentials()
        let outcome = try await send(
            answering: [401, 200],
            credentials: credentials,
            body: HTTPBody(stream, length: .unknown)
        )

        #expect(outcome.status == 401)
        #expect(await outcome.transport.tokens.count == 1)
        #expect(await credentials.refusedTokens.isEmpty)
    }

    @Test("A 403 is not retried: the token was accepted, the request was not")
    func forbiddenIsNotRetried() async throws {
        let credentials = RenewingCredentials()
        let outcome = try await send(answering: [403, 200], credentials: credentials)

        #expect(outcome.status == 403)
        #expect(await outcome.transport.tokens.count == 1)
        #expect(await credentials.refusedTokens.isEmpty)
    }

    @Test("An exempt operation is not retried: it sent no token to renew")
    func exemptOperationIsNotRetried() async throws {
        let outcome = try await send(
            answering: [401, 200],
            credentials: FailingCredentials(),
            operationID: "AuthController_registerUser"
        )
        #expect(outcome.status == 401)
        #expect(await outcome.transport.tokens == [nil])
    }

    @Test("A renewal that finds the session ended surfaces as an ended session")
    func endedSessionPropagates() async {
        // So F-01's handling runs: the refusal was the server noticing first.
        await #expect(throws: AuthError.sessionExpired) {
            _ = try await send(
                answering: [401, 200],
                credentials: RenewingCredentials(renewal: .failure(AuthError.sessionExpired))
            )
        }
    }

    @Test("A renewal that fails for a passing reason returns the original 401")
    func transientRenewalFailureKeepsResponse() async throws {
        let outcome = try await send(
            answering: [401, 200],
            credentials: RenewingCredentials(renewal: .failure(URLError(.notConnectedToInternet)))
        )
        #expect(outcome.status == 401)
        #expect(await outcome.transport.tokens.count == 1)
    }
}

@Suite("Generated client wiring")
struct GeneratedClientTests {

    @Test("The register operation exists and is reachable through the client")
    func registerOperationIsGenerated() async throws {
        let transport = RecordingTransport(
            status: 201,
            body: #"{"success":true,"message":"created"}"#
        )
        let client = EchnoClient.make(
            credentials: StubCredentials(),
            transport: transport
        )

        _ = try? await client.AuthController_registerUser(
            .init(
                body: .json(
                    // Parameter order is the generator's: alphabetical, with the
                    // schema's `required` fields non-optional and the rest not.
                    // UserRegistrationDto is one of the 110 schemas that does
                    // declare `required`, which is why these are not all `T?`.
                    .init(
                        acceptTerms: true,
                        dateOfBirth: Date(timeIntervalSince1970: 0),
                        email: "john@company.com",
                        gender: "Male",
                        name: "John Doe",
                        password: "Str0ng!pass",
                        phone: "+911234567890",
                        role: .EMPLOYEE,
                        userName: "john_doe"
                    )
                )
            )
        )

        let request = try #require(await transport.recorded())
        #expect(request.method == .post)
        // The whole URL, not just the suffix — a doubled prefix still ends
        // correctly, which is why the first version of this test missed it.
        #expect(await transport.recordedURL() == "https://backend.echno.in/api/v1/auth/register")
        // The exemption must hold end to end, not only in the middleware test.
        #expect(request.headerFields[.authorization] == nil)
    }

    // The URL a service's own call reaches, through the real client: an
    // operation renamed or a protocol pointed at the wrong twin changes it,
    // and only a test that reads the URL notices.
    @Test("Memberships are read from the mobile operation")
    func membershipsUseMobileOperation() async throws {
        let transport = RecordingTransport(status: 200, body: "[]")
        let service = OrganizationService(client: EchnoClient.make(credentials: StubCredentials(), transport: transport))
        let userID: Int64 = 42

        _ = try? await service.organizations(forUser: userID)

        let request = try #require(await transport.recorded())
        #expect(request.method == .get)
        #expect(await transport.recordedURL() == "https://backend.echno.in/api/v1/user/\(userID)/organizations")
    }
}

@Suite("Server environment")
struct ServerEnvironmentTests {

    @Test("Production points at the live backend's origin")
    func production() {
        #expect(ServerEnvironment.production.baseURL.absoluteString == "https://backend.echno.in")
    }

    @Test("The base URL carries no path of its own")
    func baseURLHasNoPath() {
        // Every path in the document already begins with /api/v1 — the
        // document's own server is a bare origin. A base URL that repeats the
        // prefix produces /api/v1/api/v1/… and the backend answers 500 with
        // "No static resource", which reads as a server fault rather than a
        // client one.
        #expect(ServerEnvironment.production.baseURL.path.isEmpty)
    }

    @Test("A custom environment is used verbatim")
    func custom() {
        // Also an origin — an override that appends /api/v1 doubles the prefix
        // exactly as the production URL used to.
        let local = URL(string: "http://10.0.0.5:8080")!
        #expect(ServerEnvironment.custom(local).baseURL == local)
    }
}

@Suite("Error mapping")
struct ErrorMappingTests {

    @Test("A ClientError is unwrapped to the cause the app can act on")
    func unwrapsClientError() {
        // The generated client wraps everything it throws. Left wrapped, a
        // timeout would present as a generic failure and the UI would offer the
        // wrong recovery.
        let wrapped = ClientError(
            operationID: "getEmployeeById",
            operationInput: "input",
            causeDescription: "timed out",
            underlyingError: URLError(.timedOut)
        )
        #expect(APIError.from(wrapped).isTimeout)
    }

    @Test("An APIError wrapped by the client still passes through intact")
    func unwrapsToAPIError() {
        let original = APIError(message: "Session expired", status: 401)
        let wrapped = ClientError(
            operationID: "getEmployeeById",
            operationInput: "input",
            causeDescription: "auth",
            underlyingError: original
        )
        #expect(APIError.from(wrapped) == original)
    }

    @Test("An unrecognised error still produces a usable APIError")
    func unknownError() {
        struct Odd: Error {}
        let mapped = APIError.from(Odd())
        #expect(mapped.status == 0)
        #expect(!mapped.message.isEmpty)
    }

    @Test("A timeout stays distinguishable from a plain network failure")
    func timeout() {
        let mapped = APIError.from(URLError(.timedOut))
        #expect(mapped.isTimeout)
        #expect(!mapped.isNetworkFailure)
    }

    @Test("Offline maps to a network failure")
    func offline() {
        let mapped = APIError.from(URLError(.notConnectedToInternet))
        #expect(mapped.isNetworkFailure)
        #expect(!mapped.isTimeout)
    }

    @Test("An ended session survives the client's wrapping as a session expiry")
    func sessionExpirySurvivesWrapping() {
        // F-01: it used to fall through to the catch-all as status 0 — a
        // network failure — so nothing could tell it apart from a lost signal.
        let wrapped = ClientError(
            operationID: "getCurrentUser",
            operationInput: "input",
            causeDescription: "auth",
            underlyingError: AuthError.sessionExpired
        )
        let mapped = APIError.from(wrapped)
        #expect(mapped.isSessionExpired)
        #expect(!mapped.isNetworkFailure)
        #expect(mapped.message == AuthError.sessionExpired.errorDescription)
    }

    @Test("A refused request is not mistaken for an ended session")
    func plainUnauthorizedIsNotExpiry() {
        // A 401 from the server may be fixed by a fresh token (F-06); only the
        // authenticator can say the session itself is over.
        #expect(!APIError(message: "Unauthorized", status: 401).isSessionExpired)
    }

    @Test("An APIError passes through unchanged")
    func passthrough() {
        let original = APIError(message: "Nope", status: 403)
        let mapped = APIError.from(original)
        #expect(mapped == original)
        #expect(mapped.isAuthError)
    }
}
