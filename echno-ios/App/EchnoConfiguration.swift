import Foundation
import EchnoKit

/// Where this build points and how it identifies itself.
///
/// Read from the `ECHNO_*` build settings in `Config/*.xcconfig`, through
/// `Config/Info.plist`: Debug and Staging point at the staging deployment,
/// Release at a placeholder until a production deployment exists. None of the
/// values is a secret — the iOS Keycloak client is public and uses PKCE — see
/// `CLAUDE.md` § Security.
///
/// There are no defaults here any more. The old ones were labelled production
/// and were the staging deployment, which is how every build came to talk to
/// it with nothing to say so (audit F-10). The rules for reading the values
/// live in ``EchnoKit/BuildEnvironment``, where they are tested.
enum EchnoConfiguration {

    /// The environment, read once.
    ///
    /// A build that cannot say where it points is misconfigured. Stopping at
    /// launch with the setting named is the useful failure — it cannot get
    /// past the first run in a simulator — where carrying on would talk to
    /// whatever a default happened to be.
    static let environment: BuildEnvironment = {
        do {
            return try BuildEnvironment.resolve(from: Bundle.main.infoDictionary ?? [:])
        } catch {
            fatalError("Build configuration: \(error). Check the ECHNO_* settings in Config/*.xcconfig.")
        }
    }()

    static var keycloak: KeycloakConfiguration { environment.keycloak }

    /// The API origin.
    static var server: ServerEnvironment { .custom(environment.apiBaseURL) }

    /// Where organizations are created.
    ///
    /// Creating one is `organization:admin`, so it is web-console only and the
    /// empty state links here rather than offering a button that cannot work.
    /// Joining is by an emailed invitation, which the backend links on the next
    /// sign-in.
    static var webConsole: URL { environment.webConsole }
}
