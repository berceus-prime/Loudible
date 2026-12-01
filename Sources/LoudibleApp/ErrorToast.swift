import AppKit
import SwiftUI
import LoudiblePresentation
import LoudibleCore

/// A reusable error toast. The owner controls presentation and dismissal; errors stay visible
/// until dismissed so there is time to read them and copy their technical details.
struct ErrorToast: View {
    let error: AppError
    let dismiss: () -> Void
    @State private var isCopied = false
    @State private var showsDetails = false

    var body: some View {
        ErrorToastContent(
            error: error,
            isCopied: isCopied,
            showsDetails: Binding(get: { showsDetails }, set: { showsDetails = $0 }),
            copy: {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                isCopied = pasteboard.setString(error.technicalError, forType: .string)
            },
            dismiss: dismiss
        )
        .onChange(of: error) { isCopied = false }
    }
}

/// Value-and-action content for error toasts, independent of the clipboard and error source.
struct ErrorToastContent: View {
    let error: AppError
    var isCopied = false
    var showsDetails: Binding<Bool> = .constant(false)
    let copy: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.red)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                Text(error.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(error.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                DisclosureGroup("Details", isExpanded: showsDetails) {
                    ScrollView {
                        Text(error.technicalError)
                            .font(.caption)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 140)
                }
                .font(.callout)
                Button(isCopied ? "Copied" : "Copy Details", systemImage: isCopied ? "checkmark" : "doc.on.doc",
                    action: copy)
                    .controlSize(.small)
                    .help("Copy the full technical error to the clipboard")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Dismiss error")
            .accessibilityLabel("Dismiss error")
        }
        .padding(16)
        .frame(maxWidth: 440, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
    }
}

/// Presents the same pending queue in the window and any modal sign-in sheet.
extension View {
    func errorToasts(_ queue: ErrorToastQueue) -> some View {
        overlay(alignment: .bottomTrailing) {
            if let notice = queue.notices.first {
                ErrorToast(error: notice.error, dismiss: { queue.dismiss(notice.id) })
                    .id(notice.id)
                    .padding(24)
            }
        }
    }
}

#if DEBUG
extension ViewPreviews {
    static var errorToast: [ViewPreview] {
        [
            ViewPreview("errorToastLicenseDenied", "Error toast – license denial details", width: 500, height: 390) {
                ErrorToastContent(
                    error: .download(bookTitle: "A Short History of Tea", technicalError: """
                        A Short History of Tea: The download license was denied: License not granted.
                        Ownership / RequesterEligibility: No purchase rights found for this title.
                        Membership / CustomerThrottled: Please try again later.
                        """),
                    showsDetails: .constant(true), copy: {}, dismiss: {})
                    .padding(24)
            },
            ViewPreview("errorToastDownload", "Error toast – download failed", width: 500, height: 240) {
                ErrorToastContent(
                    error: .download(bookTitle: "A Short History of Tea", technicalError: "HTTP 503"),
                    copy: {}, dismiss: {})
                    .padding(24)
            },
            ViewPreview("errorToastLong", "Error toast – long title", width: 500, height: 300) {
                ErrorToastContent(
                    error: .export(
                        bookTitle: "The Collected Adventures of Maximiliane Alexandra Featherstonehaugh-Smythe",
                        technicalError: "Conversion failed: Unable to open output file (Permission denied)."),
                    copy: {}, dismiss: {})
                    .padding(24)
            },
            ViewPreview("errorToastNarrow", "Error toast – credential storage", width: 340, height: 300) {
                ErrorToastContent(
                    error: .credentialStorage(CredentialStorageFailure(operation: .save,
                        technicalError: "Keychain save failed: OSStatus -25293")),
                    copy: {}, dismiss: {})
                    .padding(24)
            },
            ViewPreview("errorToastCopied", "Error toast – copied", width: 500, height: 240) {
                ErrorToastContent(
                    error: .credentialStorage(CredentialStorageFailure(operation: .delete,
                        technicalError: "Keychain delete failed: OSStatus -25293")),
                    isCopied: true, copy: {}, dismiss: {})
                    .padding(24)
            },
            ViewPreview("errorToastDark", "Error toast – sign-in browser, dark", width: 500, height: 210) {
                ErrorToastContent(
                    error: .signInBrowser(technicalError: "NSURLErrorDomain Code=-1009: The connection is offline."),
                    copy: {}, dismiss: {})
                    .padding(24)
                    .preferredColorScheme(.dark)
            },
        ]
    }
}
#endif
