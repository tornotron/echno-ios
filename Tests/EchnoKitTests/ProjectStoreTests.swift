import Foundation
import Testing
@testable import EchnoKit

private func project(_ id: Int64) -> ProjectSummary {
    ProjectSummary(
        id: id, name: "Project \(id)", status: .open, type: nil, progress: 0,
        memberCount: 0, taskCount: 0, address: nil, city: nil, state: nil
    )
}

private func page(_ ids: [Int64], number: Int = 0, hasMore: Bool = false) -> Page<ProjectSummary> {
    Page(items: ids.map(project), number: number, hasMore: hasMore, totalCount: nil)
}

/// Answers each request with the next scripted result, and records what it
/// was asked. Optionally holds each request until released, so a test can
/// arrange for one to finish after something else has happened.
private actor ScriptedProjects: ProjectLoading {
    struct Request: Equatable { let page: Int; let search: String? }

    private var results: [Result<Page<ProjectSummary>, any Error>]
    private let holds: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var requests: [Request] = []

    init(_ results: Result<Page<ProjectSummary>, any Error>..., holds: Bool = false) {
        self.results = results
        self.holds = holds
    }

    func projects(page: Int, size: Int, search: String?) async throws -> Page<ProjectSummary> {
        requests.append(Request(page: page, search: search))
        let result = results.removeFirst()
        if holds { await withCheckedContinuation { waiting.append($0) } }
        return try result.get()
    }

    var held: Int { waiting.count }

    func releaseOldest() { if !waiting.isEmpty { waiting.removeFirst().resume() } }
}

@MainActor
private func waitUntilHeld(_ loader: ScriptedProjects, count: Int = 1) async {
    for _ in 0..<10_000 {
        if await loader.held >= count { return }
        await Task.yield()
    }
}

@Suite("Project store")
@MainActor
struct ProjectStoreTests {

    private let failure = APIError(message: "no", status: 500)

    // MARK: Loading

    @Test("Loading fills the list and says whether more follow")
    func loads() async {
        let store = ProjectStore(loader: ScriptedProjects(.success(page([1, 2], hasMore: true))))
        await store.load()
        #expect(store.projects.map(\.id) == [1, 2])
        #expect(store.hasMore)
        #expect(store.hasLoaded)
    }

    @Test("Loading again once loaded asks for nothing")
    func loadIsOnce() async {
        let loader = ScriptedProjects(.success(page([1])))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.load()
        #expect(await loader.requests.count == 1)
    }

    @Test("Reloading starts again from the first page and replaces the list")
    func reloadReplaces() async {
        let loader = ScriptedProjects(.success(page([1, 2], hasMore: true)), .success(page([3])))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.reload()
        #expect(store.projects.map(\.id) == [3])
        #expect(await loader.requests.map(\.page) == [0, 0])
    }

    // MARK: Paging

    @Test("Loading more asks for the next page and adds it to the end")
    func loadsMore() async {
        let loader = ScriptedProjects(.success(page([1, 2], hasMore: true)), .success(page([3], number: 1)))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.loadMore()
        #expect(store.projects.map(\.id) == [1, 2, 3])
        #expect(!store.hasMore)
        #expect(await loader.requests.map(\.page) == [0, 1])
    }

    @Test("Loading more after the last page asks for nothing")
    func noMoreAfterTheLast() async {
        let loader = ScriptedProjects(.success(page([1])))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.loadMore()
        #expect(await loader.requests.count == 1)
    }

    @Test("A project that moved onto the next page is not listed twice")
    func dropsDuplicates() async {
        // Pages are cut from a list that can change between requests: a project
        // created meanwhile pushes the last one of page 0 onto page 1.
        let loader = ScriptedProjects(.success(page([1, 2], hasMore: true)), .success(page([2, 3], number: 1)))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.loadMore()
        #expect(store.projects.map(\.id) == [1, 2, 3])
    }

    @Test("A failed next page keeps the projects already shown")
    func loadMoreFailureKeepsTheList() async {
        let loader = ScriptedProjects(.success(page([1], hasMore: true)), .failure(failure))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.loadMore()
        #expect(store.projects.map(\.id) == [1])
        #expect(store.error != nil)
        #expect(store.hasMore)
    }

    // MARK: Searching

    @Test("Searching asks again from the first page with the query")
    func searches() async {
        let loader = ScriptedProjects(.success(page([1, 2])), .success(page([2])))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.search("tower")
        #expect(store.projects.map(\.id) == [2])
        #expect(store.query == "tower")
        #expect(await loader.requests == [.init(page: 0, search: nil), .init(page: 0, search: "tower")])
    }

    @Test("The next page of a search keeps the query")
    func searchPagesKeepTheQuery() async {
        let loader = ScriptedProjects(.success(page([1], hasMore: true)), .success(page([2], number: 1)))
        let store = ProjectStore(loader: loader)
        await store.search("tower")
        await store.loadMore()
        #expect(await loader.requests.map(\.search) == ["tower", "tower"])
    }

    @Test("An answer to an older search does not replace a newer one's")
    func staleSearchIsDiscarded() async {
        // Typing "to" then "tower" sends two searches; if the first answers
        // last, the list must still be the second's.
        let loader = ScriptedProjects(.success(page([9])), .success(page([2])), holds: true)
        let store = ProjectStore(loader: loader)

        let older = Task { await store.search("to") }
        await waitUntilHeld(loader)
        let newer = Task { await store.search("tower") }
        await waitUntilHeld(loader, count: 2)

        await loader.releaseOldest()  // "to" still answers…
        await older.value
        await loader.releaseOldest()  // …then "tower".
        await newer.value

        #expect(store.projects.map(\.id) == [2])
        #expect(store.query == "tower")
    }

    // MARK: Failing

    @Test("A failed first load is held for the screen, with nothing listed")
    func firstLoadFailure() async {
        let store = ProjectStore(loader: ScriptedProjects(.failure(failure)))
        await store.load()
        #expect(store.projects.isEmpty)
        #expect(store.error != nil)
        #expect(!store.hasLoaded)
    }

    @Test("A failed reload keeps the projects already shown")
    func reloadFailureKeepsTheList() async {
        let loader = ScriptedProjects(.success(page([1])), .failure(failure))
        let store = ProjectStore(loader: loader)
        await store.load()
        await store.reload()
        #expect(store.projects.map(\.id) == [1])
        #expect(store.error != nil)
    }

    // MARK: Clearing

    @Test("Clearing forgets the projects and the search")
    func clears() async {
        let store = ProjectStore(loader: ScriptedProjects(.success(page([1], hasMore: true))))
        await store.search("tower")
        store.clear()
        #expect(store.projects.isEmpty)
        #expect(store.query.isEmpty)
        #expect(!store.hasLoaded)
        #expect(!store.hasMore)
    }

    @Test("A load that was running when the store was cleared cannot refill it")
    func clearDiscardsALoadInFlight() async {
        // The previous organization's projects arriving after a switch would
        // show one company's work inside another's.
        let loader = ScriptedProjects(.success(page([1])), holds: true)
        let store = ProjectStore(loader: loader)
        let load = Task { await store.load() }
        await waitUntilHeld(loader)

        store.clear()
        await loader.releaseOldest()
        await load.value

        #expect(store.projects.isEmpty)
        #expect(!store.isLoading)
    }
}
