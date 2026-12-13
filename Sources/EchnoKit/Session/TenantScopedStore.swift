import Foundation

/// A store whose data belongs to one organization.
///
/// Cleared when the organization changes, as well as on sign-out: a list from
/// the previous organization must never show inside the next one. The session
/// keeps the list of these, so each store added for a module joins it once
/// rather than every switch remembering every store.
///
/// The user and the memberships are not tenant-scoped: they belong to the
/// account, and stay when the organization changes.
@MainActor
public protocol TenantScopedStore: AnyObject {
    /// Forgets everything, and discards any load in flight.
    func clear()
}

extension ProjectStore: TenantScopedStore {}
