import Foundation
import Observation
import RememberThisClient

@MainActor @Observable
final class ShareModel {
    enum Content: Equatable {
        case loading, text(String), nothing
    }

    enum Delivery: Equatable {
        case idle, sending(PairedMac), sent(PairedMac)
    }

    private(set) var content = Content.loading
    private(set) var delivery = Delivery.idle
    private(set) var problem: String?
    private(set) var pairings: Pairings?

    private let items: [NSExtensionItem]
    private let browser = MacBrowser()

    init(items: [NSExtensionItem]) {
        self.items = items
    }

    var macs: [PairedMac] { pairings?.macs ?? [] }
    var reachableMacs: [PairedMac] { macs.filter { browser.endpoint(of: $0) != nil } }
    var isLocalNetworkDenied: Bool { browser.isLocalNetworkDenied }

    func start() async {
        do {
            pairings = try Pairings.load()
        } catch {
            problem = "Your paired Macs could not be read. \(error.localizedDescription)"
        }
        if !macs.isEmpty { browser.start() }

        if let text = await SharedText.load(from: items.flatMap { $0.attachments ?? [] }) {
            content = .text(text)
        } else if let text = items.lazy.compactMap(\.attributedContentText?.string).first(where: { !$0.isEmpty }) {
            content = .text(text)
        } else {
            content = .nothing
        }
    }

    func stop() {
        browser.stop()
    }

    /// Returns whether the Mac confirmed the text.
    func send(to mac: PairedMac) async -> Bool {
        guard delivery == .idle, case .text(let text) = content, let identity = pairings?.identity, let endpoint = browser.endpoint(of: mac) else { return false }
        delivery = .sending(mac)
        problem = nil
        do {
            try await MacClient.send(text, to: mac, at: endpoint, as: identity)
            delivery = .sent(mac)
            return true
        } catch {
            delivery = .idle
            problem = error.localizedDescription
            return false
        }
    }
}
