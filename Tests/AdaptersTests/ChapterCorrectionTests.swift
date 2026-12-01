import Foundation
import Testing
@testable import LoudibleAdapters
import LoudibleCore
import TestSupport

@Suite struct ChapterCorrectionTests {
    private let asin = "B000000001"
    private let corrected = [Chapter(title: "Corrected", startMilliseconds: 0, lengthMilliseconds: 190_000)]

    private func reference() -> [String: Any] {
        ["acr": "CR!SYNTHETIC+a&b=?", "asin": asin, "codec": "mp4a.40.2", "content_format": "AAX_44_128",
         "content_size_in_bytes": 123456, "file_version": "7", "marketplace": "synthetic-store",
         "sku": "synthetic-sku", "tempo": "1.0", "version": "synthetic-version"]
    }

    private func licenseData(reference: [String: Any]?) throws -> Data {
        var root = try Fixture.json("license-aaxc.json")
        var license = try #require(root["content_license"] as? [String: Any])
        var metadata = try #require(license["content_metadata"] as? [String: Any])
        metadata["content_reference"] = reference
        license["content_metadata"] = metadata
        root["content_license"] = license
        return try JSONSerialization.data(withJSONObject: root)
    }

    private func metadataData(reference: [String: Any]? = nil) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["content_metadata": [
            "content_reference": reference ?? self.reference(),
            "chapter_info": ["runtime_length_ms": 190_000, "chapters": [
                ["title": "Corrected", "start_offset_ms": 0, "length_ms": 190_000],
            ]],
        ]])
    }

    private func api(_ transport: MockTransport) -> AudibleHTTPAPI {
        AudibleHTTPAPI(transport: transport, random: SequentialRandom(), clock: TestClock())
    }

    private func original(_ data: Data) throws -> ContentLicense {
        let response = HTTPURLResponse(url: URL(string: "https://api.audible.com")!, statusCode: 200,
                                       httpVersion: nil, headerFields: nil)!
        return try LicenseParser.license(from: data, response: response, asin: asin, session: Fixtures.session())
    }

    @Test func correctsChaptersWithUnsignedRequestToBooksStore() async throws {
        let license = try licenseData(reference: reference())
        var matching = reference()
        matching["file_version"] = 7 // Numeric and string versions describe the same content.
        let metadata = try metadataData(reference: matching)
        let transport = MockTransport { request in
            .init(status: 200, body: request.httpMethod == "POST" ? license : metadata, headers: [:])
        }
        let result = try await api(transport).license(for: asin, marketplace: .uk, session: Fixture.signingSession())
        let before = try original(license)
        #expect(result.chapters == corrected)
        #expect(result.runtimeMilliseconds == 190_000)
        #expect(result.downloadURL == before.downloadURL)
        #expect(result.decryption == before.decryption)
        #expect(result.codec == before.codec && result.contentFormat == before.contentFormat)
        #expect(transport.requests.current.map(\.httpMethod) == ["POST", "GET"])
        let request = try #require(transport.requests.current.last)
        #expect(request.url?.host == "api.audible.co.uk")
        #expect(request.url?.path == "/1.0/content/\(asin)/metadata")
        #expect(request
            .queryItems == ["response_groups": "chapter_info,content_reference", "chapter_titles_type": "Tree",
                                      "acr": "CR!SYNTHETIC+a&b=?", "drm_type": "Adrm", "file_version": "7"])
        #expect(request.url?.absoluteString.contains("%2B") == true)
        #expect(request.httpBody == nil)
        #expect(request.allHTTPHeaderFields?.keys.contains { $0.lowercased().hasPrefix("x-adp-") } == false)
    }

    @Test(arguments: ["acr", "asin", "codec", "content_format", "content_size_in_bytes", "file_version",
                      "marketplace", "sku", "tempo", "version"])
    func mismatchedReferenceKeepsOriginal(field: String) async throws {
        let license = try licenseData(reference: reference())
        var mismatch = reference()
        mismatch[field] = field == "file_version" ? "8" : "different"
        let metadata = try metadataData(reference: mismatch)
        let transport = MockTransport { request in
            .init(status: 200, body: request.httpMethod == "POST" ? license : metadata, headers: [:])
        }
        let result = try await api(transport).license(for: asin, marketplace: .us, session: Fixture.signingSession())
        #expect(result == (try original(license)))
    }

    @Test(arguments: ["missing", "no-acr", "empty-acr", "no-version", "bad-version"])
    func unusableLicenseReferenceSkipsMetadata(kind: String) async throws {
        var value = reference()
        switch kind {
        case "no-acr": value.removeValue(forKey: "acr")
        case "empty-acr": value["acr"] = " "
        case "no-version": value.removeValue(forKey: "file_version")
        case "bad-version": value["file_version"] = "invalid"
        default: break
        }
        let license = try licenseData(reference: kind == "missing" ? nil : value)
        let transport = MockTransport(status: 200, body: license)
        let result = try await api(transport).license(for: asin, marketplace: .us, session: Fixture.signingSession())
        #expect(result == (try original(license)))
        #expect(transport.requests.current.count == 1)
    }

    @Test(arguments: ["transport", "401", "404", "500", "invalid-json", "missing-metadata", "missing-reference",
                      "missing-chapters", "empty-chapters", "invalid-chapter", "missing-runtime"])
    func metadataFailureKeepsOriginal(kind: String) async throws {
        let license = try licenseData(reference: reference())
        var root = try #require(JSONSerialization.jsonObject(with: metadataData()) as? [String: Any])
        var metadata = try #require(root["content_metadata"] as? [String: Any])
        var info = try #require(metadata["chapter_info"] as? [String: Any])
        if kind == "missing-reference" { metadata.removeValue(forKey: "content_reference") }
        if kind == "missing-chapters" { info.removeValue(forKey: "chapters") }
        if kind == "empty-chapters" { info["chapters"] = [] as [String] }
        if kind == "invalid-chapter" { info["chapters"] = [["start_offset_ms": -1, "length_ms": 10]] }
        if kind == "missing-runtime" { info.removeValue(forKey: "runtime_length_ms") }
        metadata["chapter_info"] = info
        root["content_metadata"] = kind == "missing-metadata" ? nil : metadata
        let body = kind == "invalid-json" ? Data("invalid".utf8) : try JSONSerialization.data(withJSONObject: root)
        let transport = MockTransport { request in
            if request.httpMethod == "POST" { return .init(status: 200, body: license, headers: [:]) }
            if kind == "transport" { throw URLError(.timedOut) }
            return .init(status: Int(kind) ?? 200, body: body, headers: [:])
        }
        let result = try await api(transport).license(for: asin, marketplace: .us, session: Fixture.signingSession())
        #expect(result == (try original(license)))
        #expect(transport.requests.current.count == 2)
    }

    @Test(arguments: ["license-denied.json", "license-missing-key.json", "license-widevine.json"])
    func invalidLicenseDoesNotRequestMetadata(fixture: String) async throws {
        let transport = MockTransport(status: 200, body: try Fixture.data(fixture))
        await #expect(throws: ExporterError.self) {
            try await api(transport).license(for: asin, marketplace: .us, session: Fixture.signingSession())
        }
        #expect(transport.requests.current.count == 1)
    }

    @Test func metadataCancellationStopsTheJob() async throws {
        let license = try licenseData(reference: reference())
        let started = AsyncGate(), release = AsyncGate()
        let transport = MockTransport { request in
            if request.httpMethod == "POST" { return .init(status: 200, body: license, headers: [:]) }
            await started.open()
            await release.wait()
            throw URLError(.cancelled)
        }
        let api = api(transport)
        let session = try Fixture.signingSession()
        let task = Task { try await api.license(for: asin, marketplace: .us, session: session) }
        await started.wait()
        task.cancel()
        await release.open()
        await #expect(throws: ExporterError.cancelled) { try await task.value }
    }

    @Test func correctedChaptersReachManifestAndExport() async throws {
        let license = try licenseData(reference: reference()), metadata = try metadataData()
        let transport = MockTransport { request in
            .init(status: 200, body: request.httpMethod == "POST" ? license : metadata, headers: [:])
        }
        let api = api(transport)
        let auth = AuthenticationCoordinator(api: api, store: InMemoryCredentialStore(try Fixture.signingSession()),
                                             clock: TestClock())
        try await auth.restore()
        let directory = try TemporaryDirectory("corrected-chapters")
        defer { directory.cleanUp() }
        let downloads = LocalDownloads(folder: directory.url.appendingPathComponent("Audio"),
                                       manifestFolder: directory.url.appendingPathComponent("Manifests"))
        let converter = MockConverter()
        let queue = ExportQueue(auth: auth, api: api, downloader: MockDownloader(), converter: converter,
                                downloads: downloads)
        try await queue.enqueue([Fixtures.book(asin)], kind: .export, exportDestination: directory.url)
        await queue.waitUntilFinished()
        #expect(downloads.manifest(for: asin)?.chapters == corrected)
        #expect(converter.requests.current.first?.chapters == corrected)
    }
}
