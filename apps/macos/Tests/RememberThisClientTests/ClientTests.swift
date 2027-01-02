import Network
import RememberThisProtocol
import Security
import XCTest
@testable import RememberThisClient

final class ClientTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testReadsPairingCode() throws {
        let invitation = try Invitation(uri: " \(uri(code()))\n", now: now)
        XCTAssertEqual(invitation.receiverID, "0f4c1a52-6a0e-4a8e-9a51-0c6f2b7f1d11")
        XCTAssertEqual(invitation.signingKey, Data(repeating: 1, count: 32))
        XCTAssertEqual(invitation.tlsPin, Data(repeating: 0xFB, count: 32))
        XCTAssertEqual(invitation.secret, Data(repeating: 3, count: 32))
        XCTAssertEqual(invitation.expiresAt, now.addingTimeInterval(300))
    }

    func testRejectsOtherCodes() {
        for text in ["", "https://example.com", "rememberthis://pair", "rememberthis://pair?d=%%%", "rememberthis://pair?d=AAAA",
                     uri(code()).replacingOccurrences(of: "://pair", with: "://other")] {
            assertInvitationError(.invalid, text)
        }
        assertInvitationError(.invalid, uri(code { $0.pairingSecret = Data(count: 31) }))
        assertInvitationError(.invalid, uri(code { $0.receiverTlsSpkiSha256 = Data() }))
        assertInvitationError(.invalid, uri(code { $0.receiverSigningPublicKey = Data(count: 33) }))
        assertInvitationError(.invalid, uri(code { $0.receiverID = "mac" }))
    }

    func testRejectsOldVersionsAndExpiredCodes() {
        assertInvitationError(.unsupportedVersion, uri(code { $0.protocolMajorVersion = 1 }))
        assertInvitationError(.expired, uri(code { $0.expiresAtUnixSeconds = UInt64(self.now.timeIntervalSince1970) }))
    }

    /// The expected hash comes from `openssl x509 -pubkey | openssl pkey -pubin -outform DER | openssl dgst -sha256`.
    func testHashesThePublicKeyOfACertificate() throws {
        let hash = CertificatePin.spkiSHA256(of: try certificate(Self.rsaCertificate))
        XCTAssertEqual(hash?.map { String(format: "%02x", $0) }.joined(), "49644e2863382b1321aac6b2e638a7eb368b059c99429dd138431264fb8b29b2")
    }

    func testHasNoPinForOtherKeys() throws {
        XCTAssertNil(CertificatePin.spkiSHA256(of: try certificate(Self.ellipticCurveCertificate)))
    }

    func testReadsAnnouncement() throws {
        let endpoint = NWEndpoint.service(name: "Mac", type: "_rememberthis._tcp", domain: "local.", interface: nil)
        let record = ["v": "2", "transport": "wss", "id": "0f4c1a52-6a0e-4a8e-9a51-0c6f2b7f1d11", "fp": base64URL(Data(repeating: 0xFB, count: 32))]
        let mac = try XCTUnwrap(DiscoveredMac(endpoint: endpoint, record: record))
        let invitation = try Invitation(uri: uri(code()), now: now)
        XCTAssertEqual(mac.receiverID, invitation.receiverID)
        XCTAssertEqual(mac.tlsPin, invitation.tlsPin)
        XCTAssertEqual(mac.endpoint, endpoint)

        for (key, value) in ["v": "1", "transport": "tcp", "id": "mac", "fp": "AAAA"] {
            XCTAssertNil(DiscoveredMac(endpoint: endpoint, record: record.merging([key: value]) { $1 }), key)
            XCTAssertNil(DiscoveredMac(endpoint: endpoint, record: record.filter { $0.key != key }), key)
        }
    }

    func testBuildsAddresses() {
        func url(_ host: NWEndpoint.Host) -> String? {
            webSocketURL(for: .hostPort(host: host, port: 47653), path: "/v2/pair")?.absoluteString
        }
        XCTAssertEqual(url("192.168.1.5"), "wss://192.168.1.5:47653/v2/pair")
        XCTAssertEqual(url(.ipv4(IPv4Address("10.0.0.2%lo0")!)), "wss://10.0.0.2:47653/v2/pair")
        XCTAssertEqual(url("::1"), "wss://[::1]:47653/v2/pair")
        XCTAssertEqual(url("mac.local"), "wss://mac.local:47653/v2/pair")
    }

    func testLimitsTheWholeMessageToOneMebibyte() {
        var payload = RTTransferPayload()
        payload.transferID = UUID().uuidString
        payload.utf8Text = Data(count: 1_048_576 - 200)
        XCTAssertTrue(MacClient.fits(payload))
        payload.utf8Text = Data(count: 1_048_576 - 100)
        XCTAssertFalse(MacClient.fits(payload))
    }

    private func code(_ change: (inout RTPairingInvitation) -> Void = { _ in }) -> RTPairingInvitation {
        var code = RTPairingInvitation()
        code.protocolMajorVersion = 2
        code.receiverID = "0F4C1A52-6A0E-4A8E-9A51-0C6F2B7F1D11"
        code.receiverSigningPublicKey = Data(repeating: 1, count: 32)
        code.receiverTlsSpkiSha256 = Data(repeating: 0xFB, count: 32)
        code.pairingSecret = Data(repeating: 3, count: 32)
        code.expiresAtUnixSeconds = UInt64(now.timeIntervalSince1970) + 300
        change(&code)
        return code
    }

    private func assertInvitationError(_ expected: InvitationError, _ text: String, line: UInt = #line) {
        XCTAssertThrowsError(try Invitation(uri: text, now: now), line: line) {
            XCTAssertEqual($0 as? InvitationError, expected, line: line)
        }
    }

    private func certificate(_ base64: String) throws -> SecCertificate {
        try XCTUnwrap(SecCertificateCreateWithData(nil, try XCTUnwrap(Data(base64Encoded: base64)) as CFData))
    }

    private static let rsaCertificate = "MIIDHTCCAgWgAwIBAgIUUrOfoOr+zhvUrECzSAPz1+L0ChswDQYJKoZIhvcNAQELBQAwHjEcMBoGA1UEAwwTUmVtZW1iZXIgVGhpcyBMb2NhbDAeFw0yNzAxMDIxMTQ0MDdaFw0zNjEyMzAxMTQ0MDdaMB4xHDAaBgNVBAMME1JlbWVtYmVyIFRoaXMgTG9jYWwwggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCoFB9XZ4Ejt+CF2bFBt8So1IgehW+C0amPcPj8wYEqlZlLf+dg7CnWoS0QXT7aT4tN4qQ1RNBRJzaB+TsYUysvSzp4CMfcfr+0Aj3tDoq4iTaudYoyJesqLA/vk8zbWCtneJJ53xVsOcqr5TUluSpTSqqh8fgg3TjD+2holAYclqnsPMDYxVJfvIgxHiueMBceDR8y33G+CzkEfz4Y4qoX7zW1q3GnzYq6BX2DSH+00YivXUvJkf+HAb22co/fIpKPd8nRvaQQW10hZ3nHw/cbtAlH0cVPdRpMyhkvqgRZfpCYuNlhP+XfVoPyczxGCm+/mGGX4fU5o4/oe84olVqpAgMBAAGjUzBRMB0GA1UdDgQWBBRmJlbnRqH1TgO/kLQQc6o3sbcMkzAfBgNVHSMEGDAWgBRmJlbnRqH1TgO/kLQQc6o3sbcMkzAPBgNVHRMBAf8EBTADAQH/MA0GCSqGSIb3DQEBCwUAA4IBAQA5QmjK/thPRgUQvmumkVNI62Pfb9dEMKCKSwIpRA2fSKMHbg0OMoDi3qgXB+We3KWI+nLSCYTr3FDtksSha/g0Ufml5/TR7QW15be0fr34wr8TVAqCooEd+MzV0LwWC3UwhaYhF0XZilbsHTXnaioBWSqR1shqE/1g99QOhwHD8ypfab5i/nGTR5RFnZ7S6G74NsWRWtr9wUpU145yMvvdtZxw7KxVWXfiW7E9XEndtY+27wJ2rVudBF62flZA/Ubhtsz3e1w9/UJoFCe894Gn4eVsFcjORSwUR6eyIxi3Gkz9HLMT/+0xma0Nm0ypGM9qPBWwmeTPYVWtGbVe5bEk"
    private static let ellipticCurveCertificate = "MIIBkjCCATegAwIBAgIUOPyDX2zrAHRZGD1ZBRUCJ4OBbGYwCgYIKoZIzj0EAwIwHjEcMBoGA1UEAwwTUmVtZW1iZXIgVGhpcyBMb2NhbDAeFw0yNzAxMDIxMTQ0MDdaFw0zNjEyMzAxMTQ0MDdaMB4xHDAaBgNVBAMME1JlbWVtYmVyIFRoaXMgTG9jYWwwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAASJHPhrgLdvrCiQ5wL2zI0Ns8hXEUFQ1b0km9Mf9pl7gDeqLt+H+Dpe+OmdYyazD2N3X5eJhzH1tt5n7t6n6H3Co1MwUTAdBgNVHQ4EFgQUgQgzcl7bJLlpRqpJ8iABnGdpwZgwHwYDVR0jBBgwFoAUgQgzcl7bJLlpRqpJ8iABnGdpwZgwDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAgNJADBGAiEAzCOayVRMTYxyIIb2n4jatK7SpJ7hHeRsNmdKqyGgDEoCIQDK403vG6Awcpdi1vb1kpLpVeFTau75ytL0aJZ5aYzMDA=="
}

func uri(_ code: RTPairingInvitation) -> String {
    "rememberthis://pair?d=" + base64URL(try! code.serializedData())
}

private func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}
