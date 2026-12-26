import Foundation
import EchnoAPI

/// One inspection in full: what it is, its checklist and what was found.
///
/// Read from `GET /api/v1/inspections/{id}` (`InspectionDto`). Every write on
/// an inspection answers the whole inspection again, so a screen replaces its
/// copy with the answer rather than patching it.
public struct Inspection: Sendable, Hashable, Identifiable {
    public let id: String
    public let number: String
    public let title: String
    public let status: InspectionStatus
    public let result: InspectionResult?
    public let type: InspectionType
    public let category: InspectionCategory?
    public let projectID: Int64?
    public let projectName: String?
    public let inspectorID: Int64?
    public let inspectorName: String?
    public let location: String?
    public let areaInspected: String?
    public let scheduledDate: CalendarDay?
    public let scheduledTime: String?
    public let riskLevel: RiskLevel?
    public let tradeName: String?
    /// Increases on every save. Sent back with a save so that one made from an
    /// out-of-date copy is refused with 409 instead of overwriting.
    public let version: Int64?
    public let checkItems: [CheckItem]
    public let defects: [Defect]

    public init(
        id: String,
        number: String,
        title: String,
        status: InspectionStatus,
        result: InspectionResult? = nil,
        type: InspectionType,
        category: InspectionCategory? = nil,
        projectID: Int64? = nil,
        projectName: String? = nil,
        inspectorID: Int64? = nil,
        inspectorName: String? = nil,
        location: String? = nil,
        areaInspected: String? = nil,
        scheduledDate: CalendarDay? = nil,
        scheduledTime: String? = nil,
        riskLevel: RiskLevel? = nil,
        tradeName: String? = nil,
        version: Int64? = nil,
        checkItems: [CheckItem] = [],
        defects: [Defect] = []
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.status = status
        self.result = result
        self.type = type
        self.category = category
        self.projectID = projectID
        self.projectName = projectName
        self.inspectorID = inspectorID
        self.inspectorName = inspectorName
        self.location = location
        self.areaInspected = areaInspected
        self.scheduledDate = scheduledDate
        self.scheduledTime = scheduledTime
        self.riskLevel = riskLevel
        self.tradeName = tradeName
        self.version = version
        self.checkItems = checkItems
        self.defects = defects
    }

    /// One check point on the checklist and what was recorded against it.
    public struct CheckItem: Sendable, Hashable, Identifiable {
        public let id: String
        /// The checklist section it sits under.
        public let category: String
        /// What is checked.
        public let checkPoint: String
        public let status: CheckItemStatus
        public let remarks: String?
        public let measurement: String?
        public let expectedValue: String?
        public let tolerance: String?
        public let specification: String?
        public let acceptanceCriterion: String?
        /// Whether a passed or failed answer needs at least one photo before
        /// the inspection can be submitted.
        public let photosRequired: Bool
        public let photos: [Photo]

        public init(
            id: String,
            category: String,
            checkPoint: String,
            status: CheckItemStatus,
            remarks: String? = nil,
            measurement: String? = nil,
            expectedValue: String? = nil,
            tolerance: String? = nil,
            specification: String? = nil,
            acceptanceCriterion: String? = nil,
            photosRequired: Bool = false,
            photos: [Photo] = []
        ) {
            self.id = id
            self.category = category
            self.checkPoint = checkPoint
            self.status = status
            self.remarks = remarks
            self.measurement = measurement
            self.expectedValue = expectedValue
            self.tolerance = tolerance
            self.specification = specification
            self.acceptanceCriterion = acceptanceCriterion
            self.photosRequired = photosRequired
            self.photos = photos
        }

        /// Whether this answer still needs a photo: a passed or failed check
        /// point marked photo-required with none. The server's rule on
        /// submission, applied here first so the inspector is told before.
        /// The reason ``problem`` gives for a missing required photo.
        public static let missingPhotoReason = "Add a photo of this check point before submitting."

        public var isMissingRequiredPhoto: Bool {
            photosRequired && (status == .passed || status == .failed) && photos.isEmpty
        }

