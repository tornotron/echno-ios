import Foundation
import Testing
@testable import EchnoKit

@Suite("Minimum duration")
struct MinimumDurationTests {

    private let clock = ContinuousClock()

    @Test("Quick work is held until the minimum has passed")
    func holdsQuickWork() async {
        // The splash: a launch with no stored session finishes restoring at
        // once, and without the hold the splash is replaced before it is drawn.
        let start = clock.now
        let result = await withMinimumDuration(.milliseconds(200)) { 42 }
        #expect(result == 42)
        #expect(clock.now - start >= .milliseconds(200))
    }

    @Test("Slow work is not made slower: the minimum runs alongside it, not after")
    func doesNotAddToSlowWork() async {
        // A restore that takes 300 ms should end at about 300 ms, not 500.
        let start = clock.now
        _ = await withMinimumDuration(.milliseconds(200)) {
            try? await Task.sleep(for: .milliseconds(300))
            return true
        }
        let elapsed = clock.now - start
        #expect(elapsed >= .milliseconds(300))
        #expect(elapsed < .milliseconds(480), "took \(elapsed): the minimum was added to the work")
    }

    @Test("The splash is held as long as Android's")
    func matchesAndroid() {
        // echno-android's SPLASH_DURATION_MS, so a launch feels the same on both.
        #expect(SessionPhase.minimumSplash == .milliseconds(2_500))
    }
}
