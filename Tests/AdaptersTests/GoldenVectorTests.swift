import Foundation
import Testing
@testable import LoudibleAdapters
import LoudibleCore
import TestSupport

/// Bytes counting up from 200, so serial generation also passes through its rejected values.
private struct CountingRandom: RandomSource {
    private let next = Locked<UInt8>(200)

    func bytes(count: Int) -> Data {
        Data((0..<count).map { _ in
            next.withLock { value in
                defer { value &+= 1 }
                return value
            }
        })
    }

    func uuid() -> UUID { UUID(uuidString: "00000000-0000-4000-8000-000000000001")! }
}

private struct FixedClock: WallClock {
    func now() -> Date { Fixtures.referenceDate }
}

private struct Vectors: Encodable {
    struct Cookie: Encodable {
        let name, value, domain: String
    }

    struct Login: Encodable {
        let marketplace, host, serial, clientID, codeVerifier, codeChallenge, loginURL, userAgent, callbackPath: String
        let cookies: [Cookie]
    }

    struct FormItem: Encodable {
        let name, value, encoded: String
    }

    struct PathAndQuery: Encodable {
        let url, expected: String
    }

    struct Timestamp: Encodable {
        let unixSeconds: Double
        let expected: String
    }

    struct Title: Encodable {
        let title, expected: String
    }

    struct BaseName: Encodable {
        let title, asin, fileExtension, expected: String
    }

    struct AsinInName: Encodable {
        let name: String
        let expected: String?
    }

    struct Search: Encodable {
        let field, term: String
        let matches: Bool
    }

    struct RequestURL: Encodable {
        let url: String
        let asin: String?
        let acr: String?
    }

    struct ByteCount: Encodable {
        let bytes: Int64
        let expected: String
    }

    let comment: String
    let login: [Login]
    let formEncoding: [FormItem]
    let pathAndQuery: [PathAndQuery]
    let timestamps: [Timestamp]
    let sanitizedTitles: [Title]
    let baseNames: [BaseName]
    let asinInFileName: [AsinInName]
    let search: [Search]
    let requests: [RequestURL]
    let byteCounts: [ByteCount]
    let sortedTitles: [String]
}

