import Network
import Social
import UIKit

final class ShareViewController: SLComposeServiceViewController {
    override func isContentValid() -> Bool {
        !contentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    override func didSelectPost() {
        let text = contentText
        Task { @MainActor in
            do {
                let macs = PairingStore().pairedMacs
                guard !macs.isEmpty else { throw PairingError.receiverUnavailable }
                let destinations = try await LocalDestinationFinder().reachable(in: macs)
                let destination = try await chooseDestination(from: destinations)
                try await PairingClient().sendText(text, to: destination.mac, endpoint: destination.endpoint)
                extensionContext?.completeRequest(returningItems: nil)
            } catch {
                let alert = UIAlertController(title: "Couldn’t send", message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in self.extensionContext?.cancelRequest(withError: error) })
                present(alert, animated: true)
            }
        }
    }

    private func chooseDestination(from destinations: [ReachableMac]) async throws -> ReachableMac {
        guard !destinations.isEmpty else { throw PairingError.receiverUnavailable }
        guard destinations.count > 1 else { return destinations[0] }
        return try await withCheckedThrowingContinuation { continuation in
            let alert = UIAlertController(title: "Send to Mac", message: "Choose a reachable paired Mac.", preferredStyle: .actionSheet)
            for destination in destinations.sorted(by: { $0.mac.name.localizedCaseInsensitiveCompare($1.mac.name) == .orderedAscending }) {
                alert.addAction(UIAlertAction(title: destination.mac.name, style: .default) { _ in continuation.resume(returning: destination) })
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in continuation.resume(throwing: PairingError.receiverUnavailable) })
            present(alert, animated: true)
        }
    }
}

@MainActor
private final class LocalDestinationFinder {
    func reachable(in pairings: [PairedMac]) async throws -> [ReachableMac] {
        try await withCheckedThrowingContinuation { continuation in
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_rememberthis._tcp", domain: nil), using: .tcp)
            var completed = false
            var matches: [String: ReachableMac] = [:]
            func finish(_ result: Result<[ReachableMac], Error>) {
                guard !completed else { return }
                completed = true; browser.cancel(); continuation.resume(with: result)
            }
            browser.browseResultsChangedHandler = { results, _ in
                for result in results {
                    guard case .bonjour(let txt) = result.metadata, let id = txt["id"], let fp = txt["fp"], let mac = pairings.first(where: { $0.id == id && $0.tlsSPKISHA256.base64URLEncodedString() == fp }) else { continue }
                    matches[id] = ReachableMac(mac: mac, endpoint: result.endpoint)
                }
            }
            browser.stateUpdateHandler = { state in if case .failed = state { finish(.failure(PairingError.receiverUnavailable)) } }
            browser.start(queue: .main)
            Task {
                try? await Task.sleep(for: .seconds(2))
                let available = matches.values.sorted { $0.mac.name.localizedCaseInsensitiveCompare($1.mac.name) == .orderedAscending }
                finish(available.isEmpty ? .failure(PairingError.receiverUnavailable) : .success(available))
            }
        }
    }
}
