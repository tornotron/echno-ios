import Foundation
import Testing
@testable import EchnoKit

private let configuration = KeycloakConfiguration(
    issuer: URL(string: "https://auth.echno.in/realms/echno-realm")!,
    clientID: "echno-ios-client",
    redirectURI: URL(string: "com.tornotron.echno-ios://oauth/callback")!
)

/// A token endpoint that records what it was asked and answers from a script.
private actor StubTokenEndpoint: TokenEndpoint {
    private(set) var refreshCount = 0
    private(set) var exchangeCount = 0
    private(set) var endSessionCount = 0
    private(set) var lastRefreshToken: String?

    var refreshResult: Result<TokenSet, any Error>
    var exchangeResult: Result<TokenSet, any Error>
    var endSessionError: (any Error)?
    /// Held to force concurrent callers to overlap inside a single refresh.
    var refreshDelay: Duration = .zero

    init(
        refreshResult: Result<TokenSet, any Error> = .success(.stub(accessToken: "refreshed")),
        exchangeResult: Result<TokenSet, any Error> = .success(.stub(accessToken: "exchanged"))
    ) {
        self.refreshResult = refreshResult
        self.exchangeResult = exchangeResult
    }

    func exchange(code: String, verifier: String) async throws -> TokenSet {
        exchangeCount += 1
        return try exchangeResult.get()
    }

    func refresh(refreshToken: String) async throws -> TokenSet {
        refreshCount += 1
        lastRefreshToken = refreshToken
        if refreshDelay != .zero { try? await Task.sleep(for: refreshDelay) }
        return try refreshResult.get()
    }

    func endSession(refreshToken: String) async throws {
        endSessionCount += 1
        if let endSessionError { throw endSessionError }
    }

    func setRefreshDelay(_ delay: Duration) { refreshDelay = delay }
    func setRefreshResult(_ result: Result<TokenSet, any Error>) { refreshResult = result }
    func setEndSessionError(_ error: (any Error)?) { endSessionError = error }
}

/// A lock-guarded slot, so a @Sendable closure can record what it saw.
private final class Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T?

    var value: T? {
        lock.lock(); defer { lock.unlock() }
        return storage
    }

    func set(_ newValue: T) {
        lock.lock(); defer { lock.unlock() }
        storage = newValue
    }
}

/// A browser that returns a scripted callback instead of opening one.
private struct StubBrowser: WebAuthenticationPresenting {
    var callback: (@Sendable (URL) throws -> URL)

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        try callback(url)
    }
}

extension TokenSet {
    fileprivate static func stub(
        accessToken: String = "access",
        refreshToken: String? = "refresh",
        expiresIn: TimeInterval = 300
    ) -> TokenSet {
        TokenSet(
            accessToken: accessToken,
            refreshToken: refreshToken,
            idToken: nil,
            expiresAt: Date.now.addingTimeInterval(expiresIn)
        )
    }

    fileprivate static func expired(refreshToken: String? = "refresh") -> TokenSet {
        TokenSet(
            accessToken: "stale",
            refreshToken: refreshToken,
            idToken: nil,
            expiresAt: Date.now.addingTimeInterval(-60)
        )
    }
}

private func makeAuthenticator(
    endpoint: any TokenEndpoint = StubTokenEndpoint(),
    store: EphemeralTokenStore = EphemeralTokenStore(),
    browser: StubBrowser = StubBrowser { _ in
        URL(string: "com.tornotron.echno-ios://oauth/callback?code=c&state=s")!
    }
) -> KeycloakAuthenticator {
    KeycloakAuthenticator(
        configuration: configuration,
        endpoint: endpoint,
        store: store,
        browser: browser
    )
}

@Suite("Access token refresh")
struct AccessTokenTests {

