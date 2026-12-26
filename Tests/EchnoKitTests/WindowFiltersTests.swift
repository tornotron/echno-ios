import Foundation
import Testing
@testable import EchnoKit

@Suite("A window's filters")
struct WindowFiltersTests {

    private var chosen: WindowFilters {
        var filters = WindowFilters(owner: "42/7")
        filters.projectSearch = "tower"
        filters.projectStatus = .open
        filters.unreadOnly = true
        filters.homeScope = .project(2)
        return filters
    }

    private func portfolio(_ ids: [Int64]) -> Portfolio {
        let projects = ids.map {
            ProjectSummary(
                id: $0, name: "Project \($0)", status: .open, type: nil, progress: 0,
                memberCount: 0, taskCount: 0, address: nil, city: nil, state: nil
            )
        }
        return Portfolio(projects: projects, totalCount: ids.count)
    }

    @Test("They come back after a relaunch")
    func restores() {
        #expect(WindowFilters(stored: chosen.stored, owner: "42/7") == chosen)
        #expect(chosen.notificationFilter == .unread)
    }

    @Test("A worksite chosen on Home comes back too")
    func restoresASite() {
        var filters = WindowFilters(owner: "42/7")
        filters.homeScope = .site("plot 14|kochi|")
        #expect(WindowFilters(stored: filters.stored, owner: "42/7").homeScope == filters.homeScope)
    }

    @Test("Another organization or user starts afresh", arguments: ["42/8", "43/7"])
    func startsAfresh(owner: String) {
        #expect(WindowFilters(stored: chosen.stored, owner: owner) == WindowFilters(owner: owner))
    }

    @Test("A new window, or unreadable storage, starts with none", arguments: ["", "not json"])
    func unreadable(stored: String) {
        #expect(WindowFilters(stored: stored, owner: "42/7") == WindowFilters(owner: "42/7"))
    }

    @Test("Home covers every project when the chosen one is not there")
    func scopeFallsBack() {
        #expect(chosen.scope(in: portfolio([1, 2])) == .project(2))
        #expect(chosen.scope(in: portfolio([1])) == .all)
        #expect(chosen.scope(in: nil) == .all)
    }
}
