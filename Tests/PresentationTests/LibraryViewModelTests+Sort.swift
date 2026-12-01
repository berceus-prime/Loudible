import Foundation
import Testing
import LoudibleCore
import LoudiblePresentation
import TestSupport

// MARK: Sorting

extension LibraryViewModelTests {
    @Test func sortOrdersVisibleBooksAndIsSaved() async throws {
        api.libraryHandler.withLock {
            $0 = { _, _, marketplace, _ in
                guard marketplace == .us else { return LibraryPage(entries: []) }
                return LibraryPage(entries: [
                    Fixtures.entry("B1", title: "Beta"),
                    Fixtures.entry("B2", title: "Alpha"),
                    Fixtures.entry("B3", title: "Alphabet"),
                ])
            }
        }
        var saved: [LibrarySort] = []
        let auth = AuthenticationCoordinator(api: api, store: store, clock: TestClock())
        try await auth.restore()
        let model = LibraryViewModel(
            service: LibraryService(api: api, auth: auth, pageSize: 100),
            sort: LibrarySort(key: .title, ascending: true),
            saveSort: { saved.append($0) })
        model.isSignedIn = true
        await model.refresh()
        #expect(model.visibleBooks.map(\.asin) == ["B2", "B3", "B1"])
        #expect(model.books.map(\.asin) == ["B1", "B2", "B3"])

        model.searchText = "alpha"
        model.sort.ascending = false
        #expect(model.visibleBooks.map(\.asin) == ["B3", "B2"])
        model.sort = LibrarySort(key: .title, ascending: false)
        model.reset()
        #expect(model.sort == LibrarySort(key: .title, ascending: false))
        #expect(saved == [LibrarySort(key: .title, ascending: false)])
    }
}
