import Foundation
import Testing
@testable import EchnoKit

// The session's rules lived in the app target's AuthSession, which no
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
        // Being offline is not being signed out.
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

    @Test("A Keychain failure keeps sign-out retryable")
    func signOutFailedLocally() async {
        let session = makeSession(auth: FakeAuth(signOut: AuthError.keychain(-50)))
        await session.signIn()
        await session.signOut()
        #expect(session.phase == .signedIn)
        #expect(session.signOutFailed)
    }

    @Test("Workspace 401 offers sign-in again while a forbidden response does not")
    func workspaceReauthentication() async {
        for status in [401, 403, 500] {
            let session = makeSession(user: .failure(APIError(message: "Rejected", status: status)))
            await session.loadWorkspace()
            #expect(session.unauthorizedLoads == (status == 401 ? [.profile] : []))
        }
    }

    @Test("A load refused again after a retry is noticed, even while the other load stays refused")
    func repeatedRefusalIsNoticed() async {
        // One flag for both loads stayed true through the retry, so the prompt
        // the user had cancelled never came back.
        let loader = RefusedAfterFirstLoad()
        let session = makeSession(userLoader: loader, organizationLoader: loader)
        await session.loadWorkspace()
        await session.reloadWorkspace()
        #expect(session.unauthorizedLoads == [.profile, .organizations])

        var duringRetry: [Set<SessionController.WorkspaceLoad>] = []
        loader.onLoad = { duringRetry.append(session.unauthorizedLoads) }
        await session.reloadWorkspace()

        #expect(duringRetry == [[.organizations], [.profile]])
        #expect(session.unauthorizedLoads == [.profile, .organizations])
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

    // MARK: The workspace and the tenant

    @Test("A single membership is selected and scopes every request")
    func singleMembershipScopes() async {
        let tenant = RecordingTenant()
        let session = makeSession(tenant: tenant, organizations: [.fixture(id: 7)])
        await session.loadWorkspace()
        #expect(session.organizations.selected?.id == 7)
        #expect(await tenant.current == 7)
        #expect(session.organizationGate == .ready)
    }

    @Test("Several memberships and no choice send no tenant")
    func ambiguityLeavesTheTenantUnset() async {
        // Sending a header would pick a tenant on the user's behalf.
        let tenant = RecordingTenant()
        let session = makeSession(tenant: tenant, organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        #expect(await tenant.current == nil)
        #expect(session.organizationGate == .choose)
    }

    @Test("Choosing an organization scopes requests to it")
    func choosingScopes() async {
        let tenant = RecordingTenant()
        let session = makeSession(tenant: tenant, organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 2)
        #expect(await tenant.current == 2)
    }

    @Test("An organization the user does not belong to is never sent")
    func strangerIsNotSent() async {
        let tenant = RecordingTenant()
        let session = makeSession(tenant: tenant, organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 99)
        #expect(await tenant.current == nil)
    }

    @Test("A profile that will not load is a failure at the gate, not an endless wait")
    func profileFailureReachesTheGate() async {
        let session = makeSession(user: .failure(APIError(message: "no", status: 500)))
        await session.loadWorkspace()
        #expect(session.organizationGate == .failed)
    }

    @Test("Check Again finds a membership that has arrived since")
    func reloadFindsANewMembership() async {
        let organizations = ScriptedOrganizations([], [.fixture(id: 7)])
        let tenant = RecordingTenant()
        let session = makeSession(tenant: tenant, organizationLoader: organizations)
        await session.loadWorkspace()
        #expect(session.organizationGate == .join)

        await session.reloadWorkspace()

        #expect(session.organizationGate == .ready)
        #expect(await tenant.current == 7)
    }

    // MARK: Projects

    @Test("Signing out forgets the projects")
    func signOutForgetsProjects() async {
        let session = makeSession()
        await session.loadWorkspace()
        await session.projects.load()

        await session.signOut()

        #expect(session.projects.projects.isEmpty)
    }

    @Test("An expired session forgets the projects")
    func expiryForgetsProjects() async {
        let session = makeSession()
        await session.signIn()
        await session.loadWorkspace()
        await session.projects.load()

        await session.handle(.expired)

        #expect(session.projects.projects.isEmpty)
    }

    @Test("Switching organization forgets the previous one's projects")
    func switchingForgetsProjects() async {
        // One company's projects must never show inside another's.
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        await session.projects.load()
        #expect(!session.projects.projects.isEmpty)

        await session.select(organization: 2)

        #expect(session.projects.projects.isEmpty)
        #expect(!session.projects.hasLoaded)
    }

    @Test("Switching organization forgets the previous one's portfolio")
    func switchingForgetsPortfolio() async {
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        await session.portfolio.load()
        #expect(session.portfolio.portfolio != nil)

        await session.select(organization: 2)

        #expect(session.portfolio.portfolio == nil)
    }

    @Test("Signing out forgets the portfolio")
    func signOutForgetsPortfolio() async {
        let session = makeSession()
        await session.loadWorkspace()
        await session.portfolio.load()

        await session.signOut()

        #expect(session.portfolio.portfolio == nil)
    }

    @Test("Switching organization forgets the previous one's issue counts")
    func switchingForgetsIssueCounts() async throws {
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        await session.portfolio.load()
        let portfolio = try #require(session.portfolio.portfolio)
        await session.issues.load(.all, in: portfolio)
        #expect(session.issues.counts(for: .all) != nil)

        await session.select(organization: 2)

        #expect(session.issues.counts(for: .all) == nil)
    }

    @Test("Signing out forgets the issue counts")
    func signOutForgetsIssueCounts() async throws {
        let session = makeSession()
        await session.loadWorkspace()
        await session.portfolio.load()
        let portfolio = try #require(session.portfolio.portfolio)
        await session.issues.load(.all, in: portfolio)

        await session.signOut()

        #expect(session.issues.counts(for: .all) == nil)
    }

    @Test("Switching organization forgets what waited on the user there")
    func switchingForgetsAttention() async {
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        await session.attention.load()
        #expect(!session.attention.attention.items.isEmpty)

        await session.select(organization: 2)

        #expect(session.attention.attention == Attention())
    }

    @Test("Signing out forgets what waited on the user")
    func signOutForgetsAttention() async {
        let session = makeSession()
        await session.loadWorkspace()
        await session.attention.load()

        await session.signOut()

        #expect(session.attention.attention == Attention())
    }

    @Test("Switching organization forgets the inbox and its unread count")
    func switchingForgetsNotifications() async {
        // One company's notifications must not show inside another's.
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        await session.notifications.load()
        #expect(!session.notifications.notifications.isEmpty)
        #expect(session.unreadNotifications.count == 1)

        await session.select(organization: 2)

        #expect(session.notifications.notifications.isEmpty)
        #expect(session.unreadNotifications.count == nil)
    }

    @Test("Signing out forgets the inbox and its unread count")
    func signOutForgetsNotifications() async {
        let session = makeSession()
        await session.loadWorkspace()
        await session.notifications.load()

        await session.signOut()

        #expect(session.notifications.notifications.isEmpty)
        #expect(session.unreadNotifications.count == nil)
    }

    @Test("Choosing the organization already selected keeps its projects")
    func reselectingKeepsProjects() async {
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        await session.projects.load()

        await session.select(organization: 1)
        await session.reloadWorkspace()

        #expect(!session.projects.projects.isEmpty)
    }

    // MARK: Windows

    @Test("Two windows search on their own")
    func windowsSearchAlone() async {
        let session = makeSession()
        await session.loadWorkspace()
        let left = session.makeProjectList(), right = session.makeProjectList()
        await left.search("tower")
        await right.load()
        #expect(left.query == "tower")
        #expect(right.query.isEmpty)
    }

    @Test("Reading a notification in one window lowers the count in both")
    func windowsShareTheCount() async {
        let session = makeSession()
        await session.loadWorkspace()
        let left = session.makeInbox(), right = session.makeInbox()
        await left.load()
        #expect(right.unread.count == 1)
        await left.markAsRead(1)
        #expect(right.unread.count == 0)
    }

    @Test("Switching organization empties every window's lists, and so does signing out")
    func switchingEmptiesEveryWindow() async {
        let session = makeSession(organizations: [.fixture(id: 1), .fixture(id: 2)])
        await session.loadWorkspace()
        await session.select(organization: 1)
        let list = session.makeProjectList(), inbox = session.makeInbox()
        await list.search("tower")
        await inbox.load()

        await session.select(organization: 2)

        #expect(list.projects.isEmpty && list.query.isEmpty)
        #expect(inbox.notifications.isEmpty)

        await list.load()
        await session.signOut()
        #expect(list.projects.isEmpty)
    }

    @Test("A window's inbox opens on the filter it was left on")
    func inboxRestoresItsFilter() async {
        let session = makeSession()
        let inbox = session.makeInbox()
        inbox.restore(.unread)
        await inbox.load()
        #expect(inbox.filter == .unread)
        inbox.restore(.all)
        #expect(inbox.filter == .unread)
    }

    // MARK: Registering

    @Test("Registering hands the draft to the registration service")
    func registers() async throws {
        let registration = RecordingRegistration()
        let session = makeSession(registration: registration)
        try await session.register(RegistrationDraft(name: "Ravi"))
        #expect(await registration.drafts.map(\.name) == ["Ravi"])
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
        userLoader: (any UserLoading)? = nil,
        organizations: [Organization] = [.fixture(id: 7)],
        organizationLoader: (any OrganizationLoading)? = nil,
        registration: RecordingRegistration = RecordingRegistration(),
        events: AsyncStream<SessionEvent> = AsyncStream { $0.finish() }
    ) -> SessionController {
        SessionController(
            auth: auth,
            tenant: tenant,
            users: UserStore(loader: userLoader ?? StubUsers(result: user)),
            organizations: OrganizationStore(
                loader: organizationLoader ?? ScriptedOrganizations(organizations)
            ),
            projects: ProjectStore(loader: StubProjects()),
            portfolio: PortfolioStore(loader: StubProjects()),
            issues: IssueCountStore(loader: StubIssues()),
            attention: AttentionStore(loader: StubAttention()),
            notifications: NotificationInboxStore(
                loader: StubNotifications(),
                unread: UnreadNotificationStore(loader: StubNotifications())
            ),
            registration: registration,
            events: events,
            splash: .zero
        )
    }
}

// MARK: - Fakes

private struct StubAttention: AttentionLoading {
    func pendingLeaveApprovals() async throws -> Int { 2 }
    func pendingAttendanceApprovals() async throws -> Int { 0 }
    func expiringDocuments(withinDays: Int) async throws -> Int { 1 }
}

private struct StubNotifications: NotificationLoading, UnreadCountLoading {
    func notifications(page: Int, size: Int, unreadOnly: Bool) async throws -> Page<InboxNotification> {
        Page(items: [InboxNotification(id: 1)], number: 0, hasMore: false, totalCount: 1)
    }
    func markAsRead(_ id: Int64) async throws {}
    func markAllAsRead() async throws -> Int { 0 }
    func unreadCount() async throws -> Int { 1 }
}

private struct StubIssues: IssueCountLoading {
    func issueCounts(projectID: Int64?) async throws -> IssueCounts { IssueCounts(open: 2, blocked: 1) }
}

private struct StubProjects: ProjectLoading {
    func projects(page: Int, size: Int, search: String?) async throws -> Page<ProjectSummary> {
        let project = ProjectSummary(
            id: 1, name: "Tower B", status: .open, type: nil, progress: 0,
            memberCount: 0, taskCount: 0, address: nil, city: nil, state: nil
        )
        return Page(items: [project], number: 0, hasMore: false, totalCount: 1)
    }
}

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

/// Loads the profile once, then refuses every load with a 401. The hook runs
/// while a load is in flight.
@MainActor
private final class RefusedAfterFirstLoad: UserLoading, OrganizationLoading {
    var onLoad: () -> Void = {}
    private var hasLoadedUser = false

    func currentUser() async throws -> User {
        onLoad()
        guard hasLoadedUser else {
            hasLoadedUser = true
            return .fixture
        }
        throw APIError(message: "Rejected", status: 401)
    }

    func organizations(forUser id: Int64) async throws -> [Organization] {
        onLoad()
        throw APIError(message: "Rejected", status: 401)
    }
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
