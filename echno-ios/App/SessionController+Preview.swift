import Foundation
import EchnoKit

// Sessions for SwiftUI previews, which must never touch the Keychain or a
// server (audit F-17). A preview used to build a real session: the
// Keychain token store, the network client and the staging URLs, with
// `AuthFlowView`'s preview restoring a session from the Keychain on every
// render. And it built its own stores beside the session's, so a view that
// read one and acted through the other saw two different sets of data.
//
// Here the tokens live in memory, the profile and memberships come from stubs,
// and the endpoints are `.invalid` (RFC 2606), which can never resolve. Views
// get their stores *from this session*, as they do in the app.
//
// Compiled in every configuration, not only Debug: Release builds compile
// `#Preview` bodies too, so a Debug-only factory breaks them. Nothing here can
// reach anything.

extension SessionController {

    /// A session for a preview.
    ///
    /// - Parameters:
    ///   - user: What loading the profile answers.
    ///   - organizations: What loading the memberships answers.
    ///   - projects: What loading the projects answers, as one page.
    static func preview(
        user: Result<User, any Error> = .success(.preview),
        organizations: Result<[Organization], any Error> = .success([.preview]),
        projects: Result<[ProjectSummary], any Error> = .success(ProjectSummary.previews)
    ) -> SessionController {
        make(
            configuration: KeycloakConfiguration(
                issuer: URL(string: "https://auth.preview.invalid/realms/preview")!,
                clientID: "echno-ios-client",
                redirectURI: URL(string: "com.tornotron.echno-ios://oauth/callback")!
            ),
            server: .custom(URL(string: "https://backend.preview.invalid")!),
            store: EphemeralTokenStore(),
            browser: WebAuthenticationSessionPresenter.shared,
            userLoader: PreviewUsers(result: user),
            organizationLoader: PreviewOrganizations(result: organizations),
            projectLoader: PreviewProjects(result: projects),
            issueLoader: PreviewIssues(),
            attentionLoader: PreviewAttention()
        )
    }
}

extension User {
    /// Someone to show in previews.
    static let preview = User(
        id: 42,
        name: "Ravi Kumar",
        email: "ravi.kumar@echno.in",
        phone: "+911234567890",
        role: .employee
    )
}

extension Organization {
    /// An organization to show in previews.
    static let preview = Organization(id: 7, name: "Tornotron Constructions")
}

private struct PreviewUsers: UserLoading {
    let result: Result<User, any Error>
    func currentUser() async throws -> User { try result.get() }
}

extension ProjectSummary {
    /// Projects to show in previews: one under way, one waiting, one done.
    static let previews = [
        ProjectSummary(
            id: 42, name: "Tower B, Riverside Residences", status: .open, type: .residential,
            progress: 35, memberCount: 18, taskCount: 64, address: "Plot 14, Marine Drive", city: "Kochi", state: "Kerala"
        ),
        ProjectSummary(
            id: 43, name: "Infopark Phase 3", status: .onHold, type: .commercial,
            progress: 12, memberCount: 6, taskCount: 21, address: "Infopark Road", city: "Kakkanad", state: "Kerala"
        ),
        ProjectSummary(
            id: 44, name: "Vyttila Flyover Repairs", status: .completed, type: .infrastructure,
            progress: 100, memberCount: 1, taskCount: 1, address: "Vyttila Junction", city: "Kochi", state: nil
        ),
    ]
}

private struct PreviewProjects: ProjectLoading {
    let result: Result<[ProjectSummary], any Error>
    func projects(page: Int, size: Int, search: String?) async throws -> Page<ProjectSummary> {
        let items = try result.get().filter { project in
            guard let search else { return true }
            return project.name.localizedCaseInsensitiveContains(search)
        }
        return Page(items: items, number: 0, hasMore: false, totalCount: items.count)
    }
}

/// A handful of issues per project, a few blocked; the organization's count
/// is larger than the projects shown add up to, as it would be past the
/// newest few.
private struct PreviewIssues: IssueCountLoading {
    func issueCounts(projectID: Int64?) async throws -> IssueCounts {
        guard let projectID else { return IssueCounts(open: 23, blocked: 3) }
        return IssueCounts(open: Int(projectID % 5) + 1, blocked: projectID % 3 == 0 ? 1 : 0)
    }
}

/// Two leave requests to approve and an expiring document; no attendance
/// queue, as for a role that approves no attendance.
private struct PreviewAttention: AttentionLoading {
    func pendingLeaveApprovals() async throws -> Int { 2 }
    func pendingAttendanceApprovals() async throws -> Int { throw APIError(message: "No queue", status: 403) }
    func expiringDocuments(withinDays: Int) async throws -> Int { 1 }
}

private struct PreviewOrganizations: OrganizationLoading {
    let result: Result<[Organization], any Error>
    func organizations(forUser id: Int64) async throws -> [Organization] { try result.get() }
}