/// Records what the Swift app computes, as `skia-ui/golden/swift-vectors.json`, for the Rust port
/// to reproduce. Only runs when asked; all inputs are synthetic.
@Suite struct GoldenVectorTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GOLDEN_VECTORS_PATH"] != nil))
    func writeVectors() throws {
        let path = try #require(ProcessInfo.processInfo.environment["GOLDEN_VECTORS_PATH"])
        let vectors = Vectors(
            comment: "Generated from the Swift app by GoldenVectorTests. Synthetic data; do not edit.",
            login: [Marketplace.us, .uk, .japan].map(login),
            formEncoding: formEncoding(),
            pathAndQuery: pathAndQuery(),
            timestamps: [1_800_000_000, 1_800_000_000.5, 1_800_000_000.123456, 0].map {
                Vectors.Timestamp(unixSeconds: $0, expected: RequestSigner.timestamp(Date(timeIntervalSince1970: $0)))
            },
            sanitizedTitles: sanitizedTitles(),
            baseNames: baseNames(),
            asinInFileName: asinInFileName(),
            search: search(),
            requests: requestURLs(),
            byteCounts: byteCounts(),
            sortedTitles: sortedTitles())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.keyEncodingStrategy = .convertToSnakeCase
        try encoder.encode(vectors).write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    private func login(_ marketplace: Marketplace) -> Vectors.Login {
        let login = AudibleLoginFactory(random: CountingRandom(), clock: FixedClock()).makeLogin(for: marketplace)
        return Vectors.Login(
            marketplace: marketplace.id,
            host: marketplace.amazonHost,
            serial: login.device.serial,
            clientID: login.device.clientID,
            codeVerifier: login.codeVerifier,
            codeChallenge: PKCE.codeChallenge(for: login.codeVerifier),
            loginURL: login.loginURL.absoluteString,
            userAgent: login.userAgent ?? "",
            callbackPath: LoginCallback.path,
            cookies: login.cookies.map { Vectors.Cookie(name: $0.name, value: $0.value, domain: $0.domain) })
    }

    private func formEncoding() -> [Vectors.FormItem] {
        [
            ("plain", "abcXYZ019-._~"),
            ("space and plus", "a b+c"),
            ("reserved", "a&b=c/d?e#f%g:h"),
            ("token", "Atnr|synthetic/refresh+token=="),
            ("unicode", "Ünï çødé 日本語 🎧"),
            ("empty", ""),
        ].map { name, value in
            Vectors.FormItem(
                name: name,
                value: value,
                encoded: FormEncoding.encode([URLQueryItem(name: name, value: value)]))
        }
    }

    private func pathAndQuery() -> [Vectors.PathAndQuery] {
        [
            "https://api.audible.com/1.0/library?num_results=50&page=1",
            "https://api.audible.com/1.0/content/B000000001/licenserequest",
            "https://api.audible.com/1.0/library?response_groups=a,b,c&x=%20y+z",
            "https://api.audible.co.uk/1.0/a%20b/c?q=%C3%BC",
            "https://api.audible.com/",
        ].map { Vectors.PathAndQuery(url: $0, expected: RequestSigner.pathAndQuery(of: URL(string: $0)!)) }
    }

    private func sanitizedTitles() -> [Vectors.Title] {
        [
            "Dune: Part One", "AC/DC \\ Live?", "A*B\"C<D>E|F", "Line\nBreak\tTab", "  .hidden title. ", "...", "",
            "Cafe\u{301}", "Soft\u{00AD}hyphen", "Zero\u{200B}width", "Family 👨‍👩‍👧 Story", "A\u{0007}B",
            "Multiple   spaces\u{00A0}here", "Trailing dots...", "ｆｕｌｌ：ｗｉｄｔｈ", "CON", "e\u{301}\u{0323}x",
        ].map { Vectors.Title(title: $0, expected: ExportFileNaming.sanitizedTitle($0)) }
    }

    private func baseNames() -> [Vectors.BaseName] {
        [
            ("Project Hail Mary", "B0123", "m4b"),
            ("T", "B0/../1", "m4b"),
            ("T", "---", "aaxc"),
            (String(repeating: "Ü", count: 400), "B000000001", "m4b"),
            (String(repeating: "Ü", count: 400), "B000000001", "aaxc"),
            (String(repeating: "👨‍👩‍👧", count: 80), "B000000001", "m4b"),
            (String(repeating: "a", count: 300) + ". end", "B000000001", "m4b"),
        ].map { title, asin, ext in
            let book = Audiobook(asin: asin, marketplace: .us, title: title)
            return Vectors.BaseName(
                title: title,
                asin: asin,
                fileExtension: ext,
                expected: ExportFileNaming.baseName(for: book, extension: ext))
        }
    }

    private func asinInFileName() -> [Vectors.AsinInName] {
        [
            "Book [B1].m4b", "Book [B1] (2).m4b", "[A] Book [B1].aaxc", "Book [B-1].m4b", "Book [].m4b", "Book.m4b",
            ".Book [B1].m4b", "Book [B1]", "Book [Ü1].m4b", "Book [B1.m4b", "a.b [B1].c.m4b",
        ].map { Vectors.AsinInName(name: $0, expected: ExportFileNaming.asin(inFileName: $0)) }
    }

    private func requestURLs() -> [Vectors.RequestURL] {
        let library = LibraryRequest.request(page: 3, pageSize: 50, marketplace: .uk).url!.absoluteString
        let metadata = ["CR!SYNTHETIC+a&b=?", "CR!x;y:z@w/v~u$t(s)r*q,p-o.n_m", "CR!a b#c%d"].map { acr in
            let reference = ContentReference(JSON(["acr": acr, "file_version": "7"]))!
            let request = ContentMetadataRequest
                .request(asin: "B000000001", marketplace: .germany, reference: reference)
            return Vectors.RequestURL(url: request.url!.absoluteString, asin: "B000000001", acr: acr)
        }
        return [Vectors.RequestURL(url: library, asin: nil, acr: nil)] + metadata
    }

    private func byteCounts() -> [Vectors.ByteCount] {
        ([0, 1, 49_999, 50_000, 499_999, 500_000, 999_999, 1_000_000, 1_400_000, 1_500_000, 2_500_000, 9_876_543,
            9_999_999, 12_345_678, 19_950_000, 99_949_999, 99_950_000, 132_456_789,
         999_499_999, 999_500_000, 1_000_000_000, 1_234_567_890, 12_345_678_901, 5_000_000_000] as [Int64])
         .map { bytes in
            // The configuration of `TransferProgress.text`.
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            formatter.allowedUnits = .useMB
            formatter.isAdaptive = false
            // Rust is English-only, so the vectors must not depend on this machine's locale.
            let text = formatter.string(fromByteCount: bytes)
                .replacingOccurrences(of: Locale.current.groupingSeparator ?? "", with: "<g>")
                .replacingOccurrences(of: Locale.current.decimalSeparator ?? "", with: ".")
                .replacingOccurrences(of: "<g>", with: ",")
            return Vectors.ByteCount(bytes: bytes, expected: text)
        }
    }

    private func sortedTitles() -> [String] {
        [
            "Book 10", "Book 2", "book 3", "Book 1", "Zebra", "apple", "Äpfel", "Apple", "Éclair", "eclair", "Eclair",
            "Zoë", "Zoe", "Zoey", "10 Things", "9 Things", "2001", "The Hobbit", "the hobbit", "A-Z", "A Z", "AZ",
            "!Bang", "(Paren)", "_under", "日本語", "にほんご", "Über", "Uber", "Book 02", "Book 2a", "ß", "ss",
        ].sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func search() -> [Vectors.Search] {
        [
            ("Café", "cafe"), ("Cafe", "café"), ("Cafe\u{301}", "CAFÉ"), ("Straße", "strasse"), ("STRASSE", "straße"),
            ("Øresund", "oresund"), ("Łódź", "lodz"), ("Æon", "aeon"), ("İstanbul", "istanbul"), ("ıl", "il"),
            ("Ñandú", "nandu"), ("東京", "東"), ("ｆｕｌｌ", "full"), ("がくせい", "かくせい"), ("Ａ", "a"),
            ("Plain", "lai"), ("Plain", "xyz"), ("Йод", "иод"), ("Ёж", "еж"), ("ά", "α"), ("Việt", "viet"),
            ("שָׁלוֹם", "שלום"), ("مُحَمَّد", "محمد"), ("क़", "क"), ("Ǆ", "dž"), ("ﬁn", "fin"), ("ΣΑΣ", "σας"),
            ("ぱ", "は"), ("한", "ᄒ"), ("x\u{20DD}", "x"), ("a\u{1AB0}", "a"), ("a\u{1DC0}", "a"), ("a\u{FE20}", "a"),
        ].map { field, term in
            Vectors.Search(
                field: field,
                term: term,
                matches: field.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil)
        }
    }
}