    @Test("A valid cached token is used without touching the network")
    func usesCachedToken() async throws {
        let endpoint = StubTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .stub(accessToken: "cached"))
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        #expect(try await auth.validAccessToken() == "cached")
        #expect(await endpoint.refreshCount == 0)
    }

    @Test("An expired token is refreshed and the new one persisted")
    func refreshesExpiredToken() async throws {
        let endpoint = StubTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        #expect(try await auth.validAccessToken() == "refreshed")
        #expect(await endpoint.refreshCount == 1)
        // Persisted, or the next launch would refresh again from a stale token.
        #expect(try await store.load()?.accessToken == "refreshed")
    }

    // MARK: Forced renewal

    // Joining an organization is the case these cover. Membership is granted by
    // adding the user to a Keycloak group, and the `ORG_MEMBER_` authority
    // `TenantFilter` checks rides in the access token. The token in hand was
    // issued before the join, so it cannot carry the new membership and every
    // scoped request would be refused until it is reissued.
    @Test("Renewal reissues a token that has not expired yet")
    func renewalIgnoresRemainingLifetime() async throws {
        let endpoint = StubTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .stub(accessToken: "issued-before-the-join"))
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        // The distinguishing case: `validAccessToken` would hand this one back
        // untouched, which is exactly the bug.
        #expect(try await auth.validAccessToken() == "issued-before-the-join")
        #expect(await endpoint.refreshCount == 0)

        #expect(try await auth.renewAccessToken() == "refreshed")
        #expect(await endpoint.refreshCount == 1)
    }

    @Test("A renewed token is persisted and used from then on")
    func renewalPersists() async throws {
        let endpoint = StubTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .stub(accessToken: "issued-before-the-join"))
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        _ = try await auth.renewAccessToken()

        #expect(try await store.load()?.accessToken == "refreshed")
        // Not refreshed twice: the renewal replaced what the session holds,
        // rather than being a one-off token handed to a single caller.
        #expect(try await auth.validAccessToken() == "refreshed")
        #expect(await endpoint.refreshCount == 1)
    }

    @Test("Concurrent renewals trigger exactly one refresh")
    func renewalIsSingleFlight() async throws {
        // Same rotation hazard as the ordinary refresh path, and reachable here
        // because a renewal runs while the rest of the app is still making
        // requests. A renewal that bypassed the single-flight task would
        // present a spent refresh token and end the session.
        let endpoint = StubTokenEndpoint()
        await endpoint.setRefreshDelay(.milliseconds(50))
        let auth = makeAuthenticator(
            endpoint: endpoint,
            store: EphemeralTokenStore(tokens: .stub(accessToken: "issued-before-the-join"))
        )

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<10 { group.addTask { try await auth.renewAccessToken() } }
            return try await group.reduce(into: [String]()) { $0.append($1) }
        }

        #expect(tokens.allSatisfy { $0 == "refreshed" })
        #expect(await endpoint.refreshCount == 1)
    }

    @Test("Renewal with nothing to refresh from ends the session")
    func renewalWithoutRefreshTokenFails() async throws {
        let store = EphemeralTokenStore(tokens: .stub(refreshToken: nil))
        let auth = makeAuthenticator(store: store)

        await #expect(throws: AuthError.sessionExpired) { try await auth.renewAccessToken() }
        #expect(try await store.load() == nil)
    }

    @Test("Concurrent callers trigger exactly one refresh")
    func singleFlight() async throws {
        // Keycloak rotates refresh tokens. A second concurrent refresh would
        // present a token the first one already spent, Keycloak would answer
        // invalid_grant, and the user would be signed out mid-session. This is
        // the reason the authenticator is an actor.
        let endpoint = StubTokenEndpoint()
        await endpoint.setRefreshDelay(.milliseconds(50))
        let auth = makeAuthenticator(endpoint: endpoint, store: EphemeralTokenStore(tokens: .expired()))

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<10 { group.addTask { try await auth.validAccessToken() } }
            return try await group.reduce(into: [String]()) { $0.append($1) }
        }

        #expect(tokens.count == 10)
        #expect(tokens.allSatisfy { $0 == "refreshed" })
        #expect(await endpoint.refreshCount == 1)
    }

    @Test("The in-flight task is released, so a later expiry refreshes again")
    func releasesInFlightTask() async throws {
        // Guards the `defer { refreshInFlight = nil }`. Without it the second
        // call would await the finished task and hand back the already-expired
        // token it produced, and the session would wedge — every request
        // carrying a stale token, and no refresh ever attempted again.
        let endpoint = StubTokenEndpoint(refreshResult: .success(.expired(refreshToken: "r2")))
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        _ = try await auth.validAccessToken()
        _ = try await auth.validAccessToken()

        #expect(await endpoint.refreshCount == 2)
        // The rotated token is used for the second attempt, not the original.
        #expect(await endpoint.lastRefreshToken == "r2")
    }

    @Test("A rejected grant ends the session and clears the tokens")
    func invalidGrantEndsSession() async throws {
        // Terminal, not transient: retrying cannot help, and leaving the dead
        // tokens on the device would make every later call fail the same way.
        let endpoint = StubTokenEndpoint(refreshResult: .failure(AuthError.sessionExpired))
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        await #expect(throws: AuthError.sessionExpired) { _ = try await auth.validAccessToken() }
        #expect(try await store.load() == nil)
    }

    @Test("A response that is not a token response leaves the stored session intact")
    func malformedResponseKeepsSession() async throws {
        // F-05: a captive portal or a proxy answering a refresh with a 200
        // HTML page is not the identity provider saying the grant is dead —
        // it is the network being in the way. Clearing on it signed people
        // out for walking into a hotel lobby. Only invalid_grant ends a
        // session.
        let endpoint = StubTokenEndpoint(refreshResult: .failure(AuthError.malformedTokenResponse))
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        await #expect(throws: AuthError.malformedTokenResponse) { _ = try await auth.validAccessToken() }
        #expect(try await store.load() != nil)
    }

    @Test("With no session at all the caller is told to sign in")
    func noSession() async throws {
        let auth = makeAuthenticator(store: EphemeralTokenStore())
        await #expect(throws: AuthError.sessionExpired) { _ = try await auth.validAccessToken() }
    }

    @Test("A session with no refresh token cannot be refreshed")
    func missingRefreshToken() async throws {
        let store = EphemeralTokenStore(tokens: .expired(refreshToken: nil))
        let auth = makeAuthenticator(store: store)
        await #expect(throws: AuthError.sessionExpired) { _ = try await auth.validAccessToken() }
    }
}

