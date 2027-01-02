import Foundation
import Network
import Observation
import dnssd

/// A receiver announced on the local network. The announcement is not trusted:
/// the connection checks the pin again.
public struct DiscoveredMac: Hashable, Sendable {
    public let endpoint: NWEndpoint
    let receiverID: String
    let tlsPin: Data

    init?(endpoint: NWEndpoint, record: [String: String]) {
        guard record["v"] == "2", record["transport"] == "wss",
              let id = record["id"].flatMap(UUID.init(uuidString:)),
              let pin = record["fp"].flatMap(Data.init(base64URLEncoded:)), pin.count == 32
        else { return nil }
        self.endpoint = endpoint
        receiverID = id.uuidString.lowercased()
        tlsPin = pin
    }
}

/// Finds Macs that run Remember This on the local network.
@MainActor @Observable
public final class MacBrowser {
    public private(set) var isLocalNetworkDenied = false
    public var isRunning: Bool { browser != nil }
    private var discovered: [DiscoveredMac] = []
    @ObservationIgnored private var browser: NWBrowser?

    public init() {}

    public func endpoint(of mac: PairedMac) -> NWEndpoint? {
        endpoint(receiverID: mac.id, tlsPin: mac.tlsPin)
    }

    public func endpoint(of invitation: Invitation) -> NWEndpoint? {
        endpoint(receiverID: invitation.receiverID, tlsPin: invitation.tlsPin)
    }

    /// Starts over, which also picks up a changed local network permission.
    public func start() {
        stop()
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_rememberthis._tcp", domain: nil), using: NWParameters())
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.stateChanged(to: state) }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let macs = results.compactMap { result -> DiscoveredMac? in
                guard case .bonjour(let record) = result.metadata else { return nil }
                return DiscoveredMac(endpoint: result.endpoint, record: record.dictionary)
            }
            MainActor.assumeIsolated { self?.discovered = macs }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    public func stop() {
        browser?.stateUpdateHandler = nil
        browser?.browseResultsChangedHandler = nil
        browser?.cancel()
        browser = nil
        discovered = []
    }

    private func endpoint(receiverID: String, tlsPin: Data) -> NWEndpoint? {
        discovered.first { $0.receiverID == receiverID && $0.tlsPin == tlsPin }?.endpoint
    }

    private func stateChanged(to state: NWBrowser.State) {
        switch state {
        case .ready:
            isLocalNetworkDenied = false
        case .waiting(.dns(let code)) where Int(code) == kDNSServiceErr_PolicyDenied:
            isLocalNetworkDenied = true
        case .failed:
            stop()
        default:
            break
        }
    }
}
