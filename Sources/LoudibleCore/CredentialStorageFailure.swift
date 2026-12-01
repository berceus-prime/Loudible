import Foundation

/// A credential-storage failure that does not necessarily invalidate the in-memory session.
public struct CredentialStorageFailure: Equatable, Sendable {
    public enum Operation: Sendable {
        case load, save, delete
    }

    public let operation: Operation
    public let technicalError: String

    public init(operation: Operation, technicalError: String) {
        self.operation = operation
        self.technicalError = technicalError
    }
}