@Suite("Renewing a refused token")
struct RefusedTokenTests {

    @Test("A refused token is refreshed, though the clock calls it valid")
    func refusedTokenIsRefreshed() async throws {
        let endpoint = StubTokenEndpoint()
        let auth = makeAuthenticator(endpoint: endpoint, store: EphemeralTokenStore(tokens: .stub(accessToken: "cached")))

        #expect(try await auth.accessToken(replacing: "cached") == "refreshed")
        #expect(await endpoint.refreshCount == 1)
    }

    @Test("A token already replaced is handed back without another refresh")
    func replacedTokenIsReused() async throws {
        // Several requests refused with the same token each ask to replace
        // it. The first refresh answers them all; the rest find the newer
        // token. Refreshing for each would rotate the refresh token over and
        // over for one refusal.
        let endpoint = StubTokenEndpoint()
        let auth = makeAuthenticator(endpoint: endpoint, store: EphemeralTokenStore(tokens: .stub(accessToken: "newer")))

        #expect(try await auth.accessToken(replacing: "older") == "newer")
        #expect(await endpoint.refreshCount == 0)
    }

    @Test("Concurrent requests refused with one token trigger exactly one refresh")
    func concurrentRefusalsRefreshOnce() async throws {
        let endpoint = StubTokenEndpoint()
        await endpoint.setRefreshDelay(.milliseconds(50))
        let auth = makeAuthenticator(endpoint: endpoint, store: EphemeralTokenStore(tokens: .stub(accessToken: "cached")))

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<10 { group.addTask { try await auth.accessToken(replacing: "cached") } }
            return try await group.reduce(into: [String]()) { $0.append($1) }
        }

