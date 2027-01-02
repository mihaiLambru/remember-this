import RememberThisClient
import RememberThisDesign
import SwiftUI

/// A note with an outline drawn by hand.
struct SketchCard<Content: View>: View {
    var seed: UInt64 = 4
    @ViewBuilder let content: Content

    var body: some View {
        let outline = SketchRectangle(seed: seed, cornerRadius: 12)
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { outline.fill(Notebook.paper) }
            .overlay { outline.stroke(Notebook.ink, lineWidth: 1.5) }
    }
}

/// A title with a Cancel button, stacked when large text leaves no room for both.
struct CancelHeader: View {
    let title: String
    let cancel: () -> Void

    var body: some View {
        let heading = NotebookTitle(title, size: 34)
        let button = Button("Cancel", action: cancel).buttonStyle(DoodleButtonStyle())
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
                heading
                Spacer()
                button
            }
            VStack(alignment: .leading, spacing: 14) {
                button
                heading
            }
        }
    }
}

extension PairedMac {
    /// Keeps the outline of a card the same between redraws.
    var seed: UInt64 { UUID(uuidString: id).map(SketchGeometry.seed) ?? 1 }
}

extension View {
    /// Notebook paper with room for the red margin line on the left.
    func notebookScreen() -> some View {
        font(Notebook.hand(18))
            .foregroundStyle(Notebook.ink)
            .tint(Notebook.pen)
            .background { NotebookPage(margin: 40, hasHoles: true).ignoresSafeArea() }
    }

    func notebookPadding() -> some View {
        padding(.leading, 56).padding([.trailing, .vertical], 20)
    }
}
