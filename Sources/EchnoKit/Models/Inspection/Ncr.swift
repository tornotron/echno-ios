import Foundation
import EchnoAPI

/// Where a non-conformance report stands. The backend's NCR `status`.
public enum NcrStatus: String, CaseIterable, Sendable, Hashable, Identifiable {
    case open
    case assigned
    case correctiveActionComplete = "corrective-action-complete"
    case verified
    case closed
    case rejected
    case reopened

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .open: "Open"
        case .assigned: "Assigned"
        case .correctiveActionComplete: "Action Complete"
        case .verified: "Verified"
        case .closed: "Closed"
        case .rejected: "Rejected"
        case .reopened: "Reopened"
        }
    }

    public var tone: Tone {
        switch self {
        case .open, .reopened: .danger
        case .assigned: .info
        case .correctiveActionComplete: .warning
        case .verified, .closed: .success
        case .rejected: .warning
        }
    }

    /// The statuses this one may move to: the backend's `NcrStatus` lifecycle,
    /// so the screen offers only moves the server would accept.
    public var next: Set<NcrStatus> {
        switch self {
        case .open: [.assigned]
        case .assigned: [.correctiveActionComplete]
        case .correctiveActionComplete: [.verified, .rejected]
        case .verified: [.closed, .reopened]
        case .closed: [.reopened]
        case .rejected: [.assigned]
        case .reopened: [.assigned]
        }
    }

    /// Whether the NCR still asks something of someone.
    public var isOpen: Bool { self != .closed }
}

/// Whether an NCR is about quality or safety. Decides who may sign it off.
public enum NcrType: String, CaseIterable, Sendable, Hashable {
    case quality
    case safety

    public var label: String {
        switch self {
        case .quality: "Quality"
        case .safety: "Safety"
        }
    }
}

/// A non-conformance report: work found not to meet the specification, and
/// the corrective action taken on it.
///
/// Read from `GET /api/v1/ncrs` and `/ncrs/{id}` (`NcrDto`); every lifecycle
/// action answers the NCR again.
public struct Ncr: Sendable, Hashable, Identifiable {
    public let id: String
    public let number: String
    public let title: String
    public let description: String
    public let status: NcrStatus
    public let type: NcrType
    public let severity: DefectSeverity?
    public let inspectionID: String?
    public let inspectionNumber: String?
    public let inspectionTitle: String?
    public let projectName: String?
    public let raisedByName: String?
    public let siteEngineerID: Int64?
    public let siteEngineerName: String?
    public let targetDate: CalendarDay?
    public let correctiveActionRemarks: String?
    public let verificationRemarks: String?
    public let verifiedByName: String?
    public let closedByName: String?
    public let createdAt: Date?

    public init(
        id: String,
        number: String,
        title: String,
        description: String = "",
        status: NcrStatus,
        type: NcrType = .quality,
        severity: DefectSeverity? = nil,
        inspectionID: String? = nil,
        inspectionNumber: String? = nil,
        inspectionTitle: String? = nil,
        projectName: String? = nil,
        raisedByName: String? = nil,
        siteEngineerID: Int64? = nil,
        siteEngineerName: String? = nil,
        targetDate: CalendarDay? = nil,
        correctiveActionRemarks: String? = nil,
        verificationRemarks: String? = nil,
        verifiedByName: String? = nil,
        closedByName: String? = nil,
        createdAt: Date? = nil
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.description = description
        self.status = status
        self.type = type
        self.severity = severity
        self.inspectionID = inspectionID
        self.inspectionNumber = inspectionNumber
        self.inspectionTitle = inspectionTitle
        self.projectName = projectName
        self.raisedByName = raisedByName
        self.siteEngineerID = siteEngineerID
        self.siteEngineerName = siteEngineerName
        self.targetDate = targetDate
        self.correctiveActionRemarks = correctiveActionRemarks
        self.verificationRemarks = verificationRemarks
        self.verifiedByName = verifiedByName
        self.closedByName = closedByName
        self.createdAt = createdAt
    }

