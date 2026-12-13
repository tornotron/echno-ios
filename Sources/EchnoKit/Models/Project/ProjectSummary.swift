import Foundation
import EchnoAPI

/// A project as a list shows it: what it is, where, how far along, and how
/// big its team and task list are. None of its collections.
///
/// Read from the summary listing, `GET /api/v1/project/web/summary`
/// (`ProjectSummaryDto`), which carries every scalar field of the full project
/// and counts in place of the team and tasks.
public struct ProjectSummary: Sendable, Hashable, Identifiable {
    public let id: Int64
    public let name: String
    public let status: ProjectStatus
    /// `nil` when the project's type is not recorded.
    public let type: ProjectType?
    /// Overall completion, as a percentage from 0 to 100. See
    /// ``completedFraction`` for drawing it.
    public let progress: Double
    /// How many employees are on the project's team.
    public let memberCount: Int
    /// How many tasks the project has.
    public let taskCount: Int
    /// The site's street address, as one line.
    public let address: String?
    public let city: String?
    /// The Indian state or union territory the site is in.
    public let state: String?
    /// The site's postal (PIN) code.
    public let postalCode: String?

    public init(
        id: Int64,
        name: String,
        status: ProjectStatus,
        type: ProjectType?,
        progress: Double,
        memberCount: Int,
        taskCount: Int,
        address: String?,
        city: String?,
        state: String?,
        postalCode: String? = nil
    ) {
        self.id = id
        self.name = name
        self.status = status
        self.type = type
        self.progress = progress
        self.memberCount = memberCount
        self.taskCount = taskCount
        self.address = address
        self.city = city
        self.state = state
        self.postalCode = postalCode
    }

    /// Where the project is, as "Kochi, Kerala": the city and state, whichever
    /// are recorded, or `nil` when neither is.
    public var place: String? {
        let parts = [city, state]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// Progress as a fraction from 0 to 1, for a bar. Held to that range: the
    /// database does not stop a figure outside 0 to 100, and a bar must not
    /// draw past either end.
    public var completedFraction: Double {
        min(max(progress / 100, 0), 1)
    }
}

extension ProjectSummary {

    static let dtoName = "ProjectSummaryDto"

    /// Maps the generated DTO into the domain.
    ///
    /// The invariants are the fields that identify a project and the figures
    /// a list shows for every row: the document marks each as never null.
    /// Where the project is and what kind it is are optional, because older
    /// projects have them unrecorded and none is worth refusing a row over.
    ///
    /// Internal, like ``User``'s, so the DTO stays out of EchnoKit's API.
    ///
    /// - Throws: ``MappingError`` naming the field when an invariant is null.
    init(_ dto: Components.Schemas.ProjectSummaryDto) throws {
        let status = try require(dto.status, "status", in: Self.dtoName)
        guard let mappedStatus = ProjectStatus(rawValue: status.rawValue) else {
            throw MappingError.unrecognised(status.rawValue, field: "status", in: Self.dtoName)
        }
        self.init(
            id: try require(dto.id, "id", in: Self.dtoName),
            name: try require(dto.projectName, "projectName", in: Self.dtoName),
            status: mappedStatus,
            type: dto.projectType.flatMap { ProjectType(rawValue: $0.rawValue) },
            progress: try require(dto.progress, "progress", in: Self.dtoName),
            memberCount: Int(try require(dto.memberCount, "memberCount", in: Self.dtoName)),
            taskCount: Int(try require(dto.taskCount, "taskCount", in: Self.dtoName)),
            address: dto.projectAddress,
            city: dto.projectCity,
            state: dto.projectState,
            postalCode: dto.projectPostalCode
        )
    }
}
