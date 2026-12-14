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
// ## `package`, not `public`
//
// These protocols name generated operations, and generated types never reach
// the app target (audit F-08). `package` keeps them, the services' initialisers
// that take them, and `EchnoClient.make` usable by EchnoKit and its tests and
// invisible to the app, which builds its session through
// `SessionController.make` instead.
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
package protocol RegistrationEndpoint: Sendable {
    func AuthController_registerUser(
        _ input: Operations.AuthController_registerUser.Input
    ) async throws -> Operations.AuthController_registerUser.Output
}

/// The operations ``UserService`` calls.
///
/// These are the `/web` variants deliberately. `GET /api/v1/user/web` is the
/// only current-user endpoint `TenantFilter` exempts from tenant scoping, so
/// the mobile twin `GET /api/v1/user` answers 400 for anyone who belongs to
/// more than one organization — see `backend-mobile-api-gaps.md` §2.
///
/// The generated names now say which controller an operation belongs to —
/// `UserControllerWeb_` here, `UserController_` for the mobile twins. They
/// once did not, and the backend may rename them again, so
/// `UserEndpointTests` still pins each one to its path.
package protocol UserEndpoint: Sendable {
    func UserControllerWeb_getCurrentUser(
        _ input: Operations.UserControllerWeb_getCurrentUser.Input
    ) async throws -> Operations.UserControllerWeb_getCurrentUser.Output

    func UserControllerWeb_partialUpdateAUser(
        _ input: Operations.UserControllerWeb_partialUpdateAUser.Input
    ) async throws -> Operations.UserControllerWeb_partialUpdateAUser.Output

    func UserControllerWeb_readAllOrganizationsForCurrentUser(
        _ input: Operations.UserControllerWeb_readAllOrganizationsForCurrentUser.Input
    ) async throws -> Operations.UserControllerWeb_readAllOrganizationsForCurrentUser.Output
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
package protocol OrganizationEndpoint: Sendable {
    func UserControllerWeb_readAllOrganizationsForCurrentUser(
        _ input: Operations.UserControllerWeb_readAllOrganizationsForCurrentUser.Input
    ) async throws -> Operations.UserControllerWeb_readAllOrganizationsForCurrentUser.Output
}

/// What ``ProjectService`` calls.
///
/// The summary listing, `GET /api/v1/project/web/summary`: every scalar field
/// of a project and counts in place of its team and tasks. The full listings,
/// mobile and web, carry every project's team, tasks and attachments, which a
/// list never reads. Both families are guarded the same way, by
/// `@access.can('projects', 'read')`, which the backend resolves from its own
/// tables, so the web one is as open to this app as the mobile one.
package protocol ProjectEndpoint: Sendable {
    func ProjectControllerWeb_readAllProjectSummaries(
        _ input: Operations.ProjectControllerWeb_readAllProjectSummaries.Input
    ) async throws -> Operations.ProjectControllerWeb_readAllProjectSummaries.Output
}

/// What ``IssueService`` calls.
///
/// The counts per status, `GET /api/v1/issues/web/stats`. Web, because the
/// mobile issue controller has no listing or count at all. Guarded by
/// `@access.can('issues', 'read')`, which the backend resolves from its own
/// tables, so a PKCE token is enough.
package protocol IssueEndpoint: Sendable {
    func IssueControllerWeb_readIssueStats(
        _ input: Operations.IssueControllerWeb_readIssueStats.Input
    ) async throws -> Operations.IssueControllerWeb_readIssueStats.Output
}

extension Client: RegistrationEndpoint, UserEndpoint, OrganizationEndpoint, ProjectEndpoint, IssueEndpoint {}
