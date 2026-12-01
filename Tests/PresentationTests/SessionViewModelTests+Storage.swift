import Foundation
import Testing
import LoudibleCore
import LoudiblePresentation
import TestSupport

extension SessionViewModelTests {
    @Test func saveFailureAfterSignInIsToastedOnce() async throws {
        store.failSave.withLock { $0 = true }
        api.registerHandler.withLock { $0 = { _, _ in Fixtures.session() } }
        let (model, _) = await makeModel()
        let errors = ErrorToastQueue()
        model.onError = { errors.present($0) }
        await model.signIn()
        await model.completeSignIn(with: Fixtures.callbackURL())
        try await waitUntil { await errors.notices.count == 1 }
        #expect(model.isSignedIn)
        #expect(model.errorMessage == nil)
        #expect(errors.notices.first?.error.title == "Couldn’t save your sign-in")
    }

    @Test func refreshStorageWarningsReachToasts() async throws {
        store.stored.withLock { $0 = Fixtures.session(expiresAt: .distantPast) }
        store.failSave.withLock { $0 = true }
        api.refreshHandler.withLock { $0 = { _ in Fixtures.session(accessToken: "refreshed") } }
        let (model, auth) = await makeModel()
        let errors = ErrorToastQueue()
        model.onError = { errors.present($0) }
        _ = try await auth.validSession()
        try await waitUntil { await errors.notices.count == 1 }
        #expect(errors.notices.first?.error.title == "Couldn’t save your sign-in")
        #expect(model.isSignedIn)
    }

    @Test(arguments: [false, true]) func deletionFailuresAreToasted(expired: Bool) async throws {
        store.stored.withLock { $0 = Fixtures.session(expiresAt: expired ? .distantPast : .distantFuture) }
        store.failDelete.withLock { $0 = true }
        api.refreshHandler.withLock { $0 = { _ in throw ExporterError.authenticationRequired } }
        let (model, auth) = await makeModel()
        let errors = ErrorToastQueue()
        model.onError = { errors.present($0) }
        if expired {
            _ = try? await auth.validSession()
        } else {
            await model.signOut()
        }
        try await waitUntil { await errors.notices.count == 1 }
        #expect(errors.notices.first?.error.title == "Couldn’t remove saved credentials")
        #expect(!errors.notices[0].error.technicalError.isEmpty)
    }
}
