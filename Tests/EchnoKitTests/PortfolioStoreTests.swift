import Foundation
import Testing
@testable import EchnoKit

private func project(_ id: Int64) -> ProjectSummary {
    ProjectSummary(
        id: id, name: "Project \(id)", status: .open, type: nil, progress: 0,
        memberCount: 0, taskCount: 0, address: nil, city: nil, state: nil
    )
}

/// Answers with the next scripted page, records what it was asked, and can
/// hold a request until released.
private actor ScriptedPortfolio: ProjectLoading {
    struct Request: Equatable { let page: Int; let size: Int; let search: String? }

    private var results: [Result<Page<ProjectSummary>, any Error>]
    private let holds: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var requests: [Request] = []

    init(_ results: Result<Page<ProjectSummary>, any Error>..., holds: Bool = false) {
        self.results = results
        self.holds = holds
    }

    func projects(page: Int, size: Int, search: String?) async throws -> Page<ProjectSummary> {
        requests.append(Request(page: page, size: size, search: search))
        let result = results.removeFirst()
        if holds { await withCheckedContinuation { waiting.append($0) } }
        return try result.get()
    }

    var held: Int { waiting.count }
    func release() { if !waiting.isEmpty { waiting.removeFirst().resume() } }
}

private func page(_ ids: [Int64], total: Int?) -> Page<ProjectSummary> {
    Page(items: ids.map(project), number: 0, hasMore: (total ?? ids.count) > ids.count, totalCount: total)
}

@Suite("Portfolio store")
@MainActor
struct PortfolioStoreTests {

    private let failure = APIError(message: "no", status: 500)

    @Test("The portfolio is one request for as many projects as a page holds, unsearched")
    func asksForTheWholePortfolio() async {
        let loader = ScriptedPortfolio(.success(page([1, 2], total: 2)))
        let store = PortfolioStore(loader: loader)
        await store.load()
        #expect(await loader.requests == [.init(page: 0, size: Portfolio.pageSize, search: nil)])
        #expect(store.portfolio?.projects.map(\.id) == [1, 2])
        #expect(store.portfolio?.totalCount == 2)
    }

    @Test("A page that does not give a total counts what it carries")
    func missingTotal() async {
        let store = PortfolioStore(loader: ScriptedPortfolio(.success(page([1, 2, 3], total: nil))))
        await store.load()
        #expect(store.portfolio?.totalCount == 3)
    }

    @Test("Loading again once loaded asks for nothing")
    func loadIsOnce() async {
        let loader = ScriptedPortfolio(.success(page([1], total: 1)))
        let store = PortfolioStore(loader: loader)
        await store.load()
        await store.load()
        #expect(await loader.requests.count == 1)
    }

    @Test("A failed first load is held for the screen")
    func firstFailure() async {
        let store = PortfolioStore(loader: ScriptedPortfolio(.failure(failure)))
        await store.load()
        #expect(store.portfolio == nil)
        #expect(store.error != nil)
    }

    @Test("A failed reload keeps the figures already shown")
    func reloadFailureKeeps() async {
        let loader = ScriptedPortfolio(.success(page([1], total: 1)), .failure(failure))
        let store = PortfolioStore(loader: loader)
        await store.load()
        await store.reload()
        #expect(store.portfolio?.projects.map(\.id) == [1])
        #expect(store.error != nil)
    }

    // MARK: Scope

    @Test("The figures start by covering every project")
    func scopeStartsAtAll() {
        #expect(PortfolioStore(loader: ScriptedPortfolio()).scope == .all)
    }

    @Test("Choosing a project scopes the figures to it")
    func choosesAProject() async {
        let store = PortfolioStore(loader: ScriptedPortfolio(.success(page([1, 2], total: 2))))
        await store.load()
        store.select(.project(2))
        #expect(store.scope == .project(2))
        #expect(store.summary?.projectCount == 1)
    }

    @Test("A project that is not in the portfolio cannot be chosen")
    func refusesAStranger() async {
        let store = PortfolioStore(loader: ScriptedPortfolio(.success(page([1], total: 1))))
        await store.load()
        store.select(.project(99))
        #expect(store.scope == .all)
    }

    @Test("A reload that no longer has the chosen project goes back to every project")
    func goneScopeFallsBack() async {
        let loader = ScriptedPortfolio(.success(page([1, 2], total: 2)), .success(page([1], total: 1)))
        let store = PortfolioStore(loader: loader)
        await store.load()
        store.select(.project(2))
        await store.reload()
        #expect(store.scope == .all)
    }

    @Test("A reload that still has the chosen project keeps it")
    func keptScopeStays() async {
        let loader = ScriptedPortfolio(.success(page([1, 2], total: 2)), .success(page([1, 2], total: 2)))
        let store = PortfolioStore(loader: loader)
        await store.load()
        store.select(.project(2))
        await store.reload()
        #expect(store.scope == .project(2))
    }

    @Test("Clearing goes back to every project")
    func clearResetsScope() async {
        // The next organization's figures must not open on a project id that
        // belonged to the previous one.
        let store = PortfolioStore(loader: ScriptedPortfolio(.success(page([1, 2], total: 2))))
        await store.load()
        store.select(.project(2))
        store.clear()
        #expect(store.scope == .all)
    }

    @Test("A load that was running when the store was cleared cannot refill it")
    func clearDiscardsALoadInFlight() async {
        // The previous organization's figures arriving after a switch.
        let loader = ScriptedPortfolio(.success(page([1], total: 1)), holds: true)
        let store = PortfolioStore(loader: loader)
        let load = Task { await store.load() }
        for _ in 0..<10_000 where await loader.held == 0 { await Task.yield() }

        store.clear()
        await loader.release()
        await load.value

        #expect(store.portfolio == nil)
        #expect(!store.isLoading)
    }
}
