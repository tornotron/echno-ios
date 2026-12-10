import Foundation

/// How far the app has got in working out who, if anyone, is signed in.
///
/// The phase exists as its own type, rather than as a flag on the session,
/// because the decisions made from it each have one right answer — and the app
/// target has no test bundle, so a decision made there cannot be checked. Three
/// live here, and `SessionPhaseTests` pins each: what the root shows
/// (``screen``), where a launch lands (``afterRestoring(failure:)``), and
/// whether a session ending on its own sends the app back to sign-in
/// (``endsOnSessionExpiry``).
public enum SessionPhase: String, CaseIterable, Equatable, Sendable {

    /// Launched, with a stored session not yet confirmed either way.
    case restoring

    /// No session. The front door.
    case signedOut

    /// A hosted sign-in is open.
    case signingIn

    /// Confirmed. The app proper.
    case signedIn

    /// Where a launch starts.
    ///
    /// `restoring`, not `signedOut`. Restoring a stored session means asking
    /// Keycloak for a token, which is asynchronous, so a launch that started at
    /// `signedOut` rendered the sign-in screen and then replaced it — every
    /// returning user watched the front door flash past before their own app
    /// appeared. The honest initial state is *not yet known*, which is a third
    /// thing and not a shade of signed out.
    public static let initial: SessionPhase = .restoring

    /// What the root of the app shows.
    public enum Screen: String, CaseIterable, Equatable, Sendable {
        case splash
        case signIn
        case app
    }

    /// Which of those the root should show for this phase.
    ///
    /// The only decision a phase makes. Exhaustive over the cases rather than
    /// defaulting, so adding a phase is a compile error here instead of a
    /// screen that silently inherits whatever the last case happened to be.
    public var screen: Screen {
        switch self {
        case .restoring: .splash
        case .signedOut, .signingIn: .signIn
        case .signedIn: .app
        }
    }

    /// Where a launch lands once restoring the stored session has finished.
    ///
    /// Signed out only when there is no session to use: the authenticator
    /// found it over (``AuthError/sessionExpired``, after which it has cleared
    /// the tokens), or the Keychain could not be read. Anything else — no
    /// signal, a timeout, the identity provider down — is a failure the
    /// authenticator keeps the tokens through, so the launch keeps the session
    /// too (audit F-04). Sending a site worker with no signal to a sign-in
    /// page that cannot load either, while a good refresh token sat on the
    /// device, was the bug. The first request then reports being offline,
    /// with a retry, and succeeds once the signal is back.
    ///
    /// - Parameter failure: Why asking for a token failed, or `nil` if it
    ///   succeeded.
    public static func afterRestoring(failure: (any Error)?) -> SessionPhase {
        switch failure {
        case nil:
            .signedIn
        case AuthError.sessionExpired?, AuthError.keychain?:
            .signedOut
        default:
            .signedIn
        }
    }

    /// Whether a session ending on its own (``SessionEvent/expired``) should
    /// send this phase back to the front door.
    ///
    /// Only a signed-in app. A restore reaches its own verdict from the same
    /// failure; a sign-in under way is about to replace the tokens, so an old
    /// refresh failing late must not tear down the session being created; and
    /// signed out has nothing left to end.
    public var endsOnSessionExpiry: Bool {
        switch self {
        case .signedIn: true
        case .restoring, .signedOut, .signingIn: false
        }
    }

}
