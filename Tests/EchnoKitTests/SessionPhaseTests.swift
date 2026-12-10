import Foundation
import Testing
@testable import EchnoKit

@Suite("Session phase")
struct SessionPhaseTests {

    @Test("A launch begins by restoring, so the sign-in screen is never the first thing shown")
    func launchBeginsByRestoring() {
        // The bug this exists to stop: starting at .signedOut renders the
        // sign-in screen, and restoring a stored session is asynchronous, so a
        // returning user watched the front door flash past on every launch.
        #expect(SessionPhase.initial == .restoring)
        #expect(SessionPhase.initial.screen == .splash)
    }

    @Test(
        "A phase that has not resolved yet shows the splash, not a decision",
        arguments: [SessionPhase.restoring]
    )
    func unresolvedShowsSplash(phase: SessionPhase) {
        #expect(phase.screen == .splash)
    }

    @Test(
        "Both signed-out phases show the front door",
        arguments: [SessionPhase.signedOut, .signingIn]
    )
    func signedOutShowsSignIn(phase: SessionPhase) {
        #expect(phase.screen == .signIn)
    }

    @Test("A signed-in phase shows the app")
    func signedInShowsApp() {
        #expect(SessionPhase.signedIn.screen == .app)
    }

    @Test("Every phase maps to a screen")
    func everyPhaseIsMapped() {
        // Derived from CaseIterable rather than listed, so a phase added later
        // cannot quietly fall through to whatever the last case happened to be.
        for phase in SessionPhase.allCases {
            #expect(SessionPhase.Screen.allCases.contains(phase.screen))
        }
        #expect(SessionPhase.allCases.count == 4)
    }

    @Test("No phase carries an appearance of its own")
    func noPhaseForcesAnAppearance() {
        // There was a `prefersDarkAppearance` here, and the auth screens were
        // dark in every appearance because of it. They follow the system now,
        // so the property is gone rather than returning false everywhere —
        // the phase has no opinion about appearance at all, and a property
        // that always answers the same thing is a place for one to grow back.
        //
        // What is left is the screen mapping, and it is the only thing a phase
        // decides.
        #expect(SessionPhase.Screen.allCases.count == 3)
    }

    @Test("A launch that restored its session opens the app")
    func restoredOpensApp() {
        #expect(SessionPhase.afterRestoring(failure: nil) == .signedIn)
    }

    @Test("A launch whose session is over goes to sign-in")
    func endedSessionSignsOut() {
        #expect(SessionPhase.afterRestoring(failure: AuthError.sessionExpired) == .signedOut)
    }

    @Test("A launch that cannot read the Keychain goes to sign-in")
    func unreadableSessionSignsOut() {
        // There is no session the app can use. Signing in writes a new one
        // over whatever could not be read.
        #expect(SessionPhase.afterRestoring(failure: AuthError.keychain(-25308)) == .signedOut)
    }

    @Test(
        "A launch that could not reach the identity provider keeps the session",
        arguments: [
            URLError(.notConnectedToInternet) as any Error,
            URLError(.timedOut),
            URLError(.networkConnectionLost),
            AuthError.provider("Sign-in service returned 503.")
        ]
    )
    func unreachableKeepsSession(failure: any Error) {
        // F-04: on a site with no signal, a launch with an expired access
        // token could not refresh, and the app showed the sign-in screen —
        // whose browser could not load either — though the refresh token on
        // the device was good. The authenticator keeps the tokens for exactly
        // these failures; the launch now agrees with it, opens the app, and
        // lets the first request say it is offline, with a retry.
        #expect(SessionPhase.afterRestoring(failure: failure) == .signedIn)
    }

    @Test("An ended session returns a signed-in app to the front door")
    func expiryEndsSignedIn() {
        #expect(SessionPhase.signedIn.endsOnSessionExpiry)
    }

    @Test(
        "An ended session leaves a launch or a sign-in to settle on its own",
        arguments: [SessionPhase.restoring, .signedOut, .signingIn]
    )
    func expiryLeavesOtherPhases(phase: SessionPhase) {
        // A restore decides from the same failure itself. A sign-in under way
        // is about to replace the tokens, and tearing it down would discard
        // the session the user is creating — a refresh of the old one ending
        // late is not news.
        #expect(!phase.endsOnSessionExpiry)
    }

}
