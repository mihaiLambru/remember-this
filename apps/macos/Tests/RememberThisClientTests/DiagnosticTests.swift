// TEMPORARY: finds out why the WebSocket does not open.
import Network
import XCTest
@testable import RememberThis

final class DiagnosticTests: XCTestCase {
    @MainActor private static let manager = PairingInvitationManager()

    @MainActor func testVariants() async throws {
        guard ProcessInfo.processInfo.environment["RT_RECEIVER_TESTS"] == "1" else { throw XCTSkip() }
        setbuf(stdout, nil)
        Self.manager.startReceiver { _ in }
        try await Task.sleep(for: .seconds(1))
        print("DIAG receiver \(Self.manager.receiverStatus)")
        let v6 = NWEndpoint.hostPort(host: "::1", port: 47653)
        let url = NWEndpoint.url(URL(string: "wss://[::1]:47653/v2/pair")!)
        await Self.attempt("same as client", v6)
        await Self.attempt("url", url)
        await Self.attempt("resumption on", v6, resumption: true)
        await Self.attempt("no size limit", v6, limit: false)
        await Self.attempt("proxies allowed", v6, noProxies: false)
        await Self.attempt("no verify queue sharing", v6, sameQueue: false)
        await Self.attempt("no subprotocol", v6, subprotocol: false)
        await Self.attempt("plain options", url, resumption: true, limit: false, noProxies: false, sameQueue: false)
    }

    nonisolated private static func attempt(
        _ label: String, _ endpoint: NWEndpoint, resumption: Bool = false, limit: Bool = true,
        noProxies: Bool = true, sameQueue: Bool = true, subprotocol: Bool = true
    ) async {
        let queue = DispatchQueue(label: "diag")
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv13)
        if !resumption { sec_protocol_options_set_tls_resumption_enabled(tls.securityProtocolOptions, false) }
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, _, complete in
            print("DIAG \(label): verify"); complete(true)
        }, sameQueue ? queue : DispatchQueue(label: "verify"))
        let parameters = NWParameters(tls: tls)
        parameters.preferNoProxies = noProxies
        let ws = NWProtocolWebSocket.Options()
        if limit { ws.maximumMessageSize = 1_048_576 }
        if subprotocol { ws.setSubprotocols(["rememberthis.v2"]) }
        ws.setAdditionalHeaders([("X-Remember-This-Path", "/v2/pair")])
        parameters.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        let connection = NWConnection(to: endpoint, using: parameters)
        connection.stateUpdateHandler = { print("DIAG \(label): \($0)") }
        connection.start(queue: queue)
        try? await Task.sleep(for: .seconds(2))
        connection.cancel()
    }
}