    /// Whether the target date has passed with the NCR still open.
    public func isOverdue(today: CalendarDay = CalendarDay(.now)) -> Bool {
        guard let targetDate, status.isOpen, status != .verified else { return false }
        return targetDate < today
    }
}

extension Ncr {
    static let dtoName = "NcrDto"

    init(_ dto: Components.Schemas.NcrDto) throws {
        let name = Self.dtoName
        let status = try require(dto.status, "status", in: name)
        guard let mappedStatus = NcrStatus(rawValue: status.rawValue) else {
            throw MappingError.unrecognised(status.rawValue, field: "status", in: name)
        }
        self.init(
            id: try require(dto.id, "id", in: name),
            number: dto.ncrNumber ?? "",
            title: try require(dto.title, "title", in: name),
            description: dto.description ?? "",
            status: mappedStatus,
            type: dto._type.flatMap { NcrType(rawValue: $0.rawValue) } ?? .quality,
            severity: dto.severity.flatMap { DefectSeverity(rawValue: $0.rawValue) },
            inspectionID: dto.inspectionId,
            inspectionNumber: dto.inspectionNumber,
            inspectionTitle: dto.inspectionTitle,
            projectName: dto.projectName,
            raisedByName: dto.raisedByName,
            siteEngineerID: dto.siteEngineerId,
            siteEngineerName: dto.siteEngineerName,
            targetDate: CalendarDay(dto.targetDate),
            correctiveActionRemarks: dto.correctiveActionRemarks,
            verificationRemarks: dto.verificationRemarks,
            verifiedByName: dto.verifiedByName,
            closedByName: dto.closedByName,
            createdAt: dto.createdAt
        )
    }
}

extension Page where Item == Ncr {
    init(_ dto: Components.Schemas.PageNcrDto) throws {
        self.init(
            items: try (dto.content ?? []).map(Ncr.init),
            number: Int(dto.number ?? 0),
            hasMore: dto.last == false,
            totalCount: dto.totalElements.map(Int.init)
        )
    }
}

/// What the NCR list is narrowed to.
public struct NcrFilter: Sendable, Hashable {
    public var status: NcrStatus?
    /// Only NCRs that still ask something of someone.
    public var openOnly: Bool
    /// The NCRs raised from one inspection.
    public var inspectionID: String?
    public var search: String

    public init(status: NcrStatus? = nil, openOnly: Bool = false, inspectionID: String? = nil, search: String = "") {
        self.status = status
        self.openOnly = openOnly
        self.inspectionID = inspectionID
        self.search = search
    }

    public var trimmedSearch: String? {
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// An NCR to raise, as the form collects it.
public struct NcrDraft: Sendable, Hashable, Identifiable {
    /// One draft per inspection and defect: what a sheet presenting it keys on.
    public var id: String { "\(inspectionID)/\(defectID ?? "")" }

    public var inspectionID: String
    public var defectID: String?
    public var title: String
    public var description: String
    public var severity: DefectSeverity?
    public var siteEngineerID: Int64?
    public var targetDate: CalendarDay?

    public init(
        inspectionID: String,
        defectID: String? = nil,
        title: String = "",
        description: String = "",
        severity: DefectSeverity? = nil,
        siteEngineerID: Int64? = nil,
        targetDate: CalendarDay? = nil
    ) {
        self.inspectionID = inspectionID
        self.defectID = defectID
        self.title = title
        self.description = description
        self.severity = severity
        self.siteEngineerID = siteEngineerID
        self.targetDate = targetDate
    }

    /// What the form must fix before it can be sent, by field.
    public var problems: [String: String] {
        var problems: [String: String] = [:]
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            problems["title"] = "Give the NCR a title."
        }
        if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            problems["description"] = "Describe the non-conformance."
        }
        return problems
    }
}
