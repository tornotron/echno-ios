import Foundation
import AuthenticationServices
import SwiftUI
import Observation
import EchnoKit
import EchnoAPI

/// The app's session state, and the single place the auth stack is assembled.
///
/// Owns *state*, not presentation: it exposes what happened, and the views
/// decide how to say it. Errors are held rather than thrown so a view can
/// render them without a `do/catch` in the body.
@Observable
@MainActor
final class AuthSession {

    /// The phase lives in ``EchnoKit`` as ``SessionPhase`` rather than here,
    /// because what the root of the app shows for each one is a decision worth
    /// testing and the app target has no test bundle.
    private(set) var phase: SessionPhase = .initial

    /// The last failure worth showing. Cleared when a new attempt starts, and
    /// never set for a cancellation — dismissing the sheet is a decision, not
    /// an error to apologise for. Also says why the user is back at sign-in
    /// when their session ended on its own.
    var error: String?

    /// The signed-in user, for any screen that needs it.
    ///
    /// Owned here because its lifetime is the session's: it is cleared on
    /// sign-out, and a store that outlived the session would show the previous
    /// user behind the next sign-in screen.
    let users: UserStore

    /// The organizations this user belongs to, and which one the app is acting
    /// in. Owned here for the same reason as ``users``: its lifetime is the
    /// session's, and a tenant list that outlived sign-out would offer the
    /// previous user's sites to the next one.
    let organizations: OrganizationStore

    private let authenticator: KeycloakAuthenticator
    private let credentials: SessionCredentials
    private let client: Client

    /// The hosted login, presented from whichever view asks to sign in — see
    /// ``signIn(using:)``.
    private let browser = WebAuthenticationSessionPresenter()

    /// - Parameters:
    ///   - userLoader: Where the profile comes from. `nil`, the app's case,
    ///     loads it from the backend; previews pass a stub — see
    ///     ``preview(user:organizations:)``.
    ///   - organizationLoader: The same, for the memberships.
    init(
        configuration: KeycloakConfiguration = EchnoConfiguration.keycloak,
        server: ServerEnvironment = EchnoConfiguration.server,
        store: any TokenStoring = KeychainTokenStore(),
        userLoader: (any UserLoading)? = nil,
        organizationLoader: (any OrganizationLoading)? = nil
    ) {
        let authenticator = KeycloakAuthenticator(
            configuration: configuration,
            endpoint: URLSessionTokenEndpoint(configuration: configuration),
            store: store,
            browser: self.browser
        )
        self.authenticator = authenticator
        let credentials = SessionCredentials(authenticator: authenticator)
        let client = EchnoClient.make(environment: server, credentials: credentials)
        self.credentials = credentials
        self.client = client
        self.users = UserStore(loader: userLoader ?? UserService(client: client))
        self.organizations = OrganizationStore(
            loader: organizationLoader ?? OrganizationService(client: client)
        )

        // For the app's lifetime: there is one session object and one stream.
        // Weak, so a preview's throwaway session is not kept alive by it.
        let events = authenticator.sessionEvents
        Task { [weak self] in
            for await event in events {
                await self?.handle(event)
            }
        }
    }

    /// Restores a session left by a previous launch.
    ///
    /// Asking for a token is the honest test: a stored set the identity
    /// provider has rejected is not a session, and finding that out now is
    /// better than on the user's first tap.
    ///
    /// Held for ``EchnoKit/SessionPhase/minimumSplash`` at least, as Android
    /// holds its splash. Without that, a launch with no stored session decides
    /// at once and the splash is replaced before it is ever drawn; the check
    /// runs during the hold, so a slow one does not add to it.
    ///
    /// Only a session that is over, or cannot be read, sends the launch to
    /// sign-in. Being offline does not — see
    /// ``EchnoKit/SessionPhase/afterRestoring(failure:)``.
    func restore() async {
        let authenticator = authenticator
        let failure: (any Error)? = await withMinimumDuration(SessionPhase.minimumSplash) {
            do {
                _ = try await authenticator.validAccessToken()
                return nil
            } catch {
                return error
            }
        }
        phase = SessionPhase.afterRestoring(failure: failure)
    }

    /// Whether a launch is still deciding. Read by the root so the splash
    /// stands in for a screen rather than being layered over one.
    var isRestoring: Bool { phase == .restoring }

    /// Signs in through the hosted login, presented over the window of the
    /// view that called — on iPad, the one where Sign In was tapped.
    ///
    /// - Parameter webAuthentication: The calling view's
    ///   `@Environment(\.webAuthenticationSession)`. Lent to the browser for
    ///   this sign-in only, so a later one cannot present from a view that has
    ///   gone.
    func signIn(using webAuthentication: WebAuthenticationSession) async {
        error = nil
        phase = .signingIn
        browser.session = webAuthentication
        defer { browser.session = nil }
        do {
            _ = try await authenticator.signIn()
            phase = .signedIn
        } catch AuthError.cancelled {
            phase = .signedOut
        } catch {
            phase = .signedOut
            self.error = (error as? LocalizedError)?.errorDescription
                ?? "Sign-in could not be completed."
        }
    }

    func signOut() async {
        try? await authenticator.signOut()
        await teardown.run()
        phase = .signedOut
    }

