import Foundation
import Testing
@testable import EchnoKit

/// Answers the unread count from a result the test sets, counting the calls.
actor StubUnreadCountLoader: UnreadCountLoading {
    private var result: Result<Int, any Error>
    private(set) var calls = 0
    private var held = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ result: Result<Int, any Error> = .success(0)) {
        self.result = result
    }

    func unreadCount() async throws -> Int {
        calls += 1
        if held { await withCheckedContinuation { waiting.append($0) } }
        return try result.get()
    }

    func set(_ result: Result<Int, any Error>) { self.result = result }
    func hold() { held = true }
    func release() {
        held = false
        while !waiting.isEmpty { waiting.removeFirst().resume() }
    }
}

/// A clock the test moves by hand.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { _now } }
    func advance(_ seconds: TimeInterval) { lock.withLock { _now += seconds } }
}

private let forbidden = APIError(message: "No inbox", status: 403)
private let serverError = APIError(message: "Down", status: 500)

@MainActor
@Suite("Unread notification store")
struct UnreadNotificationStoreTests {

    private func store(_ loader: StubUnreadCountLoader, clock: TestClock = TestClock()) -> UnreadNotificationStore {
        UnreadNotificationStore(loader: loader, now: { clock.now })
    }

    @Test("The count is unknown until read")
    func unknownFirst() {
        #expect(store(StubUnreadCountLoader()).count == nil)
    }

    @Test("Loading reads the server's count")
    func loads() async {
        let store = store(StubUnreadCountLoader(.success(3)))
        await store.load()
        #expect(store.count == 3)
    }

    @Test("Loading again within a minute does not ask the server")
    func freshIsNotAskedAgain() async {
        let loader = StubUnreadCountLoader(.success(3))
        let clock = TestClock()
        let store = store(loader, clock: clock)
        await store.load()
        clock.advance(59)
        await store.load()
        #expect(await loader.calls == 1)
    }

    @Test("Loading after a minute asks again")
    func staleIsAskedAgain() async {
        let loader = StubUnreadCountLoader(.success(3))
        let clock = TestClock()
        let store = store(loader, clock: clock)
        await store.load()
        await loader.set(.success(5))
        clock.advance(61)
        await store.load()
        #expect(store.count == 5)
    }

    @Test("Reloading always asks")
    func reloadAsks() async {
        let loader = StubUnreadCountLoader(.success(3))
        let store = store(loader)
        await store.load()
        await store.reload()
        #expect(await loader.calls == 2)
    }

    @Test("No inbox is no count, not a failure")
    func forbiddenIsNoCount() async {
        let loader = StubUnreadCountLoader(.success(3))
        let store = store(loader)
        await store.load()
        await loader.set(.failure(forbidden))
        await store.reload()
        #expect(store.count == nil)
    }

    @Test("Any other failure keeps the count shown")
    func failureKeeps() async {
        let loader = StubUnreadCountLoader(.success(3))
        let store = store(loader)
        await store.load()
        await loader.set(.failure(serverError))
        await store.reload()
        #expect(store.count == 3)
    }

    @Test("A failure is asked about again on the next load, not held for a minute")
    func failureIsRetried() async {
        let loader = StubUnreadCountLoader(.failure(serverError))
        let store = store(loader)
        await store.load()
        await loader.set(.success(2))
        await store.load()
        #expect(store.count == 2)
    }

    @Test("Notifications marked read come off the count, never below none")
    func markedRead() async {
        let store = store(StubUnreadCountLoader(.success(3)))
        await store.load()
        store.markedRead(2)
        #expect(store.count == 1)
        store.markedRead(5)
        #expect(store.count == 0)
    }

    @Test("Marking read while the count is unknown leaves it unknown")
    func markedReadUnknown() {
        let store = store(StubUnreadCountLoader())
        store.markedRead(1)
        #expect(store.count == nil)
    }

    @Test("Clearing forgets the count, and a load in flight does not land after")
    func clearDiscardsInFlight() async {
        // The previous organization's count must not show in the next one.
        let loader = StubUnreadCountLoader(.success(4))
        let store = store(loader)
        await loader.hold()
        let load = Task { await store.load() }
        while await loader.calls == 0 { await Task.yield() }
        store.clear()
        await loader.release()
        await load.value
        #expect(store.count == nil)
    }
}
