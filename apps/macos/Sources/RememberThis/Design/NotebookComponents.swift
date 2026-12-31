import AppKit
import SwiftUI
import RememberThisCore

/// The paper behind a screen: a red margin line, and optionally punched holes
/// and ruled lines.
struct NotebookPage: View {
    var margin: CGFloat
    var hasHoles = false
    var isRuled = false

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Notebook.paper))
            if isRuled {
                for y in stride(from: CGFloat(76), to: size.height, by: 28) {
                    context.stroke(line(from: CGPoint(x: 0, y: y), to: CGPoint(x: size.width, y: y)), with: .color(Notebook.rule))
                }
            }
            context.stroke(
                line(from: CGPoint(x: margin, y: 0), to: CGPoint(x: margin, y: size.height)),
                with: .color(Notebook.margin),
                lineWidth: 1.2
            )
            if hasHoles {
                for y in stride(from: CGFloat(34), to: size.height, by: 130) {
                    let hole = Path(ellipseIn: CGRect(x: margin / 2 - 6, y: y, width: 12, height: 12))
                    context.fill(hole, with: .color(Notebook.rule.opacity(0.55)))
                    context.stroke(hole, with: .color(Notebook.softInk.opacity(0.45)))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func line(from start: CGPoint, to end: CGPoint) -> Path {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        return path
    }
}

/// Text in the title font. Its slanted last letter reaches past the text's own
/// width, where SwiftUI cuts it off; the extra space makes room for it.
struct TitleText: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: text + " ")
            .font(Notebook.title(size))
            .accessibilityLabel(text)
    }
}

/// A handwritten title with a wavy underline as wide as the text.
struct NotebookTitle: View {
    let text: String
    var size: CGFloat = 30

    init(_ text: String, size: CGFloat = 30) {
        self.text = text
        self.size = size
    }

    var body: some View {
        TitleText(text: text, size: size)
            .foregroundStyle(Notebook.ink)
            .padding(.bottom, 4)
            .overlay(alignment: .bottom) {
                Squiggle(seed: UInt64(text.utf8.count))
                    .stroke(Notebook.pen, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(height: 5)
            }
            .accessibilityAddTraits(.isHeader)
    }
}

/// A note shown on an empty page. It covers the ruled lines behind its text.
struct NotebookEmptyState: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            DoodleIcon(kind: .clipboard, size: 72)
                .foregroundStyle(Notebook.pen)
            TitleText(text: title, size: 26)
                .foregroundStyle(Notebook.ink)
            Text(message)
                .font(Notebook.hand(16))
                .foregroundStyle(Notebook.softInk)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background { SketchRectangle(seed: 9, cornerRadius: 12).fill(Notebook.paper) }
        .overlay { SketchRectangle(seed: 9, cornerRadius: 12).stroke(Notebook.ink, lineWidth: 1.4) }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct DoodleButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        DoodleButton(configuration: configuration, isProminent: isProminent)
    }

    private struct DoodleButton: View {
        let configuration: Configuration
        let isProminent: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let outline = SketchRectangle(seed: 5, cornerRadius: 9)
            configuration.label
                .font(Notebook.hand(16))
                .foregroundStyle(configuration.role == .destructive ? Notebook.redPen : Notebook.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background {
                    outline.fill(isProminent != configuration.isPressed ? Notebook.marker : Notebook.paper)
                }
                .overlay {
                    outline.stroke(configuration.role == .destructive ? Notebook.redPen : Notebook.ink, lineWidth: 1.4)
                }
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.45)
        }
    }
}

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
