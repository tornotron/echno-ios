import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing
@testable import EchnoKit

// F-01: a session that ended mid-use left the user in the app, with the
// previous user's data on screen and every request failing. These pin the two
// halves the app puts together — the ending is reported as an ending, and the
// teardown forgets everything the session loaded.

private let configuration = KeycloakConfiguration(
    issuer: URL(string: "https://auth.echno.in/realms/echno-realm")!,
    clientID: "echno-ios-client",
    redirectURI: URL(string: "com.tornotron.echno-ios://oauth/callback")!
)

/// Keycloak answering `invalid_grant`: the refresh token is spent or revoked.
private struct RejectingEndpoint: TokenEndpoint {
    func exchange(code: String, verifier: String) async throws -> TokenSet { throw AuthError.sessionExpired }
    func refresh(refreshToken: String) async throws -> TokenSet { throw AuthError.sessionExpired }
    func endSession(refreshToken: String) async throws {}
}

private struct UnusedBrowser: WebAuthenticationPresenting {
    func authenticate(url: URL, callbackScheme: String) async throws -> URL { throw AuthError.cancelled }
}

/// Counts what reaches the network. A request whose session has ended must
/// never get this far: there is no token to send.
private actor CountingTransport: ClientTransport {
    private(set) var sent = 0

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        sent += 1
        return (HTTPResponse(status: .ok), HTTPBody("{}"))
    }
}

/// A server refusing every token: the session was ended elsewhere, though the
/// token on the device has not expired yet.
private actor RefusingTransport: ClientTransport {
    private(set) var sent = 0

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        sent += 1
        return (HTTPResponse(status: .unauthorized), nil)
    }
}

private struct StubUsers: UserLoading {
    func currentUser() async throws -> User { User(id: 42, name: "Ravi Kumar", email: "ravi@echno.in") }
}

private struct StubOrganizations: OrganizationLoading {
    func organizations(forUser id: Int64) async throws -> [Organization] {
        [Organization(id: 7, name: "Tornotron Constructions")]
    }
}

private func expiredTokens() -> TokenSet {
    TokenSet(
        accessToken: "stale",
        refreshToken: "spent",
        idToken: nil,
        expiresAt: Date.now.addingTimeInterval(-60)
    )
}

@Suite("Session expiry", .timeLimit(.minutes(1)))
@MainActor
struct SessionExpiryTests {

    @Test("A rejected refresh during a request is reported as an ended session, and announced")
    func rejectedRefreshDuringRequest() async throws {
        let authenticator = KeycloakAuthenticator(
            configuration: configuration,
            endpoint: RejectingEndpoint(),
            store: EphemeralTokenStore(tokens: expiredTokens()),
            browser: UnusedBrowser()
        )
        var events = authenticator.sessionEvents.makeAsyncIterator()
        let transport = CountingTransport()
        let client = EchnoClient.make(
            credentials: SessionCredentials(authenticator: authenticator),
            transport: transport
        )
        let users = UserStore(loader: UserService(client: client))

        await users.load()

        let error = try #require(users.error as? APIError)
        #expect(error.isSessionExpired)
        #expect(await events.next() == .expired)
        #expect(await transport.sent == 0)
    }

    @Test("A refused token whose renewal is rejected ends the session, and announces it")
    func refusedTokenWithDeadGrant() async throws {
        // F-06 meeting F-01: the server noticed first. The renewal finds the
        // grant dead, so the request reports an ended session rather than a
        // 401 the user could only retry.
        let authenticator = KeycloakAuthenticator(
            configuration: configuration,
            endpoint: RejectingEndpoint(),
            store: EphemeralTokenStore(tokens: TokenSet(
                accessToken: "revoked",
                refreshToken: "spent",
                idToken: nil,
                expiresAt: Date.now.addingTimeInterval(300)
            )),
            browser: UnusedBrowser()
        )
        var events = authenticator.sessionEvents.makeAsyncIterator()
        let transport = RefusingTransport()
        let client = EchnoClient.make(
            credentials: SessionCredentials(authenticator: authenticator),
            transport: transport
        )
        let users = UserStore(loader: UserService(client: client))

        await users.load()

        let error = try #require(users.error as? APIError)
        #expect(error.isSessionExpired)
        #expect(await events.next() == .expired)
        #expect(await transport.sent == 1)
    }

    @Test("Ending a session forgets the user, the memberships and the tenant")
    func teardownForgetsEverything() async throws {
        let users = UserStore(loader: StubUsers())
        let organizations = OrganizationStore(loader: StubOrganizations())
        let credentials = SessionCredentials(authenticator: KeycloakAuthenticator(
            configuration: configuration,
            endpoint: RejectingEndpoint(),
            store: EphemeralTokenStore(),
            browser: UnusedBrowser()
        ))
        await users.load()
        await organizations.load(forUser: 42, preferring: nil)
        let selected = try #require(organizations.selected)
        await credentials.select(organization: selected.id)

        await SessionTeardown(users: users, organizations: organizations, credentials: credentials).run()

        #expect(users.currentUser == nil)
        #expect(organizations.organizations.isEmpty)
        #expect(organizations.selected == nil)
        // The tenant header is a boundary: the next user must not inherit it.
        #expect(await credentials.currentOrganizationID() == nil)
    }
}
