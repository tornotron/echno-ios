import Foundation

/// The session that builds before ``BuildEnvironment/sessionAccount`` stored,
/// under one account for every environment.
///
/// Nothing reads it any more, and it says neither which issuer nor which API it
/// belongs to, so it cannot be moved to the new account. Left alone, it would
/// be a refresh token on the device that nothing ever removes.
public enum LegacySession {

    /// The account every earlier build stored its session under.
    public static let account = "keycloak-session"

    /// Deletes the old session from the device, at launch.
    ///
    /// A failure is only logged: it must not hold up the launch, and the next
    /// one tries again. The session at Keycloak is not ended, it runs out there.
    ///
    /// - Parameter store: Where the old session is. Tests pass their own.
    public static func remove(
        from store: any TokenStoring = KeychainTokenStore(account: account)
    ) async {
        do {
            try await store.clear()
        } catch {
            Log.auth.warning("Could not remove the legacy session: \(error.localizedDescription, privacy: .public)")
        }
    }
}