        /// What stops this check point from being submitted, or `nil`. The
        /// same checks echno-web makes, in the same order.
        public var problem: String? {
            let hasRemark = !(remarks?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            switch status {
            case .pending: return "Record an outcome for this check point."
            case .failed where !hasRemark: return "Say what was wrong before failing this check point."
            case .notDone where !hasRemark: return "Say why this check point was not carried out."
            default: return isMissingRequiredPhoto ? Self.missingPhotoReason : nil
            }
        }
    }

    /// Something found wrong during the inspection.
    public struct Defect: Sendable, Hashable, Identifiable {
        public let id: String
        public let description: String
        public let correctiveAction: String
        public let severity: DefectSeverity?
        public let status: DefectStatus?
        public let location: String?
        public let responsibleParty: String?
        public let targetDate: CalendarDay?
        public let photos: [Photo]

        public init(
            id: String,
            description: String,
            correctiveAction: String,
            severity: DefectSeverity? = nil,
            status: DefectStatus? = nil,
            location: String? = nil,
            responsibleParty: String? = nil,
            targetDate: CalendarDay? = nil,
            photos: [Photo] = []
        ) {
            self.id = id
            self.description = description
            self.correctiveAction = correctiveAction
            self.severity = severity
            self.status = status
            self.location = location
            self.responsibleParty = responsibleParty
            self.targetDate = targetDate
            self.photos = photos
        }
    }

    /// A stored photo: the key the backend files it under, which a removal
    /// names, and a short-lived address to show it from, when there is one.
    public struct Photo: Sendable, Hashable, Identifiable {
        public let key: String
        public let url: URL?

        public init(key: String, url: URL?) {
            self.key = key
            self.url = url
        }

        public var id: String { key }
    }

    // MARK: Derived

    /// The check points grouped by section, in the order the checklist has
    /// them. A section with no name is grouped as "General".
    public var sections: [(name: String, items: [CheckItem])] {
        var order: [String] = []
        var grouped: [String: [CheckItem]] = [:]
        for item in checkItems {
            let name = item.category.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = name.isEmpty ? "General" : name
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(item)
        }
        return order.map { ($0, grouped[$0] ?? []) }
    }

    /// How many check points have an answer.
    public var answeredCount: Int { checkItems.count { $0.status != .pending } }

    /// The share of assessed check points that passed, 0 to 100.
    public var compliance: Int {
        Self.compliance(
            passed: checkItems.count { $0.status == .passed },
            failed: checkItems.count { $0.status == .failed }
        )
    }

    /// How many defects are critical. Any one fails the inspection.
    public var criticalDefects: Int { defects.count { $0.severity == .critical } }

    /// The verdict submitting now would record.
    public var suggestedResult: InspectionResult {
        .from(compliance: compliance, criticalDefects: criticalDefects)
    }

    /// The check points that stop a submission, each with why.
    public var problems: [(item: CheckItem, reason: String)] {
        checkItems.compactMap { item in item.problem.map { (item, $0) } }
    }

    /// Whether the checklist can be recorded against: not concluded yet.
    public var isEditable: Bool { !status.isConcluded }

    /// The check points that need a photo before submitting, in checklist
    /// order: passed or failed, marked photo-required, with none.
    public var missingPhotoItems: [CheckItem] { checkItems.filter(\.isMissingRequiredPhoto) }

    /// Why a submission would be refused for missing photos, worded as the
    /// server words its refusal (422 "Photos Missing"), so the inspector reads
    /// the same sentence whichever side stops it. `nil` when none is missing.
    public var missingPhotoMessage: String? {
        let missing = checkItems.enumerated().filter { $0.element.isMissingRequiredPhoto }
        guard !missing.isEmpty else { return nil }
        let named = 5
        let labels = missing.prefix(named).map { index, item in
            let category = item.category.trimmingCharacters(in: .whitespaces).isEmpty ? "Uncategorised" : item.category
            let point = item.checkPoint.trimmingCharacters(in: .whitespaces).isEmpty ? "check point \(index + 1)" : item.checkPoint
            return "\(category) / \(point)"
        }
        var message =
            "Inspection \(number) cannot be submitted: \(missing.count)"
            + (missing.count == 1 ? " check point needs" : " check points need")
            + " a photo. Add at least one photo to each: "
            + labels.joined(separator: "; ")
        if missing.count > named { message += "; and \(missing.count - named) more" }
        return message + "."
    }

