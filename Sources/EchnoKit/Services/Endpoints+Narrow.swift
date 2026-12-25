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
// A web call also raises the gap with the backend and carries a
// `TODO(echno-backend#<n>)` naming that issue at the protocol, so it moves
// to mobile once the fix ships. Known exceptions, on web for now:
//
// - `UserEndpoint`: only the web current-user lookup links an accepted
//   invitation (echno-backend#1143).
// - `ProjectEndpoint`: the summary listing exists only on web
//   (echno-backend#856).
// - `IssueEndpoint`: the issue counts exist only on web (echno-backend#856).
//
// This used to be an `Endpoints` enum that claimed to make the decision, but
// nothing called it — editing it changed nothing (audit F-15).

/// The operations ``RegistrationService`` calls.
package protocol RegistrationEndpoint: Sendable {
    func AuthController_registerUser(
        _ input: Operations.AuthController_registerUser.Input
    ) async throws -> Operations.AuthController_registerUser.Output
}

/// The operation ``UserService`` calls: the current-user lookup, web
/// `GET /api/v1/user/web`.
///
/// Web, though the mobile `GET /api/v1/user` has the same response and
/// statuses and is as exempt from tenant scoping, because the two differ in
/// what they do. As of staging `57ae7dd4` only the web lookup links an
/// invitation the caller accepted (`IdentityLinkService`), which is how an
/// invited person becomes a member. On the mobile one they are not found, and
/// stay that way. `UserEndpointTests` reads this from the operations'
/// descriptions, so it notices when the mobile lookup catches up.
///
/// TODO(echno-backend#1143): switch to `UserController_readAnUser` once the
/// mobile lookup links accepted invitations too.
///
/// The generated names now say which controller an operation belongs to —
/// `UserControllerWeb_` here, `UserController_` for the mobile twins. They
/// once did not, and the backend may rename them again, so
/// `UserEndpointTests` still pins each one to its path.
package protocol UserEndpoint: Sendable {
    func UserControllerWeb_getCurrentUser(
        _ input: Operations.UserControllerWeb_getCurrentUser.Input
    ) async throws -> Operations.UserControllerWeb_getCurrentUser.Output
}

/// What ``OrganizationService`` calls: mobile
/// `GET /api/v1/user/{userId}/organizations`.
///
/// The operation lives on the *user* controller because it is the multi-org
/// bootstrap: the client cannot send `X-Organization-Id` until it knows which
/// organizations exist, so the call has to be answerable without one. As of
/// staging `57ae7dd4` it is not: `TenantFilter` exempts only the exact
/// current-user paths, not the paths beneath them, so this lookup is
/// tenant-filtered on mobile and web alike, and a member of two or more
/// organizations is refused without the header (echno-backend#1112). The
/// twins match in guard, service call and response.
///
/// It gets its own protocol rather than borrowing ``UserEndpoint`` so the
/// organization service depends on the one operation it calls, and a later
/// addition to the user module cannot break its test doubles.
package protocol OrganizationEndpoint: Sendable {
    func UserController_readAllOrganizationsForCurrentUser(
        _ input: Operations.UserController_readAllOrganizationsForCurrentUser.Input
    ) async throws -> Operations.UserController_readAllOrganizationsForCurrentUser.Output
}

/// What ``ProjectService`` calls.
///
/// The summary listing, `GET /api/v1/project/web/summary`: every scalar field
/// of a project and counts in place of its team and tasks. Web, because the
/// summary exists only there. The full listings, mobile and web, carry every
/// project's team, tasks and attachments, which a list never reads. Both
/// families are guarded the same way, by
/// `@access.can('projects', 'read')`, which the backend resolves from its own
/// tables, so the web one is as open to this app as the mobile one.
///
/// TODO(echno-backend#856): switch to the mobile summary listing once the
/// backend serves one.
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
///
/// TODO(echno-backend#856): switch to the mobile issue counts once the backend
/// serves them.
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

/// What ``NotificationService`` calls: the signed-in user's inbox in the
/// selected organization.
///
/// Mobile. Every operation answers about the caller, so none takes an
/// employee id, and each is guarded by `@access.isMember()`. Each answers 403
/// when the user has no employee record in the organization: there is no
/// inbox to serve.
package protocol NotificationEndpoint: Sendable {
    func NotificationController_getNotifications(
        _ input: Operations.NotificationController_getNotifications.Input
    ) async throws -> Operations.NotificationController_getNotifications.Output

    func NotificationController_getUnreadNotifications(
        _ input: Operations.NotificationController_getUnreadNotifications.Input
    ) async throws -> Operations.NotificationController_getUnreadNotifications.Output

    func NotificationController_getUnreadCount(
        _ input: Operations.NotificationController_getUnreadCount.Input
    ) async throws -> Operations.NotificationController_getUnreadCount.Output

    func NotificationController_markAsRead(
        _ input: Operations.NotificationController_markAsRead.Input
    ) async throws -> Operations.NotificationController_markAsRead.Output

    func NotificationController_markAllAsRead(
        _ input: Operations.NotificationController_markAllAsRead.Input
    ) async throws -> Operations.NotificationController_markAllAsRead.Output
}

