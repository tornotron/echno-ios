import OSLog

/// Structured logging.
///
/// Wraps `os.Logger` so log lines land in Console.app and in a sysdiagnose under
/// the right subsystem and category.
///
/// - Important: never log a token or any part of one, a JWT claim set, a
///   request body, or a value from a response. Public text names what failed;
///   anything that may hold data is `privacy: .private`.
public enum Log {

    private static let subsystem = "com.tornotron.echno-ios"

    /// Networking: requests, responses, retries.
    public static let network = Logger(subsystem: subsystem, category: "network")

    /// Auth: sign-in, refresh, keychain, session lifetime.
    public static let auth = Logger(subsystem: subsystem, category: "auth")

    /// Stores: cache reads/writes, invalidation.
    public static let store = Logger(subsystem: subsystem, category: "store")
}
