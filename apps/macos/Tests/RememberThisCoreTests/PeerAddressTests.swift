import XCTest
@testable import RememberThisCore

final class PeerAddressTests: XCTestCase {
    func testAllowsLocalAndPrivateVPNPeers() {
        for host in ["localhost", "::1", "10.1.2.3", "192.168.1.2", "172.16.0.1", "100.64.0.1",
                     "100.127.255.254", "fd7a:115c:a1e0::1", "fe80::1%en0", "100.100.100.100%utun3"] {
            XCTAssertTrue(PeerAddress.isAllowed(host), host)
        }
    }

    func testRejectsPublicPeers() {
        for host in ["100.63.0.1", "100.128.0.1", "172.32.0.1", "8.8.8.8"] {
            XCTAssertFalse(PeerAddress.isAllowed(host), host)
        }
    }
}
