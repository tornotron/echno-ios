import Foundation
import Observation

/// What ``NotificationInboxStore`` needs from a service.
public protocol NotificationLoading: Sendable {
    func notifications(page: Int, size: Int, unreadOnly: Bool) async throws -> Page<InboxNotification>
    func markAsRead(_ id: Int64) async throws
    func markAllAsRead() async throws -> Int
}

extension NotificationService: NotificationLoading {}

/// Which notifications the inbox shows.
public enum NotificationFilter: Sendable, Hashable, CaseIterable {
    case all, unread

    public var title: String {
        switch self {
        case .all: "All"
        case .unread: "Unread"
        }
    }
}

/// The signed-in user's inbox, for the Notifications tab: a page at a time,
/// All or only Unread, as Android's `NotificationListViewModel` has it.
///
/// - **Marking one read** shows it read at once, then tells the server, and
///   shows it unread again if that fails.
/// - **The unread count** is shared through ``UnreadNotificationStore``, so
///   the bell on Home follows what is read here.
/// - **A 403** on the first page is no inbox in this organization
///   (``hasNoInbox``), which the screen explains rather than calling it a
///   failure.
///
/// Follows ``ProjectStore``'s rules: the store owns the data and the view owns
/// feedback, failures are held for the view to present, and every write from
/// outside a load first invalidates the load in flight. Tenant-scoped, so the
/// session clears it on sign-out and when the organization changes.
@Observable
@MainActor
public final class NotificationInboxStore {

    public private(set) var filter: NotificationFilter = .all

    /// The notifications loaded so far, newest first.
    public private(set) var notifications: [InboxNotification] = []

    /// Whether a page after the last one loaded exists.
    public private(set) var hasMore = false

    /// Whether the first page of the current filter has arrived.
    public private(set) var hasLoaded = false

    /// True while the first page or a reload is in flight.
    public private(set) var isLoading = false

    /// True while a further page is in flight.
    public private(set) var isLoadingMore = false

    public private(set) var isMarkingAllRead = false

    /// Why the first page, or a reload, failed. The list stays if it was
    /// shown.
    public private(set) var error: (any Error)?

    /// Why the next page failed. ``loadMore()`` tries it again.
    public private(set) var loadMoreError: (any Error)?

    /// Why marking one or all read failed.
    public private(set) var actionError: (any Error)?

    /// The user has no employee record in this organization, so no inbox.
    public var hasNoInbox: Bool {
        !hasLoaded && (error as? APIError)?.status == 403
    }

    /// While something is unread, by the server's count or the list's own.
    public var canMarkAllRead: Bool {
        hasLoaded && !isMarkingAllRead
            && ((unread.count ?? 0) > 0 || notifications.contains { !$0.isRead })
    }

    /// The unread count this inbox keeps current.
    public let unread: UnreadNotificationStore

    private let loader: any NotificationLoading
    private let pageSize: Int

    /// Bumped by every load that starts over and by ``clear()``, so an answer
    /// to an older one is discarded.
    private var generation = 0

    /// Marked read here since the first page loaded. They have left the
    /// server's unread list, which moves the ones after them up: with the
    /// Unread filter the next page starts that much earlier.
    private var readHere = 0

    /// A page that brought nothing new although more were said to follow.
    /// The next request goes past it.
    private var stalledPage = -1

    private var pendingReads: Set<Int64> = []

    public init(
        loader: any NotificationLoading,
        unread: UnreadNotificationStore,
        pageSize: Int = NotificationService.defaultPageSize
    ) {
        self.loader = loader
        self.unread = unread
        self.pageSize = pageSize
    }

    /// An inbox with nothing in it, for a window's own filter. It keeps the
    /// same unread count.
    func emptyCopy() -> NotificationInboxStore {
        NotificationInboxStore(loader: loader, unread: unread, pageSize: pageSize)
    }

    // MARK: Loading

    /// Sets the filter a window was left on, before its first load. Does
    /// nothing once a load has started.
    public func restore(_ filter: NotificationFilter) {
        guard !hasLoaded, !isLoading else { return }
        self.filter = filter
    }

    /// Loads the first page unless it has been loaded or is on its way, and
    /// the unread count unless it is fresh. Safe to call from `.task`.
    public func load() async {
        async let count: Void = unread.load()
        if !hasLoaded, !isLoading { await startOver() }
        await count
    }

    /// Loads the first page and the count again, for pull-to-refresh and
    /// retry. What is shown stays until the answer arrives, and stays if it
    /// fails.
    public func reload() async {
        async let count: Void = unread.reload()
        await startOver()
        await count
    }

