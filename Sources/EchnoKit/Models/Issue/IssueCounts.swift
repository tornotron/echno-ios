import Foundation
import EchnoAPI

/// How many issues still need someone, and how many of those are stuck: Home's
/// Open Issues figure and its chip.
public struct IssueCounts: Sendable, Hashable {

    /// Issues that are not resolved or closed.
    public let open: Int

    /// Issues marked blocked. Counted in ``open`` too.
    public let blocked: Int

    public init(open: Int, blocked: Int) {
        self.open = open
        self.blocked = blocked
    }

    /// No issues.
    public static let none = IssueCounts(open: 0, blocked: 0)

    /// The counts of two projects together, for a site's figure.
    public static func + (lhs: IssueCounts, rhs: IssueCounts) -> IssueCounts {
        IssueCounts(open: lhs.open + rhs.open, blocked: lhs.blocked + rhs.blocked)
    }
}

extension IssueCounts {

    static let dtoName = "IssueStatsDto"

    /// The backend's `IssueStatus` names for issues that need nothing more.
    /// Everything else is open, including a status added after this was
    /// written: an issue shown that needs nothing is better than one hidden
    /// that does.
    static let finishedStatuses: Set<String> = ["resolved", "closed"]

    static let blockedStatus = "blocked"

    /// Maps `GET /api/v1/issues/web/stats`.
    ///
    /// Both fields are a Java record's, built from a count per status, so
    /// neither is ever null; a missing one is refused rather than read as no
    /// issues, which would look like good news. `byStatus` holds only the
    /// statuses that have issues.
    ///
    /// - Throws: ``MappingError`` naming the field when one is null.
    ///
    /// TODO(echno-backend#1130): a stopgap. What counts as open is decided
    /// here, from ``finishedStatuses``; read `open` and `blocked` from the
    /// response once the backend serves them.
    init(_ dto: Components.Schemas.IssueStatsDto) throws {
        let total = try require(dto.total, "total", in: Self.dtoName)
        let byStatus = try require(dto.byStatus, "byStatus", in: Self.dtoName).additionalProperties
        let finished =
            byStatus
            .filter { Self.finishedStatuses.contains($0.key) }
            .values.reduce(0, +)
        self.init(
            open: Int(clamping: max(total - finished, 0)),
            blocked: Int(clamping: byStatus[Self.blockedStatus] ?? 0)
        )
    }
}
