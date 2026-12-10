import Foundation
import Testing
@testable import EchnoKit

@Suite("Keycloak configuration")
struct KeycloakConfigurationTests {

    private let configuration = KeycloakConfiguration(
        issuer: URL(string: "https://auth.echno.in/realms/echno-realm")!,
        clientID: "echno-ios-client",
        redirectURI: URL(string: "com.tornotron.echno-ios://oauth/callback")!
    )

    // A wrong path here does not fail loudly — it returns a Keycloak error page
    // that looks like a network problem. Pinning the exact URLs is cheap
    // insurance against a silent sign-in outage.
    @Test("Endpoints resolve to Keycloak's OIDC paths")
    func endpointPaths() {
        #expect(
            configuration.authorizationEndpoint.absoluteString
            == "https://auth.echno.in/realms/echno-realm/protocol/openid-connect/auth"
        )
        #expect(
            configuration.tokenEndpoint.absoluteString
            == "https://auth.echno.in/realms/echno-realm/protocol/openid-connect/token"
        )
        #expect(
            configuration.endSessionEndpoint.absoluteString
            == "https://auth.echno.in/realms/echno-realm/protocol/openid-connect/logout"
        )
    }

    @Test("The default scopes request an id token and a refresh token")
    func defaultScopes() {
        // `openid` is what makes this OIDC rather than bare OAuth, and without
        // `offline_access` Keycloak issues no refresh token, so the session
        // would die at the first access-token expiry.
        #expect(configuration.scopes.contains("openid"))
        #expect(configuration.scopes.contains("offline_access"))
    }

    @Test("The redirect URI carries a custom scheme that parses")
    func redirectScheme() throws {
        // This value is handed to ASWebAuthenticationSession as its
        // callbackURLScheme. The session watches its own browser for a
        // navigation to this scheme and intercepts it in place, so it is
        // deliberately NOT registered in CFBundleURLTypes — registering it
        // would additionally let Safari and any other app launch us with it.
        //
        // Reverse-DNS schemes are legal: RFC 3986 allows dots and hyphens after
        // the first letter. Worth asserting, because a scheme Foundation failed
        // to parse would surface only as a sign-in that never returns.
        #expect(configuration.redirectURI.scheme == "com.tornotron.echno-ios")
        #expect(try configuration.callbackScheme() == "com.tornotron.echno-ios")
    }

    @Test("A redirect URI with no scheme is rejected rather than silently unusable")
    func rejectsSchemelessRedirect() {
        // Reachable through a bad ECHNO_OAUTH_REDIRECT_URI override. Passing an
        // empty callbackURLScheme leaves the session unable to ever match the
        // redirect: the browser sits on Keycloak's callback page and sign-in
        // hangs with nothing logged.
        let broken = KeycloakConfiguration(
            issuer: configuration.issuer,
            clientID: configuration.clientID,
            redirectURI: URL(string: "oauth/callback")!
        )
        #expect(throws: AuthError.self) { try broken.callbackScheme() }
    }
}

@Suite("Token storage")
struct TokenStoreTests {

    private func tokens(expiringIn seconds: TimeInterval = 300) -> TokenSet {
        TokenSet(
            accessToken: "access",
            refreshToken: "refresh",
            idToken: "id",
            expiresAt: Date.now.addingTimeInterval(seconds)
        )
    }

    @Test("A saved token set is returned unchanged")
    func roundTrip() async throws {
        let store = EphemeralTokenStore()
        let saved = tokens()
        try await store.save(saved)
        #expect(try await store.load() == saved)
    }

    @Test("An empty store has nothing to load")
    func emptyStore() async throws {
        #expect(try await EphemeralTokenStore().load() == nil)
    }

    @Test("Clearing removes the session")
    func clear() async throws {
        let store = EphemeralTokenStore(tokens: tokens())
        try await store.clear()
        #expect(try await store.load() == nil)
    }

    @Test("Saving replaces the previous set rather than accumulating")
    func saveReplaces() async throws {
        let store = EphemeralTokenStore(tokens: tokens())
        let rotated = TokenSet(
            accessToken: "rotated",
            refreshToken: "rotated-refresh",
            idToken: nil,
            expiresAt: Date.now.addingTimeInterval(600)
        )
        try await store.save(rotated)
        #expect(try await store.load()?.accessToken == "rotated")
    }

    @Test("A token already past its expiry is expired regardless of leeway")
    func pastExpiry() {
        let expired = TokenSet(
            accessToken: "a", refreshToken: nil, idToken: nil,
            expiresAt: Date.now.addingTimeInterval(-1)
        )
        #expect(expired.isExpired(leeway: 0))
    }
}

@Suite("Nested merge")
struct CacheMergeTests {

    /// A domain type with a nested collection the partial response omits —
    /// the exact shape that caused the vanishing-attachments bug on web.
    private struct Project: NestedMergeable, Equatable {
        struct Partial: Sendable {
            let name: String
        }

        let id: Int
        let name: String
        let attachments: [String]

        func merging(_ partial: Partial) -> Project {
            Project(id: id, name: partial.name, attachments: attachments)
        }
    }

    @Test("Merging a partial keeps nested collections the response omitted")
    func preservesNested() {
        let cached = Project(id: 1, name: "Old", attachments: ["a.pdf", "b.pdf"])
        let merged = Project.merge(cached, with: .init(name: "New"))
        #expect(merged?.name == "New")
        #expect(merged?.attachments == ["a.pdf", "b.pdf"])
    }

    @Test("Merging into an empty cache yields nothing, rather than a half-built value")
    func refusesToFabricate() {
        // A SimpleDto has no nested data, so building an entry from it alone
        // would cache a value whose collections are wrong. The caller refetches.
        #expect(Project.merge(nil, with: .init(name: "New")) == nil)
    }
}
