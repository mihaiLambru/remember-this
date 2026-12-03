import AVFoundation
import SwiftUI

struct EmptyActivityView: View {
    @StateObject private var store = PairingStore()
    @StateObject private var browser = BonjourBrowser()
    @StateObject private var client = PairingClient()
    @State private var isScanning = false
    @State private var pendingInvitation: QRPairingInvitation?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Local network") {
                    Label(browser.status, systemImage: browser.reachableMacs.isEmpty ? "wifi.exclamationmark" : "checkmark.circle.fill")
                }
                Section("Paired Macs") {
                    if store.pairedMacs.isEmpty {
                        ContentUnavailableView("No paired Macs", systemImage: "desktopcomputer", description: Text("On your Mac, choose Settings → Pair iPhone, then scan its code here."))
                    } else {
                        ForEach(store.pairedMacs) { mac in
                            HStack {
                                Label(mac.name, systemImage: browser.reachableMacs.contains(where: { $0.id == mac.id }) ? "desktopcomputer.and.macbook" : "desktopcomputer")
                                Spacer()
                                Text(browser.reachableMacs.contains(where: { $0.id == mac.id }) ? "Reachable" : "Unavailable")
                                    .foregroundStyle(.secondary)
                                    .font(.caption)
                            }
                        }
                        .onDelete { indexes in indexes.map { store.pairedMacs[$0] }.forEach(store.remove) }
                    }
                }
            }
            .navigationTitle("Remember This")
            .toolbar { Button { isScanning = true } label: { Label("Scan Mac QR Code", systemImage: "qrcode.viewfinder") } }
            .task { browser.start(pairings: store.pairedMacs) }
            .onChange(of: store.pairedMacs) { _, pairings in browser.start(pairings: pairings) }
            .sheet(isPresented: $isScanning) { QRCodeScanner { result in
                isScanning = false
                switch result {
                case .success(let url): do { pendingInvitation = try QRPairingInvitation(url: url) } catch { self.error = error.localizedDescription }
                case .failure(let error): self.error = error.localizedDescription
                }
            } }
            .alert("Pairing", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK", role: .cancel) {} } message: { Text(error ?? "") }
            .confirmationDialog("Choose the Mac to pair", isPresented: Binding(get: { pendingInvitation != nil }, set: { if !$0 { pendingInvitation = nil } })) {
                if let invitation = pendingInvitation {
                    ForEach(browser.reachableMacs.filter { $0.id == invitation.receiverID }) { mac in Button(mac.mac.name) { pair(invitation, with: mac) } }
                    Button("Cancel", role: .cancel) { pendingInvitation = nil }
                }
            } message: { Text("Only Macs on this local network can be paired.") }
            .overlay(alignment: .bottom) { if !client.state.isEmpty { Text(client.state).font(.caption).padding().background(.thinMaterial, in: Capsule()).padding() } }
        }
    }

    private func pair(_ invitation: QRPairingInvitation, with mac: ReachableMac) {
        pendingInvitation = nil
        Task { do { try await client.pair(invitation: invitation, endpoint: mac.endpoint, store: store) } catch { self.error = error.localizedDescription } }
    }
}

struct QRCodeScanner: UIViewControllerRepresentable {
    let completion: (Result<URL, Error>) -> Void
    func makeUIViewController(context: Context) -> ScannerController { let controller = ScannerController(); controller.completion = completion; return controller }
    func updateUIViewController(_ uiViewController: ScannerController, context: Context) {}
}

final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var completion: ((Result<URL, Error>) -> Void)?
    private let session = AVCaptureSession()
    private var didComplete = false

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { completion?(.failure(PairingError.invalidQRCode)); return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput(); guard session.canAddOutput(output) else { return }
        session.addOutput(output); output.setMetadataObjectsDelegate(self, queue: .main); output.metadataObjectTypes = [.qr]
        let preview = AVCaptureVideoPreviewLayer(session: session); preview.frame = view.bounds; preview.videoGravity = .resizeAspectFill; view.layer.addSublayer(preview)
        session.startRunning()
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !didComplete, let value = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue, let url = URL(string: value) else { return }
        didComplete = true; session.stopRunning(); completion?(.success(url))
    }
}
