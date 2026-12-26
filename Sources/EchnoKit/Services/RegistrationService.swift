import Foundation
import EchnoAPI

/// Why a registration attempt failed, in terms the screen can present.
public enum RegistrationError: Error, Sendable, Equatable {
    /// The draft did not pass local validation. Carries the per-field messages.
    case invalidDraft([RegistrationField: String])
    /// The username or email is already taken.
    case accountExists
    /// The backend rejected the payload.
    case rejected(String)
    /// Anything else, including transport failures.
    case failed(String)
}

extension RegistrationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidDraft: "Some details still need fixing."
        case .accountExists: "An account with those details already exists."
        case .rejected(let reason): reason
        case .failed(let reason): reason
        }
    }
}

/// Creates accounts against `POST /api/v1/auth/register`.
///
/// The endpoint is `permitAll` on the backend and is the one operation this app
/// calls without a session — ``AuthenticationMiddleware`` exempts it by
/// `operationId` so no token is attached.
public struct RegistrationService: Sendable {

    private let client: any RegistrationEndpoint

    package init(client: any RegistrationEndpoint) {
        self.client = client
    }

    /// Registers a new account.
    ///
    /// - Parameter draft: The completed registration form.
    /// - Throws: ``RegistrationError``. Validation runs first, so an obviously
    ///   bad draft never reaches the network.
    public func register(_ draft: RegistrationDraft) async throws {
        let errors = draft.validate()
        guard errors.isEmpty else {
            throw RegistrationError.invalidDraft(errors)
        }

        let output: Operations.AuthController_registerUser.Output
        do {
            output = try await client.AuthController_registerUser(.init(body: .json(try Self.dto(from: draft))))
        } catch {
            throw RegistrationError.failed(APIError.from(error).message)
        }

        switch output {
        case .created:
            return
        // The three a person can act on keep their own cases, because the
        // screen treats them differently. Each is still logged with what the
        // backend said, which for a 400 is the field it refused.
        case .conflict(let response):
            _ = await Self.failure.error(409, body: try? response.body.any)
            throw RegistrationError.accountExists
        case .badRequest(let response):
            throw RegistrationError.rejected(await Self.failure.error(400, body: try? response.body.any).message)
        case .unprocessableContent(let response):
            throw RegistrationError.rejected(await Self.failure.error(422, body: try? response.body.any).message)
        case .forbidden(let response):
            throw RegistrationError.rejected(await Self.failure.error(403, body: try? response.body.any).message)
        case .notFound(let response):
            throw RegistrationError.failed(await Self.failure.error(404, body: try? response.body.any).message)
        case .code402(let response):
            throw RegistrationError.failed(await Self.failure.error(402, body: try? response.body.any).message)
        case .internalServerError(let response):
            throw RegistrationError.failed(await Self.failure.error(500, body: try? response.body.any).message)
        case .badGateway(let response):
            throw RegistrationError.failed(await Self.failure.error(502, body: try? response.body.any).message)
        case .undocumented(let statusCode, _):
            throw RegistrationError.failed(await Self.failure.error(statusCode).message)
        }
    }

    /// The messages only this operation can give; every other status gets
    /// ``ResponseFailure``'s shared wording.
    private static let failure = ResponseFailure(
        "registerUser",
        messages: [
            400: "Some of those details were not accepted.",
            422: "Some of those details were not accepted.",
            403: "Registration is not permitted for those details.",
            404: "The registration service could not be reached.",
        ])

    /// Maps the form draft onto the backend's `UserRegistrationDto`.
    ///
    /// `confirmPassword` is deliberately absent: it exists only to catch a typo
    /// on this device, and sending a second copy of the password would widen its
    /// exposure for no benefit. Enums are sent as their wire values, never their
    /// display labels.
    ///
    /// - Throws: ``RegistrationError/invalidDraft(_:)`` if a field the DTO
    ///   requires is absent. `validate()` already rules that out, so reaching it
    ///   means the two disagree — which is a bug worth an error that names the
    ///   field, not a force-unwrap that crashes in front of a user.
    static func dto(from draft: RegistrationDraft) throws -> Components.Schemas.UserRegistrationDto {
        guard let dateOfBirth = draft.dateOfBirth else {
            throw RegistrationError.invalidDraft([.dateOfBirth: "Date of birth is required"])
        }
        return .init(
            acceptTerms: draft.acceptTerms,
            dateOfBirth: dateOfBirth,
            email: draft.email,
            gender: draft.gender.rawValue,
            name: draft.name,
            password: draft.password,
            phone: draft.phone,
            role: draft.role.flatMap { .init(rawValue: $0.rawValue) },
            userName: draft.userName
        )
    }
}
