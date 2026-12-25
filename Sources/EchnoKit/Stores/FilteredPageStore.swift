import Foundation
import Observation

/// A list the backend serves in pages, narrowed by a filter: the inspection
/// list and the NCR list.
///
/// ``ProjectStore``'s rules with a filter in place of a search: the store owns
/// the data, failures are held in ``error``, and every request that starts
/// over, and ``clear()``, invalidates the one in flight so an older answer
/// cannot land on a newer filter or in another organization.
@Observable
@MainActor
public final class FilteredPageStore<Item: Sendable & Identifiable, Filter: Sendable & Equatable> where Item.ID: Sendable {

    /// Fetches one page for a filter: page number from 0, size, filter.
    public typealias Fetch = @Sendable (Int, Int, Filter) async throws -> Page<Item>

    public private(set) var items: [Item] = []
    public private(set) var hasMore = false
    /// Whether the first page for the current filter has arrived.
    public private(set) var hasLoaded = false
    public private(set) var isLoading = false
    public private(set) var isLoadingMore = false
    /// How many items match the filter, when the backend says.
    public private(set) var totalCount: Int?
    public private(set) var error: (any Error)?
    /// The filter the items were asked for.
    public private(set) var filter: Filter

    private let fetch: Fetch
    private let pageSize: Int
    private let initialFilter: Filter
    private var nextPage = 0
    private var generation = 0

    public init(filter: Filter, pageSize: Int = 20, fetch: @escaping Fetch) {
        self.filter = filter
        self.initialFilter = filter
        self.pageSize = pageSize
        self.fetch = fetch
    }

    /// Loads the first page, unless it has been loaded or is on its way.
    public func load() async {
        guard !hasLoaded, !isLoading else { return }
        await startOver()
    }

    /// Loads the first page again, keeping what is shown until it arrives.
    public func reload() async {
        await startOver()
    }

    /// Narrows the list to `filter`, from the first page. Nothing happens
    /// when it is the filter already applied and loaded.
    public func apply(_ filter: Filter) async {
        guard filter != self.filter || !hasLoaded else { return }
        self.filter = filter
        await startOver()
    }

    /// Loads the page after the last one and adds it to the end.
    public func loadMore() async {
        guard hasLoaded, hasMore, !isLoading, !isLoadingMore else { return }
        let generation = self.generation
        isLoadingMore = true
        error = nil
        let result = await page(nextPage)
        guard generation == self.generation else { return }
        isLoadingMore = false
        switch result {
        case .failure(let error) where ProjectStore.isCancellation(error):
            break
        case .success(let page):
            let shown = Set(items.map(\.id))
            items += page.items.filter { !shown.contains($0.id) }
            hasMore = page.hasMore
            nextPage = page.number + 1
            totalCount = page.totalCount ?? totalCount
        case .failure(let error):
            self.error = error
        }
    }

    /// Puts `item` in place of the one with its id, after a screen changed it,
    /// so the list shows the change without a reload. Does nothing when the
    /// item is not listed.
    public func replace(_ item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
    }

    /// Forgets the items and the filter, and discards any request in flight.
    public func clear() {
        generation &+= 1
        items = []
        hasMore = false
        hasLoaded = false
        isLoading = false
        isLoadingMore = false
        totalCount = nil
        error = nil
        filter = initialFilter
        nextPage = 0
    }

    private func startOver() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        isLoadingMore = false
        error = nil
        let result = await page(0)
        guard generation == self.generation else { return }
        isLoading = false
        switch result {
        case .failure(let error) where ProjectStore.isCancellation(error):
            break
        case .success(let page):
            items = page.items
            hasMore = page.hasMore
            nextPage = page.number + 1
            totalCount = page.totalCount
            hasLoaded = true
        case .failure(let error):
            self.error = error
        }
    }

    private func page(_ number: Int) async -> Result<Page<Item>, any Error> {
        let filter = filter
        do {
            return .success(try await fetch(number, pageSize, filter))
        } catch {
            return .failure(error)
        }
    }
}

extension FilteredPageStore: TenantScopedStore {}

/// The inspection list, for the Inspections screen.
public typealias InspectionListStore = FilteredPageStore<InspectionSummary, InspectionFilter>

/// The NCR list, for the NCRs screen.
public typealias NcrListStore = FilteredPageStore<Ncr, NcrFilter>
