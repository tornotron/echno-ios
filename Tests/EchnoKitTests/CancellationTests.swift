import Foundation
import Testing
@testable import EchnoKit

// SwiftUI cancels a pull-to-refresh task when the screen redraws during the
// refresh, and the request goes with it. That cancellation surfaced as a
// network failure, so pulling down on the Projects tab said "Couldn't refresh
// the projects" when nothing had gone wrong. A cancelled request is the app's
// own decision, not a failure, and is never shown as one.

@Suite("Cancellation")
struct CancellationTests {

    @Test(
        "A cancelled request is recognised as cancelled",
        arguments: [
            URLError(.cancelled) as any Error, CancellationError(),
        ])
    func recognised(error: any Error) {
        #expect(APIError.from(error).isCancelled)
    }

    @Test("A cancelled request is not a network failure")
    func notANetworkFailure() {
        // A screen offers Try Again on a network failure, which is wrong for a
        // request the app itself called off.
        #expect(!APIError.from(URLError(.cancelled)).isNetworkFailure)
        #expect(APIError.from(URLError(.notConnectedToInternet)).isNetworkFailure)
    }

    @Test("Other failures are not cancellations")
    func othersAreNot() {
        #expect(!APIError.from(URLError(.timedOut)).isCancelled)
        #expect(!APIError(message: "no", status: 500).isCancelled)
    }
}

private func project(_ id: Int64) -> ProjectSummary {
    ProjectSummary(
        id: id, name: "Project \(id)", status: .open, type: nil, progress: 0,
        memberCount: 0, taskCount: 0, address: nil, city: nil, state: nil
    )
}

/// Answers each request with the next scripted result.
private actor Scripted: ProjectLoading {
    private var results: [Result<Page<ProjectSummary>, any Error>]
    init(_ results: Result<Page<ProjectSummary>, any Error>...) { self.results = results }
    func projects(page: Int, size: Int, search: String?) async throws -> Page<ProjectSummary> {
        try results.removeFirst().get()
    }
}

private func page(_ ids: [Int64], hasMore: Bool = false) -> Page<ProjectSummary> {
    Page(items: ids.map(project), number: 0, hasMore: hasMore, totalCount: ids.count)
}

@Suite("Cancelled loads")
@MainActor
struct CancelledLoadTests {

    @Test("A cancelled reload keeps the projects and says nothing")
    func projectReload() async {
        let store = ProjectStore(loader: Scripted(.success(page([1])), .failure(APIError.cancelled())))
        await store.load()
        await store.reload()
        #expect(store.projects.map(\.id) == [1])
        #expect(store.error == nil)
        #expect(!store.isLoading)
    }

    @Test("A cancelled first load is not a failure, so it can simply be asked again")
    func projectFirstLoad() async {
        let store = ProjectStore(loader: Scripted(.failure(CancellationError())))
        await store.load()
        #expect(store.error == nil)
        #expect(!store.hasLoaded)
        #expect(!store.isLoading)
    }

    @Test("A cancelled next page says nothing and can be asked again")
    func projectNextPage() async {
        let store = ProjectStore(loader: Scripted(.success(page([1], hasMore: true)), .failure(APIError.cancelled())))
        await store.load()
        await store.loadMore()
        #expect(store.error == nil)
        #expect(!store.isLoadingMore)
        #expect(store.hasMore)
    }

    @Test("A cancelled portfolio reload keeps the figures and says nothing")
    func portfolioReload() async {
        let store = PortfolioStore(loader: Scripted(.success(page([1])), .failure(APIError.cancelled())))
        await store.load()
        await store.reload()
        #expect(store.portfolio?.projects.map(\.id) == [1])
        #expect(store.error == nil)
        #expect(!store.isLoading)
    }
}
