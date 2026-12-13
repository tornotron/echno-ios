import Foundation

/// Chooses which organization requests are scoped to: what puts
/// `X-Organization-Id` on them.
///
/// A protocol so the session's tenant rules can be tested without the real
/// credential provider and its authenticator.
public protocol TenantSelecting: Sendable {
    /// Scopes every request from now on to `id`, or to no organization.
    func select(organization id: Int64?) async
}

extension SessionCredentials: TenantSelecting {}