        #expect(tokens == Array(repeating: "refreshed", count: 10))
        #expect(await endpoint.refreshCount == 1)
    }

    @Test("With no session left, renewal says the session has ended")
    func noSessionToRenew() async {
        let auth = makeAuthenticator(store: EphemeralTokenStore())
        await #expect(throws: AuthError.sessionExpired) { _ = try await auth.accessToken(replacing: "cached") }
    }
}

/// Everything the authenticator announced while `work` ran.
///
/// The stream ends when the authenticator does, so releasing it after `work`
/// collects every event without a timeout — and an empty array means
/// *nothing* was announced, not that nothing arrived in time.
private func announcedEvents(
    endpoint: StubTokenEndpoint = StubTokenEndpoint(),
    store: EphemeralTokenStore,
    during work: (KeycloakAuthenticator) async -> Void
) async -> [SessionEvent] {
    var auth: KeycloakAuthenticator? = makeAuthenticator(endpoint: endpoint, store: store)
    let events = auth!.sessionEvents
    await work(auth!)
    auth = nil
    var announced: [SessionEvent] = []
    for await event in events { announced.append(event) }
    return announced
}

@Suite("Session ended announcements", .timeLimit(.minutes(1)))
struct SessionEventTests {

    @Test("A rejected grant announces that the session has ended")
    func rejectedGrantAnnounces() async {
        // F-01: without this, the tokens were cleared and nothing above the
        // authenticator knew — the app stayed signed in with every request
        // failing and a Try Again that could never succeed.
        let endpoint = StubTokenEndpoint(refreshResult: .failure(AuthError.sessionExpired))
        let events = await announcedEvents(endpoint: endpoint, store: EphemeralTokenStore(tokens: .expired())) {
            _ = try? await $0.validAccessToken()
        }
        #expect(events == [.expired])
    }

    @Test("A session that cannot be refreshed announces that it has ended")
    func missingRefreshTokenAnnounces() async {
        let events = await announcedEvents(store: EphemeralTokenStore(tokens: .expired(refreshToken: nil))) {
            _ = try? await $0.validAccessToken()
        }
        #expect(events == [.expired])
    }

    @Test("Concurrent requests that meet one rejected grant announce it once")
    func concurrentRejectionAnnouncesOnce() async {
        // One refresh, so one ending. Ten would run the sign-out teardown ten
        // times over a session that ended once.
        let endpoint = StubTokenEndpoint(refreshResult: .failure(AuthError.sessionExpired))
        await endpoint.setRefreshDelay(.milliseconds(50))
        let events = await announcedEvents(endpoint: endpoint, store: EphemeralTokenStore(tokens: .expired())) { auth in
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<10 { group.addTask { _ = try? await auth.validAccessToken() } }
            }
        }
        #expect(events == [.expired])
    }

    @Test("A transient refresh failure keeps the session and announces nothing")
    func transientFailureIsSilent() async {
        // Offline is not signed out. Announcing it would throw a user on a
        // site with no signal back to a sign-in page that cannot load either.
        let endpoint = StubTokenEndpoint(refreshResult: .failure(URLError(.notConnectedToInternet)))
        let events = await announcedEvents(endpoint: endpoint, store: EphemeralTokenStore(tokens: .expired())) {
            _ = try? await $0.validAccessToken()
        }
        #expect(events.isEmpty)
    }

    @Test("A response that is not a token response announces nothing")
    func malformedResponseIsSilent() async {
        let endpoint = StubTokenEndpoint(refreshResult: .failure(AuthError.malformedTokenResponse))
        let events = await announcedEvents(endpoint: endpoint, store: EphemeralTokenStore(tokens: .expired())) {
            _ = try? await $0.validAccessToken()
        }
        #expect(events.isEmpty)
    }

    @Test("Signing out announces nothing, because the user chose it")
    func signOutIsSilent() async {
        let events = await announcedEvents(store: EphemeralTokenStore(tokens: .stub())) {
            try? await $0.signOut()
        }
        #expect(events.isEmpty)
    }

    @Test("A request after the session is gone announces nothing more")
    func noSessionIsSilent() async {
        // Already ended, already announced — or signed out on purpose. A
        // straggling request must not end it a second time.
        let events = await announcedEvents(store: EphemeralTokenStore()) {
            _ = try? await $0.validAccessToken()
        }
        #expect(events.isEmpty)
    }
}

