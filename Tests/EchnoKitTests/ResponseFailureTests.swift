import Foundation
import OpenAPIRuntime
import Testing
@testable import EchnoKit

// Every operation used to switch over its generated Output and write its
// own message and log line for each status. Four services in, they disagreed:
// a 401 the document omits was "unexpected status" in one and "session ended"
// in another, only one logged the backend's ProblemDetail, and the fallback
// for an undocumented status was worded three ways. ResponseFailure is the one
// place that turns a failed status into an APIError; an operation states only
// the messages that are genuinely its own.

@Suite("Response failure")
struct ResponseFailureTests {

    private let failure = ResponseFailure("testOperation")

    @Test(
        "Every failed status keeps its code and gets a message",
        arguments: [400, 401, 402, 403, 404, 409, 418, 422, 429, 500, 502, 503]
    )
    func keepsTheStatus(status: Int) async {
        let error = await failure.error(status)
        #expect(error.status == status)
        #expect(!error.message.isEmpty)
    }

    @Test("A 401 says the session has ended, whether or not the document declares it")
    func unauthorizedIsTheSession() async {
        // The likeliest failure on a call made at launch, and the document
        // omits it for most operations, so it arrives as `.undocumented(401)`.
        let error = await failure.error(401)
        #expect(error.isAuthError)
        #expect(error.message == "Your session has ended. Please sign in again.")
    }

    @Test("An operation's own message replaces the shared one for that status only")
    func overridesApplyPerStatus() async {
        let organizations = ResponseFailure("organizations", messages: [409: "Memberships are changing."])
        #expect(await organizations.error(409).message == "Memberships are changing.")
        #expect(await organizations.error(500).message == (await failure.error(500)).message)
    }

    @Test("A status nobody declared names its code rather than a vague surprise")
    func undeclaredStatusIsNamed() async {
        let error = await failure.error(418)
        #expect(error.message.contains("418"))
    }

    @Test("Server failures share one wording, and an unreachable server another")
    func serverFailuresAreGrouped() async {
        let internalError = await failure.error(500).message
        #expect(await failure.error(504).message == internalError)
        let unreachable = await failure.error(502).message
        #expect(unreachable != internalError)
        #expect(await failure.error(503).message == unreachable)
    }

    @Test("The backend's ProblemDetail is read for the log")
    func problemDetailIsDiagnosed() async {
        // The backend's catch-all puts the real cause in `detail`; the log is
        // the one place it helps.
        let body = HTTPBody(#"{"title":"Internal Server Error","detail":"An unexpected error occurred: boom","status":500}"#)
        let diagnosis = await ResponseFailure.diagnosis(of: body)
        #expect(diagnosis == "Internal Server Error: An unexpected error occurred: boom")
    }

    @Test("The ProblemDetail never reaches the message")
    func problemDetailIsNotShown() async {
        // A 500's detail is an exception message: for whoever is debugging,
        // not whoever is holding the phone.
        let body = HTTPBody(#"{"title":"Internal Server Error","detail":"An unexpected error occurred: boom","status":500}"#)
        let error = await failure.error(500, body: body)
        #expect(!error.message.contains("boom"))
    }

    @Test("A body that is not a ProblemDetail yields no diagnosis", arguments: ["", "<html>502 Bad Gateway</html>", "{}"])
    func unreadableBodyHasNoDiagnosis(raw: String) async {
        #expect(await ResponseFailure.diagnosis(of: HTTPBody(raw)) == nil)
    }
}

@Suite("Status wording across services")
struct StatusConsistencyTests {

    @Test("A server failure is worded the same by every service")
    func serverFailureWording() async throws {
        let user = await failureMessage {
            try await UserService(
                client: StubUserEndpoint(currentUser: {
                    .internalServerError(.init(body: .any(HTTPBody(""))))
                })
            ).currentUser()
        }
        let organizations = await failureMessage {
            try await OrganizationService(
                client: StubOrganizationEndpoint(result: {
                    .internalServerError(.init(body: .any(HTTPBody(""))))
                })
            ).organizations(forUser: 42)
        }
        #expect(user == organizations)
        #expect(user == (await ResponseFailure("any").error(500)).message)
    }

    @Test("An undocumented status is worded the same by every service")
    func undocumentedWording() async {
        let user = await failureMessage {
            try await UserService(
                client: StubUserEndpoint(currentUser: {
                    .undocumented(statusCode: 418, .init())
                })
            ).currentUser()
        }
        let organizations = await failureMessage {
            try await OrganizationService(
                client: StubOrganizationEndpoint(result: {
                    .undocumented(statusCode: 418, .init())
                })
            ).organizations(forUser: 42)
        }
        #expect(user == organizations)
        #expect(user?.contains("418") == true)
    }

    private func failureMessage(_ work: () async throws -> some Any) async -> String? {
        do {
            _ = try await work()
            Issue.record("expected a failure")
            return nil
        } catch let error as APIError {
            return error.message
        } catch {
            Issue.record("expected an APIError, got \(error)")
            return nil
        }
    }
}
