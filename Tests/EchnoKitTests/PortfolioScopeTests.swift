import Foundation
import Testing
@testable import EchnoKit

private func project(
    _ id: Int64,
    status: ProjectStatus = .open,
    progress: Double = 0,
    members: Int = 0,
    address: String? = nil,
    city: String? = nil
) -> ProjectSummary {
    ProjectSummary(
        id: id, name: "Project \(id)", status: status, type: nil, progress: progress,
        memberCount: members, taskCount: 0, address: address, city: city, state: nil
    )
}

/// Two projects at one Kochi address, one in Kakkanad, one with no address.
private let portfolio = Portfolio(
    projects: [
        project(1, progress: 20, members: 10, address: "Plot 14, Marine Drive", city: "Kochi"),
        project(2, status: .completed, progress: 100, members: 4, address: "Infopark Road", city: "Kakkanad"),
        project(3, progress: 40, members: 6, address: "plot 14,  marine drive", city: "KOCHI"),
        project(4, status: .onHold, progress: 0, members: 2),
    ], totalCount: 30)

@Suite("Portfolio scope")
struct PortfolioScopeTests {

    // MARK: Worksites

    @Test("Worksites are listed in the order their first project appears")
    func sitesInOrder() {
        #expect(portfolio.sites.map(\.name) == ["Plot 14, Marine Drive, Kochi", "Infopark Road, Kakkanad"])
    }

    @Test("A worksite holds every project at its address")
    func siteHoldsItsProjects() throws {
        let site = try #require(portfolio.sites.first)
        #expect(site.projects.map(\.id) == [1, 3])
    }

    @Test("A worksite is named by its address and city, as first written")
    func siteName() {
        let site = Portfolio(projects: [project(1, address: "MG Road")], totalCount: 1).sites.first
        #expect(site?.name == "MG Road")
    }

    @Test("A worksite search matches its name, ignoring case, accents and surrounding spaces")
    func siteSearch() throws {
        let kakkanad = try #require(portfolio.sites.last)
        #expect(portfolio.sites(matching: "  KAKKANAD ").map(\.key) == [kakkanad.key])
        #expect(portfolio.sites(matching: "kâkkanad").map(\.key) == [kakkanad.key])
    }

    @Test("A blank worksite search matches every worksite")
    func blankSiteSearch() {
        #expect(portfolio.sites(matching: " ") == portfolio.sites)
    }

    // MARK: Figures in scope

    @Test("All projects counts the organization's total")
    func allIsTheTotal() {
        #expect(portfolio.summary(for: .all).projectCount == 30)
    }

    @Test("One project's figures are that project's alone")
    func oneProject() {
        let summary = portfolio.summary(for: .project(1))
        #expect(summary.projectCount == 1)
        #expect(summary.teamMemberCount == 10)
        #expect(summary.averageProgress == 20)
        #expect(summary.overview.map(\.id) == [1])
    }

    @Test("One worksite's figures cover the projects at it")
    func oneSite() throws {
        let site = try #require(portfolio.sites.first)
        let summary = portfolio.summary(for: .site(site.key))
        #expect(summary.projectCount == 2)
        #expect(summary.siteCount == 1)
        #expect(summary.teamMemberCount == 16)
        #expect(summary.averageProgress == 30)
    }

    @Test("The figures for all projects are the same as before there was a scope")
    func allMatchesTheUnscopedSummary() {
        #expect(portfolio.summary(for: .all) == portfolio.summary)
    }

    // MARK: Whether a choice still exists

    @Test("All projects is always there")
    func allIsAlwaysContained() {
        #expect(Portfolio(projects: [], totalCount: 0).contains(.all))
    }

    @Test("A project or worksite that is gone is no longer there")
    func goneIsNotContained() throws {
        // A project can be deleted, or its address changed, between loads.
        let site = try #require(portfolio.sites.first)
        #expect(portfolio.contains(.project(1)))
        #expect(!portfolio.contains(.project(99)))
        #expect(portfolio.contains(.site(site.key)))
        #expect(!portfolio.contains(.site("nowhere||")))
    }
}