/// A token endpoint whose refreshes are held mid-flight until the test
/// releases them, oldest first, so a sign-out or sign-in can be made to land
/// inside the round trip.
private actor GatedTokenEndpoint: TokenEndpoint {
    private var held: [CheckedContinuation<Result<TokenSet, any Error>, Never>] = []
    private(set) var refreshCount = 0
    private(set) var wasCancelled = false

    func exchange(code: String, verifier: String) async throws -> TokenSet {
        .stub(accessToken: "exchanged", refreshToken: "fresh")
    }

    func refresh(refreshToken: String) async throws -> TokenSet {
        refreshCount += 1
        let answer = await withCheckedContinuation { held.append($0) }
        wasCancelled = wasCancelled || Task.isCancelled
        return try answer.get()
    }

    func endSession(refreshToken: String) async throws {}

    /// Waits until `count` refreshes are held, so the test is not racing them.
    ///
    /// Bounded: when the code under test never starts the refresh being
    /// waited for, the test goes on and fails on what it expects rather than
    /// hanging. A continuation cannot be interrupted, so neither a time limit
    /// nor cancellation would end it.
    func waitUntilRefreshing(count: Int = 1) async {
        for _ in 0..<10_000 where held.count < count { await Task.yield() }
    }

    /// Lets the oldest held refresh return `result`.
    func release(with result: Result<TokenSet, any Error>) {
        guard !held.isEmpty else { return }
        held.removeFirst().resume(returning: result)
    }

    /// Lets every held refresh return `result`.
    func releaseAll(with result: Result<TokenSet, any Error>) {
        while !held.isEmpty { held.removeFirst().resume(returning: result) }
    }
}

/// A browser that completes the hosted login, echoing the state it was sent.
private let completingBrowser = StubBrowser { url in
    let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?
        .queryItems?.first { $0.name == "state" }?.value ?? ""
    return URL(string: "com.tornotron.echno-ios://oauth/callback?code=abc&state=\(state)")!
}

@Suite("A session replaced during a refresh", .timeLimit(.minutes(1)))
struct RefreshRaceTests {

    /// Starts a refresh and returns once it is held at the endpoint.
    private func refreshInFlight(
        _ auth: KeycloakAuthenticator,
        at endpoint: GatedTokenEndpoint
    ) async -> Task<String, any Error> {
        let request = Task { try await auth.validAccessToken() }
        await endpoint.waitUntilRefreshing()
        return request
    }

    @Test("A sign-out during a refresh is not undone when the refresh returns")
    func signOutWins() async throws {
        // F-03: the refresh saved its tokens into the Keychain sign-out had
        // just cleared, and the next launch restored the session the user had
        // ended — on a shared device, a sign-out that did not happen.
        let endpoint = GatedTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store, browser: completingBrowser)
        let request = await refreshInFlight(auth, at: endpoint)

        try await auth.signOut()
        await endpoint.release(with: .success(.stub(accessToken: "refreshed")))

