import Foundation

/// Keeps the organization the user last chose, so the next launch opens there
/// and does not ask again. Android keeps it the same way.
///
/// Only a hint. ``OrganizationStore`` checks it against the memberships it has
/// just loaded, so an organization the user has left is never opened.
public protocol LastOrganizationKeeping: Sendable {
    func load() -> Organization.ID?
    func save(_ id: Organization.ID?)
}

/// Keeps it in the app's preferences. An id is not a secret; the tokens stay in
/// the Keychain.
public struct LastOrganizationPreference: LastOrganizationKeeping {

    private static let key = "lastOrganizationID"

    /// The suite's name, not the `UserDefaults`, which is not `Sendable`.
    private let suite: String?

    /// - Parameter suite: A suite of its own for a test; `nil` for the app's.
    public init(suite: String? = nil) { self.suite = suite }

    private var defaults: UserDefaults { suite.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    public func load() -> Organization.ID? { defaults.object(forKey: Self.key) as? Organization.ID }

    public func save(_ id: Organization.ID?) {
        if let id { defaults.set(id, forKey: Self.key) } else { defaults.removeObject(forKey: Self.key) }
    }
}
