import Foundation
import Observation

/// What ``OrganizationStore`` needs from a service.
public protocol OrganizationLoading: Sendable {
    func organizations(forUser id: Int64) async throws -> [Organization]
}

extension OrganizationService: OrganizationLoading {}

/// Holds the user's organizations, and which one the app is acting in.
///
/// Follows the shape ``UserStore`` establishes: `@Observable`, `@MainActor`,
/// the store owns data and the view owns feedback, reads de-duplicated.
///
/// The one rule specific to this store is that **selection is restricted to
/// what was loaded**. `X-Organization-Id` is a tenant boundary, and a store
/// that accepted any id would be one bad call site away from sending a header
/// the signed-in user is not entitled to — see `CLAUDE.md` § Security.
@Observable
@MainActor
public final class OrganizationStore {

    /// Everything the user belongs to, once loaded.
    public private(set) var organizations: [Organization] = []

    /// The organization the app is acting in, or `nil` while it is undecided.
    ///
    /// `nil` with a non-empty ``organizations`` is not a bug: it means the user
    /// belongs to several and has not been asked yet.
    public private(set) var selected: Organization?

    public private(set) var isLoading = false

    /// Whether the memberships have been fetched at least once this session.
    ///
    /// An empty ``organizations`` means two different things — not asked yet,
    /// and asked and a member of nothing — and only the second should send a
    /// user to the join screen. See ``gate(profileFailed:)``.
    public private(set) var hasLoaded = false

    /// The last failure, for a view to present. Cleared when a load starts.
    public private(set) var error: (any Error)?

    private let loader: any OrganizationLoading

    /// Bumped by every load and by every write that does not come from one
    /// (``adopt(_:)``, ``clear()``), so a load that has been overtaken cannot
    /// write its result afterwards — the rule ``UserStore`` follows.
    private var generation = 0

    public init(loader: any OrganizationLoading) {
        self.loader = loader
    }

    /// Loads the memberships if they have not been loaded already.
    ///
    /// - Parameter preferred: `User.defaultOrganizationID`, used to resolve the
    ///   selection — see ``Organization/selection(from:preferring:)``.
    public func load(forUser userID: Int64, preferring preferred: Int64?) async {
        guard !isLoading, organizations.isEmpty else { return }
        await fetch(userID: userID, preferred: preferred)
    }

    /// Loads again regardless of what is cached — what pull-to-refresh calls.
    ///
    /// Keeps the current selection while it is still a membership, so a
    /// refresh does not ask someone to choose an organization they already
    /// chose. Overtakes a load already running rather than racing it.
    public func reload(forUser userID: Int64, preferring preferred: Int64?) async {
        await fetch(userID: userID, preferred: preferred)
    }

    private func fetch(userID: Int64, preferred: Int64?) async {
        generation &+= 1
        let started = generation
        isLoading = true
        error = nil

        let result: Result<[Organization], any Error>
        do {
            result = .success(try await loader.organizations(forUser: userID))
        } catch {
            result = .failure(error)
        }

        // Overtaken while suspended — by a join, a sign-out or a newer load.
        // The result describes memberships as they were, and the loading flag
        // now belongs to whatever came after, so neither is touched.
        guard started == generation else { return }

        switch result {
        case .success(let loaded):
            organizations = loaded
            hasLoaded = true
            selected = Organization.selection(
                from: loaded,
                preferring: preferred,
                keeping: selected?.id
            )
        case .failure(let failure):
            error = failure
        }
        isLoading = false
    }

    /// Acts in the organization with this id, if the user belongs to it.
    ///
    /// An id that is not in ``organizations`` is ignored rather than stored.
    /// The alternative is a tenant header for a membership that does not exist.
    public func select(id: Int64) {
        guard let match = organizations.first(where: { $0.id == id }) else { return }
        selected = match
    }

    /// Takes on an organization the user has just joined, and acts in it.
    ///
    /// Adding and selecting are one operation on purpose. ``select(id:)``
    /// ignores an id that is not in ``organizations``, which is what keeps the
    /// tenant boundary honest, so a caller that appended and then selected
    /// would work only by accident of ordering. This is the one case where a
    /// membership is known to be real without having been loaded: the server
    /// granted it in the same response.
    ///
    /// Selecting is not presumption. The user chose this organization by
    /// redeeming a code for it; asking them to pick it again afterwards would
    /// be asking twice.
    ///
    /// - Note: Idempotent. A reload may have already brought the organization
    ///   in, and both paths want it present exactly once.
    public func adopt(_ organization: Organization) {
        // A load already running started before the join, so its list lacks
        // this organization; letting it land would drop the membership the
        // server just granted and re-resolve the selection away from it.
        invalidateLoadInFlight()
        if let index = organizations.firstIndex(where: { $0.id == organization.id }) {
            organizations[index] = organization
        } else {
            organizations.append(organization)
        }
        selected = organization
        // A load that failed before the join should not leave its message on
        // screen underneath a membership that is now present.
        error = nil
    }

    /// Drops everything, and invalidates any load still in flight.
    ///
    /// Called on sign-out. Without the generation bump, a response that arrived
    /// after the next sign-in would repopulate the previous user's tenants.
    public func clear() {
        invalidateLoadInFlight()
        organizations = []
        selected = nil
        error = nil
        hasLoaded = false
    }

    /// Discards any load already running, so its result cannot land afterwards.
    private func invalidateLoadInFlight() {
        generation &+= 1
        isLoading = false
    }
}
