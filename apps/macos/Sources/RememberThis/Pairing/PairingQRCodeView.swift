import AppKit
import SwiftUI
import RememberThisDesign

struct PairingQRCodeView: View {
    @ObservedObject var manager: PairingInvitationManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                NotebookTitle("Pair iPhone")
                Spacer()
                Button("Done") { dismiss() }
            }

            if let invitation = manager.invitation, let image = invitation.qrImage {
                // Always black on white with a clear border, or scanners struggle.
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 270, height: 270)
                    .accessibilityLabel("Pairing QR code")
                    .padding(12)
                    .background { SketchRectangle(seed: 11, cornerRadius: 10).fill(.white) }
                    .overlay { SketchRectangle(seed: 11, cornerRadius: 10).stroke(Notebook.ink, lineWidth: 1.6) }

                Text("Scan this code in Remember This on your iPhone.")

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = max(0, Int(invitation.expiresAt.timeIntervalSince(context.date)))
                    Text(seconds == 0 ? "Code expired" : "Expires in \(seconds / 60):\(String(format: "%02d", seconds % 60))")
                        .foregroundStyle(seconds == 0 ? Notebook.redPen : Notebook.softInk)
                }

                HStack {
                    Button("Copy pairing code") { copy(invitation.uri) }
                    Button("Generate New Code") { manager.createInvitation() }
                }
            } else {
                Spacer()
                DoodleIcon(kind: .qrCode, size: 84)
                    .foregroundStyle(Notebook.softInk)
                Text("This pairing code has expired.")
                Button("Generate Pairing Code") { manager.createInvitation() }
                    .buttonStyle(DoodleButtonStyle(isProminent: true))
                Spacer()
            }

            Text("The code is valid for five minutes and can be used once.")
                .font(Notebook.hand(14))
                .foregroundStyle(Notebook.softInk)
        }
        .font(Notebook.hand(16))
        .foregroundStyle(Notebook.ink)
        .multilineTextAlignment(.center)
        .buttonStyle(DoodleButtonStyle())
        .padding(24)
        .frame(width: 400, height: 540)
        .background { Notebook.paper.ignoresSafeArea() }
        .onAppear {
            if manager.invitation == nil { manager.createInvitation() }
        }
        .onDisappear { manager.clearInvitation() }
    }

    /// Marked concealed so that clipboard histories, ours included, skip it.
    private func copy(_ code: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(code, forType: .string)
        pasteboard.setString("", forType: .concealed)
    }
}
