import RememberThisClient
import RememberThisDesign
import SwiftUI

struct ShareView: View {
    @State var model: ShareModel
    /// Called once, with whether the text was sent.
    let close: @MainActor (Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    NotebookTitle("Send to Mac", size: 34)
                    Spacer()
                    Button("Cancel") { close(false) }
                        .buttonStyle(DoodleButtonStyle())
                        .disabled(model.delivery != .idle)
                }
                preview
                if let problem = model.problem {
                    Text(problem).foregroundStyle(Notebook.redPen)
                }
                if case .text = model.content { targets }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .notebookPadding()
        }
        .notebookScreen()
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    @ViewBuilder private var preview: some View {
        switch model.content {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .nothing:
            Text("There is no text to send. Images and files are not supported yet.")
                .foregroundStyle(Notebook.softInk)
        case .text(let text):
            SketchCard(seed: 5) {
                // The system font keeps l, I and 1 distinct.
                Text(verbatim: String(text.prefix(1_000)))
                    .font(.body)
                    .lineLimit(7)
            }
        }
    }

    @ViewBuilder private var targets: some View {
        switch model.delivery {
        case .sending(let mac):
            HStack(spacing: 10) {
                ProgressView()
                Text("Sending to \(mac.name)…")
            }
        case .sent(let mac):
            HStack(spacing: 10) {
                DoodleIcon(kind: .cheer, size: 32)
                Text("Sent to \(mac.name)")
            }
            .foregroundStyle(Notebook.pen)
        case .idle:
            if model.macs.isEmpty {
                Text("No paired Mac yet. Open Remember This and pair your Mac first.")
                    .foregroundStyle(Notebook.softInk)
            } else if model.isLocalNetworkDenied {
                Text("Remember This is not allowed to use the local network. Turn on Local Network for it in Settings.")
                    .foregroundStyle(Notebook.redPen)
            } else if model.reachableMacs.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    ProgressView()
                    Text("Looking for your Mac… Remember This must be open on it, on the same network.")
                        .foregroundStyle(Notebook.softInk)
                }
            } else {
                ForEach(model.reachableMacs) { mac in
                    Button { send(to: mac) } label: {
                        Text("Send to \(mac.name)").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DoodleButtonStyle(isProminent: true))
                }
            }
        }
    }

    private func send(to mac: PairedMac) {
        Task {
            guard await model.send(to: mac) else { return }
            UIAccessibility.post(notification: .announcement, argument: "Sent to \(mac.name)")
            try? await Task.sleep(for: .seconds(1.5))
            close(true)
        }
    }
}
