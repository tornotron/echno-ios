import Foundation

/// The things that can wait on the signed-in user, in the order Home lists
/// them.
public enum AttentionKind: Sendable, Hashable, CaseIterable {
    /// Asset documents (insurance, permits, fitness certificates) that have
    /// lapsed or lapse within ``Attention/expiringWithinDays`` days.
    case expiringDocuments
    /// Leave requests waiting on the user's decision.
    case leaveApprovals
    /// Attendance records waiting on the user's approval.
    case attendanceApprovals
}

/// Where one figure stands.
public enum AttentionFigure: Sendable, Hashable {
    /// Not in yet.
    case loading
    /// Counted.
    case ready(Int)
    /// The backend answered 403: the user has no such queue, for instance a
    /// role that approves nothing, or no employee record in the organization.
    /// Not a failure; there is nothing to say about it.
    case noAccess
    /// Could not be had, for any other reason.
    case failed
}

/// A row in Needs Attention: what is waiting, and how many.
public struct AttentionItem: Sendable, Hashable, Identifiable {
    public let kind: AttentionKind
    public let count: Int
    public var id: AttentionKind { kind }

    public init(kind: AttentionKind, count: Int) {
        self.kind = kind
        self.count = count
    }
}

/// What waits on the user, figure by figure, and what Home makes of it.
///
/// Each figure is its own request and fails on its own, so one queue the
/// backend cannot count does not hide the others.
public struct Attention: Sendable, Hashable {

    /// How far ahead an expiring document counts, in days.
    public static let expiringWithinDays = 7

    public let figures: [AttentionKind: AttentionFigure]

    /// Every figure on its way.
    public init() {
        self.init(figures: [:])
    }

    /// A figure missing from `figures` is on its way.
    public init(figures: [AttentionKind: AttentionFigure]) {
        self.figures = Dictionary(
            uniqueKeysWithValues: AttentionKind.allCases.map {
                ($0, figures[$0] ?? .loading)
            })
    }

    /// The queues with something in them, in ``AttentionKind``'s order.
    public var items: [AttentionItem] {
        AttentionKind.allCases.compactMap { kind in
            guard case .ready(let count) = figures[kind], count > 0 else { return nil }
            return AttentionItem(kind: kind, count: count)
        }
    }

    /// Some figure is still on its way.
    public var isLoading: Bool { figures.values.contains(.loading) }

    /// Some figure could not be had, so the list may be missing a row.
    public var isPartial: Bool { figures.values.contains(.failed) }

    /// Every figure is in and nothing is waiting: "nothing needs your
    /// attention" is true, not just unknown.
    public var isClear: Bool { items.isEmpty && !isLoading && !isPartial }

    /// The same, with `kind`'s figure replaced.
    public func with(_ kind: AttentionKind, _ figure: AttentionFigure) -> Attention {
        var figures = self.figures
        figures[kind] = figure
        return Attention(figures: figures)
    }
}

extension Attention {

    /// Reads a pending-approvals count.
    ///
    /// `GET /api/v1/leave-requests/pending-approvals/count` and its
    /// attendance twin answer `{"count": n}`, a `Map<String, Long>` the
    /// document describes only as a map. A map without `count` is refused,
    /// rather than read as an empty queue.
    ///
    /// - Throws: ``MappingError`` when `count` is missing.
    static func pendingCount(_ map: [String: Int64]) throws -> Int {
        Int(clamping: try require(map["count"], "count", in: "PendingApprovalCount"))
    }
}
