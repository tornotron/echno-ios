import Foundation
import Observation

/// What ``ProjectStore`` needs from a service.
public protocol ProjectLoading: Sendable {
    func projects(page: Int, size: Int, search: String?) async throws -> Page<ProjectSummary>
}

extension ProjectService: ProjectLoading {}

/// The organization's projects, for every screen that lists them.
///
/// One list for the whole app: the Projects tab and Home read the same store,
/// which the session owns. It holds what has been loaded so far, page by page,
/// for the current search.
///
/// Follows ``UserStore``'s rules: the store owns the data and a view owns any
/// feedback; failures are held in ``error``; and every write from outside a
/// fetch first invalidates the fetch in flight, so an older answer cannot land
/// on a newer state. That matters most for ``clear()``: the previous
/// organization's projects arriving after a switch would show one company's
/// work inside another's.
@Observable
@MainActor
public final class ProjectStore {

    /// The projects loaded so far, in the backend's order.
    public private(set) var projects: [ProjectSummary] = []

    /// Whether a page after the last one loaded exists.
    public private(set) var hasMore = false

    /// Whether the first page of the current search has arrived. Tells "no
    /// projects" apart from "not asked yet".
    public private(set) var hasLoaded = false

    /// True while the first page, a reload or a search is in flight.
    public private(set) var isLoading = false

    /// True while a further page is in flight.
    public private(set) var isLoadingMore = false

    /// The last failure, for a view to present. Cleared when a request starts.
    public private(set) var error: (any Error)?

    /// The current search; empty for none.
    public private(set) var query = ""

    private let loader: any ProjectLoading
    private let pageSize: Int
    private var nextPage = 0

    /// Bumped by every request that starts over and by ``clear()``, so an
    /// answer to an older one is discarded.
    private var generation = 0

    public init(loader: any ProjectLoading, pageSize: Int = ProjectService.defaultPageSize) {
        self.loader = loader
        self.pageSize = pageSize
    }

    /// A store with nothing in it that reads from the same place, for a
    /// window's own search.
    func emptyCopy() -> ProjectStore {
        ProjectStore(loader: loader, pageSize: pageSize)
    }

    /// Loads the first page, unless it has been loaded or is on its way.
    /// Safe to call from every view's `.task`.
    public func load() async {
        guard !hasLoaded, !isLoading else { return }
        await startOver()
    }

    /// Loads the first page again, for pull-to-refresh. What is shown stays
    /// until the answer arrives, and stays if it fails.
    public func reload() async {
        await startOver()
    }

    /// Searches for `text`, from the first page. Replaces any search running.
    public func search(_ text: String) async {
        query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        await startOver()
    }

    /// Loads the page after the last one loaded and adds it to the end. Does
    /// nothing while another request is running or when nothing follows.
    public func loadMore() async {
        guard hasLoaded, hasMore, !isLoading, !isLoadingMore else { return }
        let generation = self.generation
        isLoadingMore = true
        error = nil
        let result = await fetch(page: nextPage)
        guard generation == self.generation else { return }
        isLoadingMore = false
        switch result {
        case .failure(let error) where Self.isCancellation(error):
            // Called off, not failed: nothing to say, and the next page can
            // simply be asked for again.
            break
        case .success(let page):
            // Pages are cut from a list that can change between requests, so
            // a project already shown can come round again on the next page.
            let shown = Set(projects.map(\.id))
            projects += page.items.filter { !shown.contains($0.id) }
            hasMore = page.hasMore
            nextPage = page.number + 1
        case .failure(let error):
            self.error = error
        }
    }

    /// Forgets the projects and the search, and discards any request in flight.
    /// Called on sign-out and when the organization changes.
    public func clear() {
        generation &+= 1
        projects = []
        hasMore = false
        hasLoaded = false
        isLoading = false
        isLoadingMore = false
        error = nil
        query = ""
        nextPage = 0
    }

    private func startOver() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        isLoadingMore = false
        error = nil
        let result = await fetch(page: 0)
        guard generation == self.generation else { return }
        isLoading = false
        switch result {
        case .failure(let error) where Self.isCancellation(error):
            // Called off, not failed: keep what is shown and say nothing.
            break
        case .success(let page):
            projects = page.items
            hasMore = page.hasMore
            nextPage = page.number + 1
            hasLoaded = true
        case .failure(let error):
            self.error = error
        }
    }

    /// Whether `error` is a request the app called off, such as a
    /// pull-to-refresh SwiftUI ended early. Never shown as a failure.
    static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? APIError)?.isCancelled == true
    }

    private func fetch(page: Int) async -> Result<Page<ProjectSummary>, any Error> {
        let search = query.isEmpty ? nil : query
        do {
            return .success(try await loader.projects(page: page, size: pageSize, search: search))
        } catch {
            return .failure(error)
        }
    }
}
