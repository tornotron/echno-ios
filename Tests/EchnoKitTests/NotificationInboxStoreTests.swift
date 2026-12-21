import Foundation
import Testing
@testable import EchnoKit

/// Answers pages and marks from results the test sets, keeping every request.
actor StubNotificationLoader: NotificationLoading {
    struct Request: Hashable { let page: Int; let unreadOnly: Bool }

    private var pages: [Request: Result<Page<InboxNotification>, any Error>] = [:]
    private(set) var requests: [Request] = []
    private(set) var markedRead: [Int64] = []
    private(set) var markAllCalls = 0
    var markReadResult: Result<Void, any Error> = .success(())
    var markAllResult: Result<Int, any Error> = .success(0)
    private var held = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func notifications(page: Int, size: Int, unreadOnly: Bool) async throws -> Page<InboxNotification> {
        let request = Request(page: page, unreadOnly: unreadOnly)
        requests.append(request)
        if held { await withCheckedContinuation { waiting.append($0) } }
        return try (pages[request] ?? .success(Page(items: [], number: page, hasMore: false, totalCount: 0))).get()
    }

    func markAsRead(_ id: Int64) async throws {
        markedRead.append(id)
        try markReadResult.get()
    }

    func markAllAsRead() async throws -> Int {
        markAllCalls += 1
        return try markAllResult.get()
    }

    func set(page: Int, unreadOnly: Bool = false, _ result: Result<Page<InboxNotification>, any Error>) {
        pages[Request(page: page, unreadOnly: unreadOnly)] = result
    }

    func set(page: Int, unreadOnly: Bool = false, ids: [Int64], read: Set<Int64> = [], hasMore: Bool) {
        let items = ids.map { InboxNotification(id: $0, isRead: read.contains($0)) }
        set(page: page, unreadOnly: unreadOnly, .success(Page(items: items, number: page, hasMore: hasMore, totalCount: nil)))
    }

    func setMarkRead(_ result: Result<Void, any Error>) { markReadResult = result }
    func setMarkAll(_ result: Result<Int, any Error>) { markAllResult = result }
    func hold() { held = true }
    func release() {
        held = false
        while !waiting.isEmpty { waiting.removeFirst().resume() }
    }
}

private let forbidden = APIError(message: "No inbox", status: 403)
private let down = APIError(message: "Down", status: 500)

@MainActor
@Suite("Notification inbox store")
struct NotificationInboxStoreTests {

    /// A store with page size 2, and an unread count of `unread`.
    private func make(
        _ loader: StubNotificationLoader,
        unread: Int = 0
    ) async -> (NotificationInboxStore, UnreadNotificationStore) {
        let count = UnreadNotificationStore(loader: StubUnreadCountLoader(.success(unread)))
        await count.load()
        return (NotificationInboxStore(loader: loader, unread: count, pageSize: 2), count)
    }

    // MARK: Loading

