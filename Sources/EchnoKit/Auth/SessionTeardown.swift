import Foundation

/// Forgets everything a session loaded.
///
/// Shared by signing out and by a session that ends on its own, so the two
/// cannot drift apart: one that forgot the tenant would send the previous
/// user's `X-Organization-Id` with the next user's token, and one that left
/// the stores filled would show the previous user's name behind the sign-in
/// screen.
@MainActor
public struct SessionTeardown {

    private let users: UserStore
    private let organizations: OrganizationStore
    private let credentials: SessionCredentials

    public init(users: UserStore, organizations: OrganizationStore, credentials: SessionCredentials) {
        self.users = users
        self.organizations = organizations
        self.credentials = credentials
    }

    /// The tenant first, so no request that starts while the stores are being
    /// cleared can still be scoped to the old organization.
    public func run() async {
        await credentials.select(organization: nil)
        users.clear()
        organizations.clear()
    }
}
