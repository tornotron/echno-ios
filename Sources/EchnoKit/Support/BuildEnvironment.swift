import Foundation

/// Why a build's environment could not be read. Each case names the build
/// setting at fault, so the failure says what to fix.
public enum BuildEnvironmentError: Error, Equatable, Sendable {
    /// The setting is absent or blank.
    case missing(String)
    /// The setting is not an absolute URL with a scheme and a host.
    case invalidURL(String)
    /// The API URL has a path. It must be an origin.
    case notAnOrigin(String)
    /// The setting is plain `http` to a host other than this machine.
    case insecure(String)
}

/// Which backend and identity provider a build talks to.
///
/// Read from the `ECHNO_*` build settings, through `Config/Info.plist`.
public struct BuildEnvironment: Sendable, Equatable {

    /// Every setting a build must define. Public so a test can walk them.
    public static let keys = [
        "ECHNO_ENVIRONMENT",
        "ECHNO_API_BASE_URL",
        "ECHNO_KEYCLOAK_ISSUER",
        "ECHNO_KEYCLOAK_CLIENT_ID",
        "ECHNO_OAUTH_REDIRECT_URI",
        "ECHNO_WEB_CONSOLE_URL",
    ]

    /// "Staging", "Production", "Local" — as the build configuration says.
    public let name: String

    /// The API origin.
    public let apiBaseURL: URL
    public let keycloak: KeycloakConfiguration
    /// Where organizations are created.
    public let webConsole: URL

    /// The Keychain account this build's session is stored under: one per
    /// environment, API origin, issuer and client, so changing any of them
    /// needs a fresh sign-in.
    ///
    /// Each part carries its length, so two different sets of values cannot
    /// join into the same account.
    public var sessionAccount: String {
        let identifiers = [name, apiBaseURL.absoluteString, keycloak.issuer.absoluteString, keycloak.clientID]
        return "keycloak-session:" + identifiers.map { "\($0.utf8.count):\($0)" }.joined()
    }

    /// What the app shows to say which environment it is in, or `nil` in
    /// production, where saying so would only be noise for real users.
    public var label: String? {
        name == "Production" ? nil : name
    }

    /// Reads the environment from an Info.plist dictionary.
    ///
    /// No value has a default. The old defaults were labelled production and
    /// were the staging deployment, which is how every build — Debug included —
    /// came to talk to it with nothing to say so. A build missing
    /// a value is misconfigured, and is better stopped at launch with the
    /// setting named than pointed at whatever a default says.
    ///
    /// - Throws: ``BuildEnvironmentError``, naming the setting.
    public static func resolve(from info: [String: Any]) throws(BuildEnvironmentError) -> BuildEnvironment {
        let name = try string("ECHNO_ENVIRONMENT", in: info)
        let api = try url("ECHNO_API_BASE_URL", in: info)
        // The contract's paths already begin with /api/v1. A base URL that
        // repeats it produced /api/v1/api/v1/…, which Spring answers with a 500
        // that reads like a server fault.
        guard api.path().isEmpty || api.path() == "/", api.query() == nil else {
            throw .notAnOrigin("ECHNO_API_BASE_URL")
        }
        return BuildEnvironment(
            name: name,
            apiBaseURL: api,
            keycloak: KeycloakConfiguration(
                issuer: try url("ECHNO_KEYCLOAK_ISSUER", in: info),
                clientID: try string("ECHNO_KEYCLOAK_CLIENT_ID", in: info),
                redirectURI: try redirect("ECHNO_OAUTH_REDIRECT_URI", in: info)
            ),
            webConsole: try url("ECHNO_WEB_CONSOLE_URL", in: info)
        )
    }

    // MARK: Reading

    private static func string(_ key: String, in info: [String: Any]) throws(BuildEnvironmentError) -> String {
        guard let value = (info[key] as? String)?.trimmingCharacters(in: .whitespaces), !value.isEmpty else {
            throw .missing(key)
        }
        return value
    }

    /// An `https` URL with a host — or `http` to this machine, for a backend
    /// run locally. Plain `http` anywhere else would carry bearer tokens and
    /// the sign-in code across the network in the clear.
    private static func url(_ key: String, in info: [String: Any]) throws(BuildEnvironmentError) -> URL {
        let raw = try string(key, in: info)
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
            let host = url.host(), !host.isEmpty
        else { throw .invalidURL(key) }
        switch scheme {
        case "https":
            return url
        case "http" where loopbackHosts.contains(host.lowercased()):
            return url
        case "http":
            throw .insecure(key)
        default:
            throw .invalidURL(key)
        }
    }

    /// The redirect uses the app's own scheme, not http, so it only has to be
    /// a URL with one.
    private static func redirect(_ key: String, in info: [String: Any]) throws(BuildEnvironmentError) -> URL {
        let raw = try string(key, in: info)
        guard let url = URL(string: raw), let scheme = url.scheme, !scheme.isEmpty else {
            throw .invalidURL(key)
        }
        return url
    }

    private static let loopbackHosts: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]
}
