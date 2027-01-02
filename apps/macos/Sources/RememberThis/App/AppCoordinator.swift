import AppKit
import Combine
import RememberThisCore

@MainActor
final class AppCoordinator: ObservableObject {
    private let historyStore: ClipboardHistoryStore
    private let pasteboard: SystemPasteboardClient
    private let picker: QuickPastePanel
    private let shortcut: GlobalShortcutManager
    private var monitor: ClipboardMonitor?
    private var hasStarted = false
    @Published private(set) var shortcutError: String?
    let pairingInvitationManager = PairingInvitationManager()

    init(historyStore: ClipboardHistoryStore) {
        self.historyStore = historyStore
        let pasteboard = SystemPasteboardClient()
        self.pasteboard = pasteboard
        self.picker = QuickPastePanel()
        self.shortcut = GlobalShortcutManager()
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        monitor = ClipboardMonitor(pasteboard: pasteboard) { [weak self] content, sourceApplication in
            self?.historyStore.capture(text: content.text, attachments: content.attachments, sourceApplication: sourceApplication)
            if let warning = content.warning {
                self?.shortcutError = warning
            }
        }
        monitor?.start()
        pairingInvitationManager.startReceiver { [weak self] text in
            Task { @MainActor in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self?.monitor?.checkForChange()
            }
        }
        // TEMPORARY: lets CI hand the pairing code to the iOS simulator.
        if let path = ProcessInfo.processInfo.environment["RT_SPIKE_URI_FILE"] {
            pairingInvitationManager.createInvitation()
            try? pairingInvitationManager.invitation?.uri.write(toFile: path, atomically: true, encoding: .utf8)
        }
        let status = shortcut.start { [weak self] in
            self?.showQuickPaste()
        }
        if status != 0 {
            shortcutError = "⌘⇧V could not be registered. Check whether another app uses this shortcut, then restart Remember This."
        }
    }

    func showQuickPaste() {
        monitor?.checkForChange()
        picker.show(items: historyStore.items, imageForAttachment: pasteboard.previewImage) { [weak self] item in
            self?.makeMainItem(item)
        }
    }

    func makeMainItem(_ item: ClipboardItem) {
        guard pasteboard.write(item: item) else { return }
        monitor?.acknowledgeOwnWrite()
        historyStore.promote(item)
    }

    func previewImage(for attachment: ClipboardAttachment) -> NSImage? {
        pasteboard.previewImage(for: attachment)
    }
}
