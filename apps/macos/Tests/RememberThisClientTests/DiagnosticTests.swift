// TEMPORARY: finds out why the WebSocket does not open.
import Network
import XCTest
@testable import RememberThis

@MainActor
final class DiagnosticTests: XCTestCase {
    private static let manager = PairingInvitationManager()

    func testVariants() async throws {
        guard ProcessInfo.processInfo.environment["RT_RECEIVER_TESTS"] == "1" else { throw XCTSkip() }
        Self.manager.startReceiver { _ in }
        try await Task.sleep(for: .seconds(2))
        print("DIAG receiver \(Self.manager.receiverStatus)")
        let v6 = NWEndpoint.hostPort(host: "::1", port: 47653)
        let url = NWEndpoint.url(URL(string: "wss://[::1]:47653/v2/pair")!)
        let name = NWEndpoint.hostPort(host: "localhost", port: 47653)
        for (label, endpoint) in [("v6", v6), ("url", url), ("localhost", name)] {
            for resumption in [true, false] {
                for proxies in [true, false] {
                    await attempt("\(label) resumption=\(resumption) noProxies=\(proxies)", endpoint, resumption, proxies)
                }
            }
        }
    }

    private func attempt(_ label: String, _ endpoint: NWEndpoint, _ resumption: Bool, _ noProxies: Bool) async {
        let queue = DispatchQueue(label: "diag")
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv13)
        sec_protocol_options_set_tls_resumption_enabled(tls.securityProtocolOptions, resumption)
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, _, complete in print("DIAG \(label): verify"); complete(true) }, queue)
        let parameters = NWParameters(tls: tls)
        parameters.preferNoProxies = noProxies
        let ws = NWProtocolWebSocket.Options()
        ws.setSubprotocols(["rememberthis.v2"])
        ws.setAdditionalHeaders([("X-Remember-This-Path", "/v2/pair")])
        parameters.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        let connection = NWConnection(to: endpoint, using: parameters)
        connection.stateUpdateHandler = { print("DIAG \(label): \($0)") }
        connection.start(queue: queue)
        try? await Task.sleep(for: .seconds(2))
        connection.cancel()
    }
}
