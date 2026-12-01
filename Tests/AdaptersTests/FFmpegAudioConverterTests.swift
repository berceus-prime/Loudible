import Foundation
import LoudibleCore
import LoudibleFFmpeg
import Testing
@testable import LoudibleAdapters

@Suite struct FFmpegAudioConverterTests {
    @Test func mapsAAXCRequestWithoutChangingValues() {
        let request = makeRequest(decryption: .aaxc(key: Data([1, 2]), iv: Data([3, 4])))
        let mapped = FFmpegAudioConverter.map(request)
        #expect(mapped.input == request.input)
        #expect(mapped.output == request.output)
        #expect(mapped.decryption == .aaxc(key: Data([1, 2]), iv: Data([3, 4])))
        #expect(mapped.chapters == [FFmpegChapter(title: "One", startMilliseconds: 100, endMilliseconds: 300)])
        #expect(mapped.metadata.title == "Synthetic")
        #expect(mapped.metadata.authors == ["Author"])
        #expect(mapped.metadata.asin == "TEST")
    }

    @Test func mapsAAXAndErrors() {
        let request = makeRequest(decryption: .aax(activationBytes: Data([1, 2, 3, 4])))
        #expect(FFmpegAudioConverter.map(request).decryption == .aax(activationBytes: Data([1, 2, 3, 4])))
        #expect(FFmpegAudioConverter.map(.cancelled) == .cancelled)
        #expect(FFmpegAudioConverter.map(.failed("synthetic failure")) == .conversion("synthetic failure"))
    }

    private func makeRequest(decryption: ContentLicense.Decryption) -> ConversionRequest {
        let book = Audiobook(asin: "TEST", marketplace: .us, title: "Synthetic", authors: ["Author"])
        return ConversionRequest(input: URL(fileURLWithPath: "/tmp/input.aaxc"),
                                 output: URL(fileURLWithPath: "/tmp/output.m4b"),
                                 decryption: decryption,
                                 chapters: [Chapter(title: "One", startMilliseconds: 100, lengthMilliseconds: 200)],
                                 metadata: BookMetadata(book: book))
    }
}
