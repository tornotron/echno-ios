import Foundation

/// Creates an account.
public protocol AccountRegistering: Sendable {
    /// Creates the account `draft` describes.
    ///
    /// - Throws: ``RegistrationError``.
    func register(_ draft: RegistrationDraft) async throws
}

extension RegistrationService: AccountRegistering {}
