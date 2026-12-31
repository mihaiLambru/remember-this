import SwiftUI
import AppKit
import RememberThisCore

struct ClipboardLibraryView: View {
    @ObservedObject var historyStore: ClipboardHistoryStore
    let shortcutError: String?
    let selectItem: (ClipboardItem) -> Void
    let imageForAttachment: (ClipboardAttachment) -> NSImage?
    let pairingInvitationManager: PairingInvitationManager
    @State private var isShowingSettings = false

    private let margin: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if historyStore.items.isEmpty {
                NotebookEmptyState(
                    title: "Your clipboard history is empty",
                    message: "Copy plain text anywhere on your Mac and it will appear here."
                )
                .padding(.leading, margin)
            } else {
                history
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { warnings }
        .background { NotebookPage(margin: margin, hasHoles: true, isRuled: historyStore.items.isEmpty) }
        .toolbarBackground(Notebook.paper, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(historyStore: historyStore, pairingInvitationManager: pairingInvitationManager)
        }
        .frame(minWidth: 460, minHeight: 340)
    }

    private var header: some View {
        HStack(alignment: .center) {
            NotebookTitle("Clipboard", size: 34)
            Spacer()
            Button {
                isShowingSettings = true
            } label: {
                DoodleIcon(kind: .gear, size: 24)
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Notebook.ink)
            .help("Settings")
            .accessibilityLabel("Settings")
        }
        .padding(.leading, margin + 14)
        .padding(.trailing, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Notebook.rule.frame(height: 1) }
    }

    private var history: some View {
        List {
            ForEach(historyStore.items) { item in
                ClipboardRow(item: item, margin: margin, imageForAttachment: imageForAttachment)
                    .onTapGesture {
                        selectItem(item)
                    }
                    .contextMenu {
                        Button("Make Current Clipboard") {
                            selectItem(item)
                        }
                        Button("Delete", role: .destructive) {
                            historyStore.delete(item)
                        }
                    }
                    .notebookListRow()
            }
            .onDelete { offsets in
                offsets.map { historyStore.items[$0] }.forEach(historyStore.delete)
            }
            HStack(spacing: 8) {
                DoodleIcon(kind: .cheer, size: 26)
                Text("that's all!").font(Notebook.hand(17))
            }
            .foregroundStyle(Notebook.softInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .notebookListRow()
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder private var warnings: some View {
        let messages = [shortcutError, historyStore.storageError].compactMap { $0 }
        if !messages.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(messages, id: \.self) { Text($0) }
            }
            .font(Notebook.hand(15))
            .foregroundStyle(Notebook.redPen)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, margin + 14)
            .padding(.trailing, 16)
            .padding(.vertical, 10)
            .background(Notebook.paper)
            .overlay(alignment: .top) { Notebook.margin.frame(height: 1.2) }
        }
    }
}

private extension View {
    /// A macOS list insets its rows by 8 points; undo that so rows line up with the page.
    func notebookListRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: -8, bottom: 0, trailing: -8))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

private struct ClipboardRow: View {
    let item: ClipboardItem
    let margin: CGFloat
    let imageForAttachment: (ClipboardAttachment) -> NSImage?
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Copied text keeps the system font: l, I and 1 must stay distinct.
            Text(item.preview)
                .font(.body)
                .lineLimit(3)
            AttachmentPreviewRow(
                attachments: item.attachments,
                limit: 5,
                thumbnailSize: 48,
                imageForAttachment: imageForAttachment
            )
            HStack(spacing: 5) {
                if let sourceApplication = item.sourceApplication {
                    Text(sourceApplication)
                    Text("·")
                }
                Text(item.createdAt, style: .relative)
            }
            .font(Notebook.hand(14))
            .foregroundStyle(Notebook.softInk)
        }
        .foregroundStyle(Notebook.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, margin + 14)
        .padding(.trailing, 16)
        .padding(.vertical, 9)
        .background {
            if isHovered {
                SketchRectangle(seed: SketchGeometry.seed(for: item.id), cornerRadius: 6, wobble: 2)
                    .fill(Notebook.marker)
                    .padding(.leading, margin + 5)
                    .padding(.trailing, 6)
                    .padding(.vertical, 3)
            }
        }
        .overlay(alignment: .bottom) { Notebook.rule.frame(height: 1) }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }
}
