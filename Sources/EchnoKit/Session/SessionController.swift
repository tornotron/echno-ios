import Foundation
import Observation
import EchnoAPI

/// The signed-in session: what a launch decides, signing in and out, a session
/// that ends on its own, and which organization requests are scoped to.
///
/// Owns *state*, not presentation: it says what happened, and the views decide
/// how to say it. Errors are held rather than thrown, so a view can render
/// them without a `do/catch` in its body.
///
/// This used to be the app target's `AuthSession`, which no test could reach,
/// although it held real rules. The app keeps only what needs
/// UIKit or its own bundle: the hosted login's presenter and the build
/// configuration's values, passed to ``make(configuration:server:store:browser:userLoader:organizationLoader:projectLoader:issueLoader:attentionLoader:notificationLoader:inspections:)``.
@Observable
@MainActor
public final class SessionController {

    /// Where the launch stands. What the root of the app shows for each phase
    /// is ``SessionPhase``'s decision.
    public private(set) var phase: SessionPhase = .initial

    /// The last failure worth showing. Cleared when a new attempt starts, and
    /// never set for a cancellation: dismissing the hosted login is a decision,
    /// not an error to apologise for. Also says why the user is back at sign-in
    /// when their session ended on its own.
    public var error: String?

    /// The signed-in user.
    ///
    /// Owned here because its lifetime is the session's. A store that outlived
    /// the session would show the previous user behind the next sign-in screen.
    public let users: UserStore

    /// The organizations this user belongs to, and which one the app is acting
    /// in. Owned here for the same reason as ``users``: a tenant list that
    /// outlived sign-out would offer the previous user's sites to the next one.
    public let organizations: OrganizationStore

    /// The selected organization's projects, for the Projects tab and Home.
    /// Owned here because it belongs to the session and to one organization:
    /// signing out forgets it, and so does switching organization.
    public let projects: ProjectStore

    /// The selected organization's projects as one portfolio, for Home's
    /// figures. Separate from ``projects``, which holds the Projects tab's
    /// pages and search. Cleared with it.
    public let portfolio: PortfolioStore

    /// Open and blocked issues for the part of the portfolio Home shows.
    /// Belongs to one organization, like ``portfolio``, and is cleared with it.
    public let issues: IssueCountStore

    /// What waits on the user in the selected organization, for Home's Needs
    /// Attention. The queues are the user's in one organization, so this is
    /// cleared with the rest.
    public let attention: AttentionStore

    /// The user's notification inbox in the selected organization, for the
    /// Notifications tab. Cleared with the rest.
    public let notifications: NotificationInboxStore

    /// The unread count the inbox keeps current, for Home's bell. The inbox's
    /// own, so what is read there clears the bell at once.
    public var unreadNotifications: UnreadNotificationStore { notifications.unread }

    /// Inspections and NCRs in the selected organization, what the user may
    /// do with them, and the services their screens act through. Cleared with
    /// the rest.
    public let inspections: InspectionModule

    private let auth: any AuthenticationService
    private let tenant: any TenantSelecting
    private let registration: any AccountRegistering
    private let splash: Duration

    /// The organization the tenant-scoped stores hold data for.
    private var scopedOrganization: Int64?

    /// The stores holding the selected organization's data. Each module's
    /// store joins this list, and is cleared on a switch and on sign-out.
    private var tenantScoped: [any TenantScopedStore] {
        [projects, portfolio, issues, attention, notifications, unreadNotifications, inspections]
            + windowStores.compactMap(\.store)
    }

    /// The stores made for single windows. Held weakly: a closed window's go
    /// with it.
    @ObservationIgnored private var windowStores: [WeakStore] = []

    private struct WeakStore {
        weak var store: (any TenantScopedStore)?
    }