        await #expect(throws: AuthError.sessionExpired) { _ = try await request.value }
        #expect(try await store.load() == nil)
    }

    @Test("Signing out cancels the refresh in flight")
    func signOutCancels() async throws {
        let endpoint = GatedTokenEndpoint()
        let auth = makeAuthenticator(endpoint: endpoint, store: EphemeralTokenStore(tokens: .expired()))
        let request = await refreshInFlight(auth, at: endpoint)

        try await auth.signOut()
        await endpoint.release(with: .success(.stub()))
        _ = try? await request.value

        #expect(await endpoint.wasCancelled)
    }

    @Test("A refresh that returns after a new sign-in leaves the new tokens alone")
    func signInWins() async throws {
        let endpoint = GatedTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store, browser: completingBrowser)
        let request = await refreshInFlight(auth, at: endpoint)

        _ = try await auth.signIn()
        await endpoint.release(with: .success(.stub(accessToken: "refreshed")))
        _ = try? await request.value

        #expect(try await store.load()?.accessToken == "exchanged")
    }

    @Test("A refresh rejected after a new sign-in does not end the new session")
    func lateRejectionIsIgnored() async throws {
        // The old grant's ending is not news: clearing on it would sign the
        // user out of the session they have just created, and announcing it
        // would send them back to the sign-in screen they have just left.
        let endpoint = GatedTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .expired())
        var auth: KeycloakAuthenticator? = makeAuthenticator(endpoint: endpoint, store: store, browser: completingBrowser)
        let events = auth!.sessionEvents
        let request = await refreshInFlight(auth!, at: endpoint)

        _ = try await auth!.signIn()
        await endpoint.release(with: .failure(AuthError.sessionExpired))
        _ = try? await request.value

        #expect(try await store.load()?.accessToken == "exchanged")
        auth = nil
        var announced: [SessionEvent] = []
        for await event in events { announced.append(event) }
        #expect(announced.isEmpty)
    }

    @Test("A discarded refresh does not release the slot a newer refresh holds")
    func laterRefreshKeepsItsSlot() async throws {
        // Otherwise a later caller starts a second concurrent refresh, which
        // presents a spent token — and Keycloak answers that by ending the
        // session the user has just signed in to.
        let endpoint = GatedTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .expired())
        let auth = makeAuthenticator(endpoint: endpoint, store: store, browser: completingBrowser)
        let stale = await refreshInFlight(auth, at: endpoint)

        _ = try await auth.signIn()
        try await store.save(.expired(refreshToken: "fresh"))
        let current = Task { try await auth.validAccessToken() }
        await endpoint.waitUntilRefreshing(count: 2)
        await endpoint.release(with: .success(.stub(accessToken: "stale-result")))
        _ = try? await stale.value

        let joiner = Task { try await auth.validAccessToken() }
        for _ in 0..<50 { await Task.yield() }
        await endpoint.releaseAll(with: .success(.stub(accessToken: "current")))

        #expect(try await current.value == "current")
        #expect(try await joiner.value == "current")
        #expect(await endpoint.refreshCount == 2)
    }
}

@Suite("Sign in")
struct SignInTests {

    @Test("A completed hosted login exchanges the code and stores the tokens")
    func signInSucceeds() async throws {
        let endpoint = StubTokenEndpoint()
        let store = EphemeralTokenStore()
        // A box rather than a captured var: the closure is @Sendable, and the
        // compiler is right that mutating one across it is a race.
        let seenURL = Box<URL>()
        let browser = StubBrowser { url in
            seenURL.set(url)
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "state" }?.value ?? ""
            return URL(string: "com.tornotron.echno-ios://oauth/callback?code=abc&state=\(state)")!
        }
        let auth = makeAuthenticator(endpoint: endpoint, store: store, browser: browser)

        let tokens = try await auth.signIn()
        #expect(tokens.accessToken == "exchanged")
        #expect(await endpoint.exchangeCount == 1)
        #expect(try await store.load()?.accessToken == "exchanged")
        #expect(seenURL.value?.absoluteString.contains("code_challenge_method=S256") == true)
    }

    @Test("Dismissing the browser cancels without storing anything")
    func signInCancelled() async throws {
        let store = EphemeralTokenStore()
        let browser = StubBrowser { _ in throw AuthError.cancelled }
        let auth = makeAuthenticator(store: store, browser: browser)

        await #expect(throws: AuthError.cancelled) { _ = try await auth.signIn() }
        #expect(try await store.load() == nil)
    }

    @Test("A callback whose state does not match is refused")
    func signInStateMismatch() async throws {
        let store = EphemeralTokenStore()
        let browser = StubBrowser { _ in
            URL(string: "com.tornotron.echno-ios://oauth/callback?code=abc&state=forged")!
        }
        let auth = makeAuthenticator(store: store, browser: browser)

        await #expect(throws: AuthError.stateMismatch) { _ = try await auth.signIn() }
        #expect(try await store.load() == nil)
    }

    @Test("Each sign-in uses a fresh state")
    func freshStatePerAttempt() async throws {
        actor Seen { var states: Set<String> = []; func add(_ s: String) { states.insert(s) } }
        let seen = Seen()
        let browser = StubBrowser { url in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "state" }?.value ?? ""
            Task { await seen.add(state) }
            throw AuthError.cancelled
        }
        let auth = makeAuthenticator(browser: browser)

        _ = try? await auth.signIn()
        _ = try? await auth.signIn()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await seen.states.count == 2)
    }
}

