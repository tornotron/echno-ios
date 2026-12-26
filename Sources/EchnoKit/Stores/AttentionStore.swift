import Foundation
import Observation

/// Where ``AttentionStore`` gets its figures. ``AttentionService`` in the
/// app; a stub in tests and previews.
public protocol AttentionLoading: Sendable {
    func pendingLeaveApprovals() async throws -> Int
    func pendingAttendanceApprovals() async throws -> Int
    func expiringDocuments(withinDays: Int) async throws -> Int
}

extension AttentionService: AttentionLoading {}

/// What waits on the signed-in user, for Home's Needs Attention.
///
/// The figures are asked for together and land one by one, each on its own:
///
/// - **Counted**, it shows.
/// - **A 403** is no such queue for this user, not a failure. Also on a
///   reload: a role that changed is an answer.
/// - **Any other failure** marks the figure failed, unless a reload finds it
///   already counted; then the figure stays.
/// - **Cancelled**, it stays as it was, and the next ``load()`` asks again.
///
/// Tenant-scoped: the queues are the user's in one organization, so the
/// session clears this on sign-out and when the organization changes, and a
/// load running then cannot land afterwards.
@Observable
@MainActor
public final class AttentionStore {

    /// The figures, and what Home makes of them.
    public private(set) var attention = Attention()

    private let loader: any AttentionLoading
    private var inFlight = false
    private var generation = 0

    public init(loader: any AttentionLoading) {
        self.loader = loader
    }

    /// Counts every figure not yet had: on its way, or failed. Safe to call
    /// from every view's `.task`.
    public func load() async {
        let missing = AttentionKind.allCases.filter {
            attention.figures[$0] == .loading || attention.figures[$0] == .failed
        }
        guard !missing.isEmpty, !inFlight else { return }
        await fetch(missing, keep: false)
    }

    /// Counts every figure again, for pull-to-refresh.
    public func reload() async {
        await fetch(AttentionKind.allCases, keep: true)
    }

    /// Forgets the figures, and discards any load in flight.
    public func clear() {
        generation &+= 1
        inFlight = false
        attention = Attention()
    }

    private func fetch(_ kinds: [AttentionKind], keep: Bool) async {
        let generation = self.generation
        inFlight = true
        await withTaskGroup(of: Void.self) { group in
            for kind in kinds {
                group.addTask { await self.count(kind, generation: generation, keep: keep) }
            }
        }
        guard generation == self.generation else { return }
        inFlight = false
    }

    private func count(_ kind: AttentionKind, generation: Int, keep: Bool) async {
        let result = await Self.figure(kind, from: loader)
        guard generation == self.generation else { return }
        let current = attention.figures[kind]
        let next: AttentionFigure? =
            switch result {
            case .success(let count):
                .ready(count)
            case .failure(let error) where ProjectStore.isCancellation(error):
                nil
            case .failure(let error) where (error as? APIError)?.status == 403:
                .noAccess
            case .failure:
                if keep, case .ready = current { nil } else { .failed }
            }
        if let next { attention = attention.with(kind, next) }
    }

    /// One figure, asked for off the main actor.
    private nonisolated static func figure(
        _ kind: AttentionKind,
        from loader: any AttentionLoading
    ) async -> Result<Int, any Error> {
        do {
            let count =
                switch kind {
                case .leaveApprovals: try await loader.pendingLeaveApprovals()
                case .attendanceApprovals: try await loader.pendingAttendanceApprovals()
                case .expiringDocuments: try await loader.expiringDocuments(withinDays: Attention.expiringWithinDays)
                }
            return .success(count)
        } catch {
            return .failure(error)
        }
    }
}

extension AttentionStore: TenantScopedStore {}
