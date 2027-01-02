import Foundation
import Observation
import RememberThisClient
import UIKit

@MainActor @Observable
final class AppModel {
    enum Delivery { case sending, sent }

    /// A scanned code that still needs the user's tap on "Pair with this Mac".
    private(set) var invitation: Invitation?
    private(set) var isPairing = false
    private(set) var deliveries: [PairedMac.ID: Delivery] = [:]
    var notice: String?

    private let browser = MacBrowser()
    private var pairings: Pairings?

    var macs: [PairedMac] { pairings?.macs ?? [] }
    var isLocalNetworkDenied: Bool { browser.isLocalNetworkDenied }
    var canPair: Bool { invitation.flatMap(browser.endpoint) != nil }

    func isReachable(_ mac: PairedMac) -> Bool { browser.endpoint(of: mac) != nil }

    func activate() {
        loadPairings()
        browseIfNeeded()
    }

    func deactivate() {
        browser.stop()
        deliveries = deliveries.filter { $0.value == .sending }
    }

    func scanned(_ invitation: Invitation) {
        self.invitation = invitation
        browseIfNeeded()
    }

    func cancelPairing() {
        invitation = nil
    }

    func pair() async {
        guard !isPairing, let invitation, let endpoint = browser.endpoint(of: invitation) else { return }
        isPairing = true
        defer { isPairing = false }
        do {
            guard loadPairings() else { return }
            let identity = pairings?.identity ?? SenderIdentity()
            let mac = try await MacClient.pair(with: invitation, at: endpoint, as: identity, deviceName: UIDevice.current.name)
            // Read again: another Mac may have been unpaired in the meantime.
            var updated = pairings ?? Pairings(identity: identity, macs: [])
            updated.macs.removeAll { $0.id == mac.id }
            updated.macs.append(mac)
            try updated.save()
            pairings = updated
            self.invitation = nil
        } catch {
            if error as? MacClientError == .pairingRefused { self.invitation = nil }
            notice = error.localizedDescription
        }
    }

    func unpair(_ mac: PairedMac) {
        guard var updated = pairings else { return }
        updated.macs.removeAll { $0.id == mac.id }
        do {
            try updated.save()
            pairings = updated
            deliveries[mac.id] = nil
        } catch {
            notice = error.localizedDescription
        }
    }

    func send(_ providers: [NSItemProvider], to mac: PairedMac) async {
        guard deliveries[mac.id] != .sending, let identity = pairings?.identity, let endpoint = browser.endpoint(of: mac) else { return }
        deliveries[mac.id] = .sending
        do {
            if let text = await SharedText.load(from: providers) {
                try await MacClient.send(text, to: mac, at: endpoint, as: identity)
                deliveries[mac.id] = .sent
            } else {
                deliveries[mac.id] = nil
                notice = "There is no text to send."
            }
        } catch {
            deliveries[mac.id] = nil
            notice = error.localizedDescription
        }
    }

    /// Returns false, after telling the user, if the saved pairings cannot be read.
    @discardableResult
    private func loadPairings() -> Bool {
        do {
            if pairings == nil { pairings = try Pairings.load() }
            return true
        } catch {
            notice = "Your paired Macs could not be read. \(error.localizedDescription)"
            return false
        }
    }

    /// Browsing makes iOS ask for local network access, so it waits until there
    /// is a Mac to look for.
    private func browseIfNeeded() {
        guard !macs.isEmpty || invitation != nil else { return }
        if !browser.isRunning || browser.isLocalNetworkDenied { browser.start() }
    }
}
