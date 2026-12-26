import Foundation

/// Where a project stands. The backend's `status`.
public enum ProjectStatus: String, CaseIterable, Sendable, Hashable, Codable {
    case open
    case upcoming
    case approved
    case onHold
    case completed
    case closed
    case dropped
    case cancelled

    /// The word the web and Android apps use, in title case: a status is a
    /// label, not prose.
    public var label: String {
        switch self {
        case .open: "Open"
        case .upcoming: "Upcoming"
        case .approved: "Approved"
        case .onHold: "On Hold"
        case .completed: "Completed"
        case .closed: "Closed"
        case .dropped: "Dropped"
        case .cancelled: "Cancelled"
        }
    }

    /// Blue for work under way, amber for work waiting, green for done, plain
    /// for a project that ended otherwise. The same grouping as Android, so a
    /// status looks the same on both.
    public var tone: Tone {
        switch self {
        case .open, .approved: .info
        case .upcoming, .onHold: .warning
        case .completed: .success
        case .closed, .dropped, .cancelled: .neutral
        }
    }
}

/// What kind of construction a project is. The backend's `projectType`.
public enum ProjectType: String, CaseIterable, Sendable, Hashable {
    case residential = "RESIDENTIAL"
    case commercial = "COMMERCIAL"
    case industrial = "INDUSTRIAL"
    case infrastructure = "INFRASTRUCTURE"
    case institutional = "INSTITUTIONAL"
    case mixedUse = "MIXED_USE"
    case other = "OTHER"

    /// The type in title case.
    public var label: String {
        switch self {
        case .residential: "Residential"
        case .commercial: "Commercial"
        case .industrial: "Industrial"
        case .infrastructure: "Infrastructure"
        case .institutional: "Institutional"
        case .mixedUse: "Mixed Use"
        case .other: "Other"
        }
    }
}
