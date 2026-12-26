import AuthenticationServices
import SwiftUI
import EchnoKit

/// The app's half of the session: what needs UIKit or this bundle.
///
/// Everything else, the rules included, is ``EchnoKit/SessionController``,
/// where `swift test` reaches it (audit F-02). Two things cannot go there: the
/// build configuration's values, read from this app's Info.plist, and the
/// hosted login, which presents from a SwiftUI view.
extension SessionController {

    /// The session the app runs: this build's Keycloak and backend, tokens in
    /// the Keychain.
    static func live() -> SessionController {
        make(
            configuration: EchnoConfiguration.keycloak,
            server: EchnoConfiguration.server,
            store: KeychainTokenStore(account: EchnoConfiguration.environment.sessionAccount),
            browser: WebAuthenticationSessionPresenter.shared
        )
    }

    /// Signs in through the hosted login, presented over the window of the
    /// view that called: on iPad, the one where Sign In was tapped.
    ///
    /// - Parameter webAuthentication: The calling view's
    ///   `@Environment(\.webAuthenticationSession)`. Lent to the presenter for
    ///   this sign-in only, so a later one cannot present from a view that has
    ///   gone.
    func signIn(using webAuthentication: WebAuthenticationSession) async {
        let browser = WebAuthenticationSessionPresenter.shared
        browser.session = webAuthentication
        defer { browser.session = nil }
        await signIn()
    }
}
