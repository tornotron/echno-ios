import AuthenticationServices
import SwiftUI
import EchnoKit

/// The auth flow: the splash while a stored session is checked, then the
/// welcome screen, then the app.
struct AuthFlowView: View {
    /// Owned by the app; a preview passes ``SessionController/preview(user:organizations:)``.
    let session: SessionController

    var body: some View {
        Group {
            switch session.phase.screen {
            case .splash:
                // Stands in for the sign-in screen rather than covering it.
                // Starting at .signedOut rendered the front door and then
                // replaced it, so a returning user saw it flash past on every
                // launch — see ``SessionPhase/initial``.
                SplashView()
            case .signIn:
                SignInView()
            case .app:
                SignedInView()
            }
        }
        .environment(session)
        .tint(Echno.primary)
        .task { await session.restore() }
    }
}

/// The welcome screen — Android's: the skyline artwork, a serif headline in
/// its sky, and two actions.
///
/// There is no password field here on purpose. Echno authenticates against
/// Keycloak's hosted login, which the system's web authentication session
/// opens, so SSO, MFA and password policy stay in one place and the password
/// stays out of this app.
///
/// Phones, and iPads in a compact window: everything over the artwork's sky.
/// Regular width: the artwork and headline on the left, the welcome and the
/// actions on the right — the same split as Android's expanded layout.
struct SignInView: View {

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(SessionController.self) private var session
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var showRegister = false
    /// Set by a registration that succeeded, and acted on once its sheet has
    /// gone — see the sheet's `onDismiss`.
    @State private var signInAfterRegistering = false

    private var isAuthenticating: Bool { session.phase == .signingIn }

    var body: some View {
        Group {
            if sizeClass == .regular { wideLayout } else { compactLayout }
        }
        // Registration hands straight on to the hosted sign-in, as echno-web
        // does, so a new user is not left at a form wondering whether it
        // worked. Started here, after the sheet has gone, and not from the
        // sheet: the browser presents over the window of the view that asks,
        // and a view on its way out of its window is not one to present from.
        .sheet(
            isPresented: $showRegister,
            onDismiss: {
                guard signInAfterRegistering else { return }
                signInAfterRegistering = false
                signIn()
            }
        ) {
            RegisterView(onRegistered: { signInAfterRegistering = true })
                .environment(session)
                .tint(Echno.primary)
                // A default sheet on iPad is a form sheet: ~540pt wide, which
                // carries the *compact* size class. The registration form would
                // render single-column on a 13-inch iPad, with most of it below
                // the fold, and the two-up layout would never appear. A page
                // sheet is wide enough to be regular width. No effect on
                // iPhone, where a sheet is full width either way.
                .presentationSizing(.page)
        }
    }

    // MARK: Layouts

    private var compactLayout: some View {
        ZStack {
            SkylineBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    EchnoWordmark(layout: .inline(tile: 44))
                    headline(.echnoDisplay)
                        .padding(.top, 72)
                    tagline
                        .padding(.top, Echno.Space.md)
                    actions
                        .padding(.top, 40)
                    version
                        .padding(.top, Echno.Space.xxl)
                }
                .frame(maxWidth: 480, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Echno.Space.xxl)
                .padding(.vertical, Echno.Space.xl)
            }
            // At normal text sizes everything fits above the skyline; this is
            // for enlarged text and short windows.
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                SkylineBackground()
                // On a wide pane the cranes reach up behind the headline, so
                // the sky is faded in behind the text — Android's scrim.
                LinearGradient(
                    stops: [
                        .init(color: Echno.background.opacity(0.85), location: 0),
                        .init(color: Echno.background.opacity(0.6), location: 0.45),
                        .init(color: .clear, location: 0.7),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        EchnoWordmark(layout: .inline(tile: 52))
                        headline(.system(size: 56, weight: .semibold, design: .serif))
                            .padding(.top, 96)
                        tagline
                            .padding(.top, 18)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 64)
                    .padding(.vertical, 56)
                }
            }
            .containerRelativeFrame(.horizontal) { width, _ in width * 0.5625 }

            ScrollView {
                VStack(alignment: .leading, spacing: Echno.Space.lg) {
                    Text("Welcome")
                        .font(.system(.largeTitle, design: .serif, weight: .semibold))
                        .foregroundStyle(Echno.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Text("Sign In With Your Echno Account To Manage Your Projects.")
                        .font(.title3)
                        .foregroundStyle(Echno.foreground)
                    actions
                        .padding(.top, Echno.Space.xs)
                    version
                }
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity, minHeight: 0)
                .padding(.horizontal, 72)
                .padding(.vertical, 40)
            }
            .defaultScrollAnchor(.center)
            .background(Echno.background)
        }
    }

    // MARK: Content

    private func headline(_ font: Font) -> some View {
        Text("Every Site,\nIn Your Hand.")
            .font(font)
            .foregroundStyle(Echno.foreground)
            .accessibilityAddTraits(.isHeader)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var tagline: some View {
        Text("Where Construction Meets Intelligent Management")
            .font(.echnoTagline)
            .foregroundStyle(Echno.tagline)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        VStack(spacing: Echno.Space.md) {
            notice
            EchnoPrimaryButton(title: "Sign In", isLoading: isAuthenticating) {
                signIn()
            }
            .accessibilityHint("Opens the Echno Sign-In Page In a Secure Browser")
            EchnoSecondaryButton(title: "Create Account", isEnabled: !isAuthenticating) {
                showRegister = true
            }
            Text("You'll Sign In On Echno's Secure Page.")
                .font(.subheadline)
                .foregroundStyle(Echno.tagline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, Echno.Space.xs)
        }
    }

    /// The hosted login, presented over this view's window.
    private func signIn() {
        Task { await session.signIn(using: webAuthenticationSession) }
    }

    /// A sign-in failure, on a card so it reads over the artwork.
    @ViewBuilder
    private var notice: some View {
        if let error = session.error {
            NoticeCard(message: error) { session.error = nil }
        }
    }

    /// Gives support something to quote back, and says which environment a
    /// build talks to unless it is production — so a staging build can never
    /// be mistaken for the real thing.
    private var version: some View {
        let environment = EchnoConfiguration.environment.label.map { " · \($0)" } ?? ""
        return Text("Echno for iOS \(Bundle.main.displayVersion)\(environment)")
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(Echno.tagline)
            .frame(maxWidth: .infinity)
    }
}

#Preview("iPhone") { AuthFlowView(session: .preview()) }

// `traits: .landscapeLeft` only rotates whichever device the canvas has
// selected, and an iPhone stays horizontally compact in landscape — so it
// rendered the phone layout, not the iPad one. Overriding the size class shows
// the two-column layout on any device.
#Preview("Regular width — two column") {
    AuthFlowView(session: .preview())
        .environment(\.horizontalSizeClass, .regular)
}

#Preview("Accessibility XXL") {
    AuthFlowView(session: .preview())
        .environment(\.dynamicTypeSize, .accessibility2)
}
