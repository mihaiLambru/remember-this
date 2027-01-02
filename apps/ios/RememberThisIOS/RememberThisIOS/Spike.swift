// TEMPORARY: connection check against the real Mac app. Remove before merging.
import Foundation
import RememberThisClient

@MainActor
enum Spike {
    static func run() async {
        let environment = ProcessInfo.processInfo.environment
        guard let uri = environment["RT_SPIKE_URI"], let text = environment["RT_SPIKE_TEXT"] else { return }
        do {
            let invitation = try Invitation(uri: uri)
            let browser = MacBrowser()
            browser.start()
            for _ in 0..<200 where browser.endpoint(of: invitation) == nil { try await Task.sleep(for: .milliseconds(100)) }
            guard let endpoint = browser.endpoint(of: invitation) else { return report("FAILED: not found by Bonjour") }
            report("found \(endpoint)")
            let sender = SenderIdentity()
            let mac = try await MacClient.pair(with: invitation, at: endpoint, as: sender, deviceName: "Simulator")
            report("paired with \(mac.name)")
            try await MacClient.send(text, to: mac, at: endpoint, as: sender)
            report("OK")
        } catch {
            report("FAILED: \(error) \(error.localizedDescription)")
        }
    }

    private static func report(_ message: String) {
        print("SPIKE \(message)")
        fflush(stdout)
    }
}
