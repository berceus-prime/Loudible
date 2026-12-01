import Foundation
import Testing
@testable import LoudibleFFmpeg

@Suite struct MetadataTests {
    @Test func writesBookTagsAndOmitsEmptyOptionalValues() {
        let metadata = FFmpegMetadata(title: "Title", subtitle: "Subtitle", authors: ["A", "B"],
                                      narrators: ["N"], publisher: "Publisher", releaseDate: "2024-01-02", asin: "TEST")
        let tags = Dictionary(uniqueKeysWithValues: FFmpegConverter.metadata(for: metadata))
        #expect(tags["title"] == "Title")
        #expect(tags["album"] == "Title")
        #expect(tags["artist"] == "A, B")
        #expect(tags["album_artist"] == "A, B")
        #expect(tags["composer"] == "N")
        #expect(tags["description"] == "Subtitle")
        #expect(tags["copyright"] == "Publisher")
        #expect(tags["date"] == "2024-01-02")
        #expect(tags["comment"] == "ASIN: TEST")

        let sparse = FFmpegMetadata(title: "T", subtitle: nil, authors: [], narrators: [],
                                    publisher: nil, releaseDate: nil, asin: "S")
        let sparseTags = Dictionary(uniqueKeysWithValues: FFmpegConverter.metadata(for: sparse))
        #expect(sparseTags["artist"] == nil)
        #expect(sparseTags["composer"] == nil)
        #expect(sparseTags["description"] == nil)
    }
}
