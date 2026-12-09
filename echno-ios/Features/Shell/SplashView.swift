import SwiftUI
import EchnoKit

/// What a launch shows while the stored session is being confirmed.
///
/// Not decoration. Confirming a session means asking Keycloak for a token,
/// which is a network round trip, and before this existed the root started at
/// "signed out" and rendered the sign-in screen — so every returning user
/// watched the front door flash past on the way to their own app. The honest
/// state is *not yet known*, and this is what that looks like.
///
/// It is Android's splash: the skyline artwork full screen, the lockup about
/// a third of the way down in open sky, and the tagline under it. The launch
/// screen is the sky's own colour, so the hand-off from the static launch
/// frame to this one is continuous.
///
/// There is deliberately no progress indicator. A spinner invites the reading
/// that something is slow, and a restore that succeeds is usually too quick to
/// see; the lockup fading up says *starting* without promising a wait.
struct SplashView: View {

    /// Set once on appear so the fade runs forwards, rather than being the
    /// state the view is first drawn in.
    @State private var hasAppeared = false

    /// Someone who has asked for less movement gets the lockup, not the
    /// entrance. Honouring this is not optional — for a vestibular trigger a
    /// scaling logo is a symptom, not a flourish.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSettled: Bool { hasAppeared || reduceMotion }

    var body: some View {
        ZStack {
            SkylineBackground()

            VStack(spacing: Echno.Space.xl) {
                // Weighted 1:2 like Android's spacers, so the lockup sits a
                // third of the way down — clear of the skyline on any height.
                Spacer()
                EchnoWordmark(layout: .stacked)
                Text("Where Construction Meets Intelligent Management")
                    .font(.echnoTagline)
                    .foregroundStyle(Echno.tagline)
                    .multilineTextAlignment(.center)
                Spacer()
                Spacer()
            }
            .padding(.horizontal, Echno.Space.section)
            .opacity(isSettled ? 1 : 0)
            .scaleEffect(isSettled ? 1 : 0.96)
            .animation(
                reduceMotion ? nil : .easeOut(duration: Echno.Motion.entrance),
                value: isSettled
            )
        }
        // The whole screen is one announcement. Without this a screen reader
        // finds a picture and a logo and nothing to say about why.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Starting Echno")
        .onAppear { hasAppeared = true }
    }
}

#Preview {
    SplashView()
}
