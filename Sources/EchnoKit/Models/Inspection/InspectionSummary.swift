import Foundation
import EchnoAPI

/// An inspection as a list shows it: what and where, its state, and how its
/// checklist went. None of its check points or defects.
///
/// Read from the summary listing, `GET /api/v1/inspections/summary`
/// (`InspectionSummaryDto`), which names the project and the inspector so a
/// row needs no second lookup.
public struct InspectionSummary: Sendable, Hashable, Identifiable {
    /// A UUID, as the backend's string.
    public let id: String
    /// The human reference, such as `INS-2026-0042`.
    public let number: String
    public let title: String
    public let status: InspectionStatus
    public let result: InspectionResult?
    public let type: InspectionType
    public let category: InspectionCategory?
    public let projectName: String?
    public let inspectorName: String?
    public let location: String?
    public let scheduledDate: CalendarDay?
    public let totalCheckPoints: Int
    public let passedCheckPoints: Int
    public let failedCheckPoints: Int
    public let defectsFound: Int

    public init(
        id: String,
        number: String,
        title: String,
        status: InspectionStatus,
        result: InspectionResult? = nil,
        type: InspectionType,
        category: InspectionCategory? = nil,
        projectName: String? = nil,
        inspectorName: String? = nil,
        location: String? = nil,
        scheduledDate: CalendarDay? = nil,
        totalCheckPoints: Int = 0,
        passedCheckPoints: Int = 0,
        failedCheckPoints: Int = 0,
        defectsFound: Int = 0
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.status = status
        self.result = result
        self.type = type
        self.category = category
        self.projectName = projectName
        self.inspectorName = inspectorName
        self.location = location
        self.scheduledDate = scheduledDate
        self.totalCheckPoints = totalCheckPoints
        self.passedCheckPoints = passedCheckPoints
        self.failedCheckPoints = failedCheckPoints
        self.defectsFound = defectsFound
    }

    /// The share of assessed check points that passed, 0 to 100. Not
    /// applicable and not done are left out, as echno-web scores it.
    public var compliance: Int {
        Inspection.compliance(passed: passedCheckPoints, failed: failedCheckPoints)
    }
}

extension InspectionSummary {
    static let dtoName = "InspectionSummaryDto"

    /// Maps a list row. Identity, title, status and type are invariants: the
    /// document marks each as never null. A status or type the app does not
    /// know fails the row by name, the same as everywhere else.
    init(_ dto: Components.Schemas.InspectionSummaryDto) throws {
        let name = Self.dtoName
        let status = try require(dto.status, "status", in: name)
        guard let mappedStatus = InspectionStatus(rawValue: status.rawValue) else {
            throw MappingError.unrecognised(status.rawValue, field: "status", in: name)
        }
        let type = try require(dto._type, "type", in: name)
        guard let mappedType = InspectionType(rawValue: type.rawValue) else {
            throw MappingError.unrecognised(type.rawValue, field: "type", in: name)
        }
        self.init(
            id: try require(dto.id, "id", in: name),
            number: dto.inspectionNumber ?? "",
            title: try require(dto.title, "title", in: name),
            status: mappedStatus,
            result: dto.result.flatMap { InspectionResult(rawValue: $0.rawValue) },
            type: mappedType,
            category: dto.category.flatMap { InspectionCategory(rawValue: $0.rawValue) },
            projectName: dto.projectName,
            inspectorName: dto.inspectorName,
            location: dto.location,
            scheduledDate: CalendarDay(dto.scheduledDate),
            totalCheckPoints: Int(dto.totalCheckPoints ?? 0),
            passedCheckPoints: Int(dto.passedCheckPoints ?? 0),
            failedCheckPoints: Int(dto.failedCheckPoints ?? 0),
            defectsFound: Int(dto.defectsFound ?? 0)
        )
    }
}

extension InspectionSummary {
    /// The list row for an inspection the screen has open, so a change made
    /// there shows in the list without a reload.
    public init(_ inspection: Inspection) {
        self.init(
            id: inspection.id,
            number: inspection.number,
            title: inspection.title,
            status: inspection.status,
            result: inspection.result,
            type: inspection.type,
            category: inspection.category,
            projectName: inspection.projectName,
            inspectorName: inspection.inspectorName,
            location: inspection.location,
            scheduledDate: inspection.scheduledDate,
            totalCheckPoints: inspection.checkItems.count,
            passedCheckPoints: inspection.checkItems.count { $0.status == .passed },
            failedCheckPoints: inspection.checkItems.count { $0.status == .failed },
            defectsFound: inspection.defects.count
        )
    }
}

extension Page where Item == InspectionSummary {
    /// Maps a page of inspection rows, read the way ``Page`` reads projects.
    init(_ dto: Components.Schemas.PageInspectionSummaryDto) throws {
        self.init(
            items: try (dto.content ?? []).map(InspectionSummary.init),
            number: Int(dto.number ?? 0),
            hasMore: dto.last == false,
            totalCount: dto.totalElements.map(Int.init)
        )
    }
}

/// What the inspection list is narrowed to. Every field left `nil` is no
/// narrowing; the backend applies them together.
public struct InspectionFilter: Sendable, Hashable {
    public var status: InspectionStatus?
    public var result: InspectionResult?
    public var category: InspectionCategory?
    public var type: InspectionType?
    public var projectID: Int64?
    /// Matched by the backend against the title, number and location.
    public var search: String
    /// Scheduled on or after this day.
    public var from: CalendarDay?
    /// Scheduled on or before this day.
    public var to: CalendarDay?

    public init(
        status: InspectionStatus? = nil,
        result: InspectionResult? = nil,
        category: InspectionCategory? = nil,
        type: InspectionType? = nil,
        projectID: Int64? = nil,
        search: String = "",
        from: CalendarDay? = nil,
        to: CalendarDay? = nil
    ) {
        self.status = status
        self.result = result
        self.category = category
        self.type = type
        self.projectID = projectID
        self.search = search
        self.from = from
        self.to = to
    }

    /// The search as sent: trimmed, and `nil` when blank, because an empty
    /// search asks the backend a different question from none.
    public var trimmedSearch: String? {
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// How many narrowings other than the search are set, for a badge on the
    /// filter button.
    public var activeCount: Int {
        [status != nil, result != nil, category != nil, type != nil, projectID != nil, from != nil || to != nil]
            .count(where: { $0 })
    }

    /// Whether anything at all narrows the list.
    public var isEmpty: Bool { activeCount == 0 && trimmedSearch == nil }
}
