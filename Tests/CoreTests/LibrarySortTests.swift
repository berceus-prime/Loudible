import Foundation
import Testing
import LoudibleCore

@Suite struct LibrarySortTests {
    static func book(_ asin: String, _ title: String, author: String?, added day: Double?) -> Audiobook {
        Audiobook(
            asin: asin,
            marketplace: .us,
            title: title,
            authors: author.map { [$0] } ?? [],
            purchaseDate: day.map { Date(timeIntervalSince1970: $0 * 86_400) })
    }

    let books = [
        book("B1", "Book 10", author: "Zoë Adams", added: 3),
        book("B2", "book 2", author: nil, added: nil),
        book("B3", "Émile", author: "Andy Weir", added: 1),
        book("B4", "Atlas", author: "Zoë Adams", added: nil),
        book("B5", "Dune", author: "Andy Weir", added: 2),
    ]

    @Test(arguments: [
        (LibrarySort(key: .title, ascending: true), ["B4", "B2", "B1", "B5", "B3"]),
        (LibrarySort(key: .title, ascending: false), ["B3", "B5", "B1", "B2", "B4"]),
        (LibrarySort(key: .author, ascending: true), ["B5", "B3", "B4", "B1", "B2"]),
        (LibrarySort(key: .author, ascending: false), ["B1", "B4", "B3", "B5", "B2"]),
        (LibrarySort(key: .dateAdded, ascending: true), ["B3", "B5", "B1", "B2", "B4"]),
        (LibrarySort.default, ["B1", "B5", "B3", "B2", "B4"]),
    ])
    func sorts(sort: LibrarySort, expected: [String]) {
        #expect(sort.sorted(books).map(\.asin) == expected)
    }

    @Test func roundTripsItsRawValue() {
        for key in LibrarySort.Key.allCases {
            for ascending in [true, false] {
                let sort = LibrarySort(key: key, ascending: ascending)
                #expect(LibrarySort(rawValue: sort.rawValue) == sort)
            }
        }
        #expect(LibrarySort.default.rawValue == "dateAdded.descending")
        #expect(LibrarySort(rawValue: "rating.ascending") == nil)
        #expect(LibrarySort(rawValue: "title.sideways") == nil)
        #expect(LibrarySort(rawValue: "") == nil)
    }
}
