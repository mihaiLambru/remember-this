import Network
import RememberThisProtocol
import XCTest
@testable import RememberThis
@testable import RememberThisClient

/// Talks to the real receiver. It uses the app's Keychain items and port, so it
/// only runs when asked to, as CI does.
@MainActor
final class ReceiverTests: XCTestCase {
    private static let manager = PairingInvitationManager()
    private static var received: [String] = []
    private let mac = NWEndpoint.hostPort(host: "::1", port: 47653)
    private let sender = SenderIdentity()

    override func setUp() async throws {
        guard ProcessInfo.processInfo.environment["RT_RECEIVER_TESTS"] == "1" else {
            throw XCTSkip("Set RT_RECEIVER_TESTS=1 to run against the real receiver.")
        }
        Self.received = []
        Self.manager.startReceiver { text in MainActor.assumeIsolated { Self.received.append(text) } }
        for _ in 0..<100 where Self.manager.receiverStatus != "Available on this local network" {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(Self.manager.receiverStatus, "Available on this local network")
    }

    func testPairsAndSendsText() async throws {
        let paired = try await pair(with: newCode())
        XCTAssertFalse(paired.name.isEmpty)

        let texts = ["Mâine la ora 9, lângă gară: „șțăîâ” 📓\n", "", String(repeating: "a", count: 1_048_000)]
        for text in texts {
            try await MacClient.send(text, to: paired, at: mac, as: sender)
        }
        XCTAssertEqual(Self.received, texts)
    }

    func testFindsTheMacByBonjour() async throws {
        let code = try Invitation(uri: newCode())
        let browser = MacBrowser()
        browser.start()
        defer { browser.stop() }
        for _ in 0..<100 where browser.endpoint(of: code) == nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        let endpoint = try XCTUnwrap(browser.endpoint(of: code))
        let paired = try await MacClient.pair(with: code, at: endpoint, as: sender, deviceName: "Test iPhone")
        try await MacClient.send("found", to: paired, at: endpoint, as: sender)
        XCTAssertEqual(browser.endpoint(of: paired), endpoint)
        XCTAssertEqual(Self.received, ["found"])
    }

    func testCodeWorksOnce() async throws {
        let code = newCode()
        _ = try await pair(with: code)
        await assertThrows(.pairingRefused) { _ = try await self.pair(with: code) }
    }

    func testWrongPinStopsTheConnection() async throws {
        let code = try changed(newCode()) { $0.receiverTlsSpkiSha256 = Data(count: 32) }
        await assertThrows(.identityMismatch) { _ = try await self.pair(with: code) }
        XCTAssertNotNil(Self.manager.invitation, "the secret must not have reached the receiver")
    }

    func testWrongSigningKeyIsRejected() async throws {
        let code = try changed(newCode()) { $0.receiverSigningPublicKey = Data(repeating: 1, count: 32) }
        await assertThrows(.invalidSignature) { _ = try await self.pair(with: code) }
    }

    func testUnknownDeviceCannotSend() async throws {
        let paired = try await pair(with: newCode())
        await assertThrows(.sessionRefused) {
            try await MacClient.send("text", to: paired, at: self.mac, as: SenderIdentity())
        }
        XCTAssertEqual(Self.received, [])
    }

    func testTooLargeTextIsNotSent() async throws {
        let paired = try await pair(with: newCode())
        await assertThrows(.textTooLarge) {
            try await MacClient.send(String(repeating: "a", count: 1_048_576), to: paired, at: self.mac, as: self.sender)
        }
    }

    func testClosedPortIsUnreachable() async throws {
        let code = try Invitation(uri: newCode())
        await assertThrows(.unreachable) {
            _ = try await MacClient.pair(with: code, at: .hostPort(host: "::1", port: 47654), as: self.sender, deviceName: "Test")
        }
    }

    private func newCode() -> String {
        Self.manager.createInvitation()
        return Self.manager.invitation!.uri
    }

    private func pair(with code: String) async throws -> PairedMac {
        try await MacClient.pair(with: Invitation(uri: code), at: mac, as: sender, deviceName: "Test iPhone")
    }

    private func changed(_ code: String, _ change: (inout RTPairingInvitation) -> Void) throws -> String {
        let data = try XCTUnwrap(Data(base64URLEncoded: String(code.dropFirst("rememberthis://pair?d=".count))))
        var message = try RTPairingInvitation(serializedBytes: data)
        change(&message)
        return uri(message)
    }

    private func assertThrows(_ expected: MacClientError, line: UInt = #line, _ body: () async throws -> Void) async {
        do {
            try await body()
            XCTFail("expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? MacClientError, expected, line: line)
        }
    }
}
