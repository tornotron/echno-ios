import Foundation
import Testing
@testable import EchnoKit

// F-02: the session's rules lived in the app target's AuthSession, which no
// test could reach. What a launch decides, what signing in and out do, what an
// expired session leaves behind, and how the tenant follows the selection are
// all tested here now, through fakes that stand in for Keycloak and the
// backend.

@Suite("Session controller")
@MainActor
struct SessionControllerTests {

    // MARK: Restoring a launch

    @Test("A launch with a working session opens signed in")
    func restoresAWorkingSession() async {
        let session = makeSession(auth: FakeAuth(token: .success("token")))
        await session.restore()
        #expect(session.phase == .signedIn)
    }

    @Test("A launch whose session is over opens at sign-in")
    func restoreAfterExpiry() async {
        let session = makeSession(auth: FakeAuth(token: .failure(AuthError.sessionExpired)))
        await session.restore()
        #expect(session.phase == .signedOut)
    }

    @Test("A launch with no network keeps the session")
    func restoreOffline() async {
        // Being offline is not being signed out (audit F-04).
        let session = makeSession(auth: FakeAuth(token: .failure(URLError(.notConnectedToInternet))))
        await session.restore()
        #expect(session.phase == .signedIn)
    }

    // MARK: Signing in

    @Test("Signing in opens the app and clears an old notice")
    func signInSucceeds() async {
        let session = makeSession()
        session.error = "An earlier failure."
        await session.signIn()
        #expect(session.phase == .signedIn)
        #expect(session.error == nil)
    }

    @Test("Dismissing the hosted login is not an error")
    func signInCancelled() async {
        let session = makeSession(auth: FakeAuth(signIn: AuthError.cancelled))
        await session.signIn()
        #expect(session.phase == .signedOut)
        #expect(session.error == nil)
    }

    @Test("A failed sign-in says why")
    func signInFails() async {
        let session = makeSession(auth: FakeAuth(signIn: AuthError.provider("Keycloak is down.")))
        await session.signIn()
        #expect(session.phase == .signedOut)
        #expect(session.error == "Keycloak is down.")
    }

    // MARK: Signing out

    @Test("Signing out ends the remote session and forgets the user and the tenant")
    func signOutTearsDown() async {
        let auth = FakeAuth()
        let tenant = RecordingTenant()
        let session = makeSession(auth: auth, tenant: tenant)
        await session.signIn()
        await fillWorkspace(session, tenant: tenant)

        await session.signOut()

        #expect(await auth.signOutCount == 1)
        #expect(session.users.currentUser == nil)
        #expect(session.organizations.organizations.isEmpty)
        #expect(await tenant.current == nil)
        #expect(session.phase == .signedOut)
    }

    @Test("Signing out finishes on the device even when the remote logout fails")
    func signOutWhenRemoteFails() async {
        // Offline at sign-out must not leave someone signed in on the phone.
        let session = makeSession(auth: FakeAuth(signOut: URLError(.notConnectedToInternet)))
        await session.signIn()
        await fillWorkspace(session)

        await session.signOut()

        #expect(session.users.currentUser == nil)
        #expect(session.phase == .signedOut)
    }

    // MARK: A session that ends on its own

    @Test("An expired session tears down and says so")
    func expiryTearsDown() async {
        let tenant = RecordingTenant()
        let session = makeSession(tenant: tenant)
        await session.signIn()
        await fillWorkspace(session, tenant: tenant)

        await session.handle(.expired)

        #expect(session.phase == .signedOut)
        #expect(session.error == AuthError.sessionExpired.errorDescription)
        #expect(session.users.currentUser == nil)
        #expect(await tenant.current == nil)
    }

    @Test("An expiry at the sign-in screen changes nothing")
    func expiryWhenSignedOut() async {
        let session = makeSession(auth: FakeAuth(token: .failure(AuthError.sessionExpired)))
        await session.restore()

        await session.handle(.expired)

        #expect(session.phase == .signedOut)
        #expect(session.error == nil)
    }

    @Test("An expiry announced by the authenticator reaches the session")
    func expiryFromTheStream() async throws {
        let (events, announce) = AsyncStream<SessionEvent>.makeStream()
        let session = makeSession(events: events)
        await session.signIn()

        announce.yield(.expired)
        for _ in 0..<10_000 where session.phase != .signedOut { await Task.yield() }

        #expect(session.phase == .signedOut)
    }

    // MARK: -

    /// What a signed-in session holds: a profile, memberships and a tenant.
    /// Filled through the stores directly, so the teardown tests do not depend
    /// on how the workspace is loaded.
    private func fillWorkspace(_ session: SessionController, tenant: RecordingTenant? = nil) async {
        await session.users.load()
        await session.organizations.load(forUser: 42, preferring: nil)
        await tenant?.select(organization: 7)
        #expect(session.users.currentUser != nil)
    }

    private func makeSession(
        auth: FakeAuth = FakeAuth(),
        tenant: RecordingTenant = RecordingTenant(),
        user: Result<User, any Error> = .success(.fixture),
        organizations: [Organization] = [.fixture(id: 7)],
        organizationLoader: (any OrganizationLoading)? = nil,
        registration: RecordingRegistration = RecordingRegistration(),
        events: AsyncStream<SessionEvent> = AsyncStream { $0.finish() }
    ) -> SessionController {
        SessionController(
            auth: auth,
            tenant: tenant,
            users: UserStore(loader: StubUsers(result: user)),
            organizations: OrganizationStore(
                loader: organizationLoader ?? ScriptedOrganizations(organizations)
            ),
            registration: registration,
            events: events,
            splash: .zero
        )
    }
}

// MARK: - Fakes

private actor FakeAuth: AuthenticationService {
    private let token: Result<String, any Error>
    private let signInFailure: (any Error)?
    private let signOutFailure: (any Error)?
    private(set) var signOutCount = 0

    init(
        token: Result<String, any Error> = .success("token"),
        signIn: (any Error)? = nil,
        signOut: (any Error)? = nil
    ) {
        self.token = token
        self.signInFailure = signIn
        self.signOutFailure = signOut
    }

    func signIn() async throws -> TokenSet {
        if let signInFailure { throw signInFailure }
        return TokenSet(accessToken: "token", refreshToken: "refresh", expiresAt: .distantFuture)
    }

    func validAccessToken() async throws -> String { try token.get() }

    func accessToken(replacing refused: String) async throws -> String { try token.get() }

    func signOut() async throws {
        signOutCount += 1
        if let signOutFailure { throw signOutFailure }
    }
}

private actor RecordingTenant: TenantSelecting {
    private(set) var current: Int64?
    func select(organization id: Int64?) { current = id }
}

private actor RecordingRegistration: AccountRegistering {
    private(set) var drafts: [RegistrationDraft] = []
    func register(_ draft: RegistrationDraft) { drafts.append(draft) }
}

private struct StubUsers: UserLoading {
    let result: Result<User, any Error>
    func currentUser() async throws -> User { try result.get() }
}

/// Answers each load with the next list, repeating the last one.
private actor ScriptedOrganizations: OrganizationLoading {
    private var lists: [[Organization]]

    init(_ lists: [Organization]...) { self.lists = lists }

    func organizations(forUser id: Int64) -> [Organization] {
        lists.count > 1 ? lists.removeFirst() : lists[0]
    }
}

private extension User {
    static let fixture = User(id: 42, name: "Ravi Kumar", email: "ravi@example.com")
}

private extension Organization {
    static func fixture(id: Int64) -> Organization { Organization(id: id, name: "Organization \(id)") }
}
