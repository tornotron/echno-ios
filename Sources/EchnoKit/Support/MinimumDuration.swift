import Foundation

/// Runs `operation`, and returns its result no sooner than `minimum` after
/// starting.
///
/// The wait runs alongside the work, not after it: work slower than the
/// minimum finishes when it finishes, and quick work is held until the minimum
/// is up. Written for the splash, which otherwise vanishes before it is drawn
/// whenever restoring the session is instant — always, for someone with no
/// stored session.
///
/// - Parameters:
///   - minimum: The shortest time the call takes.
///   - operation: The work. Its result is returned unchanged.
/// - Returns: What `operation` returned.
public func withMinimumDuration<T: Sendable>(
    _ minimum: Duration,
    operation: @Sendable () async -> T
) async -> T {
    async let floor: Void = { try? await Task.sleep(for: minimum) }()
    let result = await operation()
    await floor
    return result
}

extension SessionPhase {

    /// How long the splash stays up at least: echno-android's
    /// `SPLASH_DURATION_MS`, so a launch feels the same on both. Longer if
    /// restoring the session takes longer — see ``withMinimumDuration(_:operation:)``.
    public static let minimumSplash: Duration = .milliseconds(2_500)
}
