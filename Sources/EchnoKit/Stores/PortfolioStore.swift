import Foundation
import Observation

/// The organization's projects as one portfolio, for Home's figures.
///
/// Separate from ``ProjectStore`` on purpose. That store holds the pages and
/// the search the Projects tab is on; Home's figures are about the whole
/// organization, and would otherwise change while someone searched or
/// scrolled the tab. Both read the same ``ProjectService``.
///
/// Tenant-scoped like the projects: the session clears it on sign-out and when
/// the organization changes, and a load running then cannot land afterwards.
@Observable
@MainActor
public final class PortfolioStore {

    /// The portfolio, once loaded.
    public private(set) var portfolio: Portfolio?

    /// True while a load is in flight.
    public private(set) var isLoading = false

    /// The last failure, for a view to present. Cleared when a load starts.
    public private(set) var error: (any Error)?

    private let loader: any ProjectLoading
    private var generation = 0

    public init(loader: any ProjectLoading) {
        self.loader = loader
    }

    /// Loads the portfolio unless it is loaded or on its way. Safe to call
    /// from every view's `.task`.
    public func load() async {
        guard portfolio == nil, !isLoading else { return }
        await fetch()
    }

    /// Loads it again, for pull-to-refresh. What is shown stays until the
    /// answer arrives, and stays if it fails.
    public func reload() async {
        await fetch()
    }

    /// Forgets the portfolio, and discards any load in flight.
    public func clear() {
        generation &+= 1
        portfolio = nil
        isLoading = false
        error = nil
    }

    private func fetch() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        error = nil
        let result: Result<Page<ProjectSummary>, any Error>
        do {
            result = .success(try await loader.projects(page: 0, size: Portfolio.pageSize, search: nil))
        } catch {
            result = .failure(error)
        }
        guard generation == self.generation else { return }
        isLoading = false
        switch result {
        case .failure(let error) where ProjectStore.isCancellation(error):
            // Called off, not failed: keep the figures and say nothing.
            break
        case .success(let page):
            let portfolio = Portfolio(projects: page.items, totalCount: page.totalCount ?? page.items.count)
            self.portfolio = portfolio
        case .failure(let error):
            self.error = error
        }
    }
}

extension PortfolioStore: TenantScopedStore {}