    /// Shows `filter`, from its first page.
    public func select(_ filter: NotificationFilter) async {
        guard filter != self.filter || !hasLoaded else { return }
        self.filter = filter
        notifications = []
        hasLoaded = false
        hasMore = false
        await startOver()
    }

    /// Loads the next page and adds what is new to the end. Does nothing while
    /// another load runs or when nothing follows; tries a failed page again.
    public func loadMore() async {
        guard hasLoaded, hasMore, !isLoading, !isLoadingMore else { return }
        let generation = self.generation
        let filter = self.filter
        let offset = max(0, notifications.count - (filter == .unread ? readHere : 0))
        let page = max(offset / pageSize, stalledPage + 1)
        isLoadingMore = true
        loadMoreError = nil
        let result = await fetch(page: page, filter: filter)
        guard generation == self.generation else { return }
        isLoadingMore = false
        switch result {
        case .failure(let error) where ProjectStore.isCancellation(error):
            break
        case .success(let next):
            // A notification raised since the last page shifts the rest
            // along, so a page can repeat ones already shown.
            var shown = Set(notifications.map(\.id))
            let added = next.items.filter { shown.insert($0.id).inserted }
            if added.isEmpty, next.hasMore { stalledPage = page }
            notifications += added
            hasMore = next.hasMore
        case .failure(let error):
            loadMoreError = error
        }
    }

    // MARK: Marking read

    /// Marks an unread notification read, at once on screen. Does nothing for
    /// one already read or already being marked.
    public func markAsRead(_ id: Int64) async {
        guard let notification = notifications.first(where: { $0.id == id }),
              !notification.isRead, pendingReads.insert(id).inserted
        else { return }
        let generation = self.generation
        setRead(id, true)
        actionError = nil
        do {
            try await loader.markAsRead(id)
            pendingReads.remove(id)
            if generation == self.generation { readHere += 1 }
            unread.markedRead(1)
        } catch {
            pendingReads.remove(id)
            guard generation == self.generation else { return }
            setRead(id, false)
            if !ProjectStore.isCancellation(error) { actionError = error }
        }
    }

    /// Marks every unread notification read.
    ///
    /// The answer is a count, not the notifications, so the list is updated
    /// here: every one shown is now read.
    public func markAllAsRead() async {
        guard canMarkAllRead else { return }
        let generation = self.generation
        isMarkingAllRead = true
        actionError = nil
        do {
            _ = try await loader.markAllAsRead()
            guard generation == self.generation else { return }
            isMarkingAllRead = false
            notifications = notifications.map { $0.with(isRead: true) }
            // The server's unread list is empty now: nothing further to load.
            if filter == .unread { hasMore = false }
            unread.allRead()
        } catch {
            guard generation == self.generation else { return }
            isMarkingAllRead = false
            if !ProjectStore.isCancellation(error) { actionError = error }
        }
    }

    /// Dismisses the last failure to mark read.
    public func dismissActionError() {
        actionError = nil
    }

    /// Forgets the inbox and the filter, and discards any load in flight.
    public func clear() {
        generation &+= 1
        filter = .all
        notifications = []
        hasMore = false
        hasLoaded = false
        isLoading = false
        isLoadingMore = false
        isMarkingAllRead = false
        error = nil
        loadMoreError = nil
        actionError = nil
        readHere = 0
        stalledPage = -1
        pendingReads = []
    }

    // MARK: Private

    private func startOver() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        isLoadingMore = false
        error = nil
        loadMoreError = nil
        let result = await fetch(page: 0, filter: filter)
        guard generation == self.generation else { return }
        isLoading = false
        switch result {
        case .failure(let error) where ProjectStore.isCancellation(error):
            break
        case .success(let page):
            readHere = 0
            stalledPage = -1
            var seen = Set<Int64>()
            notifications = page.items
                .filter { seen.insert($0.id).inserted }
                // One being marked read keeps showing read, whatever the
                // server says yet.
                .map { pendingReads.contains($0.id) ? $0.with(isRead: true) : $0 }
            hasMore = page.hasMore
            hasLoaded = true
        case .failure(let error):
            self.error = error
        }
    }

    private func setRead(_ id: Int64, _ isRead: Bool) {
        notifications = notifications.map { $0.id == id ? $0.with(isRead: isRead) : $0 }
    }

    private func fetch(page: Int, filter: NotificationFilter) async -> Result<Page<InboxNotification>, any Error> {
        do {
            return .success(try await loader.notifications(page: page, size: pageSize, unreadOnly: filter == .unread))
        } catch {
            return .failure(error)
        }
    }
}

extension NotificationInboxStore: TenantScopedStore {}