    /// - Parameters:
    ///   - events: What the authenticator announces, such as a session that
    ///     has ended. Followed for the controller's lifetime.
    ///   - splash: The shortest a launch may take; see ``restore()``. Tests
    ///     pass `.zero`.
    public init(
        auth: any AuthenticationService,
        tenant: any TenantSelecting,
        users: UserStore,
        organizations: OrganizationStore,
        projects: ProjectStore,
        portfolio: PortfolioStore,
        issues: IssueCountStore,
        attention: AttentionStore,
        notifications: NotificationInboxStore,
        inspections: InspectionModule? = nil,
        registration: any AccountRegistering,
        events: AsyncStream<SessionEvent>,
        splash: Duration = SessionPhase.minimumSplash
    ) {
        self.auth = auth
        self.tenant = tenant
        self.users = users
        self.organizations = organizations
        self.projects = projects
        self.portfolio = portfolio
        self.issues = issues
        self.attention = attention
        self.notifications = notifications
        self.inspections = inspections ?? .unavailable()
        self.registration = registration
        self.splash = splash

        // Weak, so a preview's throwaway session is not kept alive by its own
        // stream.
        Task { [weak self] in
            for await event in events {
                await self?.handle(event)
            }
        }
    }

    /// The session as the app runs it: Keycloak, the Keychain, the backend.
    ///
    /// The one place the auth stack is assembled, so the app target never sees
    /// the generated client.
    ///
    /// - Parameters:
    ///   - browser: Presents the hosted login. The app's needs UIKit, which is
    ///     why it is passed in rather than built here.
    ///   - userLoader: Where the profile comes from. `nil`, the app's case,
    ///     loads it from the backend; previews pass a stub.
    ///   - organizationLoader: The same, for the memberships.
    ///   - projectLoader: The same, for the projects.
    ///   - issueLoader: The same, for the issue counts.
    ///   - attentionLoader: The same, for what waits on the user.
    ///   - notificationLoader: The same, for the inbox and its unread count.
    ///   - inspections: The same, for the inspections module.
    public static func make(
        configuration: KeycloakConfiguration,
        server: ServerEnvironment,
        store: any TokenStoring,
        browser: any WebAuthenticationPresenting,
        userLoader: (any UserLoading)? = nil,
        organizationLoader: (any OrganizationLoading)? = nil,
        projectLoader: (any ProjectLoading)? = nil,
        issueLoader: (any IssueCountLoading)? = nil,
        attentionLoader: (any AttentionLoading)? = nil,
        notificationLoader: (any NotificationLoading & UnreadCountLoading)? = nil,
        inspections: InspectionModule? = nil
    ) -> SessionController {
        let authenticator = KeycloakAuthenticator(
            configuration: configuration,
            endpoint: URLSessionTokenEndpoint(configuration: configuration),
            store: store,
            browser: browser
        )
        let credentials = SessionCredentials(authenticator: authenticator)
        let client = EchnoClient.make(environment: server, credentials: credentials)
        let projectLoader = projectLoader ?? ProjectService(client: client)
        let notificationLoader = notificationLoader ?? NotificationService(client: client)
        return SessionController(
            auth: authenticator,
            tenant: credentials,
            users: UserStore(loader: userLoader ?? UserService(client: client)),
            organizations: OrganizationStore(
                loader: organizationLoader ?? OrganizationService(client: client),
                // A preview brings its own loader, and keeps nothing.
                last: organizationLoader == nil ? LastOrganizationPreference() : nil
            ),
            projects: ProjectStore(loader: projectLoader),
            portfolio: PortfolioStore(loader: projectLoader),
            issues: IssueCountStore(loader: issueLoader ?? IssueService(client: client)),
            attention: AttentionStore(loader: attentionLoader ?? AttentionService(client: client)),
            notifications: NotificationInboxStore(
                loader: notificationLoader,
                unread: UnreadNotificationStore(loader: notificationLoader)
            ),
            inspections: inspections
                ?? InspectionModule(
                    work: InspectionService(client: client),
                    ncrWork: NcrService(client: client),
                    people: AccessService(client: client)
                ),
            registration: RegistrationService(client: client),
            events: authenticator.sessionEvents
        )
    }

    // MARK: Launch

