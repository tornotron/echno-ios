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
        // Work as long as the minimum: run side by side they take one second,
        // one after the other at least two. The bound sits well between, so a
        // busy CI runner cannot push the right answer past it — it once
        // stretched a 300 ms sleep to 640 ms, when this test used 300 ms of
        // work against a 200 ms minimum and a 480 ms bound, and failed a
        // change that had nothing to do with it. A sleep can run long, never
        // short, so the wrong answer can never fall under the bound.
        let start = clock.now
        _ = await withMinimumDuration(.seconds(1)) {
            try? await Task.sleep(for: .seconds(1))
            return true
        }
        let elapsed = clock.now - start
        #expect(elapsed >= .seconds(1))
        #expect(elapsed < .milliseconds(1_800), "took \(elapsed): the minimum was added to the work")
    }

    @Test("The splash is held as long as Android's")
    func matchesAndroid() {
        // echno-android's SPLASH_DURATION_MS, so a launch feels the same on both.
        #expect(SessionPhase.minimumSplash == .milliseconds(2_500))
    }
}
