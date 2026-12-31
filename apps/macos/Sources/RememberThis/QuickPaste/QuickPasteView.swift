import SwiftUI
import AppKit
import RememberThisCore

final class PickerSelection: ObservableObject {
    @Published var index = 0
}

struct QuickPasteView: View {
    let items: [ClipboardItem]
    @ObservedObject var selection: PickerSelection
    let imageForAttachment: (ClipboardAttachment) -> NSImage?
    let selectItem: (ClipboardItem) -> Void

    private let margin: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                NotebookTitle("Clipboard History", size: 27)
                Spacer()
                Text("Select an item, then paste with ⌘V")
                    .font(Notebook.hand(14))
                    .foregroundStyle(Notebook.softInk)
            }
            .padding(.leading, margin + 12)
            .padding(.trailing, 14)
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) { Notebook.rule.frame(height: 1) }

            if items.isEmpty {
                NotebookEmptyState(
                    title: "No clipboard items yet",
                    message: "Copy some text, then press ⌘⇧V."
                )
                .padding(.leading, margin)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                Button {
                                    selectItem(item)
                                } label: {
                                    row(item, isSelected: selection.index == index)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selection.index == index ? .isSelected : [])
                                .id(index)
                            }
                        }
                    }
                    .onChange(of: selection.index) { _, index in proxy.scrollTo(index) }
                }
            }
        }
        .frame(width: 460, height: 360)
        .background { NotebookPage(margin: margin, isRuled: items.isEmpty) }
    }

    private func row(_ item: ClipboardItem, isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.preview)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            AttachmentPreviewRow(
                attachments: item.attachments,
                limit: 4,
                thumbnailSize: 34,
                imageForAttachment: imageForAttachment
            )
            if let sourceApplication = item.sourceApplication {
                Text(sourceApplication)
                    .font(Notebook.hand(14))
                    .foregroundStyle(Notebook.softInk)
            }
        }
        .foregroundStyle(Notebook.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, margin + 12)
        .padding(.trailing, 14)
        .padding(.vertical, 9)
        .background {
            if isSelected {
                SketchRectangle(seed: SketchGeometry.seed(for: item.id), cornerRadius: 6, wobble: 2)
                    .fill(Notebook.marker)
                    .padding(.leading, margin + 4)
                    .padding(.trailing, 6)
                    .padding(.vertical, 3)
            }
        }
        .overlay(alignment: .leading) {
            if isSelected {
                DoodleIcon(kind: .arrow, size: 20)
                    .foregroundStyle(Notebook.pen)
                    .frame(width: margin)
            }
        }
        .overlay(alignment: .bottom) { Notebook.rule.frame(height: 1) }
        .contentShape(Rectangle())
    }
}
