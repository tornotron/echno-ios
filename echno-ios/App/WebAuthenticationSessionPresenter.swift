import AuthenticationServices
import SwiftUI
import EchnoKit

/// Presents Keycloak's hosted login through SwiftUI's `WebAuthenticationSession`.
///
/// This is the only place the app touches AuthenticationServices, which is why
/// `EchnoKit` can stay free of UI frameworks and the sign-in flow can be driven
/// from tests with a scripted callback.
///
/// The session comes from the view that asked to sign in
/// (`@Environment(\.webAuthenticationSession)`), handed over for one sign-in by
/// ``SessionController/signIn(using:)``. That is the point of it (audit F-14). The
/// `ASWebAuthenticationSession` this replaces anchored to the key window of
/// the first active scene — on an iPad with several windows, possibly not the
/// one where Sign In was tapped — and fell back to a window with no scene,
/// which cannot present anything. It also kept the session in a local and
/// resumed a hand-made continuation from its completion handler. SwiftUI's
/// session presents over the window of the view it came from, and the wait is
/// its own `async` call. Whether cancelling the waiting task also closes the
/// sheet is not documented; nothing in the app cancels a sign-in today.
///
/// The shared browser session is used on purpose, not an ephemeral one.
/// Sharing the browser's cookie jar is what lets an already-signed-in user
/// through without retyping anything, and what makes SSO work at all. The
/// trade is that signing out has to end the session at Keycloak too, not
/// merely drop local tokens — ``KeycloakAuthenticator/signOut()`` does.
///
/// `@MainActor` spelled out, not left to the target's default isolation: the
/// conformance to a `Sendable` protocol stops it being inferred, and the
/// session is a main-actor value that has to be read and presented there.
@MainActor
final class WebAuthenticationSessionPresenter: WebAuthenticationPresenting {

    /// The one presenter, shared by the session's authenticator and the views
    /// that lend it a `WebAuthenticationSession`. One per process, as there is
    /// one session: the authenticator is built once, in
    /// ``SessionController/live()``, and a view signing in has to
    /// reach the same instance it holds.
    static let shared = WebAuthenticationSessionPresenter()

    private init() {}

    /// The requesting view's session, for the length of one sign-in.
    var session: WebAuthenticationSession?

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        guard let session else {
            // A sign-in started without a view to present from. A programming
            // error rather than something the user did, but one to report
            // rather than crash on.
            throw AuthError.provider("Sign-in could not be started.")
        }
        do {
            return try await session.authenticate(
                using: url,
                callback: .customScheme(callbackScheme),
                preferredBrowserSession: .shared,
                additionalHeaderFields: [:]
            )
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Dismissing the sheet is a normal outcome, not a failure to report.
            throw AuthError.cancelled
        } catch is CancellationError {
            throw AuthError.cancelled
        } catch {
            throw AuthError.provider(error.localizedDescription)
        }
    }
}
