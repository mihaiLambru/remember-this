// TEMPORARY: compares ways to reach a Bonjour service.
import Network
import XCTest
@testable import RememberThis
@testable import RememberThisClient

extension ReceiverTests {
    func testZDiagnostics() async throws {
        setbuf(stdout, nil)
        Self.manager.createInvitation()
        let code = try Invitation(uri: Self.manager.invitation!.uri)
        let browser = MacBrowser()
        browser.start()
        for _ in 0..<100 where browser.endpoint(of: code) == nil { try await Task.sleep(for: .milliseconds(100)) }
        guard let endpoint = browser.endpoint(of: code) else { return print("DIAG not found, denied: \(browser.isLocalNetworkDenied)") }
        print("DIAG service \(endpoint)")
        for (name, parameters) in [("udp", NWParameters.udp), ("tcp", NWParameters.tcp)] {
            await diagnose(name, endpoint, parameters)
        }
        print("DIAG resolved \((try? await resolve(endpoint, deadline: .now() + 5)).map { "\($0) \(String(describing: webSocketURL(for: $0, path: "/")))" } ?? "nil")")
    }

    nonisolated private func diagnose(_ name: String, _ endpoint: NWEndpoint, _ parameters: NWParameters) async {
        let connection = NWConnection(to: endpoint, using: parameters)
        connection.stateUpdateHandler = { print("DIAG \(name): \($0) \(String(describing: connection.currentPath?.remoteEndpoint))") }
        connection.start(queue: DispatchQueue(label: "diag"))
        try? await Task.sleep(for: .seconds(2))
        connection.cancel()
    }
}
