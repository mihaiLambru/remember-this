import AppKit
import SwiftUI
import RememberThisCore
import RememberThisDesign

struct DoodleCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 10) {
                SketchRectangle(seed: 3, cornerRadius: 4)
                    .stroke(Notebook.ink, lineWidth: 1.5)
                    .frame(width: 18, height: 18)
                    .overlay {
                        if configuration.isOn {
                            Checkmark()
                                .stroke(Notebook.pen, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                        }
                    }
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.checkbox)
        }
    }

    /// Overshoots the box, as a quick pen stroke does.
    private struct Checkmark: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY + rect.height * 0.5))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.45, y: rect.minY + rect.height * 0.82))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 1.12, y: rect.minY - rect.height * 0.12))
            return path
        }
    }
}

/// Thumbnails and filenames of the files saved with a clipboard item.
struct AttachmentPreviewRow: View {
    let attachments: [ClipboardAttachment]
    let limit: Int
    let thumbnailSize: CGFloat
    let imageForAttachment: (ClipboardAttachment) -> NSImage?

    var body: some View {
        if !attachments.isEmpty {
            HStack(spacing: 8) {
                ForEach(attachments.prefix(limit)) { attachment in
                    if attachment.isImage, let image = imageForAttachment(attachment) {
                        let frame = SketchRectangle(seed: SketchGeometry.seed(for: attachment.id), cornerRadius: 5)
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: thumbnailSize, height: thumbnailSize)
                            .clipShape(frame)
                            .overlay { frame.stroke(Notebook.ink, lineWidth: 1.2) }
                    } else {
                        HStack(spacing: 4) {
                            DoodleIcon(kind: .document, size: 16)
                            Text(attachment.filename)
                                .font(.caption)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: 140, alignment: .leading)
                    }
                }
                if attachments.count > limit {
                    Text("+\(attachments.count - limit)")
                        .font(Notebook.hand(14))
                        .foregroundStyle(Notebook.softInk)
                }
            }
        }
    }
}
