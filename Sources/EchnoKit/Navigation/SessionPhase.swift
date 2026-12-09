import Foundation

/// How far the app has got in working out who, if anyone, is signed in.
///
/// The phase exists as its own type, rather than as a flag on the session,
/// because what the root of the app shows is a decision with four inputs and
/// one right answer each — and the app target has no test bundle, so a decision
/// made there cannot be checked. ``screen`` and ``prefersDarkAppearance`` are
/// the whole of that decision, and `SessionPhaseTests` pins both.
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
