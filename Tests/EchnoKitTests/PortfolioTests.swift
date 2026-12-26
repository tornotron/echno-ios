import Foundation
import Testing
@testable import EchnoKit

private func project(
    _ id: Int64,
    status: ProjectStatus = .open,
    progress: Double = 0,
    members: Int = 0,
    address: String? = nil,
    city: String? = nil,
    postalCode: String? = nil
) -> ProjectSummary {
    ProjectSummary(
        id: id, name: "Project \(id)", status: status, type: nil, progress: progress,
        memberCount: members, taskCount: 0, address: address, city: city, state: nil,
        postalCode: postalCode
    )
}

@Suite("Portfolio")
struct PortfolioTests {

    // MARK: Projects

    @Test("Projects counts every project the organization has, not just those loaded")
    func projectCountIsTheTotal() {
        // A request carries at most 500; the figure is the organization's.
        let portfolio = Portfolio(projects: [project(1), project(2)], totalCount: 640)
        #expect(portfolio.summary.projectCount == 640)
        #expect(portfolio.isPartial)
    }

    @Test("A portfolio with every project loaded is not partial")
    func completeIsNotPartial() {
        #expect(!Portfolio(projects: [project(1)], totalCount: 1).isPartial)
    }

    @Test("Active counts work under way: open and approved projects")
    func activeCount() {
        let portfolio = Portfolio(
            projects: [
                project(1, status: .open), project(2, status: .approved),
                project(3, status: .onHold), project(4, status: .completed), project(5, status: .upcoming),
            ], totalCount: 5)
        #expect(portfolio.summary.activeCount == 2)
    }

    // MARK: Worksites

    @Test("Projects at one address are one worksite")
    func sitesAreAddresses() {
        // The backend has no worksite of its own: a project's address is its
        // site, and phases of one development share it.
        let portfolio = Portfolio(
            projects: [
                project(1, address: "Plot 14, Marine Drive", city: "Kochi"),
                project(2, address: "Plot 14, Marine Drive", city: "Kochi"),
                project(3, address: "Infopark Road", city: "Kakkanad"),
            ], totalCount: 3)
        #expect(portfolio.summary.siteCount == 2)
    }

    @Test("Case and spacing do not make two worksites of one address")
    func siteKeyIgnoresCaseAndSpacing() {
        let portfolio = Portfolio(
            projects: [
                project(1, address: "Plot 14,  Marine Drive ", city: "Kochi"),
                project(2, address: "plot 14, marine drive", city: "KOCHI"),
            ], totalCount: 2)
        #expect(portfolio.summary.siteCount == 1)
    }

    @Test("One street in two cities is two worksites")
    func cityTellsSitesApart() {
        let portfolio = Portfolio(
            projects: [
                project(1, address: "MG Road", city: "Kochi"),
                project(2, address: "MG Road", city: "Bengaluru"),
            ], totalCount: 2)
        #expect(portfolio.summary.siteCount == 2)
    }

    @Test("A project with no address recorded is no worksite")
    func noAddressNoSite() {
        let portfolio = Portfolio(projects: [project(1), project(2, address: "  ")], totalCount: 2)
        #expect(portfolio.summary.siteCount == 0)
    }

    @Test("Cities are counted once each, whatever their case")
    func cityCount() {
        let portfolio = Portfolio(
            projects: [
                project(1, city: "Kochi"), project(2, city: "kochi"), project(3, city: "Kakkanad"), project(4),
            ], totalCount: 4)
        #expect(portfolio.summary.cityCount == 2)
    }

    // MARK: Workforce

    @Test("Workforce adds up the project teams")
    func workforce() {
        // Someone on two teams counts twice: the backend gives sizes, not
        // names, so a figure without the overlap is not available.
        let portfolio = Portfolio(projects: [project(1, members: 12), project(2, members: 5), project(3)], totalCount: 3)
        #expect(portfolio.summary.teamMemberCount == 17)
        #expect(portfolio.summary.teamCount == 2)
    }

    // MARK: Progress

    @Test("Progress is the average of the projects, rounded")
    func averageProgress() {
        let portfolio = Portfolio(
            projects: [
                project(1, progress: 30), project(2, progress: 45), project(3, progress: 50),
            ], totalCount: 3)
        #expect(portfolio.summary.averageProgress == 42)  // 41.67
        #expect(portfolio.summary.averagedProjectCount == 3)
    }

    @Test("Dropped and cancelled projects are left out of the average")
    func abandonedAreNotAveraged() {
        // They stopped where they were; their progress says nothing about the
        // work still going.
        let portfolio = Portfolio(
            projects: [
                project(1, progress: 80), project(2, status: .dropped, progress: 5),
                project(3, status: .cancelled, progress: 0), project(4, status: .completed, progress: 100),
            ], totalCount: 4)
        #expect(portfolio.summary.averageProgress == 90)
        #expect(portfolio.summary.averagedProjectCount == 2)
    }

    @Test("With nothing to average there is no average, not zero")
    func noAverage() {
        let portfolio = Portfolio(projects: [project(1, status: .dropped, progress: 50)], totalCount: 1)
        #expect(portfolio.summary.averageProgress == nil)
        #expect(Portfolio(projects: [], totalCount: 0).summary.averageProgress == nil)
    }

    // MARK: Overview

    @Test("The overview lists work under way first, otherwise in the backend's order")
    func overviewOrder() {
        let portfolio = Portfolio(
            projects: [
                project(1, status: .completed), project(2, status: .open),
                project(3, status: .onHold), project(4, status: .approved),
            ], totalCount: 4)
        #expect(portfolio.summary.overview.map(\.id) == [2, 4, 1, 3])
    }
}
