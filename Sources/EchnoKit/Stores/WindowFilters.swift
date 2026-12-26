import Foundation

/// The searches and filters of one window.
///
/// On an iPad the app can be in two windows, which share the data but not what
/// each is looking at. The app keeps one of these per window, in the scene's
/// storage, so a window comes back with its own after a relaunch.
public struct WindowFilters: Codable, Hashable, Sendable {

    /// Who and where these were chosen: the user and the organization.
    public private(set) var owner: String

    /// The search in Projects.
    public var projectSearch = ""

    /// The status filter in Projects; `nil` for every project.
    public var projectStatus: ProjectStatus?

    /// Whether Notifications shows only the unread ones.
    public var unreadOnly = false

    /// The project or site Home's figures cover, as chosen. See
    /// ``scope(in:)`` for the one to show.
    public var homeScope = PortfolioScope.all

    public var notificationFilter: NotificationFilter { unreadOnly ? .unread : .all }

    public init(owner: String = "") {
        self.owner = owner
    }

    /// What was stored, if `owner` chose it. Anything else starts afresh: one
    /// organization's search and project must not open inside another.
    public init(stored: String, owner: String) {
        let decoded = try? JSONDecoder().decode(Self.self, from: Data(stored.utf8))
        self = decoded?.owner == owner ? decoded ?? Self(owner: owner) : Self(owner: owner)
    }

    /// The form that is stored.
    public var stored: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// ``homeScope``, or every project when the chosen one is not in
    /// `portfolio`.
    public func scope(in portfolio: Portfolio?) -> PortfolioScope {
        portfolio?.contains(homeScope) == true ? homeScope : .all
    }
}
