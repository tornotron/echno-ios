import Foundation
import Testing
@testable import EchnoKit

private func project(
    _ id: Int64,
    _ name: String = "Project",
    status: ProjectStatus = .open,
    address: String? = nil,
    city: String? = nil
) -> ProjectSummary {
    ProjectSummary(
        id: id, name: name, status: status, type: nil, progress: 0,
        memberCount: 0, taskCount: 0, address: address, city: city, state: nil
    )
}

private let portfolio = Portfolio(
    projects: [
        project(1, "Tower B, Riverside Residences", status: .open, city: "Kochi"),
        project(2, "Infopark Phase 3", status: .onHold, city: "Kakkanad"),
        project(3, "Vyttila Flyover Repairs", status: .completed, address: "Vyttila Junction", city: "Kochi"),
        project(4, "Marine Drive Walkway", status: .open, city: "Kochi"),
        project(5, "Café Renovation", status: .completed),
    ], totalCount: 5)

@Suite("Project filter")
struct ProjectFilterTests {

    // MARK: Counts

    @Test("Each status that has projects is counted, in the order statuses are listed")
    func statusCounts() {
        #expect(
            portfolio.statusCounts == [
                .init(status: .open, count: 2),
                .init(status: .onHold, count: 1),
                .init(status: .completed, count: 2),
            ])
    }

    @Test("A status with no projects gets no count, so no filter is offered for it")
    func emptyStatusesAreLeftOut() {
        #expect(!portfolio.statusCounts.contains { $0.status == .cancelled })
        #expect(Portfolio(projects: [], totalCount: 0).statusCounts.isEmpty)
    }

    // MARK: Filtering

    @Test("No status chosen lists every project")
    func noStatusIsEverything() {
        #expect(portfolio.projects(status: nil, search: "").map(\.id) == [1, 2, 3, 4, 5])
    }

    @Test("A status lists only its projects, in the backend's order")
    func byStatus() {
        #expect(portfolio.projects(status: .open, search: "").map(\.id) == [1, 4])
    }

    @Test("A search narrows the chosen status further")
    func statusAndSearch() {
        #expect(portfolio.projects(status: .open, search: "marine").map(\.id) == [4])
    }

    @Test("A search matches the name, the address or the city")
    func searchFields() {
        #expect(portfolio.projects(status: nil, search: "infopark").map(\.id) == [2])
        #expect(portfolio.projects(status: nil, search: "junction").map(\.id) == [3])
        #expect(portfolio.projects(status: nil, search: "kakkanad").map(\.id) == [2])
    }

    @Test("A search ignores case, accents and surrounding spaces")
    func searchIsForgiving() {
        #expect(portfolio.projects(status: nil, search: "  CAFE ").map(\.id) == [5])
    }

    @Test("A blank search matches everything")
    func blankSearch() {
        #expect(portfolio.projects(status: .completed, search: "   ").map(\.id) == [3, 5])
    }
}
