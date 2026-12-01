import Foundation
import Testing
import LoudibleCore
import LoudiblePresentation
import TestSupport

extension ExportViewModelTests {
    @Test(arguments: [ExportJob.Kind.download, .export])
    func licenseDenialDetailsReachTheToast(kind: ExportJob.Kind) async throws {
        defer { work.cleanUp() }
        let reason = "License not granted.\nClient / RequesterEligibility: Client does not have access."
        api.licenseHandler.withLock { $0 = { asin, _ in
            throw ExporterError.licenseDenied(asin: asin, reason: reason)
        } }
        let (app, queue) = try await makeApp()
        let book = app.library.books[0]
        if kind == .download { await app.export.download([book]) } else { await app.export.exportOne(book) }
        await queue.waitUntilFinished()
        try await waitUntil { await app.errors.notices.count == 1 }
        #expect(app.errors.notices.first?.error.technicalError ==
            "\(book.title): The download license was denied: \(reason)")
    }

    @Test(arguments: [ExportJob.Kind.download, .export])
    func jobFailureIsToastedOncePerAttempt(kind: ExportJob.Kind) async throws {
        defer { work.cleanUp() }
        let diagnostic = "Synthetic failure: HTTP 503\nAdditional diagnostic details"
        if kind == .download {
            downloader.handler.withLock { $0 = { _, _ in throw ExporterError.download(diagnostic) } }
        } else {
            converter.handler.withLock { $0 = { _ in throw ExporterError.conversion(diagnostic) } }
        }
        let (app, queue) = try await makeApp()
        let book = app.library.books[0]
        for attempt in 1...2 {
            if kind == .download { await app.export.download([book]) } else { await app.export.exportOne(book) }
            await queue.waitUntilFinished()
            try await waitUntil { await app.errors.notices.count == attempt }
            #expect(app.errors.notices.last?.error.title == (kind == .download ? "Download failed" : "Export failed"))
            #expect(app.errors.notices.last?.error.technicalError.contains(diagnostic) == true)
        }
        // More snapshots containing the failed jobs must not reannounce those failures.
        await app.export.cancel()
        #expect(app.errors.notices.count == 2)
    }
}
