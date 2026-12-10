import Foundation
import EchnoAPI

// Services depend on a narrow protocol naming only the operations they call,
// never on the whole generated `APIProtocol`.
//
// `APIProtocol` grows every time a tag is added to
// `openapi-generator-config.yaml`. If services took it directly, every test
// double would have to implement every operation in the document, and adding
// one module would break the tests of every other. Adding the `Users` tag broke
// the registration tests exactly that way, which is what prompted this.
//
// The generated `Client` already has all of these methods, so conformance is
// declaration-only. Tests implement one or two methods instead of hundreds.
//
// ## Mobile or web controller
//
// This file is where that choice is made: each protocol names the generated
// operation it calls, and each operation belongs to one controller. Every
// choice is pinned to its path by a test reading openapi.json
// (`UserEndpointTests`), because a regeneration can rename operations and
// nothing else would notice.
//
// Call `/web` unless a module's mobile controller is cleared. 20 mobile
// controllers (168 endpoints) authorize with `hasAuthority('<resource>:<scope>')`,
// a claim only a Keycloak RPT carries and a PKCE token does not, so they answer
// this app with 403; and 73 operations exist only on web. Cleared, as of the
// gap analysis in `local-docs/backend-mobile-api-gaps.md` — re-check against
// the backend before porting:
//
// - attendance, attendance-regularizations, attendance-settings,
//   shift-timings, movement-records, project/{projectId}/wbs.
// - Migrated but with caveats: leave-requests, leave-balances and
//   leave-policies differ in path shape from their web twins (§4.3), so port
//   against one and stay there; `/api/v1/user` is not tenant-exempt the way
//   `/api/v1/user/web` is (§2), which breaks multi-org bootstrap;
//   purchase-orders and purchase-order-items each miss an endpoint the app
//   will want.
//
// This used to be an `Endpoints` enum that claimed to make the decision, but
// nothing called it — editing it changed nothing (audit F-15).

/// The operations ``RegistrationService`` calls.
public protocol RegistrationEndpoint: Sendable {
    func registerUser(
        _ input: Operations.registerUser.Input
    ) async throws -> Operations.registerUser.Output
}

/// The operations ``UserService`` calls.
///
/// These are the `/web` variants deliberately. `GET /api/v1/user/web` is the
/// only current-user endpoint `TenantFilter` exempts from tenant scoping, so
/// the mobile twin `GET /api/v1/user` answers 400 for anyone who belongs to
/// more than one organization — see `backend-mobile-api-gaps.md` §2.
///
/// Note the generated names do not tell you which controller family an
/// operation belongs to: `readAllUsers` is web while `readAllUsers_1` is
/// mobile, yet `deleteAnUser` is mobile and `deleteAnUser_1` is web. The `_1`
/// suffix follows document order, not the `/web` split. `UserEndpointTests`
/// pins each one to its path so a regeneration cannot quietly swap them.
public protocol UserEndpoint: Sendable {
    func getCurrentUser(
        _ input: Operations.getCurrentUser.Input
    ) async throws -> Operations.getCurrentUser.Output

    func partialUpdateAUser_1(
        _ input: Operations.partialUpdateAUser_1.Input
    ) async throws -> Operations.partialUpdateAUser_1.Output

    func readAllOrganizationsForCurrentUser_1(
        _ input: Operations.readAllOrganizationsForCurrentUser_1.Input
    ) async throws -> Operations.readAllOrganizationsForCurrentUser_1.Output
}

/// What ``OrganizationService`` calls.
///
/// The operation lives on the *user* controller — `GET
/// /api/v1/user/web/{userId}/organizations` — because it is the multi-org
/// bootstrap: the client cannot send `X-Organization-Id` until it knows which
/// organizations exist, so the call has to be answerable without one.
/// `TenantFilter` exempts `/api/v1/user/web` for exactly that reason, and the
/// mobile twin at `/api/v1/user/{userId}/organizations` is not exempt.
///
/// It gets its own protocol rather than borrowing ``UserEndpoint`` so the
/// organization service depends on the one operation it calls, and a later
/// addition to the user module cannot break its test doubles.
public protocol OrganizationEndpoint: Sendable {
    func readAllOrganizationsForCurrentUser_1(
        _ input: Operations.readAllOrganizationsForCurrentUser_1.Input
    ) async throws -> Operations.readAllOrganizationsForCurrentUser_1.Output
}

/// What ``InvitationService`` calls.
///
/// Redemption only. Issuing and managing codes are `system-admin`/`hr-admin`
/// surfaces that stay in the web console, and naming them here would let a
/// later change call one by accident.
///
/// `/web` is not a choice: there is no mobile invitation controller. It works
/// for a user who belongs nowhere because `validateInviteCode` is authorized
/// with `isSelfUser(#userId)`, and `TenantFilter` runs a caller holding no
/// `ORG_MEMBER_` authority unscoped — the comment there names invite-code
/// redemption as one of the calls that has to work in that state.
public protocol InvitationEndpoint: Sendable {
    func validateInviteCode(
        _ input: Operations.validateInviteCode.Input
    ) async throws -> Operations.validateInviteCode.Output
}

extension Client: RegistrationEndpoint, UserEndpoint, OrganizationEndpoint, InvitationEndpoint {}
