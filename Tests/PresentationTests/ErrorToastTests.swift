import Foundation
import Testing
import WebKit
@testable import LoudibleApp
import LoudibleCore
import LoudiblePresentation
import TestSupport

@MainActor
@Suite struct ErrorToastTests {
    @Test func queuedErrorsKeepFullDiagnosticsAndDismissByIdentity() throws {
        let queue = ErrorToastQueue()
        let diagnostic = "NSURLErrorDomain -1009\nUnderlying error: offline\n" +
            String(repeating: "details ", count: 200)
        queue.present(.download(bookTitle: "Tea", technicalError: diagnostic))
        queue.present(.export(bookTitle: "Coffee", technicalError: "Conversion failed"))
        let first = try #require(queue.notices.first)
        #expect(first.error.title == "Download failed")
        #expect(first.error.detail.contains("Tea"))
        #expect(first.error.technicalError == diagnostic)
        queue.dismiss(first.id)
        #expect(queue.notices.first?.error.title == "Export failed")
        queue.dismiss(first.id)
        #expect(queue.notices.count == 1)
    }

    @Test func browserReportsFailuresButIgnoresCancellationAndCallbacks() {
        let queue = ErrorToastQueue()
        var callbacks = 0
        let callback = Fixtures.callbackURL()
        let coordinator = LoginWebView.Coordinator(
            onCallback: { _ in callbacks += 1 }, isCallback: { $0 == callback },
            onFailure: { queue.present(.signInBrowser(technicalError: $0)) })
        let webView = WKWebView()
        coordinator.webView(webView, didFailProvisionalNavigation: nil, withError: URLError(.cancelled))
        #expect(queue.notices.isEmpty)
        coordinator.webView(webView, didFailProvisionalNavigation: nil, withError: URLError(.notConnectedToInternet))
        coordinator.webView(webView, didFail: nil, withError: URLError(.networkConnectionLost))
        coordinator.webViewWebContentProcessDidTerminate(webView)
        #expect(queue.notices.count == 3)
        #expect(queue.notices.first?.error.technicalError.contains("-1009") == true)
        coordinator.webView(webView, didFailProvisionalNavigation: nil, withError: NSError(
            domain: NSURLErrorDomain, code: NSURLErrorUnsupportedURL,
            userInfo: [NSURLErrorFailingURLErrorKey: callback]))
        #expect(callbacks == 1)
        coordinator.webView(webView, didFail: nil, withError: URLError(.networkConnectionLost))
        coordinator.webViewWebContentProcessDidTerminate(webView)
        #expect(queue.notices.count == 3)
    }

    @Test func batchFailureSummarizesTheSelection() {
        let error = AppError.enqueue(kind: .download, bookCount: 1000, technicalError: "Folder is not writable")
        #expect(error.detail.contains("1000 selected books"))
        #expect(error.detail.count < 200)
        #expect(error.technicalError == "Folder is not writable")
    }
}
