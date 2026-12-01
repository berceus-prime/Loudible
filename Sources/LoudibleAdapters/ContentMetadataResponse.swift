import Foundation
import LoudibleCore

/// Identifies the exact audio edition; chapters from another edition must not replace its timing.
struct ContentReference: Equatable {
    let acr: String
    let asin: String?
    let codec: String?
    let contentFormat: String?
    let contentSize: Int?
    let fileVersion: Int
    let marketplace: String?
    let sku: String?
    let tempo: String?
    let version: String?

    init?(_ json: JSON) {
        guard let acr = json["acr"].string, !acr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let fileVersion = json["file_version"].string.flatMap(Int.init), fileVersion >= 0 else { return nil }
        self.acr = acr
        self.fileVersion = fileVersion
        self.asin = json["asin"].string
        self.codec = json["codec"].string
        self.contentFormat = json["content_format"].string
        self.contentSize = json["content_size_in_bytes"].string.flatMap(Int.init)
        self.marketplace = json["marketplace"].string
        self.sku = json["sku"].string
        self.tempo = json["tempo"].string
        self.version = json["version"].string
    }
}

enum ContentMetadataRequest {
    static func request(asin: String, marketplace: Marketplace, reference: ContentReference) -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = marketplace.audibleAPIHost
        components.path = "/1.0/content/\(asin)/metadata"
        components.queryItems = [
            URLQueryItem(name: "response_groups", value: "chapter_info,content_reference"),
            URLQueryItem(name: "chapter_titles_type", value: "Tree"),
            URLQueryItem(name: "acr", value: reference.acr),
            URLQueryItem(name: "drm_type", value: "Adrm"),
            URLQueryItem(name: "file_version", value: String(reference.fileVersion)),
        ]
        // Preserve literal plus signs in ACRs when the server decodes query values as form data.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

enum ContentMetadataParser {
    static func correct(_ license: ContentLicense, reference: ContentReference, from data: Data) -> ContentLicense {
        let metadata = JSON(data: data)["content_metadata"]
        let info = metadata["chapter_info"]
        guard ContentReference(metadata["content_reference"]) == reference,
              let runtime = info["runtime_length_ms"].string.flatMap(Int.init), runtime > 0,
              let tree = info["chapters"].array, !tree.isEmpty, tree.allSatisfy(validChapter) else { return license }
        let chapters = LicenseParser.flatten(tree)
        guard !chapters.isEmpty else { return license }
        return ContentLicense(
            asin: license.asin,
            decryption: license.decryption,
            downloadURL: license.downloadURL,
            chapters: chapters,
            runtimeMilliseconds: runtime,
            codec: license.codec,
            contentFormat: license.contentFormat)
    }

    private static func validChapter(_ chapter: JSON) -> Bool {
        guard let start = chapter["start_offset_ms"].string.flatMap(Int.init), start >= 0,
              let length = chapter["length_ms"].string.flatMap(Int.init), length >= 0,
              start <= Int.max - length else { return false }
        if chapter["chapters"].isNull { return true }
        guard let children = chapter["chapters"].array else { return false }
        return children.allSatisfy(validChapter)
    }
}