    /// A session that ended on its own: the refresh token was rejected, so
    /// every request from here would fail and no Try Again could help.
    ///
    /// The same teardown as signing out, then the front door with a notice
    /// rather than a screen of failures. The authenticator has already cleared
    /// the tokens; there is no remote session left to end.
    private func handle(_ event: SessionEvent) async {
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

    /// What a session leaves behind, forgotten — see
    /// ``EchnoKit/SessionTeardown``.
    private var teardown: SessionTeardown {
        SessionTeardown(users: users, organizations: organizations, credentials: credentials)
    }

    /// Where a signed-in user stands: still loading, needing to join or choose
    /// an organization, or ready for the app. The decision is
    /// ``EchnoKit/OrganizationGate``'s; this only supplies the profile's half.
    var organizationGate: OrganizationGate {
        organizations.gate(profileFailed: users.currentUser == nil && users.error != nil)
    }

    /// The profile, then the memberships: the memberships endpoint is keyed by
    /// user id, so there is nothing to ask for until the profile has arrived.
    /// Sequential by necessity, not by preference.
    func loadWorkspace() async {
        await users.load()
        await loadOrganizations()
    }

    /// Both again, for Try Again and pull-to-refresh.
    func reloadWorkspace() async {
        await users.reload()
        await reloadOrganizations()
    }

    /// Loads the user's organizations and tells the networking layer which one
    /// to scope requests to.
    ///
    /// Two steps, not one. The store decides *what* is selected; the credential
    /// provider is what actually puts `X-Organization-Id` on a request, and it
    /// is an actor. Keeping the push here means no view has to know that the
    /// tenant header exists.
    ///
    /// A selection that stays `nil` is left alone deliberately — the user
    /// belongs to several organizations and has not chosen. Sending a header
    /// then would pick a tenant on their behalf.
    func loadOrganizations() async {
        guard let user = users.currentUser else { return }
        await organizations.load(forUser: user.id, preferring: user.defaultOrganizationID)
        await syncSelectedOrganization()
    }

    /// Loads the memberships again, for pull-to-refresh.
    ///
    /// ``loadOrganizations()`` does nothing once the list is filled, which is
    /// right for a screen appearing and wrong for someone asking for fresh
    /// data. The selection survives while it is still a membership — see
    /// ``EchnoKit/OrganizationStore/reload(forUser:preferring:)``.
    func reloadOrganizations() async {
        guard let user = users.currentUser else { return }
        await organizations.reload(forUser: user.id, preferring: user.defaultOrganizationID)
        await syncSelectedOrganization()
    }

    /// Acts in `id`, if the user belongs to it.
    func select(organization id: Int64) async {
        organizations.select(id: id)
        await syncSelectedOrganization()
    }

    private func syncSelectedOrganization() async {
        await credentials.select(organization: organizations.selected?.id)
    }

    /// Redeems an invite code and starts acting in the organization it granted.
    ///
    /// The order here is the whole substance of this method, and getting it
    /// wrong produces a join that appears to work and then refuses every
    /// request:
    ///
    /// 1. Redeem. Until this succeeds nothing has happened, so a failure is
    ///    safe for the user to retry with another code.
    /// 2. **Renew the access token.** Membership is granted by adding the user
    ///    to a Keycloak group, and the `ORG_MEMBER_<id>` authority
    ///    `TenantFilter` checks is a claim in the token. The token in hand was
    ///    issued before the join, so it cannot carry the new membership, and
    ///    because it has not expired nothing would otherwise replace it. Every
    ///    request scoped to the new organization would be answered 403 until
    ///    the next genuine expiry.
    /// 3. Adopt and scope. Only now is the credential good for the tenant
    ///    header that adopting sets.
    ///
    /// A renewal that fails is reported separately rather than as a failed
    /// join, because the membership is real by then. Telling the user it failed
    /// would invite them to redeem the code again, which the backend answers
    /// with a 500 for an existing membership (ask #22) — a confusing end to an
    /// operation that actually succeeded.
    ///
    /// - Returns: The organization that was joined.
    /// - Throws: ``APIError`` from redemption, or ``JoinedWithoutRenewal``
    ///   when the join succeeded and the session could not be refreshed — a
    ///   distinct type so the sheet can stop offering the code again.
    func join(using code: InviteCode) async throws -> Organization {
        guard let user = users.currentUser else {
            throw APIError(
                message: "Your profile is still loading. Try again in a moment.",
                status: 0
            )
        }

        let organization = try await InvitationService(client: client)
            .join(using: code, asUser: user.id)

        do {
            _ = try await authenticator.renewAccessToken()
        } catch {
            // Adopted anyway: the membership exists on the server, and a store
            // that denied it would disagree with the next successful load.
            await adopt(organization)
            throw JoinedWithoutRenewal(organization: organization)
        }

        await adopt(organization)
        return organization
    }

    private func adopt(_ organization: Organization) async {
        organizations.adopt(organization)
        await syncSelectedOrganization()
    }

    /// Registers an account, then hands straight to the hosted sign-in — the
    /// same sequence echno-web uses, so a new user is not left at a form
    /// wondering whether it worked.
    func register(_ draft: RegistrationDraft) async throws {
        try await RegistrationService(client: client).register(draft)
    }
}
