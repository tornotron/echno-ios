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
// Call the mobile operation where one exists and matches its web twin; call
// `/web` only where mobile has no such operation, or behaves differently.
// Mobile is the contract meant for the apps, and the one Android calls, so a
// backend change reaches both apps alike; the web family follows the web app.
//
// This rule used to run the other way. Mobile controllers authorized with
// `hasAuthority('<resource>:<scope>')`, a claim only a Keycloak RPT carries,
// so they answered this app's PKCE token with 403. As of staging `57ae7dd4`
// every controller authorizes with `@access.can(...)`, which the backend
// resolves from its own tables, the same for both families; the
// `hasAuthority` guards left are commented out.
//
// Before choosing, compare the twins in openapi.json: parameters, request
// body and response. Where they differ, say which and why at the protocol.
// Known exceptions, on web for now:
//
// - `UserEndpoint`: on web since before the rule changed. Its twins match,
//   except the profile update, which is multipart on web and JSON on mobile;
//   moving it is ours to do.
// - `ProjectEndpoint`: the summary listing exists only on web. A mobile one
//   is to be asked of the backend.
// - `IssueEndpoint`: the issue counts exist only on web. Likewise.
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
/// The `/web` variants, chosen when `GET /api/v1/user/web` was the only
/// current-user lookup `TenantFilter` exempted from tenant scoping. As of
/// staging `57ae7dd4` it exempts the mobile `GET /api/v1/user` as well, and
/// the lookup and memberships match their mobile twins; the profile update
/// does not (multipart on web, JSON on mobile). Moving to mobile is its own
/// change, with the update's body to rework.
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

/// What ``AttentionService`` calls: the user's two approval queues, counted,
/// and the asset documents about to lapse.
///
/// Mobile. Each matches its web twin exactly: the same guard,
/// `@access.can` on `leave`, `team` and `assets` (each `read`), and the same
/// service call; the mobile asset controller is a subclass of the web one.
/// Each answers 403 to a user with no such queue — no approvals, or no
/// employee record in the organization.
package protocol AttentionEndpoint: Sendable {
    func LeaveRequestController_getPendingApprovalCount(
        _ input: Operations.LeaveRequestController_getPendingApprovalCount.Input
    ) async throws -> Operations.LeaveRequestController_getPendingApprovalCount.Output

    func AttendanceController_getPendingApprovalCount(
        _ input: Operations.AttendanceController_getPendingApprovalCount.Input
    ) async throws -> Operations.AttendanceController_getPendingApprovalCount.Output

    func AssetController_readExpiringDocuments(
        _ input: Operations.AssetController_readExpiringDocuments.Input
    ) async throws -> Operations.AssetController_readExpiringDocuments.Output
}

extension Client: RegistrationEndpoint, UserEndpoint, OrganizationEndpoint, ProjectEndpoint, IssueEndpoint, AttentionEndpoint {}
