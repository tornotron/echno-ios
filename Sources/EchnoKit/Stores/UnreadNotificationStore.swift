import Foundation
import Observation

/// Where ``UnreadNotificationStore`` gets the count. ``NotificationService``
/// in the app; a stub in tests and previews.
public protocol UnreadCountLoading: Sendable {
    func unreadCount() async throws -> Int
}

extension NotificationService: UnreadCountLoading {}

/// The user's unread notification count, as last known, shared by every
/// screen that shows it: the bell on Home and the Notifications tab.
///
/// Whoever reads the count, or marks notifications read, tells it here, so
/// the bell follows the inbox without asking the server again, as Android's
/// `UnreadNotifications` does.
///
/// - **Unknown** (`nil`) until read, and when the user has no inbox in the
///   organization (a 403): the bell shows no number either way.
/// - **Any other failure** keeps the count shown, and the next ``load()``
///   asks again.
/// - **Fresh for a minute**: ``load()`` from Home's `.task` asks the server
///   no more often than that. ``reload()`` always asks.
///
/// Tenant-scoped: the count is the user's in one organization, so the session
/// clears it on sign-out and when the organization changes, and a load
/// running then cannot land afterwards.
@Observable
@MainActor
public final class UnreadNotificationStore {

    /// How long a count read from the server stays fresh.
    public static let freshFor: TimeInterval = 60

    /// The unread count, `nil` while unknown or with no inbox.
    public private(set) var count: Int?

    private let loader: any UnreadCountLoading
    private let now: @Sendable () -> Date
    private var loadedAt: Date?
    private var isLoading = false
    private var generation = 0

    public init(loader: any UnreadCountLoading, now: @escaping @Sendable () -> Date = Date.init) {
        self.loader = loader
        self.now = now
    }

    /// Reads the count unless one read in the last minute is held, or a read
    /// is on its way. Safe to call from every view's `.task`.
    public func load() async {
        if let loadedAt, now().timeIntervalSince(loadedAt) < Self.freshFor { return }
        guard !isLoading else { return }
        await fetch()
    }

    /// Reads the count, for pull-to-refresh and after the inbox reloads.
    public func reload() async {
        await fetch()
    }

    /// `marked` notifications were marked read. Nothing to do while the count
    /// is unknown.
    public func markedRead(_ marked: Int) {
        guard let count else { return }
        self.count = max(0, count - marked)
    }

    /// Every notification was marked read.
    public func allRead() {
        guard count != nil else { return }
        count = 0
    }

    /// Forgets the count, and discards any read in flight.
    public func clear() {
        generation &+= 1
        isLoading = false
        loadedAt = nil
        count = nil
    }

    private func fetch() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        let result = await Self.read(from: loader)
        guard generation == self.generation else { return }
        isLoading = false
        switch result {
        case .success(let count):
            self.count = count
            loadedAt = now()
        case .failure(let error) where ProjectStore.isCancellation(error):
            break
        case .failure(let error) where (error as? APIError)?.status == 403:
            // No inbox here: an answer, held like a count.
            count = nil
            loadedAt = now()
        case .failure:
            // Keep what is shown; the next load asks again.
            break
        }
    }

    private nonisolated static func read(from loader: any UnreadCountLoading) async -> Result<Int, any Error> {
        do {
            return .success(try await loader.unreadCount())
        } catch {
            return .failure(error)
        }
    }
}

extension UnreadNotificationStore: TenantScopedStore {}