/// What ``InspectionService`` calls: the inspection list, one inspection,
/// recording its check points, its photos, submitting it and creating one.
///
/// Mobile throughout. Each matches its web twin: the mobile controller
/// inherits the web one's handlers and guards (#998), `@access.can` on
/// `inspections` (`read`, `create`, `edit`).
package protocol InspectionEndpoint: Sendable {
    func InspectionController_listSummaries(
        _ input: Operations.InspectionController_listSummaries.Input
    ) async throws -> Operations.InspectionController_listSummaries.Output

    func InspectionController_get(
        _ input: Operations.InspectionController_get.Input
    ) async throws -> Operations.InspectionController_get.Output

    func InspectionController_create(
        _ input: Operations.InspectionController_create.Input
    ) async throws -> Operations.InspectionController_create.Output

    func InspectionController_update(
        _ input: Operations.InspectionController_update.Input
    ) async throws -> Operations.InspectionController_update.Output

    func InspectionController_recordCheckItem(
        _ input: Operations.InspectionController_recordCheckItem.Input
    ) async throws -> Operations.InspectionController_recordCheckItem.Output

    func InspectionController_presignPhotos(
        _ input: Operations.InspectionController_presignPhotos.Input
    ) async throws -> Operations.InspectionController_presignPhotos.Output

    func InspectionController_addCheckItemPhotos(
        _ input: Operations.InspectionController_addCheckItemPhotos.Input
    ) async throws -> Operations.InspectionController_addCheckItemPhotos.Output

    func InspectionController_removeCheckItemPhoto(
        _ input: Operations.InspectionController_removeCheckItemPhoto.Input
    ) async throws -> Operations.InspectionController_removeCheckItemPhoto.Output

    func InspectionController_addDefectPhotos(
        _ input: Operations.InspectionController_addDefectPhotos.Input
    ) async throws -> Operations.InspectionController_addDefectPhotos.Output

    func InspectionController_readEvidence(
        _ input: Operations.InspectionController_readEvidence.Input
    ) async throws -> Operations.InspectionController_readEvidence.Output

    func InspectionController_downloadReport(
        _ input: Operations.InspectionController_downloadReport.Input
    ) async throws -> Operations.InspectionController_downloadReport.Output

    func InspectionEventController_inspectionTimeline(
        _ input: Operations.InspectionEventController_inspectionTimeline.Input
    ) async throws -> Operations.InspectionEventController_inspectionTimeline.Output
}

/// What ``NcrService`` calls: the NCR list, one NCR, raising one, and each
/// step of its lifecycle.
///
/// Mobile, matching the web twins: `@access.can` on `ncrs` (`read`, `create`,
/// `edit`, `report-corrective-action`), and sign-off by quality or safety
/// for verify, reject, reopen and close.
package protocol NcrEndpoint: Sendable {
    func NcrController_list(
        _ input: Operations.NcrController_list.Input
    ) async throws -> Operations.NcrController_list.Output

    func NcrController_get(
        _ input: Operations.NcrController_get.Input
    ) async throws -> Operations.NcrController_get.Output

    func NcrController_create(
        _ input: Operations.NcrController_create.Input
    ) async throws -> Operations.NcrController_create.Output

    func NcrController_assign(
        _ input: Operations.NcrController_assign.Input
    ) async throws -> Operations.NcrController_assign.Output

    func NcrController_markCorrectiveActionComplete(
        _ input: Operations.NcrController_markCorrectiveActionComplete.Input
    ) async throws -> Operations.NcrController_markCorrectiveActionComplete.Output

    func NcrController_verify(
        _ input: Operations.NcrController_verify.Input
    ) async throws -> Operations.NcrController_verify.Output

    func NcrController_reject(
        _ input: Operations.NcrController_reject.Input
    ) async throws -> Operations.NcrController_reject.Output

    func NcrController_reopen(
        _ input: Operations.NcrController_reopen.Input
    ) async throws -> Operations.NcrController_reopen.Output

    func NcrController_close(
        _ input: Operations.NcrController_close.Input
    ) async throws -> Operations.NcrController_close.Output

    func NcrController_downloadPunchList(
        _ input: Operations.NcrController_downloadPunchList.Input
    ) async throws -> Operations.NcrController_downloadPunchList.Output

    func InspectionEventController_ncrTimeline(
        _ input: Operations.InspectionEventController_ncrTimeline.Input
    ) async throws -> Operations.InspectionEventController_ncrTimeline.Output
}

/// What ``AccessService`` calls: what the user may do, and the employee
/// picker. Both mobile, added for the apps (echno-backend#1170).
package protocol AccessEndpoint: Sendable {
    func CurrentUserAccessController_getCurrentUserAccess(
        _ input: Operations.CurrentUserAccessController_getCurrentUserAccess.Input
    ) async throws -> Operations.CurrentUserAccessController_getCurrentUserAccess.Output

    func EmployeeController_lookupEmployees(
        _ input: Operations.EmployeeController_lookupEmployees.Input
    ) async throws -> Operations.EmployeeController_lookupEmployees.Output
}

extension Client: RegistrationEndpoint, UserEndpoint, OrganizationEndpoint, ProjectEndpoint, IssueEndpoint, AttentionEndpoint,
    NotificationEndpoint, InspectionEndpoint, NcrEndpoint, AccessEndpoint {}
