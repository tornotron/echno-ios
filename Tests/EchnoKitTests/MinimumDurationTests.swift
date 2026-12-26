import Foundation
import Testing
@testable import EchnoKit

/// A clock that moves only when it is told to, or when something sleeps on it.
/// Sleeping takes no real time, so a busy machine makes no difference.
private final class ManualClock: Clock, @unchecked Sendable {

    struct Instant: InstantProtocol {
        var offset: Duration = .zero

        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private let lock = NSLock()
    private var current = Instant()

    let minimumResolution: Duration = .zero
    var now: Instant { lock.withLock { current } }

    func advance(by duration: Duration) {
        lock.withLock { current = current.advanced(by: duration) }
    }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        lock.withLock { current = max(current, deadline) }
    }
}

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
        // On a clock of its own, where nobody waits: 300 ms of work against a
        // 200 ms minimum ends at exactly 300, and at 500 if the minimum is
        // added to it. Measured in real time, this test failed changes that had
        // nothing to do with it: a busy CI runner stretches any sleep past any
        // bound.
        let clock = ManualClock()
        let start = clock.now
        _ = await withMinimumDuration(.milliseconds(200), clock: clock) {
            clock.advance(by: .milliseconds(300))
            return true
        }
        #expect(start.duration(to: clock.now) == .milliseconds(300))
    }

    @Test("The splash is held as long as Android's")
    func matchesAndroid() {
        // echno-android's SPLASH_DURATION_MS, so a launch feels the same on both.
        #expect(SessionPhase.minimumSplash == .milliseconds(2_500))
    }
}
