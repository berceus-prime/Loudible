import Foundation

/// Inputs for one in-process AAX or AAXC remux.
public struct FFmpegRequest: Sendable, Equatable {
    public var input: URL
    public var output: URL
    public var decryption: FFmpegDecryption
    public var chapters: [FFmpegChapter]
    public var metadata: FFmpegMetadata

    public init(input: URL, output: URL, decryption: FFmpegDecryption, chapters: [FFmpegChapter],
                metadata: FFmpegMetadata) {
        self.input = input
        self.output = output
        self.decryption = decryption
        self.chapters = chapters
        self.metadata = metadata
    }
}

/// Key material accepted by FFmpeg's Audible demuxer.
public enum FFmpegDecryption: Sendable, Equatable {
    case aaxc(key: Data, iv: Data)
    case aax(activationBytes: Data)
}

/// A chapter expressed in milliseconds.
public struct FFmpegChapter: Sendable, Equatable {
    public var title: String
    public var startMilliseconds: Int
    public var endMilliseconds: Int

    public init(title: String, startMilliseconds: Int, endMilliseconds: Int) {
        self.title = title
        self.startMilliseconds = startMilliseconds
        self.endMilliseconds = endMilliseconds
    }

    public var lengthMilliseconds: Int { endMilliseconds - startMilliseconds }
}

/// Book details written over the source audio's tags.
public struct FFmpegMetadata: Sendable, Equatable {
    public var title: String
    public var subtitle: String?
    public var authors: [String]
    public var narrators: [String]
    public var publisher: String?
    public var releaseDate: String?
    public var asin: String

    public init(title: String, subtitle: String?, authors: [String], narrators: [String],
                publisher: String?, releaseDate: String?, asin: String) {
        self.title = title
        self.subtitle = subtitle
        self.authors = authors
        self.narrators = narrators
        self.publisher = publisher
        self.releaseDate = releaseDate
        self.asin = asin
    }
}

/// Errors from the remux operation, independent of the host app's error model.
public enum FFmpegConversionError: Error, Sendable, Equatable {
    case cancelled
    case failed(String)
}
