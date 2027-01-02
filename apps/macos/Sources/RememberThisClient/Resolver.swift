import Foundation
import Network

/// Finds the address behind a Bonjour service. Network.framework opens a
/// WebSocket only to a URL; given a service, it sends a request that the
/// receiver drops.
func resolve(_ endpoint: NWEndpoint, deadline: DispatchTime) async throws -> NWEndpoint {
    guard case .service = endpoint else { return endpoint }
    // A UDP connection looks the address up without sending anything to it.
    let parameters = NWParameters.udp
    // The Mac refuses public IPv6 addresses, which Bonjour may offer first.
    (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
    let connection = NWConnection(to: endpoint, using: parameters)
    defer { connection.cancel() }

    let queue = DispatchQueue(label: "app.rememberthis.resolver")
    let states = AsyncStream<NWConnection.State> { continuation in
        connection.stateUpdateHandler = { continuation.yield($0) }
        queue.asyncAfter(deadline: deadline) { continuation.finish() }
    }
    connection.start(queue: queue)
    for await state in states {
        if case .ready = state, let address = connection.currentPath?.remoteEndpoint { return address }
        if case .failed = state { break }
    }
    throw connection.currentPath?.unsatisfiedReason == .localNetworkDenied
        ? MacClientError.localNetworkDenied : MacClientError.unreachable
}

func webSocketURL(for endpoint: NWEndpoint, path: String) -> URL? {
    guard case .hostPort(let host, let port) = endpoint else { return nil }
    let name = switch host {
    // Without the interface name that may follow an address, as in 10.0.0.2%en0.
    case .ipv4(let address): String("\(address)".prefix { $0 != "%" })
    case .ipv6(let address): "[\(address)]"
    case .name(let name, _): name
    @unknown default: ""
    }
    return URL(string: "wss://\(name):\(port.rawValue)\(path)")
}
