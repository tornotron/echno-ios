import Foundation
import Testing
@testable import EchnoKit

@Suite("Legacy session")
struct LegacySessionTests {

    @Test("A session left by an earlier build is removed from the device")
    func removesTheOldSession() async throws {
        let store = EphemeralTokenStore(
            tokens: TokenSet(accessToken: "old", refreshToken: "old", expiresAt: .distantFuture))
        await LegacySession.remove(from: store)
        #expect(try await store.load() == nil)
    }

    @Test("The account is the one earlier builds stored under")
    func accountIsTheOldOne() {
        // Changing it would leave the old refresh token behind again.
        #expect(LegacySession.account == "keycloak-session")
    }
}
