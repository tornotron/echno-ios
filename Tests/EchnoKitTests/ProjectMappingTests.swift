import Foundation
import Testing
@testable import EchnoKit
import EchnoAPI

typealias ProjectSummaryDTO = Components.Schemas.ProjectSummaryDto

/// A summary as the backend sends one for a real project: every field the
/// document marks as never null, and the nullable ones filled in.
private func summaryDTO(
    id: Int64? = 7,
    name: String? = "Tower B, Riverside Residences",
    status: ProjectSummaryDTO.statusPayload? = .open,
    type: ProjectSummaryDTO.projectTypePayload? = .RESIDENTIAL,
    progress: Double? = 42.5,
    memberCount: Int64? = 12,
    taskCount: Int64? = 30,
    address: String? = "Plot 14, Marine Drive",
    city: String? = "Kochi",
    state: String? = "Kerala",
    postalCode: String? = "682031"
) -> ProjectSummaryDTO {
    ProjectSummaryDTO(
        id: id,
        memberCount: memberCount,
        progress: progress,
        projectAddress: address,
        projectCity: city,
        projectName: name,
        projectPostalCode: postalCode,
        projectState: state,
        projectType: type,
        status: status,
        taskCount: taskCount
    )
}

@Suite("Project summary mapping")
struct ProjectSummaryMappingTests {

    @Test("A complete summary maps every field into the domain")
    func mapsEverything() throws {
        let project = try ProjectSummary(summaryDTO())
        #expect(project.id == 7)
        #expect(project.name == "Tower B, Riverside Residences")
        #expect(project.status == .open)
        #expect(project.type == .residential)
        #expect(project.progress == 42.5)
        #expect(project.memberCount == 12)
        #expect(project.taskCount == 30)
        #expect(project.address == "Plot 14, Marine Drive")
        #expect(project.city == "Kochi")
        #expect(project.state == "Kerala")
        #expect(project.postalCode == "682031")
    }

    @Test(
        "A summary missing an invariant fails, naming the field",
        arguments: ["id", "projectName", "status", "progress", "memberCount", "taskCount"]
    )
    func missingInvariantIsNamed(field: String) {
        let dto =
            switch field {
            case "id": summaryDTO(id: nil)
            case "projectName": summaryDTO(name: nil)
            case "status": summaryDTO(status: nil)
            case "progress": summaryDTO(progress: nil)
            case "memberCount": summaryDTO(memberCount: nil)
            default: summaryDTO(taskCount: nil)
            }
        #expect(throws: MappingError.missing(field: field, in: "ProjectSummaryDto")) {
            try ProjectSummary(dto)
        }
    }

    @Test("Where a project is and what kind it is may be unrecorded")
    func optionalFieldsMayBeMissing() throws {
        // The document marks city, state and the address as nullable or
        // unrecorded on older projects; none of them is worth refusing a row.
        let project = try ProjectSummary(summaryDTO(type: nil, address: nil, city: nil, state: nil))
        #expect(project.type == nil)
        #expect(project.address == nil)
        #expect(project.place == nil)
    }

    @Test("Every status the backend sends has a counterpart", arguments: ProjectSummaryDTO.statusPayload.allCases)
    func everyStatusMaps(status: ProjectSummaryDTO.statusPayload) throws {
        let project = try ProjectSummary(summaryDTO(status: status))
        #expect(project.status.rawValue == status.rawValue)
    }

    @Test("Every project type the backend sends has a counterpart", arguments: ProjectSummaryDTO.projectTypePayload.allCases)
    func everyTypeMaps(type: ProjectSummaryDTO.projectTypePayload) throws {
        let project = try ProjectSummary(summaryDTO(type: type))
        #expect(project.type?.rawValue == type.rawValue)
    }
}

@Suite("Project summary")
struct ProjectSummaryTests {

    private func project(
        progress: Double = 0,
        city: String? = nil,
        state: String? = nil
    ) -> ProjectSummary {
        ProjectSummary(
            id: 1, name: "Site", status: .open, type: nil, progress: progress,
            memberCount: 0, taskCount: 0, address: nil, city: city, state: state
        )
    }

    @Test("The place reads as city and state, whichever are known")
    func place() {
        #expect(project(city: "Kochi", state: "Kerala").place == "Kochi, Kerala")
        #expect(project(city: "Kochi").place == "Kochi")
        #expect(project(state: "Kerala").place == "Kerala")
        #expect(project().place == nil)
    }

