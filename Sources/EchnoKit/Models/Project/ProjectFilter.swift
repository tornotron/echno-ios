import Foundation

/// How many projects have one status: a filter the Projects tab offers.
public struct StatusCount: Sendable, Hashable, Identifiable {
    public let status: ProjectStatus
    public let count: Int

    public init(status: ProjectStatus, count: Int) {
        self.status = status
        self.count = count
    }

    public var id: ProjectStatus { status }
}

extension Portfolio {

    /// Each status that has projects, with how many, in the order statuses are
    /// listed. A status with none is left out, so no filter is offered that
    /// can only come back empty.
    ///
    /// TODO(echno-backend#1130): a stopgap, counted from the newest
    /// ``Portfolio/pageSize`` projects. Read `byStatus` from a project stats
    /// endpoint instead.
    public var statusCounts: [StatusCount] {
        ProjectStatus.allCases.compactMap { status in
            let count = projects.count { $0.status == status }
            return count > 0 ? StatusCount(status: status, count: count) : nil
        }
    }

    /// The projects with `status`, or all of them when it is `nil`, that match
    /// `search`, in the backend's order.
    ///
    /// Filtered here because the backend cannot filter by status: the project
    /// listing takes only a page and a search. Filtering a list that arrives a
    /// page at a time would miss the pages not yet loaded, so this works on
    /// the portfolio, the whole organization in one request.
    ///
    /// The search matches the name, the address or the city, ignoring case,
    /// accents and surrounding spaces. A blank one matches everything.
    ///
    /// TODO(echno-backend#1130): a stopgap. The search, like the filter,
    /// covers only the newest ``Portfolio/pageSize`` projects. Page from the
    /// server, which already searches, once the project listing takes a
    /// `status` filter.
    public func projects(status: ProjectStatus?, search: String) -> [ProjectSummary] {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return projects.filter { project in
            (status == nil || project.status == status)
                && (text.isEmpty
                    || [project.name, project.address, project.city]
                        .compactMap(\.self)
                        .contains { $0.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil })
        }
    }
}
