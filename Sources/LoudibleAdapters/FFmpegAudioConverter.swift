import Foundation
import LoudibleCore
import LoudibleFFmpeg

/// Bridges Core's export interface to the independent FFmpeg package.
public struct FFmpegAudioConverter: AudioConverter {
    private let converter = FFmpegConverter()

    public init() {}

    /// Runtime diagnostics used by the bundled app's self-test.
    public static var libavformatVersion: String { FFmpegConverter.libavformatVersion }
    public static var license: String { FFmpegConverter.license }
    public static var missingComponents: [String] { FFmpegConverter.missingComponents }

    public func convert(_ request: ConversionRequest, progress: @escaping @Sendable (Double) -> Void) async throws {
        do {
            try await converter.convert(Self.map(request), progress: progress)
        } catch let error as FFmpegConversionError {
            throw Self.map(error)
        }
    }

    static func map(_ request: ConversionRequest) -> FFmpegRequest {
        let decryption: FFmpegDecryption = switch request.decryption {
        case .aaxc(let key, let iv): .aaxc(key: key, iv: iv)
        case .aax(let activationBytes): .aax(activationBytes: activationBytes)
        }
        let chapters = request.chapters.map {
            FFmpegChapter(title: $0.title, startMilliseconds: $0.startMilliseconds,
                          endMilliseconds: $0.endMilliseconds)
        }
        let book = request.metadata
        let metadata = FFmpegMetadata(title: book.title, subtitle: book.subtitle, authors: book.authors,
                                      narrators: book.narrators, publisher: book.publisher,
                                      releaseDate: book.releaseDate, asin: book.asin)
        return FFmpegRequest(input: request.input, output: request.output, decryption: decryption,
                             chapters: chapters, metadata: metadata)
    }

    static func map(_ error: FFmpegConversionError) -> ExporterError {
        switch error {
        case .cancelled: .cancelled
        case .failed(let message): .conversion(message)
        }
    }
}
