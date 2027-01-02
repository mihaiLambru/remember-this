// TEMPORARY: renders the screens to PNG files in CI. Remove before merging.
import AppKit
import SwiftUI
import RememberThisCore
import RememberThisDesign

@MainActor
enum SnapshotMode {
    static func runIfRequested(pairing: PairingInvitationManager) async {
        guard let path = ProcessInfo.processInfo.environment["RT_SNAPSHOT_DIR"] else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        let filled = store(sampleItems())
        let empty = store([])
        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            if let main = NSApp.windows.first(where: { $0.isVisible && $0.title == "Remember This" }) {
                main.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                try? await Task.sleep(for: .milliseconds(700))
                write(main, to: directory, name: "real-window-\(mode)")
            }
            func library(_ store: ClipboardHistoryStore, error: String?) -> some View {
                ClipboardLibraryView(
                    historyStore: store, shortcutError: error, selectItem: { _ in },
                    imageForAttachment: { _ in sampleImage() }, pairingInvitationManager: pairing
                )
            }
            let error = "⌘⇧V could not be registered. Check whether another app uses this shortcut, then restart Remember This."
            await capture(library(filled, error: nil), size: CGSize(width: 620, height: 520), to: directory, name: "library-\(mode)")
            await capture(library(empty, error: error), size: CGSize(width: 620, height: 520), to: directory, name: "empty-\(mode)")
            await capture(SettingsView(historyStore: filled, pairingInvitationManager: pairing), size: nil, to: directory, name: "settings-\(mode)")

            for (name, items) in [("quickpaste", filled.items), ("quickpaste-empty", [])] {
                let picker = QuickPastePanel()
                picker.show(items: items, imageForAttachment: { _ in sampleImage() }, onSelect: { _ in })
                try? await Task.sleep(for: .milliseconds(700))
                if let panel = NSApp.windows.last(where: { $0.title == "Clipboard History" }) {
                    write(panel, to: directory, name: "\(name)-\(mode)")
                    panel.orderOut(nil)
                    panel.title = "done"
                }
            }
            await capture(PairingQRCodeView(manager: pairing), size: nil, to: directory, name: "pairing-\(mode)")
        }
        print("snapshots done")
        exit(0)
    }

    private static func capture(_ view: some View, size: CGSize?, to directory: URL, name: String) async {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Remember This"
        window.contentViewController = NSHostingController(rootView: view)
        if let size { window.setContentSize(size) }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(for: .milliseconds(900))
        write(window, to: directory, name: name)
        window.orderOut(nil)
    }

    private static func write(_ window: NSWindow, to directory: URL, name: String) {
        // The real screen when the runner allows it, the view hierarchy otherwise.
        let screen = Process()
        screen.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        screen.arguments = ["-x", "-o", "-l\(window.windowNumber)", directory.appendingPathComponent("\(name)-screen.png").path]
        try? screen.run()
        screen.waitUntilExit()
        guard let view = window.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("\(name).png"))
        print("captured \(name)")
    }

    private static func store(_ items: [ClipboardItem]) -> ClipboardHistoryStore {
        ClipboardHistoryStore(persister: Samples(items: items), preferences: UserDefaults(suiteName: "snapshots")!)
    }

    private struct Samples: ClipboardHistoryPersisting {
        let items: [ClipboardItem]
        func load() throws -> [ClipboardItem] { items }
        func save(_ items: [ClipboardItem]) throws {}
    }

    private static func sampleItems() -> [ClipboardItem] {
        func file(_ name: String, _ type: String) -> ClipboardAttachment {
            ClipboardAttachment(filename: name, contentType: type, byteCount: 1, storage: .localCopy(relativePath: name))
        }
        return [
            ClipboardItem(text: "https://github.com/example/remember-this/pull/1Il0O", createdAt: .now - 130, sourceApplication: "Safari"),
            ClipboardItem(text: "git push -u origin main", createdAt: .now - 300, sourceApplication: "Terminal"),
            ClipboardItem(attachments: [file("poza.png", "image/png"), file("schiță.png", "image/png"), file("Contract final (2).pdf", "application/pdf")], createdAt: .now - 4000, sourceApplication: "Finder"),
            ClipboardItem(text: "O notiță mai lungă, cu ă â î ș ț, care ocupă mai multe rânduri ca să văd cum arată liniatura și marginea roșie când textul trece de lățimea ferestrei și continuă pe rândul următor, apoi pe încă unul.", createdAt: .now - 90_000, sourceApplication: "Notes"),
            ClipboardItem(text: "primit de pe telefon", createdAt: .now - 200_000)
        ]
    }

    private static func sampleImage() -> NSImage {
        NSImage(size: NSSize(width: 60, height: 60), flipped: false) { rect in
            NSGradient(starting: .systemTeal, ending: .systemOrange)?.draw(in: rect, angle: 60)
            return true
        }
    }
}
