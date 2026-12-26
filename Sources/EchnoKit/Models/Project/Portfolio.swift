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

    /// What Home shows for every project.
    public var summary: PortfolioSummary { summary(for: .all) }

    /// What Home shows for `scope`.
    ///
    /// The project count for every project is the organization's total, past
    /// the ones loaded; for one site or project it is the projects in it,
    /// which are always loaded whole.
    public func summary(for scope: PortfolioScope) -> PortfolioSummary {
        PortfolioSummary(
            projects: projects(in: scope),
            projectCount: scope == .all ? totalCount : projects(in: scope).count
        )
    }

    /// The worksites, in the order their first project appears. A project
    /// with no address recorded is at none.
    ///
    /// TODO(echno-backend#1130): a stopgap. The backend has no site, so one is
    /// made here from a normalised address: two spellings of one address are
    /// two sites. Replace with the site record the issue asks for.
    public var sites: [Site] {
        var order: [String] = []
        var atSite: [String: [ProjectSummary]] = [:]
        for project in projects {
            guard let key = project.siteKey else { continue }
            if atSite[key] == nil { order.append(key) }
            atSite[key, default: []].append(project)
        }
        return order.map { Site(key: $0, projects: atSite[$0] ?? []) }
    }

    /// The worksites whose ``Site/name`` contains `search`, ignoring case,
    /// accents and surrounding spaces, in ``sites`` order. A blank search
    /// matches every one.
    ///
    /// TODO(echno-backend#1130): a stopgap. Searches the sites made from the
    /// newest ``pageSize`` projects, so a site only older projects are at
    /// cannot be found. Search the site record the issue asks for instead.
    public func sites(matching search: String) -> [Site] {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return sites }
        return sites.filter { $0.name.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// The projects `scope` covers.
    public func projects(in scope: PortfolioScope) -> [ProjectSummary] {
        switch scope {
        case .all: projects
        case .project(let id): projects.filter { $0.id == id }
        case .site(let key): projects.filter { $0.siteKey == key }
        }
    }

    /// Whether `scope` still names something here. A project can be deleted,
    /// or its address changed, between one load and the next.
    public func contains(_ scope: PortfolioScope) -> Bool {
        scope == .all || !projects(in: scope).isEmpty
    }
}

/// Which part of the portfolio Home's figures cover.
public enum PortfolioScope: Sendable, Hashable, Codable {
    case all
    /// One project, by id.
    case project(Int64)
    /// One worksite, by ``Site/key``.
    case site(String)
}

/// One worksite and the projects at it.
public struct Site: Sendable, Hashable, Identifiable {
    /// The address, city and postal code with case and spacing ironed out.
    public let key: String
    /// The projects at it, in the backend's order.
    public let projects: [ProjectSummary]

    public var id: String { key }

    /// "Plot 14, Marine Drive, Kochi": the address and city as the first
    /// project at it records them.
    public var name: String {
        let first = projects.first
        return [first?.address, first?.city]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

/// The figures Home shows for a ``Portfolio``.
///
/// TODO(echno-backend#1130): a stopgap. Counted here from the newest
/// ``Portfolio/pageSize`` projects, so every figure but the project count is
/// wrong past that. Two rules are decided in the app: what "active" means,
/// and that dropped and cancelled projects are left out of the average
/// progress. They should come from a project stats endpoint.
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

    init(projects: [ProjectSummary], projectCount: Int) {
        self.projectCount = projectCount
        activeCount = projects.count { $0.status.isActive }
        siteCount = Set(projects.compactMap(\.siteKey)).count
        cityCount = Set(projects.compactMap { $0.city.flatMap(Self.normalised) }).count
        teamMemberCount = projects.reduce(0) { $0 + $1.memberCount }
        teamCount = projects.count { $0.memberCount > 0 }
        // Dropped and cancelled projects stopped where they were; their
        // progress says nothing about the work still going.
        let averaged = projects.filter { !$0.status.isAbandoned }
        averagedProjectCount = averaged.count
        averageProgress =
            averaged.isEmpty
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
