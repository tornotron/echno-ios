import Foundation
import Testing
@testable import EchnoKit
import EchnoAPI

private func stats(_ byStatus: [String: Int64]?, total: Int64? = nil) -> Components.Schemas.IssueStatsDto {
    .init(
        byStatus: byStatus.map { .init(additionalProperties: $0) },
        total: total ?? byStatus?.values.reduce(0, +)
    )
}

@Suite("Issue counts")
struct IssueCountsTests {

    @Test("Open counts every issue that is not resolved or closed")
    func openExcludesFinished() throws {
        let unfinished: [String: Int64] = ["open": 3, "inProgress": 2, "pending": 1, "inReview": 1, "blocked": 2, "reOpened": 1]
        let finished: [String: Int64] = ["resolved": 4, "closed": 5]
        let counts = try IssueCounts(stats(unfinished.merging(finished) { $1 }))
        #expect(counts.open == Int(unfinished.values.reduce(0, +)))
    }

    @Test("Blocked counts the blocked issues alone")
    func blocked() throws {
        let counts = try IssueCounts(stats(["open": 3, "blocked": 2]))
        #expect(counts.blocked == 2)
    }

    @Test("A status the backend adds later counts as open")
    func unknownStatusIsOpen() throws {
        // Safer to show an issue that needs nothing than to hide one that does.
        let counts = try IssueCounts(stats(["escalated": 1]))
        #expect(counts.open == 1)
    }

    @Test("No issues at all is zero of each")
    func none() throws {
        #expect(try IssueCounts(stats([:])) == .none)
    }

    @Test("A missing total or breakdown fails rather than reading as zero")
    func missingFieldsFail() {
        #expect(throws: MappingError.self) { try IssueCounts(stats(["open": 1], total: nil).with(total: nil)) }
        #expect(throws: MappingError.self) { try IssueCounts(stats(nil, total: 1)) }
    }

    @Test("Counts add up, for a site's projects")
    func adding() {
        let first = IssueCounts(open: 3, blocked: 1)
        let second = IssueCounts(open: 2, blocked: 0)
        #expect(first + second == IssueCounts(open: first.open + second.open, blocked: first.blocked + second.blocked))
    }
}

@Suite("Issue endpoint")
struct IssueEndpointTests {

    @Test("Issue counts come from the stats endpoint")
    func countsAreTheStats() throws {
        let document = try OpenAPIDocumentFixture.load()
        #expect(document.path(forOperation: "IssueControllerWeb_readIssueStats") == "/api/v1/issues/web/stats")
    }
}

private extension Components.Schemas.IssueStatsDto {
    func with(total: Int64?) -> Self {
        var copy = self
        copy.total = total
        return copy
    }
}
