import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Turns a failed response into an ``APIError``, the same way for every
/// operation.
///
/// Each service still switches exhaustively over its generated `Output`, so a
/// status the document adds later is a compile error rather than a silent
/// fallthrough. But every failure arm goes through here, and the operation
/// states only the messages that are genuinely its own. Before this, each
/// operation wrote its own message and log line per status, and four services
/// in they already disagreed: a 401 the document omits was "unexpected status"
/// in one and "session ended" in another, one logged the backend's
/// `ProblemDetail` and three did not, and an undocumented status was worded
/// three ways (audit F-09). At about thirty modules still to port, that drift
/// would become the largest body of hand-written code in the project.
///
/// ```swift
/// private let failure = ResponseFailure("organizations", messages: [
///     409: "Your organization memberships are being changed. Try again.",
/// ])
/// // …
/// case .conflict(let response):
///     throw await failure.error(409, body: try? response.body.any)
/// ```
struct ResponseFailure: Sendable {

    /// Names the operation in the log line.
    let operation: String

    /// Messages specific to this operation, by status. Anything not here gets
    /// the shared wording.
    let messages: [Int: String]

    /// Statuses whose message is the backend's own `detail`, when it sends
    /// one. For a refusal the person can act on that only the server can word,
    /// such as an NCR that "is open and cannot move to closed", or a
    /// submission missing a required photo. The backend writes these sentences
    /// for people, and they name no one but the record in front of the user.
    let showsDetail: Set<Int>

    init(_ operation: String, messages: [Int: String] = [:], showsDetail: Set<Int> = []) {
        self.operation = operation
        self.messages = messages
        self.showsDetail = showsDetail
    }

    /// The error for `status`, logged with whatever the backend said about it.
    ///
    /// The log line is the point. Without it a failure that reaches the user
    /// cannot be diagnosed: the screen says something went wrong, and nothing
    /// anywhere says what.
    ///
    /// - Parameter body: The response body, when the case has one. A
    ///   `ProblemDetail` in it goes to the log only, never into the message.
    func error(_ status: Int, body: HTTPBody? = nil) async -> APIError {
        var message = messages[status] ?? Self.message(for: status)
        let problem: Components.Schemas.ProblemDetail? = if let body { await Self.problem(in: body) } else { nil }
        if showsDetail.contains(status),
           let detail = problem?.detail?.trimmingCharacters(in: .whitespacesAndNewlines),
           !detail.isEmpty {
            message = detail
        }
        if let problem, let diagnosis = Self.diagnosis(of: problem) {
            // The backend's detail is its own text and can name records or
            // people ("User 5 is already an employee of organization 3"), so it
            // is private: visible in Xcode's console while debugging, redacted
            // in a log collected from someone else's device.
            Log.network.error(
                "\(operation, privacy: .public) failed: \(status, privacy: .public) — \(diagnosis, privacy: .private)"
            )
        } else {
            Log.network.error(
                "\(operation, privacy: .public) failed: \(status, privacy: .public) — \(message, privacy: .public)"
            )
        }
        return APIError(message: message, status: status)
    }

    /// The shared wording for a failed status.
    ///
    /// Says what the person can do about it where there is anything to do. An
    /// operation that can say more, such as "No profile exists for this
    /// account", passes it in ``messages``.
    static func message(for status: Int) -> String {
        switch status {
        case 400: "The request was not accepted."
        case 401: "Your session has ended. Please sign in again."
        case 402: "This organization's subscription does not cover that."
        case 403: "Your account does not have access to that."
        case 404: "That could not be found."
        case 409: "That is being changed elsewhere. Try again."
        case 422: "The request could not be processed."
        case 429: "Too many attempts. Wait a moment and try again."
        case 502, 503: "The server is unreachable. Try again shortly."
        case 500..<600: "The server had a problem. Try again shortly."
        default: "The server answered with an unexpected status (\(status))."
        }
    }

    /// What the backend's `ProblemDetail` says, or `nil` if the body is not one.
    ///
    /// The catch-all handler puts the real cause in `detail` — literally
    /// `"An unexpected error occurred: " + ex.getMessage()`. Read quietly: most
    /// failure bodies are empty or an edge proxy's HTML, and neither is worth a
    /// decoding error in the log.
    static func diagnosis(of body: HTTPBody) async -> String? {
        guard let problem = await problem(in: body) else { return nil }
        return diagnosis(of: problem)
    }

    /// Title and detail as one line, or `nil` when the problem has neither.
    static func diagnosis(of problem: Components.Schemas.ProblemDetail) -> String? {
        let parts = [problem.title, problem.detail].compactMap(\.self).filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ": ")
    }

    /// The body as a `ProblemDetail`, or `nil` if it is not one.
    static func problem(in body: HTTPBody) async -> Components.Schemas.ProblemDetail? {
        guard let data = try? await Data(collecting: body, upTo: 64 << 10) else { return nil }
        return try? JSONDecoder.echno.decode(Components.Schemas.ProblemDetail.self, from: data)
    }
}