    /// Passed over passed plus failed, rounded, as echno-web scores it. Zero
    /// when nothing has been assessed.
    static func compliance(passed: Int, failed: Int) -> Int {
        let assessed = passed + failed
        guard assessed > 0 else { return 0 }
        return Int((Double(passed) / Double(assessed) * 100).rounded())
    }
}

extension Inspection {
    static let dtoName = "InspectionDto"

    /// Maps an inspection in full. A check point or defect the app cannot read
    /// fails the inspection by name rather than dropping out of the list,
    /// because a checklist missing a row would be submitted short.
    init(_ dto: Components.Schemas.InspectionDto) throws {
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
            projectID: dto.projectId,
            projectName: dto.projectName,
            inspectorID: dto.inspectorId,
            inspectorName: dto.inspectorName,
            location: dto.location,
            areaInspected: dto.areaInspected,
            scheduledDate: CalendarDay(dto.scheduledDate),
            scheduledTime: dto.scheduledTime,
            riskLevel: dto.riskLevel.flatMap { RiskLevel(rawValue: $0.rawValue) },
            tradeName: dto.tradeName,
            version: dto.version,
            checkItems: try (dto.checkItems ?? []).map(CheckItem.init),
            defects: try (dto.defects ?? []).map(Defect.init)
        )
    }
}

extension Inspection.CheckItem {
    static let dtoName = "InspectionCheckItemDto"

    init(_ dto: Components.Schemas.InspectionCheckItemDto) throws {
        let name = Self.dtoName
        let status = dto.status?.rawValue ?? CheckItemStatus.pending.rawValue
        guard let mappedStatus = CheckItemStatus(rawValue: status) else {
            throw MappingError.unrecognised(status, field: "status", in: name)
        }
        self.init(
            id: try require(dto.id, "id", in: name),
            category: dto.category ?? "",
            checkPoint: try require(dto.checkPoint, "checkPoint", in: name),
            status: mappedStatus,
            remarks: dto.remarks,
            measurement: dto.measurement,
            expectedValue: dto.expectedValue,
            tolerance: dto.tolerance,
            specification: dto.specification,
            acceptanceCriterion: dto.acceptanceCriterion,
            photosRequired: dto.photosRequired ?? false,
            photos: Inspection.Photo.pair(keys: dto.photos, urls: dto.photoUrls)
        )
    }
}

extension Inspection.Defect {
    static let dtoName = "InspectionDefectDto"

    init(_ dto: Components.Schemas.InspectionDefectDto) throws {
        self.init(
            id: try require(dto.id, "id", in: Self.dtoName),
            description: dto.description ?? "",
            correctiveAction: dto.correctiveAction ?? "",
            severity: dto.severity.flatMap { DefectSeverity(rawValue: $0.rawValue) },
            status: dto.status.flatMap { DefectStatus(rawValue: $0.rawValue) },
            location: dto.location,
            responsibleParty: dto.responsibleParty,
            targetDate: CalendarDay(dto.targetDate),
            photos: Inspection.Photo.pair(keys: dto.photos, urls: dto.photoUrls)
        )
    }
}

extension Inspection.Photo {
    /// Pairs each stored key with its display address. The backend sends the
    /// two lists in the same order and of the same length; a missing address
    /// leaves the photo listed, without a picture, rather than unlisted.
    static func pair(keys: [String]?, urls: [String]?) -> [Inspection.Photo] {
        let urls = urls ?? []
        return (keys ?? []).enumerated().compactMap { index, key in
            guard !key.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return Inspection.Photo(key: key, url: index < urls.count ? URL(string: urls[index]) : nil)
        }
    }
}
