import RememberThisClient
import RememberThisDesign
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @Bindable var model: AppModel
    @State private var isScanning = false
    @State private var unpairing: PairedMac?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                NotebookTitle("Remember This", size: 40)
                if model.isLocalNetworkDenied { LocalNetworkDeniedCard() }
                if model.invitation != nil { invitationCard }
                if model.macs.isEmpty {
                    if model.invitation == nil { emptyState }
                } else {
                    NotebookTitle("Paired Macs", size: 28)
                    ForEach(model.macs) { mac in
                        MacCard(mac: mac, model: model) { unpairing = mac }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .notebookPadding()
        }
        // Ends the scroll view below the status bar, so text never runs under the clock.
        .padding(.top, 1)
        .safeAreaInset(edge: .bottom, alignment: .trailing) {
            Button { isScanning = true } label: {
                Label { Text("Pair Mac") } icon: { DoodleIcon(kind: .qrCode, size: 24) }
            }
            .buttonStyle(DoodleButtonStyle(isProminent: true))
            .padding(20)
        }
        .notebookScreen()
        .sensoryFeedback(trigger: model.deliveries) { _, new in new.values.contains(.sent) ? .success : nil }
        .sheet(isPresented: $isScanning) { ScannerView(onScan: model.scanned) }
        .alert("Remember This", isPresented: .constant(model.notice != nil), presenting: model.notice) { _ in
            Button("OK") { model.notice = nil }
        } message: { Text($0) }
        .alert(
            "Unpair \(unpairing?.name ?? "this Mac")?",
            isPresented: Binding { unpairing != nil } set: { if !$0 { unpairing = nil } },
            presenting: unpairing
        ) { mac in
            Button("Cancel", role: .cancel) {}
            Button("Unpair", role: .destructive) { model.unpair(mac) }
        } message: { _ in
            Text("To send to this Mac again, you will need to scan a new pairing code.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            DoodleIcon(kind: .clipboard, size: 72)
                .foregroundStyle(Notebook.pen)
            TitleText(text: "No paired Macs yet", size: 28)
            Text("On the Mac, open Remember This → Settings → Pair iPhone, then tap Pair Mac here and scan the code.")
                .foregroundStyle(Notebook.softInk)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private var invitationCard: some View {
        SketchCard(seed: 6) {
            TitleText(text: "Mac ready to pair", size: 26)
            if model.canPair {
                Text("Found on the local network")
                    .foregroundStyle(Notebook.softInk)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for this Mac on the local network…")
                        .foregroundStyle(Notebook.softInk)
                }
            }
            ButtonRow {
                Button(model.isPairing ? "Pairing…" : "Pair with this Mac") { Task { await model.pair() } }
                    .buttonStyle(DoodleButtonStyle(isProminent: true))
                    .disabled(!model.canPair || model.isPairing)
                Button("Cancel", action: model.cancelPairing)
                    .buttonStyle(DoodleButtonStyle())
                    .disabled(model.isPairing)
            }
        }
    }
}

private struct MacCard: View {
    let mac: PairedMac
    let model: AppModel
    let unpair: () -> Void

    var body: some View {
        let isReachable = model.isReachable(mac)
        SketchCard(seed: mac.seed) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mac.name).font(Notebook.hand(21))
                    Text(isReachable ? "Available on this local network" : "Not found on this network yet")
                        .font(Notebook.hand(16))
                        .foregroundStyle(isReachable ? Notebook.pen : Notebook.softInk)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button(action: unpair) {
                    DoodleIcon(kind: .trash, size: 24)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Notebook.redPen)
                .accessibilityLabel("Unpair \(mac.name)")
            }
            if isReachable {
                switch model.deliveries[mac.id] {
                case .sending:
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Sending securely…")
                    }
                case let delivery:
                    ButtonRow {
                        // The system button reads the clipboard without asking each time.
                        PasteButton(supportedContentTypes: [.plainText, .url]) { providers in
                            Task { await model.send(providers, to: mac) }
                        }
                        .labelStyle(.titleAndIcon)
                        .controlSize(.large)
                        .accessibilityHint("Sends what you copied to \(mac.name)")
                        Text(delivery == .sent ? "Sent. Ready to paste on the Mac." : "Sends what you copied")
                            .font(Notebook.hand(16))
                            .foregroundStyle(delivery == .sent ? Notebook.pen : Notebook.softInk)
                    }
                }
            }
        }
    }
}

private struct LocalNetworkDeniedCard: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        SketchCard(seed: 8) {
            Text("Remember This is not allowed to use the local network, so it cannot find your Mac.")
                .foregroundStyle(Notebook.redPen)
            Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                .buttonStyle(DoodleButtonStyle(isProminent: true))
        }
    }
}

/// Side by side, or stacked when large text leaves no room for that.
private struct ButtonRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content }
            VStack(alignment: .leading, spacing: 10) { content }
        }
    }
}
