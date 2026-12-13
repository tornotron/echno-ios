import Foundation
import Testing
@testable import EchnoKit

// SwiftUI cancels a pull-to-refresh task when the screen redraws during the
// refresh, and the request goes with it. That cancellation surfaced as a
// network failure, so pulling down on the Projects tab said "Couldn't refresh
// the projects" when nothing had gone wrong. A cancelled request is the app's
// own decision, not a failure, and is never shown as one.

@Suite("Cancellation")
struct CancellationTests {

    @Test("A cancelled request is recognised as cancelled", arguments: [
        URLError(.cancelled) as any Error, CancellationError(),
    ])
    func recognised(error: any Error) {
        #expect(APIError.from(error).isCancelled)
    }

    @Test("A cancelled request is not a network failure")
    func notANetworkFailure() {
        // A screen offers Try Again on a network failure, which is wrong for a
        // request the app itself called off.
        #expect(!APIError.from(URLError(.cancelled)).isNetworkFailure)
        #expect(APIError.from(URLError(.notConnectedToInternet)).isNetworkFailure)
    }

    @Test("Other failures are not cancellations")
    func othersAreNot() {
        #expect(!APIError.from(URLError(.timedOut)).isCancelled)
        #expect(!APIError(message: "no", status: 500).isCancelled)
    }
}
