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
    static func preview(
        user: Result<User, any Error> = .success(.preview),
        organizations: Result<[Organization], any Error> = .success([.preview])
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
            organizationLoader: PreviewOrganizations(result: organizations)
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

private struct PreviewOrganizations: OrganizationLoading {
    let result: Result<[Organization], any Error>
    func organizations(forUser id: Int64) async throws -> [Organization] { try result.get() }
}
