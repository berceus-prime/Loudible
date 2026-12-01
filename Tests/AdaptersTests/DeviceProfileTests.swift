import Foundation
import Testing
@testable import LoudibleAdapters
import LoudibleCore
import TestSupport

@Suite struct DeviceProfileTests {
    @Test func freshLoginPreservesItsSerialThroughRegistration() async throws {
        let pending = AudibleLoginFactory(random: SequentialRandom(), clock: TestClock()).makeLogin(for: .uk)
        var root = try Fixture.json("register-success.json")
        var response = try #require(root["response"] as? [String: Any])
        var success = try #require(response["success"] as? [String: Any])
        var extensions = try #require(success["extensions"] as? [String: Any])
        var deviceInfo = try #require(extensions["device_info"] as? [String: Any])
        deviceInfo["device_serial_number"] = pending.device.serial
        extensions["device_info"] = deviceInfo
        success["extensions"] = extensions
        response["success"] = success
        root["response"] = response
        let transport = MockTransport(status: 200, body: try JSONSerialization.data(withJSONObject: root))
        let api = AudibleHTTPAPI(transport: transport, random: SequentialRandom(), clock: TestClock())

        let registered = try await api.register(pending, authorizationCode: "synthetic-code")

        let clientID = Data("\(pending.device.serial)#A2CZJZGLK2JJVM".utf8).hexString
        let query = URLRequest(url: pending.loginURL).queryItems
        #expect(query["openid.oa2.client_id"] == "device:\(clientID)")
        let body = try #require(transport.lastRequest?.jsonBody)
        #expect((body["registration_data"] as? [String: String])?["device_serial"] == pending.device.serial)
        #expect((body["auth_data"] as? [String: String])?["client_id"] == clientID)
        #expect(registered.device == pending.device)
        #expect(registered.device.serial.count == 40)
    }

}