    /// Restores a session left by a previous launch.
    ///
    /// Asking for a token is the honest test: a stored set the identity
    /// provider has rejected is not a session, and finding that out now is
    /// better than on the user's first tap.
    ///
    /// Held for `splash` at least, as Android holds its splash. Without that, a
    /// launch with no stored session decides at once and the splash is replaced
    /// before it is ever drawn. The check runs during the hold, so a slow one
    /// does not add to it.
    ///
    /// Only a session that is over, or cannot be read, sends the launch to
    /// sign-in. Being offline does not; see
    /// ``SessionPhase/afterRestoring(failure:)``.
    public func restore() async {
        let auth = auth
        let failure: (any Error)? = await withMinimumDuration(splash) {
            do {
                _ = try await auth.validAccessToken()
                return nil
            } catch {
                return error
            }
        }
        phase = SessionPhase.afterRestoring(failure: failure)
    }

    /// Whether a launch is still deciding. Read by the root, so the splash
    /// stands in for a screen rather than being layered over one.
    public var isRestoring: Bool { phase == .restoring }

    // MARK: Signing in and out

    /// Signs in through the hosted login.
    ///
    /// The app wraps this to lend the presenter the calling view's
    /// `WebAuthenticationSession`, which only a view has.
    public func signIn() async {
        error = nil
        phase = .signingIn
        do {
            _ = try await auth.signIn()
            phase = .signedIn
        } catch AuthError.cancelled {
            phase = .signedOut
        } catch {
            phase = .signedOut
            self.error =
                (error as? LocalizedError)?.errorDescription
                ?? "Sign-in could not be completed."
        }
    }

    /// Whether the last sign-out could not remove the session from the
    /// Keychain, which leaves the user signed in. The view offers to try again.
    ///
    /// Cleared when the next sign-out starts, and by the view when its alert is
    /// dismissed.
    public var signOutFailed = false
    private var signingOut = false

    /// Signs out, clearing the device before attempting the remote logout.
    ///
    /// The remote logout may fail, offline for instance. The device is cleared
    /// anyway: someone who signed out must not still be signed in on the phone.
    /// Only a Keychain failure stops it; see ``signOutFailed``.
    public func signOut() async {
        guard !signingOut else { return }
        signingOut = true
        defer { signingOut = false }
        signOutFailed = false
        do {
            try await auth.signOut()
        } catch is URLError {
            // A guard: KeycloakAuthenticator handles a failed remote logout
            // itself, but the protocol lets another service throw it. Being
            // offline must not keep anyone signed in on the phone.
        } catch {
            signOutFailed = true
            return
        }
        await teardown.run()
        phase = .signedOut
    }

    /// A session that ended on its own: the refresh token was rejected, so
    /// every request from here would fail and no Try Again could help.
    ///
    /// The same teardown as signing out, then the front door with a notice
    /// rather than a screen of failures. The authenticator has already cleared
    /// the tokens; there is no remote session left to end.
    func handle(_ event: SessionEvent) async {
        switch event {
        case .expired:
            guard phase.endsOnSessionExpiry else { return }
            await teardown.run()
            // Checked again: a sign-out tapped during the teardown has already
            // put the user at the front door, and needs no notice.
            guard phase.endsOnSessionExpiry else { return }
            error = AuthError.sessionExpired.errorDescription
            phase = .signedOut
        }
    }

    /// The two loads a workspace is made of.
    public enum WorkspaceLoad: Sendable {
        case profile, organizations
    }

    /// The workspace loads whose last attempt the backend refused with a 401.
    ///
    /// A 401 can survive renewal even when Keycloak still accepts the grant.
    /// The view then offers to sign in again, and the credentials are kept
    /// until the user agrees, since the refusal may be temporary.
    ///
    /// Each load on its own, not one flag for both: a load leaves the set when
    /// it starts and returns when it is refused again. With both refused, a
    /// single flag would stay true through a retry and nobody would notice.
    public var unauthorizedLoads: Set<WorkspaceLoad> {
        var loads: Set<WorkspaceLoad> = []
        if (users.error as? APIError)?.status == 401 { loads.insert(.profile) }
        if (organizations.error as? APIError)?.status == 401 { loads.insert(.organizations) }
        return loads
    }

