import CryptoKit
import Foundation
import Network

@MainActor
final class BonjourBrowser: ObservableObject {
    @Published private(set) var reachableMacs: [ReachableMac] = []
    @Published private(set) var status = "Searching for paired Macs…"

    private var browser: NWBrowser?
    private var pairedMacs: [PairedMac] = []

    func start(pairings: [PairedMac]) {
        pairedMacs = pairings
        browser?.cancel()
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_rememberthis._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                self?.reachableMacs = results.compactMap { result in self?.match(result) }
                self?.status = self?.reachableMacs.isEmpty == true ? "No paired Macs are reachable on this local network." : "Paired Mac available"
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                if case .failed(let error) = state { self?.status = "Local discovery failed: \(error.localizedDescription)" }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() { browser?.cancel(); browser = nil; reachableMacs = [] }

    private func match(_ result: NWBrowser.Result) -> ReachableMac? {
        guard case .bonjour(let txt) = result.metadata,
              txt["v"] == "1",
              let id = txt["id"],
              let fingerprint = txt["fp"],
              let mac = pairedMacs.first(where: { $0.id == id && Data(SHA256.hash(data: $0.tlsPSK)).base64URLEncodedString() == fingerprint }) else { return nil }
        return ReachableMac(mac: mac, endpoint: result.endpoint)
    }
}

struct ReachableMac: Identifiable {
    let mac: PairedMac
    let endpoint: NWEndpoint
    var id: String { mac.id }
}
