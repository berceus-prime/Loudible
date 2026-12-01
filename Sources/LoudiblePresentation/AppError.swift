import Foundation
import Observation
import LoudibleCore

/// Failures presented as toasts, with readable guidance separate from the full diagnostic.
public enum AppError: Equatable, Sendable {
    case download(bookTitle: String, technicalError: String)
    case export(bookTitle: String, technicalError: String)
    case enqueue(kind: ExportJob.Kind, bookCount: Int, technicalError: String)
    case signInBrowser(technicalError: String)
    case credentialStorage(CredentialStorageFailure)

    public var title: String {
        switch self {
        case .download: "Download failed"
        case .export: "Export failed"
        case .enqueue(let kind, _, _): kind == .download ? "Couldn’t start downloads" : "Couldn’t start exports"
        case .signInBrowser: "Sign-in page couldn’t load"
        case .credentialStorage(let failure):
            switch failure.operation {
            case .load: "Couldn’t restore your sign-in"
            case .save: "Couldn’t save your sign-in"
            case .delete: "Couldn’t remove saved credentials"
            }
        }
    }

    public var detail: String {
        switch self {
        case .download(let title, _): "“\(title)” couldn’t be downloaded. Try downloading the book again."
        case .export(let title, _): "“\(title)” couldn’t be exported to M4B. Try exporting the book again."
        case .enqueue(_, let count, _):
            "Couldn’t queue \(count) selected \(count == 1 ? "book" : "books"). "
                + "Check that the download folder is writable, then try again."
        case .signInBrowser: "Check your connection, then try signing in with your web browser."
        case .credentialStorage(let failure):
            switch failure.operation {
            case .load: "Your saved credentials couldn’t be read. Try signing in again."
            case .save: "You’re signed in, but your credentials couldn’t be saved. You may need to sign in next time."
            case .delete: "Your saved credentials couldn’t be removed. They may be restored next time you open the app."
            }
        }
    }

    public var technicalError: String {
        switch self {
        case .download(_, let diagnostic), .export(_, let diagnostic), .signInBrowser(let diagnostic): diagnostic
        case .enqueue(_, _, let diagnostic): diagnostic
        case .credentialStorage(let failure): failure.technicalError
        }
    }
}

/// Keeps simultaneous failures in arrival order until each is explicitly dismissed.
@MainActor
@Observable
public final class ErrorToastQueue {
    public struct Notice: Identifiable, Sendable {
        public let id = UUID()
        public let error: AppError
    }

    public private(set) var notices: [Notice] = []

    public init() {}

    public func present(_ error: AppError) {
        notices.append(Notice(error: error))
    }

    /// Uses identity so a stale dismiss action cannot remove a newer error.
    public func dismiss(_ id: UUID) {
        notices.removeAll { $0.id == id }
    }
}
