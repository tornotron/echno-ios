import Foundation
import Testing
@testable import EchnoKit

/// Answers each figure from a script, records how often each was asked, and
/// can hold every request until released.
private actor ScriptedAttention: AttentionLoading {
    var leave: Result<Int, any Error>
    var attendance: Result<Int, any Error>
    var documents: Result<Int, any Error>
    private let holds: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var requests = 0
    private(set) var windows: [Int] = []

    init(
        leave: Result<Int, any Error> = .success(0),
        attendance: Result<Int, any Error> = .success(0),
        documents: Result<Int, any Error> = .success(0),
        holds: Bool = false
    ) {
        self.leave = leave
        self.attendance = attendance
        self.documents = documents
        self.holds = holds
    }

    func pendingLeaveApprovals() async throws -> Int { try await answer(leave) }
    func pendingAttendanceApprovals() async throws -> Int { try await answer(attendance) }
    func expiringDocuments(withinDays: Int) async throws -> Int {
        windows.append(withinDays)
        return try await answer(documents)
    }

    private func answer(_ result: Result<Int, any Error>) async throws -> Int {
        requests += 1
        if holds { await withCheckedContinuation { waiting.append($0) } }
        return try result.get()
    }

    func setLeave(_ result: Result<Int, any Error>) { leave = result }
    var held: Int { waiting.count }
    func release() { while !waiting.isEmpty { waiting.removeFirst().resume() } }
}

private let forbidden = APIError(message: "No queue", status: 403)
private let down = APIError(message: "Down", status: 500)

@Suite("Attention store")
@MainActor
struct AttentionStoreTests {

    @Test("Each figure is counted")
    func counts() async {
        let store = AttentionStore(loader: ScriptedAttention(leave: .success(2), attendance: .success(1), documents: .success(4)))
        await store.load()
        #expect(
            store.attention.figures == [
                .leaveApprovals: .ready(2), .attendanceApprovals: .ready(1), .expiringDocuments: .ready(4),
            ])
    }

    @Test("Documents are counted a week ahead")
    func documentWindow() async {
        let loader = ScriptedAttention()
        await AttentionStore(loader: loader).load()
        #expect(await loader.windows == [Attention.expiringWithinDays])
    }

    @Test("A 403 is no queue, not a failure")
    func forbiddenIsNoAccess() async {
        let store = AttentionStore(loader: ScriptedAttention(leave: .failure(forbidden)))
        await store.load()
        #expect(store.attention.figures[.leaveApprovals] == .noAccess)
        #expect(!store.attention.isPartial)
    }

    @Test("One figure failing leaves the others counted")
    func failuresAreIndependent() async {
        let store = AttentionStore(loader: ScriptedAttention(leave: .failure(down), attendance: .success(3)))
        await store.load()
        #expect(store.attention.figures[.leaveApprovals] == .failed)
        #expect(store.attention.figures[.attendanceApprovals] == .ready(3))
    }

    @Test("Loading again does nothing once loaded")
    func loadsOnce() async {
        let loader = ScriptedAttention()
        let store = AttentionStore(loader: loader)
        await store.load()
        await store.load()
        #expect(await loader.requests == AttentionKind.allCases.count)
    }

    @Test("A reload counts again")
    func reload() async {
        let loader = ScriptedAttention(leave: .success(1))
        let store = AttentionStore(loader: loader)
        await store.load()
        await loader.setLeave(.success(4))
        await store.reload()
        #expect(store.attention.figures[.leaveApprovals] == .ready(4))
    }

    @Test("A failed reload keeps a figure already counted")
    func failedReloadKeeps() async {
        let loader = ScriptedAttention(leave: .success(2))
        let store = AttentionStore(loader: loader)
        await store.load()
        await loader.setLeave(.failure(down))
        await store.reload()
        #expect(store.attention.figures[.leaveApprovals] == .ready(2))
    }

    @Test("A reload that finds the queue gone says so")
    func reloadToNoAccess() async {
        // The user's role changed: a 403 is an answer, not a failure to keep
        // the old figure through.
        let loader = ScriptedAttention(leave: .success(2))
        let store = AttentionStore(loader: loader)
        await store.load()
        await loader.setLeave(.failure(forbidden))
        await store.reload()
        #expect(store.attention.figures[.leaveApprovals] == .noAccess)
    }

    @Test("A failed first load can be tried again with load")
    func retryAfterFailure() async {
        let loader = ScriptedAttention(leave: .failure(down))
        let store = AttentionStore(loader: loader)
        await store.load()
        await loader.setLeave(.success(1))
        await store.load()
        #expect(store.attention.figures[.leaveApprovals] == .ready(1))
    }

    @Test("Clearing forgets the figures and drops a load in flight")
    func clearDiscardsInFlight() async {
        let loader = ScriptedAttention(leave: .success(5), holds: true)
        let store = AttentionStore(loader: loader)
        let load = Task { await store.load() }
        for _ in 0..<10_000 where await loader.held < AttentionKind.allCases.count { await Task.yield() }
        store.clear()
        await loader.release()
        await load.value
        #expect(store.attention == Attention())
    }

    @Test("A cancelled figure is not a failure, and is asked for again")
    func cancelledIsQuiet() async {
        let loader = ScriptedAttention(leave: .failure(APIError.cancelled()))
        let store = AttentionStore(loader: loader)
        await store.load()
        #expect(store.attention.figures[.leaveApprovals] == .loading)
        await loader.setLeave(.success(1))
        await store.load()
        #expect(store.attention.figures[.leaveApprovals] == .ready(1))
    }
}