    @Test("Loading shows the first page, newest first")
    func firstPage() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: true)
        let (store, _) = await make(loader)
        await store.load()
        #expect(store.notifications.map(\.id) == [9, 8])
        #expect(store.hasMore)
        #expect(store.hasLoaded)
    }

    @Test("Loading again once loaded does not ask again")
    func loadsOnce() async {
        let loader = StubNotificationLoader()
        let (store, _) = await make(loader)
        await store.load()
        await store.load()
        #expect(await loader.requests.count == 1)
    }

    @Test("The Unread filter reads the unread listing from its first page")
    func unreadFilter() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: true)
        await loader.set(page: 0, unreadOnly: true, ids: [8], hasMore: false)
        let (store, _) = await make(loader)
        await store.load()
        await store.select(.unread)
        #expect(store.filter == .unread)
        #expect(store.notifications.map(\.id) == [8])
        #expect(await loader.requests.last == .init(page: 0, unreadOnly: true))
    }

    @Test("The next page is added to the end, without the ones already shown")
    func loadMore() async {
        // A notification raised between pages moves the rest along.
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: true)
        await loader.set(page: 1, ids: [8, 7], hasMore: false)
        let (store, _) = await make(loader)
        await store.load()
        await store.loadMore()
        #expect(store.notifications.map(\.id) == [9, 8, 7])
        #expect(!store.hasMore)
    }

    @Test("With the Unread filter, the next page starts earlier by the ones read here")
    func unreadOffset() async {
        // Read ones leave the server's unread list and the rest move up.
        let loader = StubNotificationLoader()
        await loader.set(page: 0, unreadOnly: true, ids: [9, 8], hasMore: true)
        let (store, _) = await make(loader, unread: 4)
        await store.select(.unread)
        await store.markAsRead(9)
        await store.loadMore()
        // Two shown, one of them read: an offset of one is still page 0.
        #expect(await loader.requests.last == .init(page: 0, unreadOnly: true))
    }

    @Test("A page that brought nothing new is gone past on the next request")
    func stalledPage() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: true)
        await loader.set(page: 1, ids: [9, 8], hasMore: true)
        let (store, _) = await make(loader)
        await store.load()
        await store.loadMore()
        await store.loadMore()
        #expect(await loader.requests.map(\.page) == [0, 1, 2])
    }

    @Test("A failed next page keeps the list and can be tried again")
    func loadMoreFailure() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: true)
        await loader.set(page: 1, .failure(down))
        let (store, _) = await make(loader)
        await store.load()
        await store.loadMore()
        #expect(store.notifications.map(\.id) == [9, 8])
        #expect(store.loadMoreError != nil)
        await loader.set(page: 1, ids: [7], hasMore: false)
        await store.loadMore()
        #expect(store.notifications.map(\.id) == [9, 8, 7])
        #expect(store.loadMoreError == nil)
    }

    @Test("A user with no inbox here is told so, not shown a failure")
    func noInbox() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, .failure(forbidden))
        let (store, _) = await make(loader)
        await store.load()
        #expect(store.hasNoInbox)
    }

    @Test("A failed refresh keeps the list shown")
    func refreshFailureKeeps() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9], hasMore: false)
        let (store, _) = await make(loader)
        await store.load()
        await loader.set(page: 0, .failure(down))
        await store.reload()
        #expect(store.notifications.map(\.id) == [9])
        #expect(store.error != nil)
        #expect(!store.hasNoInbox)
    }

    // MARK: Marking read

    @Test("Marking one read shows it read, tells the server, and takes it off the count")
    func markRead() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: false)
        let (store, count) = await make(loader, unread: 2)
        await store.load()
        await store.markAsRead(9)
        #expect(store.notifications.first?.isRead == true)
        #expect(await loader.markedRead == [9])
        #expect(count.count == 1)
    }

    @Test("Marking one read that fails shows it unread again, and says so")
    func markReadFailure() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9], hasMore: false)
        await loader.setMarkRead(.failure(down))
        let (store, count) = await make(loader, unread: 1)
        await store.load()
        await store.markAsRead(9)
        #expect(store.notifications.first?.isRead == false)
        #expect(store.actionError != nil)
        #expect(count.count == 1)
    }

    @Test("Marking one already read does nothing")
    func markReadAlreadyRead() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9], read: [9], hasMore: false)
        let (store, _) = await make(loader)
        await store.load()
        await store.markAsRead(9)
        #expect(await loader.markedRead.isEmpty)
    }

    @Test("Marking all read shows every one read and the count at none")
    func markAll() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9, 8], hasMore: true)
        await loader.setMarkAll(.success(5))
        let (store, count) = await make(loader, unread: 5)
        await store.load()
        await store.markAllAsRead()
        #expect(store.notifications.allSatisfy { $0.isRead })
        #expect(count.count == 0)
        #expect(store.hasMore)
    }

    @Test("With the Unread filter, marking all read leaves nothing further to load")
    func markAllUnread() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, unreadOnly: true, ids: [9, 8], hasMore: true)
        let (store, _) = await make(loader, unread: 5)
        await store.select(.unread)
        await store.markAllAsRead()
        #expect(!store.hasMore)
    }

    @Test("Marking all read that fails changes nothing, and says so")
    func markAllFailure() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9], hasMore: false)
        await loader.setMarkAll(.failure(down))
        let (store, count) = await make(loader, unread: 1)
        await store.load()
        await store.markAllAsRead()
        #expect(store.notifications.first?.isRead == false)
        #expect(store.actionError != nil)
        #expect(count.count == 1)
    }

    @Test("Mark all read is offered only while something is unread")
    func canMarkAllRead() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9], read: [9], hasMore: false)
        let (store, _) = await make(loader, unread: 0)
        await store.load()
        #expect(!store.canMarkAllRead)

        await loader.set(page: 0, ids: [9], hasMore: false)
        await store.reload()
        #expect(store.canMarkAllRead)
    }

    // MARK: Clearing

    @Test("Clearing forgets the list, and a load in flight does not land after")
    func clearDiscardsInFlight() async {
        let loader = StubNotificationLoader()
        await loader.set(page: 0, ids: [9], hasMore: false)
        let (store, _) = await make(loader)
        await loader.hold()
        let load = Task { await store.load() }
        while await loader.requests.isEmpty { await Task.yield() }
        store.clear()
        await loader.release()
        await load.value
        #expect(store.notifications.isEmpty)
        #expect(!store.hasLoaded)
    }
}
