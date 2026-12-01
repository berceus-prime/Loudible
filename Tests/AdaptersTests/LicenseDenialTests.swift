import Foundation
import Testing
@testable import LoudibleAdapters
import LoudibleCore
import TestSupport

@Suite struct LicenseDenialTests {
    @Test(arguments: [200, 403, 404], [false, true])
    func preservesValidationMessagesAndCodes(status: Int, nested: Bool) throws {
        guard nested || status != 200 else { return }
        let license: [String: Any] = [
            "status_code": "Denied",
            "message": "License not granted.",
            "license_denial_reasons": [
                ["validationType": "Ownership", "message": "User has Purchase rights."],
                ["validationType": "Client", "rejectionReason": "RequesterEligibility",
                 "message": "Client does not have access."],
                ["validationType": "Membership", "rejectionReason": "CustomerThrottled"],
                ["message": "Try again later."],
                ["message": " \n ", "validationType": " "],
                [:],
            ],
        ]
        let body = nested ? ["content_license": license] : license
        let data = try JSONSerialization.data(withJSONObject: body)
        let expected = """
            License not granted.
            Ownership: User has Purchase rights.
            Client / RequesterEligibility: Client does not have access.
            Membership / CustomerThrottled
            Try again later.
            """
        #expect(throws: ExporterError.licenseDenied(asin: "B1", reason: expected)) {
            try LicenseParser.license(from: data, response: response(status), asin: "B1", session: Fixtures.session())
        }
    }

    @Test(arguments: ["null", "[]", "{}", "[null, {}, 42, {\"message\":\" \"}]"])
    func emptyOrMalformedReasonsKeepTheSummary(reasons: String) {
        let data = Data("""
            {"content_license":{"status_code":"Denied","message":"Not granted.",
            "license_denial_reasons":\(reasons)}}
            """.utf8)
        #expect(throws: ExporterError.licenseDenied(asin: "B1", reason: "Not granted.")) {
            try LicenseParser.license(from: data, response: response(200), asin: "B1", session: Fixtures.session())
        }
    }

    @Test func reasonsSurviveWithoutSummaryMessage() {
        let data = Data("""
            {"content_license":{"status_code":"Denied","license_denial_reasons":[{"message":"Try later."}]}}
            """.utf8)
        #expect(throws: ExporterError.licenseDenied(asin: "B1", reason: "Denied\nTry later.")) {
            try LicenseParser.license(from: data, response: response(200), asin: "B1", session: Fixtures.session())
        }
    }

    private func response(_ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.audible.example/license")!, statusCode: status,
            httpVersion: "HTTP/1.1", headerFields: nil)!
    }
}
