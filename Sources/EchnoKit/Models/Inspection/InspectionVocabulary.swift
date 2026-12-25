import Foundation

// The words the inspections module is made of, as the backend spells them on
// the wire. Each raw value is the backend's own (`in-progress`, `qa-qc`), so a
// mapping is `init(rawValue:)` on the generated enum's raw value, and a test
// holds every case against openapi.json.

/// Where an inspection stands in its lifecycle. The backend's `status`.
public enum InspectionStatus: String, CaseIterable, Sendable, Hashable {
    case scheduled
    case inProgress = "in-progress"
    case completed
    case failed
    case passed
    case passedWithRemarks = "passed-with-remarks"
    case cancelled
    /// Proposed by the compliance generator and not yet accepted.
    case suggested

    public var label: String {
        switch self {
        case .scheduled: "Scheduled"
        case .inProgress: "In Progress"
        case .completed: "Completed"
        case .failed: "Failed"
        case .passed: "Passed"
        case .passedWithRemarks: "Passed with Remarks"
        case .cancelled: "Cancelled"
        case .suggested: "Suggested"
        }
    }

    public var tone: Tone {
        switch self {
        case .scheduled, .suggested: .warning
        case .inProgress: .info
        case .completed, .passed: .success
        case .passedWithRemarks: .warning
        case .failed: .danger
        case .cancelled: .neutral
        }
    }

    /// Whether the inspection has been concluded, so its record is history
    /// and no longer a form. The same set echno-web locks.
    public var isConcluded: Bool {
        switch self {
        case .completed, .passed, .passedWithRemarks, .failed, .cancelled: true
        case .scheduled, .inProgress, .suggested: false
        }
    }
}

/// The verdict an inspection reached. The backend's `result`.
public enum InspectionResult: String, CaseIterable, Sendable, Hashable {
    case passed
    case failed
    case passedWithRemarks = "passed-with-remarks"
    case pending

    public var label: String {
        switch self {
        case .passed: "Passed"
        case .failed: "Failed"
        case .passedWithRemarks: "Passed with Remarks"
        case .pending: "Pending"
        }
    }

    public var tone: Tone {
        switch self {
        case .passed: .success
        case .failed: .danger
        case .passedWithRemarks: .warning
        case .pending: .neutral
        }
    }

    /// The verdict a completed checklist earns: failed on any critical defect,
    /// else by the share of assessed check points that passed. The rule
    /// echno-web applies (`resultFromCompliance`), so both clients conclude an
    /// inspection the same way.
    public static func from(compliance percentage: Int, criticalDefects: Int) -> InspectionResult {
        if criticalDefects > 0 { return .failed }
        if percentage >= 95 { return .passed }
        if percentage >= 80 { return .passedWithRemarks }
        return .failed
    }
}

/// What kind of inspection it is. The backend's `type`.
public enum InspectionType: String, CaseIterable, Sendable, Hashable, Identifiable {
    case safety
    case quality
    case progress
    case final
    case structural
    case electrical
    case plumbing
    case finishing
    case compliance

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .safety: "Safety"
        case .quality: "Quality"
        case .progress: "Progress"
        case .final: "Final"
        case .structural: "Structural"
        case .electrical: "Electrical"
        case .plumbing: "Plumbing"
        case .finishing: "Finishing"
        case .compliance: "Compliance"
        }
    }
}

/// The top-level grouping an inspection belongs to. The backend's `category`.
public enum InspectionCategory: String, CaseIterable, Sendable, Hashable, Identifiable {
    case safety
    case qaQc = "qa-qc"
    case compliance
    case other

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .safety: "Safety"
        case .qaQc: "QA/QC"
        case .compliance: "Compliance"
        case .other: "Other"
        }
    }
}

/// The outcome recorded at one check point. The backend's check item `status`.
public enum CheckItemStatus: String, CaseIterable, Sendable, Hashable, Identifiable {
    case pending
    case passed
    case failed
    case notApplicable = "not-applicable"
    /// Could not be carried out; needs a remark saying why.
    case notDone = "not-done"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .pending: "Pending"
        case .passed: "Pass"
        case .failed: "Fail"
        case .notApplicable: "N/A"
        case .notDone: "Not Done"
        }
    }

    public var tone: Tone {
        switch self {
        case .pending: .neutral
        case .passed: .success
        case .failed: .danger
        case .notApplicable: .neutral
        case .notDone: .warning
        }
    }

    /// The outcomes an inspector picks between, in the order they show.
    public static let answers: [CheckItemStatus] = [.passed, .failed, .notApplicable, .notDone]
}

/// How serious a defect or an NCR is.
public enum DefectSeverity: String, CaseIterable, Sendable, Hashable, Identifiable {
    case critical
    case major
    case minor

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .critical: "Critical"
        case .major: "Major"
        case .minor: "Minor"
        }
    }

    public var tone: Tone {
        switch self {
        case .critical: .danger
        case .major: .warning
        case .minor: .neutral
        }
    }
}

/// Where a defect stands. The backend's defect `status`.
public enum DefectStatus: String, CaseIterable, Sendable, Hashable {
    case open
    case inProgress = "in-progress"
    case resolved
    case verified

    public var label: String {
        switch self {
        case .open: "Open"
        case .inProgress: "In Progress"
        case .resolved: "Resolved"
        case .verified: "Verified"
        }
    }

    public var tone: Tone {
        switch self {
        case .open: .danger
        case .inProgress: .info
        case .resolved, .verified: .success
        }
    }
}

/// How risky the inspected work is. The backend's `riskLevel`.
public enum RiskLevel: String, CaseIterable, Sendable, Hashable {
    case low
    case medium
    case high
    case critical

    public var label: String {
        switch self {
        case .low: "Low Risk"
        case .medium: "Medium Risk"
        case .high: "High Risk"
        case .critical: "Critical Risk"
        }
    }
}

/// A calendar date the backend sends as `yyyy-MM-dd`, with no time or zone.
///
/// Kept as its components rather than a `Date`: a scheduled day read as UTC
/// midnight shows as the previous day west of Greenwich, and the field means
/// the day on site whatever the phone's zone.
public struct CalendarDay: Sendable, Hashable, Comparable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Reads `2026-08-25`. `nil` for anything else.
    public init?(_ text: String?) {
        guard let text else { return nil }
        let parts = text.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// The day `date` falls on in `calendar`'s zone.
    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// As the backend reads it: `2026-08-25`.
    public var wireValue: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Noon on the day in `calendar`'s zone, for formatting and date pickers.
    public func date(in calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}
