import Foundation

/// A join the server completed while the session could not be renewed to carry it.
///
/// Distinct from a failed join, and the distinction is the point. Membership is
/// granted the moment redemption succeeds, so the user *is* in the
/// organization; what failed is reissuing the access token that has to carry
/// the new `ORG_MEMBER_<id>` claim. Reported as an ordinary failure, it invites
/// the user to redeem the code again — and whatever the backend answers for an
/// existing membership, it will not be the success the first attempt was.
///
/// A screen that receives this shows the message and does not offer the code
/// again.
public struct JoinedWithoutRenewal: Error, Sendable, Equatable {

    /// The organization the server granted, already adopted by the session.
    public let organization: Organization

    public init(organization: Organization) {
        self.organization = organization
    }
}

extension JoinedWithoutRenewal: LocalizedError {
    public var errorDescription: String? {
        "You have joined \(organization.name), but your access could not be refreshed. "
            + "Sign out and sign in again to start working in it."
    }
}
