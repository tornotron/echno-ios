import Foundation

/// Something the authenticator tells the app without being asked.
public enum SessionEvent: Sendable, Equatable {

    /// The session ended on its own: a refresh was rejected, or there was
    /// nothing to refresh with, and the tokens are gone from the device.
    ///
    /// Never sent for a sign-out — the user knows about that one already.
    case expired
}