    /// What a session leaves behind, forgotten; see ``SessionTeardown``.
    private var teardown: SessionTeardown {
        SessionTeardown(
            users: users,
            organizations: organizations,
            tenant: tenant,
            tenantScoped: tenantScoped
        )
    }

    // MARK: The workspace

    /// Where a signed-in user stands: still loading, needing to join or choose
    /// an organization, or ready for the app. The decision is
    /// ``OrganizationGate``'s; this only supplies the profile's half.
    public var organizationGate: OrganizationGate {
        organizations.gate(profileFailed: users.currentUser == nil && users.error != nil)
    }

    /// The profile, then the memberships. The memberships endpoint is keyed by
    /// user id, so there is nothing to ask for until the profile has arrived:
    /// sequential by necessity, not by preference.
    public func loadWorkspace() async {
        await users.load()
        await loadOrganizations()
    }

    /// Both again, for Try Again, Check Again and pull-to-refresh.
    public func reloadWorkspace() async {
        await users.reload()
        await reloadOrganizations()
    }

    /// Loads the memberships and scopes requests to the one selected.
    ///
    /// Two steps, not one. The store decides *what* is selected; the tenant is
    /// what actually puts `X-Organization-Id` on a request. Keeping the push
    /// here means no view has to know the header exists.
    ///
    /// A selection that stays `nil` is left alone deliberately: the user
    /// belongs to several organizations and has not chosen. Sending a header
    /// then would pick a tenant on their behalf.
    public func loadOrganizations() async {
        guard let user = users.currentUser else { return }
        await organizations.load(forUser: user.id, preferring: user.defaultOrganizationID)
        await syncTenant()
    }

    /// Loads the memberships again, for pull-to-refresh.
    ///
    /// ``loadOrganizations()`` does nothing once the list is filled, which is
    /// right for a screen appearing and wrong for someone asking for fresh
    /// data. The selection survives while it is still a membership; see
    /// ``OrganizationStore/reload(forUser:preferring:)``.
    public func reloadOrganizations() async {
        guard let user = users.currentUser else { return }
        await organizations.reload(forUser: user.id, preferring: user.defaultOrganizationID)
        await syncTenant()
    }

    /// Acts in `id`, if the user belongs to it.
    public func select(organization id: Int64) async {
        organizations.select(id: id)
        await syncTenant()
    }

    /// Scopes requests to the selected organization. When that is a different
    /// organization, first forgets what the tenant-scoped stores hold for the
    /// previous one, and discards their loads in flight, so its data cannot
    /// show in the new one's screens or land in them afterwards.
    private func syncTenant() async {
        let selected = organizations.selected?.id
        if selected != scopedOrganization {
            for store in tenantScoped { store.clear() }
            scopedOrganization = selected
        }
        await tenant.select(organization: selected)
    }

    // MARK: Windows

    /// A project list for one window, with its own search. Cleared on a switch
    /// and on sign-out like the rest.
    public func makeProjectList() -> ProjectStore {
        track(projects.emptyCopy())
    }

    /// An inbox for one window, with its own filter. All of them keep the one
    /// unread count.
    public func makeInbox() -> NotificationInboxStore {
        track(notifications.emptyCopy())
    }

    private func track<Store: TenantScopedStore>(_ store: Store) -> Store {
        windowStores.removeAll { $0.store == nil }
        windowStores.append(WeakStore(store: store))
        return store
    }

    // MARK: Registering

    /// Registers an account. The screen then hands straight to the hosted
    /// sign-in, the same sequence echno-web uses, so a new user is not left at
    /// a form wondering whether it worked.
    ///
    /// - Throws: ``RegistrationError``.
    public func register(_ draft: RegistrationDraft) async throws {
        try await registration.register(draft)
    }
}