@Suite("Sign out")
struct SignOutTests {

    @Test("Signing out ends the Keycloak session and clears the device")
    func signOut() async throws {
        let endpoint = StubTokenEndpoint()
        let store = EphemeralTokenStore(tokens: .stub())
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        try await auth.signOut()
        #expect(await endpoint.endSessionCount == 1)
        #expect(try await store.load() == nil)
    }

    @Test("Tokens are cleared even when ending the remote session fails")
    func clearsLocallyOnFailure() async throws {
        // Offline sign-out has to work. Leaving tokens on the device because a
        // network call failed would mean the app still looked signed in.
        let endpoint = StubTokenEndpoint()
        await endpoint.setEndSessionError(URLError(.notConnectedToInternet))
        let store = EphemeralTokenStore(tokens: .stub())
        let auth = makeAuthenticator(endpoint: endpoint, store: store)

        try await auth.signOut()
        #expect(try await store.load() == nil)
    }

    @Test("Signing out with no session is harmless")
    func signOutWithoutSession() async throws {
        let endpoint = StubTokenEndpoint()
        let auth = makeAuthenticator(endpoint: endpoint, store: EphemeralTokenStore())
        try await auth.signOut()
        #expect(await endpoint.endSessionCount == 0)
    }
}

/// An authenticator that answers from a script.
private actor StubAuthenticator: AuthenticationService {
    var token: Result<String, any Error> = .success("token-abc")
    private(set) var tokenRequests = 0
    private(set) var renewals: [String] = []

    func signIn() async throws -> TokenSet { .stub() }
    func signOut() async throws {}

    func validAccessToken() async throws -> String {
        tokenRequests += 1
        return try token.get()
    }

    func accessToken(replacing refused: String) async throws -> String {
        renewals.append(refused)
        return try token.get()
    }

    func setToken(_ result: Result<String, any Error>) { token = result }
}

@Suite("Session credentials")
struct SessionCredentialsTests {

    @Test("The token comes from the authenticator, so refresh stays in one place")
    func forwardsToken() async throws {
        let authenticator = StubAuthenticator()
        let credentials = SessionCredentials(authenticator: authenticator)

        #expect(try await credentials.accessToken() == "token-abc")
        #expect(await authenticator.tokenRequests == 1)
    }

    @Test("A refused token is reported to the authenticator, which owns renewal")
    func forwardsRefusal() async throws {
        let authenticator = StubAuthenticator()
        let credentials = SessionCredentials(authenticator: authenticator)

        _ = try await credentials.accessToken(replacing: "refused")
        #expect(await authenticator.renewals == ["refused"])
    }

    @Test("An expired session propagates rather than yielding an empty token")
    func propagatesFailure() async {
        let authenticator = StubAuthenticator()
        await authenticator.setToken(.failure(AuthError.sessionExpired))
        let credentials = SessionCredentials(authenticator: authenticator)

        await #expect(throws: AuthError.sessionExpired) { _ = try await credentials.accessToken() }
    }

    @Test("There is no tenant until one is chosen")
    func noTenantBeforeSelection() async {
        let credentials = SessionCredentials(authenticator: StubAuthenticator())
        #expect(await credentials.currentOrganizationID() == nil)
    }

    @Test("Selecting an organization changes the tenant on later requests")
    func selectsTenant() async {
        let credentials = SessionCredentials(authenticator: StubAuthenticator())
        await credentials.select(organization: 42)
        #expect(await credentials.currentOrganizationID() == 42)
        await credentials.select(organization: nil)
        #expect(await credentials.currentOrganizationID() == nil)
    }
}
