import Foundation

/// The organization's projects, as Home counts them.
///
/// Loaded whole, newest first, in one request of up to
/// ``Portfolio/pageSize``, rather than read from the Projects tab's paged and
/// searched list: Home's figures are about the organization, and must not
/// change while someone searches or scrolls that tab.
public struct Portfolio: Sendable, Hashable {

    /// The most projects one request carries. The backend clamps a page to
    /// 500; an organization with more is covered by its newest 500, and
    /// ``isPartial`` says so.
    public static let pageSize = 500

    /// The projects loaded, newest first.
    public let projects: [ProjectSummary]

    /// How many projects the organization has on the server.
    public let totalCount: Int

    public init(projects: [ProjectSummary], totalCount: Int) {
        self.projects = projects
        self.totalCount = totalCount
    }

    /// Whether the organization has more projects than were loaded, so the
    /// figures other than the project count cover the newest ones only.
    public var isPartial: Bool { totalCount > projects.count }

    /// What Home shows.
    public var summary: PortfolioSummary { PortfolioSummary(self) }
}

/// The figures Home shows for a ``Portfolio``.
public struct PortfolioSummary: Sendable, Hashable {

    /// Every project the organization has, past the ones loaded.
    public let projectCount: Int

    /// Projects with work under way: open or approved, the ones the project
    /// list tags in blue.
    public let activeCount: Int

    /// Distinct worksites. The backend has no worksite of its own: a project's
    /// street address is its site, and projects at one address, phases of one
    /// development, share it.
    public let siteCount: Int

    /// Distinct cities, whatever their case.
    public let cityCount: Int

    /// The project teams added up. Someone on two teams counts twice: the
    /// backend gives each team's size, not who is on it.
    public let teamMemberCount: Int

    /// How many projects have a team.
    public let teamCount: Int

    /// The plain average of the projects' progress, rounded, from 0 to 100.
    /// `nil` when there is nothing to average, which is not the same as 0.
    public let averageProgress: Int?

    /// How many projects ``averageProgress`` is taken over.
    public let averagedProjectCount: Int

    /// Every project, work under way first, otherwise in the order the backend
    /// sent them.
    public let overview: [ProjectSummary]

    init(_ portfolio: Portfolio) {
        let projects = portfolio.projects
        projectCount = portfolio.totalCount
        activeCount = projects.count { $0.status.isActive }
        siteCount = Set(projects.compactMap(\.siteKey)).count
        cityCount = Set(projects.compactMap { $0.city.flatMap(Self.normalised) }).count
        teamMemberCount = projects.reduce(0) { $0 + $1.memberCount }
        teamCount = projects.count { $0.memberCount > 0 }
        // Dropped and cancelled projects stopped where they were; their
        // progress says nothing about the work still going.
        let averaged = projects.filter { !$0.status.isAbandoned }
        averagedProjectCount = averaged.count
        averageProgress = averaged.isEmpty
            ? nil
            : Int((averaged.reduce(0) { $0 + $1.progress } / Double(averaged.count)).rounded())
        overview = projects.filter { $0.status.isActive } + projects.filter { !$0.status.isActive }
    }

    /// Lowercased, trimmed, inner runs of spaces collapsed; `nil` when blank.
    static func normalised(_ text: String) -> String? {
        let words = text.lowercased().split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}

extension ProjectStatus {
    /// Work under way: open or approved.
    public var isActive: Bool { self == .open || self == .approved }

    /// Stopped without finishing: dropped or cancelled.
    public var isAbandoned: Bool { self == .dropped || self == .cancelled }
}

extension ProjectSummary {
    /// Which worksite the project is at: its address, city and postal code with
    /// case and spacing ironed out. `nil` when no address is recorded.
    var siteKey: String? {
        guard let address = address.flatMap(PortfolioSummary.normalised) else { return nil }
        return [address, city.flatMap(PortfolioSummary.normalised) ?? "", postalCode.flatMap(PortfolioSummary.normalised) ?? ""]
            .joined(separator: "|")
    }
}
