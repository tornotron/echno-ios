import Foundation
import Testing
@testable import EchnoKit

private func project(_ id: Int64, address: String? = nil) -> ProjectSummary {
    ProjectSummary(
        id: id, name: "Project \(id)", status: .open, type: nil, progress: 0,
        memberCount: 0, taskCount: 0, address: address, city: address.map { _ in "Kochi" }, state: nil
    )
}

/// Projects 1 and 2 at one site, 3 at another.
private let portfolio = Portfolio(
    projects: [
        project(1, address: "Marine Drive"),
        project(2, address: "Marine Drive"),
        project(3, address: "Infopark Road"),
    ], totalCount: 3)

/// Answers with fixed counts per project (`nil` for the organization), records
/// what it was asked, and can fail or hold a request until released.
private actor ScriptedIssues: IssueCountLoading {
    private var counts: [Int64?: IssueCounts]
    private var failing: Set<Int64?>
    private let holds: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var requests: [Int64?] = []

    init(_ counts: [Int64?: IssueCounts], failing: Set<Int64?> = [], holds: Bool = false) {
        self.counts = counts
        self.failing = failing
        self.holds = holds
    }

    func issueCounts(projectID: Int64?) async throws -> IssueCounts {
        requests.append(projectID)
        if holds { await withCheckedContinuation { waiting.append($0) } }
        if failing.contains(projectID) { throw APIError(message: "Down", status: 500) }
        return counts[projectID] ?? .none
    }

    func set(_ projectID: Int64?, _ value: IssueCounts) { counts[projectID] = value }
    func heal() { failing = [] }
    func fail(_ projectID: Int64?) { failing.insert(projectID) }
    var held: Int { waiting.count }
    func release() { while !waiting.isEmpty { waiting.removeFirst().resume() } }
}

private let organization = IssueCounts(open: 9, blocked: 2)
private let first = IssueCounts(open: 3, blocked: 1)
private let second = IssueCounts(open: 2, blocked: 0)
private let third = IssueCounts(open: 4, blocked: 1)
private let all: [Int64?: IssueCounts] = [nil: organization, 1: first, 2: second, 3: third]

@Suite("Issue count store")
@MainActor
struct IssueCountStoreTests {

    @Test("All projects is the organization's own count, in one request")
    func allIsOneRequest() async throws {
        let loader = ScriptedIssues(all)
        let store = IssueCountStore(loader: loader)
        await store.load(.all, in: portfolio)
        #expect(store.counts(for: .all) == organization)
        #expect(await loader.requests == [nil])
    }

    @Test("One project is that project's count")
    func oneProject() async {
        let store = IssueCountStore(loader: ScriptedIssues(all))
        await store.load(.project(3), in: portfolio)
        #expect(store.counts(for: .project(3)) == third)
    }

    @Test("A site is its projects' counts added up")
    func siteAddsItsProjects() async throws {
        let loader = ScriptedIssues(all)
        let store = IssueCountStore(loader: loader)
        let site = try #require(portfolio.sites.first)
        await store.load(.site(site.key), in: portfolio)
        #expect(store.counts(for: .site(site.key)) == first + second)
        #expect(Set(await loader.requests) == [1, 2])
    }

    @Test("A scope already counted is not asked for again")
    func cached() async {
        let loader = ScriptedIssues(all)
        let store = IssueCountStore(loader: loader)
        await store.load(.all, in: portfolio)
        await store.load(.project(1), in: portfolio)
        await store.load(.all, in: portfolio)
        #expect(await loader.requests == [nil, 1])
    }

    @Test("A reload asks again and replaces what was counted")
    func reload() async {
        let loader = ScriptedIssues(all)
        let store = IssueCountStore(loader: loader)
        await store.load(.all, in: portfolio)
        let changed = IssueCounts(open: organization.open + 1, blocked: organization.blocked)
        await loader.set(nil, changed)
        await store.reload(.all, in: portfolio)
        #expect(store.counts(for: .all) == changed)
    }

    @Test("A reload forgets the other scopes, so they are counted afresh")
    func reloadForgetsOtherScopes() async {
        let loader = ScriptedIssues(all)
        let store = IssueCountStore(loader: loader)
        await store.load(.project(1), in: portfolio)
        await store.reload(.all, in: portfolio)
        #expect(store.counts(for: .project(1)) == nil)
    }

    @Test("A site fails whole when one of its projects fails")
    func siteFailsWhole() async throws {
        // Part of a site's issues would read as the site's, and look better
        // than it is.
        let store = IssueCountStore(loader: ScriptedIssues(all, failing: [2]))
        let site = try #require(portfolio.sites.first)
        await store.load(.site(site.key), in: portfolio)
        #expect(store.counts(for: .site(site.key)) == nil)
        #expect(store.error != nil)
    }

    @Test("A failed load can be tried again")
    func retryAfterFailure() async {
        let loader = ScriptedIssues(all, failing: [nil])
        let store = IssueCountStore(loader: loader)
        await store.load(.all, in: portfolio)
        #expect(store.error != nil)
        await loader.heal()
        await store.load(.all, in: portfolio)
        #expect(store.counts(for: .all) == organization)
        #expect(store.error == nil)
    }

    @Test("A failed reload keeps the counts already shown")
    func failedReloadKeepsCounts() async {
        let loader = ScriptedIssues(all)
        let store = IssueCountStore(loader: loader)
        await store.load(.all, in: portfolio)
        await loader.fail(nil)
        await store.reload(.all, in: portfolio)
        #expect(store.counts(for: .all) == organization)
        #expect(store.error != nil)
    }

    @Test("Clearing forgets the counts and drops a load in flight")
    func clearDiscardsInFlight() async {
        let loader = ScriptedIssues(all, holds: true)
        let store = IssueCountStore(loader: loader)
        let load = Task { await store.load(.all, in: portfolio) }
        for _ in 0..<10_000 where await loader.held == 0 { await Task.yield() }
        store.clear()
        await loader.release()
        await load.value
        #expect(store.counts(for: .all) == nil)
        #expect(!store.isLoading)
    }

    @Test("A scope whose count is on its way is not asked for twice")
    func singleFlight() async {
        let loader = ScriptedIssues(all, holds: true)
        let store = IssueCountStore(loader: loader)
        let first = Task { await store.load(.all, in: portfolio) }
        for _ in 0..<10_000 where await loader.held == 0 { await Task.yield() }
        await store.load(.all, in: portfolio)
        await loader.release()
        await first.value
        #expect(await loader.requests == [nil])
    }

    @Test("A cancelled load is not a failure")
    func cancelledIsQuiet() async {
        let store = IssueCountStore(loader: CancellingIssues())
        await store.load(.all, in: portfolio)
        #expect(store.error == nil)
    }
}

private struct CancellingIssues: IssueCountLoading {
    func issueCounts(projectID: Int64?) async throws -> IssueCounts { throw APIError.cancelled() }
}
