import Foundation

/// Runs `operation`, and returns its result no sooner than `minimum` after
/// starting.
///
/// The minimum counts from the start, not from the end of the work: work slower
/// than the minimum finishes when it finishes, and quick work is held until the
/// minimum is up. Written for the splash, which otherwise vanishes before it is
/// drawn whenever restoring the session is instant — always, for someone with
/// no stored session.
///
/// - Parameters:
///   - minimum: The shortest time the call takes.
///   - clock: What the time is read from. Tests pass one they control.
///   - operation: The work. Its result is returned unchanged.
/// - Returns: What `operation` returned.
public func withMinimumDuration<T: Sendable>(
    _ minimum: Duration,
    clock: some Clock<Duration> = ContinuousClock(),
    operation: @Sendable () async -> T
) async -> T {
    let end = clock.now.advanced(by: minimum)
    let result = await operation()
    try? await Task.sleep(until: end, clock: clock)
    return result
}

extension SessionPhase {

    /// How long the splash stays up at least: echno-android's
    /// `SPLASH_DURATION_MS`, so a launch feels the same on both. Longer if
    /// restoring the session takes longer — see ``withMinimumDuration(_:clock:operation:)``.
    public static let minimumSplash: Duration = .milliseconds(2_500)
}
