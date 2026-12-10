import Foundation

/// Talks to Keycloak's token endpoint.
///
/// A protocol so the authenticator's logic — single-flight refresh, session
/// teardown, error classification — is testable without a network.
public protocol TokenEndpoint: Sendable {
    func exchange(code: String, verifier: String) async throws -> TokenSet
    func refresh(refreshToken: String) async throws -> TokenSet
    func endSession(refreshToken: String) async throws
}

/// Presents the hosted login and returns the redirect it lands on.
///
/// The app target implements it with SwiftUI's `WebAuthenticationSession`;
/// keeping this a protocol means `EchnoKit` imports no UI framework and the
/// sign-in flow can be driven from tests with a scripted callback.
public protocol WebAuthenticationPresenting: Sendable {

    /// - Parameters:
    ///   - url: The authorization URL to open.
    ///   - callbackScheme: The custom scheme the redirect will use.
    /// - Returns: The redirect URL the session completed on.
    /// - Throws: ``AuthError/cancelled`` if the user dismissed it.
    func authenticate(url: URL, callbackScheme: String) async throws -> URL
}

/// The Keycloak session: sign in, keep the access token fresh, sign out.
///
/// An `actor` for one specific reason. Keycloak rotates refresh tokens, so a
/// second concurrent refresh presents one the first has already spent, Keycloak
/// answers `invalid_grant`, and the user is signed out in the middle of a
/// session. Serialising refreshes here — and reusing the in-flight one rather
/// than starting another — is what prevents that.
public actor KeycloakAuthenticator: AuthenticationService {

    private let configuration: KeycloakConfiguration
    private let endpoint: any TokenEndpoint
    private let store: any TokenStoring
    private let browser: any WebAuthenticationPresenting

    /// The refresh currently in flight, if any. Every caller that arrives while
    /// it runs awaits this rather than starting its own.
    private var refreshInFlight: Task<TokenSet, any Error>?

    /// Which session the device holds. Bumped by signing out and by signing
    /// in, so a refresh started under one session cannot write into the next.
    ///
    /// Actors are reentrant: ``signOut()`` runs while a refresh is suspended
    /// on the network, and the refresh used to save its tokens into the
    /// Keychain sign-out had just cleared — the next launch then restored the
    /// session the user had ended (audit F-03). A refresh now records the
    /// epoch it started in and acts on its result only if that is still the
    /// current one.
    private var epoch = 0

    /// Endings the app did not ask for — see ``SessionEvent``.
    ///
    /// A stream rather than an error alone, because the error reaches whoever
    /// made the request — a store, a sheet — and none of them owns the
    /// session. Read by one consumer: the app's session, for as long as the
    /// app runs. It finishes when the authenticator is released.
    public nonisolated let sessionEvents: AsyncStream<SessionEvent>
    private nonisolated let announce: AsyncStream<SessionEvent>.Continuation

    public init(
        configuration: KeycloakConfiguration,
        endpoint: any TokenEndpoint,
        store: any TokenStoring,
        browser: any WebAuthenticationPresenting
    ) {
        self.configuration = configuration
        self.endpoint = endpoint
        self.store = store
        self.browser = browser
        (sessionEvents, announce) = AsyncStream.makeStream()
    }

    deinit {
        announce.finish()
    }

    // MARK: Sign in

    /// Runs the authorization-code flow with PKCE and stores the result.
    public func signIn() async throws -> TokenSet {
        let pkce = PKCE()
        let state = Self.makeState()

        let callback = try await browser.authenticate(
            url: configuration.authorizationURL(pkce: pkce, state: state),
            callbackScheme: try configuration.callbackScheme()
        )

        let code = try AuthorizationCallback.code(from: callback, expectedState: state)
        let tokens = try await endpoint.exchange(code: code, verifier: pkce.verifier)
        // Just before saving, not at the start: a sign-in the user dismisses
        // has replaced nothing.
        startNewSession()
        try await store.save(tokens)
        Log.auth.info("Signed in; access token \(Log.redacted(tokens.accessToken), privacy: .public)")
        return tokens
    }

    // MARK: Access

    /// A valid access token, refreshing first if the held one has expired.
    public func validAccessToken() async throws -> String {
        guard let tokens = try await store.load() else {
            throw AuthError.sessionExpired
        }
        if !tokens.isExpired() {
            return tokens.accessToken
        }
        return try await refresh(using: tokens).accessToken
    }

    /// A replacement for a token the server refused before it expired.
    ///
    /// The local expiry is a guess: a device clock that is wrong, or a session
    /// ended elsewhere, makes a token the server refuses look valid here, and
    /// ``validAccessToken()`` would keep handing it back (audit F-06).
    ///
    /// Comparing with the token held is what keeps this to one refresh. Ten
    /// requests refused together each ask; the first refreshes, and the rest
    /// either join that refresh or find the newer token already saved.
    public func accessToken(replacing refused: String) async throws -> String {
        guard let tokens = try await store.load() else {
            throw AuthError.sessionExpired
        }
        if tokens.accessToken != refused, !tokens.isExpired() {
            return tokens.accessToken
        }
        return try await refresh(using: tokens).accessToken
    }

    /// A newly issued access token, whatever lifetime the held one has left.
    ///
    /// For the case where the token is still valid and has become *wrong*.
    /// Membership of an organization is granted by adding the user to a
    /// Keycloak group, and the `ORG_MEMBER_<id>` authority `TenantFilter`
    /// checks is a claim in the access token. A token issued before the user
    /// joined cannot carry the new membership, so every request scoped to that
    /// organization is refused until the token is reissued — and because the
    /// token has not expired, ``validAccessToken()`` would keep handing back
    /// the stale one indefinitely.
    ///
    /// Goes through the same single-flight task as an ordinary refresh. A
    /// renewal runs while the rest of the app is still making requests, and
    /// Keycloak rotates refresh tokens, so a second concurrent attempt would
    /// present a spent one and end the session.
    ///
    /// - Throws: ``AuthError/sessionExpired`` if there is nothing to refresh
    ///   from, exactly as a lapsed refresh does.
    public func renewAccessToken() async throws -> String {
        guard let tokens = try await store.load() else {
            throw AuthError.sessionExpired
        }
        return try await refresh(using: tokens).accessToken
    }

    /// Refreshes, joining the in-flight attempt when there is one.
    private func refresh(using tokens: TokenSet) async throws -> TokenSet {
        if let existing = refreshInFlight {
            return try await existing.value
        }

        guard let refreshToken = tokens.refreshToken else {
            // Nothing to refresh with. Clearing avoids leaving a dead session
            // that fails identically on every later call.
            try? await store.clear()
            announce.yield(.expired)
            throw AuthError.sessionExpired
        }

        // The outcome is settled inside the shared task, so concurrent callers
        // who all meet the same rejected grant share one ending, not one each.
        let started = epoch
        let task = Task<TokenSet, any Error> {
            try await self.completeRefresh(using: refreshToken, startedIn: started)
        }

        refreshInFlight = task
        defer {
            // Only if it is still ours. A sign-out or sign-in has already let
            // go of it, and a refresh started since then holds the slot now —
            // releasing that one would let the next caller start a second,
            // concurrent refresh with a spent token.
            if refreshInFlight == task { refreshInFlight = nil }
        }
        return try await task.value
    }

    /// Asks for new tokens and keeps them — unless the session the refresh
    /// was started for has been replaced in the meantime.
    private func completeRefresh(using refreshToken: String, startedIn started: Int) async throws -> TokenSet {
        do {
            let refreshed = try await endpoint.refresh(refreshToken: refreshToken)
            guard started == epoch else { throw AuthError.sessionExpired }
            try await store.save(refreshed)
            return refreshed
        } catch {
            // Replaced: whatever happened to the old grant is not news. Clearing
            // would sign the user out of the session that replaced it.
            guard started == epoch else { throw AuthError.sessionExpired }

            // A rejected grant is terminal — the token is spent, revoked or
            // expired, and retrying cannot help. Anything else may be
            // transient, so the session is left intact for the next attempt.
            if Self.isTerminal(error) {
                try? await store.clear()
                announce.yield(.expired)
                throw AuthError.sessionExpired
            }
            throw error
        }
    }

    /// Lets go of the session the device held: any refresh still running for
    /// it is cancelled, and its result will be discarded if it arrives anyway.
    private func startNewSession() {
        epoch &+= 1
        refreshInFlight?.cancel()
        refreshInFlight = nil
    }

    // MARK: Sign out

    /// Ends the Keycloak session and clears the device.
    ///
    /// The local clear happens whatever the network does. Keeping tokens because
    /// a request failed would leave the app looking signed in, and signing out
    /// has to work offline.
    public func signOut() async throws {
        // First, before anything suspends: a refresh that completes during
        // the network call below must already find its session gone.
        startNewSession()
        let tokens = try? await store.load()

        if let refreshToken = tokens?.refreshToken {
            do {
                try await endpoint.endSession(refreshToken: refreshToken)
            } catch {
                Log.auth.warning("Could not end the remote session: \(error.localizedDescription, privacy: .public)")
            }
        }
        try await store.clear()
    }

    // MARK: Helpers

    /// An unguessable value echoed back in the callback, so a redirect can be
    /// tied to the request that started it.
    private static func makeState() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        var generator = SystemRandomNumberGenerator()
        for index in bytes.indices { bytes[index] = UInt8.random(in: .min ... .max, using: &generator) }
        return Data(bytes).base64URLEncodedString()
    }

    /// Whether a refresh failure proves the grant is dead.
    ///
    /// Only ``AuthError/sessionExpired``, which the endpoint produces for
    /// `invalid_grant` alone. A response that is not a token response
    /// (``AuthError/malformedTokenResponse``) used to count too, but a captive
    /// portal or a proxy answering with a 200 HTML page says nothing about the
    /// grant — it signed people out for walking into a hotel lobby (audit
    /// F-05). Like any other transient failure it now keeps the session for
    /// the next attempt.
    private static func isTerminal(_ error: any Error) -> Bool {
        (error as? AuthError) == .sessionExpired
    }
}
