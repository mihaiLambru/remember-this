import SwiftUI
import RememberThisCore
import RememberThisDesign

struct SettingsView: View {
    @ObservedObject var historyStore: ClipboardHistoryStore
    @ObservedObject var pairingInvitationManager: PairingInvitationManager
    @Environment(\.dismiss) private var dismiss
    @State private var isShowingPairingQRCode = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                NotebookTitle("Settings")
                Spacer()
                Button("Done") { dismiss() }
            }

            Toggle("Save copied plain text", isOn: $historyStore.isCaptureEnabled)
                .toggleStyle(DoodleCheckboxStyle())

            Stepper(
                "Keep up to \(historyStore.maximumItemCount) items",
                value: $historyStore.maximumItemCount,
                in: 10...1_000,
                step: 10
            )

            VStack(alignment: .leading, spacing: 5) {
                sectionTitle("Quick Paste")
                Text("Press ⌘⇧V anywhere to choose a saved item. Selecting it makes it your current clipboard, ready for ⌘V.")
                    .foregroundStyle(Notebook.softInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("Pairing")
                Text("Pair an iPhone on your local network to share content with this Mac.")
                    .foregroundStyle(Notebook.softInk)
                    .fixedSize(horizontal: false, vertical: true)
                Text(pairingInvitationManager.receiverStatus)
                    .font(Notebook.hand(14))
                    .foregroundStyle(Notebook.softInk)
                Button("Pair iPhone…") {
                    isShowingPairingQRCode = true
                }
            }

            Spacer(minLength: 0)

            Button("Clear Clipboard History", role: .destructive) {
                historyStore.clear()
            }
        }
        .font(Notebook.hand(16))
        .foregroundStyle(Notebook.ink)
        .buttonStyle(DoodleButtonStyle())
        .padding(.leading, 44)
        .padding([.top, .trailing, .bottom], 24)
        .frame(width: 440, height: 490)
        .background { NotebookPage(margin: 28) }
        .sheet(isPresented: $isShowingPairingQRCode) {
            PairingQRCodeView(manager: pairingInvitationManager)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        TitleText(text: text, size: 23)
            .foregroundStyle(Notebook.pen)
            .accessibilityAddTraits(.isHeader)
    }
}
