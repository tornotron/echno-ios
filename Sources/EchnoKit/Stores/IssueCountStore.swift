import Foundation
import Observation

/// Where ``IssueCountStore`` gets its counts. ``IssueService`` in the app; a
/// stub in tests and previews.
public protocol IssueCountLoading: Sendable {
    func issueCounts(projectID: Int64?) async throws -> IssueCounts
}

extension IssueService: IssueCountLoading {}

/// Open and blocked issues for the part of the portfolio Home is showing.
///
/// Counted per ``PortfolioScope``, and each kept once counted, so going back
/// to a project or site already seen shows its figure at once:
///
/// - **All projects** is the organization's count, one request. The backend
///   counts it, so it covers every project, not only the newest the
///   portfolio holds.
/// - **One project** is that project's count.
/// - **One site** is its projects' counts added up, asked for together. The
///   backend counts by project only. If any of them fails the site has no
///   figure: part of a site's issues would look better than the site is.
///
/// TODO(echno-backend#1130): a stopgap. Ask for a site's count in one request,
/// by `siteId`, once sites are a record and the stats take that filter.
///
/// Tenant-scoped like the portfolio: the session clears it on sign-out and
/// when the organization changes, and a load running then cannot land
/// afterwards.
@Observable
@MainActor
public final class IssueCountStore {

    /// The last failure, for a view to present. Cleared when a load starts.
    public private(set) var error: (any Error)?

    /// True while any count is on its way.
    public var isLoading: Bool { !inFlight.isEmpty }

    private let loader: any IssueCountLoading
    private var counted: [PortfolioScope: IssueCounts] = [:]
    /// How many loads of each scope are running: a reload can overlap a load.
    private var inFlight: [PortfolioScope: Int] = [:]
    private var generation = 0

    public init(loader: any IssueCountLoading) {
        self.loader = loader
    }

    /// The counts for `scope`, once loaded.
    public func counts(for scope: PortfolioScope) -> IssueCounts? {
        counted[scope]
    }

    /// Counts `scope` unless it is counted or on its way. Safe to call each
    /// time the scope changes.
    ///
    /// - Parameter portfolio: Where a site's projects are found.
    public func load(_ scope: PortfolioScope, in portfolio: Portfolio) async {
        guard counted[scope] == nil, inFlight[scope] == nil else { return }
        await fetch(scope, in: portfolio)
    }

    /// Counts `scope` again, for pull-to-refresh, and forgets every other
    /// scope so each is counted afresh when next shown. The figure shown
    /// stays until the answer arrives, and stays if it fails.
    public func reload(_ scope: PortfolioScope, in portfolio: Portfolio) async {
        counted = counted.filter { $0.key == scope }
        await fetch(scope, in: portfolio)
    }

    /// Forgets every count, and discards any load in flight.
    public func clear() {
        generation &+= 1
        counted = [:]
        inFlight = [:]
        error = nil
    }

    private func fetch(_ scope: PortfolioScope, in portfolio: Portfolio) async {
        let generation = self.generation
        inFlight[scope, default: 0] += 1
        error = nil

        let projectIDs: [Int64?] =
            switch scope {
            case .all: [nil]
            case .project(let id): [id]
            case .site: portfolio.projects(in: scope).map(\.id)
            }
        let result: Result<IssueCounts, any Error>
        do {
            result = .success(try await Self.total(of: projectIDs, from: loader))
        } catch {
            result = .failure(error)
        }

        guard generation == self.generation else { return }
        if let running = inFlight[scope], running > 1 {
            inFlight[scope] = running - 1
        } else {
            inFlight[scope] = nil
        }
        switch result {
        case .failure(let error) where ProjectStore.isCancellation(error):
            // Called off, not failed: keep the figure and say nothing.
            break
        case .success(let counts):
            counted[scope] = counts
        case .failure(let error):
            self.error = error
        }
    }

    /// The counts of `projectIDs` added up, asked for together. Off the main
    /// actor, where the task group's children run.
    private nonisolated static func total(
        of projectIDs: [Int64?],
        from loader: any IssueCountLoading
    ) async throws -> IssueCounts {
        try await withThrowingTaskGroup(of: IssueCounts.self) { group in
            for projectID in projectIDs {
                group.addTask { try await loader.issueCounts(projectID: projectID) }
            }
            var total = IssueCounts.none
            for try await counts in group { total = total + counts }
            return total
        }
    }
}

extension IssueCountStore: TenantScopedStore {}
