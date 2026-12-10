import Foundation

/// What a signed-in user sees before the app proper: echno-android's
/// organization picker.
///
/// The app cannot act without a tenant — `X-Organization-Id` scopes every
/// request — so between signing in and the tabs there is a step that does not
/// let the user past until one is chosen. Here rather than in a view because
/// the order of the checks is the whole decision, and getting it wrong sends an
/// established user to the join screen whenever the network drops.
public enum OrganizationGate: Equatable, Sendable {
    /// Waiting for the profile or the memberships.
    case loading
    /// Either could not be loaded, and nothing is chosen to fall back on.
    case failed
    /// Loaded, and a member of nothing: waiting for an invitation to be
    /// accepted, which the backend links on the next profile load.
    case join
    /// Loaded, in several, and none chosen.
    case choose
    /// An organization is chosen. The app proper.
    case ready

    /// - Parameters:
    ///   - isLoaded: Whether the memberships have been fetched at least once.
    ///   - hasFailed: Whether the profile or the memberships failed to load.
    ///   - memberships: How many organizations the user belongs to.
    ///   - hasSelection: Whether one of them is chosen.
    public static func resolve(
        isLoaded: Bool,
        hasFailed: Bool,
        memberships: Int,
        hasSelection: Bool
    ) -> OrganizationGate {
        // A choice outranks everything else, so a refresh that fails while
        // someone is working leaves them in the app with a message, rather
        // than taking the app away.
        if hasSelection { return .ready }
        if hasFailed { return .failed }
        // Not fetched is not the same as none: the join screen would flash on
        // every launch while the list loaded.
        if !isLoaded { return .loading }
        return memberships == 0 ? .join : .choose
    }
}

extension OrganizationStore {

    /// Where this store's state leaves a signed-in user.
    ///
    /// - Parameter profileFailed: Whether the profile failed to load. The
    ///   memberships are fetched by user id, so without the profile they are
    ///   never asked for, and the gate would otherwise wait for ever.
    public func gate(profileFailed: Bool) -> OrganizationGate {
        .resolve(
            isLoaded: hasLoaded,
            hasFailed: profileFailed || error != nil,
            memberships: organizations.count,
            hasSelection: selected != nil
        )
    }
}