    @Test("Blank place names are treated as unknown")
    func blankPlace() {
        #expect(project(city: "  ", state: "Kerala").place == "Kerala")
    }

    @Test("Progress is a fraction of the bar, held between empty and full")
    func progressFraction() {
        // The backend reports a percentage from 0 to 100. A bar takes a
        // fraction, and a figure outside the range, which the database does
        // not prevent, must not draw past either end.
        #expect(project(progress: 50).completedFraction == 0.5)
        #expect(project(progress: 120).completedFraction == 1)
        #expect(project(progress: -5).completedFraction == 0)
    }
}

@Suite("Project status")
struct ProjectStatusTests {

    @Test(
        "Statuses read as the web and Android apps word them",
        arguments: [
            (ProjectStatus.open, "Open"), (.upcoming, "Upcoming"), (.approved, "Approved"),
            (.onHold, "On Hold"), (.completed, "Completed"), (.closed, "Closed"),
            (.dropped, "Dropped"), (.cancelled, "Cancelled"),
        ])
    func labels(status: ProjectStatus, label: String) {
        #expect(status.label == label)
    }

    @Test(
        "Under way is blue, waiting amber, done green, ended otherwise plain",
        arguments: [
            (ProjectStatus.open, Tone.info), (.approved, .info),
            (.upcoming, .warning), (.onHold, .warning),
            (.completed, .success),
            (.closed, .neutral), (.dropped, .neutral), (.cancelled, .neutral),
        ])
    func tones(status: ProjectStatus, tone: Tone) {
        #expect(status.tone == tone)
    }

    @Test(
        "Project types read in title case",
        arguments: [
            (ProjectType.residential, "Residential"), (.mixedUse, "Mixed Use"), (.other, "Other"),
        ])
    func typeLabels(type: ProjectType, label: String) {
        #expect(type.label == label)
    }
}

@Suite("Project page mapping")
struct ProjectPageMappingTests {

    @Test("A page carries its projects, its number, and whether more follow")
    func mapsAPage() throws {
        let dto = Components.Schemas.PageProjectSummaryDto(
            content: [summaryDTO(id: 1), summaryDTO(id: 2)],
            last: false,
            number: 0,
            totalElements: 5
        )
        let page = try Page<ProjectSummary>(dto)
        #expect(page.items.map(\.id) == [1, 2])
        #expect(page.number == 0)
        #expect(page.hasMore)
        #expect(page.totalCount == 5)
    }

    @Test("The last page says nothing follows")
    func lastPage() throws {
        let page = try Page<ProjectSummary>(.init(content: [summaryDTO()], last: true, number: 2, totalElements: 21))
        #expect(!page.hasMore)
    }

    @Test("A page with no content is an empty page, not a failure")
    func emptyPage() throws {
        let page = try Page<ProjectSummary>(.init(content: nil, last: true, number: 0, totalElements: 0))
        #expect(page.items.isEmpty)
        #expect(!page.hasMore)
    }

    @Test("A page that does not say whether it is the last is treated as the last")
    func unknownLastIsLast() throws {
        // Asking again for a page that may not exist would loop on an empty
        // list; stopping is the safe reading.
        let page = try Page<ProjectSummary>(.init(content: [summaryDTO()], last: nil, number: 0, totalElements: nil))
        #expect(!page.hasMore)
    }

    @Test("One malformed project fails the page rather than vanishing from it")
    func malformedRowFailsThePage() {
        let dto = Components.Schemas.PageProjectSummaryDto(content: [summaryDTO(), summaryDTO(name: nil)], last: true)
        #expect(throws: MappingError.self) { try Page<ProjectSummary>(dto) }
    }
}

@Suite("Project endpoint")
struct ProjectEndpointTests {

    @Test("The project list is the summary listing")
    func listIsTheSummaryListing() throws {
        // The summary carries the team and task counts and none of the
        // collections; the full listings carry every project's team, tasks
        // and attachments, which a list does not read.
        let document = try OpenAPIDocumentFixture.load()
        #expect(document.path(forOperation: "ProjectControllerWeb_readAllProjectSummaries") == "/api/v1/project/web/summary")
    }
}
