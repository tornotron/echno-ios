import Foundation

/// A new inspection, as the form collects it.
///
/// The backend needs a title, a type, a scheduled day and an inspector; the
/// project is what makes the inspection findable, so the form asks for it
/// too. Check points are optional: an inspection can be scheduled first and
/// its checklist filled in on the web.
public struct InspectionDraft: Sendable, Hashable {
    public var title: String
    public var type: InspectionType
    public var category: InspectionCategory?
    public var projectID: Int64?
    public var scheduledDate: CalendarDay
    public var inspectorID: Int64?
    public var location: String
    public var areaInspected: String
    public var checkPoints: [CheckPoint]

    /// One line of the checklist to create.
    public struct CheckPoint: Sendable, Hashable, Identifiable {
        public let id: UUID
        public var category: String
        public var checkPoint: String
        public var photosRequired: Bool

        public init(id: UUID = UUID(), category: String = "", checkPoint: String = "", photosRequired: Bool = false) {
            self.id = id
            self.category = category
            self.checkPoint = checkPoint
            self.photosRequired = photosRequired
        }

        /// Whether the line has been left empty, and is skipped.
        public var isBlank: Bool {
            checkPoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public init(
        title: String = "",
        type: InspectionType = .quality,
        category: InspectionCategory? = nil,
        projectID: Int64? = nil,
        scheduledDate: CalendarDay = CalendarDay(.now),
        inspectorID: Int64? = nil,
        location: String = "",
        areaInspected: String = "",
        checkPoints: [CheckPoint] = []
    ) {
        self.title = title
        self.type = type
        self.category = category
        self.projectID = projectID
        self.scheduledDate = scheduledDate
        self.inspectorID = inspectorID
        self.location = location
        self.areaInspected = areaInspected
        self.checkPoints = checkPoints
    }

    /// What the form must fix before it can be sent, by field.
    public var problems: [Field: String] {
        var problems: [Field: String] = [:]
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            problems[.title] = "Give the inspection a title."
        } else if title.count > 200 {
            problems[.title] = "Keep the title to 200 characters."
        }
        if projectID == nil { problems[.project] = "Choose the project." }
        if inspectorID == nil { problems[.inspector] = "Choose who inspects." }
        return problems
    }

    /// The fields ``problems`` can name.
    public enum Field: Hashable, Sendable {
        case title, project, inspector
    }

    /// The check points to send: blanks dropped, text trimmed, and a line with
    /// no section filed under "General", because the backend needs one.
    public var checkPointsToSend: [CheckPoint] {
        checkPoints.filter { !$0.isBlank }.map { line in
            let category = line.category.trimmingCharacters(in: .whitespacesAndNewlines)
            return CheckPoint(
                id: line.id,
                category: category.isEmpty ? "General" : category,
                checkPoint: line.checkPoint.trimmingCharacters(in: .whitespacesAndNewlines),
                photosRequired: line.photosRequired
            )
        }
    }
}

/// A photo picked on the device, ready to upload: its bytes, as JPEG, and
/// the name it is uploaded under.
public struct PhotoUpload: Sendable, Hashable {
    public let data: Data
    public let filename: String
    public let contentType: String

    public init(data: Data, filename: String, contentType: String = "image/jpeg") {
        self.data = data
        self.filename = filename
        self.contentType = contentType
    }
}

/// Why a submission was refused, as the server said it: its sentence, and
/// the check points it named, so the screen can point at each.
public struct SubmissionRefusal: Error, Sendable, Hashable, LocalizedError {
    /// The server's own sentence, shown as it is.
    public let message: String
    /// The stored ids of the check points named, where the server could
    /// report them.
    public let checkItemIDs: Set<String>
    /// The positions of the check points named, for those without an id.
    public let checkItemIndexes: Set<Int>
    /// Why each named row is highlighted.
    public let rowReason: String

    public init(message: String, checkItemIDs: Set<String> = [], checkItemIndexes: Set<Int> = [], rowReason: String) {
        self.message = message
        self.checkItemIDs = checkItemIDs
        self.checkItemIndexes = checkItemIndexes
        self.rowReason = rowReason
    }

    public var errorDescription: String? { message }

    /// Whether the refusal names `item`, at `index` in the checklist.
    public func names(_ item: Inspection.CheckItem, at index: Int) -> Bool {
        checkItemIDs.contains(item.id) || checkItemIndexes.contains(index)
    }
}
