@preconcurrency import AVFoundation
import RememberThisClient
import RememberThisDesign
import SwiftUI

/// Scans a pairing code. Other QR codes are ignored with a hint.
struct ScannerView: View {
    let onScan: @MainActor (Invitation) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var access = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                NotebookTitle("Pair Mac", size: 34)
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(DoodleButtonStyle())
            }
            switch access {
            case .authorized:
                Text("On the Mac, open Remember This → Settings → Pair iPhone and scan the code it shows.")
                    .foregroundStyle(Notebook.softInk)
                camera
                if let problem {
                    Text(problem).foregroundStyle(Notebook.redPen)
                }
            case .notDetermined:
                Spacer()
            default:
                Text("Remember This is not allowed to use the camera, so it cannot scan the pairing code.")
                    .foregroundStyle(Notebook.redPen)
                Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    .buttonStyle(DoodleButtonStyle(isProminent: true))
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notebookPadding()
        .notebookScreen()
        .task {
            guard access == .notDetermined else { return }
            _ = await AVCaptureDevice.requestAccess(for: .video)
            access = AVCaptureDevice.authorizationStatus(for: .video)
        }
    }

    private var camera: some View {
        let frame = SketchRectangle(seed: 12, cornerRadius: 16)
        return CameraPreview(onCode: scanned)
            .clipShape(frame)
            .overlay { frame.stroke(Notebook.ink, lineWidth: 2) }
            .accessibilityLabel("Camera")
    }

    private func scanned(_ code: String) {
        do {
            onScan(try Invitation(uri: code))
            dismiss()
        } catch {
            problem = error.localizedDescription
            UIAccessibility.post(notification: .announcement, argument: error.localizedDescription)
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let onCode: @MainActor (String) -> Void

    func makeUIView(context: Context) -> CameraPreviewView { CameraPreviewView(onCode: onCode) }
    func updateUIView(_ view: CameraPreviewView, context: Context) {}
    static func dismantleUIView(_ view: CameraPreviewView, coordinator: ()) { view.stop() }
}

private final class CameraPreviewView: UIView, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    private let onCode: @MainActor (String) -> Void
    private let session = AVCaptureSession()
    /// Starting and stopping a session blocks, so neither happens on the main thread.
    private let queue = DispatchQueue(label: "app.rememberthis.camera")
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var lastCode: String?

    init(onCode: @escaping @MainActor (String) -> Void) {
        self.onCode = onCode
        super.init(frame: .zero)
        backgroundColor = .black
        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input)
        else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let preview = layer as! AVCaptureVideoPreviewLayer
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        rotation = .init(device: camera, previewLayer: preview)
        queue.async { [session] in session.startRunning() }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let rotation, let connection = (layer as! AVCaptureVideoPreviewLayer).connection else { return }
        let angle = rotation.videoRotationAngleForHorizonLevelPreview
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
    }

    func stop() {
        queue.async { [session] in session.stopRunning() }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        // The camera reports the same code many times a second.
        guard let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue, code != lastCode else { return }
        lastCode = code
        onCode(code)
    }
}
