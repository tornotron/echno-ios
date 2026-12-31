import Foundation
import Testing
@testable import EchnoKit

// Every build pointed wherever EchnoConfiguration's Swift defaults
// said, because no build setting defined the ECHNO_* values. Those defaults
// were labelled production and were in fact the staging deployment. The values
// now come from the build configuration alone, and a build that is missing one
// fails at launch naming it, instead of quietly talking to some default.

private let staging: [String: String] = [
    "ECHNO_ENVIRONMENT": "Staging",
    "ECHNO_API_BASE_URL": "https://backend.echno.in",
    "ECHNO_KEYCLOAK_ISSUER": "https://auth.echno.in/realms/echno-realm",
    "ECHNO_KEYCLOAK_CLIENT_ID": "echno-ios-client",
    "ECHNO_OAUTH_REDIRECT_URI": "com.tornotron.echno-ios://oauth/callback",
    "ECHNO_WEB_CONSOLE_URL": "https://ui.echno.in",
]

private func info(_ overrides: [String: String]) -> [String: Any] {
    staging.merging(overrides) { _, new in new }
}

@Suite("Build environment")
struct BuildEnvironmentTests {

    @Test("Changing a session boundary isolates stored credentials")
    func sessionAccounts() throws {
        let original = try BuildEnvironment.resolve(from: staging).sessionAccount
        #expect(original != LegacySession.account)
        for overrides in [
            ["ECHNO_ENVIRONMENT": "Local"],
            ["ECHNO_API_BASE_URL": "https://other.example"],
            ["ECHNO_KEYCLOAK_ISSUER": "https://auth.example"],
            ["ECHNO_KEYCLOAK_CLIENT_ID": "other-client"],
        ] {
            let changed = try BuildEnvironment.resolve(from: info(overrides))
            #expect(changed.sessionAccount != original)
        }
    }

    @Test("A complete set of values resolves to the environment they describe")
    func resolvesCompleteSet() throws {
        let environment = try BuildEnvironment.resolve(from: staging)

        #expect(environment.name == "Staging")
        #expect(environment.apiBaseURL == URL(string: "https://backend.echno.in"))
        #expect(environment.keycloak.issuer == URL(string: "https://auth.echno.in/realms/echno-realm"))
        #expect(environment.keycloak.clientID == "echno-ios-client")
        #expect(environment.keycloak.redirectURI == URL(string: "com.tornotron.echno-ios://oauth/callback"))
        #expect(environment.webConsole == URL(string: "https://ui.echno.in"))
    }

    @Test("A missing value is named, not replaced by a default", arguments: BuildEnvironment.keys)
    func missingValueIsNamed(key: String) {
        var values: [String: Any] = staging
        values[key] = nil
        #expect(throws: BuildEnvironmentError.missing(key)) { try BuildEnvironment.resolve(from: values) }
    }

    @Test("An empty value counts as missing", arguments: BuildEnvironment.keys)
    func emptyValueIsMissing(key: String) {
        // What Info.plist holds when its $(ECHNO_…) build setting is undefined.
        #expect(throws: BuildEnvironmentError.missing(key)) {
            try BuildEnvironment.resolve(from: info([key: " "]))
        }
    }

    @Test("An API URL with a path is refused, because the contract's paths carry /api/v1 already")
    func apiURLMustBeAnOrigin() {
        // The doubled /api/v1 that Spring answered with a 500 "No static
        // resource" — a configuration value that can bring it back is refused.
        #expect(throws: BuildEnvironmentError.notAnOrigin("ECHNO_API_BASE_URL")) {
            try BuildEnvironment.resolve(from: info(["ECHNO_API_BASE_URL": "https://backend.echno.in/api/v1"]))
        }
    }

    @Test("A trailing slash on the API origin is accepted")
    func trailingSlashIsAnOrigin() throws {
        let environment = try BuildEnvironment.resolve(from: info(["ECHNO_API_BASE_URL": "https://backend.echno.in/"]))
        #expect(environment.apiBaseURL.host() == "backend.echno.in")
    }

    @Test(
        "Plain http to another machine is refused: tokens would cross the network in the clear",
        arguments: ["ECHNO_API_BASE_URL", "ECHNO_KEYCLOAK_ISSUER"]
    )
    func plainHTTPIsRefused(key: String) {
        let value =
            key == "ECHNO_API_BASE_URL"
            ? "http://backend.echno.in"
            : "http://auth.echno.in/realms/echno-realm"
        #expect(throws: BuildEnvironmentError.insecure(key)) {
            try BuildEnvironment.resolve(from: info([key: value]))
        }
    }

    @Test("Plain http to this machine is allowed, for a backend run locally")
    func loopbackHTTPIsAllowed() throws {
        let environment = try BuildEnvironment.resolve(
            from: info([
                "ECHNO_ENVIRONMENT": "Local",
                "ECHNO_API_BASE_URL": "http://localhost:8080",
                "ECHNO_KEYCLOAK_ISSUER": "http://127.0.0.1:8180/realms/echno-realm",
            ]))
        #expect(environment.apiBaseURL.port == 8080)
    }

    @Test("A value that is not a URL is named")
    func invalidURLIsNamed() {
        #expect(throws: BuildEnvironmentError.invalidURL("ECHNO_WEB_CONSOLE_URL")) {
            try BuildEnvironment.resolve(from: info(["ECHNO_WEB_CONSOLE_URL": "ui.echno.in"]))
        }
    }

    @Test("Every build that is not production says which environment it is")
    func nonProductionIsLabelled() throws {
        #expect(try BuildEnvironment.resolve(from: staging).label == "Staging")
        #expect(try BuildEnvironment.resolve(from: info(["ECHNO_ENVIRONMENT": "Local"])).label == "Local")
    }

    @Test("A production build carries no label")
    func productionIsUnlabelled() throws {
        let production = try BuildEnvironment.resolve(from: info(["ECHNO_ENVIRONMENT": "Production"]))
        #expect(production.label == nil)
    }
}
